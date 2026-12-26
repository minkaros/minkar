/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Copyright (C) 2022-2024 Zoe Knox <zoe@ravynsoft.com>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
of the Software, and to permit persons to whom the Software is furnished to do
so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE. */

#import <AudioToolbox/AudioServices.h>
#import <AppKit/NSDisplay.h>
#import <AppKit/NSDraggingManager.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSColorList.h>
#import <AppKit/NSFontTypeface.h>
#import <Onyx2D/O2Font.h>
#import <AppKit/O2Font_FT.h>
#import <fontconfig.h>

#include <SkyLight/SkyLight.h>
#import <CoreGraphics/CGDirectDisplay.h>

void NSCursorMouseDidMove(void);

extern int _CGUsesSkyLight(void);

/* The legacy server's menu bar, drawn by SystemUIServer. */
#define LEGACY_MENU_BAR_HEIGHT 24

/* The menu bar's height on a display: the window server keeps it (WS4a). */
CGFloat _NSMenuBarHeightForDisplay(CGDirectDisplayID display) {
    uint32_t height = 0;

    if(!_CGUsesSkyLight())
        return LEGACY_MENU_BAR_HEIGHT;
    if(SLSGetDisplayMenuBarHeight(display, &height) != kSLSErrorSuccess)
        return 0;
    return height;
}

/* A display's bounds (from the top left of the main display, y down) in
 * AppKit's screen coordinates (from the bottom left, y up), and its
 * visible part, without the menu bar and the Dock (unless it hides
 * itself), on whichever edge the Dock is: as on the reference platform. */
static NSRect screenFrame(CGDirectDisplayID display, CGFloat mainHeight, NSRect *visible) {
    CGRect b = CGDisplayBounds(display);
    NSRect frame = NSMakeRect(b.origin.x, mainHeight - (b.origin.y + b.size.height),
        b.size.width, b.size.height);

    *visible = frame;
    visible->size.height -= _NSMenuBarHeightForDisplay(display);

    SLSIntRect r;
    if(_CGUsesSkyLight() && SLSGetDisplayDockRect(display, &r) == kSLSErrorSuccess &&
       r.width > 0 && r.height > 0) {
        NSRect dock = NSIntersectionRect(frame,
            NSMakeRect(r.x, mainHeight - (r.y + r.height), r.width, r.height));

        if(!NSIsEmptyRect(dock)) {
            if(NSWidth(dock) >= NSHeight(dock)) {
                CGFloat top = MIN(NSMaxY(dock), NSMaxY(*visible));
                visible->size.height = NSMaxY(*visible) - top;
                visible->origin.y = top;
            } else if(NSMidX(dock) < NSMidX(frame)) {
                CGFloat left = MIN(NSMaxX(dock), NSMaxX(*visible));
                visible->size.width = NSMaxX(*visible) - left;
                visible->origin.x = left;
            } else
                visible->size.width = MAX(NSMinX(dock) - NSMinX(*visible), 0);
        }
    }
    return frame;
}

@implementation NSDisplay

+(void)initialize {
   if(self==[NSDisplay class]){
    NSDictionary *map=[NSDictionary dictionaryWithObjectsAndKeys:
     @"Command",@"LeftControl",
     @"Alt",@"LeftAlt",
     @"Control",@"RightControl",
     @"Alt",@"RightAlt",
     nil];
    NSDictionary *modifierMapping=[NSDictionary dictionaryWithObject:map forKey:@"NSModifierFlagMapping"];

    [[NSUserDefaults standardUserDefaults] registerDefaults:modifierMapping];
   }
}

+(NSDisplay *)currentDisplay {
   return NSThreadSharedInstance(@"NSDisplay");
}

/* The screens, main first, from the displays as they are now; again
 * when a display changes (-[NSApplication _displayReconfigured:flags:]). */
