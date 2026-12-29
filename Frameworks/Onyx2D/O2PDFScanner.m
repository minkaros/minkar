/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Onyx2D/O2PDFScanner.h>
#import <Foundation/NSAutoreleasePool.h>
#import <Onyx2D/O2PDFxrefEntry.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSValue.h>
#import <Onyx2D/O2PDFOperatorTable.h>
#import <Onyx2D/O2PDFContentStream.h>
#import <Onyx2D/O2PDFStream.h>
#import <Onyx2D/O2PDFArray.h>
#import <Onyx2D/O2PDFDictionary.h>
#import <Onyx2D/O2PDFObject_Boolean.h>
#import <Onyx2D/O2PDFObject_Integer.h>
#import <Onyx2D/O2PDFObject_Real.h>
#import <Onyx2D/O2PDFObject_Name.h>
#import <Onyx2D/O2PDFObject_const.h>
#import <Onyx2D/O2PDFObject_const.h>
#import <Onyx2D/O2PDFObject_identifier.h>
#import <Onyx2D/O2PDFObject_R.h>
#import <Onyx2D/O2PDFString.h>
#import <Onyx2D/O2PDFxrefEntry.h>
#import <Onyx2D/O2PDFxref.h>
#import <Foundation/NSException.h>
#import <Foundation/NSString.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>

#import <stddef.h>

static BOOL O2PDFScannerDumpStream=NO;

#define LF 10
#define FF 12
#define CR 13

typedef struct {
   unsigned       capacity;
   unsigned       length;
   uint8_t   *bytes;
} O2PDFByteBuffer;

static inline O2PDFByteBuffer *O2PDFByteBufferCreate(){
   O2PDFByteBuffer *result=NSZoneMalloc(NULL,sizeof(O2PDFByteBuffer));
   
   result->capacity=0;
   result->length=0;
   result->bytes=NULL;
   
   return result;
}

static inline void O2PDFByteBufferFree(O2PDFByteBuffer *buffer){
   if(buffer->bytes!=NULL)
    NSZoneFree(NULL,buffer->bytes);
   NSZoneFree(NULL,buffer);
}

static inline void O2PDFByteBufferReset(O2PDFByteBuffer *buffer){
   buffer->length=0;
}

static inline void O2PDFByteBufferAppend(O2PDFByteBuffer *buffer,unsigned char c){
   if(buffer->length>=buffer->capacity){
    if(buffer->capacity==0){
     buffer->capacity=128;
     buffer->bytes=NSZoneMalloc(NULL,buffer->capacity);
    }
    else {
     buffer->capacity*=2;
     buffer->bytes=NSZoneRealloc(NULL,buffer->bytes,buffer->capacity);
    }
   }
   buffer->bytes[buffer->length++]=c;
}

static inline unsigned char O2PDFByteBufferDecodeNibble(unsigned char nibble){
   if(nibble>='a' && nibble<='f')
    return (nibble-'a')+10;
   else if(nibble>='A' && nibble<='F')
    return (nibble-'A')+10;
   else if(nibble>='0' && nibble<='9')
    return nibble-'0';

   return 0xFF;
}

static inline BOOL O2PDFByteBufferAppendHighNibble(O2PDFByteBuffer *buffer,unsigned char nibble){
   if((nibble=O2PDFByteBufferDecodeNibble(nibble))==0xFF)
    return NO;
    
   nibble<<=4;
   O2PDFByteBufferAppend(buffer,nibble);
   return YES;
}

static inline BOOL O2PDFByteBufferAppendLowNibble(O2PDFByteBuffer *buffer,unsigned char nibble){
   if((nibble=O2PDFByteBufferDecodeNibble(nibble))==0xFF)
    return NO;
    
   buffer->bytes[buffer->length-1]|=nibble;

   return YES;
}

static inline BOOL O2PDFByteBufferAppendOctal(O2PDFByteBuffer *buffer,uint8_t octal){
   octal-='0';
   O2PDFByteBufferAppend(buffer,octal);

   return YES;
}

static inline BOOL O2PDFByteBufferAddOctal(O2PDFByteBuffer *buffer,uint8_t octal){
   octal-='0';
   buffer->bytes[buffer->length-1]*=8;
   buffer->bytes[buffer->length-1]|=octal;

   return YES;
}

static void debugTracev(const char *bytes,unsigned length,O2PDFInteger position,NSString *format,va_list arguments) {
   /* Minkar: at most the 80 bytes there are from the position (a
      position past the end read past the data). */
   O2PDFInteger at=(position>=0 && position<=length)?position:length;
   NSString *dump=[[[NSString alloc] initWithBytes:bytes+at length:MIN(80,(length-at)) encoding:NSISOLatin1StringEncoding] autorelease];
   
   NSLogv(format,arguments);
   NSLog(@"position=%d,dump=[%@]",position,dump);
}

static void debugTrace(const char *bytes,unsigned length,O2PDFInteger position,NSString *format,...) {
   va_list arguments;

   va_start(arguments,format);
   return;
   debugTracev(bytes,length,position,format,arguments);
}

static BOOL debugError(const char *bytes,unsigned length,O2PDFInteger position,NSString *format,...) {
   va_list arguments;

   va_start(arguments,format);
   debugTracev(bytes,length,position,format,arguments);
   va_end(arguments);
   /* Minkar: an error of the file's syntax is NO, which every caller
      passes on: it raised an exception, which nothing catches, so any
      file with one ended the app. */
   return NO;
}

BOOL O2PDFScanBackwardsToEOF(const char *bytes,unsigned length,O2PDFInteger position,O2PDFInteger *lastPosition) {
   enum {
    STATE_F,
    STATE_O,
    STATE_E,
    STATE_PERCENT,
    STATE_PERCENT_PERCENT,
   } state=STATE_F;
   
   while(--position>=0){
    char c=bytes[position];
    
    *lastPosition=position;
    
    switch(state){
    
     case STATE_F:
      if(c=='F')
       state=STATE_O;
      else if(c>=' ')
       return NO;
      break;

     case STATE_O:
      if(c=='O')
       state=STATE_E;
      else
       return NO;
      break;

     case STATE_E:
      if(c=='E')
       state=STATE_PERCENT;
      else
       return NO;
      break;

     case STATE_PERCENT:
      if(c=='%')
       state=STATE_PERCENT_PERCENT;
      else
       return NO;
      break;

     case STATE_PERCENT_PERCENT:
      if(c=='%')
       return YES;
      else
       return NO;
      break;
    }
    
   }
   return NO;
}

