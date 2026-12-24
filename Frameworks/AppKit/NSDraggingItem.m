/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <AppKit/NSDraggingItem.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSView.h>
#import <AppKit/NSGraphics.h>
#include <objc/runtime.h>

/* NSPasteboard.m: a pasteboard item read as one of some classes, and the
   items' types. */
@interface NSPasteboard (NSDraggingItems)
-(NSArray *)_itemTypes;
-(id)_readItem:(NSInteger)item types:(NSArray *)have classes:(NSArray *)classArray
   options:(NSDictionary *)options changeCount:(NSInteger)changeCount;
@end

/* Which item of the drag pasteboard a session's dragging item wrote (its
   writer's), kept beside it: NSDraggingItem's instance variables stay as
   they are. */
static char pasteboardIndexKey;

void _NSDraggingItemSetPasteboardIndex(NSDraggingItem *item, NSInteger index);
void _NSDraggingItemSetPasteboardIndex(NSDraggingItem *item, NSInteger index) {
   objc_setAssociatedObject(item,&pasteboardIndexKey,[NSNumber numberWithInteger:index],OBJC_ASSOCIATION_RETAIN);
}

@interface NSDraggingItem (NSDraggingItemImage)
-(void)_drawComponentsAtOrigin:(NSPoint)origin;
@end

static NSInteger pasteboardIndexOf(NSDraggingItem *item) {
   NSNumber *index=objc_getAssociatedObject(item,&pasteboardIndexKey);

   return (index!=nil)?[index integerValue]:-1;
}

NSDraggingImageComponentKey const NSDraggingImageComponentIconKey=@"icon";
NSDraggingImageComponentKey const NSDraggingImageComponentLabelKey=@"label";

@implementation NSDraggingImageComponent

+(instancetype)draggingImageComponentWithKey:(NSDraggingImageComponentKey)key {
   return [[[self alloc] initWithKey:key] autorelease];
}

-initWithKey:(NSDraggingImageComponentKey)key {
   _key=[key copy];
   return self;
}

-(void)dealloc {
   [_key release];
   [_contents release];
   [super dealloc];
}

-(NSDraggingImageComponentKey)key { return _key; }
-(void)setKey:(NSDraggingImageComponentKey)key { key=[key copy]; [_key release]; _key=key; }
-(id)contents { return _contents; }
-(void)setContents:(id)contents { contents=[contents retain]; [_contents release]; _contents=contents; }
-(NSRect)frame { return _frame; }
-(void)setFrame:(NSRect)frame { _frame=frame; }

@end

@implementation NSDraggingItem

-initWithPasteboardWriter:(id<NSPasteboardWriting>)pasteboardWriter {
   _item=[pasteboardWriter retain];
   return self;
}

-(void)dealloc {
   [_item release];
   [_imageComponentsProvider release];
   [super dealloc];
}

-(id)item { return _item; }
-(NSRect)draggingFrame { return _draggingFrame; }
-(void)setDraggingFrame:(NSRect)frame { _draggingFrame=frame; }
-(NSArray *(^)(void))imageComponentsProvider { return _imageComponentsProvider; }

-(void)setImageComponentsProvider:(NSArray *(^)(void))provider {
   provider=[provider copy];
   [_imageComponentsProvider release];
   _imageComponentsProvider=provider;
}

/* One icon component the size of the frame, showing contents. */
-(void)setDraggingFrame:(NSRect)frame contents:(id)contents {
   _draggingFrame=frame;
   [self setImageComponentsProvider:(contents==nil)?nil:^NSArray *{
      NSDraggingImageComponent *component=[NSDraggingImageComponent draggingImageComponentWithKey:NSDraggingImageComponentIconKey];

      [component setContents:contents];
      [component setFrame:NSMakeRect(0,0,frame.size.width,frame.size.height)];
      return [NSArray arrayWithObject:component];
   }];
}

-(NSArray *)imageComponents {
   return (_imageComponentsProvider!=nil)?_imageComponentsProvider():nil;
}

/* The components drawn into the current focus, the frame's origin at
   origin. */
-(void)_drawComponentsAtOrigin:(NSPoint)origin {
   for(NSDraggingImageComponent *component in [self imageComponents]){
    id     contents=[component contents];
    NSRect frame=[component frame];

    frame.origin.x+=origin.x;
    frame.origin.y+=origin.y;
    if([contents isKindOfClass:[NSImage class]])
     [(NSImage *)contents drawInRect:frame fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:0.8];
   }
}

/* The image the components make, frame-sized. */
-(NSImage *)_draggingImage {
   NSArray *components=[self imageComponents];
   NSSize   size=_draggingFrame.size;
   NSImage *image;

   if([components count]==0 || size.width<=0 || size.height<=0)
    return nil;
   image=[[[NSImage alloc] initWithSize:size] autorelease];
   [image lockFocus];
   [self _drawComponentsAtOrigin:NSZeroPoint];
   [image unlockFocus];
   return image;
}

@end

@implementation NSDraggingSession

