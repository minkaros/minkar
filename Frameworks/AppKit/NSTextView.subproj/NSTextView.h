/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

/*****************************************************************************************
 * Note to programmers modifying or subclassing NSTextView:                              *
 *                                                                                       *
 * NSTextView uses undo coalescing to join adjacent keystrokes into one undo operation.  *
 * So you need to call breakUndoCoalescing before registering any other undo operations. *
 *****************************************************************************************/

#import <AppKit/NSText.h>
#import <Foundation/NSNotification.h>
#import <AppKit/NSTextInput.h>
#import <AppKit/NSTextInputContext.h>
#import <AppKit/NSDragging.h>
#import <AppKit/NSParagraphStyle.h>
#import <Foundation/NSTextCheckingResult.h>
#import <AppKit/NSTextContent.h>
#import <AppKit/NSUserInterfaceValidation.h>

@class NSTextStorage, NSLayoutManager, NSTextContainer, NSUndoManager;
@class NSRulerView, NSRulerMarker;

typedef enum {
    NSSelectByCharacter,
    NSSelectByWord,
    NSSelectByParagraph
} NSSelectionGranularity;

typedef enum {
    NSSelectionAffinityUpstream,
    NSSelectionAffinityDownstream,
} NSSelectionAffinity;

typedef enum {
    NSFindPanelActionShowFindPanel = 1,
    NSFindPanelActionNext,
    NSFindPanelActionPrevious,
    NSFindPanelActionReplaceAll,
    NSFindPanelActionReplace,
    NSFindPanelActionReplaceAndFind,
    NSFindPanelActionSetFindString,
    NSFindPanelActionReplaceAllInSelection,
    NSFindPanelActionSelectAll,
    NSFindPanelActionSelectAllInSelection
} NSFindPanelAction;

APPKIT_EXPORT NSNotificationName const NSTextViewDidChangeSelectionNotification NS_SWIFT_NAME(NSTextView.didChangeSelectionNotification);
APPKIT_EXPORT NSString *const NSOldSelectedCharacterRange;

@class NSUndoTyping;

@interface NSTextView : NSText <NSTextInput, NSTextInputClient, NSUserInterfaceValidations> {
    NSTextStorage *_textStorage;
    NSTextContainer *_textContainer;
    NSSize _textContainerInset;
    BOOL _ownsTextStorage;
    NSDictionary *_typingAttributes;

    id _delegate;
    BOOL _isEditable;
    BOOL _isSelectable;
    BOOL _isRichText;
    NSColor *_backgroundColor;
    BOOL _drawsBackground;
    NSFont *_font;
    NSColor *_textColor;
    NSTextAlignment _textAlignment;

    NSColor *_insertionPointColor;
    NSRect _insertionPointRect;
    BOOL _insertionPointOn;
    NSTimer *_insertionPointTimer;

    BOOL _isFieldEditor;
    NSSize _maxSize;
    NSSize _minSize;
    BOOL _isHorizontallyResizable;
    BOOL _isVerticallyResizable;
    BOOL _usesRuler;
    BOOL _rulerVisible;
    BOOL _usesFontPanel;
    BOOL _allowsUndo;

    NSMutableArray *_selectedRanges;
    NSArray *_initialRanges; // selected ranges at the start of a selection change
    NSSelectionAffinity _selectionAffinity;
    NSSelectionGranularity _selectionGranularity;
    NSDictionary *_selectedTextAttributes;
    NSParagraphStyle *_defaultParagraphStyle;

    BOOL _didSendTextDidEndNotification;
    unsigned _selectionOrigin; // for keyboard selection sanity.
    id _killBuffer; // NSString for Emacs-style, NSMutableString for additive
    BOOL _killBufferIsAdditive; // .. additive == pine/pico style, but possible memory hog

