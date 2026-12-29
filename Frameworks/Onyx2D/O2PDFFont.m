#import "O2PDFFont.h"
#import <Onyx2D/O2PDFDictionary.h>
#import <Onyx2D/O2PDFObject_Name.h>
#import <Onyx2D/O2Font.h>
#import <Onyx2D/O2Encoding.h>
#import <Onyx2D/O2PDFArray.h>
#import "O2PDFCharWidths.h"
#import <Foundation/NSMapTable.h>
#include <stdlib.h>
#include <stdint.h>

/* The hex string at *p (<...>), as a number of up to 4 bytes; false if
   none is there. */
static BOOL nextHex(const char **p,const char *end,uint32_t *value,int *byteCount){
   const char *s=*p;
   uint32_t    result=0;
   int         digits=0;

   while(s<end && *s!='<' && *s!='[' && *s!='e')
    s++;
   if(s>=end || *s!='<')
    return NO;
   for(s++;s<end && *s!='>';s++){
    int d=(*s>='0'&&*s<='9')?*s-'0':(*s>='a'&&*s<='f')?*s-'a'+10:(*s>='A'&&*s<='F')?*s-'A'+10:-1;

    if(d>=0){
     if(digits<8)
      result=(result<<4)|d;
     digits++;
    }
   }
   *p=(s<end)?s+1:end;
   *value=result;
   *byteCount=(digits+1)/2;
   return YES;
}

/* A ToUnicode CMap's codes (one or two bytes) and their text, as a
   dictionary code -> NSString (a code may be several characters: a
   ligature's). */
static NSString *hexText(const char **p,const char *end,int *byteCount){
   const char *s=*p;
   unichar     units[64];
   int         count=0,digits=0;
   unsigned    unit=0;

   while(s<end && *s!='<')
    s++;
   if(s>=end)
    return nil;
   for(s++;s<end && *s!='>';s++){
    int d=(*s>='0'&&*s<='9')?*s-'0':(*s>='a'&&*s<='f')?*s-'a'+10:(*s>='A'&&*s<='F')?*s-'A'+10:-1;

    if(d<0)
     continue;
    unit=(unit<<4)|d;
    if(++digits%4==0 && count<64){
     units[count++]=(unichar)unit;
     unit=0;
    }
   }
   if(digits%4!=0 && count<64)
    units[count++]=(unichar)unit;   // fewer than 4 digits: one unit
   *p=(s<end)?s+1:end;
   if(byteCount!=NULL)
    *byteCount=(digits+1)/2;
   return [NSString stringWithCharacters:units length:count];
}

/* Minkar: a composite font's text (ToUnicode) for its codes (its widths,
   W, below, the same way). Its codes are looked up two bytes at a time (decodeBytes:), so
   only codes up to 0xFFFF are ever read; a later entry replaces an
   earlier one. Each entry gave each of its codes again: a range gives up
   to 65536, and a W or a CMap of 20000 ranges over the same codes (a few
   hundred KB) made over a thousand million objects. The entries are now
   collected in order and given out from the last one back, each code
   once: what a code ends with is what it ended with before. */
#define O2PDFTwoByteCodes 65536

typedef struct {
   uint32_t  low,high;
   id        value;     /* not retained: autoreleased in the same pool */
   BOOL      countsUp;  /* ToUnicode: the last unit counts up from low */
} O2PDFCodeEntry;

typedef struct {
   O2PDFCodeEntry *entries;
   size_t          count,capacity;
} O2PDFCodeEntries;

static void codeEntriesAdd(O2PDFCodeEntries *list,uint32_t low,uint32_t high,id value,BOOL countsUp){
   if(low>=O2PDFTwoByteCodes || low>high)
    return;
   if(list->count==list->capacity){
    size_t          capacity=list->capacity?list->capacity*2:64;
    O2PDFCodeEntry *entries=realloc(list->entries,capacity*sizeof(O2PDFCodeEntry));

    if(entries==NULL)
     return;
    list->entries=entries;
    list->capacity=capacity;
   }
   list->entries[list->count++]=(O2PDFCodeEntry){ low,(high<O2PDFTwoByteCodes)?high:O2PDFTwoByteCodes-1,value,countsUp };
}

