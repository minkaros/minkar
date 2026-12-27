/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
                 2010 Markus Hitter <mah@jump-ing.de>
                 2024 Zoe Knox <zoe@ravynsoft.com>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Reviewed for API completeness against 10.6.

#import <AppKit/NSResponder.h>
#import <Foundation/NSNotification.h>
#import <AppKit/NSApplication.h>
#import <AppKit/AppKitExport.h>
#import <AppKit/NSView.h>
#import <AppKit/NSDisplay.h>
#import <ApplicationServices/ApplicationServices.h>

@class NSViewController, NSView, NSEvent, NSColor, NSColorSpace, NSCursor, NSImage, NSScreen, NSText, NSTextView, CGWindow, NSPasteboard, NSSheetContext, NSUndoManager, NSButton, NSButtonCell, NSDrawer, NSDockTile, NSToolbar, NSWindowAnimationContext, NSTrackingArea, NSThemeFrame, NSWindowController, NSMenuItem, CARenderer;

enum {
    NSBorderlessWindowMask = 0x00,
    NSTitledWindowMask = 0x01,
    NSClosableWindowMask = 0x02,
    NSMiniaturizableWindowMask = 0x04,
    NSResizableWindowMask = 0x08,
    NSTexturedBackgroundWindowMask = 0x100,
    /* The older names API 19 still declares (deprecated in 10.12). */
    NSUnifiedTitleAndToolbarWindowMask = 1 << 12,
    NSFullScreenWindowMask = 1 << 14,
    NSFullSizeContentViewWindowMask = 1 << 15,
};

/* The style mask's bits by the names API 19 gives them. */
typedef NS_OPTIONS(NSUInteger, NSWindowStyleMask) {
    NSWindowStyleMaskBorderless = 0,
    NSWindowStyleMaskTitled = 1 << 0,
    NSWindowStyleMaskClosable = 1 << 1,
    NSWindowStyleMaskMiniaturizable = 1 << 2,
    NSWindowStyleMaskResizable = 1 << 3,
    NSWindowStyleMaskUtilityWindow = 1 << 4,
    NSWindowStyleMaskDocModalWindow = 1 << 6,
    NSWindowStyleMaskNonactivatingPanel = 1 << 7,
    NSWindowStyleMaskTexturedBackground = 1 << 8,
    NSWindowStyleMaskUnifiedTitleAndToolbar = 1 << 12,
    NSWindowStyleMaskHUDWindow = 1 << 13,
    NSWindowStyleMaskFullScreen = 1 << 14,
    /* The content view covers the title bar too; the window's buttons
       (and its title, unless hidden) are drawn above it. */
    NSWindowStyleMaskFullSizeContentView = 1 << 15,
};

/* Window tabs (API 22): whether a window joins others as a tab. */
typedef NS_ENUM(NSInteger, NSWindowTabbingMode) {
    NSWindowTabbingModeAutomatic = 0,
    NSWindowTabbingModePreferred = 1,
    NSWindowTabbingModeDisallowed = 2,
};

typedef NS_ENUM(NSInteger, NSWindowTitleVisibility) {
    NSWindowTitleVisible = 0,
    NSWindowTitleHidden = 1,
};

typedef NS_ENUM(NSUInteger, NSBackingStoreType) {
    NSBackingStoreRetained = 0,
    NSBackingStoreNonretained = 1,
    NSBackingStoreBuffered = 2,
};

typedef enum {
    NSWindowCloseButton,
    NSWindowMiniaturizeButton,
    NSWindowZoomButton,
    NSWindowToolbarButton,
    NSWindowDocumentIconButton,
} NSWindowButton;

typedef NS_OPTIONS(NSUInteger, NSWindowNumberListOptions) {
    NSWindowNumberListAllApplications = 0x01,
    NSWindowNumberListAllSpaces = 0x10
};

typedef NS_ENUM(NSUInteger, NSWindowBackingLocation) {
    NSWindowBackingLocationDefault = 0x00,
    NSWindowBackingLocationVideoMemory = 0x01,
    NSWindowBackingLocationMainMemory = 0x02
};

/* Window levels, the values CoreGraphics' levels have (kCGNormalWindowLevel
   and the rest): what -setLevel: takes and the window server orders by. */
typedef NSInteger NSWindowLevel;
enum {
    NSNormalWindowLevel = 0,
    NSFloatingWindowLevel = 3,
    NSSubmenuWindowLevel = 3,
    NSTornOffMenuWindowLevel = 3,
    NSDockWindowLevel = 20,
    NSMainMenuWindowLevel = 24,
    NSStatusWindowLevel = 25,
    NSModalPanelWindowLevel = 8,
    NSPopUpMenuWindowLevel = 101,
    NSScreenSaverWindowLevel = 1000,
};

