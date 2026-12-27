/*
 * Copyright (c) 2006-2007 Christopher J. W. Lloyd
 * Modifications Copyright (c) 2026 The Minkar contributors
 * Copyright (C) 2021-2024 Zoe Knox <zoe@ravynsoft.com>
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to
 * deal in the Software without restriction, including without limitation the
 * rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
 * sell copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
 * FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
 * IN THE SOFTWARE.
 */

#import <AppKit/NSResponder.h>
#import <Foundation/NSNotification.h>
#import <AppKit/NSUserInterfaceLayout.h>
#import <AppKit/NSAppearance.h>
#import <AppKit/NSUserInterfaceValidation.h>
#import <AppKit/AppKitExport.h>
#import <AppKit/NSGraphics.h>

@class NSRunningApplication, NSWindow, NSImage, NSMenu, NSPasteboard, NSDisplay, NSDockTile, DKConnection, DKMenu;

/* The AppKit release, to compare with the constants below. */
typedef double NSAppKitVersion;
APPKIT_EXPORT const NSAppKitVersion NSAppKitVersionNumber;
static const NSAppKitVersion NSAppKitVersionNumber10_0=577;
static const NSAppKitVersion NSAppKitVersionNumber10_1=620;
static const NSAppKitVersion NSAppKitVersionNumber10_2=663;
static const NSAppKitVersion NSAppKitVersionNumber10_3=743;
static const NSAppKitVersion NSAppKitVersionNumber10_4=824;
static const NSAppKitVersion NSAppKitVersionNumber10_5=949;
static const NSAppKitVersion NSAppKitVersionNumber10_6=1038;
static const NSAppKitVersion NSAppKitVersionNumber10_7=1138;
static const NSAppKitVersion NSAppKitVersionNumber10_8=1187;
static const NSAppKitVersion NSAppKitVersionNumber10_9=1265;
static const NSAppKitVersion NSAppKitVersionNumber10_10=1343;
static const NSAppKitVersion NSAppKitVersionNumber10_11=1404;
static const NSAppKitVersion NSAppKitVersionNumber10_12=1504;
static const NSAppKitVersion NSAppKitVersionNumber10_13=1561;
static const NSAppKitVersion NSAppKitVersionNumber10_14=1671;
static const NSAppKitVersion NSAppKitVersionNumber10_15=1894;

APPKIT_EXPORT NSString *const NSModalPanelRunLoopMode;

/* The About window's options (-orderFrontStandardAboutPanelWithOptions:). */
typedef NSString *NSAboutPanelOptionKey;
APPKIT_EXPORT NSAboutPanelOptionKey const NSAboutPanelOptionCredits;
APPKIT_EXPORT NSAboutPanelOptionKey const NSAboutPanelOptionApplicationName;
APPKIT_EXPORT NSAboutPanelOptionKey const NSAboutPanelOptionApplicationIcon;
APPKIT_EXPORT NSAboutPanelOptionKey const NSAboutPanelOptionVersion;
APPKIT_EXPORT NSAboutPanelOptionKey const NSAboutPanelOptionApplicationVersion;
APPKIT_EXPORT NSString *const NSEventTrackingRunLoopMode;

APPKIT_EXPORT NSNotificationName const NSApplicationWillFinishLaunchingNotification NS_SWIFT_NAME(NSApplication.willFinishLaunchingNotification);
APPKIT_EXPORT NSNotificationName const NSApplicationDidFinishLaunchingNotification NS_SWIFT_NAME(NSApplication.didFinishLaunchingNotification);
APPKIT_EXPORT NSString *const NSApplicationLaunchUserNotificationKey;
APPKIT_EXPORT NSString *const NSApplicationLaunchIsDefaultLaunchKey;

APPKIT_EXPORT NSNotificationName const NSApplicationWillBecomeActiveNotification NS_SWIFT_NAME(NSApplication.willBecomeActiveNotification);
APPKIT_EXPORT NSNotificationName const NSApplicationDidBecomeActiveNotification NS_SWIFT_NAME(NSApplication.didBecomeActiveNotification);
APPKIT_EXPORT NSNotificationName const NSApplicationWillResignActiveNotification NS_SWIFT_NAME(NSApplication.willResignActiveNotification);
APPKIT_EXPORT NSNotificationName const NSApplicationDidResignActiveNotification NS_SWIFT_NAME(NSApplication.didResignActiveNotification);