-(void)_reloadScreens {
    [_screens removeAllObjects];

    CGDirectDisplayID cgDisplays[8];
    uint32_t count = 0;
    CGDirectDisplayID mainDisplay = CGMainDisplayID();
    CGGetActiveDisplayList(8, &cgDisplays, &count);

    // make the main display first in our screen list
    // the main display is the one that has an origin of 0,0
    CGDisplayModeRef mode = CGDisplayCopyDisplayMode(mainDisplay);
    CGColorSpaceRef cs = CGDisplayCopyColorSpace(mainDisplay);
    CGFloat mainHeight = CGDisplayBounds(mainDisplay).size.height;
    NSRect visFrame;
    NSRect frame = screenFrame(mainDisplay, mainHeight, &visFrame);
    if(NSIsEmptyRect(frame)) {
        frame = NSMakeRect(0, 0, CGDisplayModeGetWidth(mode), CGDisplayModeGetHeight(mode));
        visFrame = frame;
        visFrame.size.height -= _NSMenuBarHeightForDisplay(mainDisplay);
    }
    NSScreen *screen = [[[NSScreen alloc] initWithFrame:frame visibleFrame:visFrame] autorelease];
    [screen _propertiesFromMode:mode colorSpace:cs displayID:mainDisplay];
    CGDisplayModeRelease(mode);
    [_screens addObject:screen];

    // now add any other displays as additional screens
    for(int i = 0; i < count; ++i) {
        if(cgDisplays[i] == mainDisplay)
            continue;
        mode = CGDisplayCopyDisplayMode(cgDisplays[i]);
        cs = CGDisplayCopyColorSpace(mainDisplay);
        frame = screenFrame(cgDisplays[i], mainHeight, &visFrame);
        NSScreen *screen = [[[NSScreen alloc] initWithFrame:frame visibleFrame:visFrame] autorelease];
        [screen _propertiesFromMode:mode colorSpace:cs displayID:cgDisplays[i]];
        CGDisplayModeRelease(mode);
        [_screens addObject:screen];
    }
}

-init {
    _eventQueue=[NSMutableArray new];
    _screens = [NSMutableArray new];
    [self _reloadScreens];
    _depth = 32;
    return self;
}

-(NSArray *)screens {
    return [NSArray arrayWithArray:_screens];
}

-(uint32_t)depth { return _depth; }

-(NSPasteboard *)pasteboardWithName:(NSString *)name {
   NSUnimplementedMethod();
   return nil;
}

-(NSDraggingManager *)draggingManager {
   return [NSDraggingManager _sharedManager];
}

-(NSColor *)colorWithName:(NSString *)colorName {
   if([colorName isEqual:@"controlColor"])
      return [NSColor lightGrayColor];
   if([colorName isEqual:@"disabledControlTextColor"])
      return [NSColor grayColor];
   if([colorName isEqual:@"controlTextColor"])
      return [NSColor blackColor];
   if([colorName isEqual:@"menuBackgroundColor"])
      return [NSColor lightGrayColor];
   if([colorName isEqual:@"controlShadowColor"])
      return [NSColor darkGrayColor];
   if([colorName isEqual:@"selectedControlColor"])
      return [NSColor cyanColor];
   if([colorName isEqual:@"controlBackgroundColor"])
      return [NSColor whiteColor];
   if([colorName isEqual:@"controlLightHighlightColor"])
      return [NSColor lightGrayColor];

   if([colorName isEqual:@"textBackgroundColor"])
      return [NSColor whiteColor];
   if([colorName isEqual:@"textColor"])
      return [NSColor blackColor];
   if([colorName isEqual:@"menuItemTextColor"])
      return [NSColor blackColor];
   if([colorName isEqual:@"selectedMenuItemTextColor"])
      return [NSColor blackColor];
   if([colorName isEqual:@"selectedMenuItemColor"])
      return [NSColor cyanColor];
   if([colorName isEqual:@"selectedControlTextColor"])
      return [NSColor blackColor];
   
   return nil;
}

-(void)_addSystemColor:(NSColor *) result forName:(NSString *)colorName {
   NSUnimplementedMethod();
 }


-(NSTimeInterval)textCaretBlinkInterval {
   return 0.5;
}

/* The cursor through Core Graphics, whose hide count each call raises and
   lowers (CGDisplayHideCursor and CGDisplayShowCursor): it shows again
   when every hide has had its show, and a show without a hide is not kept
   for later. */
