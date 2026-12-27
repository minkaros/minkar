/* Copyright (c) 2007 Michael Ash
   Modifications Copyright (c) 2026 The Minkar contributors
   Copyright (c) 2007 Jens Ayton (uid decoding)

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import "NSPropertyListReader_binary1.h"
#import "NSPropertyListNesting.h"
#import <Foundation/NSData.h>
#import <Foundation/NSException.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSNumber.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSString.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSAutoreleasePool.h>
#import <Foundation/CFUID.h>
#include <string.h>
#include <stdlib.h>

@implementation NSPropertyListReader_binary1

/* Minkar: every offset, size, count and reference the data gives is
   checked before it is used; data that is cut short, a reference out of
   range, a container that holds itself, or a size that does not fit
   give nil, never a read outside the data. Each object is read once
   (an object several containers share is not read again), and nesting
   is bounded. The format: an 8-byte header ("bplist00"), the objects,
   the offset table and a 32-byte trailer (6 unused bytes, the size of
   an offset, the size of a reference, the number of objects, the top
   object and the offset table's offset), as the tree's writer
   (NSPropertyListWriter_binary1.m) writes it. */

#define MAGIC "bplist"
#define FORMAT "00"
#define HEADER_SIZE 8
#define TRAILER_SIZE 32
/* Minkar's own limit: the stack each level of nesting may need, beyond
   NSPropertyListStackReserve, for reading it (readObject recurses) and
   releasing it. Measured from the deepest nesting read on threads of
   512 KiB and 4 MiB: 80 bytes a level for arrays (and for arrays and
   dictionaries in turn), 112 for dictionaries; twice the most. A fixed 512 levels refused lists read before. As the check is
   made inside the recursion, the levels already read are counted twice:
   on the safe side. See NSPropertyListNesting.h. */
#define NSPropertyListBinaryStackPerLevel 224

typedef struct {
   const uint8_t *bytes;
   uint64_t       length;
   uint8_t        offsetSize;
   uint8_t        refSize;
   uint64_t       count;
   uint64_t       tableOffset;
   id            *objects;   /* each object read so far, retained */
   uint8_t       *reading;   /* the objects being read, to find cycles */
   unsigned       depth;
} Reader;

+propertyListFromData:(NSData *)data {
  NSPropertyListReader_binary1 *reader=[[self alloc] initWithData:data];

  if(reader==nil)
   return nil;

  id result=[reader read];

  [reader release];

  return result;
}

-initWithData: (NSData *)data {
   size_t magiclen = strlen( MAGIC FORMAT );

   if([data length] < HEADER_SIZE + TRAILER_SIZE + 1 || memcmp([data bytes], MAGIC FORMAT, magiclen) != 0){
    [self release];
    return nil;
   }

   _data = [data copy];
   _length=[_data length];
   _bytes=[_data bytes];

   return self;
}

-(void)dealloc {
   [_data release];
   [super dealloc];
}

/* A big-endian unsigned integer of 1 to 8 bytes at offset, if it is within the data. */
static BOOL readUInt(Reader *r, uint64_t offset, unsigned size, uint64_t *value) {
   uint64_t result = 0;
   unsigned i;

   if (size < 1 || size > 8 || offset > r->length || size > r->length - offset)
      return NO;
   for (i = 0; i < size; i++)
      result = (result << 8) | r->bytes[offset + i];
   *value = result;
   return YES;
}

/* Where object number index starts: between the header and the offset table. */
static BOOL objectOffset(Reader *r, uint64_t index, uint64_t *offset) {
   if (index >= r->count)
      return NO;
   if (!readUInt(r, r->tableOffset + index * r->offsetSize, r->offsetSize, offset))
      return NO;
   return *offset >= HEADER_SIZE && *offset < r->tableOffset;
}

static id readObject(Reader *r, uint64_t index);

/* The length of a string, data, array, dictionary: in the marker's low
   nibble, or 0xF and an integer object after the marker. */
static BOOL readLength(Reader *r, uint8_t nibble, uint64_t *offset, uint64_t *length) {
   uint8_t marker;
   unsigned size;

   if (nibble != 0xF) {
      *length = nibble;
      return YES;
   }
   if (*offset >= r->tableOffset)
      return NO;
   marker = r->bytes[*offset];
   if ((marker >> 4) != 0x1 || (marker & 0x0F) > 3)
      return NO;
   size = 1u << (marker & 0x0F);
   if (!readUInt(r, *offset + 1, size, length))
      return NO;
   *offset += 1 + size;
   return YES;
}

