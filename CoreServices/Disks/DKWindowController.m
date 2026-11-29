/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "DKWindowController.h"
#import "DKDisk.h"
#include <sys/mount.h>

/* A sidebar group's header row. */
@interface DKGroupRow : NSObject
@property (nonatomic) DKGroup group;
@property (nonatomic, strong) NSMutableArray<DKDisk *> *disks;
@end

@implementation DKGroupRow
@end

/* How full a volume is: the used part in the accent colour. */
@interface DKUsageBar : NSView
@property (nonatomic) double used;      /* 0 to 1, or -1 for none */
@end

@implementation DKUsageBar

- (void)drawRect:(NSRect)dirty
{
    NSRect b = NSInsetRect([self bounds], 0.5, 0.5);
    NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:b xRadius:4 yRadius:4];

    [[NSColor controlBackgroundColor] setFill];
    [outline fill];
    if (_used > 0) {
        NSRect used = b;
        used.size.width = round(NSWidth(b) * MIN(1, _used));
        [NSGraphicsContext saveGraphicsState];
        [outline addClip];
        [[NSColor controlAccentColor] setFill];
        NSRectFill(used);
        [NSGraphicsContext restoreGraphicsState];
    }
    [[NSColor gridColor] setStroke];
    [outline stroke];
}

@end

static NSString *bytes(unsigned long long n)
{
    return [NSByteCountFormatter stringFromByteCount:(long long)n countStyle:NSByteCountFormatterCountStyleFile];
}

@interface DKWindowController () <NSOutlineViewDataSource, NSOutlineViewDelegate, NSWindowDelegate>
@end

@implementation DKWindowController {
    NSOutlineView *_sidebar;
    NSArray<DKGroupRow *> *_groups;
    NSTextField *_name, *_subtitle;
    DKUsageBar *_usage;
    NSTextField *_usageText;
    NSArray<NSTextField *> *_labels, *_values;
    NSButton *_firstAidButton, *_eraseButton, *_mountButton, *_ejectButton;
    NSTimer *_watch;
    NSString *_devices;     /* /dev's disks, to see them come and go */
    NSString *_wanted;      /* the identifier or volume to choose next */
    BOOL _busy;
}

- (instancetype)init
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 820, 520)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
        backing:NSBackingStoreBuffered defer:NO];

    if ((self = [super initWithWindow:window])) {
        [window setTitle:NSLocalizedString(@"Disks", nil)];
        [window setMinSize:NSMakeSize(620, 400)];
        [window setDelegate:self];
        [self buildViews];
        [self reload];
        [window center];
        [window setFrameAutosaveName:@"Disks"];
        [window setInitialFirstResponder:_sidebar];
        _watch = [NSTimer scheduledTimerWithTimeInterval:2 target:self selector:@selector(watch:) userInfo:nil
            repeats:YES];
    }
    return self;
}

- (NSTextField *)label:(NSString *)text frame:(NSRect)frame size:(CGFloat)size bold:(BOOL)bold
{
    NSTextField *f = [[NSTextField alloc] initWithFrame:frame];

    [f setStringValue:text];
    [f setEditable:NO];
    [f setSelectable:!bold];
    [f setBordered:NO];
    [f setDrawsBackground:NO];
    [f setFont:bold ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size]];
    return f;
}

- (NSButton *)button:(NSString *)title action:(SEL)action x:(CGFloat)x top:(CGFloat)top
{
    NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(x, top, 118, 28)];

    [b setTitle:title];
    [b setBezelStyle:NSRoundedBezelStyle];
    [b setTarget:self];
    [b setAction:action];
    [b setAutoresizingMask:NSViewMinYMargin];
    return b;
}

