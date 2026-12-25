/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The login window (Atlas.md, M5): loginwindow runs it, as root, when
 * nobody is logged in, and reads its answer on standard output, one line:
 * "user NAME" once a user's password is verified (OpenDirectory), or
 * "restart" or "shutdown". Sleep it does itself.
 *
 * It covers the screen with the desktop's picture, darkened a little, with
 * the date and a large clock near the top. As on the reference platform,
 * by default it lists the users (those with a UID from 500 that can log
 * in), one round picture each: clicking one asks for its password, and
 * with a single user that one is asked at once; "Other…" asks for a name
 * too. With SHOWFULLNAME set in /Library/Preferences/com.apple.loginwindow,
 * it asks for a name and a password. A wrong password shakes the fields,
 * clears the password and says so under it. Sleep, Restart and Shut Down
 * are round buttons at the bottom, unless PowerOffDisabled is set; the
 * system's version and the computer's name are in the bottom-left corner.
 * The secondary button and Control-click do nothing here: no context menu
 * anywhere, the fields' included.
 *
 * With -lock NAME it is Lock Screen: above everything, only NAME and its
 * password, and "unlock" once it is given.
 */

#import <AppKit/AppKit.h>
#import <OpenDirectory/OpenDirectory.h>
#include "KeychainTell.h"
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <os/log.h>
#include <pwd.h>

#define LOGIN_PREFS	@"/Library/Preferences/com.apple.loginwindow.plist"
#define CLOCK_DOMAIN	@"org.minkar.menuextra.clock"
#define PICTURES	@"/System/Library/Desktop Pictures"
#define PICTURE		@"Minkar-Blue-Daylight"
#define TILE_W		132
#define TILE_H		104
#define AVATAR		68
#define FIELD_W		170
#define FIELD_H		28
#define POWER_W		76
#define POWER_H		58
#define POWER		32

/* Where the user tiles' bottom edge goes on a screen of that height: the
 * tiles, the fields under them and the hint together a little under the
 * middle, clear of the clock (they were a third of the way up, low on a
 * wide screen). The fields go 112 points under it. */
static CGFloat
tilesBottom(CGFloat height)
{
    return round(height / 2 - 40);
}

/* The Atlas desktop's color (Atlas.md, visual language), under the
   picture or in its place. */
static NSColor *backgroundColor(void)
{
    return [NSColor colorWithCalibratedRed:99 / 255.0 green:130 / 255.0 blue:145 / 255.0 alpha:1];
}

static NSColor *white(CGFloat alpha)
{
    return [NSColor colorWithCalibratedWhite:1 alpha:alpha];
}

static NSDictionary *loginPreferences(void)
{
    return [NSDictionary dictionaryWithContentsOfFile:LOGIN_PREFS] ?: @{};
}

/* The desktop's first picture (Desktop_Pictures/README.md) in the size
   nearest the screen's: the same shape first (wide or ultrawide), then
   the smallest that covers it, else the largest. */
static NSImage *desktopPicture(NSScreen *screen)
{
    static const struct { NSString *path; CGFloat w, h; } sizes[] = {
        { PICTURE @".png", 1672, 941 },
        { @"High Resolution/4K-UHD/" PICTURE @"-3840x2160.jpg", 3840, 2160 },
        { @"High Resolution/5K/" PICTURE @"-5120x2880.jpg", 5120, 2880 },
        { @"High Resolution/Ultrawide-3440x1440/" PICTURE @"-3440x1440.jpg", 3440, 1440 },
        { @"High Resolution/Ultrawide-5120x2160/" PICTURE @"-5120x2160.jpg", 5120, 2160 },
    };
    CGFloat scale = [screen backingScaleFactor] ?: 1;
    CGFloat w = NSWidth([screen frame]) * scale, h = NSHeight([screen frame]) * scale;
    int best = -1;

    for (int i = 0; i < (int)(sizeof(sizes) / sizeof(sizes[0])); i++) {
        if (![[NSFileManager defaultManager] fileExistsAtPath:[PICTURES stringByAppendingPathComponent:sizes[i].path]])
            continue;
        if (best < 0) {
            best = i;
            continue;
        }
        double shape = fabs(sizes[i].w / sizes[i].h - w / h), bestShape = fabs(sizes[best].w / sizes[best].h - w / h);
        BOOL covers = sizes[i].w >= w && sizes[i].h >= h, bestCovers = sizes[best].w >= w && sizes[best].h >= h;
        if (shape < bestShape - 0.05 ||
            (fabs(shape - bestShape) <= 0.05 &&
             (covers ? !bestCovers || sizes[i].w < sizes[best].w : !bestCovers && sizes[i].w > sizes[best].w)))
            best = i;
    }
    return best < 0 ? nil :
        [[NSImage alloc] initWithContentsOfFile:[PICTURES stringByAppendingPathComponent:sizes[best].path]];
}

