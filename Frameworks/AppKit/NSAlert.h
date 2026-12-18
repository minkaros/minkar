/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSObject.h>
#import <AppKit/NSApplication.h>

@class NSButton, NSImage, NSArray, NSWindow, NSError, NSView, NSMutableArray;

/* Minkar: the names of API 10.12 (NSAlertStyle*) beside the older ones. */
typedef NS_ENUM(NSUInteger, NSAlertStyle) {
    NSAlertStyleWarning = 0,
    NSAlertStyleInformational = 1,
    NSAlertStyleCritical = 2,
    NSWarningAlertStyle NS_SWIFT_UNAVAILABLE("Use NSAlertStyleWarning") = NSAlertStyleWarning,
    NSInformationalAlertStyle NS_SWIFT_UNAVAILABLE("Use NSAlertStyleInformational") = NSAlertStyleInformational,
    NSCriticalAlertStyle NS_SWIFT_UNAVAILABLE("Use NSAlertStyleCritical") = NSAlertStyleCritical,
};

static const NSModalResponse NSAlertFirstButtonReturn = 1000;
static const NSModalResponse NSAlertSecondButtonReturn = 1001;
static const NSModalResponse NSAlertThirdButtonReturn = 1002;

NS_SWIFT_UI_ACTOR
@interface NSAlert : NSObject {
    id _delegate;
    NSAlertStyle _style;
    NSImage *_icon;
    NSString *_messageText;
    NSString *_informativeText;
    NSView *_accessoryView;
    BOOL _showsHelp;
    BOOL _showsSuppressionButton;
    NSString *_helpAnchor;
    NSMutableArray *_buttons;
    NSButton *_suppressionButton;
    NSWindow *_window;

    BOOL _needsLayout;
    id _sheetDelegate;
    SEL _sheetDidEnd;
    void (^_sheetHandler)(NSModalResponse);
}

+ (NSAlert *)alertWithError:(NSError *)error;
+ (NSAlert *)alertWithMessageText:(NSString *)messageText defaultButton:(NSString *)defaultTitle alternateButton:(NSString *)alternateTitle otherButton:(NSString *)otherTitle informativeTextWithFormat:(NSString *)format, ...;

@property (assign) id delegate;
@property NSAlertStyle alertStyle;
@property (strong) NSImage *icon;
@property (copy) NSString *messageText;
@property (copy) NSString *informativeText;
@property (strong) NSView *accessoryView;
@property BOOL showsHelp;
@property BOOL showsSuppressionButton;
@property (copy) NSString *helpAnchor;
@property (readonly, strong) NSArray *buttons;
@property (readonly, strong) NSButton *suppressionButton;
@property (readonly, strong) NSWindow *window;

- (void)setDelegate:delegate;
- (void)setAlertStyle:(NSAlertStyle)value;
- (void)setIcon:(NSImage *)value;
- (void)setMessageText:(NSString *)value;
- (void)setInformativeText:(NSString *)value;
- (void)setAccessoryView:(NSView *)value;
- (void)setShowsHelp:(BOOL)value;
- (void)setShowsSuppressionButton:(BOOL)value;
- (void)setHelpAnchor:(NSString *)value;

- (NSButton *)addButtonWithTitle:(NSString *)title;

- (void)layout;

- (void)beginSheetModalForWindow:(NSWindow *)window modalDelegate:delegate didEndSelector:(SEL)selector contextInfo:(void *)info;
/* The alert as a sheet of window; handler gets the button's response
   (API 10.9). */
- (void)beginSheetModalForWindow:(NSWindow *)window completionHandler:(void (^)(NSModalResponse returnCode))handler;
- (NSModalResponse)runModal;

@end

/* Minkar: the formal protocol of the methods below, with its public name. */
@protocol NSAlertDelegate <NSObject>
@optional
- (BOOL)alertShowHelp:(NSAlert *)alert;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSAlertDelegate)
- (BOOL)alertShowHelp:(NSAlert *)alert;
@end
#endif
