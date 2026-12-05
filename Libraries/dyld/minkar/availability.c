/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * _availability_version_check, in libdyld: what @available and
 * __builtin_available ask through compiler-rt (which looks it up by name),
 * whether the system is at least the version given for its platform.
 *
 * The system's version is ProductVersion in SystemVersion.plist (the Cocoa
 * API version, 10.15 for API 19, which is not Minkar's version), encoded as
 * dyld encodes versions: major << 16 | minor << 8 | patch; 0 if unknown.
 * Versions given for other platforms do not count; with none for this one,
 * the answer is yes.
 */

#include <fcntl.h>
#include <mach-o/dyld_priv.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>

bool _availability_version_check(uint32_t count, dyld_build_version_t versions[]);

static uint32_t
minkar_system_version(void)
{
	static uint32_t version;
	static int done;
	char buf[4096];
	uint32_t v = 0;
	ssize_t n;
	int fd;

	if (__atomic_load_n(&done, __ATOMIC_ACQUIRE))
		return (version);
	fd = open("/System/Library/CoreServices/SystemVersion.plist", O_RDONLY | O_CLOEXEC);
	if (fd >= 0) {
		n = read(fd, buf, sizeof(buf) - 1);
		close(fd);
		if (n > 0) {
			const char *key, *str;

			buf[n] = '\0';
			key = strstr(buf, "<key>ProductVersion</key>");
			str = key != NULL ? strstr(key, "<string>") : NULL;
			if (str != NULL) {
				unsigned parts[3] = { 0, 0, 0 };
				const char *p = str + 8;

				for (int i = 0; i < 3; i++) {
					while (*p >= '0' && *p <= '9')
						parts[i] = parts[i] * 10 + (unsigned)(*p++ - '0');
					if (*p != '.')
						break;
					p++;
				}
				v = (parts[0] << 16) | ((parts[1] & 0xff) << 8) | (parts[2] & 0xff);
			}
		}
	}
	version = v;
	__atomic_store_n(&done, 1, __ATOMIC_RELEASE);
	return (version);
}

bool
_availability_version_check(uint32_t count, dyld_build_version_t versions[])
{
	dyld_platform_t platform = dyld_get_base_platform(dyld_get_active_platform());
	uint32_t current = minkar_system_version();

	for (uint32_t i = 0; i < count; i++) {
		if (dyld_get_base_platform(versions[i].platform) != platform)
			continue;
		return (current >= versions[i].version);
	}
	return (true);
}