- (void)buildViews
{
    NSView *content = [[self window] contentView];
    NSRect b = [content bounds];
    CGFloat side = 220, left = side + 21, width = NSWidth(b) - left - 20;

    _sidebar = [[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, side, 100)];
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"name"];
    [col setWidth:side - 4];
    [col setEditable:NO];
    [_sidebar addTableColumn:col];
    [_sidebar setOutlineTableColumn:col];
    [_sidebar setHeaderView:nil];
    [_sidebar setRowHeight:20];
    [_sidebar setDataSource:self];
    [_sidebar setDelegate:self];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, side, NSHeight(b))];
    [scroll setHasVerticalScroller:YES];
    [scroll setDocumentView:_sidebar];
    [scroll setAutoresizingMask:NSViewHeightSizable];
    [content addSubview:scroll];

    CGFloat top = NSHeight(b) - 46;
    _firstAidButton = [self button:NSLocalizedString(@"First Aid", nil) action:@selector(firstAid:) x:left top:top];
    _eraseButton = [self button:NSLocalizedString(@"Erase…", nil) action:@selector(erase:) x:left + 126 top:top];
    _mountButton = [self button:NSLocalizedString(@"Unmount", nil) action:@selector(mountOrUnmount:) x:left + 252 top:top];
    _ejectButton = [self button:NSLocalizedString(@"Eject", nil) action:@selector(eject:) x:left + 378 top:top];
    for (NSButton *button in @[ _firstAidButton, _eraseButton, _mountButton, _ejectButton ])
        [content addSubview:button];

    _name = [self label:@"" frame:NSMakeRect(left, top - 46, width, 26) size:20 bold:YES];
    _subtitle = [self label:@"" frame:NSMakeRect(left, top - 66, width, 18) size:12 bold:NO];
    [_subtitle setTextColor:[NSColor secondaryLabelColor]];
    _usage = [[DKUsageBar alloc] initWithFrame:NSMakeRect(left, top - 98, width, 16)];
    _usageText = [self label:@"" frame:NSMakeRect(left, top - 120, width, 16) size:11 bold:NO];
    for (NSView *v in @[ _name, _subtitle, _usage, _usageText ]) {
        [v setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
        [content addSubview:v];
    }

    NSArray *titles = @[ NSLocalizedString(@"Mount Point:", nil), NSLocalizedString(@"Type:", nil),
        NSLocalizedString(@"Capacity:", nil), NSLocalizedString(@"Available:", nil), NSLocalizedString(@"Used:", nil),
        NSLocalizedString(@"Device:", nil), NSLocalizedString(@"Connection:", nil), NSLocalizedString(@"Writable:", nil),
        NSLocalizedString(@"UUID:", nil) ];
    NSMutableArray *labels = [NSMutableArray new], *values = [NSMutableArray new];
    for (NSUInteger i = 0; i < [titles count]; i++) {
        CGFloat y = top - 156 - 22 * i;
        NSTextField *l = [self label:titles[i] frame:NSMakeRect(left, y, 120, 17) size:12 bold:YES];
        [l setAlignment:NSRightTextAlignment];
        NSTextField *v = [self label:@"" frame:NSMakeRect(left + 128, y, width - 128, 17) size:12 bold:NO];
        [l setAutoresizingMask:NSViewMinYMargin];
        [v setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
        [content addSubview:l];
        [content addSubview:v];
        [labels addObject:l];
        [values addObject:v];
    }
    _labels = labels;
    _values = values;
}

#pragma mark The disks

- (NSString *)deviceList
{
    NSMutableArray *names = [NSMutableArray new];
    for (NSString *n in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:@"/dev" error:NULL])
        if ([n hasPrefix:@"disk"])
            [names addObject:n];
    struct statfs *mounts;
    int count = getmntinfo(&mounts, MNT_NOWAIT);
    return [NSString stringWithFormat:@"%@ %d", [[names sortedArrayUsingSelector:@selector(compare:)]
        componentsJoinedByString:@","], count];
}

/* Disks come and go (an image attached, a stick plugged in); a volume
 * mounted or unmounted elsewhere. */
- (void)watch:(NSTimer *)timer
{
    if (_busy)
        return;
    NSString *now = [self deviceList];
    if (![now isEqualToString:_devices])
        [self reload];
}

- (DKDisk *)selected
{
    id item = [_sidebar itemAtRow:[_sidebar selectedRow]];
    return [item isKindOfClass:[DKDisk class]] ? item : nil;
}

