/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import "NSInterfaceGraphics.h"
#import <AppKit/NSGraphicsContextFunctions.h>
#import <ApplicationServices/ApplicationServices.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSView.h>
#import "../NSScratchBuffer.h"
#include <limits.h>
#include <math.h>

static NSRect NSInterfaceDrawRects(NSRect boundsRect,NSRect clipRect,const NSRect *sides,NSColor **colors,int count) {
   CGContextRef graphicsPort=NSCurrentGraphicsPort();

   CGContextSaveGState(graphicsPort);
   CGContextClipToRect(graphicsPort,clipRect);
   NSRectFillListWithColors(sides,colors,count);
   CGContextRestoreGState(graphicsPort);

   return boundsRect;
}

void NSInterfaceDrawButton(NSRect rect,NSRect clipRect) {
   NSDrawButton(rect,clipRect);
}

void NSInterfaceDrawHighlightedButton(NSRect rect,NSRect clipRect) {
   NSRect   rects[7];
   NSColor *colors[7];
   int      i;

   for(i=0;i<7;i++)
    rects[i]=rect;

   if([[NSGraphicsContext currentContext] isFlipped]){
    colors[0]=[NSColor blackColor];
    rects[0].origin.y+=rect.size.height-1;
    rects[0].size.height=1;

    colors[1]=[NSColor blackColor];
    rects[1].origin.x+=rect.size.width-1;
    rects[1].size.width=1;

    colors[2]=[NSColor darkGrayColor];
    rects[2].origin.x+=1;
    rects[2].size.width-=2;
    rects[2].origin.y+=rect.size.height-2;
    rects[2].size.height=1;

    colors[3]=[NSColor darkGrayColor];
    rects[3].origin.x+=rect.size.width-2;
    rects[3].origin.y+=1;
    rects[3].size.width=1;
    rects[3].size.height-=2;

    colors[4]=[NSColor whiteColor];
    rects[4].size.height=1;
    rects[4].size.width-=1;

    colors[5]=[NSColor whiteColor];
    rects[5].size.width=1;
    rects[5].size.height-=1;
 
    colors[6]=[NSColor highlightColor];
    rects[6].origin.x+=1;
    rects[6].origin.y+=1;
    rects[6].size.width-=3;
    rects[6].size.height-=3;
   }
   else {
    colors[0]=[NSColor blackColor];
    rects[0].size.height=1;

    colors[1]=[NSColor blackColor];
    rects[1].origin.x+=rect.size.width-1;
    rects[1].size.width=1;

    colors[2]=[NSColor darkGrayColor];
    rects[2].origin.x+=1;
    rects[2].origin.y+=1;
    rects[2].size.width-=2;
    rects[2].size.height=1;

    colors[3]=[NSColor darkGrayColor];
    rects[3].origin.x+=rect.size.width-2;
    rects[3].origin.y+=2;
    rects[3].size.width=1;
    rects[3].size.height-=2;

    colors[4]=[NSColor whiteColor];
    rects[4].origin.y+=1;
    rects[4].size.width=1;
    rects[4].size.height-=1;

    colors[5]=[NSColor whiteColor];
    rects[5].origin.y+=rect.size.height-1;
    rects[5].size.width-=1;
    rects[5].size.height=1;

    colors[6]=[NSColor highlightColor];
    rects[6].origin.x+=1;
    rects[6].origin.y+=2;
    rects[6].size.width-=3;
    rects[6].size.height-=3;
   }

   NSInterfaceDrawRects(rect,clipRect,rects,colors,7);
}

void NSInterfaceDrawDepressedButton(NSRect rect,NSRect clipRect) {
   NSDrawGrayBezel(rect,clipRect);
}

void NSInterfaceDrawDepressedHighlightedButton(NSRect rect,NSRect clipRect) {
}

void NSInterfaceDrawScrollerButton(NSRect rect,NSRect clipRect) {
   NSDrawButton(rect,clipRect);
}

