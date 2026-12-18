#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# getters-to-properties.py HEADER...: declares an Objective-C class's
# accessors as properties, so that Swift imports them as properties (as the
# public documentation declares them) and not as methods. In every
# @interface (class or category; protocols are left alone), an instance
# method with no arguments that returns a value becomes
#     @property (attributes) Type name;
# readwrite if the header declares its setter (setName:), readonly if not;
# isName becomes `getter=isName` on `name`. Object types are strong (copy
# for NSString), delegate, dataSource and target assign. Left as methods:
# names already declared as properties, private names (_x), and methods
# that act rather than read (SKIP, from the documentation). The accessors
# stay the class's own methods: nothing is synthesized (checked by building
# with -Wobjc-missing-property-synthesis).
import re, sys

# Headers whose accessors Swift imports as methods, as documented (the
# NSAccessibility protocol: accessibilityLabel(), setAccessibilityLabel(_:)).
SKIP_HEADERS = {'NSAccessibility.h', 'NSAccessibilityProtocols.h'}

SKIP = {
    'init', 'copy', 'mutableCopy', 'retain', 'release', 'autorelease', 'dealloc',
    'becomeFirstResponder', 'resignFirstResponder', 'runModal', 'commitEditing',
    'lockFocusIfCanDraw', 'makeBackingLayer', 'shouldDrawColor', 'gState',
    'validateEditing', 'abortEditing', 'currentEditor', 'selectedTag',
    'nextEvent', 'sendActionOn', 'performClick', 'tryToPerform',
    'sizeToFit', 'center', 'close', 'display', 'update', 'reset',
    'makeKeyWindow', 'makeMainWindow', 'orderOut', 'orderFront', 'orderBack',
    'runModalSession', 'stopModal', 'abortModal', 'run', 'stop', 'terminate',
    'deminiaturize', 'miniaturize', 'zoom', 'performZoom', 'toggleToolbarShown',
    'cancelOperation', 'selectAll', 'deselectAll', 'reloadData', 'tile',
    'noteNumberOfRowsChanged', 'invalidate', 'flush', 'lockFocus', 'unlockFocus',
    'popUpContextMenu', 'allocWithZone', 'hash', 'description', 'debugDescription',
    'classForCoder', 'awakeFromNib', 'windowController',
    'restoreGraphicsState', 'saveGraphicsState',
    'enclosingMenuItem', 'sendAction', 'draw', 'hide', 'unhide', 'play', 'pause',
    'resume', 'forceTerminate', 'runOperation', 'closeAllDocuments',
    'setOnMouseEntered', 'setOnMouseExited', 'createCustomInstance',
    'createContext', 'clearContents', 'URLsFromRunningOpenPanel',
    'fileSystemChanged', 'userDefaultsChanged',
}
REF = {'delegate', 'dataSource', 'target'}
CLASSES = set()

def load_classes(roots):
    import os
    for r in roots:
        for d, _, fs in os.walk(r):
            for f in fs:
                if f.endswith('.h'):
                    try: t = open(os.path.join(d, f), errors='replace').read()
                    except OSError: continue
                    CLASSES.update(re.findall(r'^@interface\s+(\w+)\s*[:(]', t, re.M))
                    for c in re.findall(r'^@class\s+([^;]+);', t, re.M):
                        CLASSES.update(x.strip() for x in c.split(','))

