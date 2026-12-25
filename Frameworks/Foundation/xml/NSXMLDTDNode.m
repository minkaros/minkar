/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSXMLDTDNode.h>
#import <Foundation/NSString.h>
#import <Foundation/NSCharacterSet.h>
#import <objc/runtime.h>

@implementation NSXMLDTDNode

/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   Minkar: one markup declaration of a DTD, read as the XML 1.0
   specification writes them (section 3.2, element type declarations; 3.3,
   attribute-list declarations; 4.2, entity declarations; 4.7, notation
   declarations): the node's kind is the declaration's, its name the
   declared name, and its string value what follows the name, as written
   (an element's content model; an attribute's type and default; an internal
   entity's replacement text, its quotes left out). An external entity or a
   notation keeps its public and system identifiers, an unparsed entity its
   notation. An attribute list that declares several attributes gives the
   first one here (NSXMLDTD makes a node for each). The node's DTDKind is
   not set: no allowed source gives the numbers of NSXMLDTDNodeKind. */
static char elementNameKey;

static NSString *trimmed(NSString *string) {
   return [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

/* The next name or quoted literal at *index (the quotes left out); nil at
   the end. */
static NSString *nextToken(NSString *string,NSUInteger *index,BOOL *quoted) {
   NSUInteger length=[string length],i=*index,start;
   NSCharacterSet *space=[NSCharacterSet whitespaceAndNewlineCharacterSet];

   while(i<length && [space characterIsMember:[string characterAtIndex:i]])
    i++;
   if(i>=length){
    *index=i;
    return nil;
   }
   unichar c=[string characterAtIndex:i];
   if(c=='"' || c=='\''){
    NSRange close=[string rangeOfString:[NSString stringWithCharacters:&c length:1] options:0 range:NSMakeRange(i+1,length-i-1)];

    if(close.location==NSNotFound)
     return nil;
    if(quoted!=NULL)
     *quoted=YES;
    *index=close.location+1;
    return [string substringWithRange:NSMakeRange(i+1,close.location-i-1)];
   }
   if(c=='('){
    NSInteger depth=0;

    start=i;
    for(;i<length;i++){
     unichar d=[string characterAtIndex:i];

     if(d=='(') depth++;
     else if(d==')' && --depth==0){
      i++;
      while(i<length && ([string characterAtIndex:i]=='*' || [string characterAtIndex:i]=='+' || [string characterAtIndex:i]=='?'))
       i++;
      break;
     }
    }
    if(quoted!=NULL)
     *quoted=NO;
    *index=i;
    return [string substringWithRange:NSMakeRange(start,i-start)];
   }
   start=i;
   while(i<length && ![space characterIsMember:[string characterAtIndex:i]] && [string characterAtIndex:i]!='(')
    i++;
   if(quoted!=NULL)
    *quoted=NO;
   *index=i;
   return [string substringWithRange:NSMakeRange(start,i-start)];
}

/* An external identifier: SYSTEM "s", or PUBLIC "p" with "s" optional. */
static BOOL readExternalID(NSXMLDTDNode *node,NSString *keyword,NSString *body,NSUInteger *index) {
   NSUInteger save;
   BOOL       quoted=NO;
   NSString  *literal;

   if([keyword isEqualToString:@"SYSTEM"]){
    literal=nextToken(body,index,&quoted);
    if(literal==nil || !quoted)
     return NO;
    [node setSystemID:literal];
    return YES;
   }
   if([keyword isEqualToString:@"PUBLIC"]){
    literal=nextToken(body,index,&quoted);
    if(literal==nil || !quoted)
     return NO;
    [node setPublicID:literal];
    save=*index;
    literal=nextToken(body,index,&quoted);
    if(literal!=nil && quoted)
     [node setSystemID:literal];
    else
     *index=save;
    return YES;
   }
   return NO;
}

-initWithXMLString:(NSString *)string {
   NSString  *text=trimmed(string);
   NSString  *body,*keyword,*name,*token;
   NSUInteger index=0;
   NSXMLNodeKind kind;
   BOOL       quoted=NO;

   if(![text hasPrefix:@"<!"] || ![text hasSuffix:@">"] || [text length]<4){
    [self release];
    return nil;
   }
   body=[text substringWithRange:NSMakeRange(2,[text length]-3)];
   keyword=nextToken(body,&index,NULL);
   if([keyword isEqualToString:@"ELEMENT"])
    kind=NSXMLElementDeclarationKind;
   else if([keyword isEqualToString:@"ATTLIST"])
    kind=NSXMLAttributeDeclarationKind;
   else if([keyword isEqualToString:@"ENTITY"])
    kind=NSXMLEntityDeclarationKind;
   else if([keyword isEqualToString:@"NOTATION"])
    kind=NSXMLNotationDeclarationKind;
   else {
    [self release];
    return nil;
   }
   self=[self initWithKind:kind options:0];

   name=nextToken(body,&index,NULL);
   if(kind==NSXMLEntityDeclarationKind && [name isEqualToString:@"%"])
    name=nextToken(body,&index,NULL);	/* a parameter entity */
   if([name length]==0){
    [self release];
    return nil;
   }

   switch(kind){
    case NSXMLElementDeclarationKind:
     [self setName:name];
     [self setStringValue:trimmed([body substringFromIndex:index])];
     break;

    case NSXMLAttributeDeclarationKind: {
     NSString  *attribute=nextToken(body,&index,NULL);
     NSString  *type=nextToken(body,&index,NULL);
     NSString  *value;
     NSUInteger start=index;

     if(attribute==nil || type==nil){
      [self release];
      return nil;
     }
     if([type isEqualToString:@"NOTATION"]){
      NSString *names=nextToken(body,&index,NULL);

      type=[NSString stringWithFormat:@"NOTATION %@",(names!=nil)?names:@""];
     }
     token=nextToken(body,&index,&quoted);
     if([token isEqualToString:@"#FIXED"])
      token=nextToken(body,&index,&quoted);
     value=trimmed([body substringWithRange:NSMakeRange(start,index-start)]);
     [self setName:attribute];
     [self setStringValue:[NSString stringWithFormat:@"%@ %@",type,value]];
     objc_setAssociatedObject(self,&elementNameKey,name,OBJC_ASSOCIATION_COPY);
     break;
    }

    case NSXMLEntityDeclarationKind:
     [self setName:name];
     token=nextToken(body,&index,&quoted);
     if(token==nil){
      [self release];
      return nil;
     }
     if(quoted)
      [self setStringValue:token];
     else {
      if(!readExternalID(self,token,body,&index)){
       [self release];
       return nil;
      }
      token=nextToken(body,&index,NULL);
      if([token isEqualToString:@"NDATA"])
       [self setNotationName:nextToken(body,&index,NULL)];
     }
     break;

    case NSXMLNotationDeclarationKind:
     [self setName:name];
     if(!readExternalID(self,nextToken(body,&index,NULL),body,&index)){
      [self release];
      return nil;
     }
     break;

    default:
     break;
   }
   return self;
}

/* For NSXMLDTD: an attribute-list declaration, one node per attribute it
   declares, in order; nil when it is not one. */
+(NSArray *)_attributeDeclarationsWithXMLString:(NSString *)string {
   NSString       *text=trimmed(string);
   NSString       *body,*element;
   NSUInteger      index=0;
   NSMutableArray *result=[NSMutableArray array];

   if(![text hasPrefix:@"<!"] || ![text hasSuffix:@">"] || [text length]<4)
    return nil;
   body=[text substringWithRange:NSMakeRange(2,[text length]-3)];
   if(![nextToken(body,&index,NULL) isEqualToString:@"ATTLIST"] || (element=nextToken(body,&index,NULL))==nil)
    return nil;
   for(;;){
    NSUInteger start=index;
    NSString  *attribute=nextToken(body,&index,NULL),*type,*token;
    BOOL       quoted=NO;

    if(attribute==nil)
     break;
    type=nextToken(body,&index,NULL);
    if([type isEqualToString:@"NOTATION"])
     nextToken(body,&index,NULL);
    token=nextToken(body,&index,&quoted);
    if([token isEqualToString:@"#FIXED"])
     token=nextToken(body,&index,&quoted);
    if(type==nil || token==nil)
     return nil;
    NSXMLDTDNode *node=[[[self alloc] initWithXMLString:[NSString stringWithFormat:@"<!ATTLIST %@ %@>",element,[body substringWithRange:NSMakeRange(start,index-start)]]] autorelease];

    if(node==nil)
     return nil;
    [result addObject:node];
   }
   return result;
}

/* For NSXMLDTD: the element an attribute declaration belongs to. */
-(NSString *)_elementName {
   return objc_getAssociatedObject(self,&elementNameKey);
}

-(void)_setElementName:(NSString *)name {
   objc_setAssociatedObject(self,&elementNameKey,name,OBJC_ASSOCIATION_COPY);
}

-(void)dealloc {
   [_notationName release];
   [_publicID release];
   [_systemID release];
   [super dealloc];
}

-(NSXMLDTDNodeKind)DTDKind {
  return _dtdKind;
}

/* An entity with a system identifier is external (XML 1.0, 4.2.2). */
-(BOOL)isExternal {
   return [self kind]==NSXMLEntityDeclarationKind && _systemID!=nil;
}

-(NSString *)notationName {
   return _notationName;
}

-(NSString *)publicID {
   return _publicID;
}

-(NSString *)systemID {
   return _systemID;
}

-(void)setDTDKind:(NSXMLDTDNodeKind)kind {
   _dtdKind=kind;
}

-(void)setNotationName:(NSString *)name {
   name=[name copy];
   [_notationName release];
   _notationName=name;
}

-(void)setPublicID:(NSString *)publicID {
   publicID=[publicID copy];
   [_publicID release];
   _publicID=publicID;
}

-(void)setSystemID:(NSString *)systemID {
   systemID=[systemID copy];
   [_systemID release];
   _systemID=systemID;
}

@end
