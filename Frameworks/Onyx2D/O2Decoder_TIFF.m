/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Onyx2D/O2Decoder_TIFF.h>
#import "O2TIFFImageDirectory.h"
#import <Foundation/NSIndexSet.h>

@implementation O2Decoder_TIFF

-(BOOL)tracingEnabled {
   return [[NSUserDefaults standardUserDefaults] boolForKey:@"NSTIFFTracingEnabled"];
}

-(unsigned)currentOffset {
   return _position;
}

static void seekToOffset(O2Decoder_TIFF *self,unsigned offset) {
   if(offset>=self->_length)
    [NSException raise:NSInvalidArgumentException format:@"Attempt to seek past end of TIFF, length=%d,offset=%d",self->_length,offset];

   self->_position=offset;
}

-(void)seekToOffset:(unsigned)offset {
   seekToOffset(self,offset);
}

static unsigned currentThenSeekToOffset(O2Decoder_TIFF *self,unsigned offset) {
   unsigned result=self->_position;

   seekToOffset(self,offset);

   return result;
}

static uint8_t nextUnsigned8(O2Decoder_TIFF *self) {
   if(self->_position<self->_length)
    return self->_bytes[self->_position++];

   [NSException raise:NSInvalidArgumentException format:@"Attempt to read past end of TIFF, length=%d",self->_length];
   return 0;
}

-(unsigned char)nextUnsigned8 {
   return nextUnsigned8(self);
}

static unsigned nextUnsigned16(O2Decoder_TIFF *self) {
   unsigned result;
   unsigned byte0=nextUnsigned8(self);
   unsigned byte1=nextUnsigned8(self);

   if(self->_bigEndian){
    result=byte0;
    result<<=8;
    result|=byte1;
   }
   else {
    result=byte1;
    result<<=8;
    result|=byte0;
   }

   return result;
}

unsigned O2DecoderNextUnsigned16_TIFF(O2Decoder_TIFF *self) {
   return nextUnsigned16(self);
}

static unsigned nextUnsigned32(O2Decoder_TIFF *self) {
   unsigned result;
   unsigned byte0=nextUnsigned8(self);
   unsigned byte1=nextUnsigned8(self);
   unsigned byte2=nextUnsigned8(self);
   unsigned byte3=nextUnsigned8(self);

   if(self->_bigEndian){
    result=byte0;
    result<<=8;
    result|=byte1;
    result<<=8;
    result|=byte2;
    result<<=8;
    result|=byte3;
   }
   else {
    result=byte3;
    result<<=8;
    result|=byte2;
    result<<=8;
    result|=byte1;
    result<<=8;
    result|=byte0;
   }

   return result;
}

-(unsigned)nextUnsigned32 {
   return nextUnsigned32(self);
}

static unsigned nextUnsigned32AtOffset(O2Decoder_TIFF *self,unsigned *offset) {
   unsigned result;
   unsigned save=currentThenSeekToOffset(self,*offset);

   result=nextUnsigned32(self);

   *offset=currentThenSeekToOffset(self,save);

   return result;
}

-(unsigned)expectUnsigned16 {
   unsigned result=0;
   unsigned type=nextUnsigned16(self);
   unsigned numberOfValues=nextUnsigned32(self);

   if(numberOfValues!=1){
    NSLog(@"TIFF parse error, expecting 1 value, got %d,type=%d",numberOfValues,type);
    return 0;
   }

   if(type==NSTIFFTypeSHORT)
    result=nextUnsigned16(self);
   else
    NSLog(@"TIFF parse error, expecting unsigned16 got %d",type);

   return result;
}

-(unsigned)expectUnsigned32 {
   unsigned result=0;
   unsigned type=nextUnsigned16(self);
   unsigned numberOfValues=nextUnsigned32(self);

   if(numberOfValues!=1){
    NSLog(@"TIFF parse error, expecting 1 value, got %d,type=%d",numberOfValues,type);
    return 0;
   }

   if(type==NSTIFFTypeLONG)
    result=nextUnsigned32(self);
   else
    NSLog(@"TIFF parse error, expecting unsigned16 or unsinged32, got %d",type);

   return result;
}

