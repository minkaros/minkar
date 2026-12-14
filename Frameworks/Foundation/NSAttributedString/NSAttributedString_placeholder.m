/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - Christopher Lloyd <cjwl@objc.net>
#import <Foundation/NSString.h>
#import <Foundation/NSCoder.h>

#import "NSAttributedString_placeholder.h"
#import "NSAttributedString_nilAttributes.h"
#import "NSAttributedString_oneAttribute.h"
#import "NSAttributedString_manyAttributes.h"
#import <dispatch/dispatch.h>

/* Minkar: one placeholder, shared and never deallocated, as the reference
   platform's class clusters have: +alloc returns it, an initializer returns
   a new object and leaves it as it is, and retain and release do nothing to
   it. It used to be allocated for each +alloc and deallocated by the
   initializer, so a caller that released what +alloc returned after
   initializing it (Rococoa, Cyberduck's bridge from Java) released freed
   memory. */
@implementation NSAttributedString_placeholder

+(NSAttributedString_placeholder *)sharedPlaceholder {
   static NSAttributedString_placeholder *shared;
   static dispatch_once_t once;
   dispatch_once(&once, ^{
      shared=NSAllocateObject([NSAttributedString_placeholder class],0,NULL);
   });
   return shared;
}

-retain {
   return self;
}

-(oneway void)release {
}

-autorelease {
   return self;
}

-(NSUInteger)retainCount {
   return NSUIntegerMax;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wobjc-missing-super-calls"
-(void)dealloc {
}
#pragma clang diagnostic pop

-initWithString:(NSString *)string {
   return [NSAllocateObject([NSAttributedString_nilAttributes class],0,NULL) initWithString:string];
}

-initWithString:(NSString *)string attributes:(NSDictionary *)attributes {
   return [NSAllocateObject([NSAttributedString_oneAttribute class],0,NULL) initWithString:string attributes:attributes];
}

-initWithAttributedString:(NSAttributedString *)other {
   return [NSAllocateObject([NSAttributedString_manyAttributes class],0,NULL) initWithAttributedString:other];
}

-initWithCoder:(NSCoder *)coder {
	
	// A very basic implementation that handles AttributedString encoding in nib files
	NSString* string = [coder decodeObjectForKey: @"NSString"];
	if ([coder containsValueForKey: @"NSAttributes"]) {
		NSDictionary* attributes = [coder decodeObjectForKey: @"NSAttributes"];
		return [NSAllocateObject([NSAttributedString_oneAttribute class],0,NULL) initWithString:string attributes:attributes];
	}
	return [NSAllocateObject([NSAttributedString_nilAttributes class],0,NULL) initWithString:string];
}

@end
