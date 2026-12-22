/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSView.h>
#import <Foundation/NSNotification.h>
#import <AppKit/NSSpellProtocol.h>

@class NSColor, NSFont;

enum {
    NSEnterCharacter = 0x0003,
    NSBackspaceCharacter = 0x0008,
    NSTabCharacter = 0x0009,
    NSNewlineCharacter = 0x000A,
    NSFormFeedCharacter = 0x000C,
    NSCarriageReturnCharacter = 0x000D,
    NSBackTabCharacter = 0x0019,
    NSDeleteCharacter = 0x007F,

    NSLineSeparatorCharacter = 0x2028,
    NSParagraphSeparatorCharacter = 0x2029
};

typedef NS_ENUM(NSInteger, NSTextAlignment) {
    NSTextAlignmentLeft = 0,
    NSTextAlignmentRight = 1,
    NSTextAlignmentCenter = 2,
    NSTextAlignmentJustified = 3,
    NSTextAlignmentNatural = 4,
    NSLeftTextAlignment NS_SWIFT_UNAVAILABLE("Use NSTextAlignmentLeft") = NSTextAlignmentLeft,
    NSRightTextAlignment NS_SWIFT_UNAVAILABLE("Use NSTextAlignmentRight") = NSTextAlignmentRight,
    NSCenterTextAlignment NS_SWIFT_UNAVAILABLE("Use NSTextAlignmentCenter") = NSTextAlignmentCenter,
    NSJustifiedTextAlignment NS_SWIFT_UNAVAILABLE("Use NSTextAlignmentJustified") = NSTextAlignmentJustified,
    NSNaturalTextAlignment NS_SWIFT_UNAVAILABLE("Use NSTextAlignmentNatural") = NSTextAlignmentNatural
};

enum {
    NSIllegalTextMovement = 0x00,
    NSReturnTextMovement = 0x10,
    NSTabTextMovement = 0x11,
    NSBacktabTextMovement = 0x12,
    NSLeftTextMovement = 0x13,
    NSRightTextMovement = 0x14,
    NSUpTextMovement = 0x15,
    NSDownTextMovement = 0x16,
    NSCancelTextMovement = 0x17,
    NSOtherTextMovement = 0
};

typedef enum {
    NSWritingDirectionNatural = -1,
    NSWritingDirectionLeftToRight,
    NSWritingDirectionRightToLeft,
} NSWritingDirection;

APPKIT_EXPORT NSNotificationName const NSTextDidBeginEditingNotification NS_SWIFT_NAME(NSText.didBeginEditingNotification);
APPKIT_EXPORT NSNotificationName const NSTextDidEndEditingNotification NS_SWIFT_NAME(NSText.didEndEditingNotification);
APPKIT_EXPORT NSNotificationName const NSTextDidChangeNotification NS_SWIFT_NAME(NSText.didChangeNotification);
/* The key of the text movement in NSTextDidEndEditingNotification. */
APPKIT_EXPORT NSString *const NSTextMovementUserInfoKey NS_SWIFT_NAME(NSText.movementUserInfoKey);

@interface NSText : NSView <NSChangeSpelling, NSIgnoreMisspelledWords>

@property (assign) id delegate;
@property (copy) NSString *string;
- (NSData *)RTFFromRange:(NSRange)range;
- (NSData *)RTFDFromRange:(NSRange)range;

- (BOOL)isEditable;
- (BOOL)isSelectable;
- (BOOL)isRichText;
- (BOOL)isFieldEditor;
@property BOOL usesFontPanel;
@property BOOL importsGraphics;

@property (strong) NSFont *font;
@property NSTextAlignment alignment;

@property (strong) NSColor *textColor;

@property BOOL drawsBackground;
@property (strong) NSColor *backgroundColor;

- (BOOL)isHorizontallyResizable;
- (BOOL)isVerticallyResizable;
@property NSSize maxSize;
@property NSSize minSize;

@property NSRange selectedRange;

- (void)setDelegate:delegate;
- (void)setString:(NSString *)string;

- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string;

- (BOOL)readRTFDFromFile:(NSString *)path;
/* An RTFD package: a directory holding the text as TXT.rtf. Attachments
   are not written (the RTF writer does not write them yet). */
- (BOOL)writeRTFDToFile:(NSString *)path atomically:(BOOL)flag;
- (void)replaceCharactersInRange:(NSRange)range withRTF:(NSData *)rtf;
- (void)replaceCharactersInRange:(NSRange)range withRTFD:(NSData *)rtfd;

- (void)setEditable:(BOOL)flag;
- (void)setSelectable:(BOOL)flag;
- (void)setRichText:(BOOL)flag;
- (void)setFieldEditor:(BOOL)flag;
- (void)setUsesFontPanel:(BOOL)value;
- (void)setImportsGraphics:(BOOL)value;

- (void)setFont:(NSFont *)font;
- (void)setFont:(NSFont *)font range:(NSRange)range;
- (void)setAlignment:(NSTextAlignment)alignment;
- (void)setAlignment:(NSTextAlignment)alignment range:(NSRange)range;

- (void)setTextColor:(NSColor *)color;
- (void)setTextColor:(NSColor *)color range:(NSRange)range;

- (void)setDrawsBackground:(BOOL)flag;
- (void)setBackgroundColor:(NSColor *)color;

- (void)setHorizontallyResizable:(BOOL)flag;
- (void)setVerticallyResizable:(BOOL)flag;
- (void)setMaxSize:(NSSize)size;
- (void)setMinSize:(NSSize)size;

- (void)setSelectedRange:(NSRange)range;

- (void)sizeToFit;

- (void)scrollRangeToVisible:(NSRange)range;

- (void)changeFont:(id)sender;
- (void)alignCenter:sender;
- (void)alignLeft:sender;
- (void)alignRight:sender;
- (void)underline:sender;
- (void)cut:sender;
- (void)copy:sender;
- (void)paste:sender;
- (void)selectAll:sender;
- (void) delete:sender;
- (void)toggleRuler:sender;
- (void)copyRuler:sender;
- (void)pasteRuler:sender;

- (void)showGuessPanel:sender;
- (void)checkSpelling:sender;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isEditable) BOOL editable;
@property (getter=isFieldEditor) BOOL fieldEditor;
@property (getter=isHorizontallyResizable) BOOL horizontallyResizable;
@property (getter=isRichText) BOOL richText;
@property (getter=isSelectable) BOOL selectable;
@property (getter=isVerticallyResizable) BOOL verticallyResizable;
@end

/* The delegate, as a protocol (API 19 declares it so). */
@protocol NSTextDelegate <NSObject>
@optional
- (BOOL)textShouldBeginEditing:(NSText *)text;
- (BOOL)textShouldEndEditing:(NSText *)text;
- (void)textDidBeginEditing:(NSNotification *)note;
- (void)textDidChange:(NSNotification *)note;
- (void)textDidEndEditing:(NSNotification *)note;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSText_delegate)
- (BOOL)textShouldBeginEditing:(NSText *)text;
- (BOOL)textShouldEndEditing:(NSText *)text;

- (void)textDidBeginEditing:(NSNotification *)note;
- (void)textDidChange:(NSNotification *)note;
- (void)textDidEndEditing:(NSNotification *)note;
@end
#endif
