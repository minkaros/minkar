#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Generate DecompData.h and DecompDataEnums.h for fsck_hfs.

    python3 gen_decompdata.py UnicodeData-2.1.2.txt UnicodeData-3.1.0.txt \\
        vfs_utfconvdata.h OUTDIR

The build runs it (this directory's Makefile); the tables are not kept in
the tree. Its inputs:

  - the Unicode Character Database's UnicodeData.txt of Unicode 2.1.2 and
    3.1.0 (Unicode License v3, LICENSE.unicode), in unicode/; their
    SHA-256 must be the ones in INPUTS, so the rules are always the same;
  - xnu's bsd/vfs/vfs_utfconvdata.h (APSL 2.0), the tables the kernel
    orders combining marks with when it stores a name, so that fsck_hfs
    puts them in the order the kernel does. The generated files are
    derived from it: they carry its license notice, copied from it, and
    name it.

The kernel (vfs_utfconv.c) sorts each run of code units that
unicode_combinable() accepts by get_combining_class() (prioritysort); a
code unit that is not combinable ends the run, as one of class 0 does. So
a code unit's class here is its get_combining_class() when it is
combinable, and 0 when it is not: the header gives a class to some code
units it does not call combinable (U+0350-U+0357, for one), which the
kernel never moves, and fsck_hfs must not either (measured: the original
fsck_hfs leaves a name with U+0301 U+0353 as it is, and the kernel stores
it so).

This script copies nothing from that header: it reads two of its tables
at build time, in the layouts vfs_utfconv.c reads them:
  - __CFUniCharCombiningPropertyBitmap (get_combining_class): the first
    256 bytes give, for the high byte of a code unit, a page number (0:
    every class in it is 0); page n is the 256 bytes at n * 256, one class
    per low byte;
  - __CFUniCharCombiningBitmap (unicode_combinable): nothing below U+0300
    is combinable; the first 256 bytes give, for the high byte, 0 (none),
    0xFF (all) or n, and then bit (c % 8) of byte (c & 0xFF) / 8 of the 32
    bytes at 256 + (n - 1) * 32 says.

What the tables are for (CatalogCheck.c, FixDecomps): HFS Plus stores file
names decomposed, and the decomposition the file system uses changed when
it moved from Unicode 2.1 to Unicode 3.x data. fsck_hfs rewrites names
stored the old way into the new one, and puts runs of combining marks in
the canonical order. The tables hold, for each UTF-16 code unit:

  - its canonical combining class, the kernel's (0 where the kernel does
    not reorder it), and
  - at most one rewrite rule keyed on it. A rule replaces the key with two
    or three code units, or, if the key is followed by one or two given
    code units, replaces all of them with one or two.