    NSRange _rangeForUserCompletion; // range of original user completion text.
    NSString *_userCompletionHint; // original "hint" text which started completion
    NSArray *_userCompletions; // current list of completions. shouldn't change while modal
    NSInteger _userCompletionSelectedItem; // index within completion array

    NSUndoManager *_fieldEditorUndoManager;
    BOOL _processingKeyEvent;
    BOOL _firstResponderButNotEditingYet;

    NSInteger _spellCheckerDocumentTag;
    BOOL _isContinuousSpellCheckingEnabled;
    BOOL _isAutomaticSpellingCorrectionEnabled;
    NSTextCheckingTypes _enabledTextCheckingTypes;

    NSUndoTyping *_undoTyping;
}

- initWithFrame:(NSRect)frame textContainer:(NSTextContainer *)container;

- initWithFrame:(NSRect)frame;

/* A scroll view with a text view set up in it as its document: the text
   follows the scroll view's width and grows downwards. */
+ (NSScrollView *)scrollableTextView API_AVAILABLE(macos(10.14));

@property (strong) NSTextContainer *textContainer;

@property NSSize textContainerInset;
@property (readonly) NSPoint textContainerOrigin;

@property (readonly, strong) NSLayoutManager *layoutManager;
@property (readonly, strong) NSTextStorage *textStorage;

- (void)insertText:(id)string;

@property BOOL usesRuler;
- (BOOL)isRulerVisible;
@property BOOL allowsUndo;
@property (strong) NSColor *insertionPointColor;
@property (strong) NSDictionary *typingAttributes;
@property (strong) NSDictionary *selectedTextAttributes;
/* For the text an input method is composing: underlined unless set. The
   view itself does not draw it apart yet. */
@property (copy) NSDictionary *markedTextAttributes;
@property (copy) NSArray<NSValue *> *selectedRanges;
@property (strong) NSParagraphStyle *defaultParagraphStyle;

- (void)setTextContainer:(NSTextContainer *)container;
- (void)setTextContainerInset:(NSSize)size;

- (void)setUsesRuler:(BOOL)flag;
- (void)setRulerVisible:(BOOL)flag;
- (void)setAllowsUndo:(BOOL)flag;
- (void)setInsertionPointColor:(NSColor *)color;
- (void)setTypingAttributes:(NSDictionary *)attributes;
- (void)setSelectedTextAttributes:(NSDictionary *)attributes;
- (void)setDefaultParagraphStyle:(NSParagraphStyle *)paragraphStyle;

- (NSRange)selectionRangeForProposedRange:(NSRange)range granularity:(NSSelectionGranularity)granularity;

- (void)setSelectedRange:(NSRange)range affinity:(NSSelectionAffinity)affinity stillSelecting:(BOOL)stillSelecting;
- (void)setSelectedRanges:(NSArray *)ranges affinity:(NSSelectionAffinity)affinity stillSelecting:(BOOL)stillSelecting;

- (void)setSelectedRanges:(NSArray *)value;

@property (readonly) NSRange rangeForUserCompletion;
- (NSArray *)completionsForPartialWordRange:(NSRange)range indexOfSelectedItem:(NSInteger *)index;
- (void)insertCompletion:(NSString *)string forPartialWordRange:(NSRange)range movement:(NSInteger)movement isFinal:(BOOL)isFinal;

@property (readonly, strong) NSArray *writablePasteboardTypes;
- (BOOL)writeSelectionToPasteboard:(NSPasteboard *)pasteboard type:(NSString *)type;
- (BOOL)writeSelectionToPasteboard:(NSPasteboard *)pasteboard types:(NSArray *)types;
@property (readonly, strong) NSArray *readablePasteboardTypes;
/* The types a drag may bring: the readable ones, and files when the view
   imports graphics; the view registers for them (and refuses any drop
   while it is not editable). */
