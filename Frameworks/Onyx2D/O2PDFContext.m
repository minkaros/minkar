/* Copyright (c) 2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Onyx2D/O2PDFContext.h>
#import <Onyx2D/O2PDFArray.h>
#import <Onyx2D/O2PDFRaw.h>
#import <Onyx2D/O2PDFDictionary.h>
#import <Onyx2D/O2PDFPage.h>
#import <Onyx2D/O2PDFContext.h>
#import <Onyx2D/O2PDFxref.h>
#import <Onyx2D/O2PDFxrefEntry.h>
#import <Onyx2D/O2PDFObject_R.h>
#import <Onyx2D/O2PDFObject_Name.h>
#import <Onyx2D/O2PDFStream.h>
#import <Onyx2D/O2PDFString.h>
#import <Onyx2D/O2Shading+PDF.h>
#import <Onyx2D/O2Image+PDF.h>
#import <Onyx2D/O2Font+PDF.h>
#import <Onyx2D/O2MutablePath.h>
#import <Onyx2D/O2Color.h>
#import <Onyx2D/O2ColorSpace+PDF.h>
#import <Onyx2D/O2GraphicsState.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSPathUtilities.h>
#import <Onyx2D/O2Exceptions.h>
#import <Onyx2D/O2ClipState.h>
#import <Onyx2D/O2ClipPhase.h>
#import <Onyx2D/O2DataConsumer.h>

const NSString *kO2PDFContextTitle=@"kO2PDFContextTitle";

@implementation O2PDFContext

-(void)clipToState:(O2ClipState *)clipState
{
}

-initWithConsumer:(O2DataConsumer *)consumer mediaBox:(const O2Rect *)mediaBox auxiliaryInfo:(NSDictionary *)auxiliaryInfo {
   [super init];

   _dataConsumer=[consumer retain];
   _fontCache=[NSMutableDictionary new];
   _objectToRef=NSCreateMapTable(NSObjectMapKeyCallBacks,NSObjectMapValueCallBacks,0);
   _indirectObjects=[NSMutableArray new];
   _indirectEntries=[NSMutableArray new];
   _nextNumber=1;
   _xref=[[O2PDFxref alloc] initWithData:nil];
   [_xref setTrailer:[O2PDFDictionary pdfDictionary]];

   [self appendCString:"%PDF-1.3\n"];

   _info=[[O2PDFDictionary pdfDictionary] retain];
   /* The document's information: the auxiliary dictionary's (CGPDFContext's
      keys), else the user and the process. */
   NSString *author=[auxiliaryInfo objectForKey:@"kCGPDFContextAuthor"];
   NSString *creator=[auxiliaryInfo objectForKey:@"kCGPDFContextCreator"];
   NSString *subject=[auxiliaryInfo objectForKey:@"kCGPDFContextSubject"];
   id        keywords=[auxiliaryInfo objectForKey:@"kCGPDFContextKeywords"];

   [_info setObjectForKey:"Author" value:[O2PDFString pdfObjectWithString:author!=nil?author:NSFullUserName()]];
   [_info setObjectForKey:"Creator" value:[O2PDFString pdfObjectWithString:creator!=nil?creator:[[NSProcessInfo processInfo] processName]]];
   [_info setObjectForKey:"Producer" value:[O2PDFString pdfObjectWithCString:"Minkar PDF context"]];
   if(subject!=nil)
    [_info setObjectForKey:"Subject" value:[O2PDFString pdfObjectWithString:subject]];
   if([keywords isKindOfClass:[NSArray class]])
    keywords=[keywords componentsJoinedByString:@", "];
   if([keywords isKindOfClass:[NSString class]])
    [_info setObjectForKey:"Keywords" value:[O2PDFString pdfObjectWithString:keywords]];
   /* The page size when a page gives none: the one given, else Letter. */
   _mediaBox=mediaBox!=NULL?*mediaBox:O2RectMake(0,0,612,792);
   [[_xref trailer] setObjectForKey:"Info" value:_info];

   _catalog=[[O2PDFDictionary pdfDictionary] retain];
   [[_xref trailer] setObjectForKey:"Root" value:_catalog];

   _pages=[[O2PDFDictionary pdfDictionary] retain];
   [_catalog setNameForKey:"Type" value:"Catalog"];
   [_catalog setObjectForKey:"Pages" value:_pages];
   [_pages setIntegerForKey:"Count" value:0];

   _kids=[[O2PDFArray pdfArray] retain];
   [_pages setNameForKey:"Type" value:"Pages"];
   [_pages setObjectForKey:"Kids" value:_kids];

   _page=nil;
   _categoryToNext=[NSMutableDictionary new];
   _contentStreamStack=[NSMutableArray new];

   NSString *title=[auxiliaryInfo objectForKey:kO2PDFContextTitle];

   if(title==nil)
    title=[auxiliaryInfo objectForKey:@"kCGPDFContextTitle"];

   if(title==nil)
    title=@"Untitled";

   [_info setObjectForKey:"Title" value:[O2PDFString pdfObjectWithString:title]];

   [self referenceForObject:_catalog];
   [self referenceForObject:_info];

   return self;
}

