#import <Onyx2D/O2ColorSpace+PDF.h>
#import <Onyx2D/O2PDFObject_Name.h>
#import <Onyx2D/O2PDFObject_Integer.h>
#import <Onyx2D/O2PDFContext.h>
#import <Onyx2D/O2PDFArray.h>
#import <Onyx2D/O2PDFStream.h>
#import <Onyx2D/O2PDFString.h>
#import <Onyx2D/O2PDFDictionary.h>
#import <Onyx2D/O2Function+PDF.h>

/* Minkar: the family of a color space array ([/Indexed ...] and the
   like), or NULL for a name or anything else. A space's base or
   alternate is checked by family before it is read: a space naming
   itself as its base, or a chain of them, recursed without end and ran
   out of stack. With the families ISO 32000-1 allows there (8.6.6.3 for
   Indexed's base, 8.6.6.4 and 8.6.6.5 for an alternate) a space is at
   most three deep: Indexed, then Separation or DeviceN, then a device or
   CIE-based space. */
static const char *O2PDFColorSpaceFamily(O2PDFObject *object) {
   O2PDFArray *array;
   const char *family;

   if(![object checkForType:kO2PDFObjectTypeArray value:&array])
    return NULL;
   if(![array getNameAtIndex:0 value:&family])
    return NULL;
   return family;
}

static BOOL O2PDFColorSpaceFamilyIsSpecial(O2PDFObject *object,BOOL separationAllowed) {
   const char *family=O2PDFColorSpaceFamily(object);

   if(family==NULL)
    return NO;
   if(strcmp(family,"Indexed")==0 || strcmp(family,"Pattern")==0)
    return YES;
   if(!separationAllowed && (strcmp(family,"Separation")==0 || strcmp(family,"DeviceN")==0))
    return YES;
   return NO;
}

/* Minkar: a Separation or DeviceN space's tint transform (ISO 32000-1,
   8.6.6.4 and 8.6.6.5): a function of as many inputs as the space has
   components and as many outputs as its alternate space, which is a
   device or CIE-based space. The function was left uninitialized when
   the tint object was neither a dictionary nor a stream, and was used
   with no alternate space or with outputs it does not have (each tint
   is converted through a buffer of the alternate space's size). NULL
   when any of that is not so. */
static O2Function *O2ColorSpaceCreateTintTransform(O2PDFObject *tintObject,O2ColorSpaceRef alternateSpace,unsigned numberOfInputs) {
   O2Function *tintFunction=NULL;

   if(alternateSpace==NULL){
    O2PDFError(__FILE__,__LINE__,@"unable to intiialize alternateSpace");
    return NULL;
   }
   switch(O2ColorSpaceGetModel(alternateSpace)){
    case kO2ColorSpaceModelMonochrome:
    case kO2ColorSpaceModelRGB:
    case kO2ColorSpaceModelCMYK:
    case kO2ColorSpaceModelLab:
     break;
    default:
     O2PDFError(__FILE__,__LINE__,@"alternateSpace is not a device or CIE-based space");
     return NULL;
   }

   if([tintObject objectType]==kO2PDFObjectTypeDictionary)
    tintFunction=[O2Function createFunctionWithDictionary:(O2PDFDictionary *)tintObject];
   else if([tintObject objectType]==kO2PDFObjectTypeStream)
    tintFunction=[O2Function createFunctionWithStream:(O2PDFStream *)tintObject];
   else
    O2PDFError(__FILE__,__LINE__,@"tintFunction unknown type %d",[tintObject objectType]);

   if(tintFunction==NULL){
    O2PDFError(__FILE__,__LINE__,@"unable to initialize tintFunction");
    return NULL;
   }
   if([tintFunction domainCount]!=2*numberOfInputs || [tintFunction rangeCount]!=2*O2ColorSpaceGetNumberOfComponents(alternateSpace)){
    O2PDFError(__FILE__,__LINE__,@"tintFunction has %u inputs and %u outputs, not %u and %zu",[tintFunction domainCount]/2,[tintFunction rangeCount]/2,numberOfInputs,O2ColorSpaceGetNumberOfComponents(alternateSpace));
    return NULL;
   }
   return tintFunction;
}

/* Minkar: a DeviceN space's colorants, at most 32 (ISO 32000-1, C.2,
   Table C.1); its names were read into a stack array as long as the
   file's array, and a name that was not one was left uninitialized. */
#define O2PDFDeviceNMaximumColorants 32

@implementation O2ColorSpace(PDF)