/* The clock in 24 hours unless the user's clock (the Date & Time pane's
   format, CLOCK_DOMAIN) says otherwise; its default is 24 hours. */
static BOOL uses24Hours(NSString *user)
{
    struct passwd *pw = user != nil ? getpwnam([user UTF8String]) : NULL;
    NSMutableArray *files = [NSMutableArray array];

    if (pw != NULL)
        [files addObject:[NSString stringWithFormat:@"%s/Library/Preferences/" CLOCK_DOMAIN @".plist", pw->pw_dir]];
    [files addObject:@"/Library/Preferences/" CLOCK_DOMAIN @".plist"];
    for (NSString *file in files) {
        NSString *format = [NSDictionary dictionaryWithContentsOfFile:file][@"DateFormat"];
        if ([format isKindOfClass:[NSString class]] && [format length])
            return [format containsString:@"H"] || [format containsString:@"k"];
    }
    return YES;
}

/* "Minkar 19.6.0", from the system's version. */
static NSString *systemName(void)
{
    NSDictionary *v = [NSDictionary dictionaryWithContentsOfFile:@"/System/Library/CoreServices/SystemVersion.plist"];
    NSString *name = v[@"ProductName"] ?: @"Minkar";
    NSString *version = v[@"ProductUserVisibleVersion"] ?: v[@"ProductVersion"];

    return version != nil ? [NSString stringWithFormat:@"%@ %@", name, version] : name;
}

static NSString *computerName(void)
{
    NSString *host = [[NSProcessInfo processInfo] hostName] ?: @"";

    return [host hasSuffix:@".local"] ? [host substringToIndex:[host length] - 6] : host;
}

static NSTextField *label(NSString *text, NSFont *font, NSColor *color)
{
    NSTextField *l = [NSTextField labelWithString:text];
    [l setFont:font];
    [l setTextColor:color];
    [l setAlignment:NSTextAlignmentCenter];
    return l;
}

/* ---- The background ----------------------------------------------------- */

@interface BackgroundView : NSView
@property (strong) NSImage *image;
@end

@implementation BackgroundView

- (void)drawRect:(NSRect)dirty
{
    NSRect bounds = [self bounds];

    [backgroundColor() setFill];
    NSRectFill(bounds);
    if (_image != nil) {
        /* Filling the screen, cut at the sides or at the top and bottom. */
        NSSize size = [_image size];
        CGFloat scale = MAX(NSWidth(bounds) / size.width, NSHeight(bounds) / size.height);
        NSRect r = NSMakeRect(NSMidX(bounds) - size.width * scale / 2, NSMidY(bounds) - size.height * scale / 2,
                              size.width * scale, size.height * scale);
        [_image drawInRect:r fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
    }
    /* From the bottom up: darker under the buttons, lighter in the
       middle, darkest under the clock, so white reads on the light sky. */
    NSGradient *shade = [[NSGradient alloc] initWithColorsAndLocations:
        [NSColor colorWithCalibratedWhite:0 alpha:0.25], 0.0,
        [NSColor colorWithCalibratedWhite:0 alpha:0.15], 0.45,
        [NSColor colorWithCalibratedWhite:0 alpha:0.40], 1.0, nil];
    [shade drawInRect:bounds angle:90];
}

@end

/* ---- A user's tile ------------------------------------------------------ */

@interface UserTile : NSView
@property (copy) NSString *userName;       /* nil: "Other…" */
@property (copy) NSString *fullName;
@property (weak) id target;
@property (assign) SEL action;
@end

@implementation UserTile

- (NSString *)initials
{
    if (_userName == nil)
        return @"…";
    NSMutableString *s = [NSMutableString string];
    for (NSString *word in [_fullName componentsSeparatedByString:@" "])
        if ([word length] > 0 && [s length] < 2)
            [s appendString:[[word substringToIndex:1] uppercaseString]];
    return s;
}

- (void)drawRect:(NSRect)dirty
{
    NSRect bounds = [self bounds];
    NSRect circle = NSMakeRect((bounds.size.width - AVATAR) / 2, bounds.size.height - AVATAR - 2, AVATAR, AVATAR);

    /* The accent color, a thin white ring, the initials in white;
       "Other…" translucent. */
    [(_userName != nil ? [NSColor controlAccentColor] : white(0.22)) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:circle] fill];
    NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(circle, 0.75, 0.75)];
    [ring setLineWidth:1.5];
    [white(0.85) setStroke];
    [ring stroke];

    NSDictionary *big = @{ NSFontAttributeName: [NSFont systemFontOfSize:26 weight:NSFontWeightMedium],
                           NSForegroundColorAttributeName: [NSColor whiteColor] };
    NSString *initials = [self initials];
    NSSize size = [initials sizeWithAttributes:big];
    [initials drawAtPoint:NSMakePoint(NSMidX(circle) - size.width / 2, NSMidY(circle) - size.height / 2)
           withAttributes:big];

    NSMutableParagraphStyle *centered = [[NSMutableParagraphStyle alloc] init];
    [centered setAlignment:NSTextAlignmentCenter];
    [centered setLineBreakMode:NSLineBreakByTruncatingTail];
    NSDictionary *label = @{ NSFontAttributeName: [NSFont systemFontOfSize:15 weight:NSFontWeightMedium],
                             NSForegroundColorAttributeName: [NSColor whiteColor],
                             NSParagraphStyleAttributeName: centered };
    NSString *name = _userName == nil ? NSLocalizedString(@"Other…", nil) : _fullName;
    /* Too long for the tile: shortened, with an ellipsis. */
    while ([name length] > 1 && [name sizeWithAttributes:label].width > bounds.size.width - 8)
        name = [[[name substringToIndex:[name length] - 2] stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]] stringByAppendingString:@"…"];
    [name drawInRect:NSMakeRect(0, 4, bounds.size.width, 22) withAttributes:label];
}

