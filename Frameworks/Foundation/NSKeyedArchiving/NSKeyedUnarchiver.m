/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#include <math.h>
float powf(float, float);

#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSString.h>
#import <Foundation/NSKeyedUnarchiver.h>
#import "../NSPredicate/NSPredicateArchiving.h"
#import <Foundation/NSPropertyListReader.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSNumber.h>
#import <Foundation/NSData.h>
#import <Foundation/NSException.h>
#import <objc/runtime.h>
#import <Foundation/CFUID.h>
#import <Foundation/NSSet.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSError.h>
#import <Foundation/NSCFTypeID.h>
#import <Foundation/NSRaise.h>

NSString* NSInvalidUnarchiveOperationException=@"NSInvalidUnarchiveOperationException";

@interface NSObject(NSKeyedUnarchiverPrivate)
+(id)allocWithKeyedUnarchiver:(NSKeyedUnarchiver *)keyed;
@end

@implementation NSObject(NSKeyedUnarchiverPrivate)

+(id)allocWithKeyedUnarchiver:(NSKeyedUnarchiver *)keyed {
   return [self allocWithZone:NULL];
}

@end

@implementation NSKeyedUnarchiver

-initForReadingWithData:(NSData *)data {
   _nameToReplacementClass=[NSMutableDictionary new];
   id plist=[NSPropertyListReader propertyListFromData:data];
   id objects=[plist isKindOfClass:[NSDictionary class]]?[plist objectForKey:@"$objects"]:nil;
   id top=[plist isKindOfClass:[NSDictionary class]]?[plist objectForKey:@"$top"]:nil;

   /* Minkar: only a dictionary with an array of objects and a dictionary
      of top-level values is an archive; anything else has no values. */
   if(![objects isKindOfClass:[NSArray class]] || ![top isKindOfClass:[NSDictionary class]]){
    plist=nil;
    objects=nil;
    top=[NSDictionary dictionary];
   }
   _propertyList=[plist retain];
   _objects=[objects retain];
   _plistStack=[NSMutableArray new];
   [_plistStack addObject:top];
   _uidToObject=NSCreateMapTable(NSIntMapKeyCallBacks,NSNonOwnedPointerMapValueCallBacks,0);
   _objectToUid=NSCreateMapTable(NSNonOwnedPointerMapKeyCallBacks,NSIntMapValueCallBacks,0);
   _classVersions=NSCreateMapTable(NSObjectMapKeyCallBacks,NSIntMapValueCallBacks,0);
   return self;
}

-(void)dealloc {
   [_nameToReplacementClass release];
   [_allowedClasses release];
   [_error release];
   [_propertyList release];
   [_objects release];
   [_plistStack release];
   if(_uidToObject!=NULL)
    NSFreeMapTable(_uidToObject);
   if(_objectToUid!=NULL)
    NSFreeMapTable(_objectToUid);
   if(_classVersions!=NULL)
    NSFreeMapTable(_classVersions);
   [super dealloc];
}

-(BOOL)allowsKeyedCoding {
   return YES;
}

/* The object number a reference holds: a UID, or a dictionary {CF$UID: n}.
   Minkar: as an NSInteger (an int took a UID of 2^32 for object 0), and
   -1, which no object has, for anything else. */
static inline NSInteger integerFromCFUID(id object){
   if([object isKindOfClass:[CFUID class]]){
    unsigned long long value=[object unsignedLongLongValue];

    return (value>(unsigned long long)NSIntegerMax)?-1:(NSInteger)value;
   }
   if([object isKindOfClass:[NSDictionary class]]){
    id uid=[object objectForKey:@"CF$UID"];

    return [uid isKindOfClass:[NSNumber class]]?[uid integerValue]:-1;
   }
   if([object isKindOfClass:[NSNumber class]])
    return [object integerValue];
   return -1;
}

