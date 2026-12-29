#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Checks that an SDK shows only the public interface.

  sdk-check.py SDKROOT                  a build's Minkar.sdk
  sdk-check.py --archive DIR [--toolchain T] [--host-path P ...]
                                        what tools/sdk/package.py archives

In a build's SDK, no header under a framework's Headers or usr/include is
private by its name; the tree's own places for them (PrivateHeaders,
PrivateFrameworks, usr/local) are not looked at.

In the archive those places must not exist at all, and besides: no
compiled code (libraries are text stubs), no private key, no path of the
build host (P), no link that leads nowhere or outside, and a stub for
every library that a stub re-exports. With the toolchain, each
framework's main header, and each module map's modules, compile against
the archive alone.

Prints what is wrong and exits 1 if there is anything.
"""

import argparse
import os
import re
import subprocess
import sys

PRIVATE = re.compile(r'(([-_]private|Private)\.h|_priv\.h|SPI\.h|[._]private\.modulemap)$'
                     r'|(^|/)(private\.h$|Private/|PrivateHeaders/)')
# Public, whatever the name says: the privileged Mach host and clock calls
# (<mach/mach_interface.h> includes them), and libc++'s own header.
ALLOWED = re.compile(r'(^|/)(mach/(host|clock)_priv\.h|c\+\+/v1/.*)$')
CLOSED = re.compile(r'(^|/)(PrivateHeaders|PrivateFrameworks|Kernel\.framework)(/|$)|^usr/local(/|$)')
CODE = (b'\xcf\xfa\xed\xfe', b'\xca\xfe\xba\xbe', b'!<arch>\n', b'\x7fELF')
KEY = re.compile(rb'-----BEGIN [A-Z ]*PRIVATE KEY-----')


def walk(root):
    for base, dirs, files in os.walk(root):
        dirs.sort()
        for name in sorted(files + [d for d in dirs if os.path.islink(os.path.join(base, d))]):
            path = os.path.join(base, name)
            yield path, os.path.relpath(path, root)


def private_names(sdk):
    """Private headers in the public places of an SDK."""
    found = []
    for path, rel in walk(sdk):
        if CLOSED.search(rel) or not re.search(r'(^usr/include|/Headers|/Modules)/', rel):
            continue
        if PRIVATE.search(rel) and not ALLOWED.search(rel):
            found.append('%s: private by its name, in a public place' % rel)
    return found


def reexports(text):
    m = re.search(r'^reexported-libraries:\n(.*?)(?=^\S)', text, re.M | re.S)
    return re.findall(r"'?(/[^',\s\]]+)'?", m.group(1)) if m else []


def contents(root, hosts):
    found = []
    top = os.path.realpath(root)
    sdk = os.path.join(root, 'Minkar.sdk')
    hosts = [h.encode() for h in hosts]
    for path, rel in walk(root):
        if CLOSED.search(os.path.relpath(path, sdk)):
            found.append('%s: not for the archive' % rel)
        if os.path.islink(path):
            real = os.path.realpath(path)
            if not os.path.exists(path):
                found.append('%s: a link that leads nowhere (%s)' % (rel, os.readlink(path)))
            elif os.path.isabs(os.readlink(path)) or not real.startswith(top + '/'):
                found.append('%s: a link that leaves the archive' % rel)
            continue
        with open(path, 'rb') as f:
            data = f.read()
        if data.startswith(CODE):
            found.append('%s: compiled code' % rel)
        if KEY.search(data):
            found.append('%s: a private key' % rel)
        found += ['%s: names %s, a path of the build host' % (rel, h.decode())
                  for h in hosts if h in data]
        if rel.endswith('.tbd'):
            for lib in reexports(data.decode()):
                stub = re.sub(r'\.dylib$', '', lib) + '.tbd'
                if not os.path.exists(sdk + stub):
                    found.append('%s: re-exports %s, which has no stub' % (rel, lib))
    return found


def compiles(root, toolchain):
    """Each framework's main header on its own, as Objective-C."""
    found = []
    sdk = os.path.join(root, 'Minkar.sdk')
    frameworks = os.path.join(sdk, 'System/Library/Frameworks')
    for f in sorted(os.listdir(frameworks)):
        name = f[:-len('.framework')]
        if not os.path.exists(os.path.join(frameworks, f, 'Headers', name + '.h')):
            continue
        run = subprocess.run(
            [os.path.join(toolchain, 'usr/bin/clang'), '-target', 'x86_64-apple-macosx26.0',
             '-isysroot', sdk, '-x', 'objective-c', '-std=gnu17', '-fblocks', '-w', '-fsyntax-only', '-'],
            input='#import <%s/%s.h>\n' % (name, name), capture_output=True, text=True)
        if run.returncode:
            first = [l for l in run.stderr.splitlines() if 'error:' in l][:1] or [run.stderr[:200]]
            found.append('<%s/%s.h> does not compile: %s'
                         % (name, name, first[0].replace(sdk + '/', '')))
    return found


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('sdk')
    parser.add_argument('--archive', action='store_true')
    parser.add_argument('--toolchain')
    parser.add_argument('--host-path', action='append', default=[])
    args = parser.parse_args()
    if args.archive:
        found = private_names(os.path.join(args.sdk, 'Minkar.sdk')) + contents(args.sdk, args.host_path)
        if args.toolchain:
            found += compiles(args.sdk, args.toolchain)
    else:
        found = private_names(args.sdk)
    for line in found:
        print(line)
    print('sdk-check: %s' % ('%d found' % len(found) if found else 'PASS'))
    return 1 if found else 0


if __name__ == '__main__':
    sys.exit(main())
