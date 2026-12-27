#import <Foundation/NSObject.h>

@class NSString, NSDictionary;

/* An action a layer runs on a change (CAAction's page). */
@protocol CAAction
- (void)runActionForKey:(NSString *)event object:(id)anObject arguments:(NSDictionary *)dict;
@end
