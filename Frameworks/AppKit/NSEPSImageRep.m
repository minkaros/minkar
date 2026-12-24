/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSEPSImageRep.h>
#include <stdio.h>
#include <string.h>
#import <Foundation/NSData.h>
#import <Foundation/NSArray.h>
#import <AppKit/NSRaise.h>

@implementation NSEPSImageRep

+(NSArray *)imageRepsWithData:(NSData *)data {
   id result=[self imageRepWithData:data];
   
   if(result==nil)
    return nil;
  
   return [NSArray arrayWithObject:result];
}

+imageRepWithData:(NSData *)data {
   return [[[self alloc] initWithData:data] autorelease];
}

-initWithData:(NSData *)data {
   _data=[data retain];
   return self;
}

-(void)dealloc {
   [_data release];
   [super dealloc];
}

-(NSData *)EPSRepresentation {
   return _data;
}

/* The PostScript of an EPS file: all of it, or the part a DOS EPS binary
   header (C5 D0 D3 C6, then the part's offset and length, little-endian)
   points to. */
static NSRange postScriptRange(NSData *data) {
   const uint8_t *bytes=[data bytes];
   NSUInteger     length=[data length];

   if(length>=12 && bytes[0]==0xC5 && bytes[1]==0xD0 && bytes[2]==0xD3 && bytes[3]==0xC6){
    uint32_t offset=bytes[4]|bytes[5]<<8|bytes[6]<<16|(uint32_t)bytes[7]<<24;
    uint32_t size=bytes[8]|bytes[9]<<8|bytes[10]<<16|(uint32_t)bytes[11]<<24;

    if(offset>length)
     return NSMakeRange(0,0);
    return NSMakeRange(offset,MIN((NSUInteger)size,length-offset));
   }
   return NSMakeRange(0,length);
}

/* The box of the file's "%%BoundingBox: llx lly urx ury" comment (the
   Document Structuring Conventions), in the file's default units, points:
   the first one, or the last when the first says "(atend)". Empty when
   there is none. */
-(NSRect)boundingBox {
   NSRange        range=postScriptRange(_data);
   const char    *bytes=(const char *)[_data bytes]+range.location;
   NSUInteger     i=0,length=range.length;
   static const char key[]="%%BoundingBox:";
   const NSUInteger  keyLength=sizeof(key)-1;
   BOOL           atEnd=NO,found=NO;
   double         box[4]={0,0,0,0};

   while(i<length){
    NSUInteger end=i;
    char       line[256];
    NSUInteger lineLength;

    while(end<length && bytes[end]!='\n' && bytes[end]!='\r')
     end++;
    lineLength=MIN(end-i,sizeof(line)-1);
    if(lineLength>=keyLength && memcmp(bytes+i,key,keyLength)==0){
     double values[4];

     memcpy(line,bytes+i,lineLength);
     line[lineLength]='\0';
     if(strstr(line+keyLength,"(atend)")!=NULL){
      if(!found)
       atEnd=YES;
     }
     else if(sscanf(line+keyLength,"%lf %lf %lf %lf",&values[0],&values[1],&values[2],&values[3])==4){
      memcpy(box,values,sizeof(box));
      found=YES;
      if(!atEnd)
       break;
     }
    }
    i=end;
    while(i<length && (bytes[i]=='\n' || bytes[i]=='\r'))
     i++;
   }
   if(!found || box[2]<box[0] || box[3]<box[1])
    return NSZeroRect;
   return NSMakeRect(box[0],box[1],box[2]-box[0],box[3]-box[1]);
}

-(void)prepareGState {
   // do nothing
}

-(BOOL)draw {
   [self prepareGState];
   NSUnimplementedMethod();
   return NO;
}

@end
