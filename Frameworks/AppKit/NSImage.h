/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/AppKitExport.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSBitmapImageRep.h>

@class NSImageRep, NSGraphicsContext, NSPasteboard;

typedef enum {
    NSImageCacheDefault,
    NSImageCacheAlways,
    NSImageCacheBySize,
    NSImageCacheNever,
} NSImageCacheMode;

typedef NS_ENUM(NSInteger, NSImageResizingMode) {
    NSImageResizingModeTile = 0,
    NSImageResizingModeStretch = 1,
};

/* The standard images' names (API 19): AppKit has an image for each. */
typedef NSString *NSImageName;

APPKIT_EXPORT NSImageName const NSImageNameAddTemplate;
APPKIT_EXPORT NSImageName const NSImageNameRemoveTemplate;
APPKIT_EXPORT NSImageName const NSImageNameActionTemplate;

/* The Touch Bar's template images (there is no Touch Bar: no images). */
APPKIT_EXPORT NSImageName const NSImageNameTouchBarAddTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarAlarmTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarAudioInputMuteTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarAudioInputTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarAudioOutputMuteTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarAudioOutputVolumeHighTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarAudioOutputVolumeLowTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarAudioOutputVolumeMediumTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarAudioOutputVolumeOffTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarBookmarksTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarColorPickerTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarColorPickerFill;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarComposeTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarDeleteTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarDownloadTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarEnterFullScreenTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarExitFullScreenTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarFastForwardTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarFolderCopyToTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarFolderMoveToTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarFolderTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarGetInfoTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarGoBackTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarGoDownTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarGoForwardTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarGoUpTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarHistoryTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarIconViewTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarListViewTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarMailTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarNewFolderTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarNewMessageTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarOpenInBrowserTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarPauseTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarPlayPauseTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarPlayTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarQuickLookTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarRecordStartTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarRecordStopTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarRefreshTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarRemoveTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarRewindTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarRotateLeftTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarRotateRightTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSearchTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarShareTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSidebarTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSkipAhead15SecondsTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSkipAhead30SecondsTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSkipAheadTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSkipBack15SecondsTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSkipBack30SecondsTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSkipBackTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSkipToEndTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSkipToStartTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarSlideshowTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTagIconTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextBoldTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextBoxTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextCenterAlignTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextItalicTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextJustifiedAlignTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextLeftAlignTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextListTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextRightAlignTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextStrikethroughTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarTextUnderlineTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarUserAddTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarUserGroupTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarUserTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarVolumeDownTemplate;
APPKIT_EXPORT NSImageName const NSImageNameTouchBarVolumeUpTemplate;
APPKIT_EXPORT NSImageName const NSImageNameSmartBadgeTemplate;
APPKIT_EXPORT NSImageName const NSImageNameIconViewTemplate;
APPKIT_EXPORT NSImageName const NSImageNameListViewTemplate;
APPKIT_EXPORT NSImageName const NSImageNameColumnViewTemplate;
APPKIT_EXPORT NSImageName const NSImageNameFlowViewTemplate;
APPKIT_EXPORT NSImageName const NSImageNamePathTemplate;
APPKIT_EXPORT NSImageName const NSImageNameInvalidDataFreestandingTemplate;
APPKIT_EXPORT NSImageName const NSImageNameLockLockedTemplate;
APPKIT_EXPORT NSImageName const NSImageNameLockUnlockedTemplate;
APPKIT_EXPORT NSImageName const NSImageNameGoRightTemplate;
APPKIT_EXPORT NSImageName const NSImageNameGoLeftTemplate;
APPKIT_EXPORT NSImageName const NSImageNameGoForwardTemplate;
APPKIT_EXPORT NSImageName const NSImageNameGoBackTemplate;
APPKIT_EXPORT NSImageName const NSImageNameRightFacingTriangleTemplate;
APPKIT_EXPORT NSImageName const NSImageNameLeftFacingTriangleTemplate;
APPKIT_EXPORT NSImageName const NSImageNameRevealFreestandingTemplate;
APPKIT_EXPORT NSImageName const NSImageNameFollowLinkFreestandingTemplate;
APPKIT_EXPORT NSImageName const NSImageNameEnterFullScreenTemplate;
APPKIT_EXPORT NSImageName const NSImageNameExitFullScreenTemplate;
APPKIT_EXPORT NSImageName const NSImageNameStopProgressTemplate;
APPKIT_EXPORT NSImageName const NSImageNameStopProgressFreestandingTemplate;
APPKIT_EXPORT NSImageName const NSImageNameRefreshTemplate;
APPKIT_EXPORT NSImageName const NSImageNameRefreshFreestandingTemplate;
APPKIT_EXPORT NSImageName const NSImageNameQuickLookTemplate;
APPKIT_EXPORT NSImageName const NSImageNameSlideshowTemplate;
APPKIT_EXPORT NSImageName const NSImageNameHomeTemplate;
APPKIT_EXPORT NSImageName const NSImageNameBookmarksTemplate;
APPKIT_EXPORT NSImageName const NSImageNameShareTemplate;
APPKIT_EXPORT NSImageName const NSImageNameMenuOnStateTemplate;
APPKIT_EXPORT NSImageName const NSImageNameMenuMixedStateTemplate;
APPKIT_EXPORT NSImageName const NSImageNameApplicationIcon;
APPKIT_EXPORT NSImageName const NSImageNameCaution;
APPKIT_EXPORT NSImageName const NSImageNameInfo;
APPKIT_EXPORT NSImageName const NSImageNameAdvanced;
APPKIT_EXPORT NSImageName const NSImageNamePreferencesGeneral;
APPKIT_EXPORT NSImageName const NSImageNameFolder;
APPKIT_EXPORT NSImageName const NSImageNameFolderBurnable;
APPKIT_EXPORT NSImageName const NSImageNameFolderSmart;
APPKIT_EXPORT NSImageName const NSImageNameTrashEmpty;
APPKIT_EXPORT NSImageName const NSImageNameTrashFull;
APPKIT_EXPORT NSImageName const NSImageNameComputer;
APPKIT_EXPORT NSImageName const NSImageNameNetwork;
APPKIT_EXPORT NSImageName const NSImageNameBonjour;
APPKIT_EXPORT NSImageName const NSImageNameMultipleDocuments;
APPKIT_EXPORT NSImageName const NSImageNameUser;
APPKIT_EXPORT NSImageName const NSImageNameUserGroup;
APPKIT_EXPORT NSImageName const NSImageNameEveryone;
APPKIT_EXPORT NSImageName const NSImageNameUserGuest;
APPKIT_EXPORT NSImageName const NSImageNameColorPanel;
APPKIT_EXPORT NSImageName const NSImageNameFontPanel;
APPKIT_EXPORT NSImageName const NSImageNameStatusAvailable;
APPKIT_EXPORT NSImageName const NSImageNameStatusPartiallyAvailable;
APPKIT_EXPORT NSImageName const NSImageNameStatusUnavailable;
APPKIT_EXPORT NSImageName const NSImageNameStatusNone;