-(Class)decodeClassFromDictionary:(NSDictionary *)classReference {
   Class         result;
   NSDictionary *plist=[classReference objectForKey:@"$class"];
   NSDictionary *profile=[_objects objectAtIndex:integerFromCFUID(plist)];
   NSString     *className;

   /* Minkar: the class is a dictionary with the class name as a string. */
   if(![profile isKindOfClass:[NSDictionary class]] || ![(className=[profile objectForKey:@"$classname"]) isKindOfClass:[NSString class]])
    [NSException raise:NSInvalidArgumentException format:@"The archive's class description is not valid"];

   // TODO: decode class version

   if((result=[_nameToReplacementClass objectForKey:className])==Nil)
    if((result=NSClassFromString(className))==Nil)
     /* The reference's own classes of archived predicates. */
     if((result=_NSPredicateArchiveClassForName(className))==Nil)
      [NSException raise:NSInvalidArgumentException format:@"Unable to find class named %@",className];

   return result;
}

-decodeObjectForUID:(NSInteger )uidIntValue {
   id result=NSMapGet(_uidToObject,(void *)uidIntValue);

   if(result==nil){
    id plist=[_objects objectAtIndex:uidIntValue];
    unsigned typeID=[plist _cfTypeID];

    if(typeID==kNSCFTypeString){
     if([plist isEqualToString:@"$null"])
      result=nil;
     else {
      [self _checkSecureClass:[NSString class]];
      result=plist;
      NSMapInsert(_uidToObject,(void *)uidIntValue,result);
      NSMapInsert(_objectToUid,result,(void *)uidIntValue);
     }
    }
    else if(typeID==kNSCFTypeDictionary){
     Class class=[self decodeClassFromDictionary:plist];

     [self _checkSecureClass:class];
     NSUInteger depth=[_plistStack count];

     [_plistStack addObject:plist];
     result=[class allocWithKeyedUnarchiver:self];
     NSMapInsert(_uidToObject,(void *)uidIntValue,result);
     NSMapInsert(_objectToUid,result,(void *)uidIntValue);
     /* Minkar: when the object cannot be read, its values are taken off
        the stack, so that whoever holds it goes on reading its own values,
        and the object is forgotten, so that a later reference to it does
        not get the half-read one. */
     @try {
      id object=result;

      result=[result initWithCoder:self];
      if(result!=object)
       NSMapRemove(_objectToUid,object);
     } @catch(NSException *exception) {
      NSMapRemove(_objectToUid,NSMapGet(_uidToObject,(void *)uidIntValue));
      NSMapRemove(_uidToObject,(void *)uidIntValue);
      while([_plistStack count]>depth)
       [_plistStack removeLastObject];
      @throw;
     }
     if(result==nil){
      NSMapRemove(_uidToObject,(void *)uidIntValue);
      [_plistStack removeLastObject];
      return nil;
     }
     NSMapInsert(_uidToObject,(void *)uidIntValue,result);
     NSMapInsert(_objectToUid,result,(void *)uidIntValue);
     result=[result awakeAfterUsingCoder:self];
     [result autorelease];
     if([_delegate respondsToSelector:@selector(unarchiver:didDecodeObject:)])
      result=[_delegate unarchiver:self didDecodeObject:result];
     NSMapInsert(_uidToObject,(void *)uidIntValue,result);
     NSMapInsert(_objectToUid,result,(void *)uidIntValue);
     [_plistStack removeLastObject];
    }
    else if(typeID==kNSCFTypeNumber || typeID==kNSCFTypeBoolean){
     [self _checkSecureClass:[NSNumber class]];
     result=plist;
     NSMapInsert(_uidToObject,(void *)uidIntValue,result);
     NSMapInsert(_objectToUid,result,(void *)uidIntValue);
    }
    else if (typeID==kNSCFTypeData) {
     [self _checkSecureClass:[NSData class]];
     result=plist;
     NSMapInsert(_uidToObject,(void *)uidIntValue,result);
     NSMapInsert(_objectToUid,result,(void *)uidIntValue);
    }
    else
     NSLog(@"plist of class %@",[plist class]);
   }

   return result;
}

