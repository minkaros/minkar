#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Generate DecompData.h and DecompDataEnums.h for fsck_hfs.

    python3 gen_decompdata.py UnicodeData-2.1.2.txt UnicodeData-3.1.0.txt OUTDIR

The inputs are the Unicode Character Database files of those two versions
(Unicode License v3, LICENSE.unicode); their SHA-256 must be the ones in
INPUTS, so the output is always the same.

What the tables are for (CatalogCheck.c, FixDecomps): HFS Plus stores file
names decomposed, and the decomposition the file system uses changed when
it moved from Unicode 2.1 to Unicode 3.x data. fsck_hfs rewrites names
stored the old way into the new one, and puts runs of combining marks in
the canonical order. The tables hold, for each UTF-16 code unit:

  - its canonical combining class (Unicode 3.1), and
  - at most one rewrite rule keyed on it. A rule replaces the key with two
    or three code units, or, if the key is followed by one or two given
    code units, replaces all of them with one or two.

The rules come from comparing, for every BMP character, its full canonical
decomposition in canonical order under Unicode 2.1.2 (the old stored form)
and under Unicode 3.1 (the new one). A character gives no rule when:

  - the forms are equal;
  - it is in U+2000-U+2FFF or U+F900-U+FAFF, which the file system does
    not decompose (measured: names made of these characters are stored
    unchanged);
  - the forms differ only by a 2.1.2 one-to-one mapping (the old form is
    the new one with each code unit taken through its 2.1.2 one-to-one
    canonical mappings), so both are the same name to the old file system;
  - the change is not one of the five rule shapes FixDecomps knows (an old
    form of one code unit that is not the character itself, for one);
  - a rule with another meaning was already made for the same key by a
    character with a lower code point (one rule per key).

The rule's key is the last code unit the forms share before they differ,
or their first code unit when they differ from the start, or the character
itself when it had no 2.1.2 decomposition.

