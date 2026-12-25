/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSXMLDTD.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSXMLDTDNode.h>
#import <Foundation/NSData.h>
#import <Foundation/NSString.h>
#import <Foundation/NSCharacterSet.h>
#import <Foundation/NSError.h>
#import <Foundation/NSURL.h>
#import <Foundation/FoundationErrors.h>

@interface NSXMLDTDNode (MinkarDTD)
+(NSArray *)_attributeDeclarationsWithXMLString:(NSString *)string;
-(NSString *)_elementName;
@end

@implementation NSXMLDTD

+(NSXMLDTDNode *)predefinedEntityDeclarationForName:(NSString *)name {
   NSUnimplementedMethod();
   return nil;
}

/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   Minkar: a DTD read from its text (an external subset), as the
   documentation of initWithData:options:error: says: each markup
   declaration becomes a child (NSXMLDTDNode's initWithXMLString:, one node
   per attribute of an attribute list), and comments and processing
   instructions become comment and processing instruction nodes, in order.
   A text declaration (<?xml ...?>) at the start is not a child. Parameter
   entity references between declarations are skipped, not expanded, and
   conditional sections are not read. Text that is none of these is an
   error: nil, with NSFileReadCorruptFileError. */
static NSError *corruptError(void) {
   return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:nil];
}

/* The end of the declaration that starts at index: its closing '>', past
   quoted literals; NSNotFound when it has none. */
static NSUInteger declarationEnd(NSString *text,NSUInteger index) {
   NSUInteger length=[text length];
   unichar    quote=0;

   for(;index<length;index++){
    unichar c=[text characterAtIndex:index];

    if(quote!=0){
     if(c==quote)
      quote=0;
    }
    else if(c=='"' || c=='\'')
     quote=c;
    else if(c=='>')
     return index;
   }
   return NSNotFound;
}

/* Whether text has prefix at index. */
static BOOL startsAt(NSString *text,NSUInteger index,NSString *prefix) {
   NSUInteger length=[prefix length];

   return index+length<=[text length] && [text rangeOfString:prefix options:NSAnchoredSearch|NSLiteralSearch range:NSMakeRange(index,length)].location==index;
}

-(BOOL)_readDeclarations:(NSString *)text {
   NSUInteger      length=[text length],index=0;
   NSCharacterSet *space=[NSCharacterSet whitespaceAndNewlineCharacterSet];

   while(index<length){
    NSRange end;

    if([space characterIsMember:[text characterAtIndex:index]]){
     index++;
     continue;
    }
    if(startsAt(text,index,@"<!--")){
     end=[text rangeOfString:@"-->" options:0 range:NSMakeRange(index+4,length-index-4)];
     if(end.location==NSNotFound)
      return NO;
     [self addChild:[NSXMLNode commentWithStringValue:[text substringWithRange:NSMakeRange(index+4,end.location-index-4)]]];
     index=NSMaxRange(end);
    }
    else if(startsAt(text,index,@"<?")){
     NSString  *content;
     NSRange    nameEnd;
     NSString  *name,*value;

     end=[text rangeOfString:@"?>" options:0 range:NSMakeRange(index+2,length-index-2)];
     if(end.location==NSNotFound)
      return NO;
     content=[text substringWithRange:NSMakeRange(index+2,end.location-index-2)];
     nameEnd=[content rangeOfCharacterFromSet:space];
     name=(nameEnd.location==NSNotFound)?content:[content substringToIndex:nameEnd.location];
     value=(nameEnd.location==NSNotFound)?@"":[[content substringFromIndex:nameEnd.location] stringByTrimmingCharactersInSet:space];
     if(![name isEqualToString:@"xml"])
      [self addChild:[NSXMLNode processingInstructionWithName:name stringValue:value]];
     index=NSMaxRange(end);
    }
    else if(startsAt(text,index,@"<!")){
     NSUInteger close=declarationEnd(text,index+2);
     NSString  *declaration;

     if(close==NSNotFound)
      return NO;
     declaration=[text substringWithRange:NSMakeRange(index,close-index+1)];
     if([declaration hasPrefix:@"<!ATTLIST"]){
      NSArray *nodes=[NSXMLDTDNode _attributeDeclarationsWithXMLString:declaration];

      if(nodes==nil)
       return NO;
      for(NSXMLNode *node in nodes)
       [self addChild:node];
     }
     else {
      NSXMLDTDNode *node=[[[NSXMLDTDNode alloc] initWithXMLString:declaration] autorelease];

      if(node==nil)
       return NO;
      [self addChild:node];
     }
     index=close+1;
    }
    else if([text characterAtIndex:index]=='%'){
     end=[text rangeOfString:@";" options:0 range:NSMakeRange(index,length-index)];
     if(end.location==NSNotFound)
      return NO;
     index=NSMaxRange(end);
    }
    else
     return NO;
   }
   return YES;
}

