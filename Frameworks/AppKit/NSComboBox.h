/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSTextField.h>
#import <Foundation/NSNotification.h>

APPKIT_EXPORT NSNotificationName const NSComboBoxSelectionDidChangeNotification NS_SWIFT_NAME(NSComboBox.selectionDidChangeNotification);
APPKIT_EXPORT NSNotificationName const NSComboBoxSelectionIsChangingNotification NS_SWIFT_NAME(NSComboBox.selectionIsChangingNotification);
APPKIT_EXPORT NSNotificationName const NSComboBoxWillDismissNotification NS_SWIFT_NAME(NSComboBox.willDismissNotification);
APPKIT_EXPORT NSNotificationName const NSComboBoxWillPopUpNotification NS_SWIFT_NAME(NSComboBox.willPopUpNotification);

@class NSComboBox;

/* What gives a combo box its items when it uses a data source. */
@protocol NSComboBoxDataSource <NSObject>
@optional
- (NSInteger)numberOfItemsInComboBox:(NSComboBox *)comboBox;
- (id)comboBox:(NSComboBox *)comboBox objectValueForItemAtIndex:(NSInteger)index;
- (NSUInteger)comboBox:(NSComboBox *)comboBox indexOfItemWithStringValue:(NSString *)string;
- (NSString *)comboBox:(NSComboBox *)comboBox completedString:(NSString *)string;

/* Minkar: also from the informal protocol. */
@optional
- (void)comboBoxWillPopUp:(NSNotification *)note;
- (void)comboBoxWillDismiss:(NSNotification *)note;
- (void)comboBoxSelectionDidChange:(NSNotification *)note;
- (void)comboBoxSelectionIsChanging:(NSNotification *)note;
@end

@protocol NSComboBoxDelegate <NSTextFieldDelegate>
@optional
- (void)comboBoxWillPopUp:(NSNotification *)notification;
- (void)comboBoxWillDismiss:(NSNotification *)notification;
- (void)comboBoxSelectionDidChange:(NSNotification *)notification;
- (void)comboBoxSelectionIsChanging:(NSNotification *)notification;
@end

@interface NSComboBox : NSTextField

@property (assign) id dataSource;
@property BOOL usesDataSource;
- (BOOL)isButtonBordered;
@property CGFloat itemHeight;
@property BOOL hasVerticalScroller;
@property NSSize intercellSpacing;
@property BOOL completes;
@property NSInteger numberOfVisibleItems;

- (void)setDataSource:value;
- (void)setUsesDataSource:(BOOL)value;
- (void)setButtonBordered:(BOOL)value;
- (void)setItemHeight:(CGFloat)value;
- (void)setHasVerticalScroller:(BOOL)value;
- (void)setIntercellSpacing:(NSSize)value;
- (void)setCompletes:(BOOL)completes;
- (void)setNumberOfVisibleItems:(NSInteger)value;

@property (readonly) NSInteger numberOfItems;
@property (readonly, strong) NSArray *objectValues;
- itemObjectValueAtIndex:(NSInteger)index;
- (NSInteger)indexOfItemWithObjectValue:object;
- (void)addItemWithObjectValue:object;
- (void)addItemsWithObjectValues:(NSArray *)objects;
- (void)removeAllItems;
- (void)removeItemAtIndex:(NSInteger)index;
- (void)removeItemWithObjectValue:value;
- (void)insertItemWithObjectValue:value atIndex:(NSInteger)index;

@property (readonly) NSInteger indexOfSelectedItem;
@property (readonly, strong) id objectValueOfSelectedItem;
- (void)selectItemAtIndex:(NSInteger)index;
- (void)selectItemWithObjectValue:value;
- (void)deselectItemAtIndex:(NSInteger)index;

- (void)scrollItemAtIndexToTop:(NSInteger)index;
- (void)scrollItemAtIndexToVisible:(NSInteger)index;

- (void)noteNumberOfItemsChanged;
- (void)reloadData;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isButtonBordered) BOOL buttonBordered;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSComboBox)
- (void)comboBoxWillPopUp:(NSNotification *)note;
- (void)comboBoxWillDismiss:(NSNotification *)note;
- (void)comboBoxSelectionDidChange:(NSNotification *)note;
- (void)comboBoxSelectionIsChanging:(NSNotification *)note;
@end
#endif