-decodeRootObject {
   NSDictionary *top=[_propertyList objectForKey:@"$top"];
   NSArray      *values=[top allValues];

   if([values count]!=1){
    NSLog(@"multiple values=%@",values);
    return nil;
   }
   else {
    NSDictionary *object=[values objectAtIndex:0];

    return [self decodeObjectForUID:integerFromCFUID(object)];
   }
}

/* ---- Secure decoding (Minkar: macOS 10.11 to 10.13) ---------------------- */

// Raises when secure decoding is on and cls is not allowed.
-(void)_checkSecureClass:(Class)cls {
   BOOL allowed=NO;

   if(!_requiresSecureCoding || _allowedClasses==nil)
    return;
   for(Class c in _allowedClasses)
    if([cls isSubclassOfClass:c]){
     allowed=YES;
     break;
    }
   if(!allowed)
    [NSException raise:NSInvalidUnarchiveOperationException
                format:@"value of class %@ was not among the allowed classes %@", cls, _allowedClasses];
   if(!([cls respondsToSelector:@selector(supportsSecureCoding)] && [cls supportsSecureCoding]))
    [NSException raise:NSInvalidUnarchiveOperationException
                format:@"class %@ does not adopt NSSecureCoding", cls];
}

-(instancetype)initForReadingFromData:(NSData *)data error:(NSError **)error {
   id plist=nil;

   @try {
    plist=[NSPropertyListReader propertyListFromData:data];
   } @catch(NSException *e) {
    plist=nil;
   }
   if(![plist isKindOfClass:[NSDictionary class]] || [plist objectForKey:@"$objects"]==nil){
    if(error!=NULL)
     *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError
       userInfo:[NSDictionary dictionaryWithObject:@"The data is not a keyed archive" forKey:NSDebugDescriptionErrorKey]];
    [self release];
    return nil;
   }
   if((self=[self initForReadingWithData:data])!=nil){
    _requiresSecureCoding=YES;
    _decodingFailurePolicy=NSDecodingFailurePolicySetErrorAndReturn;
   }
   return self;
}

-(BOOL)requiresSecureCoding { return _requiresSecureCoding; }
-(void)setRequiresSecureCoding:(BOOL)flag { _requiresSecureCoding=flag; }
-(NSDecodingFailurePolicy)decodingFailurePolicy { return _decodingFailurePolicy; }
-(void)setDecodingFailurePolicy:(NSDecodingFailurePolicy)policy { _decodingFailurePolicy=policy; }
-(NSError *)error { return [[_error retain] autorelease]; }
-(NSSet *)allowedClasses { return [[_allowedClasses retain] autorelease]; }

-(void)failWithError:(NSError *)error {
   if(_decodingFailurePolicy==NSDecodingFailurePolicyRaiseException)
    [NSException raise:NSInvalidUnarchiveOperationException format:@"%@", [error localizedDescription]];
   if(_error==nil)
    _error=[error copy];
}

-(void)_failWith:(NSException *)exception code:(NSInteger)code {
   [_error release];
   _error=[[NSError errorWithDomain:NSCocoaErrorDomain code:code
     userInfo:[NSDictionary dictionaryWithObject:[exception reason] ? [exception reason] : @"The archive could not be read"
                                          forKey:NSDebugDescriptionErrorKey]] retain];
}

// Decodes with these classes allowed (for this object and what it holds).
-(id)decodeObjectOfClasses:(NSSet *)classes forKey:(NSString *)key {
   NSSet *saved=_allowedClasses;
   id     result=nil;

   _allowedClasses=[classes retain];
   @try {
    result=[self decodeObjectForKey:key];
    if(result!=nil)
     [self _checkSecureClass:[result class]];
   } @catch(NSException *exception) {
    [_allowedClasses release];
    _allowedClasses=saved;
    if(_decodingFailurePolicy==NSDecodingFailurePolicyRaiseException)
     @throw;
    [self _failWith:exception code:NSCoderReadCorruptError];
    return nil;
   }
   [_allowedClasses release];
   _allowedClasses=saved;
   return result;
}

-(id)decodeObjectOfClass:(Class)cls forKey:(NSString *)key {
   return [self decodeObjectOfClasses:[NSSet setWithObject:cls] forKey:key];
}