/* The first code from c on that no later entry gave (O2PDFTwoByteCodes if
   none): next[] links each given code to the one after it. */
static uint32_t codeNotGiven(uint32_t *next,uint32_t c){
   uint32_t root=c;

   while(next[root]!=root)
    root=next[root];
   while(next[c]!=root){
    uint32_t after=next[c];

    next[c]=root;
    c=after;
   }
   return root;
}

static void codeEntriesGiveOut(O2PDFCodeEntries *list,NSMutableDictionary *result){
   uint32_t *next=malloc((O2PDFTwoByteCodes+1)*sizeof(uint32_t));

   if(next!=NULL){
    for(uint32_t c=0;c<=O2PDFTwoByteCodes;c++)
     next[c]=c;
    for(size_t i=list->count;i-->0;){
     O2PDFCodeEntry *entry=list->entries+i;

     for(uint32_t c=codeNotGiven(next,entry->low);c<=entry->high;c=codeNotGiven(next,c+1)){
      id value=entry->value;

      if(entry->countsUp){
       NSMutableString *text=[NSMutableString stringWithString:value];
       unichar          last=[value characterAtIndex:[value length]-1]+(unichar)(c-entry->low);

       [text replaceCharactersInRange:NSMakeRange([text length]-1,1) withString:[NSString stringWithCharacters:&last length:1]];
       value=text;
      }
      [result setObject:value forKey:[NSNumber numberWithUnsignedInt:c]];
      next[c]=c+1;
     }
    }
    free(next);
   }
   free(list->entries);
   list->entries=NULL;
   list->count=list->capacity=0;
}

static NSMutableDictionary *O2PDFParseToUnicodeTable(NSData *data){
   const char          *bytes=[data bytes],*end=bytes+[data length],*p=bytes;
   NSMutableDictionary *result=[NSMutableDictionary dictionary];
   O2PDFCodeEntries     entries={ NULL,0,0 };

   while(p<end){
    const char *bfchar=strnstr(p,"beginbfchar",end-p),*bfrange=strnstr(p,"beginbfrange",end-p);
    const char *section=(bfchar && (!bfrange || bfchar<bfrange))?bfchar:bfrange;
    const char *stop;

    if(section==NULL)
     break;
    stop=strnstr(section,(section==bfchar)?"endbfchar":"endbfrange",end-section);
    stop=stop?stop:end;
    p=section+((section==bfchar)?11:12);
    for(;;){
     uint32_t code,high;
     int      codeBytes,highBytes,valueBytes;
     NSString *value;

     if(!nextHex(&p,stop,&code,&codeBytes))
      break;
     if(section==bfchar){
      if((value=hexText(&p,stop,&valueBytes))==nil)
       break;
      codeEntriesAdd(&entries,code,code,value,NO);
      continue;
     }
     if(!nextHex(&p,stop,&high,&highBytes))
      break;
     while(p<stop && (*p==' '||*p=='\n'||*p=='\r'||*p=='\t'))
      p++;
     if(p<stop && *p=='['){
      for(uint32_t c=code;c<=high && (value=hexText(&p,stop,&valueBytes))!=nil;c++)
       codeEntriesAdd(&entries,c,c,value,NO);
      while(p<stop && *p!=']')
       p++;
      if(p<stop)
       p++;
     }
     else {
      if((value=hexText(&p,stop,&valueBytes))==nil || [value length]==0)
       break;
      /* The last character counts up through the range (at most 65536
         codes from the first, as before). */
      if(high>=code)
       codeEntriesAdd(&entries,code,(high-code<O2PDFTwoByteCodes)?high:code+(O2PDFTwoByteCodes-1),value,YES);
     }
    }
    p=stop;
   }
   codeEntriesGiveOut(&entries,result);
   return result;
}

/* A ToUnicode CMap's one-byte codes into unicode (the first UTF-16 unit of
   each); YES if any was. */