-(void)hideCursor {
   CGDisplayHideCursor(CGMainDisplayID());
}

-(void)unhideCursor {
   CGDisplayShowCursor(CGMainDisplayID());
}

// Arrow, IBeam, HorizontalResize, VerticalResize
-(id)cursorWithName:(NSString *)name {
   NSUnimplementedMethod();
   return nil;
}

-(void)setCursor:(id)cursor {
   NSUnimplementedMethod();
}

/* The first event in the queue the mask takes, NSNotFound with none. The
   caller holds the queue. */
-(NSUInteger)_indexOfEventMatchingMask:(NSEventMask)mask {
    NSUInteger i, count=[_eventQueue count];

    for(i=0;i<count;i++)
        if(NSEventMaskFromType([(NSEvent *)[_eventQueue objectAtIndex:i] type])&mask)
            return i;
    return NSNotFound;
}

/* The events the mask does not take stay in the queue, in their order, for
   whoever asks for them next: a key typed while a control tracks the mouse
   is not lost. */
-(NSEvent *)nextEventMatchingMask:(NSEventMask)mask untilDate:(NSDate *)untilDate inMode:(NSString *)mode dequeue:(BOOL)dequeue {
    NSEvent *result=nil;
    /* The event pipe is watched in a mode while any call waits in it: a
       call made while another waits (a perform, a timer, a callback
       running the loop again in the same mode) took the source away as it
       returned, and the outer call slept on with events queued and the
       pipe full. Counted per thread, as its run loop is. */
    NSMutableDictionary *threadInfo=[[NSThread currentThread] threadDictionary];
    NSCountedSet *watching=[threadInfo objectForKey:@"_NSDisplayWatchedModes"];

    if(watching==nil){
        watching=[NSCountedSet set];
        [threadInfo setObject:watching forKey:@"_NSDisplayWatchedModes"];
    }
    mode=[[mode copy] autorelease];

    @synchronized(_eventQueue) {
        if([self _indexOfEventMatchingMask:mask]!=NSNotFound)
            untilDate=[NSDate date];
    }

    if([watching countForObject:mode]==0)
        [[NSRunLoop currentRunLoop] addInputSource:[NSApp inputSource] forMode:mode];
    [watching addObject:mode];
    [[NSRunLoop currentRunLoop] runMode:mode beforeDate:untilDate];
    [NSApp _drainPipe]; // if there are events, read one at a time
    [watching removeObject:mode];
    if([watching countForObject:mode]==0)
        [[NSRunLoop currentRunLoop] removeInputSource:[NSApp inputSource] forMode:mode];

    /* The queue is filled by the window server's thread too. */
    @synchronized(_eventQueue) {
    NSUInteger index=[self _indexOfEventMatchingMask:mask];

    if(index!=NSNotFound) {
        result=[[[_eventQueue objectAtIndex:index] retain] autorelease];

        /* Where the pointer is on the screen (mouseLocation): an event's
           location is its window's, so the window's origin is added. */
        if(NSEventMaskFromType([result type]) & (NSMouseMovedMask | NSLeftMouseDraggedMask |
           NSRightMouseDraggedMask | NSOtherMouseDraggedMask | NSLeftMouseDownMask |
           NSLeftMouseUpMask | NSRightMouseDownMask | NSRightMouseUpMask)) {
            NSPoint p = [result locationInWindow];
            NSWindow *w = [result window];
            if(w != nil) {
                p.x += NSMinX([w frame]);
                p.y += NSMinY([w frame]);
            }
            pointerPos = p;
        }

        /* A cursor hidden until the mouse moves shows again. */
        if(dequeue && (NSEventMaskFromType([result type]) & (NSMouseMovedMask | NSLeftMouseDraggedMask |
           NSRightMouseDraggedMask | NSOtherMouseDraggedMask)))
            NSCursorMouseDidMove();

        if(dequeue)
            [_eventQueue removeObjectAtIndex:index];
    }
    }

    if(result==nil)
        result=[[[NSEvent alloc] initWithType:NSAppKitSystem location:NSMakePoint(0,0) modifierFlags:0 window:nil] autorelease];
   
    return result;
}

