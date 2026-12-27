/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSTextContainer.h>
#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSTextView.h>
#import <AppKit/NSTextStorage.h>
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSBezierPath.h>
#import <objc/runtime.h>

@implementation NSTextContainer

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;

    _size.width=[keyed decodeFloatForKey:@"NSWidth"];
    _size.height=1e7;
    _textView=[keyed decodeObjectForKey:@"NSTextView"];
    _layoutManager=[keyed decodeObjectForKey:@"NSLayoutManager"];
    _lineFragmentPadding=0;

       int flags = [coder decodeIntForKey: @"NSTCFlags"];
       _widthTracksTextView = (flags & 1) != 0;
       _heightTracksTextView = (flags & 2) != 0;
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] is not implemented for coder %@",[self class],sel_getName(_cmd),coder];
   }
   return self;
}

-initWithContainerSize:(NSSize)size {
   _size=size;
   _textView=nil;
   _layoutManager=nil;
   _lineFragmentPadding=0;
   _widthTracksTextView=YES;
   _heightTracksTextView=YES;
   return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [super dealloc];
}
-(NSSize)containerSize {
   return _size;
}

-(NSTextView *)textView {
   return _textView;
}

-(BOOL)widthTracksTextView {
   return _widthTracksTextView;
}

-(BOOL)heightTracksTextView {
   return _heightTracksTextView;
}

-(NSLayoutManager *)layoutManager {
   return _layoutManager;
}

-(CGFloat)lineFragmentPadding {
   return _lineFragmentPadding;
}

-(void)setContainerSize:(NSSize)size {
   if(!NSEqualSizes(_size,size)){
    _size=size;
    [_layoutManager textContainerChangedGeometry:self];
   }
}

-(NSSize)size {
   return [self containerSize];
}

-(void)setSize:(NSSize)size {
   [self setContainerSize:size];
}

-(void)setTextView:(NSTextView *)textView {
    if (_heightTracksTextView || _widthTracksTextView) {
        if (_textView) {
            [[NSNotificationCenter defaultCenter] removeObserver:self name:NSViewFrameDidChangeNotification object:_textView];
        }
    }
    _textView = textView;
    [_textView setTextContainer:self];
    if (_heightTracksTextView || _widthTracksTextView) {
        if (_textView) {
            [_textView setPostsFrameChangedNotifications:YES];
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_textViewFrameDidChange:) name:NSViewFrameDidChangeNotification object:_textView];
        }
    }
}

-(void)_textViewFrameDidChange:(NSNotification *)notification
{
    if ([notification object] == _textView) {
        NSSize newSize = _size;
        NSSize textViewSize = [_textView frame].size;
        if (_widthTracksTextView) {
            newSize.width = textViewSize.width;
        }
        if (_heightTracksTextView) {
            newSize.height = textViewSize.height;
        }
        [self setContainerSize:newSize];
    }
}

-(void)setWidthTracksTextView:(BOOL)flag {
    if (flag != _widthTracksTextView) {
        _widthTracksTextView=flag;
        if (_textView) {
            if (_widthTracksTextView) {
                if (_heightTracksTextView == NO) {
                    // Observe our textView frame changes
                    [_textView setPostsFrameChangedNotifications:YES];
                    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_textViewFrameDidChange:) name:NSViewFrameDidChangeNotification object:_textView];
                }
            } else {
                if (_heightTracksTextView == NO) {
                    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSViewFrameDidChangeNotification object:_textView];
                }
            }
        }
    }
}

-(void)setHeightTracksTextView:(BOOL)flag {
    if (flag != _heightTracksTextView) {
        _heightTracksTextView=flag;
        if (_textView) {
            if (_heightTracksTextView) {
                if (_widthTracksTextView == NO) {
                    // Observe our textView frame changes
                    [_textView setPostsFrameChangedNotifications:YES];
                    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_textViewFrameDidChange:) name:NSViewFrameDidChangeNotification object:_textView];
                }
            } else {
                if (_widthTracksTextView == NO) {
                    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSViewFrameDidChangeNotification object:_textView];
                }
            }
        }
    }
}

-(void)setLayoutManager:(NSLayoutManager *)layoutManager {
   _layoutManager=layoutManager;
}

-(void)replaceLayoutManager:(NSLayoutManager *)layoutManager {
    if (layoutManager != _layoutManager) {
        NSLayoutManager *currentLayoutManager = _layoutManager;
        NSArray *textContainers = [currentLayoutManager textContainers];

        // Move ourself from the old layout manager to the new one
        int count = [textContainers count];
        for (int i = 0; i < count; ++i) {
            NSTextContainer *container = [textContainers objectAtIndex:i];
            if (container == self) {
                [layoutManager addTextContainer: container];
                [currentLayoutManager removeTextContainerAtIndex: i];
               break;
            }
        }

        // Update our textStorage to use the new layout manager instead of the old one
        NSTextStorage *textStorage = [currentLayoutManager textStorage];
        [textStorage addLayoutManager: layoutManager];
        [textStorage removeLayoutManager: currentLayoutManager];
    }
}

