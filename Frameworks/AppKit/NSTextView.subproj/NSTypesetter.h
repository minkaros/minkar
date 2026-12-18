#import <AppKit/NSText.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSGlyphGenerator.h>

@class NSLayoutManager, NSParagraphStyle, NSTextTab;

typedef enum {
    NSTypesetterLatestBehavior,
} NSTypesetterBehavior;

typedef enum {
    NSTypesetterZeroAdvancementAction,
    NSTypesetterWhitespaceAction,
    NSTypesetterHorizontalTabAction,
    NSTypesetterLineBreakAction,
    NSTypesetterParagraphBreakAction,
    NSTypesetterContainerBreakAction,
} NSTypesetterControlCharacterAction;

@interface NSTypesetter : NSObject <NSGlyphStorage> {
    NSTypesetterBehavior _behavior;
    float _hyphenationFactor;
    CGFloat _lineFragmentPadding;
    BOOL _usesFontLeading;
    BOOL _bidiProcessingEnabled;

    NSLayoutManager *_layoutManager;
    NSArray *_textContainers;
    NSAttributedString *_attributedString;
    NSString *_string;

    NSTextContainer *_currentTextContainer;
    NSParagraphStyle *_currentParagraphStyle;
}

+ (NSTypesetterBehavior)defaultTypesetterBehavior;

+ (NSSize)printingAdjustmentInLayoutManager:(NSLayoutManager *)layoutManager forNominallySpacedGlyphRange:(NSRange)glyphRange packedGlyphs:(const unsigned char *)packedGlyphs count:(NSUInteger)count;

+ sharedSystemTypesetterForBehavior:(NSTypesetterBehavior)behavior;

+ sharedSystemTypesetter;

@property NSTypesetterBehavior typesetterBehavior;
@property float hyphenationFactor;
@property CGFloat lineFragmentPadding;
@property BOOL usesFontLeading;
@property BOOL bidiProcessingEnabled;

- (void)setTypesetterBehavior:(NSTypesetterBehavior)behavior;
- (void)setHyphenationFactor:(float)factor;
- (void)setLineFragmentPadding:(CGFloat)padding;
- (void)setUsesFontLeading:(BOOL)flag;
- (void)setBidiProcessingEnabled:(BOOL)flag;

// glyph storage

- (NSRange)characterRangeForGlyphRange:(NSRange)glyphRange actualGlyphRange:(NSRange *)actualGlyphRange;
- (NSRange)glyphRangeForCharacterRange:(NSRange)characterRange actualCharacterRange:(NSRange *)actualCharacterRange;
- (NSUInteger)getGlyphsInRange:(NSRange)glyphRange glyphs:(NSGlyph *)glyphs characterIndexes:(NSUInteger *)characterIndexes glyphInscriptions:(NSGlyphInscription *)glyphInscriptions elasticBits:(BOOL *)elasticBits bidiLevels:(unsigned char *)bidiLevels;
- (void)getLineFragmentRect:(NSRect *)fragmentRect usedRect:(NSRect *)usedRect remainingRect:(NSRect *)remainingRect forStartingGlyphAtIndex:(NSUInteger)startingGlyphIndex proposedRect:(NSRect)proposedRect lineSpacing:(CGFloat)lineSpacing paragraphSpacingBefore:(CGFloat)paragraphSpacingBefore paragraphSpacingAfter:(CGFloat)paragraphSpacingAfter;
- (void)setLineFragmentRect:(NSRect)fragmentRect forGlyphRange:(NSRange)glyphRange usedRect:(NSRect)usedRect baselineOffset:(CGFloat)baselineOffset;
- (void)substituteGlyphsInRange:(NSRange)glyphRange withGlyphs:(NSGlyph *)glyphs;
- (void)insertGlyph:(NSGlyph)glyph atGlyphIndex:(NSUInteger)glyphIndex characterIndex:(NSUInteger)characterIndex;

- (void)deleteGlyphsInRange:(NSRange)glyphRange;
- (void)setNotShownAttribute:(BOOL)flag forGlyphRange:(NSRange)range;