/* The events before the given one that the mask takes, each by its own
   type (it looked at the given event's). The given one is usually the last
   that a tracking loop took, out of the queue by now: then those older than
   it. What the window server tells the app about its windows and displays
   (NSAppKitDefined) is not input to discard. */
-(void)discardEventsMatchingMask:(NSEventMask)mask beforeEvent:(NSEvent *)event {
   @synchronized(_eventQueue) {
   NSUInteger marker=[_eventQueue indexOfObjectIdenticalTo:event];
   NSUInteger i=0, count=(marker!=NSNotFound)?marker:[_eventQueue count];

   for(;i<count;){
    NSEvent *check=[_eventQueue objectAtIndex:i];

    if((NSEventMaskFromType([check type])&mask) && [check type]!=NSAppKitDefined &&
       (marker!=NSNotFound || [check timestamp]<[event timestamp])){
     [_eventQueue removeObjectAtIndex:i];
     count--;
    }
    else
     i++;
   }
   }
}

/* Called on the window server's thread as well as the main one. */
-(void)postEvent:(NSEvent *)event atStart:(BOOL)atStart {
   @synchronized(_eventQueue) {
   if(atStart)
    [_eventQueue insertObject:event atIndex:0];
   else
    [_eventQueue addObject:event];
   }
}

-(BOOL)containsAndRemovePeriodicEvents {
   @synchronized(_eventQueue) {
   BOOL result=NO;
   int  count=[_eventQueue count];

   while(--count>=0){
    if([(NSEvent *)[_eventQueue objectAtIndex:count] type]==NSPeriodic){
     result=YES;
     [_eventQueue removeObjectAtIndex:count];
    }
   }

   return result;
   }
}

-(NSEventModifierFlags)modifierForDefault:(NSString *)key:(NSUInteger)standard {
   NSDictionary *modmap=[[NSUserDefaults standardUserDefaults] dictionaryForKey:@"NSModifierFlagMapping"];
   NSString     *remap=[modmap objectForKey:key];

   if([remap isEqualToString:@"Command"])
    return NSCommandKeyMask;
   if([remap isEqualToString:@"Alt"])
    return NSAlternateKeyMask;
   if([remap isEqualToString:@"Control"])
    return NSControlKeyMask;

   return standard;
}

-(void)beep {
   /* Minkar: the user's alert sound. */
   AudioServicesPlayAlertSound(kSystemSoundID_UserPreferredAlert);
}

-(NSSet *)allFontFamilyNames {
   int i;
   FcPattern *pat=FcPatternCreate();
   FcObjectSet *props=FcObjectSetBuild(FC_FAMILY, NULL);
   
   FcFontSet *set = FcFontList (O2FontSharedFontConfig(), pat, props);
   NSMutableSet* ret=[NSMutableSet set];
   
   for(i = 0; i < set->nfont; i++)
   {
      FcChar8 *family;
      if (FcPatternGetString (set->fonts[i], FC_FAMILY, 0, &family) == FcResultMatch) {
         [ret addObject:[NSString stringWithUTF8String:(char*)family]];
      }
   }
   
   FcPatternDestroy(pat);
   FcObjectSetDestroy(props);
   FcFontSetDestroy(set);
   return ret;
}