-(id)decodeTopLevelObjectOfClass:(Class)cls forKey:(NSString *)key error:(NSError **)error {
   return [self decodeTopLevelObjectOfClasses:(cls!=Nil)?[NSSet setWithObject:cls]:nil
                                       forKey:key error:error];
}

-(id)decodeTopLevelObjectOfClasses:(NSSet *)classes forKey:(NSString *)key error:(NSError **)error {
   NSDecodingFailurePolicy saved=_decodingFailurePolicy;
   id result;

   _decodingFailurePolicy=NSDecodingFailurePolicySetErrorAndReturn;
   [_error release];
   _error=nil;
   result=(classes!=nil)?[self decodeObjectOfClasses:classes forKey:key]:nil;
   if(classes==nil){
    @try {
     result=[self decodeObjectForKey:key];
    } @catch(NSException *exception) {
     [self _failWith:exception code:NSCoderReadCorruptError];
     result=nil;
    }
   }
   _decodingFailurePolicy=saved;
   if(result==nil && _error==nil)
    _error=[[NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderValueNotFoundError
      userInfo:[NSDictionary dictionaryWithObject:[NSString stringWithFormat:@"No value for key %@", key]
                                           forKey:NSDebugDescriptionErrorKey]] retain];
   if(result==nil && error!=NULL)
    *error=[[_error retain] autorelease];
   return result;
}

-(id)decodeTopLevelObjectForKey:(NSString *)key error:(NSError **)error {
   return [self decodeTopLevelObjectOfClass:Nil forKey:key error:error];
}

+(id)unarchivedObjectOfClasses:(NSSet *)classes fromData:(NSData *)data error:(NSError **)error {
   NSKeyedUnarchiver *unarchiver=[[[self alloc] initForReadingFromData:data error:error] autorelease];
   id                 result;

   if(unarchiver==nil)
    return nil;
   result=[unarchiver decodeObjectOfClasses:classes forKey:@"root"];
   /* Something inside failed: the object may be incomplete, so none is
      given (the documentation: nil, and the error, when it fails). */
   if([unarchiver error]!=nil)
    result=nil;
   if(result==nil && error!=NULL)
    *error=[unarchiver error] ? [unarchiver error]
      : [NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderValueNotFoundError userInfo:nil];
   [unarchiver finishDecoding];
   return result;
}

+(id)unarchivedObjectOfClass:(Class)cls fromData:(NSData *)data error:(NSError **)error {
   return [self unarchivedObjectOfClasses:[NSSet setWithObject:cls] fromData:data error:error];
}

+(id)unarchiveTopLevelObjectWithData:(NSData *)data error:(NSError **)error {
   NSKeyedUnarchiver *unarchiver=[[[self alloc] initForReadingFromData:data error:error] autorelease];

   if(unarchiver==nil)
    return nil;
   [unarchiver setRequiresSecureCoding:NO];
   return [unarchiver decodeTopLevelObjectForKey:@"root" error:error];
}

+unarchiveObjectWithData:(NSData *)data {
   NSKeyedUnarchiver *unarchiver=[[[self alloc] initForReadingWithData:data] autorelease];

   return [unarchiver decodeRootObject];
}

+unarchiveObjectWithFile:(NSString *)path {
   NSData *data=[NSData dataWithContentsOfFile:path];

   return [self unarchiveObjectWithData:data];
}

/* Whether finishDecoding was called (kept beside the unarchiver, so its
   instance variables do not change). */
static char finishedKey;

/* The values of the object being decoded; none once decoding finished,
   as the documentation of finishDecoding says that no further values can
   be decoded then. */
static inline NSDictionary *currentValues(NSKeyedUnarchiver *self) {
   if(objc_getAssociatedObject(self,&finishedKey)!=nil)
    return nil;
   /* The documentation of NSDecodingFailurePolicySetErrorAndReturn: once
      decoding failed, further decodes give nil or zero. */
   if(self->_error!=nil && self->_decodingFailurePolicy==NSDecodingFailurePolicySetErrorAndReturn)
    return nil;
   return [self->_plistStack lastObject];
}