void NSInterfaceDrawDepressedScrollerButton(NSRect rect,NSRect clipRect) {
   NSRect   rects[5];
   NSColor *colors[5];
   int      i;

   for(i=0;i<5;i++)
    rects[i]=rect;

   // center
   colors[0]=[NSColor controlColor];
   rects[0].origin.x+=1;
   rects[0].origin.y+=1;
   rects[0].size.width-=2;
   rects[0].size.height-=2;

   // top
   colors[1]=[NSColor controlShadowColor];
   rects[1].size.height=1;

   // right
   colors[2]=[NSColor controlShadowColor];
   rects[2].size.width=1;

   // left
   colors[3]=[NSColor controlShadowColor];
   rects[3].origin.x+=rect.size.width-1;
   rects[3].size.width=1;

   // bottom
   colors[4]=[NSColor controlShadowColor];
   rects[4].origin.y+=rect.size.height-1;
   rects[4].size.height=1;

   NSInterfaceDrawRects(rect,clipRect,rects,colors,5);
}

void NSInterfaceDrawBrowserHeader(NSRect rect,NSRect clipRect) {
   NSRect rects[3];
   NSColor *colors[3];
   int i;

   for (i = 0; i < 3; ++i)
       rects[i]=rect;

   if ([[NSGraphicsContext currentContext] isFlipped]) {
       colors[0] = [NSColor controlShadowColor];
       colors[1] = [NSColor whiteColor];
       rects[1].origin.x+=1;
       rects[1].origin.y+=1;
       rects[1].size.width-=1;
       rects[1].size.height-=1;
       colors[2] = [NSColor controlColor];
       rects[2].origin.x+=1;
       rects[2].origin.y+=1;
       rects[2].size.width-=2;
       rects[2].size.height-=2;
   }
   else {
       colors[0] = [NSColor controlShadowColor];
       colors[1] = [NSColor whiteColor];
       rects[1].origin.x+=1;
       rects[1].size.width-=1;
       rects[1].size.height-=1;
       colors[2] = [NSColor controlColor];
       rects[2].origin.x+=1;
       rects[2].origin.y+=1;
       rects[2].size.width-=2;
       rects[2].size.height-=2;
   }

   NSInterfaceDrawRects(rect,clipRect,rects,colors,3);
}

void NSInterfaceDrawProgressIndicatorBezel(NSRect rect,NSRect clipRect) {
   NSInterfaceDrawBrowserHeader(rect,clipRect);
}


/* Minkar: a coordinate the dot loops can run on as an int, with room for
   their one step past it. */
static BOOL NSInterfaceDotCoordinateFits(CGFloat value) {
   return isfinite(value) && value>=(CGFloat)INT_MIN+1 && value<=(CGFloat)INT_MAX-1;
}

void NSInterfaceDrawOutlineGrid(NSRect rect,CGContextRef context) {
   if(rect.size.width<0)
    return;
   if(rect.size.height<0)
    return;
/* Minkar: the rectangles were a stack array as long as the two sides,
   which run past a thread's stack for a rectangle thousands of points
   wide, and a size that is not finite or not an int (NaN passed the tests
   above) made that length anything. A rectangle whose edges are not
   finite or do not fit an int is not drawn; the rectangles are on the
   heap past a few, and are not drawn if they cannot be had. They are
   still filled in one call. */
   if(!NSInterfaceDotCoordinateFits(rect.origin.x) || !NSInterfaceDotCoordinateFits(rect.origin.y) ||
      !NSInterfaceDotCoordinateFits(NSMaxX(rect)) || !NSInterfaceDotCoordinateFits(NSMaxY(rect)))
    return;
   {
    NSRect  small[64];
    NSRect *rects;
    int     count=0;
    int     x,y,maxx=NSMaxX(rect),maxy=NSMaxY(rect);
    BOOL    on=NO;
    // Steps along each side, as the loops below take them; a dot every other step.
    size_t  across=(size_t)((int64_t)maxx-(int64_t)(int)rect.origin.x+1);
    size_t  up=(size_t)((int64_t)maxy-(int64_t)(int)rect.origin.y+1);

    /* Sides of a million points together at most (32 MiB of rectangles):
       more would take the machine's memory, and near 2^31 a side the count
       would not fit an int. No rectangle on a screen comes near. */
    if(across+up>(1u<<20))
     return;
    rects=NSScratchAllocate(small,sizeof(small),across+up+2,sizeof(NSRect));
    if(rects==NULL)
     return;
    @try {
     for(x=rect.origin.x;x<maxx;x++,on=!on)
      if(on)
       rects[count++]=NSMakeRect(x,rect.origin.y,1,1);

     for(y=rect.origin.y;y<maxy;y++,on=!on)
      if(on)
       rects[count++]=NSMakeRect(maxx-1,y,1,1);

     CGContextFillRects(context,rects,count);
    }
    @finally {
     NSScratchFree(rects,small);
    }
   }
}
