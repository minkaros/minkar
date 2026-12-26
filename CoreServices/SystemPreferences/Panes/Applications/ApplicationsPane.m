/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * System Preferences' Applications pane (decided 24 Nov 2026):
 *
 *   - Defaults: the app that opens each kind of thing (the web, mail,
 *     calendars, video, music, images, text, folders, PDF). LaunchServices
 *     keeps a default by exact type, so a kind's choice is set for each of
 *     its types (and URL schemes); the one shown is its first type's.
 *   - Open at Login: the session's login items (LSSharedFileList, which
 *     the Dock's Open at Login also writes and loginwindow opens), with
 *     Add, Remove and Hide.
 *   - Permissions: what each app may reach: control of the computer
 *     (accessibility, accessibilityd's), notifications and the microphone
 *     (permissionsd's, ADR 0010). Each app asks when it needs it; here the
 *     user allows, denies or forgets (the app asks again) what was asked.
 */

#import <Cocoa/Cocoa.h>
#import <PreferencePanes/PreferencePanes.h>
#import <CoreServices/CoreServices.h>
#include <servers/bootstrap.h>
#include "../../../launchservicesd/SystemPromptText.h"
#include "../../../../Frameworks/ApplicationServices/AXWire.h"
#define PERMISSIONS_NO_CLIENT
#include "../../../permissionsd/Permissions.h"

/* PanePermissions.c. */
extern CFDictionaryRef _PPCopyPermissions(void);
extern int _PPSetPermission(const char *service, CFStringRef requirement, int64_t pid, int64_t pidversion, int state);

static const CGFloat kWidth = 668, kHeight = 470;

/* A kind of thing to open: its name, its URL schemes, its types. */
typedef struct {
    NSString *name;
    NSArray *schemes;
    NSArray *types;
} AppKind;

static NSArray *kinds(void)
{
    static NSArray *list;
    if (list == nil)
        list = @[
            @[ @"Web browser", @[ @"http", @"https" ], @[ @"public.html" ] ],
            @[ @"Email", @[ @"mailto" ], @[] ],
            @[ @"Calendar", @[ @"webcal" ], @[ @"com.apple.ical.ics" ] ],
            @[ @"Videos", @[], @[ @"public.mpeg-4", @"com.apple.quicktime-movie", @"public.avi",
                                  @"org.matroska.mkv", @"org.webmproject.webm", @"public.mpeg" ] ],
            @[ @"Music", @[], @[ @"public.mp3", @"public.mpeg-4-audio", @"com.microsoft.waveform-audio",
                                 @"org.xiph.flac", @"public.aiff-audio", @"org.xiph.ogg-audio" ] ],
            @[ @"Images", @[], @[ @"public.png", @"public.jpeg", @"com.compuserve.gif", @"public.tiff",
                                  @"org.webmproject.webp", @"com.microsoft.bmp", @"public.svg-image" ] ],
            @[ @"Text editor", @[], @[ @"public.plain-text", @"net.daringfireball.markdown", @"public.json",
                                       @"public.xml" ] ],
            @[ @"Files", @[], @[ @"public.folder" ] ],
            @[ @"PDF viewer", @[], @[ @"com.adobe.pdf" ] ],
        ];
    return list;
}

static NSTextField *label(NSString *text, NSRect frame, NSTextAlignment alignment)
{
    NSTextField *field = [[NSTextField alloc] initWithFrame:frame];
    [field setStringValue:text];
    [field setEditable:NO];
    [field setSelectable:NO];
    [field setBordered:NO];
    [field setDrawsBackground:NO];
    [field setAlignment:alignment];
    return field;
}

/* An app's name and small icon, by bundle identifier; nil if not found. */
static NSURL *appURL(NSString *bundleID)
{
    return [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:bundleID];
}

static NSString *appName(NSURL *url)
{
    NSString *name = [[NSFileManager defaultManager] displayNameAtPath:[url path]];
    if ([name hasSuffix:@".app"])
        name = [name stringByDeletingPathExtension];
    return SPTCleanText(name, SPT_MAX_CHARACTERS) ?: @"?";
}

@interface ApplicationsPane : NSPreferencePane <NSTableViewDataSource, NSTableViewDelegate>
@end

@implementation ApplicationsPane {
    NSBundle *_strings;
    NSMutableArray<NSPopUpButton *> *_popups;
    NSTableView *_loginTable;
    NSArray *_loginItems;          /* LSSharedFileListItemRef */
    NSButton *_remove;
    NSTableView *_accessTable;
    NSArray<NSDictionary *> *_accessEntries;   /* accessibilityd's or permissionsd's, as they keep them */
    NSButton *_revoke;
    NSPopUpButton *_service;                   /* which permission is shown */
    NSTextField *_heading, *_hint;
    NSTableColumn *_allowedColumn;
}

- (NSString *)text:(NSString *)key
{
    return [[self bundle] localizedStringForKey:key value:key table:nil];
}

- (NSView *)loadMainView
{
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWidth, kHeight)];
    NSTabView *tabs = [[NSTabView alloc] initWithFrame:NSMakeRect(16, 12, kWidth - 32, kHeight - 24)];

    NSTabViewItem *defaults = [[NSTabViewItem alloc] initWithIdentifier:@"defaults"];
    [defaults setLabel:[self text:@"Defaults"]];
    [defaults setView:[self defaultsView:[tabs contentRect].size]];
    [tabs addTabViewItem:defaults];

    NSTabViewItem *login = [[NSTabViewItem alloc] initWithIdentifier:@"login"];
    [login setLabel:[self text:@"Open at Login"]];
    [login setView:[self loginView:[tabs contentRect].size]];
    [tabs addTabViewItem:login];

    NSTabViewItem *permissions = [[NSTabViewItem alloc] initWithIdentifier:@"permissions"];
    [permissions setLabel:[self text:@"Permissions"]];
    [permissions setView:[self permissionsView:[tabs contentRect].size]];
    [tabs addTabViewItem:permissions];

    [view addSubview:tabs];
    [self setMainView:view];
    return view;
}