def convert(text):
    lines = text.split('\n')
    props = set(re.findall(r'^@property[^;\n]*?\b(\w+)\s*;', text, re.M))
    # a setter takes one argument: setName:(Type)value;
    setters = set(re.findall(r'^- ?\(void\) ?set([A-Z]\w*):\s*(?:\([^)]*\))?\s*\w+\s*;', text, re.M))
    out = []; inside = False; n = 0; cls = None
    for l in lines:
        ci = re.match(r'^@interface\s+(\w+)', l)
        if ci: cls = ci.group(1)
        # A class's shared instance (+sharedX, +defaultX, +currentX, ...): a
        # class property, as documented.
        # Any other class method with no arguments that returns the class
        # (+genericRGBColorSpace, +arrowCursor) is one too.
        cm = re.match(r'^\+ ?\((\w+) ?\*\)\s*(\w+)\s*;(.*)$', l) if inside else None
        if cm and (cm.group(2) in SKIP or re.match(r'(alloc|new|copy|init)([A-Z]|$)', cm.group(2))): cm = None
        # but not a constructor (+openPanel, +bezierPath: Swift's init()) nor a private one
        if cm and (cm.group(2).startswith('_') or 'With' in cm.group(2)
                   or cm.group(2).lower().startswith(re.sub(r'^NS', '', cm.group(1)).lower())): cm = None
        if cm and cm.group(1) == cls and cm.group(2) not in props:
            nm = cm.group(2); ro = '' if re.search(r'^\+ ?\(void\) ?set' + nm[0].upper() + nm[1:] + r':', text, re.M) else 'readonly, '
            out.append(f'@property (class, {ro}strong) {cm.group(1)} *{nm};{cm.group(3)}')
            props.add(cm.group(2)); n += 1
            continue
        if re.match(r'^@interface\b', l): inside = True
        elif re.match(r'^@protocol\b', l) and not l.rstrip().endswith(';'): inside = False
        elif re.match(r'^@end\b', l): inside = False
        m = re.match(r'^- ?\(([A-Za-z_][\w ]*?(?:<[^>]*>)?\s*\*?)\)\s*(\w+)\s*;(.*)$', l) if inside else None
        if inside and not m:
            # no return type: id
            m0 = re.match(r'^- ?(\w+)\s*;(.*)$', l)
            if m0:
                m = re.match(r'(.*)', 'id'); t0, name0, rest0 = 'id', m0.group(1), m0.group(2)
        else:
            t0 = None
        if m and t0:
            t, name, rest = t0, name0, rest0
        elif m:
            t, name, rest = m.group(1).strip(), m.group(2), m.group(3)
            if t in ('void', 'id ') or t.startswith(('instancetype', 'oneway')):
                m = None
        if m and (name in SKIP or name.startswith('_') or re.match(r'(init|new|copy|make)([A-Z]|$)', name)):
            m = None
        if m:
            if re.match(r'is[A-Z]', name):
                base = name[2].lower() + name[3:]; cap = name[2:]; getter = [f'getter={name}']
            else:
                base = name; cap = name[0].upper() + name[1:]; getter = []
            if base in props or name in props:
                m = None
        if not m:
            out.append(l); continue
        attrs = [] if cap in setters else ['readonly']
        if re.match(r'nullable\s', t):
            t = t[len('nullable'):].strip(); attrs.append('nullable')
        bare = re.sub(r'<.*>', '', re.sub(r'^__kindof\s+', '', t.rstrip('* ').strip())).strip()
        # an object: id, or a pointer to a known Objective-C class
        ptr = t == 'id' or re.match(r'id\s*<', t) is not None or (t.endswith('*') and re.sub(r'<.*>', '', t).count('*') == 1 and bare in CLASSES)
        if ptr:
            if base in REF: attrs.append('assign')
            elif bare in ('NSString', 'NSArray', 'NSDictionary', 'NSSet') and 'readonly' not in attrs: attrs.append('copy')
            else: attrs.append('strong')
        attrs += getter
        decl = t if t.endswith('*') else t + ' '
        out.append(f'@property ({", ".join(attrs)}) {decl}{base};{rest}' if attrs else f'@property {decl}{base};{rest}')
        props.add(base); n += 1
    return '\n'.join(out), n

load_classes(['/'.join(__file__.split('/')[:-3]) + '/Frameworks'])
total = 0
for p in sys.argv[1:]:
    if p.split('/')[-1] in SKIP_HEADERS: continue
    s = open(p).read(); new, n = convert(s)
    if n: open(p, 'w').write(new); total += n
print(f'getters-to-properties: {total} accessors in {len(sys.argv) - 1} headers')