BOOL O2PDFScanBackwardsByLines(const char *bytes,unsigned length,O2PDFInteger position,O2PDFInteger *lastPosition,int delta) {
   enum {
    STATE_LF_OR_CR,
    STATE_CR_OR_LINE,
    STATE_LINE
   } state=STATE_LF_OR_CR;

   debugTrace(bytes,length,position,@"O2PDFScanBackwardsByLines %d",delta);
   
   while(--position>=0){
    char c=bytes[position];

    switch(state){

     case STATE_LF_OR_CR:
      if(c==LF)
       state=STATE_CR_OR_LINE;
      else
       state=STATE_LINE;
      break;
     
     case STATE_CR_OR_LINE:
      if(c==CR){
       state=STATE_LINE;
       break;
      }
      // fallthru
     case STATE_LINE:
      if(c==CR || c==LF){
       delta--;
       if(delta<=0){
        *lastPosition=position+1;
        return YES;
       }
       state=(c==CR)?STATE_LINE:STATE_CR_OR_LINE;
      }
      break;
    }

   }

   return NO;
}

#if 0
-(BOOL)scanData:(NSData *)data position:(O2PDFInteger)position lastPosition:(O2PDFInteger *)lastPosition linesForward:(int)delta {
   const char *bytes=[data bytes];
   unsigned    length=[bytes length];
   enum {
    STATE_LINE,
    STATE_CR
   } state=STATE_LINE;

   for(;position<length;position++){
    char c=byteAtOffset(bytes,position);
    switch(state){

     case STATE_LINE:
      if(c==CR)
       state=STATE_CR;
      else if(c==LF){
       *lastPosition=position++;
       return YES;
      }
      break;

     case STATE_CR:
      if(c==LF)
       *lastPosition=position++;
      return YES;
    }
   }
   return NO;
}
#endif

BOOL O2PDFScanVersion(const char *bytes,unsigned length,O2PDFString **versionp) {
   O2PDFInteger position=length;
   
   if(length<8)
    return NO;
   
   if(strncmp(bytes,"%PDF-",5)!=0)
    return debugError(bytes,length,0,@"Does not begin with %%PDF-");
   
   *versionp=[O2PDFString pdfObjectWithBytes:(const unsigned char *)bytes+5 length:3];
   
   position=length;
   
   if(!O2PDFScanBackwardsToEOF(bytes,length,position,&position))
    return debugError(bytes,length,position,@"Does not end with %%EOF");

   return YES;
}

