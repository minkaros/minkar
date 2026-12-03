#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# test-expand.sh: expand.py's two headers for dyld, compiled with the
# host's compiler against xnu's mach-o/loader.h: the version sets in order,
# and a few values as LC_BUILD_VERSION encodes them.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/dyld" "$work/mach-o"
python3 "$here/expand.py" "$here/templates/VersionMap.h" "$work/dyld/VersionMap.h"
python3 "$here/expand.py" "$here/templates/dyld_version_defines.h" "$work/mach-o/dyld_version_defines.h"
python3 "$here/expand.py" "$here/templates/for_dyld_priv.inc" "$work/for_dyld_priv.inc"
python3 "$here/expand.py" "$here/templates/AvailabilityInternalPrivate.h" "$work/AvailabilityInternalPrivate.h"
grep -q '^#define SPI_AVAILABLE(...) ' "$work/AvailabilityInternalPrivate.h"
grep -q '^#define SPI_AVAILABLE_END ' "$work/AvailabilityInternalPrivate.h"
if python3 "$here/expand.py" "$here/templates/Availability.h" "$work/x.h" 2> /dev/null; then
	echo "test-expand: an unknown directive was expanded" >&2; exit 1
fi
grep '^#define PLATFORM_' "$here/../xnu/EXTERNAL_HEADERS/mach-o/loader.h" > "$work/platforms.h"
cat > "$work/t.cpp" <<'EOT'
#include <stdint.h>
#include <stdio.h>
#include "platforms.h"
typedef uint32_t dyld_platform_t;
typedef struct { dyld_platform_t platform; uint32_t version; } dyld_build_version_t;
#include <mach-o/dyld_version_defines.h>
#include <dyld/VersionMap.h>
#define CHECK(c) do { if (!(c)) { printf("FAIL %s\n", #c); return 1; } } while (0)
int main() {
	size_t n = sizeof(dyld3::sVersionMap) / sizeof(dyld3::sVersionMap[0]);
	for (size_t i = 1; i < n; i++) {
		CHECK(dyld3::sVersionMap[i].set > dyld3::sVersionMap[i - 1].set);
		CHECK(dyld3::sVersionMap[i].macos >= dyld3::sVersionMap[i - 1].macos);
		CHECK(dyld3::sVersionMap[i].ios >= dyld3::sVersionMap[i - 1].ios);
	}
	CHECK(DYLD_MACOSX_VERSION_10_15 == 0x000a0f00);
	CHECK(DYLD_MACOSX_VERSION_26_0 == 0x001a0000);
	CHECK(DYLD_MACOSX_VERSION_11_00 == DYLD_MACOSX_VERSION_11_0);
	CHECK(dyld_platform_version_macOS_10_13_2.version == 0x000a0d02);
	CHECK(dyld_platform_version_macOS_10_13_2.platform == PLATFORM_MACOS);
	CHECK(dyld_fall_2025_os_versions.platform == 0xffffffff);
	CHECK(dyld_fall_2025_os_versions.version > dyld_spring_2025_os_versions.version);
	for (size_t i = 0; i < n; i++)
		if (dyld3::sVersionMap[i].set == dyld_fall_2019_os_versions.version)
			CHECK(dyld3::sVersionMap[i].macos == DYLD_MACOSX_VERSION_10_15);
	printf("ok %zu sets\n", n);
	return 0;
}
EOT
c++ -std=c++17 -Wall -Werror -Wno-unused-variable -I"$work" -o "$work/t" "$work/t.cpp"
cc -std=c11 -Wall -Werror -fsyntax-only -I"$work" -include "$work/platforms.h" \
    -include stdint.h -Ddyld_platform_t=uint32_t \
    -x c - <<'EOT'
typedef struct { uint32_t platform; uint32_t version; } dyld_build_version_t;
#include <mach-o/dyld_version_defines.h>
EOT
"$work/t"