-(double)expectRational {
   unsigned type=nextUnsigned16(self);
   unsigned numberOfValues=nextUnsigned32(self);
   unsigned offset=nextUnsigned32(self);
   double numerator,denominator;

   if(type!=NSTIFFTypeRATIONAL){
    NSLog(@"TIFF parse error, expecting rational, got %d",type);
    return 0;
   }

   if(numberOfValues!=1){
    NSLog(@"TIFF parse error, expecting 1 value, got %d,type=%d",numberOfValues,type);
    return 0;
   }

   numerator=nextUnsigned32AtOffset(self,&offset);
   denominator=nextUnsigned32AtOffset(self,&offset);

   return numerator/denominator;
}

/* Minkar: the values all the arrays of one file's directories may hold,
   while its header is parsed (Minkar's own limit): eight times the file's
   length in bytes, and 64 Ki more. The directories of a correct file
   rarely share their arrays, so they hold no more values than the file has
   bytes. Pages that share one array still read: an array of LONGs that
   fills the whole file may be named by up to 32 pages. Without a limit,
   a file of about 1.2 MB, tens of thousands of directories all naming the
   same 1 MB array, had hundreds of GB reserved, 4 bytes for each value
   each time. */
static _Thread_local uint64_t *valueBudget;

/* Where the count values of size bytes each of the entry being read are,
   checked against the file, before anything is reserved for them. Values
   that fit in the entry's four-byte value field are in it (TIFF 6.0,
   section 2, "Value Offset"); the field is consumed either way. */
static unsigned offsetOfValues(O2Decoder_TIFF *self,unsigned count,unsigned size) {
   uint64_t total=(uint64_t)count*size;
   unsigned offset;

   /* As before: one or two 8- or 16-bit values, or one 32-bit value. */
   if(total<=4 && !(size==1 && count>2)){
    offset=self->_position;
    if(offset>self->_length || self->_length-offset<4)
     [NSException raise:NSInvalidArgumentException format:@"A TIFF entry is cut short at %u, length=%u",offset,self->_length];
    self->_position+=4;
   }
   else {
    offset=nextUnsigned32(self);
    if(offset>self->_length || total>self->_length-offset)
     [NSException raise:NSInvalidArgumentException format:@"A TIFF entry has %u values at %u, in %u bytes",count,offset,self->_length];
   }
   if(valueBudget!=NULL){
    if(count>*valueBudget)
     [NSException raise:NSInvalidArgumentException format:@"The TIFF's directories hold more values than it has room for"];
    *valueBudget-=count;
   }
   return offset;
}

/* Values whose place was checked by offsetOfValues. */
static unsigned unsigned16At(O2Decoder_TIFF *self,unsigned offset) {
   const uint8_t *bytes=self->_bytes+offset;

   return self->_bigEndian?((unsigned)bytes[0]<<8)|bytes[1]:((unsigned)bytes[1]<<8)|bytes[0];
}

static unsigned unsigned32At(O2Decoder_TIFF *self,unsigned offset) {
   const uint8_t *bytes=self->_bytes+offset;

   if(self->_bigEndian)
    return ((unsigned)bytes[0]<<24)|((unsigned)bytes[1]<<16)|((unsigned)bytes[2]<<8)|bytes[3];
   return ((unsigned)bytes[3]<<24)|((unsigned)bytes[2]<<16)|((unsigned)bytes[1]<<8)|bytes[0];
}

/* Nothing is reserved until the values are known to be in the file, and
   nothing after the reservation raises: an array is never lost. */
-(void)_decodeArrayOfUnsigned8:(unsigned char **)valuesp count:(unsigned *)countp {
   unsigned       i,numberOfValues=nextUnsigned32(self);
   unsigned       offset=offsetOfValues(self,numberOfValues,1);
   unsigned char *values=NSZoneMalloc([self zone],numberOfValues>0?numberOfValues:1);

   for(i=0;i<numberOfValues;i++)
    values[i]=self->_bytes[offset+i];

   *countp=numberOfValues;
   *valuesp=values; 
}

