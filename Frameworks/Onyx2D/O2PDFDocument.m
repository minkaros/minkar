/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Onyx2D/O2PDFDocument.h>

#import <Onyx2D/O2PDFPage.h>
#import <Onyx2D/O2PDFxref.h>
#import <Onyx2D/O2PDFDictionary.h>
#import <Onyx2D/O2PDFArray.h>
#import <Onyx2D/O2PDFString.h>
#import <Onyx2D/O2PDFScanner.h>

#import <objc/runtime.h>
#import <Foundation/NSHashTable.h>
#import <Foundation/NSValue.h>
#import <limits.h>
#import <stdio.h>
#import <string.h>

@implementation O2PDFDocument

-initWithData:(NSData *)data {   
   if(!O2PDFScanVersion([data bytes],[data length],&_version)){
    [self dealloc];
    return nil;
   }
   [_version retain];
   
   if(!O2PDFParse_xref(data,&_xref)){
    [self dealloc];
    return nil;
   }
   [_xref retain];
   
   return self;
}

-initWithDataProvider:(O2DataProvider *)provider {
   return [self initWithData:[provider data]];
}

-(void)dealloc{
   [_xref release];
   [super dealloc];
}

-(O2PDFxref *)xref {
   return _xref;
}

-(O2PDFDictionary *)trailer {
   return [_xref trailer];
}

-(O2PDFDictionary *)catalog {
   O2PDFDictionary *result;
   
   if(![[self trailer] getDictionaryForKey:"Root" value:&result])
    return nil;

   return result;
}

-(O2PDFDictionary *)infoDictionary {
   O2PDFDictionary *result;
   
   if(![[self trailer] getDictionaryForKey:"Info" value:&result])
    return nil;
    
   return result;
}

-(O2PDFDictionary *)encryptDictionary {
   O2PDFDictionary *result;
   
   if(![[self trailer] getDictionaryForKey:"Encrypt" value:&result])
    return nil;
    
   return result;
}

-(O2PDFDictionary *)pagesRoot {
   O2PDFDictionary *result;
   
   if(![[self catalog] getDictionaryForKey:"Pages" value:&result])
    return nil;
   
   return result;
}

/* Minkar: the pages are the leaves of the page tree, found once and kept
   with the document. /Count was taken as the number of pages as it came:
   negative it was a huge size_t, and 2^31-1 had a reader make a place
   for each of them; a Pages node among its own descendants recursed
   without end, and each page was looked for from the root, n*n/2 visits
   for a document of n pages. Each node is visited once, without
   recursion; the walk stops at a kid that is neither Page nor Pages, as
   the lookup did. */
static char O2PDFDocumentPagesKey;

static NSArray *O2PDFDocumentPages(O2PDFDocument *self){
   NSArray *result=objc_getAssociatedObject(self,&O2PDFDocumentPagesKey);

   if(result==nil){
    NSMutableArray  *pages=[NSMutableArray array];
    NSMutableArray  *kidsStack=[NSMutableArray array];
    NSMutableArray  *indexStack=[NSMutableArray array];
    NSHashTable     *visited=NSCreateHashTable(NSNonOwnedPointerHashCallBacks,0);
    O2PDFDictionary *root=[self pagesRoot];
    O2PDFArray      *kids;

    if(root!=nil && [root getArrayForKey:"Kids" value:&kids]){
     NSHashInsert(visited,root);
     [kidsStack addObject:kids];
     [indexStack addObject:[NSNumber numberWithUnsignedInteger:0]];
    }
    while([kidsStack count]>0){
     O2PDFArray      *array=[kidsStack lastObject];
     NSUInteger       i=[[indexStack lastObject] unsignedIntegerValue];
     O2PDFDictionary *check;
     const char      *type;

     if(i>=[array count]){
      [kidsStack removeLastObject];
      [indexStack removeLastObject];
      continue;
     }
     [indexStack replaceObjectAtIndex:[indexStack count]-1 withObject:[NSNumber numberWithUnsignedInteger:i+1]];

     if(![array getDictionaryAtIndex:i value:&check] || ![check getNameForKey:"Type" value:&type])
      break;
     if(strcmp(type,"Page")==0)
      [pages addObject:check];
     else if(strcmp(type,"Pages")==0){
      if(NSHashGet(visited,check)!=NULL || ![check getArrayForKey:"Kids" value:&kids])
       continue;
      NSHashInsert(visited,check);
      [kidsStack addObject:kids];
      [indexStack addObject:[NSNumber numberWithUnsignedInteger:0]];
     }
     else
      break;
    }
    NSFreeHashTable(visited);
    objc_setAssociatedObject(self,&O2PDFDocumentPagesKey,pages,OBJC_ASSOCIATION_RETAIN);
    result=pages;
   }
   return result;
}

-(int)pageCount {
   NSUInteger count=[O2PDFDocumentPages(self) count];

   return (count>INT_MAX)?INT_MAX:(int)count;
}

-(O2PDFPage *)pageAtNumber:(int)pageNumber {
   NSArray *pages=O2PDFDocumentPages(self);

   if(pageNumber<1 || (NSUInteger)pageNumber>[pages count])
    return nil;

   return [O2PDFPage pdfPageWithDocument:self pageNumber:pageNumber-1 dictionary:[pages objectAtIndex:pageNumber-1]];
}

-(void)getVersionMajor:(int *)major minor:(int *)minor {
   int         headerMajor=0,headerMinor=0,catalogMajor=0,catalogMinor=0;
   const char *name;

   if(_version!=nil){
    char buffer[8]={0};
    unsigned length=MIN([_version length],(unsigned)sizeof(buffer)-1);

    memcpy(buffer,[_version bytes],length);
    sscanf(buffer,"%d.%d",&headerMajor,&headerMinor);
   }
   if([[self catalog] getNameForKey:"Version" value:&name])
    sscanf(name,"%d.%d",&catalogMajor,&catalogMinor);
   if(catalogMajor>headerMajor || (catalogMajor==headerMajor && catalogMinor>headerMinor)){
    headerMajor=catalogMajor;
    headerMinor=catalogMinor;
   }
   if(major!=NULL) *major=headerMajor;
   if(minor!=NULL) *minor=headerMinor;
}

@end