@property (readonly, copy) NSArray *acceptableDragTypes;
- (void)updateDragTypeRegistration;
- (NSString *)preferredPasteboardTypeFromArray:(NSArray *)availableTypes restrictedToTypesFromArray:(NSArray *)allowedTypes;
- (BOOL)readSelectionFromPasteboard:(NSPasteboard *)pasteboard;
- (BOOL)readSelectionFromPasteboard:(NSPasteboard *)pasteboard type:(NSString *)type;
- validRequestorForSendType:(NSString *)sendType returnType:(NSString *)returnType;

@property (readonly) NSRange rangeForUserTextChange;
@property (readonly) NSRange rangeForUserCharacterAttributeChange;
@property (readonly) NSRange rangeForUserParagraphAttributeChange;

- (BOOL)shouldChangeTextInRange:(NSRange)changeInRange replacementString:(NSString *)replacementString;
- (BOOL)shouldChangeTextInRanges:(NSArray<NSValue *> *)affectedRanges replacementStrings:(NSArray<NSString *> *)replacementStrings;
- (void)didChangeText;

@property (readonly) BOOL shouldDrawInsertionPoint;
- (void)drawInsertionPointInRect:(NSRect)rect color:(NSColor *)color turnedOn:(BOOL)turnedOn;
- (void)updateInsertionPointStateAndRestartTimer:(BOOL)restart;

- (void)updateRuler;

- (void)alignJustified:sender;

- (void)cut:sender;
- (void)copy:sender;
- (void)paste:sender;
- (void)selectAll:sender;

- (void)moveLeft:sender;
- (void)moveRight:sender;
- (void)moveForward:sender;
- (void)moveBackward:sender;
- (void)moveToBeginningOfLine:sender;
- (void)moveToEndOfLine:sender;
- (void)moveToLeftEndOfLine:sender;
- (void)moveToRightEndOfLine:sender;
- (void)moveToLeftEndOfLineAndModifySelection:sender;
- (void)moveToRightEndOfLineAndModifySelection:sender;

- (void)deleteForward:sender;
- (void)deleteBackward:sender;

- (void)pageUp:sender;
- (void)pageDown:sender;

- (NSDragOperation)dragOperationForDraggingInfo:(id<NSDraggingInfo>)info type:(NSString *)type;
- (void)cleanUpAfterDragOperation;

- (void)_setFieldEditorUndoManager:(NSUndoManager *)undoManager;
- (void)breakUndoCoalescing;

@property (readonly) NSInteger spellCheckerDocumentTag;

- (BOOL)isContinuousSpellCheckingEnabled;
- (void)setContinuousSpellCheckingEnabled:(BOOL)value;
- (void)toggleContinuousSpellChecking:sender;

- (BOOL)isAutomaticSpellingCorrectionEnabled;
- (void)setAutomaticSpellingCorrectionEnabled:(BOOL)value;
- (void)toggleAutomaticSpellingCorrection:sender;

@property NSTextCheckingTypes enabledTextCheckingTypes;
- (void)setEnabledTextCheckingTypes:(NSTextCheckingTypes)checkingTypes;

- (void)setSpellingState:(NSInteger)value range:(NSRange)characterRange;


/* Kept: the substitutions themselves are not made yet. */
/* Drawn while the view has no text. */
@property (copy) NSAttributedString *placeholderAttributedString;
@property (getter=isAutomaticLinkDetectionEnabled) BOOL automaticLinkDetectionEnabled;
@property (getter=isAutomaticQuoteSubstitutionEnabled) BOOL automaticQuoteSubstitutionEnabled;
@property (getter=isAutomaticDashSubstitutionEnabled) BOOL automaticDashSubstitutionEnabled;
@property (getter=isAutomaticTextReplacementEnabled) BOOL automaticTextReplacementEnabled;
@property (getter=isAutomaticDataDetectionEnabled) BOOL automaticDataDetectionEnabled;
@property (getter=isAutomaticTextCompletionEnabled) BOOL automaticTextCompletionEnabled;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isAutomaticSpellingCorrectionEnabled) BOOL automaticSpellingCorrectionEnabled;
@property (getter=isContinuousSpellCheckingEnabled) BOOL continuousSpellCheckingEnabled;
@property (getter=isRulerVisible) BOOL rulerVisible;
/* The Find panel (NSFindPanel.m): shown and used through
   performFindPanelAction: with the menu item's NSFindPanelAction tag. */