- (void)mouseDown:(NSEvent *)event
{
    [NSApp sendAction:_action to:_target from:self];
}

@end

/* ---- A rounded field ---------------------------------------------------- */

/* A one-line field drawn as a pill, translucent white with a thin light
   border, its text white: what is typed, bullets for a password, or the
   placeholder. It takes the keys itself (no field editor, which paints an
   opaque background and has a context menu); Return sends its action, Tab
   too when it is not secure. */
@interface EntryField : NSView
@property (assign) BOOL secure;
@property (copy) NSString *placeholder;
@property (weak) id target;
@property (assign) SEL action;
- (NSString *)stringValue;
- (void)setStringValue:(NSString *)value;
@end

@implementation EntryField {
    NSMutableString *_text;
}

- (instancetype)initWithFrame:(NSRect)frame
{
    if ((self = [super initWithFrame:frame]) != nil)
        _text = [NSMutableString string];
    return self;
}

- (NSString *)stringValue { return [_text copy]; }

- (void)setStringValue:(NSString *)value
{
    [_text setString:value ?: @""];
    [self setNeedsDisplay:YES];
}

- (BOOL)acceptsFirstResponder { return YES; }

- (BOOL)becomeFirstResponder
{
    [self setNeedsDisplay:YES];
    return YES;
}

- (BOOL)resignFirstResponder
{
    [self setNeedsDisplay:YES];
    return YES;
}

- (void)mouseDown:(NSEvent *)event
{
    [[self window] makeFirstResponder:self];
}

- (void)keyDown:(NSEvent *)event
{
    [self interpretKeyEvents:@[ event ]];
}

- (void)insertText:(id)string
{
    NSString *s = [string isKindOfClass:[NSAttributedString class]] ? [string string] : string;
    NSString *printable = [[s componentsSeparatedByCharactersInSet:[NSCharacterSet controlCharacterSet]]
        componentsJoinedByString:@""];

    if ([printable length]) {
        [_text appendString:printable];
        [self setNeedsDisplay:YES];
    }
}

- (void)deleteBackward:(id)sender
{
    if ([_text length]) {
        [_text deleteCharactersInRange:[_text rangeOfComposedCharacterSequenceAtIndex:[_text length] - 1]];
        [self setNeedsDisplay:YES];
    }
}

- (void)insertNewline:(id)sender
{
    [NSApp sendAction:_action to:_target from:self];
}

- (void)insertTab:(id)sender
{
    if (!_secure)
        [NSApp sendAction:_action to:_target from:self];
}

/* Other editing commands (arrows, selection, ...) do nothing, quietly. */
- (void)doCommandBySelector:(SEL)selector
{
    if ([self respondsToSelector:selector])
        [NSApp sendAction:selector to:self from:self];
}