APPKIT_EXPORT NSNotificationName const NSApplicationWillUpdateNotification NS_SWIFT_NAME(NSApplication.willUpdateNotification);
APPKIT_EXPORT NSNotificationName const NSApplicationDidUpdateNotification NS_SWIFT_NAME(NSApplication.didUpdateNotification);

APPKIT_EXPORT NSNotificationName const NSApplicationWillHideNotification NS_SWIFT_NAME(NSApplication.willHideNotification);
APPKIT_EXPORT NSNotificationName const NSApplicationDidHideNotification NS_SWIFT_NAME(NSApplication.didHideNotification);
APPKIT_EXPORT NSNotificationName const NSApplicationWillUnhideNotification NS_SWIFT_NAME(NSApplication.willUnhideNotification);
APPKIT_EXPORT NSNotificationName const NSApplicationDidUnhideNotification NS_SWIFT_NAME(NSApplication.didUnhideNotification);

APPKIT_EXPORT NSNotificationName const NSApplicationWillTerminateNotification NS_SWIFT_NAME(NSApplication.willTerminateNotification);

APPKIT_EXPORT NSNotificationName const NSApplicationDidChangeScreenParametersNotification NS_SWIFT_NAME(NSApplication.didChangeScreenParametersNotification);

/* Minkar: typed as the reference platform types it (it was id). */
@class NSApplication;
APPKIT_EXPORT __kindof NSApplication *NSApp;

typedef id NSModalSession;

/* What a modal session or a sheet ended with. */
typedef NSInteger NSModalResponse NS_TYPED_EXTENSIBLE_ENUM NS_SWIFT_NAME(NSApplication.ModalResponse);
static const NSModalResponse NSModalResponseStop = -1000;
static const NSModalResponse NSModalResponseAbort = -1001;
static const NSModalResponse NSModalResponseContinue = -1002;

enum {
    NSRunStoppedResponse = -1000,
    NSRunAbortedResponse = -1001,
    NSRunContinuesResponse = -1002
};

typedef enum {
    NSTerminateCancel,
    NSTerminateNow,
    NSTerminateLater,
} NSApplicationTerminateReply;

typedef enum {
    NSCriticalRequest,
    NSInformationalRequest,
} NSRequestUserAttentionType;

typedef enum {
    NSApplicationDelegateReplySuccess,
    NSApplicationDelegateReplyCancel,
    NSApplicationDelegateReplyFailure,
} NSApplicationDelegateReply;

typedef NS_ENUM(NSInteger, NSApplicationActivationPolicy) {
    NSApplicationActivationPolicyRegular = 0,
    NSApplicationActivationPolicyAccessory = 1,
    NSApplicationActivationPolicyProhibited = 2,
};

/* What the system shows while the app is in front (API 10.6); the
   reference's values. */
typedef NS_OPTIONS(NSInteger, NSWindowListOptions) {
    NSWindowListOrderedFrontToBack = (1 << 0),
};

typedef NS_OPTIONS(NSUInteger, NSApplicationPresentationOptions) {
    NSApplicationPresentationDefault = 0,
    NSApplicationPresentationAutoHideDock = 1 << 0,
    NSApplicationPresentationHideDock = 1 << 1,
    NSApplicationPresentationAutoHideMenuBar = 1 << 2,
    NSApplicationPresentationHideMenuBar = 1 << 3,
    NSApplicationPresentationDisableAppleMenu = 1 << 4,
    NSApplicationPresentationDisableProcessSwitching = 1 << 5,
    NSApplicationPresentationDisableForceQuit = 1 << 6,
    NSApplicationPresentationDisableSessionTermination = 1 << 7,
    NSApplicationPresentationDisableHideApplication = 1 << 8,
    NSApplicationPresentationDisableMenuBarTransparency = 1 << 9,
    NSApplicationPresentationFullScreen = 1 << 10,
    NSApplicationPresentationAutoHideToolbar = 1 << 11,
    NSApplicationPresentationDisableCursorLocationAssistance = 1 << 12,
};

typedef enum {
    NSPrintingCancelled,
    NSPrintingSuccess,
    NSPrintingReplyLater,
    NSPrintingFailure,
} NSApplicationPrintReply;

typedef NS_OPTIONS(NSUInteger, NSApplicationOcclusionState) {
    NSApplicationOcclusionStateVisible = 1UL << 1,
};

@interface NSApplication : NSResponder <NSAppearanceCustomization, NSUserInterfaceValidations> {
    NSString *bundleID;
    NSDisplay *_display;
    id _delegate;
    NSMutableArray *_windows;
    NSWindow *_keyWindow;
    NSWindow *_mainWindow;
    NSMenu *_mainMenu;
    NSMenu *_windowsMenu;