/* Whether count items of size bytes fit from offset up to the offset table. */
static BOOL fits(Reader *r, uint64_t offset, uint64_t count, uint64_t size) {
   if (offset > r->tableOffset)
      return NO;
   if (size != 0 && count > (r->tableOffset - offset) / size)
      return NO;
   return YES;
}

/* The objects an array or dictionary refers to, retained, or NO. */
static BOOL readReferences(Reader *r, uint64_t offset, uint64_t count, id *objects) {
   uint64_t i;

   for (i = 0; i < count; i++) {
      uint64_t index;

      if (!readUInt(r, offset + i * r->refSize, r->refSize, &index) || (objects[i] = readObject(r, index)) == nil) {
         while (i > 0)
            [objects[--i] release];
         return NO;
      }
   }
   return YES;
}

/* Object number index, retained, or nil. */
static id readContents(Reader *r, uint64_t index) {
   uint64_t offset, length = 0;
   uint8_t marker, high, low;

   if (!objectOffset(r, index, &offset))
      return nil;
   marker = r->bytes[offset++];
   high = marker >> 4;
   low = marker & 0x0F;

   switch (high) {
   case 0x0:
      if (marker == 0x00)
         return [[NSNull null] retain];
      if (marker == 0x08)
         return [(id)kCFBooleanFalse retain];
      if (marker == 0x09)
         return [(id)kCFBooleanTrue retain];
      return nil;

   case 0x1: {
      uint64_t value, highHalf;

      /* Minkar: a 16-byte integer is how values above INT64_MAX are
         written (the high half zero); they read back as -1 and the like. */
      if (low == 4) {
         if (!readUInt(r, offset, 8, &highHalf) || !readUInt(r, offset + 8, 8, &value) || offset + 16 > r->tableOffset)
            return nil;
         if (highHalf == 0)
            return [[NSNumber alloc] initWithUnsignedLongLong:value];
         return [[NSNumber alloc] initWithLongLong:(long long)value];
      }
      if (low > 3 || !readUInt(r, offset, 1u << low, &value) || offset + (1u << low) > r->tableOffset)
         return nil;
      return [[NSNumber alloc] initWithLongLong:(long long)value];
   }

   case 0x2: {
      uint64_t value;

      if (low == 2 && readUInt(r, offset, 4, &value) && offset + 4 <= r->tableOffset) {
         uint32_t value32 = (uint32_t)value;
         float f;

         memcpy(&f, &value32, sizeof(f));
         return [[NSNumber alloc] initWithFloat:f];
      }
      if (low == 3 && readUInt(r, offset, 8, &value) && offset + 8 <= r->tableOffset) {
         double d;

         memcpy(&d, &value, sizeof(d));
         return [[NSNumber alloc] initWithDouble:d];
      }
      return nil;
   }

   case 0x3: {
      uint64_t value;
      double d;

      if (marker != 0x33 || !readUInt(r, offset, 8, &value) || offset + 8 > r->tableOffset)
         return nil;
      memcpy(&d, &value, sizeof(d));
      return [[NSDate alloc] initWithTimeIntervalSinceReferenceDate:d];
   }

   case 0x4:
      if (!readLength(r, low, &offset, &length) || !fits(r, offset, length, 1))
         return nil;
      return [[NSData alloc] initWithBytes:r->bytes + offset length:(NSUInteger)length];

   case 0x5:
      if (!readLength(r, low, &offset, &length) || !fits(r, offset, length, 1))
         return nil;
      return [[NSString alloc] initWithBytes:r->bytes + offset length:(NSUInteger)length encoding:NSASCIIStringEncoding];

   case 0x6:
      if (!readLength(r, low, &offset, &length) || !fits(r, offset, length, 2))
         return nil;
      return [[NSString alloc] initWithBytes:r->bytes + offset length:(NSUInteger)(length * 2) encoding:NSUTF16BigEndianStringEncoding];

   case 0x8: {
      /* Minkar: a UID's marker 0x8n is followed by n + 1 bytes (not
         1 << n, as an integer's): read as an integer, a UID of 4 bytes
         (over 65535 objects in a keyed archive) took 8. */
      uint64_t value;

      if (!readUInt(r, offset, low + 1u, &value) || offset + low + 1 > r->tableOffset)
         return nil;
      return [[CFUID alloc] initWithUnsignedLongLong:value];
   }

   case 0xA: {
      id *objects;
      id  result;
      uint64_t i;

      if (!readLength(r, low, &offset, &length) || !fits(r, offset, length, r->refSize))
         return nil;
      if ((objects = malloc((size_t)(length ? length : 1) * sizeof(id))) == NULL)
         return nil;
      if (!readReferences(r, offset, length, objects)) {
         free(objects);
         return nil;
      }
      result = [[NSArray alloc] initWithObjects:objects count:(NSUInteger)length];
      for (i = 0; i < length; i++)
         [objects[i] release];
      free(objects);
      return result;
   }

   case 0xD: {
      id *keys, *objects;
      id  result = nil;
      uint64_t i;

      if (!readLength(r, low, &offset, &length) || length > UINT64_MAX / 2 || !fits(r, offset, length * 2, r->refSize))
         return nil;
      keys = malloc((size_t)(length ? length : 1) * sizeof(id));
      objects = malloc((size_t)(length ? length : 1) * sizeof(id));
      if (keys != NULL && objects != NULL) {
         if (readReferences(r, offset, length, keys)) {
            if (readReferences(r, offset + length * r->refSize, length, objects)) {
               BOOL stringKeys = YES;

               for (i = 0; i < length; i++)
                  if (![keys[i] isKindOfClass:[NSString class]])
                     stringKeys = NO;
               if (stringKeys)
                  result = [[NSDictionary alloc] initWithObjects:objects forKeys:keys count:(NSUInteger)length];
               for (i = 0; i < length; i++)
                  [objects[i] release];
            }
            for (i = 0; i < length; i++)
               [keys[i] release];
         }
      }
      free(keys);
      free(objects);
      return result;
   }
   }
   return nil;
}