Layout (DecompDataEnums.h names the constants): a code unit c is first
shifted, s = (c + kShiftUniCharOffset) mod 0x10000, so the covered range
starts at 0; s >= kShiftUniCharLimit is not covered. classAndReplIndex[s >>
kLoFieldBitSize] is the index of the row for c's block of 16, or -1 when no
code unit of the block has a class or a rule. In that row, at s &
kLoFieldMask, combClassRanges has c's combining class and replaceRanges the
index in replaceData of c's rule (0: none). A rule in replaceData is the
action, the code units to match after the key, then the replacement.
"""

import hashlib
import os
import sys

INPUTS = (
    ('UnicodeData-2.1.2.txt', '2.1.2',
     '1d05f8d8912f16b1d30ec94df31ad8458541901593f1ae6971da3f9c096d9a7a'),
    ('UnicodeData-3.1.0.txt', '3.1.0',
     '8e57884da0da3a66782b8a6332a601fccbcae9ed0060e12501aca02fa56ffecd'),
)

LO_BITS = 4

# The actions, in the order of DecompDataEnums.h. Value 0 is unused, so
# replaceData[0] can be the "no rule" entry.
ACTIONS = (
    # name                                  kind    match  replacement
    ('kReplaceCurWithTwo',                  'cur',  0,     2),
    ('kReplaceCurWithThree',                'cur',  0,     3),
    ('kIfNextOneMatchesReplaceAllWithOne',  'next', 1,     1),
    ('kIfNextOneMatchesReplaceAllWithTwo',  'next', 1,     2),
    ('kIfNextTwoMatchReplaceAllWithOne',    'next', 2,     1),
)


def load(path):
    """{code point: (combining class, canonical decomposition or None)}"""
    d = {}
    with open(path, encoding='ascii') as f:
        for line in f:
            field = line.rstrip('\n').split(';')
            dm = field[5].split()
            dec = None
            if dm and not dm[0].startswith('<'):
                dec = [int(x, 16) for x in dm]
            d[int(field[0], 16)] = (int(field[3]), dec)
    return d


def full(d, c):
    e = d.get(c)
    if not e or not e[1]:
        return [c]
    out = []
    for x in e[1]:
        out += full(d, x)
    return out


def single(d, c):
    e = d.get(c)
    while e and e[1] and len(e[1]) == 1:
        c = e[1][0]
        e = d.get(c)
    return c


def cls(d, c):
    e = d.get(c)
    return e[0] if e else 0


def order(d, s):
    """Canonical order: stable sort of each run of nonzero classes."""
    s = list(s)
    i = 0
    while i < len(s):
        if cls(d, s[i]) == 0:
            i += 1
            continue
        j = i
        while j < len(s) and cls(d, s[j]) != 0:
            j += 1
        s[i:j] = sorted(s[i:j], key=lambda c: cls(d, c))
        i = j
    return s


def excluded(c):
    return 0x2000 <= c <= 0x2FFF or 0xF900 <= c <= 0xFAFF


def action_of(kind, nmatch, nrepl):
    for i, a in enumerate(ACTIONS):
        if a[1:] == (kind, nmatch, nrepl):
            return i + 1
    return None


def rules(d2, d3):
    """{key: (action, match, replacement)}"""
    out = {}
    for c in range(0x10000):
        if excluded(c):
            continue
        e2, e3 = d2.get(c), d3.get(c)
        if not ((e2 and e2[1]) or (e3 and e3[1])):
            continue
        a = order(d2, full(d2, c)) if e2 else [c]
        b = order(d3, full(d3, c)) if e3 else [c]
        if a == b:
            continue
        if order(d2, [single(d2, x) for x in b]) == a:
            continue
        if a == [c]:
            r = ('cur', a[0], [], b)
        else:
            p = 0
            while p < min(len(a), len(b)) and a[p] == b[p]:
                p += 1
            k = p - 1 if p > 0 else 0
            r = ('next', a[k], a[k + 1:], b[k:])
        act = action_of(r[0], len(r[2]), len(r[3]))
        if act is None:
            continue
        key, rule = r[1], (act, r[2], r[3])
        if key in out:
            continue
        out[key] = rule
    return out


def tables(d2, d3):
    R = rules(d2, d3)
    C = {c: cls(d3, c) for c in range(0x10000) if cls(d3, c)}
    covered = sorted(set(R) | set(C))
    base = covered[0] & ~((1 << LO_BITS) - 1)
    top = covered[-1] - base + 1
    limit = (top + (1 << LO_BITS) - 1) & ~((1 << LO_BITS) - 1)
    offset = (0x10000 - base) & 0xFFFF

    data = [0]
    where = {}
    for key in sorted(R):
        act, match, repl = R[key]
        where[key] = len(data)
        data += [act] + match + repl

    index = []
    rows = []
    for blk in range(limit >> LO_BITS):
        first = base + (blk << LO_BITS)
        cps = range(first, first + (1 << LO_BITS))
        if not any(c in R or c in C for c in cps):
            index.append(-1)
            continue
        index.append(len(rows))
        rows.append(([C.get(c, 0) for c in cps], [where.get(c, 0) for c in cps]))
    return dict(offset=offset, limit=limit, base=base, index=index,
                rows=rows, data=data, nrules=len(R))


def c_rows(rows, width, fmt):
    out = []
    for i, row in enumerate(rows):
        out.append('\t{ ' + ', '.join(fmt % v for v in row) + ' },')
    return '\n'.join(out)


def wrap(values, fmt, per):
    out = []
    for i in range(0, len(values), per):
        out.append('\t' + ', '.join(fmt % v for v in values[i:i + per]) + ',')
    return '\n'.join(out)


def header(what, sums):
    lines = [
        '/*',
        ' * SPDX-License-Identifier: BSD-2-Clause',
        ' * Copyright (c) 2026 The Minkar contributors',
        ' * Part of Minkar.',
        ' *',
        ' * %s' % what,
        ' *',
        ' * Generated by gen_decompdata.py in this directory; do not edit. It',
        ' * explains what the tables hold. Made from the Unicode Character',
        ' * Database (Copyright (c) 1991-2026 Unicode, Inc.; Unicode License v3,',
        ' * LICENSE.unicode in this directory):',
    ]
    for name, version, digest in sums:
        lines.append(' *   %s (Unicode %s)' % (name, version))
        lines.append(' *     SHA-256 %s' % digest)
    lines.append(' */')
    return '\n'.join(lines) + '\n'


def main(argv):
    if len(argv) != 4:
        sys.exit(__doc__.split('\n\n')[1])
    sums = []
    for path, (name, version, digest) in zip(argv[1:3], INPUTS):
        with open(path, 'rb') as f:
            got = hashlib.sha256(f.read()).hexdigest()
        if got != digest:
            sys.exit('%s: SHA-256 %s, expected %s (%s)' % (path, got, digest, name))
        sums.append((name, version, digest))
    d2 = load(argv[1])
    d3 = load(argv[2])
    t = tables(d2, d3)
    outdir = argv[3]

    nrows = len(t['rows'])
    itype = 'int8_t' if nrows <= 127 else 'int16_t'
    rtype = 'u_int8_t' if len(t['data']) <= 255 else 'u_int16_t'

    enums = header('Constants and actions of the decomposition tables (DecompData.h).', sums)
    enums += '\n#ifndef _DECOMPDATAENUMS_H_\n#define _DECOMPDATAENUMS_H_\n\n'
    enums += ('/* The covered code units are U+%04X to U+%04X. */\n'
              % (t['base'], t['base'] + t['limit'] - 1))
    enums += 'enum {\n'
    enums += '\tkShiftUniCharOffset\t= 0x%04X,\n' % t['offset']
    enums += '\tkShiftUniCharLimit\t= 0x%04X,\n' % t['limit']
    enums += '\tkLoFieldBitSize\t\t= %d,\n' % LO_BITS
    enums += '\tkLoFieldMask\t\t= 0x%X\n' % ((1 << LO_BITS) - 1)
    enums += '};\n\n'
    enums += '/* The first value of each rule in replaceData. */\nenum {\n'
    for i, a in enumerate(ACTIONS):
        enums += '\t%s = %d%s\n' % (a[0], i + 1, ',' if i + 1 < len(ACTIONS) else '')
    enums += '};\n\n#endif /* !_DECOMPDATAENUMS_H_ */\n'

    data = header('Decomposition tables for FixDecomps (CatalogCheck.c).', sums)
    data += '\n#ifndef _DECOMPDATA_H_\n#define _DECOMPDATA_H_\n\n'
    data += '/* %d rows, %d rules. */\n\n' % (nrows, t['nrules'])
    data += ('/* Row of each block of 16 shifted code units, or -1. */\n'
             'static const %s classAndReplIndex[kShiftUniCharLimit >> kLoFieldBitSize] = {\n'
             % itype)
    data += wrap(t['index'], '%3d', 12) + '\n};\n\n'
    data += ('/* Canonical combining class (Unicode 3.1) of each code unit. */\n'
             'static const u_int8_t combClassRanges[][1 << kLoFieldBitSize] = {\n')
    data += c_rows([r[0] for r in t['rows']], 3, '%3d') + '\n};\n\n'
    data += ('/* Index in replaceData of the rule keyed on each code unit, or 0. */\n'
             'static const %s replaceRanges[][1 << kLoFieldBitSize] = {\n' % rtype)
    data += c_rows([r[1] for r in t['rows']], 3, '%3d') + '\n};\n\n'
    data += ('/* Rules: action, code units to match after the key, replacement. */\n'
             'static const u_int16_t replaceData[] = {\n')
    data += wrap(t['data'], '0x%04X', 8) + '\n};\n\n#endif /* !_DECOMPDATA_H_ */\n'

    with open(os.path.join(outdir, 'DecompDataEnums.h'), 'w') as f:
        f.write(enums)
    with open(os.path.join(outdir, 'DecompData.h'), 'w') as f:
        f.write(data)


if __name__ == '__main__':
    main(sys.argv)
