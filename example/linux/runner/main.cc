#include "my_application.h"

int main(int argc, char** argv) {
  g_setenv("GTK_USE_PORTAL", "1", FALSE);
  g_setenv("GTK_CSD", "1", FALSE);
  g_set_prgname(APPLICATION_ID);
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