- (void)willSelect
{
    [self reloadDefaults];
    [self reloadLoginItems];
    [self reloadAccess];
}

/* ---- Defaults ---- */

- (NSView *)defaultsView:(NSSize)size
{
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
    NSArray *list = kinds();
    CGFloat y = size.height - 40;

    [view addSubview:label([self text:@"The app that opens each kind of item:"],
                           NSMakeRect(20, y + 6, size.width - 40, 20), NSLeftTextAlignment)];
    y -= 30;
    _popups = [NSMutableArray array];
    for (NSUInteger i = 0; i < [list count]; i++) {
        [view addSubview:label([[self text:list[i][0]] stringByAppendingString:@":"],
                               NSMakeRect(20, y, 190, 20), NSRightTextAlignment)];
        NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(218, y - 4, 280, 26) pullsDown:NO];
        [popup setTag:(NSInteger)i];
        [popup setTarget:self];
        [popup setAction:@selector(chooseDefault:)];
        [view addSubview:popup];
        [_popups addObject:popup];
        y -= 34;
    }
    [self reloadDefaults];
    return view;
}

/* The apps that can open a kind: every handler of its schemes and types,
   once each, by name. */
- (NSArray<NSString *> *)handlersForKind:(NSArray *)kind
{
    NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
    for (NSString *scheme in kind[1])
        [ids addObjectsFromArray:CFBridgingRelease(LSCopyAllHandlersForURLScheme((__bridge CFStringRef)scheme)) ?: @[]];
    for (NSString *type in kind[2])
        [ids addObjectsFromArray:CFBridgingRelease(LSCopyAllRoleHandlersForContentType((__bridge CFStringRef)type,
                                                                                      kLSRolesAll)) ?: @[]];
    NSMutableArray *found = [NSMutableArray array];
    for (NSString *bundleID in ids)
        if (appURL(bundleID) != nil)
            [found addObject:bundleID];
    return [found sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [appName(appURL(a)) localizedStandardCompare:appName(appURL(b))];
    }];
}