    NSImage *_applicationIconImage;

    BOOL _isRunning;
    BOOL _isActive;
    BOOL _isHidden;
    BOOL _windowsNeedUpdate;
    NSEvent *_currentEvent;
    NSDockTile *_dockTile;

    NSMutableArray *_modalStack;
    void *_lock;
    NSMutableArray *_orderedWindows; // get rid of
    NSTimer *_attentionTimer;

    int _machEventPipe[2];
    NSSelectInputSource *_inputSource;

    /* LaunchServices' session: the port its messages come on. */
    mach_port_t _lsPort;
    NSApplicationActivationPolicy _activationPolicy;
}

@property(strong) NSMenu *helpMenu;

@property (class, readonly, strong) NSApplication *sharedApplication;

+ (void)detachDrawingThread:(SEL)selector toTarget:target withObject:object;

- init;

@property (readonly, strong) NSGraphicsContext *context;

@property (assign) id delegate;
@property (readonly, strong) NSArray *windows;
- (NSWindow *)windowWithWindowNumber:(NSInteger)number;

@property (strong) NSMenu *mainMenu;
@property (strong) NSMenu *windowsMenu;
@property (readonly, strong) NSWindow *mainWindow;
@property (readonly, strong) NSWindow *keyWindow;
@property (strong) NSImage *applicationIconImage;
@property (readonly, getter=isActive) BOOL active;
@property (readonly, getter=isHidden) BOOL hidden;
@property (readonly) NSApplicationActivationPolicy activationPolicy;
@property NSApplicationPresentationOptions presentationOptions;
@property (readonly) NSApplicationPresentationOptions currentSystemPresentationOptions;
- (BOOL)setActivationPolicy:(NSApplicationActivationPolicy)policy;
@property (readonly, getter=isRunning) BOOL running;

- (NSWindow *)makeWindowsPerform:(SEL)selector inOrder:(BOOL)inOrder;
- (void)miniaturizeAll:sender;

@property (readonly, strong) NSArray *orderedDocuments;
@property (readonly, strong) NSArray *orderedWindows;
/* API 19 (10.12): each window of the app, panels too; front to back, those
   on screen only, with NSWindowListOrderedFrontToBack. */
- (void)enumerateWindowsWithOptions:(NSWindowListOptions)options usingBlock:(void (^)(NSWindow *window, BOOL *stop))block;
- (void)preventWindowOrdering;

- (void)setDelegate:delegate;
- (void)setMainMenu:(NSMenu *)menu;
- (void)setApplicationIconImage:(NSImage *)image;

- (void)setWindowsMenu:(NSMenu *)menu;
- (void)addWindowsItem:(NSWindow *)window title:(NSString *)title filename:(BOOL)filename;
- (void)changeWindowsItem:(NSWindow *)window title:(NSString *)title filename:(BOOL)filename;
- (void)removeWindowsItem:(NSWindow *)window;
- (void)updateWindowsItem:(NSWindow *)window;

- (void)finishLaunching;
- (void)run;

- (void)sendEvent:(NSEvent *)event;

- (NSEvent *)nextEventMatchingMask:(NSEventMask)mask untilDate:(NSDate *)untilDate inMode:(NSString *)mode dequeue:(BOOL)dequeue;
@property (readonly, strong) NSEvent *currentEvent;
- (void)discardEventsMatchingMask:(NSEventMask)mask beforeEvent:(NSEvent *)event;
- (void)postEvent:(NSEvent *)event atStart:(BOOL)atStart;

- targetForAction:(SEL)action;
- targetForAction:(SEL)action to:target from:sender;
- (BOOL)sendAction:(SEL)action to:target from:sender;
- (BOOL)tryToPerform:(SEL)selector with:object;

- (void)setWindowsNeedUpdate:(BOOL)value;
- (void)updateWindows;

- (void)activateIgnoringOtherApps:(BOOL)flag;
/* API 23: the app comes to the front. */
- (void)activate API_AVAILABLE(macos(14.0));
/* API 23: lets another app make itself active when it next asks. The
   app stays active until then. On Minkar an app is never refused when it
   asks to come to the front, so a yield changes nothing more. */
- (void)yieldActivationToApplication:(NSRunningApplication *)application API_AVAILABLE(macos(14.0));
- (void)yieldActivationToApplicationWithBundleIdentifier:(NSString *)bundleIdentifier API_AVAILABLE(macos(14.0));
- (void)deactivate;