- (void)reload
{
    NSString *keep = _wanted ?: [[self selected] identifier];
    NSMutableArray *groups = [NSMutableArray new];

    _devices = [self deviceList];
    for (DKGroup g = DKGroupInternal; g <= DKGroupImages; g++) {
        DKGroupRow *row = [DKGroupRow new];
        [row setGroup:g];
        [row setDisks:[NSMutableArray new]];
        [groups addObject:row];
    }
    for (DKDisk *disk in [DKDisk allDisks])
        [[groups[[disk group]] disks] addObject:disk];
    _groups = [groups filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(DKGroupRow *r, id b) {
        return [[r disks] count] > 0;
    }]];
    [_sidebar reloadData];
    for (DKGroupRow *row in _groups) {
        [_sidebar expandItem:row];
        for (DKDisk *disk in [row disks])
            [_sidebar expandItem:disk];
    }
    /* The one chosen before, the one asked for (by identifier or volume
     * name), else the first volume. */
    NSInteger choose = -1, firstVolume = -1;
    for (NSInteger r = 0; r < [_sidebar numberOfRows]; r++) {
        id item = [_sidebar itemAtRow:r];
        if (![item isKindOfClass:[DKDisk class]])
            continue;
        if (firstVolume < 0 && ![item whole])
            firstVolume = r;
        if (keep != nil && ([[item identifier] isEqual:keep] ||
            (![item whole] && [[item info][@"VolumeName"] isEqual:keep])))
            choose = r;
    }
    if (choose >= 0 && _wanted != nil)
        _wanted = nil;
    if (choose < 0)
        choose = firstVolume >= 0 ? firstVolume : 1;
    [_sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)choose] byExtendingSelection:NO];
    [self showSelected];
}

- (void)refresh:(id)sender
{
    [self reload];
}

- (void)showSelected
{
    DKDisk *disk = [self selected];
    NSString *none = @"—";

    if (disk == nil) {
        [_name setStringValue:@""];
        [_subtitle setStringValue:@""];
        for (NSTextField *v in _values)
            [v setStringValue:@""];
        return;
    }
    NSString *mount = [disk mountPoint];
    unsigned long long size = [disk size], freeSpace = [disk freeSpace];
    [_name setStringValue:[disk displayName]];
    NSString *kind = [disk whole] ? NSLocalizedString(@"Disk", nil)
                                  : ([disk fileSystem] ?: NSLocalizedString(@"Volume", nil));
    [_subtitle setStringValue:[NSString stringWithFormat:@"%@ · %@", bytes(size), kind]];
    if (mount != nil && size > 0) {
        [_usage setUsed:(double)(size - freeSpace) / (double)size];
        [_usageText setStringValue:[NSString stringWithFormat:NSLocalizedString(@"%@ used, %@ available", nil),
            bytes(size - freeSpace), bytes(freeSpace)]];
    } else {
        [_usage setUsed:-1];
        [_usageText setStringValue:[disk whole] ? @"" : NSLocalizedString(@"Not mounted", nil)];
    }
    [_usage setHidden:mount == nil];
    [_usage setNeedsDisplay:YES];
    NSString *connection = disk.info[@"BusProtocol"] ?: (disk.parent.info[@"BusProtocol"] ?: none);
    NSArray *values = @[ mount ?: (disk.whole ? none : NSLocalizedString(@"Not mounted", nil)), kind, bytes(size),
        mount ? bytes(freeSpace) : none, mount ? bytes(size - freeSpace) : none, disk.identifier, connection,
        [disk.info[@"WritableVolume"] ?: disk.info[@"WritableMedia"] boolValue] ? NSLocalizedString(@"Yes", nil)
                                                                              : NSLocalizedString(@"No", nil),
        disk.info[@"VolumeUUID"] ?: (disk.info[@"DiskUUID"] ?: none) ];
    for (NSUInteger i = 0; i < [_values count]; i++)
        [_values[i] setStringValue:values[i]];
    [_mountButton setTitle:mount ? NSLocalizedString(@"Unmount", nil) : NSLocalizedString(@"Mount", nil)];
    [_mountButton setEnabled:!disk.whole && disk.fileSystem != nil];
    [_firstAidButton setEnabled:!disk.whole && disk.fileSystem != nil];
    [_ejectButton setEnabled:[disk ejectable]];
    [_eraseButton setEnabled:YES];
}