static BOOL O2PDFParseToUnicode(NSData *data,unichar *unicode){
   const char *bytes=[data bytes],*end=bytes+[data length],*p=bytes;
   BOOL        mapped=NO;

   while(p<end){
    const char *bfchar=strnstr(p,"beginbfchar",end-p),*bfrange=strnstr(p,"beginbfrange",end-p);
    const char *section=(bfchar && (!bfrange || bfchar<bfrange))?bfchar:bfrange;

    if(section==NULL)
     break;
    if(section==bfchar){
     const char *stop=strnstr(section,"endbfchar",end-section);

     p=section+11;
     stop=stop?stop:end;
     for(;;){
      uint32_t code,value;
      int      codeBytes,valueBytes;

      if(!nextHex(&p,stop,&code,&codeBytes) || !nextHex(&p,stop,&value,&valueBytes))
       break;
      if(codeBytes==1 && code<256){
       unicode[code]=(valueBytes>2)?(unichar)(value>>((valueBytes-2)*8)):(unichar)value;
       mapped=YES;
      }
     }
     p=stop;
    }
    else {
     const char *stop=strnstr(section,"endbfrange",end-section);

     p=section+12;
     stop=stop?stop:end;
     for(;;){
      uint32_t low,high,value;
      int      lowBytes,highBytes,valueBytes;

      if(!nextHex(&p,stop,&low,&lowBytes) || !nextHex(&p,stop,&high,&highBytes))
       break;
      while(p<stop && (*p==' '||*p=='\n'||*p=='\r'||*p=='\t'))
       p++;
      if(p<stop && *p=='['){
       /* One destination string per code. */
       for(uint32_t code=low;code<=high && nextHex(&p,stop,&value,&valueBytes);code++)
        if(lowBytes==1 && code<256){
         unicode[code]=(unichar)value;
         mapped=YES;
        }
       while(p<stop && *p!=']')
        p++;
       if(p<stop)
        p++;
      }
      else if(nextHex(&p,stop,&value,&valueBytes)){
       if(valueBytes>2)
        value>>=(valueBytes-2)*8;
       for(uint32_t code=low;code<=high && code<256;code++)
        if(lowBytes==1){
         unicode[code]=(unichar)(value+(code-low));
         mapped=YES;
        }
      }
      else
       break;
     }
     p=stop;
    }
   }
   return mapped;
}

/* Minkar: W's widths (PDF 1.7, 9.7.4.3): "c [w1 w2 ...]" gives codes from
   c on, one a number; "c1 c2 w" gives c1 to c2 one width (at most 65536
   codes from c1, as before). A later entry replaces an earlier one, and
   an element that is not a number gives no width: the code keeps an
   earlier entry's. Only codes up to 0xFFFF are looked up. A list may be
   named by many entries through a reference ("/W [0 9 0 R 0 9 0 R ...]",
   9 0 obj a list of 65536 numbers): each entry went through the whole
   list again, and 20000 of them (a few hundred KB) went through over a
   thousand million elements. Each list is now read once, into a bit for
   each element that is a number, and the entries, from the last back,
   take 64 codes at a time those their list has a number for and no later
   entry gave: at most 1024 words an entry. */
typedef struct {
   O2PDFArray *list;      /* nil: a range of one width */
   size_t      listIndex;
   int64_t     delta;     /* the list's element for code c is c + delta */
   uint32_t    low,high;  /* within 0..0xFFFF */
   O2PDFReal   width;
} O2PDFWidthEntry;

typedef struct {
   O2PDFArray *list;
   uint64_t   *numbers;   /* a bit for each element that is a number */
   int64_t     count;
} O2PDFWidthList;

/* 64 bits of a list's numbers from element start on (0 outside it). */
static uint64_t widthListBits(const O2PDFWidthList *list,int64_t start){
   int64_t  words=(list->count+63)/64;
   uint64_t low,high;

   if(start<=-64 || start>=list->count)
    return 0;
   if(start<0)
    return list->numbers[0]<<(-start);
   low=list->numbers[start>>6]>>(start&63);
   high=((start&63)!=0 && (start>>6)+1<words)?list->numbers[(start>>6)+1]<<(64-(start&63)):0;
   return low|high;
}