- (NSString *)defaultForKind:(NSArray *)kind
{
    if ([kind[1] count] > 0)
        return CFBridgingRelease(LSCopyDefaultHandlerForURLScheme((__bridge CFStringRef)kind[1][0]));
    if ([kind[2] count] > 0)
        return CFBridgingRelease(LSCopyDefaultRoleHandlerForContentType((__bridge CFStringRef)kind[2][0], kLSRolesAll));
    return nil;
}

- (void)reloadDefaults
{
    NSArray *list = kinds();

    for (NSPopUpButton *popup in _popups) {
        NSArray *kind = list[(NSUInteger)[popup tag]];
        NSArray *handlers = [self handlersForKind:kind];
        NSString *chosen = [self defaultForKind:kind];

        [popup removeAllItems];
        if ([handlers count] == 0) {
            [popup addItemWithTitle:[self text:@"None"]];
            [popup setEnabled:NO];
            continue;
        }
        [popup setEnabled:YES];
        NSArray *names = SPTMenuNames(handlers);
        for (NSUInteger i = 0; i < [handlers count]; i++) {
            NSString *bundleID = handlers[i];
            NSURL *url = appURL(bundleID);
            /* Not the button's addItemWithTitle:, which takes out an item
               of the same title. */
            NSMenuItem *item = [[popup menu] addItemWithTitle:names[i] action:NULL keyEquivalent:@""];
            [item setRepresentedObject:bundleID];
            NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile:[url path]];
            [icon setSize:NSMakeSize(16, 16)];
            [item setImage:icon];
        }
        NSInteger index = chosen != nil ? [popup indexOfItemWithRepresentedObject:chosen] : -1;
        [popup selectItemAtIndex:index >= 0 ? index : 0];
    }
}

/* The kind's choice for each of its schemes and types. */
- (void)chooseDefault:(NSPopUpButton *)sender
{
    NSArray *kind = kinds()[(NSUInteger)[sender tag]];
    NSString *bundleID = [[sender selectedItem] representedObject];

    if (bundleID == nil)
        return;
    for (NSString *scheme in kind[1])
        LSSetDefaultHandlerForURLScheme((__bridge CFStringRef)scheme, (__bridge CFStringRef)bundleID);
    for (NSString *type in kind[2])
        LSSetDefaultRoleHandlerForContentType((__bridge CFStringRef)type, kLSRolesAll, (__bridge CFStringRef)bundleID);
}

/* ---- Open at Login ---- */

- (NSView *)loginView:(NSSize)size
{
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];

    [view addSubview:label([self text:@"These items open when you log in:"],
                           NSMakeRect(20, size.height - 34, size.width - 40, 20), NSLeftTextAlignment)];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(20, 56, size.width - 40, size.height - 100)];
    _loginTable = [[NSTableView alloc] initWithFrame:[[scroll contentView] bounds]];
    NSTableColumn *hide = [[NSTableColumn alloc] initWithIdentifier:@"hide"];
    [[hide headerCell] setStringValue:[self text:@"Hide"]];
    [hide setWidth:60];
    NSButtonCell *check = [[NSButtonCell alloc] init];
    [check setButtonType:NSSwitchButton];
    [check setTitle:@""];
    [hide setDataCell:check];
    NSTableColumn *name = [[NSTableColumn alloc] initWithIdentifier:@"name"];
    [[name headerCell] setStringValue:[self text:@"Item"]];
    [name setWidth:size.width - 140];
    [name setEditable:NO];
    [_loginTable addTableColumn:hide];
    [_loginTable addTableColumn:name];
    [_loginTable setDataSource:self];
    [_loginTable setDelegate:self];
    [scroll setDocumentView:_loginTable];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSBezelBorder];
    [view addSubview:scroll];

    NSButton *add = [[NSButton alloc] initWithFrame:NSMakeRect(20, 22, 28, 26)];
    [add setTitle:@"+"];
    [add setBezelStyle:NSSmallSquareBezelStyle];
    [add setTarget:self];
    [add setAction:@selector(addLoginItem:)];
    [view addSubview:add];
    _remove = [[NSButton alloc] initWithFrame:NSMakeRect(48, 22, 28, 26)];
    [_remove setTitle:@"−"];
    [_remove setBezelStyle:NSSmallSquareBezelStyle];
    [_remove setTarget:self];
    [_remove setAction:@selector(removeLoginItem:)];
    [view addSubview:_remove];
    [view addSubview:label([self text:@"To hide an app when you log in, select Hide next to it."],
                           NSMakeRect(90, 26, size.width - 110, 18), NSLeftTextAlignment)];
    [self reloadLoginItems];
    return view;
}