#pragma mark Sidebar

- (NSInteger)outlineView:(NSOutlineView *)view numberOfChildrenOfItem:(id)item
{
    if (item == nil)
        return (NSInteger)[_groups count];
    if ([item isKindOfClass:[DKGroupRow class]])
        return (NSInteger)[[item disks] count];
    return (NSInteger)[[item children] count];
}

- (id)outlineView:(NSOutlineView *)view child:(NSInteger)index ofItem:(id)item
{
    if (item == nil)
        return _groups[index];
    if ([item isKindOfClass:[DKGroupRow class]])
        return [item disks][index];
    return [item children][index];
}

- (BOOL)outlineView:(NSOutlineView *)view isItemExpandable:(id)item
{
    return [item isKindOfClass:[DKGroupRow class]] || [[item children] count] > 0;
}

- (id)outlineView:(NSOutlineView *)view objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item
{
    if ([item isKindOfClass:[DKGroupRow class]]) {
        NSArray *names = @[ NSLocalizedString(@"Internal", nil), NSLocalizedString(@"External", nil),
            NSLocalizedString(@"Disk Images", nil) ];
        return names[[item group]];
    }
    return [item displayName];
}

- (void)outlineView:(NSOutlineView *)view willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)column item:(id)item
{
    BOOL header = [item isKindOfClass:[DKGroupRow class]];
    [cell setFont:header ? [NSFont boldSystemFontOfSize:11] : [NSFont systemFontOfSize:12]];
    [cell setTextColor:header ? [NSColor secondaryLabelColor] : [NSColor textColor]];
}

- (BOOL)outlineView:(NSOutlineView *)view shouldSelectItem:(id)item
{
    return [item isKindOfClass:[DKDisk class]];
}

- (void)outlineViewSelectionDidChange:(NSNotification *)note
{
    [self showSelected];
}

#pragma mark Actions

/* diskutil or hdiutil off the main thread; then the sidebar again. */
- (void)run:(NSString *)tool arguments:(NSArray *)arguments then:(void (^)(BOOL ok, NSString *output))done
{
    _busy = YES;
    for (NSButton *b in @[ _firstAidButton, _eraseButton, _mountButton, _ejectButton ])
        [b setEnabled:NO];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSString *output = nil;
        BOOL ok = [DKDisk run:tool arguments:arguments output:&output];
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_busy = NO;
            [self reload];
            if (done != nil)
                done(ok, output);
        });
    });
}

