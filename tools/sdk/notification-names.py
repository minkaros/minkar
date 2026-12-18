#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# notification-names.py HEADER...: a notification name declared as
#     APPKIT_EXPORT NSString *const NSWindowDidBecomeKeyNotification;
# becomes
#     APPKIT_EXPORT NSNotificationName const NSWindowDidBecomeKeyNotification
#         NS_SWIFT_NAME(NSWindow.didBecomeKeyNotification);
# when its name starts with a class of the framework, as the public
# documentation names it in Swift (NSWindow.didBecomeKeyNotification).
# NSNotificationName is a typedef of NSString *, so C and Objective-C see
# the same declaration.
import os, re, sys

root = '/'.join(os.path.abspath(__file__).split('/')[:-3]) + '/Frameworks'
CLASSES = set()
for d, _, fs in os.walk(root):
    for f in fs:
        if f.endswith('.h'):
            try: t = open(os.path.join(d, f), errors='replace').read()
            except OSError: continue
            CLASSES.update(re.findall(r'^@interface\s+(\w+)\s*:', t, re.M))

DECL = re.compile(r'^(\w+_EXPORT|extern|FOUNDATION_EXPORT)\s+NSString\s*\*\s*const\s+(NS\w+Notification)\s*;', re.M)

def swift(name):
    best = max((c for c in CLASSES if name.startswith(c) and name[len(c):len(c)+1].isupper()), key=len, default=None)
    if not best: return None
    rest = name[len(best):]
    return f'{best}.{rest[0].lower()}{rest[1:]}'

total = 0
for p in sys.argv[1:]:
    s = open(p).read(); n = 0
    def rep(m):
        global n
        sw = swift(m.group(2))
        if not sw: return m.group(0)
        n += 1
        return f'{m.group(1)} NSNotificationName const {m.group(2)} NS_SWIFT_NAME({sw});'
    new = DECL.sub(rep, s)
    if n and not re.search(r'#import <Foundation/(Foundation|NSNotification)\.h>', new):
        # NSNotificationName comes from NSNotification.h
        new = re.sub(r'^(#import [^\n]*\n)', r'\1#import <Foundation/NSNotification.h>\n', new, count=1, flags=re.M)
    if n: open(p, 'w').write(new); total += n
print(f'notification-names: {total} notifications')
