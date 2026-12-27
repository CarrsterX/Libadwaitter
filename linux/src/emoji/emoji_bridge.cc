#include "emoji/emoji_bridge.h"

#include "common/portal_result.h"

namespace {

struct EmojiPickerState {
  FlMethodCall *method_call;
  GWeakRef window_ref;
  GWeakRef entry_ref;
  GWeakRef view_ref;
  GWeakRef popover_ref;
  gulong entry_changed_id;
  gulong entry_key_id;
  gulong entry_destroy_id;
  gulong popover_closed_id;
  gulong popover_destroy_id;
  gulong window_set_focus_id;
  guint idle_cancel_id;
  gboolean finished;
};

static EmojiPickerState *g_emoji_picker = nullptr;

static GtkWidget *find_widget_of_type(GtkWidget *root, GType type) {
  if (root == nullptr) return nullptr;
  if (g_type_check_instance_is_a(reinterpret_cast<GTypeInstance *>(root),
                                 type)) {
    return root;
  }
  if (GTK_IS_CONTAINER(root)) {
    GtkWidget *found = nullptr;
    GList *children = gtk_container_get_children(GTK_CONTAINER(root));
    for (GList *l = children; l != nullptr && found == nullptr; l = l->next) {
      found = find_widget_of_type(GTK_WIDGET(l->data), type);
    }
    g_list_free(children);
    return found;
  }
  return nullptr;
}

static void emoji_picker_finish(const char *status, const gchar *emoji) {
  if (g_emoji_picker == nullptr || g_emoji_picker->finished)
    return;
  EmojiPickerState *state = g_emoji_picker;
  state->finished = TRUE;
  g_emoji_picker = nullptr;

  if (state->idle_cancel_id != 0) {
    g_source_remove(state->idle_cancel_id);
    state->idle_cancel_id = 0;
  }

  g_autoptr(GtkWidget) entry = GTK_WIDGET(g_weak_ref_get(&state->entry_ref));
  g_autoptr(GtkWidget) view = GTK_WIDGET(g_weak_ref_get(&state->view_ref));
  g_autoptr(GtkWidget) popover =
      GTK_WIDGET(g_weak_ref_get(&state->popover_ref));
  g_autoptr(GtkWindow) window = GTK_WINDOW(g_weak_ref_get(&state->window_ref));

  if (entry != nullptr) {
    if (state->entry_changed_id != 0) {
      g_signal_handler_disconnect(entry, state->entry_changed_id);
    }
    if (state->entry_key_id != 0) {
      g_signal_handler_disconnect(entry, state->entry_key_id);
    }
    if (state->entry_destroy_id != 0) {
      g_signal_handler_disconnect(entry, state->entry_destroy_id);
    }
  }
  if (popover != nullptr) {
    if (state->popover_closed_id != 0) {
      g_signal_handler_disconnect(popover, state->popover_closed_id);
    }
    if (state->popover_destroy_id != 0) {
      g_signal_handler_disconnect(popover, state->popover_destroy_id);
    }
  }
  if (window != nullptr && state->window_set_focus_id != 0) {
    g_signal_handler_disconnect(window, state->window_set_focus_id);
  }

  g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult(
      status, emoji != nullptr ? fl_value_new_string(emoji) : nullptr, nullptr);
  fl_method_call_respond_success(state->method_call, reply, nullptr);
  g_object_unref(state->method_call);

  if (entry != nullptr) {
    gtk_widget_destroy(entry);
  }
  if (view != nullptr && gtk_widget_get_realized(view)) {
    gtk_widget_grab_focus(view);
  }

  g_weak_ref_clear(&state->window_ref);
  g_weak_ref_clear(&state->entry_ref);
  g_weak_ref_clear(&state->view_ref);
  g_weak_ref_clear(&state->popover_ref);
  g_free(state);
}

static gboolean on_emoji_idle_cancel(gpointer user_data) {
  if (g_emoji_picker != nullptr && g_emoji_picker == user_data) {
    g_emoji_picker->idle_cancel_id = 0;
    emoji_picker_finish("cancelled", nullptr);
  }
  return G_SOURCE_REMOVE;
}

static void schedule_emoji_cancel(EmojiPickerState *state) {
  if (state == nullptr || state->finished || state != g_emoji_picker) return;
  if (state->idle_cancel_id == 0) {
    state->idle_cancel_id = g_idle_add(on_emoji_idle_cancel, state);
  }
}

static void on_emoji_entry_changed(GtkEditable *editable, gpointer user_data) {
  const gchar *text = gtk_entry_get_text(GTK_ENTRY(editable));
  if (text != nullptr && text[0] != '\0') {
    emoji_picker_finish("granted", text);
  }
}

static gboolean on_emoji_entry_key_press(GtkWidget *widget, GdkEventKey *event,
                                         gpointer user_data) {
  if (event != nullptr && event->keyval == GDK_KEY_Escape) {
    emoji_picker_finish("cancelled", nullptr);
    return TRUE;
  }
  return FALSE;
}

static void on_emoji_entry_destroy(GtkWidget *widget, gpointer user_data) {
  if (g_emoji_picker == user_data) {
    emoji_picker_finish("cancelled", nullptr);
  }
}

static void on_emoji_popover_closed(GtkPopover *popover, gpointer user_data) {
  // Defer cancellation by one idle tick so `changed` delivers the chosen emoji
  // before the popover's `closed` signal marks the request cancelled.
  schedule_emoji_cancel(static_cast<EmojiPickerState *>(user_data));
}

static void on_emoji_popover_destroy(GtkWidget *widget, gpointer user_data) {
  schedule_emoji_cancel(static_cast<EmojiPickerState *>(user_data));
}

static void on_window_set_focus(GtkWindow *window, GtkWidget *focus_widget,
                                gpointer user_data) {
  auto *state = static_cast<EmojiPickerState *>(user_data);
  if (state == nullptr || state != g_emoji_picker || state->finished) return;
  g_autoptr(GtkWidget) entry = GTK_WIDGET(g_weak_ref_get(&state->entry_ref));
  if (focus_widget == nullptr) {
    schedule_emoji_cancel(state);
    return;
  }
  if (focus_widget == entry) return;
  if (gtk_widget_get_ancestor(focus_widget, GTK_TYPE_POPOVER) != nullptr) {
    return;
  }
  schedule_emoji_cancel(state);
}

}  // namespace

