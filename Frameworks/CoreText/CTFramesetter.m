/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Lines are laid out top down: each line's origin is its baseline, one
 * ascent below the previous line's descent and leading (the first one
 * ascent below the top of the frame). Lines are drawn flush left; the
 * paragraph style's alignment is not applied.
 */

#import <CoreText/CTFramesetter.h>
#import <Foundation/Foundation.h>
#import "CTTypes.h"
#include <math.h>

@interface CTFramesetter : NSObject {
@public
   NSAttributedString *_string;
   CTTypesetterRef _typesetter;
}
@end

@implementation CTFramesetter
-(void)dealloc {
   [_string release];
   if(_typesetter!=NULL)
    CFRelease(_typesetter);
   [super dealloc];
}
@end

@interface CTFrame : NSObject {
@public
   NSMutableArray *_lines;
   CGPoint *_origins;
   CFRange _range;
   CGPathRef _path;
}
@end

@implementation CTFrame
-(void)dealloc {
   [_lines release];
   free(_origins);
   CGPathRelease(_path);
   [super dealloc];
}
@end

CT_DEFINE_TYPE(CTFramesetter, "CTFramesetter")
CT_DEFINE_TYPE(CTFrame, "CTFrame")

CTFramesetterRef CTFramesetterCreateWithAttributedString(CFAttributedStringRef attrString) {
   if(attrString==NULL)
    return NULL;
   CTFramesetter *framesetter=[[CTFramesetter alloc] init];
   framesetter->_string=[(NSAttributedString *)attrString copy];
   framesetter->_typesetter=CTTypesetterCreateWithAttributedString((CFAttributedStringRef)framesetter->_string);
   return (CTFramesetterRef)framesetter;
}

/* Lays the range out in lines of width, until height is used up. Returns
   the lines and their baselines (y measured down from the top), and the
   part of the range laid out. */
static NSMutableArray *layOut(CTFramesetter *framesetter, CFRange stringRange, CGFloat width, CGFloat height,
                              NSMutableArray *baselines, CFRange *laidOut, CGFloat *usedWidth, CGFloat *usedHeight) {
   NSMutableArray *lines=[NSMutableArray array];
   CFIndex length=(CFIndex)[framesetter->_string length];
   CFIndex start=MIN(MAX(stringRange.location,0),length);
   CFIndex end=stringRange.length>0?MIN(start+stringRange.length,length):length;
   CGFloat y=0,widest=0,bottom=0;
   CFIndex index=start;

   while(index<end){
    CFIndex count=CTTypesetterSuggestLineBreak(framesetter->_typesetter,index,width);
    if(count<=0)
     break;
    if(index+count>end)
     count=end-index;
    CTLineRef line=CTTypesetterCreateLine(framesetter->_typesetter,CFRangeMake(index,count));
    CGFloat ascent=0,descent=0,leading=0;
    double lineWidth=CTLineGetTypographicBounds(line,&ascent,&descent,&leading);
    CGFloat baseline=y+ascent;

    if(baseline+descent>height && [lines count]>0){
     CFRelease(line);
     break;
    }
    [lines addObject:(id)line];
    CFRelease(line);
    [baselines addObject:[NSNumber numberWithDouble:baseline]];
    lineWidth-=CTLineGetTrailingWhitespaceWidth(line);
    widest=MAX(widest,(CGFloat)lineWidth);
    bottom=baseline+descent;
    y=bottom+leading;
    index+=count;
   }
   if(laidOut!=NULL)
    *laidOut=CFRangeMake(start,index-start);
   if(usedWidth!=NULL)
    *usedWidth=widest;
   if(usedHeight!=NULL)
    *usedHeight=bottom;
   return lines;
}

CTFrameRef CTFramesetterCreateFrame(CTFramesetterRef framesetterRef, CFRange stringRange, CGPathRef path,
                                    CFDictionaryRef frameAttributes) {
   CTFramesetter *framesetter=(CTFramesetter *)framesetterRef;
   NSMutableArray *baselines=[NSMutableArray array];
   CGRect box;

   if(framesetter==nil || path==NULL)
    return NULL;
   box=CGPathGetBoundingBox(path);
   CTFrame *frame=[[CTFrame alloc] init];
   frame->_path=CGPathRetain(path);
   frame->_lines=[layOut(framesetter,stringRange,box.size.width,box.size.height,baselines,&frame->_range,NULL,NULL) retain];
   frame->_origins=calloc([baselines count]>0?[baselines count]:1,sizeof(CGPoint));
   for(NSUInteger i=0;i<[baselines count];i++)
    frame->_origins[i]=CGPointMake(box.origin.x,CGRectGetMaxY(box)-[[baselines objectAtIndex:i] doubleValue]);
   return (CTFrameRef)frame;
}

CGSize CTFramesetterSuggestFrameSizeWithConstraints(CTFramesetterRef framesetterRef, CFRange stringRange,
                                                    CFDictionaryRef frameAttributes, CGSize constraints, CFRange *fitRange) {
   CTFramesetter *framesetter=(CTFramesetter *)framesetterRef;
   CGFloat width=0,height=0;
   CFRange fit=CFRangeMake(MAX(stringRange.location,0),0);

   if(framesetter!=nil){
    CGFloat maxWidth=constraints.width>0?constraints.width:CGFLOAT_MAX;
    CGFloat maxHeight=constraints.height>0?constraints.height:CGFLOAT_MAX;
    layOut(framesetter,stringRange,maxWidth,maxHeight,[NSMutableArray array],&fit,&width,&height);
   }
   if(fitRange!=NULL)
    *fitRange=fit;
   return CGSizeMake(ceil(width),ceil(height));
}

void CTFrameDraw(CTFrameRef frameRef, CGContextRef context) {
   CTFrame *frame=(CTFrame *)frameRef;

   if(frame==nil || context==NULL)
    return;
   for(NSUInteger i=0;i<[frame->_lines count];i++){
    CGContextSetTextPosition(context,frame->_origins[i].x,frame->_origins[i].y);
    CTLineDraw((CTLineRef)[frame->_lines objectAtIndex:i],context);
   }
}