@property (readonly, strong) NSWindow *modalWindow;
- (NSModalSession)beginModalSessionForWindow:(NSWindow *)window;
- (NSInteger)runModalSession:(NSModalSession)session;
- (void)endModalSession:(NSModalSession)session;
- (void)stopModalWithCode:(NSInteger)code;

- (NSInteger)runModalForWindow:(NSWindow *)window;
- (void)stopModal;
- (void)abortModal;

- (void)beginSheet:(NSWindow *)sheet modalForWindow:(NSWindow *)window modalDelegate:modalDelegate didEndSelector:(SEL)didEndSelector contextInfo:(void *)contextInfo;
- (void)endSheet:(NSWindow *)sheet returnCode:(NSInteger)returnCode;
- (void)endSheet:(NSWindow *)sheet;

- (void)reportException:(NSException *)exception;

- (NSInteger)requestUserAttention:(NSRequestUserAttentionType)attentionType;
- (void)cancelUserAttentionRequest:(NSInteger)requestNumber;

- (void)runPageLayout:sender;
- (void)orderFrontColorPanel:sender;
- (void)orderFrontCharacterPalette:sender;

- (void)hide:sender;
- (void)hideOtherApplications:sender;
- (void)unhide:sender;
- (void)unhideAllApplications:sender;
- (void)unhideWithoutActivation;
- (void)stop:sender;
- (void)terminate:sender;

- (void)replyToApplicationShouldTerminate:(BOOL)terminate;
- (void)replyToOpenOrPrint:(NSApplicationDelegateReply)reply;

- (void)arrangeInFront:sender;

@property (strong) NSMenu *servicesMenu;
- (void)setServicesMenu:(NSMenu *)menu;
@property (strong) id servicesProvider;
- (void)setServicesProvider:provider;
- (void)registerServicesMenuSendTypes:(NSArray *)sendTypes returnTypes:(NSArray *)returnTypes;
- validRequestorForSendType:(NSString *)sendType returnType:(NSString *)returnType;

- (void)orderFrontStandardAboutPanel:sender;
- (void)orderFrontStandardAboutPanelWithOptions:(NSDictionary *)options;
- (void)activateContextHelpMode:sender;
- (void)showHelp:sender;

@property (readonly, strong) NSDockTile *dockTile;

- (void)addRecentItem:(NSURL *)url;

// private
- (void)_addWindow:(NSWindow *)window;

- (void)_windowWillBecomeActive:(NSWindow *)window;
- (void)_windowDidBecomeActive:(NSWindow *)window;
- (void)_windowWillBecomeDeactive:(NSWindow *)window;
- (void)_windowDidBecomeDeactive:(NSWindow *)window;



@property (readonly, getter=isFullKeyboardAccessEnabled) BOOL fullKeyboardAccessEnabled;
@property (getter=isAutomaticCustomizeTouchBarMenuItemEnabled) BOOL automaticCustomizeTouchBarMenuItemEnabled;

/* Minkar: right to left when the first preferred language is written so. */
@property(readonly) NSUserInterfaceLayoutDirection userInterfaceLayoutDirection;

/* Whether any of the app's windows shows on screen (API 10.9). */
@property(readonly) NSApplicationOcclusionState occlusionState;

@end

/* Minkar: the formal protocol of the methods below, with its public name. */
@protocol NSServicesMenuRequestor <NSObject>
@optional
- (BOOL)writeSelectionToPasteboard:(NSPasteboard *)pasteboard types:(NSArray *)types;
- (BOOL)readSelectionFromPasteboard:(NSPasteboard *)pasteboard;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSApplication_serviceRequest)
- (BOOL)writeSelectionToPasteboard:(NSPasteboard *)pasteboard types:(NSArray *)types;
- (BOOL)readSelectionFromPasteboard:(NSPasteboard *)pasteboard;
@end
#endif

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSApplication_notifications)
- (void)applicationWillFinishLaunching:(NSNotification *)note;
- (void)applicationDidFinishLaunching:(NSNotification *)note;

- (void)applicationWillBecomeActive:(NSNotification *)note;
- (void)applicationDidBecomeActive:(NSNotification *)note;
- (void)applicationWillResignActive:(NSNotification *)note;
- (void)applicationDidResignActive:(NSNotification *)note;

- (void)applicationWillUpdate:(NSNotification *)note;
- (void)applicationDidUpdate:(NSNotification *)note;