-(O2PDFObject *)encodeReferenceWithContext:(O2PDFContext *)context {
   O2PDFObject *name;
   
   switch(_type){
   
    case kO2ColorSpaceModelMonochrome:
     name=[O2PDFObject_Name pdfObjectWithCString:"DeviceGray"];
     break;
     
    case kO2ColorSpaceModelRGB:
     name=[O2PDFObject_Name pdfObjectWithCString:"DeviceRGB"];
     break;

    case kO2ColorSpaceModelCMYK:
     name=[O2PDFObject_Name pdfObjectWithCString:"DeviceCMYK"];
     break;

    default:
     return nil;
   }
   
   return [context encodeIndirectPDFObject:name];
}

+(O2ColorSpaceRef)createColorSpaceFromPDFObject:(O2PDFObject *)object {
   const char  *colorSpaceName;
   O2PDFArray  *colorSpaceArray;

   if([object checkForType:kO2PDFObjectTypeName value:&colorSpaceName]){
    if(strcmp(colorSpaceName,"DeviceGray")==0)
     return O2ColorSpaceCreateDeviceGray();
    else if(strcmp(colorSpaceName,"DeviceRGB")==0)
     return O2ColorSpaceCreateDeviceRGB();
    else if(strcmp(colorSpaceName,"DeviceCMYK")==0)
     return O2ColorSpaceCreateDeviceCMYK();
    else {
     NSLog(@"does not handle color space named %s",colorSpaceName);
    }
   }
   else if([object checkForType:kO2PDFObjectTypeArray value:&colorSpaceArray]){
    const char *name;
     
    if(![colorSpaceArray getNameAtIndex:0 value:&name]){
     NSLog(@"first element of color space array is not name");
     return nil;
    }
    
    if(strcmp(name,"Indexed")==0){
     O2PDFObject    *baseObject;
     O2ColorSpaceRef baseColorSpace;
     O2PDFString    *tableString;
     O2PDFStream    *tableStream;
     int             baseNumberOfComponents;
     O2PDFInteger    hival,tableSize;

     if(![colorSpaceArray getObjectAtIndex:1 value:&baseObject]){
      NSLog(@"Indexed color space missing base");
      return nil;
     }

     if(O2PDFColorSpaceFamilyIsSpecial(baseObject,YES)){
      NSLog(@"Indexed color space base is Indexed or Pattern");
      return nil;
     }
     if((baseColorSpace=[O2ColorSpace createColorSpaceFromPDFObject:baseObject])==NULL){
      NSLog(@"Indexed color space invalid base %@",baseObject);
      return nil;
     }
     
     if(![colorSpaceArray getIntegerAtIndex:2 value:&hival]){
      NSLog(@"Indexed color space missing hival");
      return nil;
     }
     
     if(hival<0 || hival>255){
      NSLog(@"hival not in 0-255, %d",hival);
      return nil;
     }
     baseNumberOfComponents=O2ColorSpaceGetNumberOfComponents(baseColorSpace);
     tableSize=baseNumberOfComponents*(hival+1);
     
     if([colorSpaceArray getStringAtIndex:3 value:&tableString]){
      if([tableString length]!=tableSize){
       NSLog(@"lookup invalid size,string length=%d,tableSize=%d",[tableString length],tableSize);
       return nil;
      }
      return [[O2ColorSpace_indexed alloc] initWithColorSpace:baseColorSpace hival:hival bytes:(const unsigned char *)[tableString bytes]];
     }
     else if([colorSpaceArray getStreamAtIndex:3 value:&tableStream]){
      NSData *data=[tableStream data];
      
      if([data length]!=tableSize){
       NSLog(@"lookup invalid size,data length=%d,tableSize=%d",[data length],tableSize);
       return nil;
      }
      return [[O2ColorSpace_indexed alloc] initWithColorSpace:baseColorSpace hival:hival bytes:(const unsigned char *)[data bytes]];
     }
     else {
      NSLog(@"indexed color space table invalid");
     }
    }
    else if(strcmp(name,"ICCBased")==0){
     O2PDFStream     *stream;
     O2PDFDictionary *dictionary;
     O2PDFInteger     numberOfComponents;
     
     if(![colorSpaceArray getStreamAtIndex:1 value:&stream]){
      NSLog(@"second element of ICCBased color space array is not a stream");
      return nil;
     }
     dictionary=[stream dictionary];
     if(![dictionary getIntegerForKey:"N" value:&numberOfComponents]){
      NSLog(@"Required key N missing from ICCBased stream");
      return nil;
     }
     switch(numberOfComponents){

      case 1:
       return O2ColorSpaceCreateDeviceGray();
       
      case 3:
       return O2ColorSpaceCreateDeviceRGB();
       
      case 4:
       return O2ColorSpaceCreateDeviceCMYK();
       
      default:
       NSLog(@"Invalid N in ICCBased stream");
       break;
     }
     
    }
    else if(strcmp(name,"Separation")==0){
     const char  *name;
     O2PDFObject *alternateDictionary;
     O2PDFObject *tintObject;

     if(![colorSpaceArray getNameAtIndex:1 value:&name]){
      O2PDFError(__FILE__,__LINE__,@"No name available in color space %@",object);
      return nil;
     }
     
     if(![colorSpaceArray getObjectAtIndex:2 value:&alternateDictionary]){
      O2PDFError(__FILE__,__LINE__,@"No alternateSpace available in color space %@",object);
      return nil;
     }

     if(![colorSpaceArray getObjectAtIndex:3 value:&tintObject]){
      O2PDFError(__FILE__,__LINE__,@"No tintFunction available in color space %@",object);
      return nil;
     }
     
     if(O2PDFColorSpaceFamilyIsSpecial(alternateDictionary,NO)){
      O2PDFError(__FILE__,__LINE__,@"alternateSpace is a special color space");
      return nil;
     }
     O2ColorSpaceRef alternateSpace=[self createColorSpaceFromPDFObject:alternateDictionary];
     O2Function     *tintFunction=O2ColorSpaceCreateTintTransform(tintObject,alternateSpace,1);

     if(tintFunction==NULL){
      O2ColorSpaceRelease(alternateSpace);
      return nil;
     }
     
     const char *cStringNames[2];
     
     cStringNames[0]=name;
     cStringNames[1]=NULL;
     
     return O2ColorSpaceCreateDeviceN(cStringNames,alternateSpace,tintFunction);
    }
    else if(strcmp(name,"DeviceN")==0){
     O2PDFArray  *names;
     O2PDFObject *alternateDictionary;
     O2PDFObject *tintObject;

     if(![colorSpaceArray getArrayAtIndex:1 value:&names]){
      O2PDFError(__FILE__,__LINE__,@"DeviceN has no names array");
      return nil;
     }
     
     if(![colorSpaceArray getObjectAtIndex:2 value:&alternateDictionary]){
      O2PDFError(__FILE__,__LINE__,@"No alternateSpace available in color space %@",object);
      return nil;
     }

     if(![colorSpaceArray getObjectAtIndex:3 value:&tintObject]){
      O2PDFError(__FILE__,__LINE__,@"No tintFunction available in color space %@",object);
      return nil;
     }

     int         i,count=[names count];

     if(count<1 || count>O2PDFDeviceNMaximumColorants){
      O2PDFError(__FILE__,__LINE__,@"DeviceN has %d colorants",count);
      return nil;
     }

     const char *cStringNames[O2PDFDeviceNMaximumColorants+1];
     
     for(i=0;i<count;i++)
      if(![names getNameAtIndex:i value:cStringNames+i]){
       O2PDFError(__FILE__,__LINE__,@"DeviceN colorant %d is not a name",i);
       return nil;
      }
 
     cStringNames[i]=NULL;

     if(O2PDFColorSpaceFamilyIsSpecial(alternateDictionary,NO)){
      O2PDFError(__FILE__,__LINE__,@"alternateSpace is a special color space");
      return nil;
     }
     O2ColorSpaceRef alternateSpace=[self createColorSpaceFromPDFObject:alternateDictionary];
     O2Function     *tintFunction=O2ColorSpaceCreateTintTransform(tintObject,alternateSpace,count);

     if(tintFunction==NULL){
      O2ColorSpaceRelease(alternateSpace);
      return nil;
     }
 
     return O2ColorSpaceCreateDeviceN(cStringNames,alternateSpace,tintFunction);
    }
    
    else {
     O2PDFError(__FILE__,__LINE__,@"does not handle color space %@",object);
    }
   }
   else {
    O2PDFError(__FILE__,__LINE__,@"invalid color space type %@",object);
   }

   
   return nil;
}

@end

@implementation O2ColorSpace_indexed(PDF)
-(O2PDFObject *)encodeReferenceWithContext:(O2PDFContext *)context {   
   O2PDFArray *result=[O2PDFArray pdfArray];
   int         max=O2ColorSpaceGetNumberOfComponents(_base)*(_hival+1);
    
   [result addObject:[O2PDFObject_Name pdfObjectWithCString:"Indexed"]];
   [result addObject:[_base encodeReferenceWithContext:context]];
   [result addObject:[O2PDFObject_Integer pdfObjectWithInteger:_hival]];
   [result addObject:[O2PDFStream pdfStreamWithBytes:_bytes length:max]];
   
   return [context encodeIndirectPDFObject:result];
}

@end

