#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# enum-legacy-swift.py HEADER...: in each NS_ENUM / NS_OPTIONS, the old
# names kept as aliases of the current ones (NSLeftTextAlignment =
# NSTextAlignmentLeft) do not start with the type's name, so Swift finds no
# common prefix and imports every case with its full name
# (.TextAlignmentLeft instead of .left). Such an alias is marked
# NS_SWIFT_UNAVAILABLE: Swift then leaves it out of the prefix and imports
# the current names as documented. An old name with the same literal value
# as a current one (NSRadioButton = 4 beside NSButtonTypeRadio = 4) is
# marked the same way. C and Objective-C keep both names.
import re, sys

WORDS = re.compile(r'[A-Z]+(?![a-z])|[A-Z][a-z0-9]*')
ENUM = re.compile(r'typedef\s+NS_(?:ENUM|OPTIONS|CLOSED_ENUM)\s*\(\s*\w+\s*,\s*(\w+)\s*\)\s*\{(.*?)\}', re.S)
ITEM = re.compile(r'^(\s*)(\w+)(\s*)=\s*([^,/\n]*[^,/\s])\s*(,?)(.*)$')

def fix(text):
    out, pos, n = [], 0, 0
    for m in ENUM.finditer(text):
        tname, body = m.group(1), m.group(2)
        # the type's name without its last word: NSImageScaling's cases are
        # NSImageScale..., NSEventModifierFlags' NSEventModifierFlag...
        w = WORDS.findall(tname)
        stem = ''.join(w[:-1]) if len(w) > 2 else tname
        names = set(re.findall(r'^\s*(\w+)', body, re.M))
        lines = body.split('\n'); changed = False
        # the values the current names (those that start with the type's name) take
        current = {}
        for l in lines:
            im = ITEM.match(l)
            if im and im.group(2).startswith(stem):
                current.setdefault(im.group(4).strip().strip('()'), []).append(im.group(2))
        for i, l in enumerate(lines):
            im = ITEM.match(l)
            if not im or 'NS_SWIFT' in l: continue
            name, value = im.group(2), im.group(4).strip()
            target = value.strip('()')
            if name.startswith(stem):
                continue
            if target in names and target.startswith(stem):
                pass                        # NSOld = NSTypeNew
            elif name in current:
                target = current[name][0]   # NSTypeNew = NSOld
            elif target in current:
                # NSOld = 4 beside NSTypeNew = 4: of the current names with
                # that value, the one with the most words in common
                ow = set(WORDS.findall(name))
                target = max(current[target], key=lambda c: len(ow & set(WORDS.findall(c[len(stem):]))))
            else:
                continue
            lines[i] = f'{im.group(1)}{name} NS_SWIFT_UNAVAILABLE("Use {target}"){im.group(3)}= {value}{im.group(5)}{im.group(6)}'
            changed = True; n += 1
        # An old name with no current one (NSThickSquareBezelStyle) would still
        # break the prefix: it gets its Swift name (thickSquare) explicitly.
        # Only in an enum that has old and current names (some marked above).
        if any('NS_SWIFT_UNAVAILABLE' in l for l in lines):
            tw = WORDS.findall(tname)
            for i, l in enumerate(lines):
                im = ITEM.match(l)
                if not im or 'NS_SWIFT' in l or im.group(2).startswith(stem): continue
                ew = [x for x in WORDS.findall(im.group(2))[1:] if x not in tw]
                if not ew: continue
                sw = ew[0].lower() + ''.join(ew[1:]) if not ew[0].isupper() or len(ew[0]) == 1 else ew[0].lower() + ''.join(ew[1:])
                lines[i] = f'{im.group(1)}{im.group(2)} NS_SWIFT_NAME({sw}){im.group(3)}= {im.group(4).strip()}{im.group(5)}{im.group(6)}'
                changed = True; n += 1
        if changed:
            out.append(text[pos:m.start(2)]); out.append('\n'.join(lines)); pos = m.end(2)
    out.append(text[pos:])
    return ''.join(out), n

total = 0
for p in sys.argv[1:]:
    s = open(p).read(); new, n = fix(s)
    if n: open(p, 'w').write(new); total += n
print(f'enum-legacy-swift: {total} aliases')