- (void)report:(NSString *)title output:(NSString *)output
{
    NSAlert *alert = [NSAlert new];
    [alert setMessageText:title];
    NSString *last = [[[output stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
        componentsSeparatedByString:@"\n"] lastObject];
    [alert setInformativeText:last ?: @""];
    [alert addButtonWithTitle:NSLocalizedString(@"OK", nil)];
    [alert beginSheetModalForWindow:[self window] completionHandler:nil];
}

- (void)firstAid:(id)sender
{
    DKDisk *disk = [self selected];
    if (disk == nil || disk.whole)
        return;
    [self run:@"/usr/sbin/diskutil" arguments:@[ @"verifyVolume", disk.identifier ] then:^(BOOL ok, NSString *out) {
        if (ok) {
            [self report:[NSString stringWithFormat:NSLocalizedString(@"“%@” appears to be OK.", nil),
                [disk displayName]] output:out];
            return;
        }
        NSAlert *alert = [NSAlert new];
        [alert setMessageText:[NSString stringWithFormat:NSLocalizedString(@"“%@” has problems. Repair it?", nil),
            [disk displayName]]];
        [alert addButtonWithTitle:NSLocalizedString(@"Repair", nil)];
        [alert addButtonWithTitle:NSLocalizedString(@"Cancel", nil)];
        [alert beginSheetModalForWindow:[self window] completionHandler:^(NSModalResponse r) {
            if (r != NSAlertFirstButtonReturn)
                return;
            [self run:@"/usr/sbin/diskutil" arguments:@[ @"repairVolume", disk.identifier ]
                then:^(BOOL repaired, NSString *output) {
                    [self report:repaired ? NSLocalizedString(@"The volume was repaired.", nil)
                                          : NSLocalizedString(@"The volume could not be repaired.", nil)
                          output:output];
                }];
        }];
    }];
}

/* The formats Erase offers: diskutil's personality and its name. */
static NSArray *formats(void)
{
    return @[ @[ @"JHFS+", NSLocalizedString(@"Journaled HFS+", nil) ], @[ @"HFS+", NSLocalizedString(@"HFS+", nil) ],
        @[ @"ExFAT", @"ExFAT" ], @[ @"FAT32", @"MS-DOS (FAT32)" ] ];
}

- (void)erase:(id)sender
{
    DKDisk *disk = [self selected];
    if (disk == nil)
        return;
    NSAlert *alert = [NSAlert new];
    NSView *form = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 60)];
    NSTextField *nameLabel = [self label:NSLocalizedString(@"Name:", nil) frame:NSMakeRect(0, 36, 70, 17) size:12 bold:NO];
    NSTextField *name = [[NSTextField alloc] initWithFrame:NSMakeRect(76, 33, 220, 22)];
    NSTextField *formatLabel = [self label:NSLocalizedString(@"Format:", nil) frame:NSMakeRect(0, 6, 70, 17) size:12 bold:NO];
    NSPopUpButton *format = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(74, 0, 224, 26) pullsDown:NO];

    [nameLabel setAlignment:NSRightTextAlignment];
    [formatLabel setAlignment:NSRightTextAlignment];
    [name setStringValue:disk.whole ? NSLocalizedString(@"Untitled", nil) : [disk displayName]];
    for (NSArray *f in formats())
        [format addItemWithTitle:f[1]];
    for (NSView *v in @[ nameLabel, name, formatLabel, format ])
        [form addSubview:v];
    [alert setMessageText:[NSString stringWithFormat:NSLocalizedString(@"Erase “%@”?", nil), [disk displayName]]];
    [alert setInformativeText:NSLocalizedString(@"Erasing it deletes everything on it. Enter a name and choose a format.", nil)];
    [alert setAccessoryView:form];
    [alert addButtonWithTitle:NSLocalizedString(@"Erase", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Cancel", nil)];
    [[alert window] setInitialFirstResponder:name];
    [alert beginSheetModalForWindow:[self window] completionHandler:^(NSModalResponse r) {
        if (r != NSAlertFirstButtonReturn)
            return;
        NSString *volume = [[name stringValue] length] ? [name stringValue] : NSLocalizedString(@"Untitled", nil);
        NSString *personality = formats()[MAX(0, [format indexOfSelectedItem])][0];
        NSArray *args = disk.whole ? @[ @"eraseDisk", personality, volume, @"GPT", disk.identifier ]
                                   : @[ @"eraseVolume", personality, volume, disk.identifier ];
        self->_wanted = disk.whole ? disk.identifier : volume;
        [self run:@"/usr/sbin/diskutil" arguments:args then:^(BOOL ok, NSString *out) {
            if (!ok)
                [self report:NSLocalizedString(@"The disk could not be erased.", nil) output:out];
        }];
    }];
}

- (void)mountOrUnmount:(id)sender
{
    DKDisk *disk = [self selected];
    if (disk == nil || disk.whole)
        return;
    BOOL mounted = [disk mountPoint] != nil;
    _wanted = disk.identifier;
    [self run:@"/usr/sbin/diskutil" arguments:@[ mounted ? @"unmount" : @"mount", disk.identifier ]
        then:^(BOOL ok, NSString *out) {
            if (!ok)
                [self report:mounted ? NSLocalizedString(@"The volume could not be unmounted.", nil)
                                     : NSLocalizedString(@"The volume could not be mounted.", nil)
                      output:out];
        }];
}

- (void)eject:(id)sender
{
    DKDisk *disk = [self selected];
    if (disk == nil || ![disk ejectable])
        return;
    DKDisk *whole = disk.parent ?: disk;
    BOOL image = [whole group] == DKGroupImages;
    [self run:image ? @"/usr/bin/hdiutil" : @"/usr/sbin/diskutil"
        arguments:@[ image ? @"detach" : @"eject", whole.identifier ]
             then:^(BOOL ok, NSString *out) {
                 if (!ok)
                     [self report:NSLocalizedString(@"The disk could not be ejected.", nil) output:out];
             }];
}

/* A blank image: its name and size; HFS+, attached once made. */
- (void)newBlankImage:(id)sender
{
    NSSavePanel *panel = [NSSavePanel savePanel];
    NSPopUpButton *size = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(60, 4, 150, 26) pullsDown:NO];
    NSView *accessory = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 220, 34)];
    NSTextField *label = [self label:NSLocalizedString(@"Size:", nil) frame:NSMakeRect(0, 9, 54, 17) size:12 bold:NO];

    [label setAlignment:NSRightTextAlignment];
    for (NSString *s in @[ @"100 MB", @"500 MB", @"1 GB", @"4 GB" ])
        [size addItemWithTitle:s];
    [accessory addSubview:label];
    [accessory addSubview:size];
    [panel setAccessoryView:accessory];
    [panel setAllowedFileTypes:@[ @"dmg" ]];
    [panel setNameFieldStringValue:NSLocalizedString(@"Untitled.dmg", nil)];
    [panel setDirectoryURL:[NSURL fileURLWithPath:[NSHomeDirectory() stringByAppendingPathComponent:@"Desktop"]]];
    if ([panel runModal] != NSFileHandlingPanelOKButton)
        return;
    NSArray *sizes = @[ @"100m", @"500m", @"1g", @"4g" ];
    NSString *path = [[panel URL] path];
    NSString *volume = [[path lastPathComponent] stringByDeletingPathExtension];
    _wanted = volume;
    [self run:@"/usr/bin/hdiutil"
        arguments:@[ @"create", @"-size", sizes[MAX(0, [size indexOfSelectedItem])], @"-fs", @"HFS+", @"-volname",
            volume, @"-ov", path ]
        then:^(BOOL ok, NSString *out) {
            if (!ok) {
                [self report:NSLocalizedString(@"The image could not be created.", nil) output:out];
                return;
            }
            self->_wanted = volume;
            [self run:@"/usr/bin/hdiutil" arguments:@[ @"attach", path ] then:nil];
        }];
}