static void O2PDFReadWidths(O2PDFArray *w,NSMutableDictionary *result){
   unsigned         i=0,count=[w count];
   O2PDFWidthEntry *entries=NULL;
   O2PDFWidthList  *lists=NULL;
   size_t           entryCount=0,listCount=0;
   uint64_t        *notGiven;
   NSMapTable      *seen;

   if(count==0)
    return;
   seen=NSCreateMapTable(NSNonOwnedPointerMapKeyCallBacks,NSIntegerMapValueCallBacks,0);
   /* At most one entry for each two elements of W, one list for each. */
   entries=calloc(count/2+1,sizeof(O2PDFWidthEntry));
   lists=calloc(count/2+1,sizeof(O2PDFWidthList));
   notGiven=malloc((O2PDFTwoByteCodes/64)*sizeof(uint64_t));
   if(entries==NULL || lists==NULL || notGiven==NULL)
    goto done;

   while(i<count){
    O2PDFInteger first,last;
    O2PDFArray  *list;
    O2PDFReal    width;

    if(![w getIntegerAtIndex:i value:&first])
     break;
    if([w getArrayAtIndex:i+1 value:&list]){
     /* Code (unsigned)first+k is element k, as before (the sum wraps). */
     uint32_t base=(uint32_t)first;
     int64_t  delta=(base<O2PDFTwoByteCodes)?-(int64_t)base:(int64_t)(UINT64_C(4294967296)-base);
     int64_t  elements=[list count],low=(delta<0)?-delta:0,high=elements-1-delta;
     size_t   l;

     if(high>O2PDFTwoByteCodes-1)
      high=O2PDFTwoByteCodes-1;
     if(elements>0 && low<=high){
      /* The map holds each list's index plus one. */
      l=(size_t)NSMapGet(seen,list);
      if(l!=0)
       l--;
      else {
       l=listCount;
       lists[l].list=list;
       lists[l].count=elements;
       if((lists[l].numbers=calloc((size_t)(elements+63)/64,sizeof(uint64_t)))==NULL)
        break;
       for(int64_t k=0;k<elements;k++)
        if([list getNumberAtIndex:(unsigned)k value:&width])
         lists[l].numbers[k>>6]|=UINT64_C(1)<<(k&63);
       listCount++;
       NSMapInsert(seen,list,(void *)(uintptr_t)listCount);
      }
      entries[entryCount++]=(O2PDFWidthEntry){ lists[l].list,l,delta,(uint32_t)low,(uint32_t)high,0 };
     }
     i+=2;
    }
    else if([w getIntegerAtIndex:i+1 value:&last] && [w getNumberAtIndex:i+2 value:&width]){
     /* CIDs first to last, at most 65536 of them, as before; the
        negative ones were never looked up. */
     int64_t low=(first<0)?0:first,high=((int64_t)last<(int64_t)first+65535)?last:(int64_t)first+65535;

     if(high>O2PDFTwoByteCodes-1)
      high=O2PDFTwoByteCodes-1;
     if(low<=high)
      entries[entryCount++]=(O2PDFWidthEntry){ nil,0,0,(uint32_t)low,(uint32_t)high,width };
     i+=3;
    }
    else
     break;
   }

   for(size_t c=0;c<O2PDFTwoByteCodes/64;c++)
    notGiven[c]=~UINT64_C(0);
   for(size_t e=entryCount;e-->0;){
    O2PDFWidthEntry *entry=entries+e;
    O2PDFWidthList  *list=NULL;
    NSNumber        *rangeWidth=nil;

    if(entry->list!=nil)
     list=lists+entry->listIndex;
    else
     rangeWidth=[NSNumber numberWithDouble:entry->width/1000.0];
    for(uint32_t word=entry->low/64;word<=entry->high/64;word++){
     uint32_t first=word*64,from=(entry->low>first)?entry->low-first:0,to=(entry->high<first+63)?entry->high-first:63;
     uint64_t mask=((to==63)?~UINT64_C(0):((UINT64_C(1)<<(to+1))-1))&~((UINT64_C(1)<<from)-1);
     uint64_t take;

     if(list!=NULL)
      mask&=widthListBits(list,(int64_t)first+entry->delta);
     take=notGiven[word]&mask;
     notGiven[word]&=~take;
     for(;take!=0;take&=take-1){
      uint32_t  code=first+(uint32_t)__builtin_ctzll(take);
      O2PDFReal width=0;

      if(list!=NULL)
       [list->list getNumberAtIndex:(unsigned)(code+entry->delta) value:&width];
      [result setObject:(list!=NULL)?[NSNumber numberWithDouble:width/1000.0]:rangeWidth forKey:[NSNumber numberWithUnsignedInt:code]];
     }
    }
   }

done:
   for(size_t l=0;l<listCount;l++)
    free(lists[l].numbers);
   free(lists);
   free(entries);
   free(notGiven);
   NSFreeMapTable(seen);
}