-(void)dealloc {
   [_draggingPasteboard release];
   [_items release];
   [super dealloc];
}

-(void)_setPasteboard:(NSPasteboard *)pasteboard items:(NSArray *)items {
   pasteboard=[pasteboard retain];
   [_draggingPasteboard release];
   _draggingPasteboard=pasteboard;
   items=[items copy];
   [_items release];
   _items=items;
}

-(NSDraggingFormation)draggingFormation { return _draggingFormation; }
-(void)setDraggingFormation:(NSDraggingFormation)value { _draggingFormation=value; }
-(BOOL)animatesToStartingPositionsOnCancelOrFail { return _animatesToStartingPositionsOnCancelOrFail; }
-(void)setAnimatesToStartingPositionsOnCancelOrFail:(BOOL)flag { _animatesToStartingPositionsOnCancelOrFail=flag; }
-(NSInteger)draggingLeaderIndex { return _draggingLeaderIndex; }
-(void)setDraggingLeaderIndex:(NSInteger)value { _draggingLeaderIndex=value; }
-(NSPasteboard *)draggingPasteboard { return _draggingPasteboard; }
-(NSInteger)draggingSequenceNumber { return _draggingSequenceNumber; }
-(NSPoint)draggingLocation { return _draggingLocation; }

/* Each item in the session's order, its index its own. An item whose
   writer is not of the classes is read from its pasteboard item as one of
   them (the block gets a dragging item for that object, and what it sets
   of the frame and the image goes back to the session's); one that cannot
   be is skipped. */
-(void)enumerateDraggingItemsWithOptions:(NSDraggingItemEnumerationOptions)enumOpts forView:(NSView *)view classes:(NSArray *)classArray searchOptions:(NSDictionary *)searchOptions usingBlock:(void (^)(NSDraggingItem *draggingItem, NSInteger idx, BOOL *stop))block {
   BOOL       stop=NO;
   NSArray   *items=[[_items retain] autorelease];
   NSArray   *itemTypes=nil;
   NSMutableIndexSet *enumerated=[NSMutableIndexSet indexSet];

   for(NSUInteger index=0;index<[items count] && !stop;index++){
    NSDraggingItem *item=[items objectAtIndex:index];
    BOOL matches=([classArray count]==0);

    for(Class cls in classArray)
     if([[item item] isKindOfClass:cls])
      matches=YES;
    if(matches){
     [enumerated addIndex:index];
     block(item,(NSInteger)index,&stop);
     continue;
    }

    NSInteger pasteboardIndex=pasteboardIndexOf(item);

    if(pasteboardIndex<0 || _draggingPasteboard==nil)
     continue;
    if(itemTypes==nil)
     itemTypes=[_draggingPasteboard _itemTypes];
    if(pasteboardIndex>=(NSInteger)[itemTypes count])
     continue;
    id object=[_draggingPasteboard _readItem:pasteboardIndex types:[itemTypes objectAtIndex:pasteboardIndex]
       classes:classArray options:searchOptions changeCount:[_draggingPasteboard changeCount]];
    if(object==nil)
     continue;

    NSDraggingItem *read=[[[NSDraggingItem alloc] initWithPasteboardWriter:object] autorelease];

    [read setDraggingFrame:[item draggingFrame]];
    [read setImageComponentsProvider:[item imageComponentsProvider]];
    [enumerated addIndex:index];
    block(read,(NSInteger)index,&stop);
    [item setDraggingFrame:[read draggingFrame]];
    [item setImageComponentsProvider:[read imageComponentsProvider]];
   }
   if(enumOpts&NSDraggingItemEnumerationClearNonenumeratedImages)
    for(NSUInteger index=0;index<[items count];index++)
     if(![enumerated containsIndex:index])
      [[items objectAtIndex:index] setImageComponentsProvider:nil];
}

/* The image of every item, in one: the union of their frames (in the
   source view's coordinates, flipped or not), each item's components at
   its place. */
-(NSImage *)_compositeImageWithFrame:(NSRect *)frameOut flipped:(BOOL)flipped {
   NSRect   all=NSZeroRect;
   NSImage *image;

   for(NSDraggingItem *item in _items)
    if([[item imageComponents] count]>0 && NSWidth([item draggingFrame])>0 && NSHeight([item draggingFrame])>0)
     all=NSIsEmptyRect(all)?[item draggingFrame]:NSUnionRect(all,[item draggingFrame]);
   if(frameOut!=NULL)
    *frameOut=all;
   if(NSIsEmptyRect(all))
    return nil;
   image=[[[NSImage alloc] initWithSize:all.size] autorelease];
   [image lockFocus];
   for(NSDraggingItem *item in _items){
    NSRect frame=[item draggingFrame];

    [item _drawComponentsAtOrigin:NSMakePoint(NSMinX(frame)-NSMinX(all),
       flipped?NSMaxY(all)-NSMaxY(frame):NSMinY(frame)-NSMinY(all))];
   }
   [image unlockFocus];
   return image;
}

@end
