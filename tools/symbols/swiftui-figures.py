#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""
The three figures of an app's SwiftUI symbols (SU0b decisions, 21 Dec 2026):
of the symbols an app imports from SwiftUI.framework, how many are
implemented, how many are noisy stubs and how many are functions that only
return. Each symbol of the list (Tests/SwiftUI/<app>-imports.txt) is:

  missing      not exported by the framework;
  data         a descriptor, metadata or witness table: there with its type;
  noisy stub   a function that says it is not done (it, or a function it
               calls, calls the engine's warnOnce);
  only returns a function whose code is only a return (trivial-functions.py);
  implemented  any other function.

    python3 -B tools/symbols/swiftui-figures.py \\
        --framework ../build/sysroot/System/Library/Frameworks/SwiftUI.framework/Versions/A/SwiftUI \\
        --list Tests/SwiftUI/iTerm2-imports.txt [--verbose]

The framework is only disassembled with llvm-objdump, never run.
"""

import argparse
import importlib.util
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location(
    'trivial', os.path.join(HERE, 'trivial-functions.py'))
trivial = importlib.util.module_from_spec(spec)
spec.loader.exec_module(trivial)

CALL = re.compile(r'^(call|jmp)q?\s+.*<(.+?)(\+0x[0-9a-f]+)?>$')


def text_functions(objdump, path):
    """name -> instructions of every function in __text."""
    r = subprocess.run([objdump, '-d', '--no-show-raw-insn',
                        '--no-leading-addr', '--section=__text',
                        '--x86-asm-syntax=att', path],
                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                       universal_newlines=True, errors='replace')
    funcs, name = {}, None
    for line in r.stdout.splitlines():
        m = re.match(r'^<(.+)>:$', line.strip())
        if m:
            name = m.group(1)
            funcs[name] = []
            continue
        text = line.strip()
        if text and name is not None and not text.startswith(('Disassembly', ';')):
            funcs[name].append(re.sub(r'\s+#.*$', '', text))
    return funcs


def callees(body):
    for i in body:
        m = CALL.match(i)
        if m:
            yield m.group(2)


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--framework', required=True)
    p.add_argument('--list', required=True)
    p.add_argument('--tools', default=trivial.DEFAULT_TOOLS)
    p.add_argument('--verbose', action='store_true')
    a = p.parse_args()
    nm = os.path.join(a.tools, 'llvm-nm')
    objdump = os.path.join(a.tools, 'llvm-objdump')

    wanted = [l.strip() for l in open(a.list) if l.strip() and not l.startswith('#')]
    r = subprocess.run([nm, '-gU', '--defined-only', a.framework],
                       stdout=subprocess.PIPE, universal_newlines=True, errors='replace')
    kinds = {}
    for w in (l.split() for l in r.stdout.splitlines()):
        if len(w) == 3:
            kinds[w[2]] = w[1]
    funcs = text_functions(objdump, a.framework)

    # Functions that say they are not done: calling warnOnce, or calling
    # (two levels at most) a function that does.
    noisy = {n for n, b in funcs.items() if any('warnOnce' in c for c in callees(b))}
    for _ in range(2):
        noisy |= {n for n, b in funcs.items() if any(c in noisy for c in callees(b))}

    figures = {'implemented': 0, 'data': 0, 'noisy stub': 0, 'only returns': 0, 'missing': 0}
    for sym in wanted:
        name = '_' + sym
        if name not in kinds:
            kind = 'missing'
        elif kinds[name] != 'T' or name not in funcs:
            kind = 'data'
        elif name in noisy:
            kind = 'noisy stub'
        elif trivial.classify(funcs[name]) is not None:
            kind = 'only returns'
        else:
            kind = 'implemented'
        figures[kind] += 1
        if a.verbose:
            print('%-13s %s' % (kind, sym))
    total = len(wanted)
    print('%d implemented (%d functions, %d data), %d noisy stubs, %d only return, '
          '%d missing, of %d' % (figures['implemented'] + figures['data'],
                                 figures['implemented'], figures['data'],
                                 figures['noisy stub'], figures['only returns'],
                                 figures['missing'], total))
    return 0


if __name__ == '__main__':
    sys.exit(main())
