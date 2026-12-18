/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSWindow.h>
#import <AppKit/NSApplication.h>

enum {
    NSUtilityWindowMask = 0x10,
    NSDocModalWindowMask = 0x40,
    NSNonactivatingPanelMask = 0x80,
    NSHUDWindowMask = 0x2000,
};

@interface NSPanel : NSWindow {
    BOOL _worksWhenModal;
    BOOL _becomesKeyOnlyIfNeeded;
    BOOL _isFloatingPanel;
}

@property BOOL worksWhenModal;
@property BOOL becomesKeyOnlyIfNeeded;
- (BOOL)isFloatingPanel;

- (void)setWorksWhenModal:(BOOL)flag;
- (void)setFloatingPanel:(BOOL)flag;
- (void)setBecomesKeyOnlyIfNeeded:(BOOL)flag;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isFloatingPanel) BOOL floatingPanel;
@end

enum {
    NSAlertErrorReturn = -2,
    NSAlertOtherReturn = -1,
    NSAlertAlternateReturn = 0,
    NSAlertDefaultReturn = 1
};

enum {
    NSCancelButton,
    NSOKButton
};

static const NSModalResponse NSModalResponseOK = 1;
static const NSModalResponse NSModalResponseCancel = 0;

APPKIT_EXPORT int NSRunAlertPanel(NSString *title, NSString *message, NSString *defaultButton, NSString *alternateButton, NSString *otherButton, ...);
APPKIT_EXPORT int NSRunInformationalAlertPanel(NSString *title, NSString *msgFormat, NSString *defaultButton, NSString *alternateButton, NSString *otherButton, ...);
APPKIT_EXPORT int NSRunCriticalAlertPanel(NSString *title, NSString *msgFormat, NSString *defaultButton, NSString *alternateButton, NSString *otherButton, ...);
/* The panel NSRunAlertPanel runs, made and not shown: run it with
   -[NSApplication runModalForWindow:], then NSReleaseAlertPanel. */
APPKIT_EXPORT id NSGetAlertPanel(NSString *title, NSString *msgFormat, NSString *defaultButton, NSString *alternateButton, NSString *otherButton, ...);
APPKIT_EXPORT id NSGetInformationalAlertPanel(NSString *title, NSString *msgFormat, NSString *defaultButton, NSString *alternateButton, NSString *otherButton, ...);
APPKIT_EXPORT id NSGetCriticalAlertPanel(NSString *title, NSString *msgFormat, NSString *defaultButton, NSString *alternateButton, NSString *otherButton, ...);
APPKIT_EXPORT void NSReleaseAlertPanel(id panel);
APPKIT_EXPORT void NSBeginAlertSheet(NSString *title, NSString *defaultButton, NSString *alternateButton, NSString *otherButton, NSWindow *documentWindow, id modalDelegate, SEL didEndSelector, SEL didDismissSelector, void *contextInfo, NSString *message, ...);
APPKIT_EXPORT void NSBeginCriticalAlertSheet(NSString *title, NSString *defaultButton, NSString *alternateButton, NSString *otherButton, NSWindow *documentWindow, id modalDelegate, SEL didEndSelector, SEL didDismissSelector, void *contextInfo, NSString *message, ...);
APPKIT_EXPORT void NSBeginInformationalAlertSheet(NSString *title, NSString *defaultButton, NSString *alternateButton, NSString *otherButton, NSWindow *documentWindow, id modalDelegate, SEL didEndSelector, SEL didDismissSelector, void *contextInfo, NSString *message, ...);