- (LSSharedFileListRef)loginList
{
    return LSSharedFileListCreate(NULL, kLSSharedFileListSessionLoginItems, NULL);
}

- (void)reloadLoginItems
{
    LSSharedFileListRef list = [self loginList];
    _loginItems = list != NULL ? CFBridgingRelease(LSSharedFileListCopySnapshot(list, NULL)) : @[];
    if (list != NULL)
        CFRelease(list);
    [_loginTable reloadData];
    [_remove setEnabled:[_loginTable selectedRow] >= 0];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
    if (table == _accessTable)
        return (NSInteger)[_accessEntries count];
    return (NSInteger)[_loginItems count];
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    if (table == _accessTable)
        return [self accessValue:[column identifier] row:row];
    LSSharedFileListItemRef item = (__bridge LSSharedFileListItemRef)_loginItems[(NSUInteger)row];
    if ([[column identifier] isEqual:@"hide"]) {
        id hidden = CFBridgingRelease(LSSharedFileListItemCopyProperty(item, kLSSharedFileListLoginItemHidden));
        return @([hidden boolValue]);
    }
    NSString *name = CFBridgingRelease(LSSharedFileListItemCopyDisplayName(item));
    if ([name hasSuffix:@".app"])
        name = [name stringByDeletingPathExtension];
    return SPTCleanText(name, SPT_MAX_CHARACTERS) ?: @"?";
}

- (void)tableView:(NSTableView *)table setObjectValue:(id)value forTableColumn:(NSTableColumn *)column
              row:(NSInteger)row
{
    if (table == _accessTable) {
        if ([[column identifier] isEqual:@"allowed"] && row >= 0 && row < (NSInteger)[_accessEntries count]) {
            [self setEntry:_accessEntries[(NSUInteger)row] state:[value boolValue] ? PERMISSION_ALLOWED : PERMISSION_DENIED];
            [self reloadAccess];
        }
        return;
    }
    if (![[column identifier] isEqual:@"hide"])
        return;
    LSSharedFileListItemRef item = (__bridge LSSharedFileListItemRef)_loginItems[(NSUInteger)row];
    CFURLRef url = LSSharedFileListItemCopyResolvedURL(item, 0, NULL);
    if (url == NULL)
        return;
    /* Hidden is the item's own: it is put again with the new value, at
       its place. */
    LSSharedFileListRef list = [self loginList];
    LSSharedFileListItemRef before = row > 0 ? (__bridge LSSharedFileListItemRef)_loginItems[(NSUInteger)row - 1]
                                             : kLSSharedFileListItemBeforeFirst;
    NSDictionary *properties = @{ (__bridge NSString *)kLSSharedFileListLoginItemHidden: @([value boolValue]) };
    LSSharedFileListItemRemove(list, item);
    LSSharedFileListItemRef added = LSSharedFileListInsertItemURL(list, before, NULL, NULL, url,
                                                                  (__bridge CFDictionaryRef)properties, NULL);
    if (added != NULL)
        CFRelease(added);
    CFRelease(url);
    CFRelease(list);
    [self reloadLoginItems];
}