-(void)dealloc {
   [_dataConsumer release];
   [_fontCache release];
   NSFreeMapTable(_objectToRef);
   [_indirectObjects release];
   [_indirectEntries release];
   [_xref release];
   [_info release];
   [_catalog release];
   [_pages release];
   [_kids release];
   [_page release];
   [_categoryToNext release];
   [_textStateStack release];
   [_contentStreamStack release];
   [super dealloc];
}

-(unsigned)length {
    return _length;
}

-(BOOL)isBitmapContext
{
    return NO;
}

-(void)appendBytes:(const void *)ptr length:(unsigned)length {
    _length += length;
    O2DataConsumerPutBytes(_dataConsumer, ptr, length);
}

-(void)appendData:(NSData *)data {
    [self appendBytes:[data bytes] length:[data length]];
}

-(void)appendCString:(const char *)cString {
    [self appendBytes:cString length:strlen(cString)];
}

-(void)appendString:(NSString *)string {
   NSData *data=[string dataUsingEncoding:NSASCIIStringEncoding];
   [self appendData:data];
}

-(void)appendFormat:(NSString *)format,... {
   NSString *string;
   va_list   arguments;

   va_start(arguments,format);

   string=[[NSString alloc] initWithFormat:format arguments:arguments];
   [self appendString:string];
   [string release];

   va_end(arguments);
}

-(void)appendPDFStringWithBytes:(const void *)bytesV length:(unsigned)length toObject:(id)data {
   const unsigned char *bytes=bytesV;
   BOOL hex=NO;
   int  i;

   for(i=0;i<length;i++)
    if(bytes[i]<' ' || bytes[i]>=127 || bytes[i]=='(' || bytes[i]==')'){
     hex=YES;
     break;
    }

   if(hex){
    const char *hex="0123456789ABCDEF";
    int         i,bufCount,bufSize=256;
    char        buf[bufSize];

    [data appendBytes:"<" length:1];
    bufCount=0;
    for(i=0;i<length;i++){
     buf[bufCount++]=hex[bytes[i]>>4];
     buf[bufCount++]=hex[bytes[i]&0xF];

     if(bufCount==bufSize){
      [data appendBytes:buf length:bufCount];
      bufCount=0;
     }
    }
    [data appendBytes:buf length:bufCount];
    [data appendBytes:"> " length:2];
   }
   else {
    [data appendBytes:"(" length:1];
    [data appendBytes:bytes length:length];
    [data appendBytes:") " length:2];
   }
}

-(void)appendPDFStringWithBytes:(const void *)bytes length:(unsigned)length {
   [self appendPDFStringWithBytes:bytes length:length toObject:self];
}

-(BOOL)hasReferenceForObject:(O2PDFObject *)object {
   O2PDFObject *result=NSMapGet(_objectToRef,object);

   return (result==nil)?NO:YES;
}

