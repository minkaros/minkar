/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <IOKit/acpi/IOACPIPlatformExpert.h>: what a client of the ACPI platform
 * includes. Minkar's platform expert (ACPIPlatformExpert) is internal to
 * IOACPIFamily; clients reach ACPI through IOACPIPlatformDevice. There is
 * no IOACPIPlatformExpert class: nothing in the tree asks for one, and the
 * reference build made with the originals registers no such class either
 * (its IOKitDiagnostics list every class, IOACPIPlatformDevice among them,
 * and not this one).
 *
 * Written for Minkar in a clean room, from the header's users.
 */

#ifndef _IOKIT_IOACPIPLATFORMEXPERT_H
#define _IOKIT_IOACPIPLATFORMEXPERT_H

#include <IOKit/IOPlatformExpert.h>
#include <IOKit/acpi/IOACPITypes.h>
#include <IOKit/acpi/IOACPIPlatformDevice.h>

#endif /* _IOKIT_IOACPIPLATFORMEXPERT_H */