- (void)tableViewSelectionDidChange:(NSNotification *)note
{
    if ([note object] == _accessTable) {
        [_revoke setEnabled:[_accessTable selectedRow] >= 0];
        return;
    }
    [_remove setEnabled:[_loginTable selectedRow] >= 0];
}

- (void)addLoginItem:(id)sender
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    [panel setCanChooseFiles:YES];
    [panel setCanChooseDirectories:NO];
    [panel setAllowsMultipleSelection:YES];
    [panel setDirectoryURL:[NSURL fileURLWithPath:@"/Applications"]];
    [panel setPrompt:[self text:@"Add"]];
    if ([panel runModal] != NSModalResponseOK)
        return;
    LSSharedFileListRef list = [self loginList];
    for (NSURL *url in [panel URLs]) {
        LSSharedFileListItemRef item = LSSharedFileListInsertItemURL(list, kLSSharedFileListItemLast, NULL, NULL,
                                                                     (__bridge CFURLRef)url, NULL, NULL);
        if (item != NULL)
            CFRelease(item);
    }
    if (list != NULL)
        CFRelease(list);
    [self reloadLoginItems];
}

- (void)removeLoginItem:(id)sender
{
    NSInteger row = [_loginTable selectedRow];
    if (row < 0 || row >= (NSInteger)[_loginItems count])
        return;
    LSSharedFileListRef list = [self loginList];
    LSSharedFileListItemRemove(list, (__bridge LSSharedFileListItemRef)_loginItems[(NSUInteger)row]);
    if (list != NULL)
        CFRelease(list);
    [self reloadLoginItems];
}

/* ---- Permissions ---- */

/* Asks accessibilityd (AXWire.h): the bytes of its answer, or nil when it
   refused or did not answer. */
static NSData *askAccessibility(uint32_t op, NSData *payload)
{
    mach_port_t service = MACH_PORT_NULL, reply = MACH_PORT_NULL;
    NSData *answer = nil;
    axw_rcv_t buf;

    if (bootstrap_look_up(bootstrap_port, AXW_SERVICE_NAME, &service) != KERN_SUCCESS)
        return nil;
    if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &reply) == KERN_SUCCESS) {
        axw_msg_init(&buf.msg, op, service, MACH_MSG_TYPE_COPY_SEND, reply, MACH_MSG_TYPE_MAKE_SEND_ONCE,
                     MACH_PORT_NULL, 0, [payload bytes], (uint32_t)[payload length], 0);
        if (axw_send(&buf.msg, 2000) == MACH_MSG_SUCCESS &&
            mach_msg(&buf.msg.head, MACH_RCV_MSG | MACH_RCV_TIMEOUT, 0, sizeof(buf), reply, 5000, MACH_PORT_NULL) ==
                MACH_MSG_SUCCESS) {
            if (axw_msg_valid(&buf.msg.head, buf.msg.head.msgh_size) && buf.msg.op == AXW_OP_REPLY &&
                buf.msg.status == 1)
                answer = buf.msg.data.size > 0 ? [NSData dataWithBytes:buf.msg.data.address length:buf.msg.data.size]
                                               : [NSData data];
            mach_msg_destroy(&buf.msg.head);
        }
        mach_port_mod_refs(mach_task_self(), reply, MACH_PORT_RIGHT_RECEIVE, -1);
    }
    mach_port_deallocate(mach_task_self(), service);
    return answer;
}

/* The service shown: 0 accessibility, else permissionsd's. */
- (const char *)shownService
{
    switch ([_service indexOfSelectedItem]) {
    case 1:
        return PERMISSION_NOTIFICATIONS;
    case 2:
        return PERMISSION_MICROPHONE;
    default:
        return NULL;
    }
}

