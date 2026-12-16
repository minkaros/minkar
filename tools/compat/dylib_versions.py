#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions
# are met:
# 1. Redistributions of source code must retain the above copyright
#    notice, this list of conditions and the following disclaimer.
# 2. Redistributions in binary form must reproduce the above copyright
#    notice, this list of conditions and the following disclaimer in the
#    documentation and/or other materials provided with the distribution.
#
# THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
# ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
# IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
# ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
# FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
# DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
# OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
# HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
# LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
# OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
# SUCH DAMAGE.

"""The system libraries an app's binaries load, against the tree's.

  dylib_versions.py --sysroot DIR [--missing] BUNDLE...

Reads the load commands of every Mach-O file in each app bundle (its
x86_64 slice): the libraries under /System/Library and /usr/lib it links,
how (required, weak, re-exported, upward), and the compatibility version
it was linked against, the lowest dyld may load. Compares each with the
library of the same path under DIR (its LC_ID_DYLIB) and prints one line
for each library whose compatibility version is below what an app asks
for; with --missing, also one for each library DIR does not have.

Only the load commands are read: no symbols, strings or code.
"""

import argparse
import os
import struct
import sys

LC_ID_DYLIB = 0xd
KINDS = {0xc: 'required', 0x80000018: 'weak', 0x8000001f: 'reexport',
         0x80000023: 'upward', 0x20: 'lazy'}
X86_64 = 0x01000007
SYSTEM = ('/System/Library/', '/usr/lib/')


def version(v):
    return '%d.%d.%d' % (v >> 16, (v >> 8) & 0xff, v & 0xff)


def _slice(f):
    """The offset of the x86_64 image in an open file, or None."""
    f.seek(0)
    head = f.read(8)
    if len(head) < 8:
        return None
    magic = struct.unpack('>I', head[:4])[0]
    if magic in (0xcafebabe, 0xcafebabf):
        n = struct.unpack('>I', head[4:8])[0]
        size = 20 if magic == 0xcafebabe else 32
        table = f.read(n * size)
        for i in range(n):
            e = table[i * size:(i + 1) * size]
            if struct.unpack('>I', e[:4])[0] == X86_64:
                return struct.unpack('>I', e[8:12])[0] if size == 20 else \
                    struct.unpack('>Q', e[8:16])[0]
        return None
    if struct.unpack('<I', head[:4])[0] == 0xfeedfacf and struct.unpack('<I', head[4:8])[0] == X86_64:
        return 0
    return None


def load_commands(path):
    """(command, name, compatibility, current) for each dylib command."""
    try:
        f = open(path, 'rb')
    except OSError:
        return []
    with f:
        base = _slice(f)
        if base is None:
            return []
        f.seek(base)
        hdr = f.read(32)
        ncmds, sizeofcmds = struct.unpack('<II', hdr[16:24])
        data = f.read(sizeofcmds)
    out, off = [], 0
    for _ in range(ncmds):
        if off + 8 > len(data):
            break
        cmd, size = struct.unpack('<II', data[off:off + 8])
        if size < 8:
            break
        if cmd in KINDS or cmd == LC_ID_DYLIB:
            noff, _, cur, compat = struct.unpack('<IIII', data[off + 8:off + 24])
            name = data[off + noff:off + size].split(b'\0', 1)[0].decode('utf-8', 'replace')
            out.append((cmd, name, compat, cur))
        off += size
    return out


def macho_files(bundle):
    for d, dirs, files in os.walk(bundle):
        for n in files:
            p = os.path.join(d, n)
            if os.path.islink(p):
                continue
            try:
                with open(p, 'rb') as f:
                    magic = f.read(4)
            except OSError:
                continue
            if magic in (b'\xca\xfe\xba\xbe', b'\xcf\xfa\xed\xfe'):
                yield p


def requirements(bundle):
    """Library path -> dict(compat, by, kinds): the highest compatibility
    version any of the bundle's binaries asks for, the binary that asks,
    and how it is linked (a library required by one binary is required)."""
    need = {}
    for p in macho_files(bundle):
        for cmd, name, compat, _ in load_commands(p):
            if cmd == LC_ID_DYLIB or not name.startswith(SYSTEM):
                continue
            e = need.setdefault(name, dict(compat=0, by=None, kinds=set()))
            e['kinds'].add(KINDS[cmd])
            if compat > e['compat'] or e['by'] is None:
                e['compat'], e['by'] = max(compat, e['compat']), os.path.relpath(p, bundle)
    return need


def tree_version(sysroot, name):
    """The compatibility version of the tree's library at NAME, or None."""
    for cmd, _, compat, _ in load_commands(os.path.join(sysroot, name.lstrip('/'))):
        if cmd == LC_ID_DYLIB:
            return compat
    return None


def check(sysroot, app, bundle, missing=False):
    """Lines saying where the app asks for more than the tree has."""
    lines = []
    for name, e in sorted(requirements(bundle).items()):
        have = tree_version(sysroot, name)
        if have is None:
            if missing:
                lines.append('%s: %s not in the tree (%s)' % (app, name, '+'.join(sorted(e['kinds']))))
        elif have < e['compat']:
            lines.append('%s asks for %s compatibility version %s (%s); the tree has %s' % (
                app, name, version(e['compat']), e['by'], version(have)))
    return lines


def short_name(name):
    """A library's name as the pages give it: a framework's name (private
    ones marked), else the file's name."""
    for top, mark in (('/System/Library/Frameworks/', ''),
                      ('/System/Library/PrivateFrameworks/', ' (private)')):
        if name.startswith(top) and '.framework/' in name:
            return name[len(top):].split('.framework/', 1)[0] + mark
    return os.path.basename(name)


def missing_required(sysroot, bundle):
    """The system libraries the bundle's binaries require (not only weakly)
    that the tree does not have, by short name."""
    return sorted({short_name(n) for n, e in requirements(bundle).items()
                   if e['kinds'] - {'weak'} and tree_version(sysroot, n) is None},
                  key=str.lower)


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument('--sysroot', required=True)
    p.add_argument('--missing', action='store_true')
    p.add_argument('bundles', nargs='+')
    args = p.parse_args(argv)
    found = []
    for b in args.bundles:
        found += check(args.sysroot, os.path.basename(b.rstrip('/')), b, args.missing)
    for line in found:
        print(line)
    return 1 if found else 0


if __name__ == '__main__':
    sys.exit(main())