-(NSArray *)fontTypefacesForFamilyName:(NSString *)familyName {
   int i;
   FcPattern *pat=FcPatternCreate();
   FcPatternAddString(pat, FC_FAMILY, (unsigned char*)[familyName UTF8String]);
   FcObjectSet *props=FcObjectSetBuild(FC_FAMILY, FC_STYLE, FC_SLANT, FC_WIDTH, FC_WEIGHT, NULL);

   FcFontSet *set = FcFontList (O2FontSharedFontConfig(), pat, props);
   NSMutableArray* ret=[NSMutableArray array];
   
   for(i = 0; i < set->nfont; i++)
   {
      FcChar8 *typeface;
      FcPattern *p=set->fonts[i];
      if (FcPatternGetString (p, FC_STYLE, 0, &typeface) == FcResultMatch) {
         NSString* traitName=[NSString stringWithUTF8String:(char*)typeface];
         FcChar8* pattern=FcNameUnparse(p);
         NSString* name=[NSString stringWithUTF8String:(char*)pattern];
         FcStrFree(pattern);
         
         NSFontTraitMask traits=0;
         int slant, width, weight;
         
         FcPatternGetInteger(p, FC_SLANT, FC_SLANT_ROMAN, &slant);
         FcPatternGetInteger(p, FC_WIDTH, FC_WIDTH_NORMAL, &width);
         FcPatternGetInteger(p, FC_WEIGHT, 0, &weight);

         switch(slant) {
            case FC_SLANT_OBLIQUE:
            case FC_SLANT_ITALIC:
               traits|=NSItalicFontMask;
               break;
         }
         
         if(weight>FC_WEIGHT_SEMIBOLD)
            traits|=NSBoldFontMask;

         if(width<=FC_WIDTH_SEMICONDENSED)
            traits|=NSNarrowFontMask;
         else if(width>=FC_WIDTH_SEMIEXPANDED)
            traits|=NSExpandedFontMask;

        // FIXME: we should set FixedPitch (monospace) and other attrs too (see NSFontManager.h)
         
         name = [NSString stringWithFormat:@"%@-%@",
            [[[[name componentsSeparatedByString:@":"] firstObject] // strip off any 'style=XXX' stuff
            componentsSeparatedByString:@","] firstObject],         // and any multiple names
            traitName]; // and append "-Traits"
         NSFontTypeface *face=[[NSFontTypeface alloc] initWithName:name traitName:traitName traits:traits];
         [ret addObject:face];
         [face release];
      }
   }
   
   FcPatternDestroy(pat);
   FcObjectSetDestroy(props);
   FcFontSetDestroy(set);
   return ret;
}

-(CGFloat)scrollerWidth {
   return 15.0;
}

-(CGFloat)doubleClickInterval {
   return [NSEvent doubleClickInterval];
}


-(NSInteger)runModalPageLayoutWithPrintInfo:(NSPrintInfo *)printInfo {
   NSUnimplementedMethod();
	return 0;
}

-(NSInteger)runModalPrintPanelWithPrintInfoDictionary:(NSMutableDictionary *)attributes {
   NSUnimplementedMethod();
   return 0;
}

-(O2Context *)graphicsPortForPrintOperationWithView:(NSView *)view printInfo:(NSPrintInfo *)printInfo pageRange:(NSRange)pageRange {
   NSUnimplementedMethod();
   return nil;
}

-(NSInteger)savePanel:(NSSavePanel *)savePanel runModalForDirectory:(NSString *)directory file:(NSString *)file {
   NSUnimplementedMethod();
   return 0;
}

-(NSInteger)openPanel:(NSOpenPanel *)openPanel runModalForDirectory:(NSString *)directory file:(NSString *)file types:(NSArray *)types {
   NSUnimplementedMethod();
   return 0;
}

-(NSPoint)mouseLocation {
    return pointerPos;
}

/* The modifier keys held now, from the window server's input state
   (CGEventFlags and NSEventModifierFlags share their bits). */
-(NSUInteger)currentModifierFlags {
   return (NSUInteger)CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) &
      NSDeviceIndependentModifierFlagsMask;
}

@end

void NSColorSetCatalogColor(NSString *catalogName,NSString *colorName,NSColor *color){
    NSColorList *list = [NSColorList colorListNamed:catalogName];
    if(list)
        [list setColor:color forKey:colorName];
}

NSColor *NSColorGetCatalogColor(NSString *catalogName,NSString *colorName){
    return [NSColor colorWithCatalogName:catalogName colorName:colorName];
}

#import <AppKit/NSGraphicsStyle.h>

@implementation NSGraphicsStyle (Overrides) 
-(void)drawMenuBranchArrowInRect:(NSRect)rect selected:(BOOL)selected {
    NSImage* arrow=[NSImage imageNamed:@"NSMenuArrow"];
    // ??? magic numbers
    rect.origin.y+=5;
    rect.origin.x-=2;
    [arrow drawInRect:rect fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0];
}
@end