- (void)drawRect:(NSRect)dirty
{
    NSRect bounds = [self bounds];
    NSRect r = NSInsetRect(bounds, 0.5, 0.5);
    NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:r xRadius:NSHeight(r) / 2 yRadius:NSHeight(r) / 2];

    [white(0.20) setFill];
    [p fill];
    [white(0.55) setStroke];
    [p setLineWidth:1];
    [p stroke];

    BOOL empty = [_text length] == 0;
    NSString *shown = empty ? (_placeholder ?: @"") :
        _secure ? [@"" stringByPaddingToLength:[_text length] withString:@"•" startingAtIndex:0] : _text;
    NSDictionary *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:13],
                             NSForegroundColorAttributeName: empty ? white(0.7) : [NSColor whiteColor] };
    CGFloat inset = 12, room = NSWidth(bounds) - 2 * inset - 2;
    /* Too long: its end, as a field scrolls to what is typed. */
    while (!empty && [shown length] > 1 && [shown sizeWithAttributes:attrs].width > room)
        shown = [shown substringFromIndex:1];
    NSSize size = [shown sizeWithAttributes:attrs];
    NSPoint at = NSMakePoint(inset, round((NSHeight(bounds) - size.height) / 2));

    [NSGraphicsContext saveGraphicsState];
    NSRectClip(NSInsetRect(bounds, inset - 1, 2));
    [shown drawAtPoint:at withAttributes:attrs];
    [NSGraphicsContext restoreGraphicsState];

    if ([[self window] firstResponder] == self) {
        CGFloat x = round(inset + (empty ? 0 : size.width + 2)) + 0.5;
        NSBezierPath *caret = [NSBezierPath bezierPath];
        [caret moveToPoint:NSMakePoint(x, at.y + 2)];
        [caret lineToPoint:NSMakePoint(x, at.y + size.height - 2)];
        [[NSColor whiteColor] setStroke];
        [caret setLineWidth:1];
        [caret stroke];
    }
}

@end

/* ---- A power button ----------------------------------------------------- */

typedef enum { PowerSleep, PowerRestart, PowerShutDown } PowerKind;

@interface PowerButton : NSView
@property (assign) PowerKind kind;
@property (copy) NSString *title;
@property (weak) id target;
@property (assign) SEL action;
@end

@implementation PowerButton

/* The symbol, white, centered on c. */
- (void)drawSymbolAt:(NSPoint)c
{
    NSBezierPath *p = [NSBezierPath bezierPath];

    [[NSColor whiteColor] set];
    [p setLineWidth:1.6];
    [p setLineCapStyle:NSRoundLineCapStyle];
    switch (_kind) {
    case PowerSleep: {
        /* A crescent: a disc less another, up and to the right. */
        NSRect disc = NSMakeRect(c.x - 7, c.y - 7, 14, 14);
        [NSGraphicsContext saveGraphicsState];
        [[NSBezierPath bezierPathWithOvalInRect:disc] addClip];
        NSBezierPath *moon = [NSBezierPath bezierPathWithOvalInRect:disc];
        [moon appendBezierPathWithOvalInRect:NSOffsetRect(disc, 5, 4)];
        [moon setWindingRule:NSEvenOddWindingRule];
        [moon fill];
        [NSGraphicsContext restoreGraphicsState];
        return;
    }
    case PowerRestart: {
        /* Most of a circle, with an arrowhead at its open end. */
        [p appendBezierPathWithArcWithCenter:c radius:7 startAngle:60 endAngle:390 clockwise:NO];
        [p stroke];
        NSPoint tip = NSMakePoint(c.x + 7 * cos(M_PI / 6), c.y + 7 * sin(M_PI / 6));
        NSBezierPath *head = [NSBezierPath bezierPath];
        [head moveToPoint:NSMakePoint(tip.x - 4.5, tip.y + 1)];
        [head lineToPoint:NSMakePoint(tip.x + 1.5, tip.y + 4.5)];
        [head lineToPoint:NSMakePoint(tip.x + 1.5, tip.y - 2.5)];
        [head closePath];
        [head fill];
        return;
    }
    case PowerShutDown:
        /* A circle open at the top, and a bar through the opening. */
        [p appendBezierPathWithArcWithCenter:c radius:7 startAngle:125 endAngle:55 clockwise:NO];
        [p moveToPoint:NSMakePoint(c.x, c.y + 1)];
        [p lineToPoint:NSMakePoint(c.x, c.y + 9)];
        [p stroke];
        return;
    }
}

- (void)drawRect:(NSRect)dirty
{
    NSRect bounds = [self bounds];
    NSRect circle = NSMakeRect(NSMidX(bounds) - POWER / 2, NSHeight(bounds) - POWER, POWER, POWER);

    [white(0.22) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:circle] fill];
    [white(0.35) setStroke];
    [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(circle, 0.5, 0.5)] stroke];
    [self drawSymbolAt:NSMakePoint(NSMidX(circle), NSMidY(circle))];

    NSMutableParagraphStyle *centered = [[NSMutableParagraphStyle alloc] init];
    [centered setAlignment:NSTextAlignmentCenter];
    [_title drawInRect:NSMakeRect(0, 0, NSWidth(bounds), 16)
        withAttributes:@{ NSFontAttributeName: [NSFont systemFontOfSize:11],
                          NSForegroundColorAttributeName: white(0.9),
                          NSParagraphStyleAttributeName: centered }];
}