static void _decodeArrayOfUnsigned16(O2Decoder_TIFF *self,unsigned **valuesp,unsigned *countp) {
   unsigned  i,numberOfValues=nextUnsigned32(self);
   unsigned  offset=offsetOfValues(self,numberOfValues,2);
   unsigned *values=NSZoneMalloc([self zone],(numberOfValues>0?numberOfValues:1)*sizeof(unsigned));

   for(i=0;i<numberOfValues;i++)
    values[i]=unsigned16At(self,offset+i*2);

   *countp=numberOfValues;
   *valuesp=values; 
}

static void _decodeArrayOfUnsigned32(O2Decoder_TIFF *self,unsigned **valuesp,unsigned *countp) {
   unsigned  i,numberOfValues=nextUnsigned32(self);
   unsigned  offset=offsetOfValues(self,numberOfValues,4);
   unsigned *values=NSZoneMalloc([self zone],(numberOfValues>0?numberOfValues:1)*sizeof(unsigned));

   for(i=0;i<numberOfValues;i++)
    values[i]=unsigned32At(self,offset+i*4);

   *countp=numberOfValues;
   *valuesp=values; 
}

-(NSString *)expectASCII {
   unsigned       type=nextUnsigned16(self);
   unsigned       count;
   unsigned char *ascii;
   NSString      *result;

   if(type!=NSTIFFTypeASCII){
    NSLog(@"TIFF parse error, expecting ASCII, got %d",type);
    return nil;
   }

   [self _decodeArrayOfUnsigned8:&ascii count:&count];

   if(count==0){
    NSZoneFree([self zone],ascii);
    NSLog(@"TIFF parse error, ASCII count = 0");
    return nil;
   }

   /* Minkar: the bytes were not freed. */
   result=[[[NSString alloc] initWithBytes:ascii length:count-1 encoding:NSISOLatin1StringEncoding] autorelease];
   NSZoneFree([self zone],ascii);
   return result;
}

-(unsigned)expectUnsigned16OrUnsigned32 {
   unsigned result=0;
   unsigned type=nextUnsigned16(self);
   unsigned numberOfValues=nextUnsigned32(self);

   if(numberOfValues!=1)
    NSLog(@"TIFF parse error, expecting 1 value, got %d,type=%d",numberOfValues,type);

   if(type==NSTIFFTypeSHORT)
    result=nextUnsigned16(self);
   else if(type==NSTIFFTypeLONG)
    result=nextUnsigned32(self);
   else
    NSLog(@"TIFF parse error, expecting unsigned16 or unsigned32, got %d",type);

   return result;
}

-(void)expectArrayOfUnsigned8:(unsigned char **)valuesp count:(unsigned *)countp {
   unsigned type=nextUnsigned16(self);

   if(type!=NSTIFFTypeBYTE){
    NSLog(@"TIFF parse error, expecting unsigned8");
    return;
   }

   [self _decodeArrayOfUnsigned8:valuesp count:countp];
}

-(void)expectArrayOfUnsigned16:(unsigned **)valuesp count:(unsigned *)countp {
   unsigned type=nextUnsigned16(self);

   if(type!=NSTIFFTypeSHORT){
    NSLog(@"TIFF parse error, expecting unsigned16");
    return;
   }

   _decodeArrayOfUnsigned16(self,valuesp,countp);
}

-(void)expectArrayOfUnsigned16OrUnsigned32:(unsigned **)valuesp count:(unsigned *)countp {
   unsigned type=nextUnsigned16(self);

   if(type==NSTIFFTypeSHORT)
    _decodeArrayOfUnsigned16(self,valuesp,countp);
   else if(type==NSTIFFTypeLONG)
    _decodeArrayOfUnsigned32(self,valuesp,countp);
   else
    NSLog(@"TIFF parse error, expecting unsigned16");
}