- (void)openDiskImage:(id)sender
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];

    [panel setAllowedFileTypes:@[ @"dmg", @"img", @"iso", @"sparseimage" ]];
    if ([panel runModal] != NSFileHandlingPanelOKButton)
        return;
    _wanted = [[[[panel URL] path] lastPathComponent] stringByDeletingPathExtension];
    [self run:@"/usr/bin/hdiutil" arguments:@[ @"attach", [[panel URL] path] ] then:^(BOOL ok, NSString *out) {
        if (!ok)
            [self report:NSLocalizedString(@"The image could not be opened.", nil) output:out];
    }];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    DKDisk *disk = [self selected];
    SEL a = [item action];

    if (_busy && a != @selector(newBlankImage:) && a != @selector(openDiskImage:))
        return a == @selector(refresh:);
    if (a == @selector(firstAid:))
        return disk != nil && !disk.whole && disk.fileSystem != nil;
    if (a == @selector(mountOrUnmount:)) {
        [item setTitle:[disk mountPoint] ? NSLocalizedString(@"Unmount", nil) : NSLocalizedString(@"Mount", nil)];
        return disk != nil && !disk.whole && disk.fileSystem != nil;
    }
    if (a == @selector(eject:))
        return [disk ejectable];
    if (a == @selector(erase:))
        return disk != nil;
    return YES;
}

@end