// Returns YES and *objectp==NULL on end of stream
BOOL O2PDFScanObject(const char *bytes,unsigned length,O2PDFInteger position,O2PDFInteger *lastPosition,O2PDFObject **objectp) {
   O2PDFInteger     currentSign=1,currentInt=0;
   O2PDFReal        currentReal=0,currentFraction=0;
   int              inlineLocation=0;
   O2PDFByteBuffer *byteBuffer=NULL;
   
   enum {
    STATE_SCANNING,
    STATE_COMMENT,
    STATE_INTEGER,
    STATE_REAL,
    STATE_STRING_NOFREE,
    STATE_STRING_FREE,
    STATE_STRING_ESCAPE,
    STATE_STRING_0XX,
    STATE_STRING_00X,
    STATE_OPEN_ANGLE,
    STATE_HEX_STRING_NIBBLE1,
    STATE_HEX_STRING_NIBBLE2,
    STATE_NAME,
    STATE_CLOSE_ANGLE,
    STATE_IDENTIFIER,
   } state=STATE_SCANNING;
   
    debugTrace(bytes,length,position,@"O2PDFScanObject");

   *objectp=NULL;
   
   /* The end of the data ends a token, as white space does. */
   for(;position<=length;position++){
    unsigned char code=(position<length)?bytes[position]:' ';
	
	switch(state){
          
	 case STATE_SCANNING:
	  switch(code){
	  
	   case ' ':
	   case  CR:
	   case  FF:
	   case  LF:
	   case '\t':
	    break;
		
       case '%':
        state=STATE_COMMENT;
        break;

       case '-':
        state=STATE_INTEGER;
	    currentSign=-1;
	    currentInt=0;
        break;
        
       case '+':
        state=STATE_INTEGER;
	    currentSign=1;
	    currentInt=0;
        break;

       case '0': case '1': case '2': case '3': case '4':
       case '5': case '6': case '7': case '8': case '9':
        state=STATE_INTEGER;
	    currentSign=1;
	    currentInt=code-'0';
        break;

       case '.':
        state=STATE_REAL;
	    currentSign=1;
	    currentReal=0;
        currentFraction=0.1;
        break;

       case '(':
        inlineLocation=position+1;
        state=STATE_STRING_NOFREE;
        break;

       case '<':
        state=STATE_OPEN_ANGLE;
        break;

       case '/':
        state=STATE_NAME;
        inlineLocation=position+1;
        break;

       case '[':
        *objectp=[O2PDFObject_const pdfObjectArrayMark];
        *lastPosition=position+1;
        return YES;

       case ']':
        *objectp=[O2PDFObject_const pdfObjectArrayMarkEnd];
        *lastPosition=position+1;
        return YES;

       case '>':
        state=STATE_CLOSE_ANGLE;
        break;

       case ')':
       case '{':
       case '}':
        return debugError(bytes,length,position,@"Unexpected character \'%c\'",code);

       default:
        state=STATE_IDENTIFIER;
        inlineLocation=position;
        break;
	  }
	  break;
	  
     case STATE_COMMENT:
      if(code==CR || code==LF || code==FF)
       state=STATE_SCANNING;
      break;

     case STATE_INTEGER:
      if(code=='.'){
       state=STATE_REAL;
       currentReal=currentInt;
       currentFraction=0.1;
      }
      else if(code>='0' && code<='9')
       currentInt=currentInt*10+code-'0';
      else {
       *objectp=[O2PDFObject_Integer pdfObjectWithInteger:currentSign*currentInt];
       *lastPosition=position;
       return YES;
      }
      break;

     case STATE_REAL:
      if(code>='0' && code<='9'){
       currentReal+=currentFraction*(code-'0');
       currentFraction*=0.1;
      }
      else {
       *objectp=[O2PDFObject_Real pdfObjectWithReal:currentSign*currentReal];
       *lastPosition=position;
       return YES;
      }
      break;

     case STATE_STRING_NOFREE:
      if(code==')'){
       *objectp=[O2PDFString pdfObjectWithBytesNoCopyNoFree:(const unsigned char *)bytes+inlineLocation length:position-inlineLocation];
       *lastPosition=position+1;
       return YES;
      }
      else if(code=='\\'){
       int pos;
       
       byteBuffer=O2PDFByteBufferCreate();
       for(pos=inlineLocation;pos<position;pos++)
        O2PDFByteBufferAppend(byteBuffer,bytes[pos]);
        
       state=STATE_STRING_ESCAPE;
       break;
      }
      break;
      
     case STATE_STRING_FREE:
      if(code==')'){
       *objectp=[O2PDFString pdfObjectWithBytes:byteBuffer->bytes length:byteBuffer->length];
       O2PDFByteBufferFree(byteBuffer);
       *lastPosition=position+1;
       return YES;
      }
      else if(code=='\\'){
       state=STATE_STRING_ESCAPE;
       break;
      }
      else {
       O2PDFByteBufferAppend(byteBuffer,code);
      }
      break;

     case STATE_STRING_ESCAPE:
      if(code=='n'){
       O2PDFByteBufferAppend(byteBuffer,'\n');
       state=STATE_STRING_FREE;
      }
      else if(code=='r'){
       O2PDFByteBufferAppend(byteBuffer,'\r');
       state=STATE_STRING_FREE;
      }
      else if(code=='t'){
       O2PDFByteBufferAppend(byteBuffer,'\t');
       state=STATE_STRING_FREE;
      }
      else if(code=='b'){
       O2PDFByteBufferAppend(byteBuffer,'\b');
       state=STATE_STRING_FREE;
      }
      else if(code=='f'){
       O2PDFByteBufferAppend(byteBuffer,'\f');
       state=STATE_STRING_FREE;
      }
      else if(code=='\\'){
       O2PDFByteBufferAppend(byteBuffer,'\\');
       state=STATE_STRING_FREE;
      }
      else if(code=='('){
       O2PDFByteBufferAppend(byteBuffer,'(');
       state=STATE_STRING_FREE;
      }
      else if(code==')'){
       O2PDFByteBufferAppend(byteBuffer,')');
       state=STATE_STRING_FREE;
      }
      else if(code==CR)
       state=STATE_STRING_FREE;
      else if(code==LF)
       state=STATE_STRING_FREE;
      else if(code>='0' && code<='7'){
       O2PDFByteBufferAppendOctal(byteBuffer,code);
       state=STATE_STRING_0XX;
      }
      else{
       O2PDFByteBufferFree(byteBuffer);
       return debugError(bytes,length,position,@"Invalid escape sequence code=0x%02X",code);
      }
      break;

     case STATE_STRING_0XX:
      if(code>='0' && code<='7'){
       O2PDFByteBufferAddOctal(byteBuffer,code);
       state=STATE_STRING_00X;
      }
      else{
       position--;
       state=STATE_STRING_FREE;
      }
      break;

     case STATE_STRING_00X:
      if(code>='0' && code<='7'){
       O2PDFByteBufferAddOctal(byteBuffer,code);
      }
      else
       position--;
       
      state=STATE_STRING_FREE;
      break;

     case STATE_OPEN_ANGLE:
      if(code=='<'){
       *objectp=[O2PDFObject_const pdfObjectDictionaryMark];
       *lastPosition=position+1;
       return YES;
      }
      /* Minkar: an empty hexadecimal string, and white space before its
         first digit (ISO 32000-1, 7.3.4.3, ignores white space in it):
         <> raised an exception, which nothing catches. */
      else if(code=='>'){
       *objectp=[O2PDFString pdfObjectWithBytes:(const unsigned char *)"" length:0];
       *lastPosition=position+1;
       return YES;
      }
      else {
       byteBuffer=O2PDFByteBufferCreate();
       if(code==' ' || code==CR || code==FF || code==LF || code=='\t' || code=='\0')
        state=STATE_HEX_STRING_NIBBLE1;
       else if(O2PDFByteBufferAppendHighNibble(byteBuffer,code))
        state=STATE_HEX_STRING_NIBBLE2;
       else {
        O2PDFByteBufferFree(byteBuffer);
        return debugError(bytes,length,position,@"Invalid hex character code=0x%02X",code);
       }
      }
      break;

     case STATE_HEX_STRING_NIBBLE1:
     case STATE_HEX_STRING_NIBBLE2:
      if(code=='>'){
       /* Minkar: only white space read: no bytes yet. */
       *objectp=[O2PDFString pdfObjectWithBytes:(byteBuffer->bytes!=NULL)?byteBuffer->bytes:(const unsigned char *)"" length:byteBuffer->length];
       O2PDFByteBufferFree(byteBuffer);
       *lastPosition=position+1;
       return YES;
      }
      else if(code==' ' || code==CR || code==FF || code==LF || code=='\t' || code=='\0')
       break;
      else if(state==STATE_HEX_STRING_NIBBLE1){
       if(O2PDFByteBufferAppendHighNibble(byteBuffer,code)){
        state=STATE_HEX_STRING_NIBBLE2;
        break;
       }
      }
      else if(state==STATE_HEX_STRING_NIBBLE2){
       if(O2PDFByteBufferAppendLowNibble(byteBuffer,code)){
        state=STATE_HEX_STRING_NIBBLE1;
        break;
       }
      }
      O2PDFByteBufferFree(byteBuffer);
      return debugError(bytes,length,position,@"Invalid hex character code=0x%02X",code);

     case STATE_NAME:
      if(code==' ' || code==CR || code==FF || code==LF || code=='\t' || code=='\0' ||
         code=='%' || code=='(' || code==')' || code=='<' || code=='>' || code==']' ||
         code=='[' || code=='{' || code=='}' || code=='/'){
       if(inlineLocation==position)
        return debugError(bytes,length,position,@"Invalid character in name, code=0x%02X",code);

       *objectp=[O2PDFObject_Name pdfObjectWithBytes:bytes+inlineLocation length:(position-inlineLocation)];
       *lastPosition=position;
       return YES;
      }
      break;

     case STATE_CLOSE_ANGLE:
      if(code=='>'){
       *objectp=[O2PDFObject_const pdfObjectDictionaryMarkEnd];
       *lastPosition=position+1;
       return YES;
      }
      return debugError(bytes,length,position,@"Expecting > after first >, code=0x02X",code);

     case STATE_IDENTIFIER:
      if(code==' ' || code==CR || code==FF || code==LF || code=='\t' || code=='\0' ||
         code=='%' || code=='(' || code==')' || code=='<' || code=='>' || code==']' ||
         code=='[' || code=='{' || code=='}' || code=='/'){
       const char     *name=bytes+inlineLocation;
       unsigned        length=position-inlineLocation;
       O2PDFIdentifier identifier=O2PDFClassifyIdentifier(name,length);
       
       if(identifier==O2PDFIdentifier_true)
        *objectp=[O2PDFObject_Boolean pdfObjectWithTrue];
       else if(identifier==O2PDFIdentifier_false)
        *objectp=[O2PDFObject_Boolean pdfObjectWithFalse];
       else if(identifier==O2PDFIdentifier_null)
        *objectp=[O2PDFObject_const pdfObjectWithNull];
       else
        *objectp=[O2PDFObject_identifier pdfObjectWithIdentifier:identifier name:name length:length];

       *lastPosition=position;
       return YES;
      }
      break;
	}
   }
   
   if(byteBuffer!=NULL)
    O2PDFByteBufferFree(byteBuffer);
    
   *lastPosition=length;
    
   return (state==STATE_SCANNING)?YES:NO;
}

