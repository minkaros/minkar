/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Minkar has no lockdown mode: its state is always off, and the calls
 * that would turn it on or off do nothing (<sys/lockdown_mode.h>).
 */

#include <sys/lockdown_mode.h>

int
get_lockdown_mode_state(void)
{
	return 0;
}

void
enable_lockdown_mode(void)
{
}

void
disable_lockdown_mode(void)
{
}