-(O2PDFObject *)referenceForObject:(O2PDFObject *)object {
   O2PDFObject *result=NSMapGet(_objectToRef,object);

   if(result==nil){
    O2PDFxrefEntry *entry=[O2PDFxrefEntry xrefEntryWithPosition:0 number:_nextNumber generation:0];

    result=[O2PDFObject_R pdfObjectWithNumber:_nextNumber generation:0 xref:_xref];
    NSMapInsert(_objectToRef,object,result);

    [_xref addEntry:entry object:object];
    [_indirectObjects addObject:object];
    [_indirectEntries addObject:entry];

    _nextNumber++;
   }

   return result;
}

-(void)encodePDFObject:(O2PDFObject *)object {
   if(![object isByReference] && ![self hasReferenceForObject:object])
    [object encodeWithPDFContext:self];
   else {
    O2PDFObject *ref=[self referenceForObject:object];

    [ref encodeWithPDFContext:self];
   }
}

-(O2PDFObject *)encodeIndirectPDFObject:(O2PDFObject *)object {
   O2PDFObject *result=[self referenceForObject:object];

   return result;
}

-(void)contentWithString:(NSString *)string {
   NSData *data=[string dataUsingEncoding:NSASCIIStringEncoding];

   [[[_contentStreamStack lastObject] mutableData] appendData:data];
}

-(void)contentWithFormat:(NSString *)format,... {
   NSString *string;
   va_list   arguments;

   va_start(arguments,format);

   string=[[NSString alloc] initWithFormat:format arguments:arguments];
   [self contentWithString:string];
   [string release];

   va_end(arguments);
}

-(void)contentPDFStringWithBytes:(const void *)bytes length:(unsigned)length {
   [self appendPDFStringWithBytes:bytes length:length toObject:[[_contentStreamStack lastObject] mutableData]];
}

-(O2PDFObject *)referenceForFontWithName:(NSString *)name size:(float)size {
   return [(NSDictionary *)[_fontCache objectForKey:name] objectForKey:[NSNumber numberWithFloat:size]];
}

-(void)setReference:(O2PDFObject *)reference forFontWithName:(NSString *)name size:(float)size {
   NSMutableDictionary *sizes=[_fontCache objectForKey:name];

   if(sizes==nil){
    sizes=[NSMutableDictionary dictionary];
    [_fontCache setObject:sizes forKey:name];
   }

   [sizes setObject:reference forKey:[NSNumber numberWithFloat:size]];
}

-(O2PDFObject *)nameForResource:(O2PDFObject *)pdfObject inCategory:(const char *)categoryName {
   O2PDFDictionary *resources;
   O2PDFDictionary *category;

   if(![_page getDictionaryForKey:"Resources" value:&resources]){
    resources=[O2PDFDictionary pdfDictionary];
    [_page setObjectForKey:"Resources" value:resources];
   }

   if(![resources getDictionaryForKey:categoryName value:&category]){
    category=[O2PDFDictionary pdfDictionary];
    [resources setObjectForKey:categoryName value:category];
   }

   NSString *key=[NSString stringWithCString:categoryName encoding:NSISOLatin1StringEncoding];
   NSNumber *next=[_categoryToNext objectForKey:key];

   next=[NSNumber numberWithInt:(next==nil)?0:[next intValue]+1];
   [_categoryToNext setObject:next forKey:key];

   const char *objectName=[[NSString stringWithFormat:@"%s%d",categoryName,[next intValue]] UTF8String];
   [category setObjectForKey:objectName value:pdfObject];

    return [O2PDFObject_Name pdfObjectWithCString:objectName];
}

