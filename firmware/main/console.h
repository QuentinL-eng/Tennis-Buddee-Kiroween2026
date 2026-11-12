/* Serial diag console (FW-30, task 20 device part): reads lines from the USB serial/JTAG port and runs them
 * through diag_dispatch. Handlers that need a module not wired yet print "not available in this build". */
#ifndef CONSOLE_H
#define CONSOLE_H

#include <stdbool.h>

#include "crashlog.h"
#include "kvstore.h"

bool console_start(const kvstore_t *kv, const crash_boot_t *boot, unsigned priority);

#endif /* CONSOLE_H */
