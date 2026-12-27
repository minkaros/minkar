#import <AppKit/NSPathControl.h>
#import <AppKit/NSPathCell.h>

#import <AppKit/NSPathComponentCell.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSPasteboard.h>
#import <AppKit/NSWorkspace.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSDragging.h>
#import <objc/runtime.h>
#include <math.h>

#import "AppKit/NSRaise.h"

@interface NSPathCell (NSPathControlClicks)
- (void)_setClickedPathComponentCell:(NSPathComponentCell *)cell;
@end

@implementation NSPathControl

/* The menu is the control's own (NSResponder's), as any view's. */
@dynamic menu;

/* Its own cell when made in code (a nib names it): not its superclass's. */
+(Class)cellClass {
   return [NSPathCell class];
}


-(BOOL)isFlipped {
   return YES;
}

- (NSPathStyle)pathStyle;
{
	NSPathCell *cell = [self cell];
	return [cell pathStyle];
}

- (void)setPathStyle:(NSPathStyle)style;
{
	NSPathCell *cell = [self cell];
	[cell setPathStyle: style];
}

- (NSColor *) backgroundColor;
{
	NSPathCell *cell = [self cell];
	return [cell backgroundColor];
}

- (void)setBackgroundColor:(NSColor *)color;
{
	NSPathCell *cell = [self cell];
	[cell setBackgroundColor: color];
}

- (NSPathComponentCell *)clickedPathComponentCell
{
	NSPathCell *cell = [self cell];
	return [cell clickedPathComponentCell];
}

- (NSArray *)pathComponentCells;
{
	NSPathCell *cell = [self cell];
	return [cell pathComponentCells];
}

- (void)setPathComponentCells:(NSArray *)cells;
{
	NSPathCell *cell = [self cell];
	[cell setPathComponentCells: cells];
}


- (SEL)doubleAction;
{
	NSPathCell *cell = [self cell];
	return [cell doubleAction];
}

- (void)setDoubleAction:(SEL)action;
{
	NSPathCell *cell = [self cell];
	[cell setDoubleAction: action];
}

- (NSURL *)URL;
{
	NSPathCell *cell = [self cell];
	return [cell URL];
}
- (void)setURL:(NSURL *)url;
{
	NSPathCell *cell = [self cell];
	[cell setURL: url];
}

- (id < NSPathControlDelegate >)delegate;
{
	return [(NSPathCell *)[self cell] delegate];
}

/* Minkar: the delegate is the cell's; it is asked before a component is
   dragged, before a drop and before the pop-up menu shows, so the control
   takes drops of files and URLs from then on. */
- (void)setDelegate:(id < NSPathControlDelegate >)delegate;
{
	[(NSPathCell *)[self cell] setDelegate: delegate];
	[self registerForDraggedTypes: [NSArray arrayWithObjects: NSPasteboardTypeFileURL, NSURLPboardType, NSFilenamesPboardType, nil]];
}

/* The operations a component dragged from the control allows, kept
   beside the control (it has no instance variables of its own). Until
   set, any operation inside the application and a copy outside it
   (Minkar's choice: a path is copied to where it is dropped). */
static char localMaskKey, remoteMaskKey;

- (void)setDraggingSourceOperationMask:(NSDragOperation)mask forLocal:(BOOL)isLocal;
{
	objc_setAssociatedObject(self, isLocal ? &localMaskKey : &remoteMaskKey, [NSNumber numberWithUnsignedInteger: mask], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSDragOperation)draggingSourceOperationMaskForLocal:(BOOL)isLocal
{
	NSNumber *mask = objc_getAssociatedObject(self, isLocal ? &localMaskKey : &remoteMaskKey);

	if (mask != nil)
		return [mask unsignedIntegerValue];
	return isLocal ? NSDragOperationEvery : NSDragOperationCopy;
}

/* ---- Clicks, double clicks, drags and the pop-up menu ---- */

- (NSPathComponentCell *)_componentAtEvent:(NSEvent *)event
{
	NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];

	return [(NSPathCell *)[self cell] pathComponentCellAtPoint: point withFrame: [self bounds] inView: self];
}

- (void)_clicked:(NSPathComponentCell *)component action:(SEL)action
{
	[(NSPathCell *)[self cell] _setClickedPathComponentCell: component];
	[self setNeedsDisplay: YES];
	if (action != NULL)
		[self sendAction: action to: [self target]];
}

- (void)_choosePopUpItem:(NSMenuItem *)item
{
	[self _clicked: [item representedObject] action: [self action]];
}

/* The pop-up style: a menu of the path's components, the last first, at
   the control. */