/* Who may control the others through accessibility, send notifications or
   use the microphone. An app gets each by asking, in its agent's window,
   not here; here it is taken away, given or forgotten. */
- (NSView *)permissionsView:(NSSize)size
{
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];

    _service = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(20, size.height - 38, 220, 26) pullsDown:NO];
    [_service addItemWithTitle:[self text:@"Accessibility"]];
    [_service addItemWithTitle:[self text:@"Notifications"]];
    [_service addItemWithTitle:[self text:@"Microphone"]];
    [_service setTarget:self];
    [_service setAction:@selector(chooseService:)];
    [view addSubview:_service];
    _heading = label(@"", NSMakeRect(20, size.height - 64, size.width - 40, 20), NSLeftTextAlignment);
    [view addSubview:_heading];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(20, 72, size.width - 40, size.height - 144)];
    _accessTable = [[NSTableView alloc] initWithFrame:[[scroll contentView] bounds]];
    _allowedColumn = [[NSTableColumn alloc] initWithIdentifier:@"allowed"];
    [[_allowedColumn headerCell] setStringValue:[self text:@"Allowed"]];
    [_allowedColumn setWidth:70];
    NSButtonCell *check = [[NSButtonCell alloc] init];
    [check setButtonType:NSSwitchButton];
    [check setTitle:@""];
    [_allowedColumn setDataCell:check];
    NSTableColumn *name = [[NSTableColumn alloc] initWithIdentifier:@"name"];
    [[name headerCell] setStringValue:[self text:@"App"]];
    [name setWidth:150];
    [name setEditable:NO];
    NSTableColumn *path = [[NSTableColumn alloc] initWithIdentifier:@"path"];
    [[path headerCell] setStringValue:[self text:@"Where it was"]];
    [path setWidth:size.width - 290];
    [path setEditable:NO];
    [_accessTable addTableColumn:_allowedColumn];
    [_accessTable addTableColumn:name];
    [_accessTable addTableColumn:path];
    [_accessTable setAllowsColumnSelection:NO];
    [_accessTable setDataSource:self];
    [_accessTable setDelegate:self];
    [scroll setDocumentView:_accessTable];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSBezelBorder];
    [view addSubview:scroll];

    _revoke = [[NSButton alloc] initWithFrame:NSMakeRect(20, 40, 28, 26)];
    [_revoke setTitle:@"−"];
    [_revoke setBezelStyle:NSSmallSquareBezelStyle];
    [_revoke setTarget:self];
    [_revoke setAction:@selector(revokeAccess:)];
    [view addSubview:_revoke];
    _hint = label(@"", NSMakeRect(62, 36, size.width - 82, 34), NSLeftTextAlignment);
    [[_hint cell] setWraps:YES];
    [view addSubview:_hint];
    NSTextField *note = label([self text:@"Removing an app from the list forgets your answer: it asks again next time."],
                              NSMakeRect(20, 6, size.width - 40, 28), NSLeftTextAlignment);
    [[note cell] setWraps:YES];
    [note setTextColor:[NSColor secondaryLabelColor]];
    [view addSubview:note];
    [self reloadAccess];
    return view;
}

- (void)chooseService:(id)sender
{
    [_accessTable deselectAll:nil];
    [self reloadAccess];
}

