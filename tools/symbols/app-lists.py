#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Per designated app, three lists of what its binaries use from the system
and Minkar does not really provide: missing, noisy stub, only returns.

Built on the reports of symbol-inventory.py (imports.tsv, missing.tsv) and
selector-inventory.py (selectors-used.tsv, selectors-minkar.tsv), in the
same --report directory, and on the sysroot's own code: every function and
Objective-C method of its libraries is disassembled (llvm-objdump, never
run) and classified:

- noisy stub: its code calls _minkar_stub (<minkar/stub.h>: MINKAR_STUB(),
  NSUnimplementedMethod(), NSUnimplementedFunction()), found through the
  __stubs entry of that symbol, or uses MINKAR_STUB()'s once-only flag, and
  it is small (at most STUB_SIZE instructions): a larger function that does
  so does its work and has a noisy stub in one branch (an inlined helper:
  the keychain's user authentication, an algorithm compression lacks), and
  is listed as stub-branch, outside the three lists;
- only returns: its code, without the frame set-up, is only a return (of
  nothing, zero, a constant or the first argument), as trivial-functions.py
  decides.

A C symbol takes the class of the function of that name. A selector the
app sends and does not implement itself is a noisy stub when every Minkar
method of that name is one, and only returns when every one either only
returns or is a noisy stub (and one only returns); a selector with one real
method anywhere counts as implemented, so a message that reaches a stub in
the class the app actually uses is not caught here (the stub log is).

Output, in --out (default: --report):
  app-lists.tsv   app, list (missing, noisy-stub, only-returns, and
                  stub-branch outside the three), kind
                  (symbol, selector), name, library or methods
  app-lists.md    per app, the size of each list
"""

import argparse
import collections
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import importlib.util
_spec = importlib.util.spec_from_file_location('trivial', os.path.join(HERE, 'trivial-functions.py'))
trivial = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(trivial)

STUB_SIZE = 80
LABEL = re.compile(r'^<(.+)>:$')
CALL = re.compile(r'^(callq?|jmpq?)\s+0x([0-9a-f]+)\b')


def stub_addresses(objdump, path):
    """The __stubs addresses that lead to _minkar_stub."""
    r = subprocess.run([objdump, '--macho', '--indirect-symbols', path],
                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                       universal_newlines=True, errors='replace')
    found, section = set(), None
    for line in r.stdout.splitlines():
        if line.startswith('Indirect symbols for'):
            section = line
            continue
        w = line.split()
        if section and '__stubs' in section and len(w) >= 3 and w[0].startswith('0x') \
                and w[2] == '__minkar_stub':
            found.add(int(w[0], 16))
    return found


def classify_library(objdump, path):
    """{name: 'noisy' | kind of trivial body} for every labelled function."""
    stubs = stub_addresses(objdump, path)
    r = subprocess.Popen([objdump, '-d', '--no-show-raw-insn', '--no-leading-addr',
                          '--section=__text', '--x86-asm-syntax=att', path],
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                         universal_newlines=True, errors='replace')
    out, name, body, noisy = {}, None, [], False

    def close():
        if name is None:
            return
        if noisy:
            out[name] = 'noisy' if len(body) <= STUB_SIZE else 'stub-branch'
        else:
            kind = trivial.classify(body)
            if kind:
                out[name] = kind

    for line in r.stdout:
        text = line.strip()
        m = LABEL.match(text)
        if m:
            close()
            name, body, noisy = m.group(1), [], False
            continue
        if not text or name is None or text.startswith(('Disassembly', ';')):
            continue
        ins = re.sub(r'\s+#.*$', '', text)
        if 'minkar_stub' in ins:
            noisy = True
        c = CALL.match(ins)
        if c and int(c.group(2), 16) in stubs:
            noisy = True
        body.append(re.sub(r'\s+##.*$', '', ins))
    close()
    r.wait()
    return out


def read_tsv(path):
    with open(path) as f:
        rows = [l.rstrip('\n').split('\t') for l in f]
    return rows[1:]


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument('--sysroot', required=True)
    p.add_argument('--report', required=True, help='symbol and selector inventories')
    p.add_argument('--out', default=None)
    p.add_argument('--tools', default=trivial.DEFAULT_TOOLS)
    a = p.parse_args()
    out = a.out or a.report
    objdump = os.path.join(a.tools, 'llvm-objdump')
    if not os.access(objdump, os.X_OK):
        sys.exit('app-lists: %s not found (use --tools)' % objdump)

    functions, methods = {}, {}
    for lib in sorted(trivial.libraries(a.sysroot)):
        rel = '/' + os.path.relpath(lib, a.sysroot)
        for name, kind in classify_library(objdump, lib).items():
            if name[:2] in ('-[', '+['):
                methods[name] = kind
            else:
                functions.setdefault(name, (kind, rel))

    rows = set()
    for app, _binary, lib, sym, _weak in read_tsv(os.path.join(a.report, 'imports.tsv')):
        f = functions.get(sym)
        if f:
            kind = {'noisy': 'noisy-stub', 'stub-branch': 'stub-branch'}.get(f[0], 'only-returns')
            rows.add((app, kind, 'symbol', sym, lib))
    for lib, sym, apps, _weak in read_tsv(os.path.join(a.report, 'missing.tsv')):
        for app in apps.split(','):
            rows.add((app, 'missing', 'symbol', sym, lib))

    impl = {}
    for sel, meths in read_tsv(os.path.join(a.report, 'selectors-minkar.tsv')):
        impl[sel] = re.findall(r'[-+]\[[^\]]+\]', meths)
    for app, sel, by_app, by_minkar in read_tsv(os.path.join(a.report, 'selectors-used.tsv')):
        if by_app:
            continue
        if not by_minkar:
            rows.add((app, 'missing', 'selector', sel, ''))
            continue
        ms = impl.get(sel, [])
        kinds = [methods.get(m) for m in ms]
        if not ms or any(k is None or k == 'stub-branch' for k in kinds):
            continue
        listed = ' '.join(ms[:4]) + (' ...' if len(ms) > 4 else '')
        if all(k == 'noisy' for k in kinds):
            rows.add((app, 'noisy-stub', 'selector', sel, listed))
        else:
            rows.add((app, 'only-returns', 'selector', sel, listed))

    with open(os.path.join(out, 'app-lists.tsv'), 'w') as f:
        f.write('app\tlist\tkind\tname\twhere\n')
        for r in sorted(rows):
            f.write('\t'.join(r) + '\n')
    count = collections.Counter((r[0], r[1], r[2]) for r in rows)
    apps = sorted({r[0] for r in rows}, key=str.lower)
    with open(os.path.join(out, 'app-lists.md'), 'w') as f:
        f.write('| App | Missing (symbols + selectors) | Noisy stub | Only returns |\n'
                '| --- | ---: | ---: | ---: |\n')
        for app in apps:
            cell = lambda l: '%d + %d' % (count[(app, l, 'symbol')], count[(app, l, 'selector')])
            f.write('| %s | %s | %s | %s |\n' % (app, cell('missing'), cell('noisy-stub'),
                                                 cell('only-returns')))
    print('app-lists: %d functions and %d methods classified; %d entries for %d apps in %s'
          % (len(functions), len(methods), len(rows), len(apps),
             os.path.join(out, 'app-lists.md')))


if __name__ == '__main__':
    main()