-initWithData:(NSData *)data options:(NSUInteger)options error:(NSError **)error {
   NSString *text=nil;

   if(data!=nil){
    text=[[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
    if(text==nil)
     text=[[[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding] autorelease];
   }
   self=[self initWithKind:NSXMLDTDKind options:options];
   if(text==nil || ![self _readDeclarations:text]){
    if(error!=NULL)
     *error=corruptError();
    [self release];
    return nil;
   }
   return self;
}

/* The DTD at the URL; its system identifier is the URL. */
-initWithContentsOfURL:(NSURL *)url options:(NSUInteger)options error:(NSError **)error {
   NSData *data=(url!=nil)?[NSData dataWithContentsOfURL:url options:0 error:error]:nil;

   if(data==nil){
    if(url==nil && error!=NULL)
     *error=corruptError();
    [self release];
    return nil;
   }
   if((self=[self initWithData:data options:options error:error])!=nil)
    [self setSystemID:[url absoluteString]];
   return self;
}

-(void)dealloc {
   [_publicID release];
   [_systemID release];
   [super dealloc];
}

/* The first child of the kind with the name (and, for an attribute, of the
   element). */
-(NSXMLDTDNode *)_declarationOfKind:(NSXMLNodeKind)kind name:(NSString *)name element:(NSString *)element {
   for(NSXMLNode *node in _children)
    if([node kind]==kind && [[node name] isEqualToString:name] &&
       (element==nil || [[(id)node _elementName] isEqualToString:element]))
     return (NSXMLDTDNode *)node;
   return nil;
}

-(NSString *)publicID {
   return _publicID;
}

-(NSString *)systemID {
   return _systemID;
}

-(NSXMLDTDNode *)attributeDeclarationForName:(NSString *)attributeName elementName:(NSString *)elementName {
   return [self _declarationOfKind:NSXMLAttributeDeclarationKind name:attributeName element:elementName];
}

-(NSXMLDTDNode *)elementDeclarationForName:(NSString *)name {
   return [self _declarationOfKind:NSXMLElementDeclarationKind name:name element:nil];
}

-(NSXMLDTDNode *)entityDeclarationForName:(NSString *)name {
   return [self _declarationOfKind:NSXMLEntityDeclarationKind name:name element:nil];
}

-(NSXMLDTDNode *)notationDeclarationForName:(NSString *)name {
   return [self _declarationOfKind:NSXMLNotationDeclarationKind name:name element:nil];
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

/* Minkar: a child's parent is the DTD, as in NSXMLElement. */
-(void)setChildren:(NSArray *)children {
   for(NSXMLNode *child in _children)
    child->_parent=nil;
   [_children setArray:children];
   for(NSXMLNode *child in _children)
    child->_parent=self;
}

-(void)addChild:(NSXMLNode *)node {
   node->_parent=self;
   [_children addObject:node];
}

-(void)insertChild:(NSXMLNode *)child atIndex:(NSUInteger)index {
   child->_parent=self;
   [_children insertObject:child atIndex:index];
}

-(void)insertChildren:(NSArray *)children atIndex:(NSUInteger)index {
   NSInteger i,count=[children count];
   
   for(i=0;i<count;i++)
    [self insertChild:[children objectAtIndex:i] atIndex:index+i];
}

-(void)removeChildAtIndex:(NSUInteger)index {
   ((NSXMLNode *)[_children objectAtIndex:index])->_parent=nil;
   [_children removeObjectAtIndex:index];
}

-(void)replaceChildAtIndex:(NSUInteger)index withNode:(NSXMLNode *)node {
   ((NSXMLNode *)[_children objectAtIndex:index])->_parent=nil;
   node->_parent=self;
   [_children replaceObjectAtIndex:index withObject:node];
}

@end