@property BOOL usesFindPanel;
@property BOOL usesFindBar;
- (void)performFindPanelAction:(id)sender;
@property BOOL allowsImageEditing;
@property (getter=isGrammarCheckingEnabled) BOOL grammarCheckingEnabled;
- (void)toggleGrammarChecking:(id)sender;

/* Kept: no spaces are added or removed around pasted or deleted words yet. */
@property BOOL smartInsertDeleteEnabled;
/* Kept: the text's colors are drawn as they are. */
@property BOOL usesAdaptiveColorMappingForDarkAppearance API_AVAILABLE(macos(10.14));
/* What links are drawn with, over their own attributes. */
@property (copy) NSDictionary *linkTextAttributes API_AVAILABLE(macos(10.3));
- (void)setNeedsDisplayInRect:(NSRect)rect avoidAdditionalLayout:(BOOL)flag;
- (NSUInteger)characterIndexForInsertionAtPoint:(NSPoint)point API_AVAILABLE(macos(10.5));
- (void)pasteAsPlainText:(id)sender;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSTextView_undoManager)
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)textView;
/* A click on a link: the delegate's, else NSWorkspace opens it. */
- (void)clickedOnLink:(id)link atIndex:(NSUInteger)charIndex;

@end
#endif

/* The delegate, as a protocol (API 19 declares it so). */
@protocol NSTextViewDelegate <NSTextDelegate>
@optional
- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)selector;
- (void)textViewDidChangeSelection:(NSNotification *)note;
- (BOOL)textView:(NSTextView *)textView
    shouldChangeTextInRange:(NSRange)affectedCharRange
          replacementString:(NSString *)replacementString;
- (BOOL)textView:(NSTextView *)textView clickedOnLink:(id)link atIndex:(NSUInteger)charIndex;

/* Minkar: also from the informal protocol. */
@optional
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)textView;
- (void)clickedOnLink:(id)link atIndex:(NSUInteger)charIndex;

/* Minkar: also from the informal protocol. */
@optional
- (NSArray *)textView:(NSTextView *)textView completions:(NSArray *)words forPartialWordRange:(NSRange)range indexOfSelectedItem:(NSInteger *)index;
- (NSRange)textView:(NSTextView *)textView willChangeSelectionFromCharacterRange:(NSRange)oldSelectedCharRange toCharacterRange:(NSRange)newSelectedCharRange;
- (NSArray *)textView:(NSTextView *)textView willChangeSelectionFromCharacterRanges:(NSArray *)oldSelectedCharRanges toCharacterRanges:(NSArray *)newSelectedCharRanges;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSTextView_delegate)

- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)selector;
- (NSArray *)textView:(NSTextView *)textView completions:(NSArray *)words forPartialWordRange:(NSRange)range indexOfSelectedItem:(NSInteger *)index;

- (void)textViewDidChangeSelection:(NSNotification *)note;

- (NSRange)textView:(NSTextView *)textView willChangeSelectionFromCharacterRange:(NSRange)oldSelectedCharRange toCharacterRange:(NSRange)newSelectedCharRange;
- (NSArray *)textView:(NSTextView *)textView willChangeSelectionFromCharacterRanges:(NSArray *)oldSelectedCharRanges toCharacterRanges:(NSArray *)newSelectedCharRanges;

- (BOOL)textView:(NSTextView *)textView
    shouldChangeTextInRange:(NSRange)affectedCharRange
          replacementString:(NSString *)replacementString;

@end
#endif

/* The kind of text the view holds (API 20). */
@interface NSTextView (NSTextContent) <NSTextContent>
@end