BOOL O2PDFScanIdentifier(const char *bytes,unsigned length,O2PDFInteger position,O2PDFInteger *lastPosition,O2PDFObject_identifier **identifier) {
   O2PDFObject *object;
   
   if(!O2PDFScanObject(bytes,length,position,lastPosition,&object))
    return NO;
   
   if(object==NULL)
    return NO;
    
   if([object objectType]!=O2PDFObjectType_identifier)
    return NO;
   
   *identifier=(O2PDFObject_identifier *)object;
   return YES;
}

BOOL O2PDFScanInteger(const char *bytes,unsigned length,O2PDFInteger position,O2PDFInteger *lastPosition,O2PDFInteger *value) {
   O2PDFObject *object;
   
   if(!O2PDFScanObject(bytes,length,position,lastPosition,&object))
    return NO;

   if(object==NULL)
    return NO;
    
   return [object checkForType:kO2PDFObjectTypeInteger value:value];
}


BOOL O2PDFParseObject(const char *bytes,unsigned length,O2PDFInteger position,O2PDFInteger *lastPosition,O2PDFObject **objectp,O2PDFxref *xref) {
   NSMutableArray *stack=nil;
   O2PDFObject    *check;
   unsigned        depth=0;
   
   debugTrace(bytes,length,position,@"O2PDFParseObject");
   while(YES) {

    if(!O2PDFScanObject(bytes,length,position,&position,&check))
     return NO;
    
   if(check==NULL){
    *objectp=NULL;
    *lastPosition=position;
    return (stack==nil)?YES:NO;
   }
        
    debugTrace(bytes,length,position,@"check=%@",check);
    
    switch([check objectType]){
   
     case kO2PDFObjectTypeNull:
     case kO2PDFObjectTypeBoolean:
     case kO2PDFObjectTypeInteger:
     case kO2PDFObjectTypeReal:
     case kO2PDFObjectTypeName:
     case kO2PDFObjectTypeString:
      if(stack!=nil)
       [stack addObject:check];
      else {
       *objectp=check;
       *lastPosition=position;
       return YES;
      }
      break;
           
     case O2PDFObjectTypeMark_array_open:
     case O2PDFObjectTypeMark_dictionary_open:
       if(stack==nil)
        stack=[NSMutableArray array];
       /* Minkar: arrays and dictionaries at most 256 inside one another.
          The parse keeps its own stack, but what reads, draws, writes or
          releases the object goes down it by recursion, one call per
          level: a few bytes of [ nested a hundred thousand deep ran out
          of stack there. A file nests a handful. */
       if(++depth>256)
        return debugError(bytes,length,position,@"arrays and dictionaries nested more than 256 deep");
       [stack addObject:check];
       break;

     case O2PDFObjectTypeMark_array_close:{
       O2PDFArray *array=[O2PDFArray pdfArray];
       int         count=[stack count];
       int         index=count;
       NSRange     remove;
       
       while(--index>=0){
        O2PDFObject *check=[stack objectAtIndex:index];
        
        if([check objectTypeNoParsing]==O2PDFObjectTypeMark_array_open)
         break;
       }
       if(index<0)
        return debugError(bytes,length,position,@"array ] with no [");
        
       remove=NSMakeRange(index,count-index);
       index++;
       for(;index<count;index++)
        [array addObject:[stack objectAtIndex:index]];
        
       [stack removeObjectsInRange:remove];
       [stack addObject:array];
       depth--;

       if([stack count]==1){
        *objectp=(O2PDFObject *)array;
        *lastPosition=position;
        return YES;
       }
      }
      break;
      
     case O2PDFObjectTypeMark_dictionary_close:{
       O2PDFDictionary *dictionary=[O2PDFDictionary pdfDictionary];
       
       while((check=[stack lastObject])!=nil){
        const char *key;
             
        if([check objectTypeNoParsing]==O2PDFObjectTypeMark_dictionary_open){
         if([stack count]==1){
          *objectp=dictionary;
          *lastPosition=position;
          return YES;
         }
         else {
          [stack removeLastObject];
          [stack addObject:dictionary];
          depth--;
          break;
         }
        }
        
        [[check retain] autorelease];
        [stack removeLastObject];
        if(![[stack lastObject] checkForType:kO2PDFObjectTypeName value:&key])
         return debugError(bytes,length,position,@"Expecting name on stack for dictionary");
         
        [dictionary setObjectForKey:key value:check];
        [stack removeLastObject];
       }
       if([stack count]==0)
        return debugError(bytes,length,position,@"dictionary >> with no <<");
      }
      break;
      
     case O2PDFObjectType_identifier:{
       O2PDFIdentifier identifier=[(O2PDFObject_identifier *)check identifier];

       if(identifier==O2PDFIdentifier_R){
        O2PDFInteger generation;
        O2PDFInteger number;
        O2PDFObject *object;
        
        if(![[stack lastObject] checkForType:kO2PDFObjectTypeInteger value:&generation])
         return NO;
        [stack removeLastObject];
        if(![[stack lastObject] checkForType:kO2PDFObjectTypeInteger value:&number])
         return NO;
        [stack removeLastObject];
        
        object=[O2PDFObject_R pdfObjectWithNumber:number generation:generation xref:xref];
        
        if(stack!=nil)
         [stack addObject:object];
        else {
         *objectp=object;
         *lastPosition=position;
         return YES;
        }
       }
       else {
        if([stack count]>0)
         return debugError(bytes,length,position,@"stack size=%d,unexpected identifier %@",[stack count],check);
        *objectp=check;
        *lastPosition=position;
        return YES;
       }
      }
      break;
      
     default:
      return NO;
    }
   }
   
   return NO;
}