- (void)mouseDown:(NSEvent *)event
{
    [NSApp sendAction:_action to:_target from:self];
}

@end

/* ---- The window --------------------------------------------------------- */

/* A borderless window that still takes the keyboard, and has no context
   menus: the secondary and other buttons, and Control-click (which AppKit
   takes as a context-menu click), never reach its views, the fields'
   editor included. */
@interface LoginPanel : NSWindow
@end

@implementation LoginPanel {
    BOOL _droppingClick;
}

- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }

- (void)sendEvent:(NSEvent *)event
{
    switch ([event type]) {
    case NSEventTypeRightMouseDown:
    case NSEventTypeRightMouseUp:
    case NSEventTypeRightMouseDragged:
    case NSEventTypeOtherMouseDown:
    case NSEventTypeOtherMouseUp:
    case NSEventTypeOtherMouseDragged:
        return;
    case NSEventTypeLeftMouseDown:
        _droppingClick = ([event modifierFlags] & NSEventModifierFlagControl) != 0;
        if (_droppingClick)
            return;
        break;
    case NSEventTypeLeftMouseDragged:
    case NSEventTypeLeftMouseUp:
        if (_droppingClick) {
            if ([event type] == NSEventTypeLeftMouseUp)
                _droppingClick = NO;
            return;
        }
        break;
    default:
        break;
    }
    [super sendEvent:event];
}

@end

@interface LoginWindow : NSObject <NSApplicationDelegate>
@end

@implementation LoginWindow {
    NSWindow *_window;
    NSView *_tiles;
    NSView *_form;
    EntryField *_nameField;
    EntryField *_passwordField;
    NSTextField *_hint;
    NSButton *_back;
    NSTextField *_date;
    NSTextField *_clock;
    NSTimer *_clockTimer;
    NSArray<NSDictionary *> *_users;   /* name, fullName */
    NSString *_chosen;                 /* the user asked for, nil: the name field */
    BOOL _askName;                     /* SHOWFULLNAME */
    NSString *_lockUser;               /* -lock NAME: Lock Screen */
}

/* A user's tile entry, from its record. */
- (NSDictionary *)entryForUser:(NSString *)name
{
    ODNode *node = [ODNode nodeWithSession:[ODSession defaultSession] name:@"/Local/Default" error:NULL];
    ODRecord *r = [node recordWithRecordType:kODRecordTypeUsers name:name attributes:nil error:NULL];
    NSString *full = [[r valuesForAttribute:kODAttributeTypeFullName error:NULL] firstObject];

    return @{ @"name": name, @"fullName": [full length] ? full : name };
}

/* The users who can log in: UID from 500, a shell, not a service account. */
- (NSArray *)loginUsers
{
    NSMutableArray *users = [NSMutableArray array];
    NSError *error = nil;
    ODNode *node = [ODNode nodeWithSession:[ODSession defaultSession] name:@"/Local/Default" error:&error];
    ODQuery *query = [ODQuery queryWithNode:node forRecordTypes:kODRecordTypeUsers attribute:nil
        matchType:kODMatchAny queryValues:nil returnAttributes:kODAttributeTypeStandardOnly
        maximumResults:0 error:&error];

    for (ODRecord *r in [query resultsAllowingPartial:NO error:&error]) {
        NSString *uid = [[r valuesForAttribute:kODAttributeTypeUniqueID error:NULL] firstObject];
        NSString *shell = [[r valuesForAttribute:kODAttributeTypeUserShell error:NULL] firstObject];
        NSString *full = [[r valuesForAttribute:kODAttributeTypeFullName error:NULL] firstObject];
        if ([uid intValue] < 500 || [[r recordName] hasPrefix:@"_"] ||
            [shell hasSuffix:@"/false"] || [shell hasSuffix:@"/nologin"])
            continue;
        [users addObject:@{ @"name": [r recordName], @"fullName": [full length] ? full : [r recordName] }];
    }
    [users sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"fullName"] localizedCaseInsensitiveCompare:b[@"fullName"]];
    }];
    os_log_info(OS_LOG_DEFAULT, "login window users: %{public}s",
                [[[users valueForKey:@"name"] componentsJoinedByString:@", "] UTF8String]);
    return users;
}

- (PowerButton *)powerButton:(NSString *)title kind:(PowerKind)kind action:(SEL)action x:(CGFloat)x
{
    PowerButton *b = [[PowerButton alloc] initWithFrame:NSMakeRect(x, 28, POWER_W, POWER_H)];
    [b setKind:kind];
    [b setTitle:NSLocalizedString(title, nil)];
    [b setTarget:self];
    [b setAction:action];
    return b;
}

