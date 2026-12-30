#include "polkit/polkit_bridge.h"

#include <cstring>
#include <string>
#include <vector>

#include "common/portal_result.h"
#include "common/sandbox_env.h"
#include "process/process_bridge.h"

namespace {

static void on_polkit_check_done(GObject* source_object,
                                 GAsyncResult* res,
                                 gpointer user_data) {
  FlMethodCall* method_call = FL_METHOD_CALL(user_data);
  g_autoptr(GError) error = nullptr;
  g_autoptr(GVariant) result = g_dbus_connection_call_finish(
      G_DBUS_CONNECTION(source_object), res, &error);

  g_autoptr(FlValue) reply = nullptr;
  if (error != nullptr || result == nullptr) {
    const libadwaitter::SandboxEnvInfo env = libadwaitter::DetectSandboxEnv();
    const gchar* msg =
        error != nullptr ? error->message : "Polkit authorization call failed.";
    const bool bus_blocked =
        error != nullptr &&
        (g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_ACCESS_DENIED) ||
         g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_SERVICE_UNKNOWN) ||
         g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_NAME_HAS_NO_OWNER));
    if (env.IsSandboxed() && bus_blocked) {
      const char* reason =
          env.is_flatpak
              ? "Polkit D-Bus service is not accessible inside this Flatpak "
                "sandbox."
              : "Polkit D-Bus service is not accessible inside this confined "
                "Snap package.";
      reply = libadwaitter::BuildPortalResult("unsupported", nullptr, reason);
    } else if (error != nullptr &&
               (g_error_matches(error, G_DBUS_ERROR,
                                G_DBUS_ERROR_SERVICE_UNKNOWN) ||
                g_error_matches(error, G_DBUS_ERROR,
                                G_DBUS_ERROR_NAME_HAS_NO_OWNER))) {
      reply = libadwaitter::BuildPortalResult(
          "unsupported", nullptr,
          "Polkit authority service (org.freedesktop.PolicyKit1) is not "
          "available on this system.");
    } else {
      reply = libadwaitter::BuildPortalResult("error", nullptr, msg);
    }
  } else {
    gboolean is_authorized = FALSE;
    gboolean is_challenge = FALSE;
    g_autoptr(GVariant) details = nullptr;
    g_variant_get(result, "((bb@a{ss}))", &is_authorized, &is_challenge,
                  &details);
    gboolean dismissed = FALSE;
    if (details != nullptr) {
      const gchar* val = nullptr;
      if (g_variant_lookup(details, "polkit.dismissed", "&s", &val) &&
          val != nullptr && strcmp(val, "true") == 0) {
        dismissed = TRUE;
      }
    }
    if (is_authorized) {
      reply = libadwaitter::BuildPortalResult("granted",
                                              fl_value_new_bool(TRUE), nullptr);
    } else if (dismissed) {
      reply = libadwaitter::BuildPortalResult(
          "cancelled", fl_value_new_bool(FALSE),
          "Authentication dismissed by user.");
    } else {
      reply = libadwaitter::BuildPortalResult(
          "denied", fl_value_new_bool(FALSE),
          "Administrator authorization denied.");
    }
  }
  fl_method_call_respond_success(method_call, reply, nullptr);
  g_object_unref(method_call);
}

struct PolkitBusRequest {
  FlMethodCall* method_call;
  gchar* action_id;
  gboolean allow_interaction;
};

static void on_polkit_sys_bus_ready(GObject* source_object,
                                    GAsyncResult* res,
                                    gpointer user_data) {
  auto* req = static_cast<PolkitBusRequest*>(user_data);
  g_autoptr(GError) bus_err = nullptr;
  g_autoptr(GDBusConnection) sys_bus = g_bus_get_finish(res, &bus_err);
  if (sys_bus == nullptr) {
    const libadwaitter::SandboxEnvInfo env = libadwaitter::DetectSandboxEnv();
    const char* status = env.IsSandboxed() ? "unsupported" : "error";
    g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult(
        status, nullptr,
        bus_err != nullptr ? bus_err->message
                           : "Failed to connect to system D-Bus.");
    fl_method_call_respond_success(req->method_call, reply, nullptr);
    g_object_unref(req->method_call);
    g_free(req->action_id);
    g_free(req);
    return;
  }

  const gchar* unique_name = g_dbus_connection_get_unique_name(sys_bus);
  if (unique_name == nullptr || unique_name[0] == '\0') {
    g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult(
        "error", nullptr, "System D-Bus connection has no unique name.");
    fl_method_call_respond_success(req->method_call, reply, nullptr);
    g_object_unref(req->method_call);
    g_free(req->action_id);
    g_free(req);
    return;
  }

  GVariantBuilder subject_details;
  g_variant_builder_init(&subject_details, G_VARIANT_TYPE("a{sv}"));
  g_variant_builder_add(&subject_details, "{sv}", "name",
                        g_variant_new_string(unique_name));

  GVariantBuilder details;
  g_variant_builder_init(&details, G_VARIANT_TYPE("a{ss}"));

  g_dbus_connection_call(
      sys_bus, "org.freedesktop.PolicyKit1",
      "/org/freedesktop/PolicyKit1/Authority",
      "org.freedesktop.PolicyKit1.Authority", "CheckAuthorization",
      g_variant_new("((sa{sv})sa{ss}us)", "system-bus-name", &subject_details,
                    req->action_id, &details,
                    req->allow_interaction ? 1u : 0u, ""),
      G_VARIANT_TYPE("((bba{ss}))"), G_DBUS_CALL_FLAGS_NONE, G_MAXINT, nullptr,
      on_polkit_check_done, req->method_call);
  g_free(req->action_id);
  g_free(req);
}

}  // namespace

