#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""expand.py TEMPLATE OUT: one of AvailabilityVersions' header templates
(templates/), its @@DIRECTIVE(...)@@ lines expanded from versions.txt.

Minkar's own expander: the vendor's generator and its data carry no
license notice and are not used (Kernel/_PROVENANCE). What each directive
writes follows from what reads it, dyld's published sources:

  VERSION_MAP()           dyld/VersionMap.h: dyld3::VersionSetEntry and
                          dyld3::sVersionMap, the version sets oldest
                          first (DyldProcessConfig.cpp, DyldAPIs.cpp).
  DYLD_HEADER_VERSIONS()  mach-o/dyld_version_defines.h and
                          for_dyld_priv.inc: DYLD_<PLATFORM>_VERSION_<X>_<Y>
                          (a release as LC_BUILD_VERSION encodes it,
                          xxxx.yy.zz in nibbles), the dyld_build_version_t
                          constants dyld_platform_version_<Platform>_<X>_<Y>,
                          and the version sets dyld_<season>_<year>_os_versions
                          ({ 0xffffffff, set }, set as VERSION_MAP numbers it).

  AVAILABILITY_MACRO_INTERFACE(NAME, IMPL[, argCount=K]
      [, scoped_availablity=TRUE])
                          NAME(...), by the number of its arguments, as
                          IMPL0 ... IMPL15 of the SDK's
                          AvailabilityInternal.h, after K leading arguments
                          (a message); scoped, NAME_BEGIN(...) inside a
                          clang attribute push and NAME_END its pop (as the
                          SDK's os/availability.h does for its API_ macros).

A set is numbered year << 16 | month << 8 | 1, by the month of its season:
its order is all dyld relies on. Any other directive is an error: its
template is not expanded yet.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# Column of versions.txt, LC_BUILD_VERSION platform, and the two spellings.
PLATFORMS = [
    ("macos", "PLATFORM_MACOS", "MACOSX", "macOS"),
    ("ios", "PLATFORM_IOS", "IOS", "iOS"),
    ("watchos", "PLATFORM_WATCHOS", "WATCHOS", "watchOS"),
    ("tvos", "PLATFORM_TVOS", "TVOS", "tvOS"),
    ("bridgeos", "PLATFORM_BRIDGEOS", "BRIDGEOS", "bridgeOS"),
    ("visionos", "PLATFORM_XROS", "VISIONOS", "visionOS"),
    ("driverkit", "PLATFORM_DRIVERKIT", "DRIVERKIT", "driverKit"),
]
# The releases named for each platform: every X.Y of these majors (Y 0-9),
# and the X.Y.Z the version sets use.
MAJORS = {
    "macos": [10] + list(range(11, 28)),
    "ios": list(range(2, 28)),
    "watchos": list(range(1, 28)),
    "tvos": list(range(9, 28)),
    "bridgeos": list(range(1, 12)),
    "visionos": list(range(1, 28)),
    "driverkit": list(range(19, 28)),
}
MACOS_10_MINORS = range(0, 17)
SEASON_MONTH = {
    "spring": 3, "late_spring": 5, "summer": 6, "late_summer": 7,
    "fall": 9, "autumn": 10, "late_fall": 11, "winter": 12,
}


def encode(version):
    parts = [int(p) for p in version.split(".")] + [0, 0]
    if parts[0] > 0xffff or parts[1] > 0xff or parts[2] > 0xff:
        raise ValueError("version out of range: " + version)
    return parts[0] << 16 | parts[1] << 8 | parts[2]


def read_sets():
    sets = []
    with open(os.path.join(HERE, "versions.txt")) as f:
        for line in f:
            line = line.split("#", 1)[0].split()
            if not line:
                continue
            name, versions = line[0], line[1:]
            if len(versions) != 6:
                raise ValueError("versions.txt: %s has %d columns" % (name, len(versions)))
            m = re.fullmatch(r"([a-z_]+)_(\d{4})", name)
            if m is None or m.group(1) not in SEASON_MONTH:
                raise ValueError("versions.txt: bad set name " + name)
            number = int(m.group(2)) << 16 | SEASON_MONTH[m.group(1)] << 8 | 1
            sets.append((name, number, dict(zip([p[0] for p in PLATFORMS], versions))))
    for a, b in zip(sets, sets[1:]):
        if b[1] <= a[1]:
            raise ValueError("versions.txt: %s is not after %s" % (b[0], a[0]))
        for column in b[2]:
            if encode(b[2][column]) < encode(a[2][column]):
                raise ValueError("versions.txt: %s goes down at %s" % (column, b[0]))
    return sets


def releases(sets):
    """For each platform, every release named, as (X_Y[_Z], encoded)."""
    out = {}
    for column, _, _, _ in PLATFORMS:
        names = set()
        for major in MAJORS[column]:
            minors = MACOS_10_MINORS if (column, major) == ("macos", 10) else range(0, 10)
            for minor in minors:
                names.add("%d.%d" % (major, minor))
        for _, _, versions in sets:
            v = versions.get(column, "0")
            if v != "0":
                names.add(v)
        out[column] = sorted(((n.replace(".", "_"), encode(n)) for n in names),
                             key=lambda r: (r[1], r[0]))
    return out


def version_map(sets):
    lines = [
        "#include <stdint.h>",
        "",
        "namespace dyld3 {",
        "",
        "struct VersionSetEntry {",
        "    uint32_t set;",
    ]
    lines += ["    uint32_t %s;" % p[0] for p in PLATFORMS if p[0] != "driverkit"]
    lines += [
        "};",
        "",
        "static const VersionSetEntry sVersionMap[] = {",
    ]
    for name, number, versions in sets:
        fields = ", ".join("0x%08x" % encode(versions[p[0]])
                           for p in PLATFORMS if p[0] != "driverkit")
        lines.append("    { 0x%08x, %s }, // %s" % (number, fields, name))
    lines += ["};", "", "} // namespace dyld3"]
    return lines


def header_versions(sets):
    lines = []
    rel = releases(sets)
    for column, _, upper, _ in PLATFORMS:
        for name, value in rel[column]:
            lines.append("#define DYLD_%-30s 0x%08x" % ("%s_VERSION_%s" % (upper, name), value))
        lines.append("")
    for column, platform, _, mixed in PLATFORMS:
        for name, value in rel[column]:
            lines.append("static const dyld_build_version_t dyld_platform_version_%s_%s = "
                         "{ .platform = %s, .version = 0x%08x };" % (mixed, name, platform, value))
        lines.append("")
    for name, number, _ in sets:
        lines.append("static const dyld_build_version_t dyld_%s_os_versions = "
                     "{ .platform = 0xffffffff, .version = 0x%08x };" % (name, number))
    return lines


def macro_interface(sets, name, impl, *options):
    count, scoped = 0, False
    for option in options:
        key, _, value = option.partition("=")
        if key == "argCount":
            count = int(value)
        elif key == "scoped_availablity" and value == "TRUE":
            scoped = True
        else:
            raise ValueError("AVAILABILITY_MACRO_INTERFACE: unknown option " + option)
    if scoped and count:
        raise ValueError("AVAILABILITY_MACRO_INTERFACE: a scoped one with arguments")
    getter = "__AVAILABILITY_INTERFACE_GET_%d" % count
    slots = ",".join("_%d" % i for i in range(16 + count))
    impls = ",".join("%s%d" % (impl, i) for i in range(15, -1, -1))
    lines = [
        "#ifndef " + getter,
        "#define %s(%s,NAME,...) NAME" % (getter, slots),
        "#endif",
    ]
    call = "%s(__VA_ARGS__,%s,0)(__VA_ARGS__)" % (getter, impls)
    if scoped:
        lines += ["#define %s_BEGIN(...) _Pragma(\"clang attribute push\") %s" % (name, call),
                  "#define %s_END _Pragma(\"clang attribute pop\")" % name]
    else:
        lines.append("#define %s(...) %s" % (name, call))
    return lines


DIRECTIVES = {
    "VERSION_MAP": version_map,
    "DYLD_HEADER_VERSIONS": header_versions,
    "AVAILABILITY_MACRO_INTERFACE": macro_interface,
}


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: expand.py TEMPLATE OUT")
    sets = read_sets()
    out = []
    with open(sys.argv[1]) as f:
        for line in f:
            m = re.search(r"@@([A-Z_]+)\((.*)\)@@", line)
            if m is None:
                out.append(line.rstrip("\n"))
                continue
            args = [a.strip() for a in m.group(2).split(",") if a.strip()]
            if m.group(1) not in DIRECTIVES:
                sys.exit("expand.py: %s: %s is not expanded yet" % (sys.argv[1], m.group(0)))
            try:
                out += DIRECTIVES[m.group(1)](sets, *args)
            except (TypeError, ValueError) as e:
                sys.exit("expand.py: %s: %s: %s" % (sys.argv[1], m.group(0), e))
    text = "\n".join(out) + "\n"
    # Written only when it changes: what includes it is not built again.
    try:
        with open(sys.argv[2]) as f:
            if f.read() == text:
                return
    except OSError:
        pass
    tmp = sys.argv[2] + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, sys.argv[2])


if __name__ == "__main__":
    main()