BOOL O2PDFParseDictionary(const char *bytes,unsigned length,O2PDFInteger position,O2PDFInteger *lastPosition,O2PDFDictionary **dictionaryp,O2PDFxref *xref) {
   O2PDFObject *object;
   
   if(!O2PDFParseObject(bytes,length,position,lastPosition,&object,xref))
    return NO;
   
   if(object==NULL)
    return NO;
    
   return [object checkForType:kO2PDFObjectTypeDictionary value:dictionaryp];
}

/*
 * Minkar: a cross-reference stream (PDF 1.5, an indirect object whose
 * stream has /Type /XRef): rows of /W's three field widths, big-endian,
 * for the object numbers of /Index (or 0 to /Size); type 0 is free, 1 an
 * object at an offset, 2 an object in an object stream. Its dictionary is
 * the trailer.
 */
static BOOL O2PDFParse_xrefStreamAtPosition(NSData *data,O2PDFInteger position,O2PDFxref **xrefp) {
   const char      *bytes=[data bytes];
   unsigned         length=[data length];
   O2PDFInteger     number,generation,at=position,widths[3],size=0;
   O2PDFObject     *object=nil;
   O2PDFStream     *stream;
   O2PDFDictionary *dictionary;
   O2PDFArray      *w,*index=nil;
   const char      *type;

   if(!O2PDFScanInteger(bytes,length,at,&at,&number) || !O2PDFScanInteger(bytes,length,at,&at,&generation))
    return debugError(bytes,length,position,@"Expecting xref or a cross-reference stream");

   O2PDFxref *table=[[[O2PDFxref alloc] initWithData:data] autorelease];

   if(!O2PDFParseIndirectObject(data,position,&object,number,generation,table))
    return NO;
   if(![object checkForType:kO2PDFObjectTypeStream value:&stream])
    return debugError(bytes,length,position,@"Expecting a cross-reference stream, got %@",object);
   dictionary=[stream dictionary];
   if(![dictionary getNameForKey:"Type" value:&type] || strcmp(type,"XRef")!=0)
    return debugError(bytes,length,position,@"Expecting /Type /XRef");
   if(![dictionary getArrayForKey:"W" value:&w] || [w count]!=3)
    return debugError(bytes,length,position,@"Expecting /W with three widths");
   for(int i=0;i<3;i++)
    if(![w getIntegerAtIndex:i value:&widths[i]] || widths[i]<0 || widths[i]>8)
     return debugError(bytes,length,position,@"Bad /W width");
   [dictionary getIntegerForKey:"Size" value:&size];
   [dictionary getArrayForKey:"Index" value:&index];

   NSData              *rowData=[stream data];
   const unsigned char *rows=[rowData bytes];
   NSUInteger           rowsLength=[rowData length],rowLength=widths[0]+widths[1]+widths[2],row=0;
   unsigned             subsections=(index!=nil)?[index count]/2:1;

   for(unsigned s=0;s<subsections;s++){
    O2PDFInteger first=0,count=size;

    if(index!=nil && (![index getIntegerAtIndex:2*s value:&first] || ![index getIntegerAtIndex:2*s+1 value:&count]))
     return debugError(bytes,length,position,@"Bad /Index");
    for(O2PDFInteger n=first;n<first+count;n++,row+=rowLength){
     O2PDFInteger fields[3]={1,0,0};

     if(row+rowLength>rowsLength)
      break;
     for(int f=0,at=0;f<3;at+=widths[f],f++){
      if(widths[f]==0)
       continue;
      fields[f]=0;
      for(int b=0;b<widths[f];b++)
       fields[f]=(fields[f]<<8)|rows[row+at+b];
     }
     if(fields[0]==1)
      [table addEntry:[O2PDFxrefEntry xrefEntryWithPosition:fields[1] number:n generation:fields[2]]];
     else if(fields[0]==2)
      [table addEntry:[O2PDFxrefEntry xrefEntryInObjectStream:fields[1] index:fields[2] number:n]];
    }
   }

   [table setTrailer:dictionary];
   *xrefp=table;
   return YES;
}

BOOL O2PDFParse_xrefAtPosition(NSData *data,O2PDFInteger position,O2PDFxref **xrefp) {
   const char             *bytes=[data bytes];
   unsigned                length=[data length];
   O2PDFxref         *table;
   O2PDFDictionary        *trailer;
   O2PDFObject_identifier *identifier=nil;
   O2PDFInteger            start=position;

   /* Minkar: no xref keyword there: a cross-reference stream. */
   if(!O2PDFScanIdentifier(bytes,length,position,&position,&identifier) ||
      [identifier identifier]!=O2PDFIdentifier_xref)
    return O2PDFParse_xrefStreamAtPosition(data,start,xrefp);

   *xrefp=table=[[[O2PDFxref alloc] initWithData:data] autorelease];
   do {
    O2PDFObject *object;
    O2PDFInteger number;
    O2PDFInteger count;
    
    if(!O2PDFScanObject(bytes,length,position,&position,&object))
     return debugError(bytes,length,position,@"Expecting object");
    
    if(object==NULL)
     return debugError(bytes,length,position,@"Expecting object");

    if([object objectType]==O2PDFObjectType_identifier){
     if([(O2PDFObject_identifier *)object identifier]!=O2PDFIdentifier_trailer)
      return debugError(bytes,length,position,@"Expecting trailer identifier,got %@",object);
     else {
      if(!O2PDFParseDictionary(bytes,length,position,&position,&trailer,table))
       return NO;
       
      [table setTrailer:trailer];

      /* Minkar: a hybrid file's trailer names a cross-reference stream
         too (/XRefStm): its entries count where the table has none. */
      O2PDFInteger streamPosition;
      O2PDFxref   *streamTable;

      if([trailer getIntegerForKey:"XRefStm" value:&streamPosition] &&
         O2PDFParse_xrefStreamAtPosition(data,streamPosition,&streamTable)){
       NSMutableSet *numbers=[NSMutableSet set];

       for(O2PDFxrefEntry *entry in [table allEntries])
        [numbers addObject:[NSNumber numberWithLongLong:[entry number]]];
       for(O2PDFxrefEntry *entry in [streamTable allEntries])
        if(![numbers containsObject:[NSNumber numberWithLongLong:[entry number]]])
         [table addEntry:entry];
      }
      return YES;
     }
    }
    
    if(![object checkForType:kO2PDFObjectTypeInteger value:&number])
     return debugError(bytes,length,position,@"Expecting integer,got %@",object);
    
    if(!O2PDFScanInteger(bytes,length,position,&position,&count))
     return debugError(bytes,length,position,@"Expecting integer");
    
    for(;--count>=0;number++){
     O2PDFInteger fieldOne,fieldTwo;
     
     if(!O2PDFScanInteger(bytes,length,position,&position,&fieldOne))
      return debugError(bytes,length,position,@"Expecting integer");
     if(!O2PDFScanInteger(bytes,length,position,&position,&fieldTwo))
      return debugError(bytes,length,position,@"Expecting integer");
     if(!O2PDFScanIdentifier(bytes,length,position,&position,&identifier))
      return debugError(bytes,length,position,@"Expecting identifier");
      
     switch([identifier identifier]){
     
      case O2PDFIdentifier_f:
       break;

      case O2PDFIdentifier_n:
       [table addEntry:[O2PDFxrefEntry xrefEntryWithPosition:fieldOne number:number generation:fieldTwo]];
       break;

      default:
       return debugError(bytes,length,position,@"Expecting f or n");
     }
     
    }
   }while(YES);
}

