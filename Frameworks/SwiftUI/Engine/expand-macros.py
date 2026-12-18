#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# expand-macros.py FILE...: expands SwiftCrossUI's two macros in place, as
# its macro plugin would (SwiftCrossUIMacrosPlugin): Minkar builds the
# engine without macro plugins.
#
# @Entry (EntryMacro.swift). In an extension of
# EnvironmentValues or AppStorageValues,
#     @Entry <attributes> var name: Type = value
# becomes a computed property over a private key type,
#     <attributes> var name: Type { get { self[`__Key_name`.self] } set { ... } }
#     struct `__Key_name`: SwiftCrossUI.EnvironmentKey { static let defaultValue: Type = value }
# (AppStorage keys use getValue/setValue and carry their name).
import re, sys

def balanced_end(text, i):
    """Index just past the expression starting at i: up to a newline at
    nesting depth zero."""
    depth = 0; q = None
    while i < len(text):
        c = text[i]
        if q:
            if c == '\\': i += 2; continue
            if c == q: q = None
        elif c == '"': q = c
        elif c in '([{': depth += 1
        elif c in ')]}':
            if depth == 0: return i
            depth -= 1
        elif c == '\n' and depth == 0: return i
        i += 1
    return i

ENTRY = re.compile(r'^([ \t]*)@Entry\s+((?:@[\w.]+(?:\([^)]*\))?\s+|\w+(?:\(\w+\))?\s+)*?)var\s+(`?\w+`?)\s*(?::\s*)?', re.M)

def kind_of(text, pos):
    ext = list(re.finditer(r'^extension\s+([\w.]+)', text[:pos], re.M))
    name = ext[-1].group(1).split('.')[-1] if ext else ''
    return {'EnvironmentValues': 'Environment', 'AppStorageValues': 'AppStorage'}.get(name)

def expand(text):
    out = []; last = 0
    for m in ENTRY.finditer(text):
        kind = kind_of(text, m.start())
        if kind is None:
            continue
        indent, mods, name = m.group(1), m.group(2), m.group(3)
        bare = name.strip('`')
        # the type, then an optional initial value
        rest_start = m.end()
        eq = None; j = rest_start; depth = 0
        end = balanced_end(text, rest_start)
        seg = text[rest_start:end]
        k = 0; d = 0; split = None
        while k < len(seg):
            c = seg[k]
            if c in '([{<': d += 1
            elif c in ')]}>': d -= 1
            elif c == '=' and d == 0 and seg[k-1:k] != '-' :
                split = k; break
            k += 1
        typ = (seg[:split] if split is not None else seg).strip()
        init = seg[split+1:].strip() if split is not None else None
        if typ.endswith('!'): typ = typ[:-1] + '?'
        tdecl = f': {typ}' if typ else ''
        if init is None:
            if not typ.endswith('?'):
                raise SystemExit(f'expand-entry: {bare} needs an initial value')
            init = 'nil'
        if kind == 'Environment':
            get, set_ = f'self[`__Key_{bare}`.self]', f'self[`__Key_{bare}`.self] = newValue'
            extra = ''
        else:
            get, set_ = f'getValue(`__Key_{bare}`.self)', f'setValue(`__Key_{bare}`.self, newValue: newValue)'
            extra = f'\n{indent}    static let name = "{bare}"'
        # Without a type the key's Value, which Swift infers from the default.
        ptype = tdecl or f': `__Key_{bare}`.Value'
        prop = (f'{indent}{mods}var {name}{ptype} {{\n'
                f'{indent}    get {{ {get} }}\n'
                f'{indent}    set {{ {set_} }}\n'
                f'{indent}}}\n'
                f'{indent}struct `__Key_{bare}`: {kind}Key {{\n'
                f'{indent}    static let defaultValue{tdecl} = {init}{extra}\n'
                f'{indent}}}')
        out.append(text[last:m.start()]); out.append(prop); last = end
    out.append(text[last:])
    return ''.join(out)

# @CastBackend<Feature>(backendGenericName: "N", returnsWidget: true)
# (CastBackendMacro.swift) on a function with a `backend` parameter: the
# body runs in an inner generic function whose backend is cast to
# `BaseAppBackend & Feature`; `widget`, if a parameter, is cast to that
# backend's Widget, and so is the result if returnsWidget is true.
CAST = re.compile(r'^([ \t]*)@CastBackend<([^>]+)>(?:\(([^)]*)\))?[ \t]*\n', re.M)

def match_close(text, i, o, c):
    depth = 0; q = None
    while i < len(text):
        ch = text[i]
        if q:
            if ch == '\\': i += 2; continue
            if ch == q: q = None
        elif ch == '"': q = ch
        elif ch == o: depth += 1
        elif ch == c:
            depth -= 1
            if depth == 0: return i
        i += 1
    raise SystemExit('expand-macros: unbalanced ' + o)

def params(plist):
    out = []; d = 0; cur = ''
    for ch in plist:
        if ch in '([<{': d += 1
        if ch in ')]>}': d -= 1
        if ch == ',' and d == 0: out.append(cur); cur = ''
        else: cur += ch
    if cur.strip(): out.append(cur)
    res = []
    for p in out:
        head, _, typ = p.partition(':')
        names = head.split()
        res.append((names[-1] if names else '', typ.strip()))
    return res

def expand_cast(text):
    n = 0
    while True:
        m = CAST.search(text)
        if not m: return text, n
        indent, feature, args = m.group(1), m.group(2).strip(), m.group(3) or ''
        gname = re.search(r'backendGenericName:\s*"(\w+)"', args)
        gname = gname.group(1) if gname else f'__NewBackend{n}'
        rw = bool(re.search(r'returnsWidget:\s*true', args))
        fstart = m.end()
        po = text.index('(', text.index('func', fstart))
        pc = match_close(text, po, '(', ')')
        ps = params(text[po+1:pc])
        bo = text.index('{', pc)
        sig_tail = text[pc+1:bo]
        ret = re.search(r'->\s*(.+?)\s*(where\b.*)?$', sig_tail.strip(), re.S)
        rtype = ret.group(1).strip() if ret else None
        bc = match_close(text, bo, '{', '}')
        body = text[bo+1:bc]
        btype = dict(ps).get('backend')
        if btype is None: raise SystemExit('expand-macros: @CastBackend without backend')
        wcast = f'let widget = widget as! {gname}.Widget\n' if 'widget' in dict(ps) else ''
        rclause = f' -> {gname}.Widget' if rw else (f' -> {rtype}' if rtype else '')
        rcast = f' as! {rtype}' if rw else ''
        inner = f'__castBackend{n}'; cast = f'__castedBackend{n}'
        new = (f'{{\n{indent}    func {inner}<{gname}: BaseAppBackend & {feature}>(_ backend: {gname}){rclause} {{\n'
               f'{indent}        {wcast}{body}\n{indent}    }}\n'
               f'{indent}    guard let {cast} = backend as? any BaseAppBackend & {feature} else {{\n'
               f'{indent}        fatalError("\'\\({btype}.self)\' does not implement \'{feature}\'")\n'
               f'{indent}    }}\n'
               f'{indent}    return {inner}({cast}){rcast}\n{indent}}}')
        text = text[:m.start()] + text[m.end():bo] + new + text[bc+1:]
        n += 1

for p in sys.argv[1:]:
    s = open(p).read(); n = expand(s); n, _ = expand_cast(n)
    if n != s: open(p, 'w').write(n)