/* Minkar: a font's name as a string, never nil. A PDF name is bytes,
   read as UTF-8 (PDF 1.7, 7.3.5); a name that is not UTF-8 gave nil, and
   a font made with a nil name ended the app. Latin-1 reads any bytes. */
static NSString *O2PDFFontNameString(const char *name) {
   NSString *result=nil;

   if(name!=NULL){
    result=[NSString stringWithCString:name encoding:NSUTF8StringEncoding];
    if(result==nil)
     result=[NSString stringWithCString:name encoding:NSISOLatin1StringEncoding];
   }
   return (result!=nil)?result:@"Inter";
}

@implementation O2PDFFont

/* Minkar: a composite font (PDF 1.7, 9.7): its descendant CIDFont's
   embedded font (FontFile2, FontFile3) or one named by BaseFont, W and DW,
   CIDToGIDMap; Identity-H and Identity-V codes (other CMaps are read as
   Identity). */
-initCompositeWithDictionary:(O2PDFDictionary *)dictionary toUnicode:(O2PDFStream *)toUnicode {
   O2PDFArray      *descendants,*w;
   O2PDFDictionary *cidFont=nil,*descriptor;
   O2PDFStream     *fontFile=nil,*map;
   const char      *encodingName=NULL,*mapName=NULL,*baseFont=NULL;
   O2PDFReal        dw=1000;

   _composite=YES;
   _cidWidths=[[NSMutableDictionary alloc] init];
   if([dictionary getNameForKey:"Encoding" value:&encodingName])
    _vertical=(strcmp(encodingName,"Identity-V")==0);
   if([dictionary getArrayForKey:"DescendantFonts" value:&descendants])
    [descendants getDictionaryAtIndex:0 value:&cidFont];
   if(![cidFont getNameForKey:"BaseFont" value:&baseFont] && ![dictionary getNameForKey:"BaseFont" value:&baseFont])
    baseFont="Inter";
   _baseFont=baseFont;
   [cidFont getNumberForKey:"DW" value:&dw];
   _defaultWidth=dw/1000.0;
   if([cidFont getArrayForKey:"W" value:&w])
    O2PDFReadWidths(w,_cidWidths);
   if([cidFont getStreamForKey:"CIDToGIDMap" value:&map])
    _cidToGID=[[map data] retain];
   else if([cidFont getNameForKey:"CIDToGIDMap" value:&mapName])
    _cidToGID=nil;      /* Identity */
   if([cidFont getDictionaryForKey:"FontDescriptor" value:&descriptor] &&
      ([descriptor getStreamForKey:"FontFile2" value:&fontFile] || [descriptor getStreamForKey:"FontFile3" value:&fontFile] ||
       [descriptor getStreamForKey:"FontFile" value:&fontFile])){
    NSData *data=[fontFile data];

    if(data!=nil){
     O2DataProviderRef provider=O2DataProviderCreateWithCFData((CFDataRef)data);

     _resourceFont=O2FontCreateWithDataProvider(provider);
     O2DataProviderRelease(provider);
    }
   }
   _embedded=(_resourceFont!=nil);
   _graphicsFont=_embedded?[_resourceFont retain]:O2FontCreateWithFontName(O2PDFFontNameString(_baseFont));
   if(toUnicode!=nil)
    _toUnicode=[O2PDFParseToUnicodeTable([toUnicode data]) retain];
   return self;
}

