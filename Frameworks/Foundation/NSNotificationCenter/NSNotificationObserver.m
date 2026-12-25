/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - Christopher Lloyd <cjwl@objc.net>
#import <Foundation/NSNotificationObserver.h>
#import <objc/runtime.h>
#import <objc/message.h>

extern id objc_storeWeakOrNil(id *location,id object);
extern id objc_loadWeakRetained(id *location);
extern void objc_destroyWeak(id *location);

/* Whether the runtime may refer to it weakly (a class may refuse; the
   header does not let it be called). */
static BOOL allowsWeak(id object) {
   SEL ask=sel_registerName("allowsWeakReference");

   return [object respondsToSelector:ask] && ((BOOL (*)(id,SEL))objc_msgSend)(object,ask);
}

@implementation NSNotificationObserver

-initWithObserver:object selector:(SEL)selector {
   /* The observer's address, to find it by when it is removed (from its
      own dealloc too, when a weak reference already reads nil), and a weak
      reference to send to: one that is freed without being removed gets no
      more notifications (documented since 10.11). */
   _observer=object;
   _dangling=!allowsWeak(object);
   if(!_dangling)
    objc_storeWeakOrNil(&_weakObserver,object);
   _selector=selector;
   return self;
}

-(void)dealloc {
   _observer=nil;
   if(!_dangling)
    objc_destroyWeak(&_weakObserver);
   _selector=NULL;
   [super dealloc];
}

-observer { return _observer; }

-(void)postNotification:(NSNotification *)note {
   if(_dangling){
    [_observer performSelector:_selector withObject:note];
    return;
   }
   /* Alive while it handles it. */
   id observer=objc_loadWeakRetained(&_weakObserver);

   [observer performSelector:_selector withObject:note];
   [observer release];
}

-(BOOL)isDead {
   if(_dangling)
    return NO;
   id observer=objc_loadWeakRetained(&_weakObserver);

   [observer release];
   return observer==nil;
}

@end