- (void)_popUpMenuWithEvent:(NSEvent *)event
{
	NSMenu *menu = [[[NSMenu alloc] initWithTitle: @""] autorelease];
	NSArray *components = [self pathComponentCells];
	NSInteger i;
	id delegate = [self delegate];

	for (i = (NSInteger)[components count] - 1; i >= 0; i--) {
		NSPathComponentCell *component = [components objectAtIndex: i];
		NSMenuItem *item = [[[NSMenuItem alloc] initWithTitle: [component stringValue] ?: @"" action: @selector(_choosePopUpItem:) keyEquivalent: @""] autorelease];

		[item setTarget: self];
		[item setRepresentedObject: component];
		[item setImage: [component image]];
		[menu addItem: item];
	}
	if ([delegate respondsToSelector: @selector(pathControl:willPopUpMenu:)])
		[delegate pathControl: self willPopUpMenu: menu];
	if ([menu numberOfItems] > 0)
		[menu popUpMenuPositioningItem: [menu itemAtIndex: 0] atLocation: NSMakePoint(0, [self isFlipped] ? NSMaxY([self bounds]) : 0) inView: self];
}

- (void)_dragComponent:(NSPathComponentCell *)component event:(NSEvent *)event
{
	NSPasteboard *pasteboard = [NSPasteboard pasteboardWithName: NSDragPboard];
	NSURL *url = [component URL];
	id delegate = [self delegate];
	NSImage *image = [component image];
	NSRect rect = [(NSPathCell *)[self cell] rectOfPathComponentCell: component withFrame: [self bounds] inView: self];
	NSPoint at;

	if (url == nil)
		return;
	[pasteboard declareTypes: [NSArray array] owner: nil];
	if ([url isFileURL]) {
		[pasteboard addTypes: [NSArray arrayWithObject: NSFilenamesPboardType] owner: nil];
		[pasteboard setPropertyList: [NSArray arrayWithObject: [url path]] forType: NSFilenamesPboardType];
	}
	[url writeToPasteboard: pasteboard];
	if ([delegate respondsToSelector: @selector(pathControl:shouldDragPathComponentCell:withPasteboard:)] &&
	    ![delegate pathControl: self shouldDragPathComponentCell: component withPasteboard: pasteboard])
		return;
	if (image == nil)
		image = [[NSWorkspace sharedWorkspace] iconForFile: [url isFileURL] ? [url path] : @"/"];
	image = [[image copy] autorelease];
	[image setSize: NSMakeSize(16, 16)];
	at = NSMakePoint(NSMinX(rect), [self isFlipped] ? NSMidY(rect) + 8 : NSMidY(rect) - 8);
	[self dragImage: image at: at offset: NSZeroSize event: event pasteboard: pasteboard source: self slideBack: YES];
}

- (void)mouseDown:(NSEvent *)event
{
	NSPathComponentCell *component;
	NSPoint start = [event locationInWindow];

	if (![self isEnabled])
		return;
	if ([self pathStyle] == NSPathStylePopUp) {
		[self _popUpMenuWithEvent: event];
		return;
	}
	component = [self _componentAtEvent: event];
	if ([event clickCount] == 2) {
		/* The double action, for the component clicked on. */
		[self _clicked: component action: [self doubleAction]];
		return;
	}
	while (YES) {
		NSEvent *next = [[self window] nextEventMatchingMask: NSLeftMouseUpMask | NSLeftMouseDraggedMask];

		if ([next type] == NSLeftMouseUp) {
			if (component != nil && component == [self _componentAtEvent: next])
				[self _clicked: component action: [self action]];
			return;
		}
		if (component != nil && hypot([next locationInWindow].x - start.x, [next locationInWindow].y - start.y) >= 4) {
			[self _dragComponent: component event: event];
			return;
		}
	}
}

/* ---- Drops ---- */

static NSURL *droppedURL(id <NSDraggingInfo> info)
{
	NSPasteboard *pasteboard = [info draggingPasteboard];
	NSArray *files = [pasteboard propertyListForType: NSFilenamesPboardType];

	if ([files isKindOfClass: [NSArray class]] && [files count] > 0)
		return [NSURL fileURLWithPath: [files objectAtIndex: 0]];
	return [NSURL URLFromPasteboard: pasteboard];
}

- (NSDragOperation)draggingEntered:(id <NSDraggingInfo>)info
{
	id delegate = [self delegate];

	if (![[self cell] isEditable] || [info draggingSource] == self)
		return NSDragOperationNone;
	if ([delegate respondsToSelector: @selector(pathControl:validateDrop:)])
		return [delegate pathControl: self validateDrop: info];
	return droppedURL(info) != nil ? NSDragOperationCopy : NSDragOperationNone;
}

- (NSDragOperation)draggingUpdated:(id <NSDraggingInfo>)info
{
	return [self draggingEntered: info];
}

/* The delegate takes the drop; without one that does, the control's URL
   becomes the one dropped and its action is sent. */
- (BOOL)performDragOperation:(id <NSDraggingInfo>)info
{
	id delegate = [self delegate];
	NSURL *url;

	if ([delegate respondsToSelector: @selector(pathControl:acceptDrop:)])
		return [delegate pathControl: self acceptDrop: info];
	if ((url = droppedURL(info)) == nil)
		return NO;
	[self setURL: url];
	[self sendAction: [self action] to: [self target]];
	return YES;
}

+ (void) initialize;
{
	if (self == [NSPathControl class]) {
		[self setCellClass: [NSPathCell class]];
	}
}

@end