-(BOOL)isComposite {
   return _composite;
}

-(unsigned)decodeBytes:(const uint8_t *)bytes length:(unsigned)length codes:(unsigned *)codes glyphs:(O2Glyph *)glyphs widths:(O2Float *)widths {
   unsigned count=0;

   for(unsigned i=0;i+1<length;i+=2,count++){
    unsigned  cid=(bytes[i]<<8)|bytes[i+1];
    NSNumber *width=[_cidWidths objectForKey:[NSNumber numberWithUnsignedInt:cid]];
    O2Glyph   glyph=cid;

    if(_cidToGID!=nil)
     glyph=(2*cid+1<[_cidToGID length])?((((const uint8_t *)[_cidToGID bytes])[2*cid]<<8)|((const uint8_t *)[_cidToGID bytes])[2*cid+1]):0;
    if(!_embedded){
     /* A font named, not embedded: the stand-in's glyph for the code's
        text. */
     NSString *text=[self unicodeForCode:cid];
     unichar   c=([text length]>0)?[text characterAtIndex:0]:0;

     glyph=(c!=0)?[_graphicsFont glyphForCharacter:c]:0;
    }
    codes[count]=cid;
    glyphs[count]=glyph;
    widths[count]=(width!=nil)?[width doubleValue]:_defaultWidth;
   }
   return count;
}

-(NSString *)unicodeForCode:(unsigned)code {
   NSString *text=[_toUnicode objectForKey:[NSNumber numberWithUnsignedInt:code]];

   if(text!=nil || _composite)
    return text;
   if(code<256 && _encoding!=nil){
    uint16_t unicode;
    uint8_t  byte=code;

    O2EncodingGetUnicodeForBytes(_encoding,&unicode,&byte,1);
    return unicode?[NSString stringWithCharacters:&unicode length:1]:nil;
   }
   return nil;
}

static inline O2TextEncoding textEncodingWithName(const char *name){
   if(strcmp(name,"MacRomanEncoding")==0)
    return kO2EncodingMacRoman;
   else if(strcmp(name,"MacExpertEncoding")==0)
    return kO2EncodingMacExpert;
   else if(strcmp(name,"WinAnsiEncoding")==0)
    return kO2EncodingWinAnsi;
   else {
    /* A composite font's CMap (Identity-H...) is read by its own code. */
    if(strncmp(name,"Identity",8)!=0)
     O2PDFError(__FILE__,__LINE__,@"Unknown encoding %s",name);
    return kO2EncodingMacRoman;
   }
}