typedef NS_OPTIONS(NSUInteger, NSWindowCollectionBehavior) {
    NSWindowCollectionBehaviorDefault = 0x00,
    NSWindowCollectionBehaviorCanJoinAllSpaces = 0x01,
    NSWindowCollectionBehaviorMoveToActiveSpace = 0x02,
    NSWindowCollectionBehaviorManaged = 0x04,
    NSWindowCollectionBehaviorTransient = 0x08,
    NSWindowCollectionBehaviorStationary = 0x10,
    NSWindowCollectionBehaviorParticipatesInCycle = 0x20,
    NSWindowCollectionBehaviorIgnoresCycle = 0x40,
    NSWindowCollectionBehaviorFullScreenPrimary = 0x80,
    NSWindowCollectionBehaviorFullScreenAuxiliary = 0x100,
    NSWindowCollectionBehaviorFullScreenNone = 0x200,
    NSWindowCollectionBehaviorFullScreenAllowsTiling = 0x800,
    NSWindowCollectionBehaviorFullScreenDisallowsTiling = 0x1000
};

typedef NS_ENUM(NSUInteger, NSWindowSharingType) {
    NSWindowSharingNone = 0x00,
    NSWindowSharingReadOnly = 0x01,
    NSWindowSharingReadWrite = 0x02
};

typedef int NSSelectionDirection;
/* The public documentation names the directions in this order, not their
   values: 0 to 2 in that order, written from the session's knowledge of
   the page, without network access to fetch it; to be checked by the
   audit (keyViewSelectionDirection).
   MINKAR-INTERFACE-UNSOURCED */
enum {
    NSDirectSelection = 0,
    NSSelectingNext = 1,
    NSSelectingPrevious = 2
};

