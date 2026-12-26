#import <Foundation/NSObject.h>

@protocol NSValidatedUserInterfaceItem
- (NSInteger)tag;
- (SEL)action;
@end

/* An object that says whether a user interface item (a menu item, a
   toolbar item) is enabled: its NSUserInterfaceValidations page. */
@protocol NSUserInterfaceValidations
- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item;
@end