-(void)setLineFragmentPadding:(CGFloat)padding {
   _lineFragmentPadding=padding;
}

/* ---- exclusion paths ----
   Kept beside the container (its instance variables stay as they are):
   the paths as set, and each path's subpaths flattened to polygons
   (NSData of NSPoint), which is what laying out a line reads. */
static char exclusionPathsKey;
static char exclusionPolygonsKey;

-(NSArray *)exclusionPaths {
   NSArray *paths=objc_getAssociatedObject(self,&exclusionPathsKey);

   return (paths!=nil)?paths:[NSArray array];
}

-(void)setExclusionPaths:(NSArray *)paths {
   NSMutableArray *polygons=[NSMutableArray array];

   paths=[[paths copy] autorelease];
   for(NSBezierPath *path in paths){
    NSBezierPath *flat=[path bezierPathByFlatteningPath];
    NSInteger     i,count=[flat elementCount];
    NSMutableData *polygon=nil;

    for(i=0;i<count;i++){
     NSPoint point;
     NSBezierPathElement element=[flat elementAtIndex:i associatedPoints:&point];

     if(element==NSMoveToBezierPathElement || polygon==nil){
      if([polygon length]>0)
       [polygons addObject:polygon];
      polygon=[NSMutableData data];
     }
     if(element!=NSClosePathBezierPathElement)
      [polygon appendBytes:&point length:sizeof(point)];
    }
    if([polygon length]>0)
     [polygons addObject:polygon];
   }
   objc_setAssociatedObject(self,&exclusionPathsKey,([paths count]>0)?paths:nil,OBJC_ASSOCIATION_RETAIN);
   objc_setAssociatedObject(self,&exclusionPolygonsKey,([polygons count]>0)?polygons:nil,OBJC_ASSOCIATION_RETAIN);
   [_layoutManager textContainerChangedGeometry:self];
   [_textView setNeedsDisplay:YES];
}

/* The part of a polygon (closed) within the band from top to bottom: from
   the least to the greatest x of its edges clipped to the band. NO when
   it does not reach into the band. */
static BOOL polygonSpanInBand(NSData *polygon,CGFloat top,CGFloat bottom,CGFloat *left,CGFloat *right){
   const NSPoint *points=[polygon bytes];
   NSUInteger     i,count=[polygon length]/sizeof(NSPoint);
   BOOL           found=NO;

   for(i=0;i<count;i++){
    NSPoint p=points[i],q=points[(i+1)%count];
    CGFloat xs[2];
    int     n=0,k;

    if((p.y<top && q.y<top) || (p.y>bottom && q.y>bottom))
     continue;
    if(p.y==q.y){
     xs[n++]=p.x;
     xs[n++]=q.x;
    }
    else {
     CGFloat t0=(top-p.y)/(q.y-p.y),t1=(bottom-p.y)/(q.y-p.y),t;

     if(t0>t1){ t=t0; t0=t1; t1=t; }
     t0=MAX(0,t0);
     t1=MIN(1,t1);
     xs[n++]=p.x+(q.x-p.x)*t0;
     xs[n++]=p.x+(q.x-p.x)*t1;
    }
    for(k=0;k<n;k++){
     if(!found){ *left=*right=xs[k]; found=YES; }
     else { *left=MIN(*left,xs[k]); *right=MAX(*right,xs[k]); }
    }
   }
   return found;
}

/* The free stretches of the band between minX and maxX, left to right,
   as (x, width) pairs; returns how many (at most max). */
static NSUInteger freeStretches(NSArray *polygons,CGFloat top,CGFloat bottom,CGFloat minX,CGFloat maxX,NSRect *out,NSUInteger max){
   NSUInteger count=[polygons count],i,j,n=0,used=0;
   CGFloat    spans[2*count+2];
   CGFloat    x=minX;

   for(i=0;i<count;i++){
    CGFloat left,right;

    if(polygonSpanInBand([polygons objectAtIndex:i],top,bottom,&left,&right)){
     spans[2*n]=left;
     spans[2*n+1]=right;
     n++;
    }
   }
   /* The spans in order of their left ends. */
   for(i=1;i<n;i++)
    for(j=i;j>0 && spans[2*j]<spans[2*(j-1)];j--){
     CGFloat l=spans[2*j],r=spans[2*j+1];

     spans[2*j]=spans[2*(j-1)]; spans[2*j+1]=spans[2*(j-1)+1];
     spans[2*(j-1)]=l; spans[2*(j-1)+1]=r;
    }
   for(i=0;i<=n && used<max;i++){
    CGFloat end=(i<n)?MIN(spans[2*i],maxX):maxX;

    if(end>x)
     out[used++]=NSMakeRect(x,top,end-x,bottom-top);
    if(i<n)
     x=MAX(x,spans[2*i+1]);
    if(x>=maxX)
     break;
   }
   return used;
}