-(void)emitPath:(O2PathRef)path {
   int                  i,numberOfElements=O2PathNumberOfElements(path);
   const unsigned char *elements=O2PathElements(path);
   const O2Point       *points=O2PathPoints(path);
   int                  pi=0;
   O2AffineTransform    invertUserSpaceTransform=O2AffineTransformInvert(O2GStateUserSpaceTransform(O2ContextCurrentGState(self)));

   for(i=0;i<numberOfElements;i++){
    switch(elements[i]){

     case kO2PathElementMoveToPoint:{
       O2Point point=O2PointApplyAffineTransform(points[pi++],invertUserSpaceTransform);

       [self contentWithFormat:@"%@ %@ m ",O2PDFNumberString(point.x),O2PDFNumberString(point.y)];
      }
      break;

     case kO2PathElementAddLineToPoint:{
       O2Point point=O2PointApplyAffineTransform(points[pi++],invertUserSpaceTransform);

       [self contentWithFormat:@"%@ %@ l ",O2PDFNumberString(point.x),O2PDFNumberString(point.y)];
      }
      break;

     case kO2PathElementAddQuadCurveToPoint:{
       O2Point c1=O2PointApplyAffineTransform(points[pi++],invertUserSpaceTransform);
       O2Point end=O2PointApplyAffineTransform(points[pi++],invertUserSpaceTransform);

       [self contentWithFormat:@"%@ %@ %@ %@ v ",O2PDFNumberString(c1.x),O2PDFNumberString(c1.y),O2PDFNumberString(end.x),O2PDFNumberString(end.y)];
      }
      break;

     case kO2PathElementAddCurveToPoint:{
       O2Point c1=O2PointApplyAffineTransform(points[pi++],invertUserSpaceTransform);
       O2Point c2=O2PointApplyAffineTransform(points[pi++],invertUserSpaceTransform);
       O2Point end=O2PointApplyAffineTransform(points[pi++],invertUserSpaceTransform);

       [self contentWithFormat:@"%@ %@ %@ %@ %@ %@ c ",O2PDFNumberString(c1.x),O2PDFNumberString(c1.y),O2PDFNumberString(c2.x),O2PDFNumberString(c2.y),O2PDFNumberString(end.x),O2PDFNumberString(end.y)];
      }
      break;

     case kO2PathElementCloseSubpath:
      [self contentWithString:@"h "];
      break;

    }
   }
}

- (void)translateCTM:(float)x:(float)y
{
    [self contentWithFormat:@"1 0 0 1 %@ %@ cm ",O2PDFNumberString(x),O2PDFNumberString(y)];
}
- (void)scaleCTM:(float)x:(float)y
{
    [self contentWithFormat:@"%@ 0 0 %@ 0 0 cm ",O2PDFNumberString(x),O2PDFNumberString(y)];
}

-(void)emitSaveGState {
   [self contentWithString:@"q "];
}

-(void)emitRestoreGState {
   [self contentWithString:@"Q "];
}