/* Minkar: a directory is read only when all its entries and its next
   offset are in the file and it shares no byte with one read before
   (TIFF 6.0, section 2: each directory is its own; one that comes back is a
   cycle). So every entry of the file is read once at most: directories
   that pointed back, or into each other, were read again and again, up to
   length / 6 of them, each with all its entries. */
static unsigned parseDirectoryAtOffset(O2Decoder_TIFF *self,unsigned offset,NSMutableIndexSet *directoryBytes) {
   O2TIFFImageDirectory *imageFileDirectory;
   unsigned              numberOfEntries;
   uint64_t              size;

   seekToOffset(self,offset);
   numberOfEntries=nextUnsigned16(self);
   size=2+(uint64_t)numberOfEntries*12+4;
   if(size>self->_length-offset)
    [NSException raise:NSInvalidArgumentException format:@"A TIFF directory at %u has %u entries, in %u bytes",offset,numberOfEntries,self->_length];
   if([directoryBytes intersectsIndexesInRange:NSMakeRange(offset,(NSUInteger)size)])
    [NSException raise:NSInvalidArgumentException format:@"The TIFF directory at %u overlaps one read before",offset];
   [directoryBytes addIndexesInRange:NSMakeRange(offset,(NSUInteger)size)];
   seekToOffset(self,offset);

   /* Owned by the pool before it is read, so one that raises is not lost. */
   imageFileDirectory=[[O2TIFFImageDirectory alloc] autorelease];
   imageFileDirectory=[imageFileDirectory initWithTIFFReader:self];

   [self->_directory addObject:imageFileDirectory];

   seekToOffset(self,offset+2+numberOfEntries*12);
   return nextUnsigned32(self);
}

-(unsigned)parseImageFileDirectoryAtOffset:(unsigned)offset {
   return parseDirectoryAtOffset(self,offset,[NSMutableIndexSet indexSet]);
}

-(BOOL)parseImageFileHeader {
   BOOL      result=YES;
   uint64_t  budget=(uint64_t)_length*8+65536;

   valueBudget=&budget;
   NS_DURING
    unsigned char byte0=nextUnsigned8(self);
    unsigned char byte1=nextUnsigned8(self);
    unsigned      fortyTwo;
    unsigned      nextEntryOffset;
    NSMutableIndexSet *directoryBytes=[NSMutableIndexSet indexSet];

    if(byte0=='I' && byte1=='I')
     _bigEndian=NO;
    else if(byte0=='M' && byte1=='M')
     _bigEndian=YES;
    else {
     NSLog(@"Unknown endian markers %02X %02X",byte0,byte1);
     result=NO;
    }

    if(result){
     fortyTwo=nextUnsigned16(self);
     nextEntryOffset=nextUnsigned32(self);

     if(fortyTwo!=42){
      NSLog(@"FortyTwo does not equal 42, got %d",fortyTwo);
      result=NO;
     }
     else {
      /* The header itself is no directory. */
      [directoryBytes addIndexesInRange:NSMakeRange(0,8)];
      while((nextEntryOffset=parseDirectoryAtOffset(self,nextEntryOffset,directoryBytes))!=0)
       ;
     }
    }
   NS_HANDLER
    result=NO;
   NS_ENDHANDLER
   valueBudget=NULL;

   return result;
}

-initWithData:(NSData *)data {
   _data=[data copy];
   _bytes=[_data bytes];
   _length=[_data length];
   _position=0;

   _directory=[NSMutableArray new];

   if(![self parseImageFileHeader]){
    [self dealloc];
    return nil;
   }
   return self;
}

-initWithContentsOfFile:(NSString *)path {
   NSData *data=[NSData dataWithContentsOfFile:path];
   
   if(data==nil){
    [self dealloc];
    return nil;
   }
   
   return [self initWithData:data];
}

-(void)dealloc {
   [_data release];
   [_directory release];
   [super dealloc];
}

-(NSData *)data {
   return _data;
}

-(NSArray *)imageFileDirectory {
   return _directory;
}

@end
