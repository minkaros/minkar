#import <AppKit/NSTextFieldCell.h>

@interface NSPathComponentCell : NSTextFieldCell {
    NSURL *_URL;
}

@property (strong) NSURL *URL;
- (void)setURL:(NSURL *)value;

@end