-(BOOL)containsValueForKey:(NSString *)key {
   return ([currentValues(self) objectForKey:key]!=nil)?YES:NO;
}

-(const uint8_t *)decodeBytesForKey:(NSString *)key returnedLength:(NSUInteger *)lengthp {
   NSData *data=[currentValues(self) objectForKey:key];

   /* Minkar: a value of another type is not read as bytes. */
   if(data!=nil && [data _cfTypeID]!=kNSCFTypeData)
    [NSException raise:@"NSKeyedUnarchiverException" format:@"Expecting data, got %@, for key=%@",[data class],key];
   if(lengthp!=NULL)
    *lengthp=[data length];

   return [data bytes];
}

static inline NSNumber *_numberForKey(NSKeyedUnarchiver *self,NSString *key){
   NSNumber *result=[currentValues(self) objectForKey:key];

   if(result==nil)
    return result;

   unsigned typeID=[result _cfTypeID];

   if(typeID==kNSCFTypeNumber || typeID==kNSCFTypeBoolean)
    return result;

   [NSException raise:@"NSKeyedUnarchiverException" format:@"Expecting number, got %@, for key=%@",result,key];
   return [NSNumber numberWithInt:0];
}

-(BOOL)decodeBoolForKey:(NSString *)key {
   NSNumber *number=_numberForKey(self,key);

   if(number==nil)
    return NO;

   return [number boolValue];
}

-(char)decodeCharForKey:(NSString *)key {
    NSNumber *number=_numberForKey(self,key);

    if(number==nil)
        return NO;

    return [number charValue];
}
-(unsigned char)decodeUnsignedCharForKey:(NSString *)key {
    NSNumber *number=_numberForKey(self,key);

    if(number==nil)
        return NO;

    return [number unsignedCharValue];
}

-(double)decodeDoubleForKey:(NSString *)key {
   NSNumber *number=_numberForKey(self,key);

   if(number==nil)
    return 0;

   return [number doubleValue];
}

-(float)decodeFloatForKey:(NSString *)key {
   NSNumber *number=_numberForKey(self,key);

   if(number==nil)
    return 0;

   return [number floatValue];
}

-(int)decodeIntForKey:(NSString *)key {
   NSNumber *number=_numberForKey(self,key);

   if(number==nil)
    return 0;
    
    return [number intValue];
}

-(NSInteger)decodeIntegerForKey:(NSString *)key {
	NSNumber *number=_numberForKey(self,key);
    
	if(number==nil)
		return 0;
    
    return [number integerValue];
}

-(short)decodeShortForKey:(NSString *)key {
    NSNumber *number=_numberForKey(self,key);

    if(number==nil)
        return 0;

    return [number shortValue];
}

-(int32_t)decodeInt32ForKey:(NSString *)key {
   NSNumber *number=_numberForKey(self,key);

   if(number==nil)
    return 0;

   return [number intValue];
}

-(int64_t)decodeInt64ForKey:(NSString *)key {
   NSNumber *number=_numberForKey(self,key);

   if(number==nil)
    return 0;

   return [number longLongValue];
}

/* Minkar: at most capacity values are written, the string is a string
   and not longer than a geometry string can be (the buffer on the stack
   is bounded by it). */
#define MAX_GEOMETRY_LENGTH 512