BOOL O2PDFParse_xref(NSData *data,O2PDFxref **xrefp) {
   const char             *bytes=[data bytes];
   unsigned                length=[data length];
   O2PDFInteger            position,ignore;
   O2PDFObject_identifier *identifier;
   O2PDFxref         *lastTable=nil;
    
   if(!O2PDFScanBackwardsToEOF(bytes,length,length,&position))
    return debugError(bytes,length,position,@"Unable to back up over %%EOF");

   if(!O2PDFScanBackwardsByLines(bytes,length,length,&position,3))
    return debugError(bytes,length,position,@"Unable to back up 3 lines to find startxref");

   if(!O2PDFScanIdentifier(bytes,length,position,&position,&identifier))
    return debugError(bytes,length,position,@"Expecting startxref identifier");

   if([identifier identifier]!=O2PDFIdentifier_startxref)
    return debugError(bytes,length,position,@"Expecting startxref, got %@",identifier);

   if(!O2PDFScanInteger(bytes,length,position,&ignore,&position))
    return debugError(bytes,length,position,@"Expecting integer");
   
   /* Minkar: each table read once, and at most 1024 of them: a /Prev
      naming a table already read (its own, or an earlier one's) read
      the cycle without end, and each table is a link that is looked up
      and released in turn. An incremental update adds one table; a file
      updated more than 1024 times has its older tables left out. */
   NSMutableSet *read=[NSMutableSet set];

   do {
    O2PDFxref  *table;
    
    if([read containsObject:[NSNumber numberWithInt:position]] || [read count]>=1024)
     break;
    [read addObject:[NSNumber numberWithInt:position]];

    if(!O2PDFParse_xrefAtPosition(data,position,&table))
     return (lastTable!=nil)?YES:NO;
     
    if(lastTable==nil)
     *xrefp=table;
    else
     [lastTable setPreviousTable:table];
     
    lastTable=table;

    if(![[table trailer] getIntegerForKey:"Prev" value:&position])
     break;
     
   }while(YES);
   
   return YES;
}

BOOL O2PDFParseIndirectObject(NSData *data,O2PDFInteger position,O2PDFObject **objectp,O2PDFInteger number,O2PDFInteger generation,O2PDFxref *xref){
   const char             *bytes=[data bytes];
   unsigned                length=[data length];
   O2PDFInteger            check;
   O2PDFObject_identifier *identifier;
   O2PDFObject            *object;
   
   debugTrace(bytes,length,position,@"O2PDFParseIndirectObject");

   if(!O2PDFScanInteger(bytes,length,position,&position,&check))
    return debugError(bytes,length,position,@"Expecting integer");
   if(check!=number)
    return debugError(bytes,length,position,@"Object number %d does not match indirect reference %d",check,number);
    
   if(!O2PDFScanInteger(bytes,length,position,&position,&check))
    return debugError(bytes,length,position,@"Expecting integer");
   if(check!=generation)
    return debugError(bytes,length,position,@"Generation number %d does not match indirect reference %d",check,number);

   if(!O2PDFScanIdentifier(bytes,length,position,&position,&identifier))
    return debugError(bytes,length,position,@"Expecting obj identifier");
   if([identifier identifier]!=O2PDFIdentifier_obj)
    return debugError(bytes,length,position,@"Expecting obj identifier, got %@",identifier);
   
   if(!O2PDFParseObject(bytes,length,position,&position,&object,xref))
    return debugError(bytes,length,position,@"Expecting object");
   
   if(object==NULL)
    return debugError(bytes,length,position,@"Expecting object, got end of stream");
    
   if(!O2PDFScanIdentifier(bytes,length,position,&position,&identifier))
    return debugError(bytes,length,position,@"Expecting identifier");
    
   if([identifier identifier]==O2PDFIdentifier_stream){
    O2PDFDictionary *dictionary;
    O2PDFInteger     streamLength;
    
    if(![object checkForType:kO2PDFObjectTypeDictionary value:&dictionary])
     return debugError(bytes,length,position,@"Expecting dictionary for stream, got %@",object);
    
    if(![dictionary getIntegerForKey:"Length" value:&streamLength])
     return debugError(bytes,length,position,@"stream dictionary does not contain /Length");
    
    if(position<length && bytes[position]==CR)
     position++;
    if(position<length && bytes[position]==LF)
     position++;
    
    /* Minkar: the stream's bytes must be in the file: a negative /Length,
       or one past the end, raised an exception taking them, which nothing
       catches. */
    if(streamLength<0 || (unsigned)streamLength>length-position)
     return debugError(bytes,length,position,@"stream /Length %d is not in the file",streamLength);

    object=[[[O2PDFStream alloc] initWithDictionary:dictionary xref:xref position:position] autorelease];

    position+=streamLength;

    if(!O2PDFScanIdentifier(bytes,length,position,&position,&identifier))
     return debugError(bytes,length,position,@"Expecting identifier");
    if([identifier identifier]!=O2PDFIdentifier_endstream)
     return debugError(bytes,length,position,@"Expecting endstream identifier, got %@",identifier);

    if(!O2PDFScanIdentifier(bytes,length,position,&position,&identifier))
     return debugError(bytes,length,position,@"Expecting identifier");
   }
   
   if([identifier identifier]!=O2PDFIdentifier_endobj)
    return debugError(bytes,length,position,@"Expecting endobj identifier, got %@",identifier);
    
   *objectp=object;
   return YES;
}