/* The proposed rect less the exclusion paths: the first free stretch in
   the sweep (left to right) that has room, from where the proposed rect
   starts (NSTextContainer's lineFragmentRectForProposedRect:... page: the
   fragment is the first available part of the proposed rect, and the
   remaining rect what is left of it after the fragment, where the
   typesetter goes on with the same line); the band moves down, a point at
   a time, while no stretch has room (the narrowest is Minkar's own choice:
   both paddings and 8 points, about one glyph) and the band is still
   beside a path. The remaining rect starts at the next free stretch with
   room (so a shape in the middle has text on both sides) and goes to the
   end of the proposed rect. */
-(NSRect)_rectExcludingPaths:(NSRect)rect proposedX:(CGFloat)proposedX remainingRect:(NSRectPointer)remaining {
   NSArray *polygons=objc_getAssociatedObject(self,&exclusionPolygonsKey);
   CGFloat  narrowest=2*_lineFragmentPadding+8,lowest=0;
   BOOL     newLine=(proposedX<=_lineFragmentPadding);

   if(polygons==nil || NSIsEmptyRect(rect))
    return rect;
   for(NSData *polygon in polygons){
    const NSPoint *points=[polygon bytes];
    NSUInteger     i,count=[polygon length]/sizeof(NSPoint);

    for(i=0;i<count;i++)
     lowest=MAX(lowest,points[i].y);
   }
   narrowest=MIN(narrowest,NSWidth(rect));
   while(YES){
    NSRect     stretches[64];

    /* Below every path: the line as proposed. */
    if(NSMinY(rect)>lowest)
     return rect;
    NSUInteger count=freeStretches(polygons,NSMinY(rect),NSMaxY(rect),NSMinX(rect),NSMaxX(rect),stretches,64),i,best=NSNotFound;

    for(i=0;i<count;i++){
     if(stretches[i].size.width<narrowest)
      continue;
     if(newLine || NSMaxX(stretches[i])>proposedX){ best=i; break; }
    }
    if(best!=NSNotFound){
     if(remaining!=NULL){
      *remaining=NSZeroRect;
      for(i=best+1;i<count;i++)
       if(stretches[i].size.width>=narrowest){
        *remaining=NSMakeRect(NSMinX(stretches[i]),NSMinY(stretches[i]),NSMaxX(rect)-NSMinX(stretches[i]),NSHeight(stretches[i]));
        break;
       }
     }
     return stretches[best];
    }
    if(!newLine || NSMaxY(rect)+1>_size.height)
     return NSZeroRect;
    rect.origin.y+=1;
   }
}

-(BOOL)isSimpleRectangularTextContainer {
   return objc_getAssociatedObject(self,&exclusionPathsKey)==nil;
}

-(BOOL)containsPoint:(NSPoint)point {
   if(!NSPointInRect(point,NSMakeRect(0,0,_size.width,_size.height)))
    return NO;
   for(NSBezierPath *path in objc_getAssociatedObject(self,&exclusionPathsKey))
    if([path containsPoint:point])
     return NO;
   return YES;
}

-(NSRect)lineFragmentRectForProposedRect:(NSRect)proposed sweepDirection:(NSLineSweepDirection)sweep movementDirection:(NSLineMovementDirection)movement remainingRect:(NSRectPointer)remaining {
    NSRect r = {
        .origin = NSZeroPoint,
        .size = _size
    };
    NSRect result=proposed;

    // We don't want to render outside of our rect
    r.origin.x += _lineFragmentPadding;
    r.size.width -= _lineFragmentPadding;
    result=NSIntersectionRect(r, result);

   if(sweep!=NSLineSweepRight || movement!=NSLineMovesDown)
    NSUnimplementedMethod();

   if(result.origin.x+result.size.width>_size.width)
    result.size.width=_size.width-result.origin.x;

    if(result.size.width<=0)
        result=NSZeroRect;

    if(result.size.height<=0)
        result=NSZeroRect;

    *remaining=NSZeroRect;

   if(!NSEqualRects(result,NSZeroRect))
    result=[self _rectExcludingPaths:result proposedX:proposed.origin.x remainingRect:remaining];

   return result;
}

@end