-(NSUInteger)decodeArrayOfFloats:(float *)result capacity:(NSUInteger)capacity forKey:(NSString *)key {
   NSString *string=[self decodeObjectForKey:key];
   NSUInteger i,length,resultLength=0;
   unichar  buffer[MAX_GEOMETRY_LENGTH];
   float   multiplier=0.10f,sign=1,exponent=0,expsign=1;
   enum {
    expectingBraceOrSpace,
    expectingBraceSpaceOrInteger,
    expectingSpaceOrInteger,
    expectingInteger,
    expectingFraction,
    expectingExponent,
    expectingCommaBraceOrSpace,
    expectingSpace
   } state=expectingBraceOrSpace;

   if(string==nil)
    return NSNotFound;
   if(![string isKindOfClass:[NSString class]] || (length=[string length])>MAX_GEOMETRY_LENGTH)
    [NSException raise:NSInvalidArgumentException format:@"Unable to parse geometry for key %@",key];

   [string getCharacters:buffer];

   for(i=0;i<length;i++){
    unichar code=buffer[i];

    /* The states that write a value, past the last one there is room for. */
    if(resultLength>=capacity && code>' ' &&
       ((state==expectingBraceSpaceOrInteger && code!='{') || state==expectingSpaceOrInteger ||
        state==expectingFraction || state==expectingExponent))
     [NSException raise:NSInvalidArgumentException format:@"Unable to parse geometry %@: more than %lu values",string,(unsigned long)capacity];

    switch(state){

     case expectingBraceOrSpace:
      if(code=='{')
       state=expectingBraceSpaceOrInteger;
      else if(code>' ')
       [NSException raise:NSInvalidArgumentException format:@"Unable to parse geometry %@, state=%d, pos=%d, code=%C",string,state,i,code];
      break;

     case expectingBraceSpaceOrInteger:
      if(code=='{'){
       state=expectingSpaceOrInteger;
       break;
      }
      // fallthru
     case expectingSpaceOrInteger:
      if(code<=' ')
       break;
      // fallthru
     case expectingInteger:
      if(code=='-')
       sign=-1;
      else if(code>='0' && code<='9')
       result[resultLength]=result[resultLength]*10+(code-'0');
      else if(code=='.'){
       multiplier=0.10f;
       state=expectingFraction;
      }
      else if(code=='e' || code=='E'){
       state=expectingExponent;
       exponent=0;
      }
      else if(code==','){
       result[resultLength++]*=sign;
       sign=1;
       state=expectingSpaceOrInteger;
      }
      else if(code=='}'){
       result[resultLength++]*=sign;
       sign=1;
       state=expectingCommaBraceOrSpace;
      }
      else if(code<=' '){
       result[resultLength++]*=sign;
       sign=1;
       state=expectingCommaBraceOrSpace;
      }
      else
       [NSException raise:NSInvalidArgumentException format:@"Unable to parse geometry %@, state=%d, pos=%d, code=%C",string,state,i,code];
      break;

     case expectingFraction:
      if(code>='0' && code<='9'){
       result[resultLength]=result[resultLength]+multiplier*(code-'0');
       multiplier/=10;
      }
      else if(code=='e' || code=='E'){
       state=expectingExponent;
       exponent=0;
      }
      else if(code==','){
       result[resultLength++]*=sign;
       sign=1;
       state=expectingSpaceOrInteger;
      }
      else if(code=='}'){
       result[resultLength++]*=sign;
       sign=1;
       state=expectingCommaBraceOrSpace;
      }
      else
       [NSException raise:NSInvalidArgumentException format:@"Unable to parse geometry %@, state=%d, pos=%d, code=%C",string,state,i,code];
      break;

     case expectingExponent:
      if(code=='+')
       break;
      if(code=='-')
       expsign=-1;
      else if(code>='0' && code<='9')
       exponent=exponent*10+(code-'0');
      else if(code==','){
       result[resultLength++]*=sign*powf(10.0f,expsign*exponent);
       sign=expsign=1;
       exponent=0;
       state=expectingSpaceOrInteger;
      }
      else if(code=='}'){
       result[resultLength++]*=sign*powf(10.0f,expsign*exponent);
       sign=expsign=1;
       exponent=0;
       state=expectingCommaBraceOrSpace;
      }
      else
       [NSException raise:NSInvalidArgumentException format:@"Unable to parse geometry %@, state=%d, pos=%d, code=%C",string,state,i,code];
      break;

     case expectingCommaBraceOrSpace:
      if(code==',')
       state=expectingBraceSpaceOrInteger;
      else if(code=='}')
       state=expectingSpace;
      else if(code>=' ')
       [NSException raise:NSInvalidArgumentException format:@"Unable to parse geometry %@, state=%d, pos=%d, code=%C",string,state,i,code];
      break;

     case expectingSpace:
      if(code>=' ')
       [NSException raise:NSInvalidArgumentException format:@"Unable to parse geometry %@, state=%d, pos=%d, code=%C",string,state,i,code];
      break;
    }
   }

   return resultLength;
}