- (void)applicationWillHide:(NSNotification *)note;
- (void)applicationDidHide:(NSNotification *)note;
- (void)applicationWillUnhide:(NSNotification *)note;
- (void)applicationDidUnhide:(NSNotification *)note;

- (void)applicationWillTerminate:(NSNotification *)note;

- (void)applicationDidChangeScreenParameters:(NSNotification *)note;
@end
#endif

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSApplication_delegate)
- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)application;
- (BOOL)applicationOpenUntitledFile:(NSApplication *)application;
- (BOOL)application:(NSApplication *)application openFile:(NSString *)path;
- (void)application:(NSApplication *)application openFiles:(NSArray *)pathArray;
- (BOOL)application:(NSApplication *)application openFileWithoutUI:(NSString *)path;
- (BOOL)application:(NSApplication *)applicationsender openTempFile:(NSString *)path;
- (BOOL)applicationShouldHandleReopen:(NSApplication *)application hasVisibleWindows:(BOOL)visible;

- (BOOL)application:(NSApplication *)application printFile:(NSString *)path;
- (NSApplicationPrintReply)application:(NSApplication *)application printFiles:(NSArray *)pathArray withSettings:(NSDictionary *)settings showPrintPanels:(BOOL)showPanel;

- (NSMenu *)applicationDockMenu:(NSApplication *)application;
- (BOOL)application:(NSApplication *)application delegateHandlesKey:(NSString *)key;

- (NSError *)application:(NSApplication *)application willPresentError:(NSError *)error;

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)application;
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)application;

@end
#endif

@protocol NSApplicationDelegate <NSObject>

@optional

- (BOOL)application:(NSApplication *)theApplication openFile:(NSString *)filename;
- (void)application:(NSApplication *)sender openFiles:(NSArray *)filenames;
/* Asked first, with every URL (API 19; files and others). */
- (void)application:(NSApplication *)application openURLs:(NSArray<NSURL *> *)urls;
/* Minkar: the items to show in a file manager (LSRevealInFiles). */
- (void)application:(NSApplication *)application revealURLs:(NSArray<NSURL *> *)urls;
- (BOOL)application:(id)sender openFileWithoutUI:(NSString *)filename;
- (BOOL)application:(NSApplication *)theApplication openTempFile:(NSString *)filename;
- (BOOL)application:(NSApplication *)theApplication printFile:(NSString *)filename;
- (NSApplicationPrintReply)application:(NSApplication *)application printFiles:(NSArray *)fileNames withSettings:(NSDictionary *)printSettings showPrintPanels:(BOOL)showPrintPanels;
- (NSError *)application:(NSApplication *)application willPresentError:(NSError *)error;
- (void)applicationDidBecomeActive:(NSNotification *)aNotification;
- (void)applicationDidChangeScreenParameters:(NSNotification *)aNotification;
- (void)applicationDidFinishLaunching:(NSNotification *)aNotification;
- (void)applicationDidHide:(NSNotification *)aNotification;
- (void)applicationDidResignActive:(NSNotification *)aNotification;
- (void)applicationDidUnhide:(NSNotification *)aNotification;
- (void)applicationDidUpdate:(NSNotification *)aNotification;
- (NSMenu *)applicationDockMenu:(NSApplication *)sender;
- (BOOL)applicationOpenUntitledFile:(NSApplication *)theApplication;
- (BOOL)applicationShouldHandleReopen:(NSApplication *)theApplication hasVisibleWindows:(BOOL)flag;
- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)sender;
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender;
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)theApplication;
- (void)applicationWillBecomeActive:(NSNotification *)aNotification;
- (void)applicationWillFinishLaunching:(NSNotification *)aNotification;
- (void)applicationWillHide:(NSNotification *)aNotification;
- (void)applicationWillResignActive:(NSNotification *)aNotification;
- (void)applicationWillTerminate:(NSNotification *)aNotification;
- (void)applicationWillUnhide:(NSNotification *)aNotification;
- (void)applicationWillUpdate:(NSNotification *)aNotification;


/* Minkar: also from the informal protocol. */
@optional
- (BOOL)application:(NSApplication *)application delegateHandlesKey:(NSString *)key;
@end

APPKIT_EXPORT int NSApplicationMain(int argc, const char *argv[]);
APPKIT_EXPORT BOOL NSApplicationLoad(void);

APPKIT_EXPORT void NSUpdateDynamicServices(void);
APPKIT_EXPORT BOOL NSPerformService(NSString *itemName, NSPasteboard *pasteboard);
