/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "IVInspector.h"
#import "IVDocument.h"
#import <ImageIO/ImageIO.h>

@implementation IVInspector {
    NSArray<NSTextField *> *_values;
}

+ (instancetype)sharedInspector
{
    static IVInspector *shared;
    if (shared == nil)
        shared = [IVInspector new];
    return shared;
}

- (NSTextField *)label:(NSString *)text frame:(NSRect)frame bold:(BOOL)bold
{
    NSTextField *f = [[NSTextField alloc] initWithFrame:frame];

    [f setStringValue:text];
    [f setEditable:NO];
    [f setSelectable:!bold];
    [f setBordered:NO];
    [f setDrawsBackground:NO];
    [f setFont:bold ? [NSFont boldSystemFontOfSize:11] : [NSFont systemFontOfSize:11]];
    if (bold)
        [f setAlignment:NSRightTextAlignment];
    return f;
}

- (instancetype)init
{
    NSArray *titles = @[ NSLocalizedString(@"Name:", nil), NSLocalizedString(@"Type:", nil),
        NSLocalizedString(@"Dimensions:", nil), NSLocalizedString(@"Resolution:", nil),
        NSLocalizedString(@"Color Model:", nil), NSLocalizedString(@"File Size:", nil),
        NSLocalizedString(@"Frames:", nil) ];
    CGFloat rowH = 20, height = 16 + rowH * [titles count];
    NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 300, height)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSUtilityWindowMask
        backing:NSBackingStoreBuffered defer:NO];

    if ((self = [super initWithWindow:panel])) {
        NSMutableArray *values = [NSMutableArray new];
        [panel setTitle:NSLocalizedString(@"Info", nil)];
        [panel setFloatingPanel:YES];
        [panel setHidesOnDeactivate:YES];
        [panel setReleasedWhenClosed:NO];
        for (NSUInteger i = 0; i < [titles count]; i++) {
            CGFloat y = height - 8 - rowH * (i + 1);
            [[panel contentView] addSubview:[self label:titles[i] frame:NSMakeRect(8, y, 96, 16) bold:YES]];
            NSTextField *value = [self label:@"" frame:NSMakeRect(110, y, 180, 16) bold:NO];
            [[panel contentView] addSubview:value];
            [values addObject:value];
        }
        _values = values;
        [panel setFrameAutosaveName:@"ImageInspector"];
    }
    return self;
}

- (void)toggleInspector:(id)sender
{
    if ([[self window] isVisible])
        [[self window] orderOut:nil];
    else {
        [self update];
        [[self window] orderFront:nil];
    }
}

- (void)update
{
    IVDocument *doc = [[NSDocumentController sharedDocumentController] currentDocument];
    NSArray *shown;

    if (![doc isKindOfClass:[IVDocument class]] || [doc image] == NULL) {
        for (NSTextField *f in _values)
            [f setStringValue:@""];
        return;
    }
    NSDictionary *props = [doc properties];
    NSNumber *dpiW = props[(__bridge NSString *)kCGImagePropertyDPIWidth];
    NSNumber *dpiH = props[(__bridge NSString *)kCGImagePropertyDPIHeight];
    NSString *model = props[(__bridge NSString *)kCGImagePropertyColorModel];
    NSString *type = [[doc imageType] isEqual:@"public.png"] ? @"PNG"
        : [[doc imageType] isEqual:@"public.jpeg"] ? @"JPEG" : [[doc imageType] isEqual:@"public.tiff"] ? @"TIFF"
        : [[doc imageType] isEqual:@"com.compuserve.gif"] ? @"GIF" : [[doc imageType] isEqual:@"com.microsoft.bmp"] ? @"BMP"
        : [[doc imageType] isEqual:@"org.webmproject.webp"] ? @"WebP" : ([doc imageType] ?: @"");
    shown = @[ [[[doc fileURL] path] lastPathComponent] ?: @"", type,
        [NSString stringWithFormat:NSLocalizedString(@"%lu × %lu pixels", nil),
            (unsigned long)CGImageGetWidth([doc image]), (unsigned long)CGImageGetHeight([doc image])],
        dpiW ? [NSString stringWithFormat:NSLocalizedString(@"%.0f × %.0f DPI", nil), [dpiW doubleValue],
                   [(dpiH ?: dpiW) doubleValue]] : @"72 × 72 DPI",
        model ?: @"RGB",
        [NSByteCountFormatter stringFromByteCount:(long long)[doc fileSize] countStyle:NSByteCountFormatterCountStyleFile],
        [NSString stringWithFormat:@"%lu", (unsigned long)[doc frameCount]] ];
    for (NSUInteger i = 0; i < [_values count]; i++)
        [_values[i] setStringValue:shown[i]];
}

@end