@implementation O2PDFScanner

+(void)initialize {
   O2PDFScannerDumpStream=[[NSUserDefaults standardUserDefaults] boolForKey:@"O2PDFScannerDumpStream"];
}

-initWithContentStream:(O2PDFContentStream *)stream operatorTable:(O2PDFOperatorTable *)operatorTable info:(void *)info {
   _stack=[NSMutableArray new];
   _stream=[stream retain];
   _operatorTable=[operatorTable retain];
   _info=info;
   return self;
}

-(void)dealloc {
   [_stack release];
   [_stream release];
   [_operatorTable release];
   [super dealloc];
}

-(O2PDFContentStream *)contentStream {
   return _stream;
}

BOOL O2PDFScannerPopObject(O2PDFScanner *self,O2PDFObject **value) {
   id lastObject=[[[self->_stack lastObject] retain] autorelease];
   
   if(lastObject==nil)
    return NO;
   
   [self->_stack removeLastObject];
   
   *value=lastObject;
   return YES;
}

BOOL O2PDFScannerPopBoolean(O2PDFScanner *self,O2PDFBoolean *value) {
   /* Minkar: NO on an empty stack (an operator given fewer operands than
      it takes): removing the last of none raised an exception, which
      nothing catches. */
   if([self->_stack count]==0)
    return NO;

   BOOL result=[[self->_stack lastObject] checkForType:kO2PDFObjectTypeBoolean value:value];
   
   [self->_stack removeLastObject];
   
   return result;
}

BOOL O2PDFScannerPopInteger(O2PDFScanner *self,O2PDFInteger *value) {
   /* Minkar: NO on an empty stack (an operator given fewer operands than
      it takes): removing the last of none raised an exception, which
      nothing catches. */
   if([self->_stack count]==0)
    return NO;

   BOOL result=[[self->_stack lastObject] checkForType:kO2PDFObjectTypeInteger value:value];
   
   [self->_stack removeLastObject];
   
   return result;
}

BOOL O2PDFScannerPopNumber(O2PDFScanner *self,O2PDFReal *value) {
   /* Minkar: NO on an empty stack (an operator given fewer operands than
      it takes): removing the last of none raised an exception, which
      nothing catches. */
   if([self->_stack count]==0)
    return NO;

   BOOL result=[[self->_stack lastObject] checkForType:kO2PDFObjectTypeReal value:value];

   [self->_stack removeLastObject];
   
   return result;
}

BOOL O2PDFScannerPopName(O2PDFScanner *self,const char **value) {
   id lastObject=[[[self->_stack lastObject] retain] autorelease];
   
   if(lastObject==nil)
    return NO;

   [self->_stack removeLastObject];

   return [lastObject checkForType:kO2PDFObjectTypeName value:value];
}

BOOL O2PDFScannerPopString(O2PDFScanner *self,O2PDFString **value) {
   id lastObject=[[[self->_stack lastObject] retain] autorelease];
   
   if(lastObject==nil)
    return NO;

   [self->_stack removeLastObject];

   return [lastObject checkForType:kO2PDFObjectTypeString value:value];
}

BOOL O2PDFScannerPopArray(O2PDFScanner *self,O2PDFArray **value) {
   id lastObject=[[[self->_stack lastObject] retain] autorelease];
   
   if(lastObject==nil)
    return NO;

   [self->_stack removeLastObject];

   return [lastObject checkForType:kO2PDFObjectTypeArray value:value];
}

BOOL O2PDFScannerPopDictionary(O2PDFScanner *self,O2PDFDictionary **value) {
   id lastObject=[[[self->_stack lastObject] retain] autorelease];
   
   if(lastObject==nil)
    return NO;

   [self->_stack removeLastObject];

   return [lastObject checkForType:kO2PDFObjectTypeDictionary value:value];
}

BOOL O2PDFScannerPopStream(O2PDFScanner *self,O2PDFStream **value) {
   id lastObject=[[[self->_stack lastObject] retain] autorelease];
   
   if(lastObject==nil)
    return NO;

   [self->_stack removeLastObject];

   return [lastObject checkForType:kO2PDFObjectTypeStream value:value];
}

/* Minkar: an inline image's data (ISO 32000-1, 8.9.7): after ID and the
   one white-space byte that ends it, length bytes when the image says
   how many (SIZE_MAX when it does not: a filter's, or a color space this
   reader does not know), else up to the EI that ends it. The scanner goes
   on at that EI. The length was the file's, unchecked: past the end of
   the stream it raised an exception, which nothing catches, and a wrong
   one left the image's bytes to be read as operators. nil when there is
   no stream. */
static BOOL O2PDFIsWhiteSpace(uint8_t c) {
   return c==' ' || c=='\t' || c==CR || c==LF || c==FF || c=='\0';
}

static BOOL O2PDFIsEIAt(const uint8_t *bytes,size_t length,size_t at) {
   return at+2<=length && bytes[at]=='E' && bytes[at+1]=='I' &&
          (at==0 || O2PDFIsWhiteSpace(bytes[at-1])) &&
          (at+2==length || O2PDFIsWhiteSpace(bytes[at+2]));
}

NSData *O2PDFScannerCreateDataWithLength(O2PDFScanner *self,size_t length) {
   NSArray     *streams=[self->_stream streams];
   O2PDFObject *object;
   O2PDFStream *stream;
    
   if(self->_currentStream<0 || self->_currentStream>=(O2PDFInteger)[streams count])
    return nil;
   object=[streams objectAtIndex:self->_currentStream];
   if(![object checkForType:kO2PDFObjectTypeStream value:&stream])
    return nil;
    
   NSData        *data=[stream data];
   const uint8_t *bytes=[data bytes];
   size_t         total=[data length],start=self->_position,end,at;

   if(start>total)
    start=total;
   if(start<total && O2PDFIsWhiteSpace(bytes[start]))
    start++;

   end=total;
   if(length!=SIZE_MAX && length<=total-start){
    /* The given length, when an EI follows it. */
    for(at=start+length;at<total && O2PDFIsWhiteSpace(bytes[at]);at++)
     ;
    if(O2PDFIsEIAt(bytes,total,at))
     end=start+length;
   }
   if(end==total){
    for(at=start;at<total;at++)
     if(O2PDFIsEIAt(bytes,total,at))
      break;
    end=at;
   }
   for(at=end;at<total && !O2PDFIsEIAt(bytes,total,at);at++)
    ;

   NSData *result=[data subdataWithRange:NSMakeRange(start,end-start)];
   
   self->_position=at;
   
   return result;
}