@interface NSImage : NSObject <NSCopying, NSSecureCoding> {
    NSString *_name;
    NSSize _size;
    NSColor *_backgroundColor;
    NSMutableArray *_representations;
    id _delegate;
    BOOL _isFlipped;
    BOOL _isTemplate;
    BOOL _scalesWhenResized;
    BOOL _matchesOnMultipleResolution;
    BOOL _usesEPSOnResolutionMismatch;
    BOOL _prefersColorMatch;
    BOOL _isCachedSeparately;
    BOOL _cacheDepthMatchesImageDepth;
    BOOL _isDataRetained;
    BOOL _cacheIsValid;
    NSImageCacheMode _cacheMode;
}

+ (NSArray *)imageFileTypes;
+ (NSArray *)imageUnfilteredFileTypes;
+ (NSArray *)imagePasteboardTypes;
+ (NSArray *)imageUnfilteredPasteboardTypes;


+ imageNamed:(NSString *)name;
/* API 20: the system's symbols (Minkar's own art); nil for a name it has not. */
+ (NSImage *)imageWithSystemSymbolName:(NSString *)symbolName accessibilityDescription:(NSString *)description API_AVAILABLE(macos(11.0));

- initWithSize:(NSSize)size;
- initWithData:(NSData *)data;
- initWithContentsOfFile:(NSString *)path;
- initWithContentsOfURL:(NSURL *)url;
- initWithCGImage:(CGImageRef)cgImage size:(NSSize)size;

- initWithPasteboard:(NSPasteboard *)pasteboard;
- initByReferencingFile:(NSString *)path;
- initByReferencingURL:(NSURL *)url;

@property (readonly, strong) NSString *name;
@property NSSize size;
@property (strong) NSColor *backgroundColor;
- (BOOL)isFlipped;
- (BOOL)isTemplate;
@property BOOL scalesWhenResized;
@property BOOL matchesOnMultipleResolution;
@property BOOL usesEPSOnResolutionMismatch;
@property BOOL prefersColorMatch;
@property NSImageCacheMode cacheMode;
- (BOOL)isCachedSeparately;
@property BOOL cacheDepthMatchesImageDepth;
- (BOOL)isDataRetained;
@property (assign) id delegate;

