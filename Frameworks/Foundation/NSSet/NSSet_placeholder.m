/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSSet_placeholder.h>
#import <Foundation/NSSet_concrete.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSRaise.h>
#import "../NSScratchMemory.h"

@implementation NSSet_placeholder


- init
{
    [self dealloc];
    return (NSSet_placeholder *)NSSet_concreteNew(NULL, NULL, 0);
}


static inline id setWithArrayObjects(NSSet_placeholder *self, NSArray *array, id *objects, NSUInteger count)
{
    [array getObjects:objects];

    [self dealloc];

    return (NSSet_placeholder *)NSSet_concreteNew(NULL, objects, count);
}

/* Minkar: the array's objects go through a small fixed buffer, or the
   heap when they are more; they were a stack array as long as the array,
   which runs past a thread's stack for a large one. */
- initWithArray:(NSArray *)array
{
    NSUInteger count = [array count];
    id stackObjects[NSScratchSmallCount];
    id *objects = NSScratchAllocate(stackObjects, sizeof(stackObjects), count, sizeof(id));
    id result;

    if (objects == stackObjects) {
        return setWithArrayObjects(self, array, objects, count);
    }
    if (objects == NULL) {
        [self dealloc];
        NSScratchRaiseNoMemory(count);
    }
    @try {
        result = setWithArrayObjects(self, array, objects, count);
    }
    @finally {
        free(objects);
    }
    return result;
}


- initWithObjects:(id *)objects count:(NSUInteger)count
{
    [self dealloc];
    return (NSSet_placeholder *)NSSet_concreteNew(NULL, objects, count);
}


- initWithObjects:(id)object,...
{
    va_list arguments;
    NSUInteger i, count;
    id *objects;

    if (object == nil) {
        return [self init];
    }

    va_start(arguments, object);
    count = 1;
    while (va_arg(arguments, id) != nil) {
        count++;
    }
    va_end(arguments);

    objects = __builtin_alloca(sizeof(id) * count);

    va_start(arguments, object);
    objects[0] = object;
    for (i = 1; i < count; i++) {
        objects[i] = va_arg(arguments, id);
    }
    va_end(arguments);

    [self dealloc];

    return (NSSet_placeholder *)NSSet_concreteNew(NULL, objects, count);
}


@end