-(NSPoint)decodePointForKey:(NSString *)key {
   float    array[4]={ 0,0,0,0 };
   [self decodeArrayOfFloats:array capacity:4 forKey:key];

   return NSMakePoint(array[0],array[1]);
}

-(NSSize)decodeSizeForKey:(NSString *)key {
   float     array[4]={ 0,0,0,0 };
   [self decodeArrayOfFloats:array capacity:4 forKey:key];

   return NSMakeSize(array[0],array[1]);
}

-(NSRect)decodeRectForKey:(NSString *)key {
   float    array[4]={ 0,0,0,0 };
   [self decodeArrayOfFloats:array capacity:4 forKey:key];

   return NSMakeRect(array[0],array[1],array[2],array[3]);
}

// NSCoder: Subclasses must override this method and provide an implementation to decode the value.
// keys of "unnamed" values seem to be incremented indexes prefixed with "$" ($0,$1,$2...)
-(void)decodeValueOfObjCType:(const char *)type at:(void *)data {
    NSString *key = [NSString stringWithFormat:@"$%u", _unnamedKeyIndex++];

    switch (*type) {
        case _C_ID: //       '@'
            *(id*)data = [[self decodeObjectForKey:key] retain];
            break;
        case _C_CLASS: //    '#'
            *(id*)data = [[self decodeObjectForKey:key] retain];
            break;
        case _C_SEL: //      ':'
            *(SEL*)data = NSSelectorFromString([self decodeObjectForKey:key]);
            break;
        case _C_CHR: //      'c'
            *(char*)data = [self decodeCharForKey:key];
            break;
        case _C_UCHR: //     'C'
            *(unsigned char*)data = [self decodeUnsignedCharForKey:key];
            break;
        case _C_SHT: //      's'
            *(short*)data = [self decodeShortForKey:key];
            break;
        case _C_USHT: //     'S'
            *(unsigned short*)data = [self decodeShortForKey:key];
            break;
        case _C_INT: //      'i'
            *(int*)data = [self decodeIntForKey:key];
            break;
        case _C_UINT: //     'I'
            *(unsigned int*)data = [self decodeIntForKey:key];
            break;
        case _C_LNG: //      'l'
            *(long*)data = [self decodeInt32ForKey:key];
            break;
        case _C_ULNG: //     'L'
            *(unsigned long*)data = [self decodeInt32ForKey:key];
            break;
        case _C_LNG_LNG: //  'q'
            *(long long*)data = [self decodeInt64ForKey:key];
            break;
        case _C_ULNG_LNG: // 'Q'
            *(unsigned long long*)data = [self decodeInt64ForKey:key];
            break;
        case _C_FLT: //      'f'
            *(float*)data = [self decodeFloatForKey:key];
            break;
        case _C_DBL: //      'd'
            *(double*)data = [self decodeDoubleForKey:key];
            break;
/*        case _C_BFLD: //     'b'
            break;*/
        case 'B':   // _C_BOOL: //     'B'  (undefined?)
            *(BOOL*)data = [self decodeBoolForKey:key];
            break;
        case _C_VOID: //     'v'
            break;
        case _C_UNDEF: //    '?'
            break;
        case _C_PTR: //      '^'
            break;
        case _C_CHARPTR: //  '*'
            *(const char**)data = [[self decodeObjectForKey:key] cString];
            break;
/*        case _C_ATOM: //     '%'
            break;
        case _C_ARY_B: //    '['
            break;
        case _C_ARY_E: //    ']'
            break;
        case _C_UNION_B: //  '('
            break;
        case _C_UNION_E: //  ')'
            break;
        case _C_STRUCT_B: // '{'
            break;
        case _C_STRUCT_E: // '}'
            break;
        case _C_VECTOR: //   '!'
            break;
        case _C_CONST: //    'r'
            break; */
        default:
            [NSException raise:@"NSKeyedUnarchiverException" format:@"Unable to decode unnamed ObjC value with unsupported type '%s'",type];
            break;
    }

    //NSUnimplementedMethod();
}

