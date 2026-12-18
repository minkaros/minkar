/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * network-path-test: Network.framework's path monitor from C, as the
 * designated apps call it (KeePassXC, VSCodium). The monitor must report a
 * satisfied path with at least one interface, and cancelling it must call
 * its cancel handler. Prints "ok: ..." lines and a summary; exits 1 on a
 * failure or after 15 seconds.
 */

#include <Network/Network.h>
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <stdlib.h>

static int passed, failed;

static void
check(int ok, const char *what)
{
	printf("%s: %s\n", ok ? "ok" : "FAIL", what);
	if (ok)
		passed++;
	else
		failed++;
}

int
main(void)
{
	dispatch_queue_t queue = dispatch_queue_create("network-path-test", DISPATCH_QUEUE_SERIAL);
	nw_path_monitor_t monitor = nw_path_monitor_create();
	__block int updates = 0;
	nw_path_monitor_set_queue(monitor, queue);
	nw_path_monitor_set_update_handler(monitor, ^(nw_path_t path) {
		if (updates++ > 0)
			return;
		__block int interfaces = 0;
		nw_path_enumerate_interfaces(path, ^bool(nw_interface_t interface) {
			printf("interface: %s (type %d, index %u)\n", nw_interface_get_name(interface),
			    (int)nw_interface_get_type(interface), nw_interface_get_index(interface));
			interfaces++;
			return true;
		});
		check(nw_path_get_status(path) == nw_path_status_satisfied, "the path is satisfied");
		check(interfaces >= 1, "the path has at least one interface");
		check(nw_path_uses_interface_type(path, nw_interface_type_wired) ||
		    nw_path_uses_interface_type(path, nw_interface_type_wifi) ||
		    nw_path_uses_interface_type(path, nw_interface_type_other),
		    "the path uses an interface type");
		nw_path_monitor_cancel(monitor);
	});
	nw_path_monitor_set_cancel_handler(monitor, ^{
		check(1, "cancel called the cancel handler");
		nw_release(monitor);
		printf("network-path-test: %d passed, %d failed\n", passed, failed);
		exit(failed ? 1 : 0);
	});
	nw_path_monitor_start(monitor);
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC), queue, ^{
		check(0, "the monitor answered within 15 seconds");
		printf("network-path-test: %d passed, %d failed\n", passed, failed);
		exit(1);
	});
	dispatch_main();
}
