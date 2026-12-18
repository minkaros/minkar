#import <Foundation/NSObject.h>
#import <Foundation/NSGeometry.h>

@class NSView;

@interface NSDockTile : NSObject {
    id _owner;
    NSSize _size;
    NSString *_badgeLabel;
    NSView *_contentView;
    BOOL _showsApplicationBadge;
}

@property (readonly) NSSize size;
@property (readonly, strong) id owner;

@property (copy) NSString *badgeLabel;
@property (strong) NSView *contentView;
@property BOOL showsApplicationBadge;

- (void)setBadgeLabel:(NSString *)value;
- (void)setContentView:(NSView *)view;
- (void)setShowsApplicationBadge:(BOOL)value;

- (void)display;

@end