-_decodeObjectWithPropertyList:plist {
   unsigned typeID=[plist _cfTypeID];

    int backupUnnamedKeyIndex = _unnamedKeyIndex;
    _unnamedKeyIndex = 0;

    id result = nil;

    if(typeID==kNSCFTypeString || typeID==kNSCFTypeData || typeID==kNSCFTypeNumber) {
        result = plist;
    } else if(typeID==kNSCFTypeDictionary) {
        result = [self decodeObjectForUID:integerFromCFUID(plist)];
    } else if(typeID==kNSCFTypeArray){
        result=[NSMutableArray array];
        NSInteger       i,count=[plist count];

        for(i=0;i<count;i++){
            id sibling=[plist objectAtIndex:i];

            id object = [self _decodeObjectWithPropertyList:sibling];
            if (object) {
                [result addObject: object];
            }
        }
    } else if([plist isKindOfClass:[CFUID class]]) {
        result = [self decodeObjectForUID:[plist integerValue]];
    } else {
        [NSException raise:@"NSKeyedUnarchiverException" format:@"Unable to decode property list with class %@",[plist class]];
    }

    _unnamedKeyIndex = backupUnnamedKeyIndex;

    return result;
}

-decodeObjectForKey:(NSString *)key {
   id result;

   id plist=[currentValues(self) objectForKey:key];

   if(plist==nil)
    result=nil;
   else
    result=[self _decodeObjectWithPropertyList:plist];

   return result;
}


- (void)replaceObject:object withObject:replacement
{
    NSInteger uid = (NSInteger)NSMapGet(_objectToUid, object);
    id check = NSMapGet(_uidToObject, (void *)uid);

    if (check != object) {
        NSLog(@"fail %ld %p %p", uid, check, object);
    } else {
        if ([_delegate respondsToSelector:@selector(unarchiver:willReplaceObject:withObject:)]) {
            [_delegate unarchiver:self willReplaceObject:object withObject:replacement];
        }

        NSMapInsert(_uidToObject, (void *)uid, replacement);
        // Minkar: the reverse map is the object's (it went to the uid map).
        NSMapInsert(_objectToUid, replacement, (void *)uid);
    }
}


/* The documentation: the delegate is told that decoding is about to
   finish and that it finished (unarchiverWillFinish:, unarchiverDidFinish:),
   and no further values can be decoded: every key is absent after it.
   A second call does nothing. */
-(void)finishDecoding {
   if(objc_getAssociatedObject(self,&finishedKey)!=nil)
    return;
   if([_delegate respondsToSelector:@selector(unarchiverWillFinish:)])
    [_delegate unarchiverWillFinish:self];
   objc_setAssociatedObject(self,&finishedKey,[NSNumber numberWithBool:YES],OBJC_ASSOCIATION_RETAIN);
   if([_delegate respondsToSelector:@selector(unarchiverDidFinish:)])
    [_delegate unarchiverDidFinish:self];
}

-delegate {
   return _delegate;
}

-(void)setDelegate:delegate {
   _delegate=delegate;
}

+(void)setClass:(Class)class forClassName:(NSString *)className {
}

+(Class)classForClassName:(NSString *)className {
   return Nil;
}

-(void)setClass:(Class)class forClassName:(NSString *)className {
   [_nameToReplacementClass setObject:class forKey:className];
}

-(Class)classForClassName:(NSString *)className {
   return [_nameToReplacementClass objectForKey:className];
}

-(NSInteger)versionForClassName:(NSString *)className {
   return (NSInteger)NSMapGet(_classVersions,className);
}

-(NSString*)description
{
	return [NSString stringWithFormat:@"%@ %@", [super description], [_plistStack lastObject]];
}
@end