The rules come from comparing, for every BMP character, its full canonical
decomposition in canonical order under Unicode 2.1.2 (the old stored form,
ordered by 2.1.2's classes) and under Unicode 3.1 (the new one, ordered by
the kernel's classes, as the kernel stores it). A character gives no rule
when:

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
import re
import sys

INPUTS = (
    ('UnicodeData-2.1.2.txt', '2.1.2',
     '1d05f8d8912f16b1d30ec94df31ad8458541901593f1ae6971da3f9c096d9a7a'),
    ('UnicodeData-3.1.0.txt', '3.1.0',
     '8e57884da0da3a66782b8a6332a601fccbcae9ed0060e12501aca02fa56ffecd'),
)

# Where the build takes the class table from, for the generated notice.
KERNEL_HEADER = 'Kernel/xnu/bsd/vfs/vfs_utfconvdata.h'
KERNEL_TAG = 'xnu-12377.121.6'
KERNEL_TABLE = '__CFUniCharCombiningPropertyBitmap'
KERNEL_COMBINABLE = '__CFUniCharCombiningBitmap'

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


def kernel_table(path, text, name):
    """The bytes of the array name in the header."""
    m = re.search(re.escape(name) + r'\s*\[\s*\]\s*=\s*\{(.*?)\}\s*;', text, re.S)
    if not m:
        sys.exit('%s: no %s' % (path, name))
    body = re.sub(r'/\*.*?\*/', '', m.group(1), flags=re.S)
    table = []
    for item in body.split(','):
        item = item.strip()
        if not item:
            continue
        if not re.fullmatch(r'0[xX][0-9A-Fa-f]+|[0-9]+', item):
            sys.exit('%s: %s: not a number: %r' % (path, name, item))
        table.append(int(item, 0))
    if len(table) < 256 or any(v > 255 for v in table):
        sys.exit('%s: %s: not a table of bytes' % (path, name))
    return table


def load_kernel(path):
    """(the header's leading license comment, {BMP code point: class})"""
    with open(path, encoding='utf-8') as f:
        text = f.read()
    notice = re.match(r'\s*(/\*.*?\*/)', text, re.S)
    if not notice or 'Public Source License' not in notice.group(1):
        sys.exit('%s: no license notice at the top' % path)

    prop = kernel_table(path, text, KERNEL_TABLE)
    if len(prop) % 256 or max(prop[:256]) * 256 + 256 > len(prop):
        sys.exit('%s: %s: a page past the end' % (path, KERNEL_TABLE))
    comb = kernel_table(path, text, KERNEL_COMBINABLE)
    if max(v for v in comb[:256] if v != 0xFF) * 32 + 256 > len(comb):
        sys.exit('%s: %s: a page past the end' % (path, KERNEL_COMBINABLE))

    def combinable(c):
        if c < 0x0300:
            return False
        v = comb[c >> 8]
        if v == 0xFF:
            return True
        return bool(v) and bool(comb[256 + (v - 1) * 32 + (c & 0xFF) // 8] & (1 << (c % 8)))

    classes = {}
    for c in range(0x10000):
        page = prop[c >> 8]
        if page and prop[page * 256 + (c & 0xFF)] and combinable(c):
            classes[c] = prop[page * 256 + (c & 0xFF)]
    return notice.group(1), classes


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


def order(cls, s):
    """Canonical order: stable sort of each run of nonzero classes."""
    s = list(s)
    i = 0
    while i < len(s):
        if cls(s[i]) == 0:
            i += 1
            continue
        j = i
        while j < len(s) and cls(s[j]) != 0:
            j += 1
        s[i:j] = sorted(s[i:j], key=cls)
        i = j
    return s


def excluded(c):
    return 0x2000 <= c <= 0x2FFF or 0xF900 <= c <= 0xFAFF


def action_of(kind, nmatch, nrepl):
    for i, a in enumerate(ACTIONS):
        if a[1:] == (kind, nmatch, nrepl):
            return i + 1
    return None


def rules(d2, d3, kclass):
    """{key: (action, match, replacement)}"""
    def cls2(c):
        e = d2.get(c)
        return e[0] if e else 0

    def clsk(c):
        return kclass.get(c, 0)

    out = {}
    for c in range(0x10000):
        if excluded(c):
            continue
        e2, e3 = d2.get(c), d3.get(c)
        if not ((e2 and e2[1]) or (e3 and e3[1])):
            continue
        a = order(cls2, full(d2, c)) if e2 else [c]
        b = order(clsk, full(d3, c)) if e3 else [c]
        if a == b:
            continue
        if order(cls2, [single(d2, x) for x in b]) == a:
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


def tables(d2, d3, kclass):
    R = rules(d2, d3, kclass)
    C = kclass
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
    t = dict(offset=offset, limit=limit, base=base, index=index,
             rows=rows, data=data, nrules=len(R), nclasses=len(C))
    check(t, R, C)
    return t


def check(t, R, C):
    """Every code unit, looked up as FixDecomps does, has the kernel's
    class and its rule."""
    for c in range(0x10000):
        s = (c + t['offset']) & 0xFFFF
        cl, rule = 0, None
        if s < t['limit'] and t['index'][s >> LO_BITS] >= 0:
            row = t['rows'][t['index'][s >> LO_BITS]]
            cl = row[0][s & ((1 << LO_BITS) - 1)]
            i = row[1][s & ((1 << LO_BITS) - 1)]
            if i:
                act = t['data'][i]
                n = ACTIONS[act - 1][2] + ACTIONS[act - 1][3]
                rule = (act, t['data'][i + 1:i + 1 + ACTIONS[act - 1][2]],
                        t['data'][i + 1 + ACTIONS[act - 1][2]:i + 1 + n])
        if cl != C.get(c, 0):
            sys.exit('U+%04X: class %d in the tables, %d in the kernel'
                     % (c, cl, C.get(c, 0)))
        if rule != (tuple(R[c][:1]) + (R[c][1], R[c][2]) if c in R else None):
            sys.exit('U+%04X: rule %r in the tables, %r expected'
                     % (c, rule, R.get(c)))


def c_rows(rows, fmt):
    return '\n'.join('\t{ ' + ', '.join(fmt % v for v in row) + ' },'
                     for row in rows)


def wrap(values, fmt, per):
    out = []
    for i in range(0, len(values), per):
        out.append('\t' + ', '.join(fmt % v for v in values[i:i + per]) + ',')
    return '\n'.join(out)


def header(notice, what, sums, ksum):
    lines = [
        notice,
        '',
        '/*',
        ' * SPDX-License-Identifier: APSL-2.0 AND Unicode-3.0',
        ' *',
        ' * %s' % what,
        ' *',
        ' * Generated by the build with BSD/sbin/fsck_hfs/dfalib/gen_decompdata.py,',
        ' * which explains what the tables hold; do not edit. Derived from:',
        ' *   %s (%s), the kernel\'s combining' % (KERNEL_HEADER, KERNEL_TAG),
        ' *     classes and combinable code units; Apple Public Source',
        ' *     License 2.0, its notice above.',
        ' *     SHA-256 %s' % ksum,
        ' *   The Unicode Character Database (Copyright (c) 1991-2026 Unicode,',
        ' *     Inc.; Unicode License v3, BSD/sbin/fsck_hfs/dfalib/LICENSE.unicode),',
        ' *     for the decompositions:',
    ]
    for name, version, digest in sums:
        lines.append(' *   %s (Unicode %s)' % (name, version))
        lines.append(' *     SHA-256 %s' % digest)
    lines.append(' */')
    return '\n'.join(lines) + '\n'


def main(argv):
    if len(argv) != 5:
        sys.exit(__doc__.split('\n\n')[1])
    sums = []
    for path, (name, version, digest) in zip(argv[1:3], INPUTS):
        with open(path, 'rb') as f:
            got = hashlib.sha256(f.read()).hexdigest()
        if got != digest:
            sys.exit('%s: SHA-256 %s, expected %s (%s)' % (path, got, digest, name))
        sums.append((name, version, digest))
    with open(argv[3], 'rb') as f:
        ksum = hashlib.sha256(f.read()).hexdigest()
    d2 = load(argv[1])
    d3 = load(argv[2])
    notice, kclass = load_kernel(argv[3])
    t = tables(d2, d3, kclass)
    outdir = argv[4]

    nrows = len(t['rows'])
    itype = 'int8_t' if nrows <= 127 else 'int16_t'
    rtype = 'u_int8_t' if len(t['data']) <= 255 else 'u_int16_t'

    enums = header(notice, 'Constants and actions of the decomposition tables (DecompData.h).',
                   sums, ksum)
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

    data = header(notice, 'Decomposition tables for FixDecomps (CatalogCheck.c).', sums, ksum)
    data += '\n#ifndef _DECOMPDATA_H_\n#define _DECOMPDATA_H_\n\n'
    data += ('/* %d rows, %d rules, %d code units with a combining class. */\n\n'
             % (nrows, t['nrules'], t['nclasses']))
    data += ('/* Row of each block of 16 shifted code units, or -1. */\n'
             'static const %s classAndReplIndex[kShiftUniCharLimit >> kLoFieldBitSize] = {\n'
             % itype)
    data += wrap(t['index'], '%3d', 12) + '\n};\n\n'
    data += ('/* Canonical combining class (the kernel\'s) of each code unit. */\n'
             'static const u_int8_t combClassRanges[][1 << kLoFieldBitSize] = {\n')
    data += c_rows([r[0] for r in t['rows']], '%3d') + '\n};\n\n'
    data += ('/* Index in replaceData of the rule keyed on each code unit, or 0. */\n'
             'static const %s replaceRanges[][1 << kLoFieldBitSize] = {\n' % rtype)
    data += c_rows([r[1] for r in t['rows']], '%3d') + '\n};\n\n'
    data += ('/* Rules: action, code units to match after the key, replacement. */\n'
             'static const u_int16_t replaceData[] = {\n')
    data += wrap(t['data'], '0x%04X', 8) + '\n};\n\n#endif /* !_DECOMPDATA_H_ */\n'

    # Written whole, then renamed: an interrupted build leaves no half file.
    for name, text in (('DecompDataEnums.h', enums), ('DecompData.h', data)):
        path = os.path.join(outdir, name)
        with open(path + '.tmp', 'w') as f:
            f.write(text)
        os.replace(path + '.tmp', path)


if __name__ == '__main__':
    main(sys.argv)
