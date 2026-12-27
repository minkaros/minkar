/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSTextList.h>
#import <AppKit/NSRaise.h>
#import <Foundation/NSException.h>
#import "NSAppKitSecureDecoding.h"

@implementation NSTextList

-initWithMarkerFormat:(NSString *)format options:(NSUInteger)options {
   _markerFormat=[format copy];
   _options=options;
   return self;
}

/* NSCopying (NSTextList's page): a list with the same format and options. */
-copyWithZone:(NSZone *)zone {
   return [[[self class] allocWithZone:zone] initWithMarkerFormat:_markerFormat options:_options];
}

-(void)dealloc {
   [_markerFormat release];
   [super dealloc];
}

-(NSString *)markerFormat {
   return _markerFormat;
}

-(NSUInteger)listOptions {
   return _options;
}

-(NSString *)markerForItemNumber:(NSInteger)index {
   NSUnimplementedMethod();
   return nil;
}

/* Archiving (the documentation of NSSecureCoding).
   MINKAR-INTERFACE-UNSOURCED: the keys a list is archived under; the tree
   did not archive lists and no public source gives the reference's keys,
   so each holds its own name. The format is a string; the options are
   the documented ones (NSTextListPrependEnclosingMarker) and no others. */
+(BOOL)supportsSecureCoding {
   return YES;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"%@ can not encodeWithCoder:%@",[self class],[coder class]];
   [coder encodeObject:_markerFormat forKey:@"NSTextListMarkerFormat"];
   [coder encodeInteger:_options forKey:@"NSTextListOptions"];
}

-initWithCoder:(NSCoder *)coder {
   NSString *format;
   NSInteger options;

   if(![coder allowsKeyedCoding]){
    [self release];
    [NSException raise:NSInvalidArgumentException format:@"NSTextList can not initWithCoder:%@",[coder class]];
    return nil;
   }
   format=[coder decodeObjectOfClass:[NSString class] forKey:@"NSTextListMarkerFormat"];
   options=[coder decodeIntegerForKey:@"NSTextListOptions"];
   if(format==nil || (options&~(NSInteger)NSTextListPrependEnclosingMarker)!=0 || NSAppKitDecodingHasFailed(coder)){
    NSAppKitDecodingFailed(coder,@"The text list could not be read");
    [self release];
    return nil;
   }
   return [self initWithMarkerFormat:format options:options];
}

@end