-(void)emitCurrentGState {
  O2GState *gState=O2ContextCurrentGState(self);

  {
  const O2Float *components=O2ColorGetComponents(gState->_strokeColor);

   switch([O2ColorGetColorSpace(gState->_strokeColor) type]){

    case kO2ColorSpaceModelMonochrome:
     [self contentWithFormat:@"%@ G ",O2PDFNumberString(components[0])];
     break;

    case kO2ColorSpaceModelRGB:
     [self contentWithFormat:@"%@ %@ %@ RG ",O2PDFNumberString(components[0]),O2PDFNumberString(components[1]),O2PDFNumberString(components[2])];
     break;

    case kO2ColorSpaceModelCMYK:
     [self contentWithFormat:@"%@ %@ %@ %@ K ",O2PDFNumberString(components[0]),O2PDFNumberString(components[1]),O2PDFNumberString(components[2]),O2PDFNumberString(components[3])];
     break;

    default:
     O2UnimplementedMethod();
     break;
   }
  }

  {
   const O2Float *components=O2ColorGetComponents(gState->_fillColor);

   switch([O2ColorGetColorSpace(gState->_fillColor) type]){

    case kO2ColorSpaceModelMonochrome:
     [self contentWithFormat:@"%@ g ",O2PDFNumberString(components[0])];
     break;

    case kO2ColorSpaceModelRGB:
     [self contentWithFormat:@"%@ %@ %@ rg ",O2PDFNumberString(components[0]),O2PDFNumberString(components[1]),O2PDFNumberString(components[2])];
     break;

    case kO2ColorSpaceModelCMYK:
     [self contentWithFormat:@"%@ %@ %@ %@ k ",O2PDFNumberString(components[0]),O2PDFNumberString(components[1]),O2PDFNumberString(components[2]),O2PDFNumberString(components[3])];
     break;

    default:
     O2UnimplementedMethod();
     break;
   }
  }

   [self contentWithFormat:@"%@ Tc ",O2PDFNumberString(gState->_characterSpacing)];
   [self contentWithFormat:@"%@ w ",O2PDFNumberString(gState->_lineWidth)];
   [self contentWithFormat:@"%d J ",gState->_lineCap];
   [self contentWithFormat:@"%d j ",gState->_lineJoin];
   [self contentWithFormat:@"%@ M ",O2PDFNumberString(gState->_miterLimit)];
   int i,count=gState->_dashLengthsCount;

   [self contentWithString:@"[ "];
   for(i=0;i<count;i++)
    [self contentWithFormat:@"%@ ",O2PDFNumberString(gState->_dashLengths[i])];
   [self contentWithFormat:@"] %@ d ",O2PDFNumberString(gState->_dashPhase)];

   const char *name;

   switch(gState->_renderingIntent){

    case kO2RenderingIntentAbsoluteColorimetric:
     name="AbsoluteColorimetric";
     break;

    default:
    case kO2RenderingIntentRelativeColorimetric:
     name="RelativeColorimetric";
     break;

    case kO2RenderingIntentSaturation:
     name="Saturation";
     break;

    case kO2RenderingIntentPerceptual:
     name="Perceptual";
     break;
   }
   [self contentWithFormat:@"/%s ri ",name];

   [self contentWithFormat:@"%@ i ",O2PDFNumberString(gState->_flatness)];

   O2AffineTransform matrix=gState->_userSpaceTransform;
    [self contentWithFormat:@"%@ %@ %@ %@ %@ %@ cm ",O2PDFNumberString(matrix.a),O2PDFNumberString(matrix.b),O2PDFNumberString(matrix.c),O2PDFNumberString(matrix.d),O2PDFNumberString(matrix.tx),O2PDFNumberString(matrix.ty)];

   NSArray *clipPhases=[O2GStateClipState(gState) clipPhases];

   for(O2ClipPhase *phase in clipPhases){
    switch(O2ClipPhasePhaseType(phase)){

     case O2ClipPhaseNonZeroPath:{
       O2Path *path=O2ClipPhaseObject(phase);
       [self emitPath:path];
       [self contentWithString:@"W "];
      }
      break;

     case O2ClipPhaseEOPath:{
       O2Path *path=O2ClipPhaseObject(phase);
       [self emitPath:path];
       [self contentWithString:@"W* "];
      }
      break;

        case O2ClipPhaseMask: {
#if 0
      O2PDFObject *pdfObject=[image encodeReferenceWithContext:self];
      O2PDFObject *name=[self nameForResource:pdfObject inCategory:"XObject"];

     [self contentWithString:@"q "];
     [self translateCTM:rect.origin.x:rect.origin.y];
     [self scaleCTM:rect.size.width:rect.size.height];
     [self contentWithFormat:@"%@ Do ",name];
     [self contentWithString:@"Q "];
#endif
        }
      break;
    }
   }
}


-(void)drawPath:(O2PathDrawingMode)pathMode {
   [self emitSaveGState];
   [self emitCurrentGState]; // spool the graphic state before the actual path, because some old Adobe Software,
   [self emitPath:_path];    // e.g. AR 7 and AI CS2, complain about "Invalid operation inside a path" otherwise.

   switch(pathMode){

    case kO2PathFill:
     [self contentWithString:@"f "];
     break;

    case kO2PathEOFill:
     [self contentWithString:@"f* "];
     break;

    case kO2PathStroke:
     [self contentWithString:@"S "];
     break;

    case kO2PathFillStroke:
     [self contentWithString:@"B "];
     break;

    case kO2PathEOFillStroke:
     [self contentWithString:@"B* "];
     break;

   }
   O2PathReset(_path);
   [self emitRestoreGState];
}