APPKIT_EXPORT NSNotificationName const NSWindowDidBecomeKeyNotification NS_SWIFT_NAME(NSWindow.didBecomeKeyNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidExposeNotification NS_SWIFT_NAME(NSWindow.didExposeNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidResignKeyNotification NS_SWIFT_NAME(NSWindow.didResignKeyNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidBecomeMainNotification NS_SWIFT_NAME(NSWindow.didBecomeMainNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidResignMainNotification NS_SWIFT_NAME(NSWindow.didResignMainNotification);
APPKIT_EXPORT NSNotificationName const NSWindowWillMiniaturizeNotification NS_SWIFT_NAME(NSWindow.willMiniaturizeNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidMiniaturizeNotification NS_SWIFT_NAME(NSWindow.didMiniaturizeNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidDeminiaturizeNotification NS_SWIFT_NAME(NSWindow.didDeminiaturizeNotification);
APPKIT_EXPORT NSNotificationName const NSWindowWillMoveNotification NS_SWIFT_NAME(NSWindow.willMoveNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidMoveNotification NS_SWIFT_NAME(NSWindow.didMoveNotification);
APPKIT_EXPORT NSNotificationName const NSWindowWillBeginSheetNotification NS_SWIFT_NAME(NSWindow.willBeginSheetNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidEndSheetNotification NS_SWIFT_NAME(NSWindow.didEndSheetNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidChangeBackingPropertiesNotification NS_SWIFT_NAME(NSWindow.didChangeBackingPropertiesNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidChangeScreenNotification NS_SWIFT_NAME(NSWindow.didChangeScreenNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidChangeOcclusionStateNotification NS_SWIFT_NAME(NSWindow.didChangeOcclusionStateNotification);
APPKIT_EXPORT NSString *const NSBackingPropertyOldScaleFactorKey;
APPKIT_EXPORT NSString *const NSBackingPropertyOldColorSpaceKey;
APPKIT_EXPORT NSNotificationName const NSWindowDidResizeNotification NS_SWIFT_NAME(NSWindow.didResizeNotification);
APPKIT_EXPORT NSNotificationName const NSWindowWillEnterFullScreenNotification NS_SWIFT_NAME(NSWindow.willEnterFullScreenNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidEnterFullScreenNotification NS_SWIFT_NAME(NSWindow.didEnterFullScreenNotification);
APPKIT_EXPORT NSNotificationName const NSWindowWillExitFullScreenNotification NS_SWIFT_NAME(NSWindow.willExitFullScreenNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidExitFullScreenNotification NS_SWIFT_NAME(NSWindow.didExitFullScreenNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidUpdateNotification NS_SWIFT_NAME(NSWindow.didUpdateNotification);
APPKIT_EXPORT NSNotificationName const NSWindowWillCloseNotification NS_SWIFT_NAME(NSWindow.willCloseNotification);
APPKIT_EXPORT NSNotificationName const NSWindowWillStartLiveResizeNotification NS_SWIFT_NAME(NSWindow.willStartLiveResizeNotification);
APPKIT_EXPORT NSNotificationName const NSWindowDidEndLiveResizeNotification NS_SWIFT_NAME(NSWindow.didEndLiveResizeNotification);

typedef NS_ENUM(NSInteger, NSWindowAnimationBehavior) {
    NSWindowAnimationBehaviorDefault = 0,
    NSWindowAnimationBehaviorNone = 2,
    NSWindowAnimationBehaviorDocumentWindow,
    NSWindowAnimationBehaviorUtilityWindow,
    NSWindowAnimationBehaviorAlertPanel
};

typedef NS_OPTIONS(NSUInteger, NSWindowOcclusionState) {
    NSWindowOcclusionStateVisible = 1UL << 1,
};
/* The user's choice of tabs for new documents' windows (10.12). */
typedef NS_ENUM(NSInteger, NSWindowUserTabbingPreference) {
    NSWindowUserTabbingPreferenceManual = 0,
    NSWindowUserTabbingPreferenceAlways = 1,
    NSWindowUserTabbingPreferenceInFullScreen = 2,
};

typedef NS_ENUM(NSInteger, NSTitlebarSeparatorStyle) {
    NSTitlebarSeparatorStyleAutomatic,
    NSTitlebarSeparatorStyleNone,
    NSTitlebarSeparatorStyleLine,
    NSTitlebarSeparatorStyleShadow
};

typedef NS_ENUM(NSInteger, NSWindowToolbarStyle) {
    NSWindowToolbarStyleAutomatic,
    NSWindowToolbarStyleExpanded,
    NSWindowToolbarStylePreference,
    NSWindowToolbarStyleUnified,
    NSWindowToolbarStyleUnifiedCompact
} API_AVAILABLE(macos(11.0));

@interface NSWindow : NSResponder <NSAppearanceCustomization, NSUserInterfaceValidations> {
    int _number;
    //CGLContextObj _cglContext;
    //CAWindowOpenGLContext *_caContext;
    NSDisplay *_display;
    // Minkar: the window's O2Context, as id: O2Context is also the struct
    // behind CGContextRef, an ambiguous name in Objective-C++.
    id _context;

    NSMutableDictionary *_deviceDictionary;
    BOOL _isZoomed;
    BOOL _isMiniaturized;

    NSString *bundleID;
    void *buffer;
    int bufsize;

    NSRect _frame;
    NSUInteger _styleMask;
    NSWindowTitleVisibility _titleVisibility;
    BOOL _titlebarAppearsTransparent;
    CGFloat _titlebarHeight;
    NSBackingStoreType _backingType;
    NSInteger _level;

    NSSize _minSize;
    NSSize _maxSize;
    NSSize _contentMinSize;
    NSSize _contentMaxSize;

    NSWindow *_parentWindow;
    NSMutableArray *_childWindows;

    NSString *_representedFilename;
    NSString *_title;
    NSString *_miniwindowTitle;
    NSImage *_miniwindowImage;

    NSThemeFrame *_backgroundView;
    NSMenu *_menu;
    NSView *_menuView;
    NSView *_contentView;
    NSColor *_backgroundColor;

    id _delegate;
    NSResponder *_firstResponder;

    NSTextView *_sharedFieldEditor;
    NSTextView *_currentFieldEditor;
    NSArray *_draggedTypes;

    NSMutableArray *_trackingAreas;

    NSSheetContext *_sheetContext;
    NSViewController *_contentViewController;
    NSWindow *_sheetParent;

    NSSize _resizeInfo;

    int _cursorRectsDisabled;
    int _flushDisabled;

    BOOL _isOpaque;
    BOOL _isVisible;
    BOOL _isDocumentEdited;
    BOOL _makeSureIsOnAScreen;

    BOOL _acceptsMouseMovedEvents;
    BOOL _excludedFromWindowsMenu;
    BOOL _isDeferred;
    BOOL _dynamicDepthLimit;
    BOOL _canStoreColor;
    BOOL _isOneShot;
    BOOL _useOptimizedDrawing;
    BOOL _releaseWhenClosed;
    BOOL _hidesOnDeactivate;
    BOOL _hiddenForDeactivate;
    BOOL _isActive;
    BOOL _viewsNeedDisplay;
    BOOL _flushNeeded;
    /* What was drawn since the last flush, in the window server's window
       coordinates (from the top left); everything with _damageAll. */
    struct { int32_t x, y, width, height; } _damage[16];
    uint32_t _damageCount;
    BOOL _damageAll;
    BOOL _isFlushWindowDisabled;
    BOOL _isAutodisplay;
    BOOL _canHide;
    BOOL _displaysWhenScreenProfileChanges;

    CGFloat _alphaValue;
    BOOL _hasShadow;
    BOOL _showsResizeIndicator;
    BOOL _showsToolbarButton;
    BOOL _ignoresMouseEvents;
    BOOL _isMovableByWindowBackground;
    BOOL _isNotMovable;	/* setMovable:NO; windows are movable by default */
    BOOL _allowsToolTipsWhenApplicationIsInactive;
    BOOL _defaultButtonCellKeyEquivalentDisabled;
    BOOL _autorecalculatesKeyViewLoop;
    BOOL _hasBeenOnScreen;

    BOOL _isInLiveResize;
    BOOL _preservesContentDuringLiveResize;
    NSSize _resizeIncrements;
    NSSize _contentResizeIncrements;

    NSString *_autosaveFrameName;

    NSMutableDictionary *_threadToContext;

    NSUndoManager *_undoManager;
    NSView *_initialFirstResponder;
    NSButtonCell *_defaultButtonCell;

    NSWindowController *_windowController;
    NSMutableArray *_drawers;
    NSToolbar *_toolbar;
    NSWindowAnimationContext *_animationContext;

    NSRect _savedFrame;
    NSPoint _mouseDownLocationInWindow;

    NSScreen *_preferredScreen;
}

+ (NSWindowDepth)defaultDepthLimit;

+ (NSRect)frameRectForContentRect:(NSRect)contentRect styleMask:(NSWindowStyleMask)styleMask;
+ (NSRect)contentRectForFrameRect:(NSRect)frameRect styleMask:(NSWindowStyleMask)styleMask;
+ (CGFloat)minFrameWidthWithTitle:(NSString *)title styleMask:(NSWindowStyleMask)styleMask;
+ (NSInteger)windowNumberAtPoint:(NSPoint)point belowWindowWithWindowNumber:(NSInteger)window;
+ (NSArray *)windowNumbersWithOptions:(NSWindowNumberListOptions)options;
+ (void)removeFrameUsingName:(NSString *)name;

+ (NSButton *)standardWindowButton:(NSWindowButton)button forStyleMask:(NSWindowStyleMask)styleMask;
+ (void)menuChanged:(NSMenu *)menu;

- initWithContentRect:(NSRect)contentRect styleMask:(NSWindowStyleMask)styleMask backing:(NSBackingStoreType)backing defer:(BOOL)defer;
- initWithContentRect:(NSRect)contentRect styleMask:(NSWindowStyleMask)styleMask backing:(NSBackingStoreType)backing defer:(BOOL)defer screen:(NSScreen *)screen;
- (NSWindow *)initWithWindowRef:(void *)carbonRef;

@property (readonly, strong) NSGraphicsContext *graphicsContext;
@property (readonly, strong) NSDictionary *deviceDescription;
@property (readonly) void *windowRef;
@property BOOL allowsConcurrentViewDrawing;
- (void)setAllowsConcurrentViewDrawing:(BOOL)allows;

@property (strong) NSView *contentView;

/* A window showing a controller's view, titled with its title, sized to
   its preferred content size or its view. */
+ (instancetype)windowWithContentViewController:(NSViewController *)contentViewController;
@property (strong) NSViewController *contentViewController;

/* Sheets: the handler runs with the code endSheet:returnCode: gives
   (NSModalResponseStop for endSheet:). */
- (void)beginSheet:(NSWindow *)sheetWindow completionHandler:(void (^)(NSModalResponse returnCode))handler;
- (void)beginCriticalSheet:(NSWindow *)sheetWindow completionHandler:(void (^)(NSModalResponse returnCode))handler;
- (void)endSheet:(NSWindow *)sheetWindow;
- (void)endSheet:(NSWindow *)sheetWindow returnCode:(NSModalResponse)returnCode;
@property (readonly, copy) NSArray<NSWindow *> *sheets;
@property (readonly, assign) NSWindow *sheetParent;
@property (readonly, getter=isSheet) BOOL sheet;
@property (assign) id delegate;

@property (copy) NSString *title;
@property (copy) NSString *representedFilename;
@property (strong) NSURL *representedURL;

@property NSInteger level;
@property (readonly) NSRect frame;
@property NSWindowStyleMask styleMask;
@property NSBackingStoreType backingType;
@property NSWindowBackingLocation preferredBackingLocation;
- (void)setPreferredBackingLocation:(NSWindowBackingLocation)location;
@property (readonly) NSWindowBackingLocation backingLocation;

@property NSSize minSize;
@property NSSize maxSize;
@property NSSize contentMinSize;
@property NSSize contentMaxSize;

- (BOOL)isOneShot;
- (BOOL)isOpaque;
@property (readonly) BOOL hasDynamicDepthLimit;
- (BOOL)isReleasedWhenClosed;
@property BOOL preventsApplicationTerminationWhenModal;
- (void)setPreventsApplicationTerminationWhenModal:(BOOL)prevents;
@property BOOL hidesOnDeactivate;
@property (readonly) BOOL worksWhenModal;
@property BOOL acceptsMouseMovedEvents;
- (BOOL)isExcludedFromWindowsMenu;
- (BOOL)isAutodisplay;
@property (readonly, getter=isFlushWindowDisabled) BOOL flushWindowDisabled;
@property (readonly, strong) NSString *frameAutosaveName;
@property BOOL hasShadow;
@property BOOL ignoresMouseEvents;
@property NSSize aspectRatio;
@property NSSize contentAspectRatio;
@property BOOL autorecalculatesKeyViewLoop;
@property BOOL canHide;
@property (readonly) BOOL canStoreColor;
@property BOOL showsResizeIndicator;
@property BOOL showsToolbarButton;
@property BOOL displaysWhenScreenProfileChanges;
- (BOOL)isMovableByWindowBackground;
@property BOOL allowsToolTipsWhenApplicationIsInactive;

- (BOOL)autorecalculatesContentBorderThicknessForEdge:(NSRectEdge)edge;
- (CGFloat)contentBorderThicknessForEdge:(NSRectEdge)edge;

@property (strong) NSImage *miniwindowImage;
@property (copy) NSString *miniwindowTitle;
@property (readonly, strong) NSDockTile *dockTile;
@property (strong) NSColor *backgroundColor;
@property CGFloat alphaValue;
@property NSWindowDepth depthLimit;
@property NSSize resizeIncrements;
@property NSSize contentResizeIncrements;
@property BOOL preservesContentDuringLiveResize;
@property (strong) NSToolbar *toolbar;
@property (strong) NSView *initialFirstResponder;

- (void)setDelegate:delegate;
- (void)setFrame:(NSRect)frame display:(BOOL)display;
- (void)setFrame:(NSRect)frame display:(BOOL)display animate:(BOOL)flag;
- (void)setContentSize:(NSSize)contentSize;
- (void)setFrameOrigin:(NSPoint)point;
- (void)setFrameTopLeftPoint:(NSPoint)point;
- (void)setStyleMask:(NSUInteger)styleMask;
- (void)setMinSize:(NSSize)size;
- (void)setMaxSize:(NSSize)size;
- (void)setContentMinSize:(NSSize)value;
- (void)setContentMaxSize:(NSSize)value;
- (void)setContentBorderThickness:(CGFloat)thickness forEdge:(NSRectEdge)edge;
- (void)setMovable:(BOOL)movable;

- (void)setBackingType:(NSBackingStoreType)value;
- (void)setDynamicDepthLimit:(BOOL)value;
- (void)setOneShot:(BOOL)flag;
- (void)setReleasedWhenClosed:(BOOL)flag;
- (void)setHidesOnDeactivate:(BOOL)flag;
- (void)setAcceptsMouseMovedEvents:(BOOL)flag;
- (void)setExcludedFromWindowsMenu:(BOOL)value;
- (void)setAutodisplay:(BOOL)value;
- (void)setAutorecalculatesContentBorderThickness:(BOOL)automatic forEdge:(NSRectEdge)edge;
- (void)setTitle:(NSString *)title;
@property NSWindowTitleVisibility titleVisibility;
- (void)setTitleVisibility:(NSWindowTitleVisibility)visibility;
@property BOOL titlebarAppearsTransparent;
- (void)setTitlebarAppearsTransparent:(BOOL)transparent;
- (void)setTitleWithRepresentedFilename:(NSString *)filename;
- (void)setContentView:(NSView *)view;

- (void)setInitialFirstResponder:(NSView *)view;
- (void)setMiniwindowImage:(NSImage *)image;
- (void)setMiniwindowTitle:(NSString *)title;
- (void)setBackgroundColor:(NSColor *)color;
- (void)setAlphaValue:(CGFloat)value;
- (void)setToolbar:(NSToolbar *)toolbar;
- (void)setDefaultButtonCell:(NSButtonCell *)cell;
- (void)setWindowController:(NSWindowController *)value;
- (void)setDocumentEdited:(BOOL)flag;
- (void)setContentAspectRatio:(NSSize)value;
- (void)setHasShadow:(BOOL)value;
- (void)setIgnoresMouseEvents:(BOOL)value;
- (void)setAspectRatio:(NSSize)value;
- (void)setAutorecalculatesKeyViewLoop:(BOOL)value;
- (void)setCanHide:(BOOL)value;
- (void)setCanBecomeVisibleWithoutLogin:(BOOL)flag;
- (void)setCollectionBehavior:(NSWindowCollectionBehavior)behavior;
- (void)setLevel:(NSInteger)value;
- (void)setOpaque:(BOOL)value;
- (void)setParentWindow:(NSWindow *)value;
- (void)setPreservesContentDuringLiveResize:(BOOL)value;
- (void)setRepresentedFilename:(NSString *)value;
- (void)setRepresentedURL:(NSURL *)newURL;
- (void)setResizeIncrements:(NSSize)value;
- (void)setShowsResizeIndicator:(BOOL)value;
- (void)setShowsToolbarButton:(BOOL)value;
- (void)setContentResizeIncrements:(NSSize)value;
- (void)setDepthLimit:(NSWindowDepth)value;
- (void)setDisplaysWhenScreenProfileChanges:(BOOL)value;
- (void)setMovableByWindowBackground:(BOOL)value;
- (void)setAllowsToolTipsWhenApplicationIsInactive:(BOOL)value;

- (BOOL)setFrameUsingName:(NSString *)name;
- (BOOL)setFrameUsingName:(NSString *)name force:(BOOL)force;
- (BOOL)setFrameAutosaveName:(NSString *)name;
- (void)saveFrameUsingName:(NSString *)name;
- (void)setFrameFromString:(NSString *)value;
@property (readonly, strong) NSString *stringWithSavedFrame;

@property (readonly) NSInteger resizeFlags;
@property (readonly) CGFloat userSpaceScaleFactor;
@property (readonly, strong) NSResponder *firstResponder;

- (NSButton *)standardWindowButton:(NSWindowButton)value;
@property (strong) NSButtonCell *defaultButtonCell;
@property (readonly, strong) NSWindow *attachedSheet;

@property (strong) __kindof NSWindowController *windowController;
@property (readonly, strong) NSArray *drawers;

@property (readonly) NSInteger windowNumber;
- (NSInteger)gState;
@property (readonly, strong) NSScreen *screen;
@property (readonly, strong) NSScreen *deepestScreen;
@property (strong) NSColorSpace *colorSpace;
- (void)setColorSpace:(NSColorSpace *)newColorSpace;
@property (readonly, getter=isOnActiveSpace) BOOL onActiveSpace;
@property NSWindowSharingType sharingType;
- (void)setSharingType:(NSWindowSharingType)type;

- (BOOL)isDocumentEdited;
@property (readonly, getter=isZoomed) BOOL zoomed;
@property (readonly, getter=isResizable) BOOL resizable;
@property (readonly, getter=isMiniaturizable) BOOL miniaturizable;
@property (readonly, getter=isZoomable) BOOL zoomable;
@property (readonly, getter=isVisible) BOOL visible;
@property (readonly, getter=isKeyWindow) BOOL keyWindow;
@property (readonly, getter=isMainWindow) BOOL mainWindow;
@property (readonly, getter=isMiniaturized) BOOL miniaturized;
- (BOOL)isMovable;
@property (readonly) BOOL inLiveResize;
@property (readonly) BOOL canBecomeKeyWindow;
@property (readonly) BOOL canBecomeMainWindow;
@property BOOL canBecomeVisibleWithoutLogin;
@property NSWindowCollectionBehavior collectionBehavior;

- (NSPoint)convertBaseToScreen:(NSPoint)point;
- (NSPoint)convertScreenToBase:(NSPoint)point;

- (NSRect)frameRectForContentRect:(NSRect)rect;
- (NSRect)contentRectForFrameRect:(NSRect)rect;
@property (readonly) NSRect contentLayoutRect;
/* API 10.10: a layout guide for constraints that is contentLayoutRect, in
   the content view (nil while there is none). */
@property (readonly) id contentLayoutGuide API_AVAILABLE(macos(10.10));
@property (readonly) NSUserInterfaceLayoutDirection windowTitlebarLayoutDirection;
/* Whether the window shows on screen (API 10.9). */
@property (readonly) NSWindowOcclusionState occlusionState;
/* The line under the title bar (API 11). */
@property NSTitlebarSeparatorStyle titlebarSeparatorStyle;
/* Kept; the toolbar is drawn the same way for every style. */
@property NSWindowToolbarStyle toolbarStyle API_AVAILABLE(macos(11.0));
/* Kept; the title bar shows the title only. */
@property (copy) NSString *subtitle API_AVAILABLE(macos(11.0));
- (NSRect)constrainFrameRect:(NSRect)rect toScreen:(NSScreen *)screen;

@property (strong) NSWindow *parentWindow;
@property (readonly, strong) NSArray *childWindows;
- (void)addChildWindow:(NSWindow *)child ordered:(NSWindowOrderingMode)ordered;
- (void)removeChildWindow:(NSWindow *)child;

- (BOOL)makeFirstResponder:(NSResponder *)responder;

- (void)makeKeyWindow;
- (void)makeMainWindow;

- (void)becomeKeyWindow;
- (void)resignKeyWindow;
- (void)becomeMainWindow;
- (void)resignMainWindow;

- (NSTimeInterval)animationResizeTime:(NSRect)frame;

- (void)selectNextKeyView:sender;
- (void)selectPreviousKeyView:sender;
- (void)selectKeyViewFollowingView:(NSView *)view;
- (void)selectKeyViewPrecedingView:(NSView *)view;
- (void)recalculateKeyViewLoop;
@property (readonly) NSSelectionDirection keyViewSelectionDirection;

- (void)disableKeyEquivalentForDefaultButtonCell;
- (void)enableKeyEquivalentForDefaultButtonCell;

- (NSText *)fieldEditor:(BOOL)create forObject:object;
- (void)endEditingFor:object;

- (void)disableScreenUpdatesUntilFlush;
- (void)useOptimizedDrawing:(BOOL)flag;
@property BOOL viewsNeedDisplay;
- (void)setViewsNeedDisplay:(BOOL)flag;
- (void)disableFlushWindow;
- (void)enableFlushWindow;
- (void)flushWindow;
- (void)flushWindowIfNeeded;
- (void)displayIfNeeded;
- (void)display;

- (void)invalidateShadow;

- (void)cacheImageInRect:(NSRect)rect;
- (void)restoreCachedImage;
- (void)discardCachedImage;

@property (readonly) BOOL areCursorRectsEnabled;
- (void)disableCursorRects;
- (void)enableCursorRects;
- (void)discardCursorRects;
- (void)resetCursorRects;
- (void)invalidateCursorRectsForView:(NSView *)view;

- (void)close;
- (void)center;
- (void)performWindowDragWithEvent:(NSEvent *)event;
- (void)orderWindow:(NSWindowOrderingMode)place relativeTo:(NSInteger)relativeTo;
- (void)orderFrontRegardless;

@property (readonly) NSPoint mouseLocationOutsideOfEventStream;

@property (readonly, strong) NSEvent *currentEvent;
- (NSEvent *)nextEventMatchingMask:(NSEventMask)mask;
- (NSEvent *)nextEventMatchingMask:(NSEventMask)mask untilDate:(NSDate *)untilDate inMode:(NSString *)mode dequeue:(BOOL)dequeue;
- (void)discardEventsMatchingMask:(NSEventMask)mask beforeEvent:(NSEvent *)event;

- (void)sendEvent:(NSEvent *)event;
- (void)postEvent:(NSEvent *)event atStart:(BOOL)atStart;

- (BOOL)tryToPerform:(SEL)selector with:object;
- (void)keyDown:(NSEvent *)event;

- (NSPoint)cascadeTopLeftFromPoint:(NSPoint)topLeftPoint;

- (NSData *)dataWithEPSInsideRect:(NSRect)rect;
- (NSData *)dataWithPDFInsideRect:(NSRect)rect;

- (void)registerForDraggedTypes:(NSArray *)types;
- (void)unregisterDraggedTypes;

- (void)dragImage:(NSImage *)image at:(NSPoint)location offset:(NSSize)offset event:(NSEvent *)event pasteboard:(NSPasteboard *)pasteboard source:source slideBack:(BOOL)slideBack;

- validRequestorForSendType:(NSString *)sendType returnType:(NSString *)returnType;

- (void)update;

- (void)makeKeyAndOrderFront:sender;
- (void)orderFront:sender;
- (void)orderBack:sender;
- (void)orderOut:sender;

- (void)performClose:sender;
- (void)performMiniaturize:sender;
- (void)performZoom:sender;

- (void)zoom:sender;
- (void)miniaturize:sender;
- (void)deminiaturize:sender;
- (void)print:sender;

- (void)toggleToolbarShown:sender;
- (void)runToolbarCustomizationPalette:sender;


- (NSRect)convertRectToScreen:(NSRect)rect;
- (NSRect)convertRectFromScreen:(NSRect)rect;
- (NSPoint)convertPointToScreen:(NSPoint)point;
- (NSPoint)convertPointFromScreen:(NSPoint)point;
- (void)toggleFullScreen:(id)sender;
@property NSSize minFullScreenContentSize;
@property NSSize maxFullScreenContentSize;
@property NSWindowAnimationBehavior animationBehavior;
- (void)invalidateRestorableState;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isAutodisplay) BOOL autodisplay;
@property (getter=isDocumentEdited) BOOL documentEdited;
@property (getter=isExcludedFromWindowsMenu) BOOL excludedFromWindowsMenu;
@property (getter=isMovable) BOOL movable;
@property (getter=isMovableByWindowBackground) BOOL movableByWindowBackground;
@property (getter=isOneShot) BOOL oneShot;
@property (getter=isOpaque) BOOL opaque;
@property (getter=isReleasedWhenClosed) BOOL releasedWhenClosed;
@property(getter=isRestorable) BOOL restorable;
@property(assign) Class restorationClass;
- (void)disableSnapshotRestoration;
- (void)enableSnapshotRestoration;

@end

@class NSWindowTab, NSWindowTabGroup;

/* Window tabs (API 22, NSWindowTabGroup.m): windows with the same tabbing
   identifier shown as the tabs of one window. */
@interface NSWindow (NSWindowTabbing)
@property (class) BOOL allowsAutomaticWindowTabbing;
@property NSWindowTabbingMode tabbingMode;
@property (copy) NSString *tabbingIdentifier;
@property (readonly, copy) NSArray<NSWindow *> *tabbedWindows;
@property (readonly, strong) NSWindowTab *tab;
@property (readonly, weak) NSWindowTabGroup *tabGroup;
- (void)addTabbedWindow:(NSWindow *)window ordered:(NSWindowOrderingMode)ordered;
- (void)selectNextTab:(id)sender;
- (void)selectPreviousTab:(id)sender;
- (void)moveTabToNewWindow:(id)sender;
- (void)mergeAllWindows:(id)sender;
- (void)toggleTabBar:(id)sender;
- (void)toggleTabOverview:(id)sender;
@end


/* The window's delegate (API 19: a formal protocol, every method optional). */
@protocol NSWindowDelegate <NSObject>

@optional

- (void)windowWillBeginSheet:(NSNotification *)note;
- (void)windowDidEndSheet:(NSNotification *)note;
- (void)windowDidChangeBackingProperties:(NSNotification *)note;
- (NSRect)window:(NSWindow *)window willPositionSheet:(NSWindow *)sheet usingRect:(NSRect)rect;

- (void)windowDidChangeScreen:(NSNotification *)note;
- (void)windowDidChangeOcclusionState:(NSNotification *)note;
- (void)windowDidChangeScreenProfile:(NSNotification *)note;
- (void)windowDidExpose:(NSNotification *)note;
- (BOOL)windowShouldZoom:(NSWindow *)sender toFrame:(NSRect)frame;

- windowWillReturnFieldEditor:(NSWindow *)sender toObject:object;

- (NSRect)windowWillUseStandardFrame:(NSWindow *)sender defaultFrame:(NSRect)frame;

- (NSUndoManager *)windowWillReturnUndoManager:(NSWindow *)window;
- (void)windowDidBecomeKey:(NSNotification *)note;
- (void)windowDidResignKey:(NSNotification *)note;
- (void)windowDidBecomeMain:(NSNotification *)note;
- (void)windowDidResignMain:(NSNotification *)note;
- (void)windowWillMiniaturize:(NSNotification *)note;
- (void)windowDidMiniaturize:(NSNotification *)note;
- (void)windowDidDeminiaturize:(NSNotification *)note;
- (void)windowWillMove:(NSNotification *)note;
- (void)windowDidMove:(NSNotification *)note;
- (NSSize)windowWillResize:(NSWindow *)sender toSize:(NSSize)size;
- (void)windowDidResize:(NSNotification *)note;
- (void)windowWillEnterFullScreen:(NSNotification *)note;
- (void)windowDidEnterFullScreen:(NSNotification *)note;
- (void)windowWillExitFullScreen:(NSNotification *)note;
- (void)windowDidExitFullScreen:(NSNotification *)note;
- (void)windowDidUpdate:(NSNotification *)note;
- (BOOL)windowShouldClose:sender;
- (void)windowWillClose:(NSNotification *)note;

@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSWindow_delegate)

- (void)windowWillBeginSheet:(NSNotification *)note;
- (void)windowDidEndSheet:(NSNotification *)note;
- (void)windowDidChangeBackingProperties:(NSNotification *)note;
- (NSRect)window:(NSWindow *)window willPositionSheet:(NSWindow *)sheet usingRect:(NSRect)rect;

- (void)windowDidChangeScreen:(NSNotification *)note;
- (void)windowDidChangeOcclusionState:(NSNotification *)note;
- (void)windowDidChangeScreenProfile:(NSNotification *)note;
- (void)windowDidExpose:(NSNotification *)note;
- (BOOL)windowShouldZoom:(NSWindow *)sender toFrame:(NSRect)frame;

- windowWillReturnFieldEditor:(NSWindow *)sender toObject:object;

- (NSRect)windowWillUseStandardFrame:(NSWindow *)sender defaultFrame:(NSRect)frame;

- (NSUndoManager *)windowWillReturnUndoManager:(NSWindow *)window;
- (void)windowDidBecomeKey:(NSNotification *)note;
- (void)windowDidResignKey:(NSNotification *)note;
- (void)windowDidBecomeMain:(NSNotification *)note;
- (void)windowDidResignMain:(NSNotification *)note;
- (void)windowWillMiniaturize:(NSNotification *)note;
- (void)windowDidMiniaturize:(NSNotification *)note;
- (void)windowDidDeminiaturize:(NSNotification *)note;
- (void)windowWillMove:(NSNotification *)note;
- (void)windowDidMove:(NSNotification *)note;
- (NSSize)windowWillResize:(NSWindow *)sender toSize:(NSSize)size;
- (void)windowDidResize:(NSNotification *)note;
- (void)windowWillEnterFullScreen:(NSNotification *)note;
- (void)windowDidEnterFullScreen:(NSNotification *)note;
- (void)windowWillExitFullScreen:(NSNotification *)note;
- (void)windowDidExitFullScreen:(NSNotification *)note;
- (void)windowDidUpdate:(NSNotification *)note;
- (BOOL)windowShouldClose:sender;
- (void)windowWillClose:(NSNotification *)note;

@end
#endif

//private
APPKIT_EXPORT NSNotificationName const NSWindowWillAnimateNotification NS_SWIFT_NAME(NSWindow.willAnimateNotification);
APPKIT_EXPORT NSNotificationName const NSWindowAnimatingNotification NS_SWIFT_NAME(NSWindow.animatingNotification);
/* Minkar: a window's animator (its opacity moves through it, as a
   view's properties do) and its backing scale (API 10.7). */
@interface NSWindow (MinkarWindowExtras) <NSAnimatablePropertyContainer>
/* AppleWindowTabbingMode (always, fullscreen, the default, or manual),
   which the Dock pane sets. */
@property (class, readonly) NSWindowUserTabbingPreference userTabbingPreference;
- (instancetype)animator;
@property (readonly) CGFloat backingScaleFactor;
/* Window coordinates to the backing store's pixels and back (API 10.7):
   both start at the window's bottom left; a pixel is 1/scale points. */
- (NSPoint)convertPointToBacking:(NSPoint)point;
- (NSPoint)convertPointFromBacking:(NSPoint)point;
- (NSRect)convertRectToBacking:(NSRect)rect;
- (NSRect)convertRectFromBacking:(NSRect)rect;
- (NSRect)backingAlignedRect:(NSRect)rect options:(NSAlignmentOptions)options;
@end

APPKIT_EXPORT NSNotificationName const NSWindowDidAnimateNotification NS_SWIFT_NAME(NSWindow.didAnimateNotification);

/* Minkar (API 23): a display link at the refresh rate of the display the
   window is on. It does not call its target while the window is not
   visible or is miniaturized. Add it to a run loop to start it. */
@class CADisplayLink;
@interface NSWindow (NSDisplayLink)
- (CADisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)selector API_AVAILABLE(macos(14.0));
@end