namespace libadwaitter {

void HandleCheckElevationSupport(FlMethodCall* method_call) {
  std::string pkexec_path;
  std::string reason;
  g_autoptr(FlValue) reply = nullptr;
  if (CheckPolkitElevationSupport(&pkexec_path, &reason)) {
    reply = BuildPortalResult("granted", fl_value_new_bool(TRUE), nullptr);
  } else {
    reply = BuildPortalResult("unsupported", fl_value_new_bool(FALSE),
                              reason.c_str());
  }
  fl_method_call_respond_success(method_call, reply, nullptr);
}

void HandleRequestAdminAuthorization(FlMethodCall* method_call, FlValue* args) {
  const gchar* action_id = "org.freedesktop.policykit.exec";
  gboolean allow_interaction = TRUE;
  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    FlValue* v = nullptr;
    if ((v = fl_value_lookup_string(args, "actionId")) != nullptr &&
        fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
      action_id = fl_value_get_string(v);
    }
    if ((v = fl_value_lookup_string(args, "allowUserInteraction")) != nullptr &&
        fl_value_get_type(v) == FL_VALUE_TYPE_BOOL) {
      allow_interaction = fl_value_get_bool(v);
    }
  }
  auto* req = g_new0(PolkitBusRequest, 1);
  req->method_call = FL_METHOD_CALL(g_object_ref(method_call));
  req->action_id = g_strdup(action_id);
  req->allow_interaction = allow_interaction;
  g_bus_get(G_BUS_TYPE_SYSTEM, nullptr, on_polkit_sys_bus_ready, req);
}

void HandleStartElevated(FlMethodCall* method_call, FlValue* args) {
  const gchar* executable = nullptr;
  FlValue* cmd_args = nullptr;
  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    FlValue* v = nullptr;
    if ((v = fl_value_lookup_string(args, "executable")) != nullptr &&
        fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
      executable = fl_value_get_string(v);
    }
    if ((v = fl_value_lookup_string(args, "arguments")) != nullptr &&
        fl_value_get_type(v) == FL_VALUE_TYPE_LIST) {
      cmd_args = v;
    }
  }
  if (executable == nullptr || executable[0] == '\0') {
    g_autoptr(FlValue) reply =
        BuildPortalResult("error", nullptr, "Invalid or missing executable argument.");
    fl_method_call_respond_success(method_call, reply, nullptr);
    return;
  }
  if (executable[0] != '/') {
    g_autoptr(FlValue) reply = BuildPortalResult(
        "error", nullptr,
        "Elevated executable path must be an absolute path on Linux.");
    fl_method_call_respond_success(method_call, reply, nullptr);
    return;
  }
  for (const gchar* p = executable; *p != '\0'; ++p) {
    const unsigned char ch = static_cast<unsigned char>(*p);
    if (ch < 0x20 || ch == 0x7f) {
      g_autoptr(FlValue) reply = BuildPortalResult(
          "error", nullptr, "Executable contains invalid control characters.");
      fl_method_call_respond_success(method_call, reply, nullptr);
      return;
    }
  }

  std::string pkexec_path;
  std::string unsupported_reason;
  if (!CheckPolkitElevationSupport(&pkexec_path, &unsupported_reason)) {
    g_autoptr(FlValue) reply =
        BuildPortalResult("unsupported", nullptr, unsupported_reason.c_str());
    fl_method_call_respond_success(method_call, reply, nullptr);
    return;
  }

  std::vector<std::string> argv;
  argv.push_back(pkexec_path);
  argv.emplace_back(executable);
  if (cmd_args != nullptr) {
    const size_t count = fl_value_get_length(cmd_args);
    for (size_t i = 0; i < count; ++i) {
      FlValue* item = fl_value_get_list_value(cmd_args, i);
      if (item != nullptr && fl_value_get_type(item) == FL_VALUE_TYPE_STRING) {
        argv.emplace_back(fl_value_get_string(item));
      }
    }
  }

  StartStreamingProcess(method_call, argv, nullptr, false, true);
}

}  // namespace libadwaitter