/* The date and the time, now; again at the start of each minute. */
- (void)tick:(NSTimer *)timer
{
    NSDate *now = [NSDate date];
    NSDateFormatter *f = [[NSDateFormatter alloc] init];

    [f setLocale:[NSLocale localeWithLocaleIdentifier:[[[NSBundle mainBundle] preferredLocalizations] firstObject]]];
    [f setDateFormat:NSLocalizedString(@"EEEE, MMMM d", @"the date above the clock")];
    [_date setStringValue:[f stringFromDate:now]];
    [f setDateFormat:uses24Hours(_lockUser ?: _chosen) ? @"H:mm" : @"h:mm"];
    [_clock setStringValue:[f stringFromDate:now]];
    for (NSTextField *l in @[ _date, _clock ]) {
        [l sizeToFit];
        [l setFrameOrigin:NSMakePoint(round(NSMidX([[_window contentView] bounds]) - NSWidth([l frame]) / 2),
                                      NSMinY([l frame]))];
    }

    if (_clockTimer == nil) {
        double next = ceil([now timeIntervalSinceReferenceDate] / 60 + 1e-6) * 60;
        _clockTimer = [[NSTimer alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceReferenceDate:next]
            interval:60 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
        [[NSRunLoop currentRunLoop] addTimer:_clockTimer forMode:NSRunLoopCommonModes];
    }
}

/* The screen's size, once there is one: at boot the window server may
   publish the display after LoginWindow starts (a physical machine's GPU),
   and a window made then was 0 x 0, so the screen stayed black. It is
   made when the screen comes, and made again when its size changes. */
- (void)applicationDidFinishLaunching:(NSNotification *)note
{
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(screensChanged:)
        name:NSApplicationDidChangeScreenParametersNotification object:nil];
    [self showWhenScreen:nil];
}

- (void)showWhenScreen:(NSTimer *)timer
{
    NSRect screen = [[NSScreen mainScreen] frame];

    if (_window != nil)
        return;
    if (NSWidth(screen) < 1 || NSHeight(screen) < 1) {
        /* Not yet: looked at again in a moment (and on the change). */
        [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(showWhenScreen:)
                                       userInfo:nil repeats:NO];
        return;
    }
    [self buildWindow];
}

- (void)screensChanged:(NSNotification *)note
{
    NSRect screen = [[NSScreen mainScreen] frame];

    if (_window == nil) {
        [self showWhenScreen:nil];
        return;
    }
    if (NSEqualSizes([_window frame].size, screen.size) || NSWidth(screen) < 1)
        return;
    /* Another size: the window made again for it. */
    [_clockTimer invalidate];
    _clockTimer = nil;
    [_window orderOut:nil];
    _window = nil;
    [self buildWindow];
}

