#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# anonymous-enums.py HEADER...: the older declaration
#     enum { NSTrackingMouseEnteredAndExited = 0x01, ... };
#     typedef NSUInteger NSTrackingAreaOptions;
# (the typedef before or after the enum) gives Swift a type with no cases:
# the constants stay globals. It becomes
#     typedef NS_OPTIONS(NSUInteger, NSTrackingAreaOptions) { ... };
# (NS_ENUM when the values are not flags), with the same underlying type,
# so C, Objective-C and the ABI see the same thing and Swift imports the
# constants as the type's cases. An enum is paired with the adjacent typedef
# whose name shares the longest word prefix with the enum's names (at
# least one word after NS); one with no such typedef is left alone.
import re, sys

ENUM = re.compile(r'(?m)^enum\s*\{([^{}]*)\}\s*;[ \t]*\n?')
TDEF = re.compile(r'(?m)^typedef\s+(NSU?Integer)\s+(\w+)\s*;[ \t]*\n?')
FLAGS = {'NSWindowCollectionBehavior'}
# Left alone: NSWindowLevel is a typed extensible value (NSWindow.Level), and
# Swift imports NSAnimationEffect as a struct (the apps' symbols name
# __C.NSAnimationEffect as one, and the AppKit overlay's method is on it).
SKIP = {'NSWindowLevel', 'NSAnimationEffect'}

def words(n):
    return re.findall(r'[A-Z]+(?![a-z])|[A-Z][a-z0-9]*', n)

def score(tname, body):
    tw = words(tname); best = 0
    for e in re.findall(r'^\s*(\w+)', body, re.M):
        ew = words(e); k = 0
        while k < min(len(tw), len(ew)) and (tw[k] == ew[k] or tw[k].rstrip('s') == ew[k]): k += 1
        best = max(best, k)
    return best

def between(s, a, b):
    """only blank lines and comments between offsets a and b"""
    return re.fullmatch(r'(?:\s|//[^\n]*|/\*.*?\*/)*', s[a:b], re.S) is not None

def fix(s):
    enums = list(ENUM.finditer(s)); tdefs = list(TDEF.finditer(s))
    cands = []
    for e in enums:
        for t in tdefs:
            if t.group(2) in SKIP: continue
            adj = (t.end() <= e.start() and between(s, t.end(), e.start())) or \
                  (e.end() <= t.start() and between(s, e.end(), t.start()))
            if adj:
                sc = score(t.group(2), e.group(1))
                if sc >= 2: cands.append((sc, e, t))
    cands.sort(key=lambda c: -c[0])
    used_e, used_t, pairs = set(), set(), []
    for sc, e, t in cands:
        if e.start() in used_e or t.start() in used_t: continue
        used_e.add(e.start()); used_t.add(t.start()); pairs.append((e, t))
    edits = []
    for e, t in pairs:
        name, base, body = t.group(2), t.group(1), e.group(1)
        kind = 'NS_OPTIONS' if name.endswith(('Options', 'Flags', 'Mask')) or name in FLAGS or '<<' in body else 'NS_ENUM'
        edits.append((e.start(), e.end(), f'typedef {kind}({base}, {name}) {{{body}}};\n'))
        edits.append((t.start(), t.end(), ''))
    for a, b, r in sorted(edits, reverse=True):
        s = s[:a] + r + s[b:]
    return s, len(pairs)

total = 0
for p in sys.argv[1:]:
    s = open(p).read(); new, n = fix(s)
    if n: open(p, 'w').write(new); total += n
print(f'anonymous-enums: {total} enums')
