#import <AppKit/NSControl.h>
#import <AppKit/NSPathCell.h>
#import <AppKit/NSDragging.h>

@class NSPathComponentCell;
@class NSPathControl;
@class NSOpenPanel;

@protocol NSPathControlDelegate

//@optional

- (BOOL)pathControl:(NSPathControl *)pathControl acceptDrop:(id<NSDraggingInfo>)info;
- (BOOL)pathControl:(NSPathControl *)pathControl shouldDragPathComponentCell:(NSPathComponentCell *)pathComponentCell withPasteboard:(NSPasteboard *)pasteboard;
- (NSDragOperation)pathControl:(NSPathControl *)pathControl validateDrop:(id<NSDraggingInfo>)info;

- (void)pathControl:(NSPathControl *)pathControl willDisplayOpenPanel:(NSOpenPanel *)openPanel;
- (void)pathControl:(NSPathControl *)pathControl willPopUpMenu:(NSMenu *)menu;

@end

@interface NSPathControl : NSControl {
}

@property NSPathStyle pathStyle;
- (void)setPathStyle:(NSPathStyle)style;

@property (strong) NSColor *backgroundColor;
- (void)setBackgroundColor:(NSColor *)color;

@property (readonly, strong) NSPathComponentCell *clickedPathComponentCell;
@property (strong) NSArray *pathComponentCells;
- (void)setPathComponentCells:(NSArray *)cells;

@property SEL doubleAction;
- (void)setDoubleAction:(SEL)action;

@property (strong) NSURL *URL;
- (void)setURL:(NSURL *)url;

@property (assign) id<NSPathControlDelegate> delegate;
- (void)setDelegate:(id<NSPathControlDelegate>)delegate;

- (void)setDraggingSourceOperationMask:(NSDragOperation)mask forLocal:(BOOL)isLocal;

@property (strong) NSMenu *menu;
- (void)setMenu:(NSMenu *)menu;

@end