/* Minkar: content read inside other content (a form drawn by Do inside
   a page or inside another form) goes at most 32 deep, and at most 2^23
   operators of it are run for each outermost content: a form that drew
   itself recursed until the stack ran out, and forms each drawing the
   next twice ran 2^n of them. A page nests a few forms, and runs fewer
   operators of them than that. */
#define O2PDFScannerMaximumDepth 32
#define O2PDFScannerMaximumNestedOperators (1u<<23)
/* Minkar: and at most 16384 forms for each outermost content: drawing a
   form costs far more than an operator (its state, its clip, its
   reader), and 2^23 operators that each draw a form took minutes. */
#define O2PDFScannerMaximumNestedContents 16384
static __thread unsigned O2PDFScannerDepth,O2PDFScannerNestedOperators,O2PDFScannerNestedContents;

-(BOOL)scanStream:(O2PDFStream *)stream {
   O2PDFxref   *xref=[stream xref];
   NSData      *data=[stream data];
   const char  *bytes=[data bytes];
   unsigned     length=[data length];
   
   _position=0;
   
   if(O2PDFScannerDumpStream)
    NSLog(@"data[%d]=%@",[data length],[[[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding] autorelease]);
   
   /* Minkar: what each object leaves autoreleased is released every 4096
      objects: a stream's millions of operators kept everything they made
      until the page was drawn, gigabytes for a long stream. The operands
      waiting on the stack are retained by it. */
   NSAutoreleasePool *pool=[NSAutoreleasePool new];
   unsigned           objects=0;
   BOOL               result=YES;

   while(_position<length) {
    O2PDFObject *object;
    
    if(++objects%4096==0){
     [pool release];
     pool=[NSAutoreleasePool new];
    }

    if(!O2PDFParseObject(bytes,length,_position,&_position,&object,xref)){
     result=NO;
     break;
    }

    if(object==NULL)
     break;
     
    if([object objectTypeNoParsing]!=O2PDFObjectType_identifier){
     /* Minkar: at most 1024 operands waiting for their operator: a stream
        of numbers with no operator kept every one, gigabytes for the 256
        MiB a stream may decode to (O2zlib.m). An operator takes at most a
        few dozen (scn: one per colorant, 32 at most, and a name); the
        operands of a stream that has more are dropped. */
     if([_stack count]>=1024)
      [_stack removeAllObjects];
     [_stack addObject:object];
    }
     else {
      O2PDFOperatorCallback callback=[_operatorTable callbackForName:[(O2PDFObject_identifier *)object name]];
      
      if(O2PDFScannerDepth>1 && ++O2PDFScannerNestedOperators>O2PDFScannerMaximumNestedOperators){
       result=NO;
       break;
      }
      if(callback!=NULL){
       callback(self,_info);
      }
      else {
       /* Minkar: an operator this reader does not know is passed over
          with its operands (ISO 32000-1, 7.8.2, has a reader ignore them
          between BX and EX; elsewhere they are an error of the file): it
          raised an exception, which nothing catches. */
       NSLog(@"unhandled identifier %@",object);
       [_stack removeAllObjects];
      }
     }
   }
   
   [pool release];
   return result;
}


/* Minkar: the graphics states each content saved with q and has not
   restored, at most 256 in all (ISO 32000-1, 8.4.2: q and Q in pairs
   inside a content stream). A Q with no q of its content's restored the
   states of whoever drew the page, down to none, and the next operator
   used a state that was not there; a stream of a million q kept a copy of
   the state for each. A q past 256 is passed over, and its Q with it. */
#define O2PDFScannerMaximumGStates 256
static __thread unsigned O2PDFScannerGStates[O2PDFScannerMaximumDepth+1],O2PDFScannerGStatesTotal,O2PDFScannerGStatesSkipped[O2PDFScannerMaximumDepth+1],O2PDFScannerGStatesLeft;

BOOL O2PDFScannerSaveGState(void) {
   if(O2PDFScannerGStatesTotal>=O2PDFScannerMaximumGStates){
    O2PDFScannerGStatesSkipped[O2PDFScannerDepth]++;
    return NO;
   }
   O2PDFScannerGStates[O2PDFScannerDepth]++;
   O2PDFScannerGStatesTotal++;
   return YES;
}

BOOL O2PDFScannerRestoreGState(void) {
   if(O2PDFScannerGStatesSkipped[O2PDFScannerDepth]>0){
    O2PDFScannerGStatesSkipped[O2PDFScannerDepth]--;
    return NO;
   }
   if(O2PDFScannerGStates[O2PDFScannerDepth]==0)
    return NO;
   O2PDFScannerGStates[O2PDFScannerDepth]--;
   O2PDFScannerGStatesTotal--;
   return YES;
}

/* The states the content just read left saved: its reader restores them. */
unsigned O2PDFScannerTakeSavedGStates(void) {
   unsigned result=O2PDFScannerGStatesLeft;

   O2PDFScannerGStatesLeft=0;
   return result;
}

-(BOOL)scan {
   BOOL     result=YES;
   NSArray *streams=[_stream streams];
   int      count=[streams count];
   
   O2PDFScannerGStatesLeft=0;
   if(O2PDFScannerDepth>=O2PDFScannerMaximumDepth)
    return NO;
   if(O2PDFScannerDepth==0)
    O2PDFScannerNestedOperators=O2PDFScannerNestedContents=0;
   else if(++O2PDFScannerNestedContents>O2PDFScannerMaximumNestedContents)
    return NO;
   O2PDFScannerDepth++;
   O2PDFScannerGStates[O2PDFScannerDepth]=0;
   O2PDFScannerGStatesSkipped[O2PDFScannerDepth]=0;

   for(_currentStream=0;(_currentStream<count) && result;_currentStream++){
    O2PDFObject *object=[streams objectAtIndex:_currentStream];
    O2PDFStream *scan;
    
    if(![object checkForType:kO2PDFObjectTypeStream value:&scan] || ![self scanStream:scan])
     result=NO;
   }

   O2PDFScannerGStatesLeft=O2PDFScannerGStates[O2PDFScannerDepth];
   O2PDFScannerGStatesTotal-=O2PDFScannerGStatesLeft;
   O2PDFScannerDepth--;
   return result;
}

@end
