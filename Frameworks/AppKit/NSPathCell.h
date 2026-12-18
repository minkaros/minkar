#import <AppKit/NSActionCell.h>
#import <AppKit/NSSavePanel.h>

@class NSPathComponentCell, NSURL, NSColor;

typedef NS_ENUM(NSInteger, NSPathStyle) {
    NSPathStyleStandard,
    NSPathStyleNavigationBar,
    NSPathStylePopUp,
};

@interface NSPathCell : NSActionCell /* < NSOpenSavePanelDelegate > */ {
    NSURL *_URL;
    NSPathStyle _pathStyle;
    SEL _doubleAction;
    NSArray *_pathComponentCells;
    NSPathComponentCell *_clickPathComponentCell;
    id _delegate;
    NSColor *_backgroundColor;
    NSArray *_allowedTypes;
    NSAttributedString *_placeholder;
}

- (void)mouseEntered:(NSEvent *)event withFrame:(NSRect)frame inView:(NSView *)view;
- (void)mouseExited:(NSEvent *)event withFrame:(NSRect)frame inView:(NSView *)view;

@property (strong) NSArray *allowedTypes;
- (void)setAllowedTypes:(NSArray *)allowedTypes;

@property NSPathStyle pathStyle;
- (void)setPathStyle:(NSPathStyle)style;

@property (strong) id objectValue;
- (void)setObjectValue:(id<NSCopying>)obj;

@property (strong) NSAttributedString *placeholderAttributedString;
- (void)setPlaceholderAttributedString:(NSAttributedString *)string;
@property (copy) NSString *placeholderString;
- (void)setPlaceholderString:(NSString *)string;
@property (strong) NSColor *backgroundColor;
- (void)setBackgroundColor:(NSColor *)color;

+ (Class)pathComponentCellClass;
- (NSRect)rectOfPathComponentCell:(NSPathComponentCell *)cell withFrame:(NSRect)frame inView:(NSView *)view;
- (NSPathComponentCell *)pathComponentCellAtPoint:(NSPoint)point withFrame:(NSRect)frame inView:(NSView *)view;
@property (readonly, strong) NSPathComponentCell *clickedPathComponentCell;
@property (strong) NSArray *pathComponentCells;
- (void)setPathComponentCells:(NSArray *)cells;

@property SEL doubleAction;
- (void)setDoubleAction:(SEL)action;

@property (strong) NSURL *URL;
- (void)setURL:(NSURL *)url;

@property (assign) id delegate;
- (void)setDelegate:(id)delegate;

@end