- (void)buildWindow
{
    NSDictionary *prefs = loginPreferences();
    NSRect screen = [[NSScreen mainScreen] frame];
    CGFloat midX = NSWidth(screen) / 2, height = NSHeight(screen);

    NSArray *args = [[NSProcessInfo processInfo] arguments];
    NSUInteger lock = [args indexOfObject:@"-lock"];
    if (lock != NSNotFound && lock + 1 < [args count])
        _lockUser = args[lock + 1];

    _askName = _lockUser == nil && [prefs[@"SHOWFULLNAME"] boolValue];
    _users = _lockUser != nil ? @[ [self entryForUser:_lockUser] ] : [self loginUsers];

    _window = [[LoginPanel alloc] initWithContentRect:screen styleMask:NSWindowStyleMaskBorderless
        backing:NSBackingStoreBuffered defer:NO];
    [_window setBackgroundColor:backgroundColor()];
    /* Above the session's windows, the Dock and the menu bar when it locks. */
    [_window setLevel:_lockUser != nil ? NSScreenSaverWindowLevel : NSStatusWindowLevel];
    BackgroundView *content = [[BackgroundView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(screen), height)];
    [content setImage:desktopPicture([NSScreen mainScreen])];
    [_window setContentView:content];

    /* The date and, under it, the clock, near the top. */
    _date = label(@" ", [NSFont systemFontOfSize:MAX(17, round(height / 48)) weight:NSFontWeightMedium], white(0.92));
    _clock = label(@"0:00", [NSFont systemFontOfSize:MAX(92, round(height / 8)) weight:NSFontWeightSemibold],
                   [NSColor whiteColor]);
    [_date sizeToFit];
    [_clock sizeToFit];
    [_date setFrameOrigin:NSMakePoint(0, round(height * 0.87 - NSHeight([_date frame])))];
    [_clock setFrameOrigin:NSMakePoint(0, NSMinY([_date frame]) - NSHeight([_clock frame]) + 8)];
    [content addSubview:_date];
    [content addSubview:_clock];

    /* The users, about the middle of the screen. */
    _tiles = [[NSView alloc] initWithFrame:NSZeroRect];
    [content addSubview:_tiles];

    /* Under them the fields, a line for a hint or an error, and Back. */
    _form = [[NSView alloc] initWithFrame:NSMakeRect(round(midX - 120), tilesBottom(height) - 112, 240, 130)];
    _nameField = [[EntryField alloc] initWithFrame:NSMakeRect(35, 102, FIELD_W, FIELD_H)];
    [_nameField setPlaceholder:NSLocalizedString(@"Name", nil)];
    [_nameField setTarget:self];
    [_nameField setAction:@selector(nameEntered:)];
    _passwordField = [[EntryField alloc] initWithFrame:NSMakeRect(35, 66, FIELD_W, FIELD_H)];
    [_passwordField setSecure:YES];
    [_passwordField setPlaceholder:NSLocalizedString(@"Password", nil)];
    [_passwordField setTarget:self];
    [_passwordField setAction:@selector(logIn:)];
    _hint = label(@"", [NSFont systemFontOfSize:12], white(0.88));
    [_hint setFrame:NSMakeRect(0, 40, 240, 18)];
    _back = [NSButton buttonWithTitle:NSLocalizedString(@"Back", nil) target:self action:@selector(back:)];
    [_back setBordered:NO];
    [_back setAttributedTitle:[[NSAttributedString alloc] initWithString:NSLocalizedString(@"Back", nil)
        attributes:@{ NSForegroundColorAttributeName: white(0.88), NSFontAttributeName: [NSFont systemFontOfSize:12] }]];
    [_back sizeToFit];
    [_back setFrameOrigin:NSMakePoint(round((240 - NSWidth([_back frame])) / 2), 8)];
    for (NSView *v in @[ _nameField, _passwordField, _hint, _back ])
        [_form addSubview:v];
    [content addSubview:_form];

    if (_lockUser == nil && ![prefs[@"PowerOffDisabled"] boolValue]) {
        CGFloat x = round(midX - POWER_W * 1.5 - 12);
        [content addSubview:[self powerButton:@"Sleep" kind:PowerSleep action:@selector(sleep:) x:x]];
        [content addSubview:[self powerButton:@"Restart" kind:PowerRestart action:@selector(restart:)
                                            x:x + POWER_W + 12]];
        [content addSubview:[self powerButton:@"Shut Down" kind:PowerShutDown action:@selector(shutDown:)
                                            x:x + 2 * (POWER_W + 12)]];
    }

    /* The system and the computer, small and dim, bottom left. */
    NSTextField *about = label([NSString stringWithFormat:@"%@\n%@", systemName(), computerName()],
                               [NSFont systemFontOfSize:11], white(0.6));
    [about setAlignment:NSTextAlignmentLeft];
    [about sizeToFit];
    [about setFrameOrigin:NSMakePoint(14, 10)];
    [content addSubview:about];

    if (_askName || [_users count] == 0)
        [self showForm:nil];
    else if ([_users count] == 1)
        [self showForm:_users[0][@"name"]];
    else
        [self showTiles];
    [self tick:nil];

    [_window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    /* The field asked for first, once the window is key. */
    if (![_form isHidden])
        [_window makeFirstResponder:[_nameField isHidden] ? _passwordField : _nameField];
    os_log_info(OS_LOG_DEFAULT, "login window shown (%{public}s)",
                _lockUser != nil ? "lock" : _askName ? "name and password" : "list");
}

/* The tiles: every user (or only the one chosen), and "Other…". */
- (void)layoutTiles:(NSArray *)entries
{
    NSRect screen = [[NSScreen mainScreen] frame];
    /* One alone has room for a long name. */
    CGFloat tileWidth = [entries count] == 1 ? 2 * TILE_W : TILE_W, width = tileWidth * [entries count];

    [[_tiles subviews] makeObjectsPerformSelector:@selector(removeFromSuperview)];
    [_tiles setFrame:NSMakeRect(round(NSWidth(screen) / 2 - width / 2), tilesBottom(NSHeight(screen)), width, TILE_H)];
    for (NSUInteger i = 0; i < [entries count]; i++) {
        UserTile *tile = [[UserTile alloc] initWithFrame:NSMakeRect(i * tileWidth, 0, tileWidth, TILE_H)];
        NSDictionary *u = entries[i];
        [tile setUserName:[u[@"name"] length] ? u[@"name"] : nil];
        [tile setFullName:u[@"fullName"]];
        [tile setTarget:self];
        [tile setAction:@selector(tileClicked:)];
        [_tiles addSubview:tile];
    }
}

- (void)showTiles
{
    NSMutableArray *entries = [_users mutableCopy];
    [entries addObject:@{ @"name": @"", @"fullName": @"" }];
    [self layoutTiles:entries];
    [_form setHidden:YES];
    _chosen = nil;
}

/* The line under the fields: what to do, or what went wrong. */
- (void)showHint:(NSString *)text
{
    [_hint setStringValue:NSLocalizedString(text, nil)];
}

/* The password for name, or (nil) a name and a password. */
- (void)showForm:(NSString *)name
{
    NSDictionary *user = nil;
    for (NSDictionary *u in _users)
        if ([u[@"name"] isEqualToString:name])
            user = u;
    _chosen = name;
    [self layoutTiles:@[ user ?: @{ @"name": @"", @"fullName": @"" } ]];
    /* Room for the name field under it. */
    if (name == nil)
        [_tiles setFrameOrigin:NSMakePoint(NSMinX([_tiles frame]), NSMinY([_tiles frame]) + FIELD_H + 8)];
    [_nameField setHidden:name != nil];
    [_nameField setStringValue:@""];
    [_passwordField setStringValue:@""];
    [self showHint:name != nil ? @"Enter your password." : @"Enter your name and password."];
    /* Back to the list, when there is one to go back to. */
    [_back setHidden:_askName || [_users count] < 2];
    [_form setHidden:NO];
    [_window makeFirstResponder:name != nil ? _passwordField : _nameField];
    if (_clockTimer != nil)
        [self tick:_clockTimer];   /* in the chosen user's 12 or 24 hours */
}

- (void)tileClicked:(UserTile *)tile
{
    if (_chosen != nil || ![_form isHidden])
        return;
    [self showForm:[tile userName]];
    if ([tile userName] == nil)
        [_window makeFirstResponder:_nameField];
}

- (void)back:(id)sender
{
    [self showTiles];
}

- (void)nameEntered:(id)sender
{
    [_window makeFirstResponder:_passwordField];
}

/* The fields shaken, as the reference does on a wrong password. */
- (void)shake
{
    NSRect frame = [_form frame];
    CGFloat offsets[] = { -12, 12, -9, 9, -5, 5, 0 };

    for (size_t i = 0; i < sizeof(offsets) / sizeof(offsets[0]); i++) {
        [_form setFrameOrigin:NSMakePoint(frame.origin.x + offsets[i], frame.origin.y)];
        [_window displayIfNeeded];
        [[_window contentView] display];
        usleep(30000);
    }
    [_form setFrame:frame];
}

- (void)logIn:(id)sender
{
    NSString *name = _chosen ?: [[_nameField stringValue] stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceCharacterSet]];
    NSString *password = [_passwordField stringValue];
    NSError *error = nil;
    ODNode *node = [ODNode nodeWithSession:[ODSession defaultSession] name:@"/Local/Default" error:&error];
    ODRecord *record = [name length] ? [node recordWithRecordType:kODRecordTypeUsers name:name
        attributes:nil error:&error] : nil;

    if (record != nil && [record verifyPassword:password error:&error]) {
        os_log_info(OS_LOG_DEFAULT, "login window: verified %{public}s", [[record recordName] UTF8String]);
        /* The user's keychain opens with it (ADR 0009); no longer waited for
           than this if it does not. */
        struct passwd *account = getpwnam([[record recordName] UTF8String]);
        if (account != NULL)
            KeychainTell("login", account->pw_uid, [password UTF8String], NULL, NULL, 5);
        if (_lockUser != nil)
            printf("unlock\n");
        else
            printf("user %s\n", [[record recordName] UTF8String]);
        fflush(stdout);
        exit(0);
    }
    os_log_info(OS_LOG_DEFAULT, "login window: wrong password for %{public}s (%ld)",
                [name UTF8String], (long)[error code]);
    [_passwordField setStringValue:@""];
    [self showHint:_chosen != nil ? @"Incorrect password. Try again." : @"Incorrect name or password."];
    [self shake];
    [_window makeFirstResponder:_passwordField];
}

- (void)sleep:(id)sender
{
    io_connect_t pm = IOPMFindPowerManagement(MACH_PORT_NULL);
    if (pm != MACH_PORT_NULL) {
        IOPMSleepSystem(pm);
        IOServiceClose(pm);
    }
}

- (void)restart:(id)sender
{
    printf("restart\n");
    fflush(stdout);
    exit(0);
}

- (void)shutDown:(id)sender
{
    printf("shutdown\n");
    fflush(stdout);
    exit(0);
}

@end

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        LoginWindow *delegate = [[LoginWindow alloc] init];
        [app setDelegate:delegate];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [app run];
    }
    return 0;
}