-(void)showGlyphs:(const O2Glyph *)glyphs advances:(const O2Size *)advances count:(unsigned)count {
// FIXME: use advances if not null

   [self emitSaveGState];
   [self emitCurrentGState];
   [self contentWithString:@"BT "];

   O2GState *state=O2ContextCurrentGState(self);
   O2PDFObject *pdfObject=[O2GStateFont(state) encodeReferenceWithContext:self size:O2GStatePointSize(state)];
   O2PDFObject *name=[self nameForResource:pdfObject inCategory:"Font"];

   [self contentWithFormat:@"%@ %@ Tf ",name,O2PDFNumberString(O2GStatePointSize(O2ContextCurrentGState(self)))];

   O2AffineTransform matrix=O2ContextGetTextMatrix(self);
   [self contentWithFormat:@"%@ %@ %@ %@ %@ %@ Tm ",O2PDFNumberString(matrix.a),O2PDFNumberString(matrix.b),O2PDFNumberString(matrix.c),O2PDFNumberString(matrix.d),O2PDFNumberString(matrix.tx),O2PDFNumberString(matrix.ty)];

   /* Minkar: in a block of the heap, not a stack array of count (a
      PDF's string, or an app's), and zeros with no font (it left the
      array as it found it, and wrote the stack's bytes). */
   unsigned char *text=NSZoneCalloc(NULL,count+1,1);

   [O2GStateFont(O2ContextCurrentGState(self)) getMacRomanBytes:text forGlyphs:glyphs length:count];

   [self contentPDFStringWithBytes:text length:count];
   NSZoneFree(NULL,text);
   [self contentWithString:@" Tj "];

   [self contentWithString:@"ET "];
   [self emitRestoreGState];
}

-(void)drawShading:(O2Shading *)shading {
    [self emitSaveGState];
    [self emitCurrentGState];
    O2PDFObject *pdfObject=[shading encodeReferenceWithContext:self];
    O2PDFObject *name=[self nameForResource:pdfObject inCategory:"Shading"];

    [self contentWithFormat:@"%@ sh ",name];
    [self emitRestoreGState];
}

-(void)drawImage:(O2Image *)image inRect:(O2Rect)rect {
    [self emitSaveGState];

    O2PDFObject *pdfObject=[image encodeReferenceWithContext:self];
    O2PDFObject *name=[self nameForResource:pdfObject inCategory:"XObject"];
    [self emitCurrentGState];

    [self emitSaveGState];
    [self translateCTM:rect.origin.x:rect.origin.y];
    [self scaleCTM:rect.size.width:rect.size.height];
    [self contentWithFormat:@"%@ Do ",name];
    [self emitRestoreGState];

    [self emitRestoreGState];
}

-(void)drawLayer:(O2LayerRef)layer inRect:(O2Rect)rect {
}

-(void)beginPage:(const O2Rect *)mediaBox {
    O2PDFObject *stream;

    _page=[[O2PDFDictionary pdfDictionary] retain];

    [_page setNameForKey:"Type" value:"Page"];
    [_page setObjectForKey:"MediaBox" value:[O2PDFArray pdfArrayWithRect:mediaBox!=NULL?*mediaBox:_mediaBox]];

    stream=[O2PDFStream pdfStream];
    [_page setObjectForKey:"Contents" value:stream];
    [_contentStreamStack addObject:stream];

    [_page setObjectForKey:"Parent" value:[self referenceForObject:_pages]];

    [self referenceForObject:_page];
}

/* A box of the page dictionary: CFData holding a CGRect. */
static BOOL boxFromInfo(NSDictionary *info,NSString *key,O2Rect *box) {
   NSData *data=[info objectForKey:key];

   if(![data isKindOfClass:[NSData class]] || [data length]<sizeof(O2Rect))
    return NO;
   memcpy(box,[data bytes],sizeof(O2Rect));
   return YES;
}