- (BOOL)setName:(NSString *)value;
- (void)setSize:(NSSize)value;
- (void)setBackgroundColor:(NSColor *)value;
- (void)setFlipped:(BOOL)value;
- (void)setTemplate:(BOOL)value;
- (void)setScalesWhenResized:(BOOL)value;
- (void)setMatchesOnMultipleResolution:(BOOL)value;
- (void)setUsesEPSOnResolutionMismatch:(BOOL)value;
- (void)setPrefersColorMatch:(BOOL)value;
- (void)setCacheMode:(NSImageCacheMode)value;
- (void)setCachedSeparately:(BOOL)value;
- (void)setCacheDepthMatchesImageDepth:(BOOL)value;
- (void)setDataRetained:(BOOL)value;
- (void)setDelegate:delegate;

@property (readonly, getter=isValid) BOOL valid;

@property (readonly, strong) NSArray *representations;
- (void)addRepresentation:(NSImageRep *)representation;
- (void)addRepresentations:(NSArray *)array;
- (void)removeRepresentation:(NSImageRep *)representation;
- (NSImageRep *)bestRepresentationForDevice:(NSDictionary *)device;
- (NSImageRep *)bestRepresentationForRect:(NSRect)rect context:(NSGraphicsContext *)context hints:(NSDictionary *)hints;
/* The edges kept as they are when the image is drawn larger (10.10), and how
   the part between them fills the rest. */
@property NSEdgeInsets capInsets;
@property NSImageResizingMode resizingMode;

- (void)recache;
- (void)cancelIncrementalLoad;

@property (readonly, strong) NSData *TIFFRepresentation;
- (NSData *)TIFFRepresentationUsingCompression:(NSTIFFCompression)compression factor:(CGFloat)factor;

- (void)lockFocus;
- (void)lockFocusOnRepresentation:(NSImageRep *)representation;
- (void)unlockFocus;

- (BOOL)drawRepresentation:(NSImageRep *)representation inRect:(NSRect)rect;

- (void)compositeToPoint:(NSPoint)point fromRect:(NSRect)rect operation:(NSCompositingOperation)operation;
- (void)compositeToPoint:(NSPoint)point fromRect:(NSRect)rect operation:(NSCompositingOperation)operation fraction:(CGFloat)fraction;

- (void)compositeToPoint:(NSPoint)point operation:(NSCompositingOperation)operation;
- (void)compositeToPoint:(NSPoint)point operation:(NSCompositingOperation)operation fraction:(CGFloat)fraction;

- (void)dissolveToPoint:(NSPoint)point fraction:(CGFloat)fraction;
- (void)dissolveToPoint:(NSPoint)point fromRect:(NSRect)rect fraction:(CGFloat)fraction;

- (void)drawAtPoint:(NSPoint)point fromRect:(NSRect)source operation:(NSCompositingOperation)operation fraction:(CGFloat)fraction;
- (void)drawInRect:(NSRect)rect fromRect:(NSRect)source operation:(NSCompositingOperation)operation fraction:(CGFloat)fraction;
/* API 19: with respectFlipped, the image is upright in a flipped view. */
- (void)drawInRect:(NSRect)rect fromRect:(NSRect)source operation:(NSCompositingOperation)operation fraction:(CGFloat)fraction respectFlipped:(BOOL)respectFlipped hints:(NSDictionary *)hints;
- (void)drawInRect:(NSRect)rect;


+ (NSImage *)imageWithSize:(NSSize)size flipped:(BOOL)drawingHandlerShouldBeCalledWithFlippedContext drawingHandler:(BOOL (^)(NSRect dstRect))drawingHandler;
- (void)lockFocusFlipped:(BOOL)flipped;
- (CGImageRef)CGImageForProposedRect:(NSRect *)proposedDestRect context:(NSGraphicsContext *)referenceContext hints:(NSDictionary *)hints;
- (id)layerContentsForContentsScale:(CGFloat)layerContentsScale;
- (CGFloat)recommendedLayerContentsScale:(CGFloat)preferredContentsScale;
- (id)initWithIconRef:(struct OpaqueIconRef *)iconRef;
+ (NSArray *)imageTypes;
+ (NSArray *)imageUnfilteredTypes;
+ (BOOL)canInitWithPasteboard:(NSPasteboard *)pasteboard;
@property (copy) NSString *accessibilityDescription;
@property NSRect alignmentRect;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isCachedSeparately) BOOL cachedSeparately;
@property (getter=isDataRetained) BOOL dataRetained;
@property (getter=isFlipped) BOOL flipped;
#ifndef __cplusplus
@property (getter=isTemplate) BOOL template;  /* a C++ keyword */
#endif
@end

@interface NSBundle (NSImage)
- (NSString *)pathForImageResource:(NSString *)name;
- (NSImage *)imageForResource:(NSString *)name;
/* Minkar: the URL of the image resource pathForImageResource: finds (a
   name with or without its extension), nil when there is none. */
- (NSURL *)URLForImageResource:(NSString *)name;

@end

/* Minkar: read from and written to a pasteboard by its types. */
#import <AppKit/NSPasteboard.h>
@interface NSImage (NSPasteboardSupport) <NSPasteboardWriting, NSPasteboardReading>
@end
