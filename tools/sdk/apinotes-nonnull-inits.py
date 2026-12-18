#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# apinotes-nonnull-inits.py APINOTES HEADER...: an initializer with no
# nullability is imported by Swift as init!, and `let w = NSWindow(...)`
# then holds an Optional. The public documentation declares AppKit's
# initializers non-optional, except those that read something that may be
# missing or invalid (a file, data, an archive, a pasteboard). This adds
# NullabilityOfRet: N for the others to the framework's API notes (which
# only Swift reads, so C and Objective-C builds get no nullability
# warnings), in a Minkar block per class; selectors already noted are left
# alone. Run it again after adding initializers: it only adds what is
# missing.
import re, sys, yaml

FAILABLE = re.compile(r'Contents|Data|Coder|Pasteboard|Referencing|RTF|HTML|Doc|URL|File|(?<!bezier)Path|Nib|'
                      r'Attributes|shareContext|error|IconRef|FocusedViewRect|Serialized|PropertyList|'
                      r'Dictionary|EventRef|CGEvent|Representation|Archive|Plist|Named|'
                      r'Catalog|CGColor|BitmapImageRep|^font|^printerWith|^glyphInfo|^measurementUnit|'
                      r'^initWithColors|^initWithStartingColor')

apinotes, headers = sys.argv[1], sys.argv[2:]
text = open(apinotes).read()
doc = yaml.safe_load(text)
noted = {c['Name']: {(m['Selector'], m.get('MethodKind')) for m in c.get('Methods', [])} for c in doc.get('Classes', [])}
# noted without a nullability: the field goes into the existing entry
bare = {c['Name']: {m['Selector'] for m in c.get('Methods', []) if m.get('MethodKind') == 'Instance'
                    and 'NullabilityOfRet' not in m and 'Nullability' not in m and 'ResultType' not in m}
        for c in doc.get('Classes', [])}
complete = {}

inits = {}
for h in headers:
    cls = None
    for l in open(h, errors='replace'):
        m = re.match(r'@interface\s+(\w+)\s*[:(]', l)
        if m: cls = m.group(1); continue
        if l.startswith('@end'): cls = None; continue
        if not cls: continue
        SIG = r'(\w+(?::\s*(?:\([^)]*\))?\s*\w+(?:\s+\w+:\s*(?:\([^)]*\))?\s*\w+)*)?)\s*[;{]'
        m = re.match(r'-\s*(?:\(\s*(?:instancetype|id)\s*\))?\s*' + SIG, l)
        kind = 'Instance'
        if m and not m.group(1).startswith('init'): m = None
        if not m:
            # a class's factory: +(instancetype)bezierPathWithRect: / +(NSBezierPath *)...
            m = re.match(r'\+\s*\(\s*(?:instancetype|' + cls + r'\s*\*)\s*\)\s*' + SIG, l)
            short = re.sub(r'^NS', '', cls)
            if not m or not m.group(1).lower().startswith(short[0].lower() + short[1:].lower()[:4]): m = None
            kind = 'Class'
        if not m or 'nullable' in l or 'nonnull' in l: continue
        parts = re.findall(r'(\w+):', m.group(1))
        sel = ''.join(p + ':' for p in parts) if parts else re.match(r'\w+', m.group(1)).group(0)
        if FAILABLE.search(sel): continue
        if kind == 'Instance' and sel in bare.get(cls, set()): complete.setdefault(cls, set()).add(sel); continue
        if (sel, kind) in noted.get(cls, set()): continue
        inits.setdefault(cls, []).append((sel, kind))

def block(sels, indent):
    out = [f'{indent}# Minkar: non-optional initializers and factories, as documented.']
    for s, k in dict.fromkeys(sels):
        out += [f"{indent}- Selector: '{s}'", f'{indent}  MethodKind: {k}', f'{indent}  NullabilityOfRet: N']
    return '\n'.join(out) + '\n'

lines = text.split('\n'); total = 0
cls_start = lines.index('Classes:'); cls_end = next(i for i in range(cls_start + 1, len(lines)) if re.match(r'^[A-Z]\w*:', lines[i]))
for cls, sels in sorted(inits.items()):
    sels = [s for s in dict.fromkeys(sels)]
    if not sels: continue
    total += len(sels)
    try:
        i = next(k for k in range(cls_start, cls_end) if lines[k] == f'- Name: {cls}')
    except StopIteration:
        lines[cls_end:cls_end] = [f'- Name: {cls}', '  Methods:'] + block(sels, '  ').rstrip('\n').split('\n')
        cls_end += 2 + len(block(sels, '  ').rstrip('\n').split('\n'))
        continue
    j = i + 1
    while j < cls_end and not lines[j].startswith('- Name:') and lines[j] != '  Methods:': j += 1
    if j < cls_end and lines[j] == '  Methods:':
        add = block(sels, '  ').rstrip('\n').split('\n'); lines[j + 1:j + 1] = add
    else:
        add = ['  Methods:'] + block(sels, '  ').rstrip('\n').split('\n'); lines[i + 1:i + 1] = add
    cls_end += len(add)
for cls, sels in complete.items():
    i = next(k for k in range(cls_start, cls_end) if lines[k] == f'- Name: {cls}')
    k = i + 1
    while k < len(lines) and not lines[k].startswith('- Name:') and re.match(r'^\s', lines[k]):
        m = re.match(r"^  - Selector: '?([^']*)'?$", lines[k])
        if m and m.group(1) in sels:
            j = k + 1
            while j < len(lines) and lines[j].startswith('    '): j += 1
            lines.insert(j, '    NullabilityOfRet: N  # Minkar: non-optional, as documented')
            total += 1; cls_end += 1
        k += 1
open(apinotes, 'w').write('\n'.join(lines))
yaml.safe_load(open(apinotes))
print(f'apinotes-nonnull-inits: {total} initializers in {len(inits)} classes')