static id readObject(Reader *r, uint64_t index) {
   id result;

   if (index >= r->count || r->reading[index] || !NSPropertyListNestingFits(r->depth + 1, NSPropertyListBinaryStackPerLevel))
      return nil;
   if (r->objects[index] != nil)
      return [r->objects[index] retain];
   r->reading[index] = 1;
   r->depth++;
   result = readContents(r, index);
   r->depth--;
   r->reading[index] = 0;
   if (result != nil)
      r->objects[index] = [result retain];
   return result;
}

- (void)_readHeader {
   uint64_t trailer = _length - TRAILER_SIZE + 6, value = 0;
   Reader   r;

   memset(&r, 0, sizeof(r));
   r.bytes = _bytes;
   r.length = _length;

   readUInt(&r, trailer, 1, &value);
   _trailerOffsetIntSize = (uint8_t)value;
   readUInt(&r, trailer + 1, 1, &value);
   _trailerOffsetRefSize = (uint8_t)value;
   readUInt(&r, trailer + 2, 8, &_trailerNumObjects);
   readUInt(&r, trailer + 10, 8, &_trailerTopObject);
   readUInt(&r, trailer + 18, 8, &_trailerOffsetTableOffset);
}

- (id)read {
   Reader   r;

   memset(&r, 0, sizeof(r));
   r.bytes = _bytes;
   r.length = _length;
   uint64_t tableEnd = _length - TRAILER_SIZE, i;
   id       result = nil;

   [self _readHeader];
   r.offsetSize = _trailerOffsetIntSize;
   r.refSize = _trailerOffsetRefSize;
   r.count = _trailerNumObjects;
   r.tableOffset = _trailerOffsetTableOffset;

   /* The trailer must describe this data: sizes of 1 to 8 bytes, an
      offset table that ends where the trailer starts, a top object
      among the objects, references that can name every object. */
   if (r.offsetSize < 1 || r.offsetSize > 8 || r.refSize < 1 || r.refSize > 8)
      return nil;
   if (r.count == 0 || _trailerTopObject >= r.count)
      return nil;
   if (r.tableOffset <= HEADER_SIZE || r.tableOffset > tableEnd || r.count > (tableEnd - r.tableOffset) / r.offsetSize)
      return nil;
   if (r.refSize < 8 && r.count - 1 >= ((uint64_t)1 << (8 * r.refSize)))
      return nil;

   r.objects = calloc((size_t)r.count, sizeof(id));
   r.reading = calloc((size_t)r.count, 1);
   if (r.objects != NULL && r.reading != NULL)
      result = readObject(&r, _trailerTopObject);
   if (r.objects != NULL)
      for (i = 0; i < r.count; i++)
         [r.objects[i] release];
   free(r.objects);
   free(r.reading);

   return [result autorelease];
}

@end