-initWithPDFDictionary:(O2PDFDictionary *)dictionary {
   const char      *name;
   const char      *subtype;
   O2PDFInteger     firstChar=-1;
   O2PDFInteger     lastChar=-1;
   O2PDFArray      *widthsArray=NULL;
   O2PDFDictionary *fontDescriptor=NULL;
   O2PDFObject     *encoding=NULL;
   O2PDFStream     *toUnicode=NULL;
   O2TextEncoding   textEncoding=0;
   O2Float          missingWidth=0;
   const char      *fontName=NULL;
   O2PDFArray      *differences=NULL;

   _baseFont="Inter";
      
   if([dictionary getNameForKey:"Type" value:&name])
    if(strcmp(name,"Font")!=0){
     O2PDFError(__FILE__,__LINE__,@"Type dictionary in Font resource is wrong %s",name);
     return nil;
    }

   if(![dictionary getNameForKey:"Subtype" value:&subtype]){
    O2PDFError(__FILE__,__LINE__,@"Font dictionary does not contain Subtype");
    return nil;
   }
   
   if(![dictionary getIntegerForKey:"FirstChar" value:&firstChar]){

   }
   if(![dictionary getIntegerForKey:"LastChar" value:&lastChar]){

   }
   
   if([dictionary getDictionaryForKey:"FontDescriptor" value:&fontDescriptor]){
    [fontDescriptor getNumberForKey:"MissingWidth" value:&missingWidth];
     
    [fontDescriptor getNameForKey:"FontName" value:&fontName];
    
    O2PDFStream *fontStream=NULL;
    
    if([fontDescriptor getStreamForKey:"FontFile" value:&fontStream]){
     NSData *data=[fontStream data];

     if(data==nil)
      O2PDFError(__FILE__,__LINE__,@"No data on FontFile stream");
     else {
      O2DataProviderRef provider=O2DataProviderCreateWithCFData((CFDataRef)data);
      _resourceFont=O2FontCreateWithDataProvider(provider);
            
      O2DataProviderRelease(provider);
     }
    }
    else if([fontDescriptor getStreamForKey:"FontFile2" value:&fontStream]){
     NSData *data=[fontStream data];

     if(data==nil)
      O2PDFError(__FILE__,__LINE__,@"No data on FontFile2 stream");
     else {
      O2DataProviderRef provider=O2DataProviderCreateWithCFData((CFDataRef)data);
      _resourceFont=O2FontCreateWithDataProvider(provider);
            
      O2DataProviderRelease(provider);
     }
    }
    else if([fontDescriptor getStreamForKey:"FontFile3" value:&fontStream]){
     O2PDFDictionary *streamDictionary=[fontStream dictionary];
     NSData          *data=[fontStream data];
     const char      *name;
     
     if(![streamDictionary getNameForKey:"Subtype" value:&name]){
      O2PDFError(__FILE__,__LINE__,@"No Subtype on FontFile3 stream");
     }
          
     if(data==nil)
      O2PDFError(__FILE__,__LINE__,@"No data on FontFile3 stream");
     else {
      O2DataProviderRef provider=O2DataProviderCreateWithCFData((CFDataRef)data);
      _resourceFont=O2FontCreateWithDataProvider(provider);
            
      O2DataProviderRelease(provider);
     }
    }
    
   }

   if([dictionary getArrayForKey:"Widths" value:&widthsArray])
    _pdfCharWidths=[[O2PDFCharWidths alloc] initWithArray:widthsArray firstChar:firstChar lastChar:lastChar missingWidth:missingWidth];
   
   
   if([dictionary getObjectForKey:"Encoding" value:&encoding]){
    if([encoding objectType]==kO2PDFObjectTypeName){
     const char *name=[(O2PDFObject_Name *)encoding name];
     
     textEncoding=textEncodingWithName(name);
    }
    else if([encoding objectType]==kO2PDFObjectTypeDictionary){
     O2PDFDictionary *encodingDictionary=(O2PDFDictionary *)encoding;
     const char *baseEncoding=NULL;
     
     if([encodingDictionary getNameForKey:"BaseEncoding" value:&baseEncoding])
     textEncoding=textEncodingWithName(baseEncoding);
     
     [encodingDictionary getArrayForKey:"Differences" value:&differences];     
    }
    else {
     O2PDFError(__FILE__,__LINE__,@"encoding dictionary is wrong type = %d",[encoding objectType]);
    } 
   }
   
   if(![dictionary getStreamForKey:"ToUnicode" value:&toUnicode]){
   }
   
   if(strcmp(subtype,"Type0")==0){
    /* Minkar: a composite font. */
    return [self initCompositeWithDictionary:dictionary toUnicode:toUnicode];
   }
   else if(strcmp(subtype,"Type1")==0) {
   
    if(![dictionary getNameForKey:"BaseFont" value:&_baseFont]){
     O2PDFError(__FILE__,__LINE__,@"No BaseFont present");
     return nil;
    }
   }
   else if(strcmp(subtype,"MMType1")==0){
    O2PDFError(__FILE__,__LINE__,@"Font subtype %s unimplemented",subtype);
   }
   else if(strcmp(subtype,"Type3")==0){
    O2PDFError(__FILE__,__LINE__,@"Font subtype %s unimplemented",subtype);
   }
   else if(strcmp(subtype,"TrueType")==0){
       
    if(![dictionary getNameForKey:"BaseFont" value:&_baseFont]){
     O2PDFError(__FILE__,__LINE__,@"TrueType font dictionary does not have BaseFont");
     return nil;
    }
   }
   else if(strcmp(subtype,"CIDFontType0")==0){
    O2PDFError(__FILE__,__LINE__,@"Font subtype %s unimplemented",subtype);
   }
   else if(strcmp(subtype,"CIDFontType2")==0){
    O2PDFError(__FILE__,__LINE__,@"Font subtype %s unimplemented",subtype);
   }
   else {
    O2PDFError(__FILE__,__LINE__,@"Font subtype %s unimplemented",subtype);
   }
   
   if(_resourceFont!=nil)
    _graphicsFont=[_resourceFont retain];
   else
    _graphicsFont=O2FontCreateWithFontName(O2PDFFontNameString(_baseFont));
    
   _encoding=[_graphicsFont createEncodingForTextEncoding:textEncoding];
   
   if(differences!=NULL){
    O2MutableEncoding *newEncoding=[_encoding mutableCopy];
    int i,count=[differences count];
    O2PDFInteger currentIndex=0;
    
    for(i=0;i<count;i++){
     O2PDFObject *check=[differences objectAtIndex:i];
     const char  *name;
     
     if([check checkForType:kO2PDFObjectTypeInteger value:&currentIndex])
      ;
     else if([check checkForType:kO2PDFObjectTypeName value:&name]){
      NSString *string=[[NSString alloc] initWithCString:name];
      
      O2Glyph glyph=O2FontGetGlyphWithGlyphName(_graphicsFont,(CFStringRef)string);
      uint16_t unicode=O2FontUnicodeForGlyphName((CFStringRef)string);
      
      [newEncoding setGlyph:glyph unicode:unicode atIndex:currentIndex];
      
      currentIndex++;
     }
     else {
      O2PDFError(__FILE__,__LINE__,@"Invalid type (%d) in PDF font differences array",[check objectType]);
     }
    }
    [_encoding release];
    _encoding=newEncoding;
   }

   /* Minkar: a ToUnicode CMap's characters (bfchar and bfrange, one-byte
      codes) are the codes' text, over the encoding's. */
   if(toUnicode!=NULL){
    unichar unicode[256];
    BOOL    mapped=NO;

    [_encoding getUnicode:unicode];
    mapped=O2PDFParseToUnicode([toUnicode data],unicode);
    _toUnicode=[O2PDFParseToUnicodeTable([toUnicode data]) retain];
    if(mapped){
     O2Glyph            glyphs[256];
     O2MutableEncoding *newEncoding=[_encoding mutableCopy];

     [_encoding getGlyphs:glyphs];
     for(int code=0;code<256;code++)
      [newEncoding setGlyph:glyphs[code] unicode:unicode[code] atIndex:code];
     [_encoding release];
     _encoding=newEncoding;
    }
   }
   
   return self;
}

-(void)dealloc {
   [_info release];
   [_resourceFont release];
   [_graphicsFont release];
   [_encoding release];
   [_pdfCharWidths release];
   [_cidWidths release];
   [_cidToGID release];
   [_toUnicode release];
   [super dealloc];
}

+(O2PDFFont *)createWithPDFDictionary:(O2PDFDictionary *)info {
   return [[self alloc] initWithPDFDictionary:info];
}

-(O2PDFObject *)realObject {
   return self;
}

-(O2PDFObjectType)objectType {
   return O2PDFObjectTypeCached;
}

-(O2Encoding *)encoding {
   return _encoding;
}

-(O2PDFCharWidths *)pdfCharWidths {
   return _pdfCharWidths;
}

-(O2Font *)graphicsFont {
   return _graphicsFont;
}

@end