- (void)setDrawsOutsideLineFragment:(BOOL)flag forGlyphRange:(NSRange)range;
- (void)setLocation:(NSPoint)location withAdvancements:(const float *)nominalAdvancements forStartOfGlyphRange:(NSRange)glyphRange;
- (void)setAttachmentSize:(NSSize)size forGlyphRange:(NSRange)glyphRange;
- (void)setBidiLevels:(const unsigned char *)bidiLevels forGlyphRange:(NSRange)glyphRange;

// layout

- (void)willSetLineFragmentRect:(NSRect *)fragmentRect forGlyphRange:(NSRange)glyphRange usedRect:(NSRect *)usedRect baselineOffset:(CGFloat *)baselineOffset;
- (BOOL)shouldBreakLineByHyphenatingBeforeCharacterAtIndex:(NSUInteger)characterIndex;

- (BOOL)shouldBreakLineByWordBeforeCharacterAtIndex:(NSUInteger)characterIndex;

- (float)hyphenationFactorForGlyphAtIndex:(NSUInteger)glyphIndex;

- (unichar)hyphenCharacterForGlyphAtIndex:(NSUInteger)glyphIndex;

- (NSRect)boundingBoxForControlGlyphAtIndex:(NSUInteger)glyphIndex forTextContainer:(NSTextContainer *)textContainer proposedLineFragment:(NSRect)proposedRect glyphPosition:(NSPoint)glyphPosition characterIndex:(NSUInteger)characterIndex;
//--

@property (strong) NSAttributedString *attributedString;
@property (readonly, strong) NSDictionary *attributesForExtraLineFragment;

@property (readonly, strong) NSLayoutManager *layoutManager;

@property (readonly, strong) NSArray *textContainers;
@property (readonly, strong) NSTextContainer *currentTextContainer;

@property (readonly, strong) NSParagraphStyle *currentParagraphStyle;
@property (readonly) NSRange paragraphCharacterRange;
@property (readonly) NSRange paragraphGlyphRange;
@property (readonly) NSRange paragraphSeparatorCharacterRange;
@property (readonly) NSRange paragraphSeparatorGlyphRange;
- (NSTypesetterControlCharacterAction)actionForControlCharacterAtIndex:(NSUInteger)characterIndex;
- (NSFont *)substituteFontForFont:(NSFont *)font;

- (void)setAttributedString:(NSAttributedString *)text;
- (void)setHardInvalidation:(BOOL)invalidate forGlyphRange:(NSRange)glyphRange;
- (void)setParagraphGlyphRange:(NSRange)glyphRange separatorGlyphRange:(NSRange)separatorGlyphRange;

- (void)beginLineWithGlyphAtIndex:(NSUInteger)glyphIndex;
- (void)endLineWithGlyphRange:(NSRange)glyphRange;

- (void)beginParagraph;
- (void)endParagraph;

- (CGFloat)baselineOffsetInLayoutManager:(NSLayoutManager *)layoutManager glyphIndex:(NSUInteger)glyphIndex;
- (NSTextTab *)textTabForGlyphLocation:(CGFloat)location writingDirection:(NSWritingDirection)direction maxLocation:(CGFloat)maxLocation;

- (void)getLineFragmentRect:(NSRect *)fragmentRect usedRect:(NSRect *)usedRect forParagraphSeparatorGlyphRange:(NSRange)glyphRange atProposedOrigin:(NSPoint)proposedOrigin;

- (CGFloat)lineSpacingAfterGlyphAtIndex:(NSUInteger)glyphIndex withProposedLineFragmentRect:(NSRect)rect;
- (CGFloat)paragraphSpacingAfterGlyphAtIndex:(NSUInteger)glyphIndex withProposedLineFragmentRect:(NSRect)rect;
- (CGFloat)paragraphSpacingBeforeGlyphAtIndex:(NSUInteger)glyphIndex withProposedLineFragmentRect:(NSRect)rect;

- (NSUInteger)layoutParagraphAtPoint:(NSPoint *)point;

- (void)layoutGlyphsInLayoutManager:(NSLayoutManager *)layoutManager startingAtGlyphIndex:(NSUInteger)startGlyphIndex maxNumberOfLineFragments:(NSUInteger)maxFragments nextGlyphIndex:(NSUInteger *)nextGlyph;

@end
