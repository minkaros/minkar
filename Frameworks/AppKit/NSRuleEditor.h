#import <AppKit/NSControl.h>

@class NSArray, NSIndexSet, NSNotification, NSString;
@protocol NSRuleEditorDelegate;

/* How rows nest. Its constants' values have no public source yet
   (UNSOURCED): the value an app sets is kept. */
typedef NSUInteger NSRuleEditorNestingMode;

/* A row's type. MINKAR-INTERFACE-UNSOURCED: the documentation names the
   two types, simple then compound, and not their numbers; they are 0 and
   1 in that order. The delegate is given them. */
typedef NS_ENUM(NSUInteger, NSRuleEditorRowType) {
    NSRuleEditorRowTypeSimple = 0,
    NSRuleEditorRowTypeCompound = 1,
};

/* Posted, with the rule editor as its object, when its rows change; its
   delegate's ruleEditorRowsDidChange: is given it. */
APPKIT_EXPORT NSString * const NSRuleEditorRowsDidChangeNotification;

/* Minkar: rows are made with the delegate's criteria and kept; each is
   shown as its display values left to right (a string as a label, or as
   a pop-up menu of its alternatives when its criterion has more than
   one, a view as itself). There are no add and remove buttons yet. */
@interface NSRuleEditor : NSControl <NSCoding> {
    NSRuleEditorNestingMode _nestingMode;
    BOOL _canRemoveAllRows;
}

@property NSRuleEditorNestingMode nestingMode;
@property BOOL canRemoveAllRows;
@property (assign) id<NSRuleEditorDelegate> delegate;
@property (readonly) NSInteger numberOfRows;

- (void)addRow:(id)sender;
- (void)insertRowAtIndex:(NSInteger)rowIndex withType:(NSRuleEditorRowType)rowType asSubrowOfRow:(NSInteger)parentRow animate:(BOOL)shouldAnimate;
- (NSRuleEditorRowType)rowTypeForRow:(NSInteger)rowIndex;
- (NSInteger)parentRowForRow:(NSInteger)rowIndex;
- (NSArray *)criteriaForRow:(NSInteger)row;
- (NSArray *)displayValuesForRow:(NSInteger)row;

@end

@protocol NSRuleEditorDelegate <NSObject>
@required
- (NSInteger)ruleEditor:(NSRuleEditor *)editor numberOfChildrenForCriterion:(id)criterion withRowType:(NSRuleEditorRowType)rowType;
- (id)ruleEditor:(NSRuleEditor *)editor child:(NSInteger)index forCriterion:(id)criterion withRowType:(NSRuleEditorRowType)rowType;
- (id)ruleEditor:(NSRuleEditor *)editor displayValueForCriterion:(id)criterion inRow:(NSInteger)row;
@optional
- (void)ruleEditorRowsDidChange:(NSNotification *)notification;
@end