- (void)reloadAccess
{
    const char *service = [self shownService];
    NSMutableArray *entries = [NSMutableArray array];

    if (service == NULL) {
        NSData *data = askAccessibility(AXW_OP_LIST, nil);
        NSDictionary *list = [data length] > 0 ? [NSPropertyListSerialization propertyListWithData:data options:0
                                                                                            format:NULL error:NULL] : nil;
        if ([list isKindOfClass:[NSDictionary class]] && [list[@"Applications"] isKindOfClass:[NSArray class]])
            for (NSDictionary *one in list[@"Applications"])
                if ([one isKindOfClass:[NSDictionary class]] && [one[@"Requirement"] isKindOfClass:[NSString class]])
                    [entries addObject:one];
        [_heading setStringValue:[self text:@"These apps may control this computer (accessibility):"]];
        [_hint setStringValue:[self text:@"An app that needs it asks you when you use it."]];
    } else {
        NSDictionary *list = CFBridgingRelease(_PPCopyPermissions());
        NSArray *some = [list isKindOfClass:[NSDictionary class]] ? list[@(service)] : nil;
        if ([some isKindOfClass:[NSArray class]])
            for (NSDictionary *one in some)
                if ([one isKindOfClass:[NSDictionary class]] && [one[@PERMISSION_KEY_STATE] isKindOfClass:[NSNumber class]] &&
                    ([one[@PERMISSION_KEY_REQUIREMENT] isKindOfClass:[NSString class]] ||
                     [one[@PERMISSION_KEY_PID] isKindOfClass:[NSNumber class]]))
                    [entries addObject:one];
        BOOL microphone = strcmp(service, PERMISSION_MICROPHONE) == 0;
        [_heading setStringValue:list == nil ? [self text:@"The permissions cannot be read now."] :
                                 microphone ? [self text:@"These apps asked to use the microphone:"]
                                            : [self text:@"These apps asked to send you notifications:"]];
        [_hint setStringValue:microphone ? [self text:@"A change takes effect at once, also while an app is recording."]
                                         : [self text:@"An app asks you the first time it wants to notify you."]];
    }
    [_allowedColumn setHidden:service == NULL];
    _accessEntries = entries;
    [_accessTable reloadData];
    [_revoke setEnabled:[_accessTable selectedRow] >= 0];
}

/* Sets an entry of permissionsd's; a beep when it refused. */
- (void)setEntry:(NSDictionary *)entry state:(int)state
{
    const char *service = [self shownService];
    NSString *requirement = [entry[@PERMISSION_KEY_REQUIREMENT] isKindOfClass:[NSString class]] ?
                            entry[@PERMISSION_KEY_REQUIREMENT] : nil;
    int64_t pid = [entry[@PERMISSION_KEY_PID] longLongValue], version = [entry[@PERMISSION_KEY_PIDVERSION] longLongValue];

    if (service == NULL || _PPSetPermission(service, (__bridge CFStringRef)requirement, pid, version, state) != 0)
        NSBeep();
}

- (void)revokeAccess:(id)sender
{
    NSInteger row = [_accessTable selectedRow];
    if (row < 0 || row >= (NSInteger)[_accessEntries count])
        return;
    NSDictionary *entry = _accessEntries[(NSUInteger)row];
    if ([self shownService] != NULL)
        [self setEntry:entry state:PERMISSION_NOT_ASKED];
    else if (askAccessibility(AXW_OP_REVOKE, [entry[@"Requirement"] dataUsingEncoding:NSUTF8StringEncoding]) == nil)
        NSBeep();
    [_accessTable deselectAll:nil];
    [self reloadAccess];
}

/* The allowed checkbox, the path, or the app's name as its bundle says it now,
   else its signing identifier. */
- (id)accessValue:(NSString *)column row:(NSInteger)row
{
    NSDictionary *entry = _accessEntries[(NSUInteger)row];
    if ([column isEqual:@"allowed"])
        return @([entry[@PERMISSION_KEY_STATE] intValue] == PERMISSION_ALLOWED);
    NSString *path = [entry[@"Path"] isKindOfClass:[NSString class]] ? entry[@"Path"] : @"", *bundle = nil;
    NSString *name = [[NSFileManager defaultManager] fileExistsAtPath:path] ? SPTNameForPath(path, &bundle) : nil;

    if ([column isEqual:@"path"])
        return SPTCleanText(bundle ?: path, SPT_MAX_PROMPT) ?: @"";
    return name ?: SPTCleanText(entry[@"Identifier"], SPT_MAX_CHARACTERS) ?: @"?";
}

@end
