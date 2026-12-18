#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# informal-protocols.py FRAMEWORK_DIR: AppKit declares its delegate and
# data source methods twice: as formal protocols (NSTableViewDataSource)
# and as informal ones, categories of NSObject (NSObject
# (NSTableView_dataSource)). Swift then sees those methods on every
# NSObject: a Swift delegate must mark them `override`, and its methods no
# longer satisfy the protocol. The categories below are hidden from Swift
# (#if !defined(__swift__); C and Objective-C see them as before), after
# making sure that the formal protocol declares each of their methods (a
# Swift method that satisfies no requirement is not visible to the
# Objective-C runtime, so AppKit would not find it). A protocol that does
# not exist yet is declared, with the public name, before its category.
import os, re, sys

# category -> (protocol, required: methods are @required)
MAP = {
    'NSAlertDelegate': ('NSAlertDelegate', False),
    'NSWindow_delegate': ('NSWindowDelegate', False),
    'NSColorPanel_responder': ('NSColorChanging', True),
    'NSComboBox': ('NSComboBoxDataSource', False),
    'NSFontManager_delegate': ('NSFontChanging', False),
    'NSSplitView_delegate': ('NSSplitViewDelegate', False),
    'NSControl_delegate': ('NSControlTextEditingDelegate', False),
    'NSBrowser_delegate': ('NSBrowserDelegate', False),
    'NSText_delegate': ('NSTextDelegate', False),
    'NSApplication_serviceRequest': ('NSServicesMenuRequestor', False),
    'NSApplication_notifications': ('NSApplicationDelegate', False),
    'NSApplication_delegate': ('NSApplicationDelegate', False),
    'NSDragging_destination': ('NSDraggingDestination', False),
    'NSDragging_source': ('NSDraggingSource', False),
    'NSTabView_delegate': ('NSTabViewDelegate', False),
    'NSDatePickerCellDelegate': ('NSDatePickerCellDelegate', False),
    'NSView_toolTipOwner': ('NSViewToolTipOwner', True),
    'NSOutlineView_dataSource': ('NSOutlineViewDataSource', False),
    'NSOutlineView_delegate': ('NSOutlineViewDelegate', False),
    'NSOutlineView_notifications': ('NSOutlineViewDelegate', False),
    'NSOutlineView_cellSizing': ('NSOutlineViewDelegate', False),
    'NSDrawer_delegate': ('NSDrawerDelegate', False),
    'NSComboBoxCell_dataSource': ('NSComboBoxCellDataSource', False),
    'NSTableView_dataSource': ('NSTableViewDataSource', False),
    'NSTableView_delegate': ('NSTableViewDelegate', False),
    'NSTableView_notifications': ('NSTableViewDelegate', False),
    'NSToolbar_delegate': ('NSToolbarDelegate', False),
    'NSMenu_validateItem': ('NSMenuItemValidation', True),
    'NSTextView_undoManager': ('NSTextViewDelegate', False),
    'NSTextView_delegate': ('NSTextViewDelegate', False),
    'NSTextStorage_delegate': ('NSTextStorageDelegate', False),
}

root = sys.argv[1]
files = [os.path.join(d, f) for d, _, fs in os.walk(root) for f in fs
         if f.endswith('.h') and '/Headers' not in d]
text = {p: open(p).read() for p in files}

def methods(body):
    """method declarations of an @interface/@protocol body: (selector, text)"""
    out = []
    for m in re.finditer(r'^[-+][^;{]*;', body, re.M):
        decl = m.group(0)
        sig = re.sub(r'\([^()]*(?:\([^()]*\)[^()]*)*\)', '', decl[1:])   # drop the types
        parts = re.findall(r'(\w+)\s*:', sig)
        sel = ''.join(p + ':' for p in parts) if parts else re.match(r'\s*(\w+)', sig).group(1)
        out.append((sel, decl))
    return out

def find_protocol(name):
    for p, t in text.items():
        m = re.search(r'^@protocol\s+' + name + r'\b[^;\n]*\n(.*?)^@end', t, re.M | re.S)
        if m: return p, m
    return None, None

ncat = nadd = nnew = 0
for p in files:
    for m in list(re.finditer(r'^@interface NSObject\s*\((\w+)\)\s*\n(.*?)^@end[^\n]*\n', text[p], re.M | re.S)):
        cat = m.group(1)
        if cat not in MAP: continue
        proto, required = MAP[cat]
        decls = methods(m.group(2))
        pp, pm = find_protocol(proto)
        if pp is None:
            body = '\n'.join(d for _, d in decls)
            new = (f'/* Minkar: the formal protocol of the methods below, with its public name. */\n'
                   f'@protocol {proto} <NSObject>\n' + ('' if required else '@optional\n') + body + '\n@end\n\n')
            t = text[p]; i = t.index(m.group(0))
            text[p] = t[:i] + new + t[i:]; nnew += 1
        else:
            have = {s for s, _ in methods(pm.group(1))}
            missing = [d for s, d in decls if s not in have]
            if missing:
                t = text[pp]; pm = find_protocol(proto)[1]
                add = '\n/* Minkar: also from the informal protocol. */\n@optional\n' + '\n'.join(missing) + '\n'
                text[pp] = t[:pm.end(1)] + add + t[pm.end(1):]; nadd += len(missing)
        t = text[p]; blk = re.search(r'^@interface NSObject\s*\(' + cat + r'\)\s*\n.*?^@end[^\n]*\n', t, re.M | re.S)
        text[p] = t[:blk.start()] + '#if !defined(__swift__) /* Swift sees the formal protocol */\n' + blk.group(0) + '#endif\n' + t[blk.end():]
        ncat += 1
for p, t in text.items():
    if open(p).read() != t: open(p, 'w').write(t)
print(f'informal-protocols: {ncat} categories hidden from Swift, {nnew} protocols declared, {nadd} methods added to protocols')