-(void)beginPageWithInfo:(NSDictionary *)info {
   O2Rect media=_mediaBox,box;

   boxFromInfo(info,@"kCGPDFContextMediaBox",&media);
   O2ContextBeginPage(self,&media);
   static const struct { NSString *key; const char *name; } boxes[]={
    { @"kCGPDFContextCropBox","CropBox" }, { @"kCGPDFContextBleedBox","BleedBox" },
    { @"kCGPDFContextTrimBox","TrimBox" }, { @"kCGPDFContextArtBox","ArtBox" },
   };
   for(unsigned i=0;i<sizeof(boxes)/sizeof(boxes[0]);i++)
    if(boxFromInfo(info,boxes[i].key,&box))
     [_page setObjectForKey:boxes[i].name value:[O2PDFArray pdfArrayWithRect:box]];
}

-(void)addDocumentMetadata:(NSData *)metadata {
   O2PDFStream *stream=[O2PDFStream pdfStreamWithData:metadata];

   [[stream dictionary] setNameForKey:"Type" value:"Metadata"];
   [[stream dictionary] setNameForKey:"Subtype" value:"XML"];
   [_catalog setObjectForKey:"Metadata" value:[self referenceForObject:stream]];
}

-(void)internIndirectObjects {
    int i;

    for(i=0;i<[_indirectObjects count];i++){ // do not cache 'count', can grow during encoding
        O2PDFObject    *object=[_indirectObjects objectAtIndex:i];
        O2PDFxrefEntry *entry=[_indirectEntries objectAtIndex:i];
        if (![object isKindOfClass:[NSNull class]]) {
            unsigned        position=[self length];
            [entry setPosition:position];

            [self appendFormat:@"%d %d obj\n",[entry number],[entry generation]];
            [object encodeWithPDFContext:self];
            [self appendFormat:@"endobj\n"];
        }
    }
    [_indirectObjects removeAllObjects];
    [_indirectEntries removeAllObjects];
}

-(void)internIndirectObjectsExcluding:(NSArray *)array {
    int i;

    for(i=0;i<[_indirectObjects count];i++){ // do not cache 'count', can grow during encoding
        O2PDFObject    *object=[[[_indirectObjects objectAtIndex:i] retain] autorelease];
        if (![array containsObject:object]) {
            O2PDFxrefEntry *entry=[_indirectEntries objectAtIndex:i];
            [_indirectObjects replaceObjectAtIndex:i withObject:[NSNull null]];
            if (![object isKindOfClass:[NSNull class]]) {
                unsigned        position=[self length];
                [entry setPosition:position];

                [self appendFormat:@"%d %d obj\n",[entry number],[entry generation]];
                [object encodeWithPDFContext:self];
                [self appendFormat:@"endobj\n"];

                // We're done with this object
                NSMapRemove(_objectToRef,object);
            }
        }
    }
}

-(void)endPage {
   O2PDFInteger pageCount=0;

   [_contentStreamStack removeLastObject];

   [_kids addObject:_page];

   [_pages getIntegerForKey:"Count" value:&pageCount];
   pageCount++;
   [_pages setIntegerForKey:"Count" value:pageCount];

   [_page release];
   _page=nil;

   // Encode any indirect object now, so they can be released - don't encode the catalog, kids or pages now
   // else subsequent pages are not saved, because the 'Kids' array has already been encoded and we get
   // some invalid PDF
   // FIXME: The following (i.e. per page spooling) does not work as supposed. If uncommented, the generated PDF
   //        would contain the Kids object more than once, and its structure would be spoiled.
   //        Leaving this commented, deactivates per page spooling, however the final PDF will be perfectly valid.
   // [self internIndirectObjectsExcluding:[NSArray arrayWithObjects:_kids, _pages, _catalog, nil]];
}

-(void)close {
    // Encode the remaining references
    [self internIndirectObjects];
    [self encodePDFObject:(id)_xref];
    [_dataConsumer release];
    _dataConsumer=nil;
}

/* Minkar: link annotations, and the catalog's named destinations. */