namespace libadwaitter {

void HandlePickEmoji(FlMethodCall* method_call, FlValue* args,
                     GtkWindow* window) {
  if (window == nullptr || !GTK_IS_WINDOW(window)) {
    g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult(
        "unsupported", nullptr, "Window unavailable.");
    fl_method_call_respond_success(method_call, reply, nullptr);
    return;
  }
  GtkWidget *overlay = GTK_WIDGET(
      g_object_get_data(G_OBJECT(window), "libadwaitter-root-overlay"));
  if (overlay == nullptr) {
    overlay = find_widget_of_type(GTK_WIDGET(window), GTK_TYPE_OVERLAY);
  }
  GtkWidget *view_w =
      GTK_WIDGET(g_object_get_data(G_OBJECT(window), "libadwaitter-fl-view"));
  if (view_w == nullptr) {
    view_w = find_widget_of_type(GTK_WIDGET(window), fl_view_get_type());
  }
  if (overlay == nullptr || !GTK_IS_OVERLAY(overlay)) {
    g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult(
        "unsupported", nullptr, "Overlay unavailable.");
    fl_method_call_respond_success(method_call, reply, nullptr);
    return;
  }
  if (g_emoji_picker != nullptr) {
    emoji_picker_finish("cancelled", nullptr);
  }
  gint x = 200;
  gint y = 200;
  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    FlValue *xv = fl_value_lookup_string(args, "x");
    FlValue *yv = fl_value_lookup_string(args, "y");
    if (xv != nullptr && fl_value_get_type(xv) == FL_VALUE_TYPE_FLOAT)
      x = static_cast<gint>(fl_value_get_float(xv));
    if (yv != nullptr && fl_value_get_type(yv) == FL_VALUE_TYPE_FLOAT)
      y = static_cast<gint>(fl_value_get_float(yv));
  }
  GtkWidget *entry = gtk_entry_new();
  gtk_widget_set_size_request(entry, 1, 1);
  gtk_widget_set_halign(entry, GTK_ALIGN_START);
  gtk_widget_set_valign(entry, GTK_ALIGN_START);
  gtk_widget_set_margin_start(entry, x > 0 ? x : 0);
  gtk_widget_set_margin_top(entry, y > 0 ? y : 0);
  gtk_widget_set_opacity(entry, 0.0);
  gtk_overlay_add_overlay(GTK_OVERLAY(overlay), entry);
  gtk_widget_show(entry);
  gtk_widget_grab_focus(entry);

  g_emoji_picker = g_new0(EmojiPickerState, 1);
  g_emoji_picker->method_call = FL_METHOD_CALL(g_object_ref(method_call));
  g_weak_ref_init(&g_emoji_picker->window_ref, window);
  g_weak_ref_init(&g_emoji_picker->entry_ref, entry);
  g_weak_ref_init(&g_emoji_picker->view_ref, view_w);
  g_weak_ref_init(&g_emoji_picker->popover_ref, nullptr);

  g_emoji_picker->entry_changed_id = g_signal_connect(
      entry, "changed", G_CALLBACK(on_emoji_entry_changed), g_emoji_picker);
  g_emoji_picker->entry_key_id = g_signal_connect(
      entry, "key-press-event", G_CALLBACK(on_emoji_entry_key_press),
      g_emoji_picker);
  g_emoji_picker->entry_destroy_id = g_signal_connect(
      entry, "destroy", G_CALLBACK(on_emoji_entry_destroy), g_emoji_picker);

  g_signal_emit_by_name(entry, "insert-emoji");

  if (g_emoji_picker != nullptr && !g_emoji_picker->finished) {
    GtkWidget *focus_widget = gtk_window_get_focus(window);
    GtkWidget *popover =
        focus_widget != nullptr
            ? gtk_widget_get_ancestor(focus_widget, GTK_TYPE_POPOVER)
            : nullptr;
    if (popover != nullptr && GTK_IS_POPOVER(popover)) {
      g_weak_ref_set(&g_emoji_picker->popover_ref, popover);
      g_emoji_picker->popover_closed_id = g_signal_connect(
          popover, "closed", G_CALLBACK(on_emoji_popover_closed),
          g_emoji_picker);
      g_emoji_picker->popover_destroy_id = g_signal_connect(
          popover, "destroy", G_CALLBACK(on_emoji_popover_destroy),
          g_emoji_picker);
    }
    g_emoji_picker->window_set_focus_id = g_signal_connect(
        window, "set-focus", G_CALLBACK(on_window_set_focus), g_emoji_picker);
  }
}

}  // namespace libadwaitter
