#import <AppKit/NSControl.h>

/* How rows nest. Its constants' values have no public source yet
   (UNSOURCED): the value an app sets is kept. */
typedef NSUInteger NSRuleEditorNestingMode;

/* Minkar: a rule editor shows no rows yet; what an app sets is kept and
   adding a row is a noisy stub. */
@interface NSRuleEditor : NSControl <NSCoding> {
    NSRuleEditorNestingMode _nestingMode;
    BOOL _canRemoveAllRows;
}

@property NSRuleEditorNestingMode nestingMode;
@property BOOL canRemoveAllRows;
- (void)addRow:(id)sender;

@end