/* A rect in user space as the page's default space sees it. */
static O2Rect pageRect(O2PDFContext *self,O2Rect rect) {
   O2AffineTransform ctm=O2ContextGetCTM(self);
   O2Point corners[4]={
    { rect.origin.x,rect.origin.y }, { rect.origin.x+rect.size.width,rect.origin.y },
    { rect.origin.x,rect.origin.y+rect.size.height }, { rect.origin.x+rect.size.width,rect.origin.y+rect.size.height },
   };
   O2Float minX=0,minY=0,maxX=0,maxY=0;

   for(int i=0;i<4;i++){
    O2Point p=O2PointApplyAffineTransform(corners[i],ctm);

    if(i==0 || p.x<minX) minX=p.x;
    if(i==0 || p.y<minY) minY=p.y;
    if(i==0 || p.x>maxX) maxX=p.x;
    if(i==0 || p.y>maxY) maxY=p.y;
   }
   return O2RectMake(minX,minY,maxX-minX,maxY-minY);
}

-(void)addLinkForRect:(O2Rect)rect action:(O2PDFDictionary *)action destination:(O2PDFObject *)destination {
   O2PDFDictionary *link=[O2PDFDictionary pdfDictionary];
   O2PDFArray      *annotations;
   O2PDFArray      *border=[O2PDFArray pdfArray];

   if(_page==nil)
    return;
   [link setNameForKey:"Type" value:"Annot"];
   [link setNameForKey:"Subtype" value:"Link"];
   [link setObjectForKey:"Rect" value:[O2PDFArray pdfArrayWithRect:pageRect(self,rect)]];
   [border addInteger:0];
   [border addInteger:0];
   [border addInteger:0];
   [link setObjectForKey:"Border" value:border];
   if(action!=nil)
    [link setObjectForKey:"A" value:action];
   if(destination!=nil)
    [link setObjectForKey:"Dest" value:destination];
   if(![_page getArrayForKey:"Annots" value:&annotations]){
    annotations=[O2PDFArray pdfArray];
    [_page setObjectForKey:"Annots" value:annotations];
   }
   [annotations addObject:[self referenceForObject:link]];
}

-(void)setURL:(NSURL *)url forRect:(O2Rect)rect {
   O2PDFDictionary *action=[O2PDFDictionary pdfDictionary];
   NSString        *string=[url absoluteString];

   if(string==nil)
    return;
   [action setNameForKey:"S" value:"URI"];
   [action setObjectForKey:"URI" value:[O2PDFString pdfObjectWithCString:[string UTF8String]]];
   [self addLinkForRect:rect action:action destination:nil];
}

-(void)setDestination:(NSString *)name forRect:(O2Rect)rect {
   if(name==nil)
    return;
   [self addLinkForRect:rect action:nil destination:[O2PDFString pdfObjectWithString:name]];
}

-(void)addDestination:(NSString *)name atPoint:(O2Point)point {
   O2PDFDictionary *names,*dests;
   O2PDFArray      *list,*destination=[O2PDFArray pdfArray];
   O2Point          p=O2PointApplyAffineTransform(point,O2ContextGetCTM(self));

   if(_page==nil || name==nil)
    return;
   [destination addObject:[self referenceForObject:_page]];
   [destination addObject:[O2PDFObject_Name pdfObjectWithCString:"XYZ"]];
   [destination addNumber:p.x];
   [destination addNumber:p.y];
   [destination addInteger:0];
   if(![_catalog getDictionaryForKey:"Names" value:&names]){
    names=[O2PDFDictionary pdfDictionary];
    [_catalog setObjectForKey:"Names" value:names];
   }
   if(![names getDictionaryForKey:"Dests" value:&dests]){
    dests=[O2PDFDictionary pdfDictionary];
    [names setObjectForKey:"Dests" value:dests];
   }
   if(![dests getArrayForKey:"Names" value:&list]){
    list=[O2PDFArray pdfArray];
    [dests setObjectForKey:"Names" value:list];
   }
   [list addObject:[O2PDFString pdfObjectWithString:name]];
   [list addObject:destination];
}

@end
