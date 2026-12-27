/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSColor.h>
#import <AppKit/NSCell.h>
#import <AppKit/NSColor_catalog.h>
#import <AppKit/NSColor_CGColor.h>
#import <AppKit/NSColorSpace.h>
#import <AppKit/conversions.h>
#import <AppKit/NSColorList.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSBezierPath.h>

#import <AppKit/NSGraphics.h>
#import <CoreImage/CIColor.h>
#import <AppKit/NSGraphicsContext.h>

#import <AppKit/NSPasteboard.h>
#import <Foundation/NSKeyedArchiver.h>
#import <objc/runtime.h>
#include <stdlib.h>
#include <string.h>
#import "../NSAppKitSecureDecoding.h"

@interface NSColor_catalog (NSSecureDecoding)
+(NSColor *)colorWithCatalogName:(NSString *)catalogName colorName:(NSString *)colorName color:(NSColor *)color;
@end

@interface NSColor(private)
-(NSString *)catalogName;
-(NSString *)colorName;
@end

NSString *const NSSystemColorsDidChangeNotification = @"NSSystemColorsDidChangeNotification";
NSString *const NSControlTintDidChangeNotification = @"NSControlTintDidChangeNotification";

@implementation NSColor

-(void)encodeWithCoder:(NSCoder *)coder {

   if([coder allowsKeyedCoding]){
    NSString *spaceName=[self colorSpaceName];

    if([spaceName isEqualToString:NSCalibratedRGBColorSpace]){
     CGFloat r,g,b,a;
     
     [self getRed:&r green:&g blue:&b alpha:&a];
     [coder encodeInt:1 forKey:@"NSColorSpace"];
     NSString *string=[NSString stringWithFormat:@"%f %f %f %f",r,g,b,a];
     NSData   *data=[string dataUsingEncoding:NSASCIIStringEncoding];
     [coder encodeBytes:[data bytes] length:[data length] forKey:@"NSRGB"];
    }
    else if([spaceName isEqualToString:NSDeviceRGBColorSpace]){
     CGFloat r,g,b,a;
     
     [self getRed:&r green:&g blue:&b alpha:&a];
     [coder encodeInt:2 forKey:@"NSColorSpace"];
     NSString *string=[NSString stringWithFormat:@"%f %f %f %f",r,g,b,a];
     NSData   *data=[string dataUsingEncoding:NSASCIIStringEncoding];
     [coder encodeBytes:[data bytes] length:[data length] forKey:@"NSRGB"];
    }
    else if([spaceName isEqualToString:NSCalibratedWhiteColorSpace]){
     CGFloat g,a;
     
     [self getWhite:&g alpha:&a];
     [coder encodeInt:3 forKey:@"NSColorSpace"];
     NSString *string=[NSString stringWithFormat:@"%f %f",g,a];
     NSData   *data=[string dataUsingEncoding:NSASCIIStringEncoding];
     [coder encodeBytes:[data bytes] length:[data length] forKey:@"NSWhite"];
    }
    else if([spaceName isEqualToString:NSDeviceWhiteColorSpace]){
     CGFloat g,a;
     
     [self getWhite:&g alpha:&a];
     [coder encodeInt:4 forKey:@"NSColorSpace"];
     NSString *string=[NSString stringWithFormat:@"%f %f",g,a];
     NSData   *data=[string dataUsingEncoding:NSASCIIStringEncoding];
     [coder encodeBytes:[data bytes] length:[data length] forKey:@"NSWhite"];
    }
    else if([spaceName isEqualToString:NSDeviceCMYKColorSpace]){
     CGFloat c,m,y,k,a;
     
     [self getCyan:&c magenta:&m yellow:&y black:&k alpha:&a];
     [coder encodeInt:5 forKey:@"NSColorSpace"];
     NSString *string=[NSString stringWithFormat:@"%f %f %f %f %f",c,m,y,k,a];
     NSData   *data=[string dataUsingEncoding:NSASCIIStringEncoding];
     [coder encodeBytes:[data bytes] length:[data length] forKey:@"NSCMYK"];
    }
    else if([spaceName isEqualToString:NSCustomColorSpace] && [self colorSpace]!=nil){
     /* As the reference writes it: the calibrated values, then the
        components in the color's own space and that space. */
     NSColorSpace *space=[self colorSpace];
     NSInteger     i,count=[self numberOfComponents];
     CGFloat       components[6];
     NSMutableString *own=[NSMutableString string];
     BOOL          gray=([space colorSpaceModel]==NSColorSpaceModelGray);
     NSColor      *calibrated=[self colorUsingColorSpaceName:gray?NSCalibratedWhiteColorSpace:NSCalibratedRGBColorSpace];
     NSString     *string;
     NSData       *data;

     [self getComponents:components];
     for(i=0;i<count && i<6;i++)
      [own appendFormat:(i==0)?@"%.10g":@" %.10g",components[i]];
     if(gray){
      CGFloat w=0,a=1;

      [calibrated getWhite:&w alpha:&a];
      [coder encodeInt:3 forKey:@"NSColorSpace"];
      string=[NSString stringWithFormat:@"%.10g",w];
      data=[string dataUsingEncoding:NSASCIIStringEncoding];
      [coder encodeBytes:[data bytes] length:[data length] forKey:@"NSWhite"];
     }
     else {
      CGFloat r=0,g=0,b=0,a=1;

      [calibrated getRed:&r green:&g blue:&b alpha:&a];
      [coder encodeInt:1 forKey:@"NSColorSpace"];
      string=[NSString stringWithFormat:@"%.10g %.10g %.10g",r,g,b];
      data=[string dataUsingEncoding:NSASCIIStringEncoding];
      [coder encodeBytes:[data bytes] length:[data length] forKey:@"NSRGB"];
     }
     data=[own dataUsingEncoding:NSASCIIStringEncoding];
     [coder encodeBytes:[data bytes] length:[data length] forKey:@"NSComponents"];
     [coder encodeObject:space forKey:@"NSCustomColorSpace"];
    }
    else if([spaceName isEqualToString:NSNamedColorSpace]){
     [coder encodeInt:6 forKey:@"NSColorSpace"];
     [coder encodeObject:[self catalogName] forKey:@"NSCatalogName"];
     [coder encodeObject:[self colorName] forKey:@"NSColorName"];
     [coder encodeObject:[self color] forKey:@"NSColor"];
    } else {
     NSLog(@"Unknown colorSpace %@",spaceName);
    }


   }
   else {
    /* An NSArchiver (typed stream): the space's code as a char, then its
       components as floats, as the reference archives them; a colour in
       any other space is written as calibrated RGB. */
    NSString *spaceName=[self colorSpaceName];
    char      code;

    if([spaceName isEqualToString:NSNamedColorSpace]){
     NSString *catalog=[self catalogName],*name=[self colorName];
     NSColor  *color=[self color];

     code=6;
     [coder encodeValueOfObjCType:@encode(char) at:&code];
     [coder encodeValuesOfObjCTypes:"@@@",&catalog,&name,&color];
    }
    else if([spaceName isEqualToString:NSCalibratedWhiteColorSpace] || [spaceName isEqualToString:NSDeviceWhiteColorSpace]){
     CGFloat g,a;
     float   fg,fa;

     [self getWhite:&g alpha:&a];
     fg=g; fa=a;
     code=[spaceName isEqualToString:NSDeviceWhiteColorSpace]?4:3;
     [coder encodeValueOfObjCType:@encode(char) at:&code];
     [coder encodeValuesOfObjCTypes:"ff",&fg,&fa];
    }
    else if([spaceName isEqualToString:NSDeviceCMYKColorSpace]){
     CGFloat c,m,y,k,a;
     float   fc,fm,fy,fk,fa;

     [self getCyan:&c magenta:&m yellow:&y black:&k alpha:&a];
     fc=c; fm=m; fy=y; fk=k; fa=a;
     code=5;
     [coder encodeValueOfObjCType:@encode(char) at:&code];
     [coder encodeValuesOfObjCTypes:"fffff",&fc,&fm,&fy,&fk,&fa];
    }
    else {
     NSColor *rgb=self;
     CGFloat  r,g,b,a;
     float    fr,fg,fb,fa;

     code=[spaceName isEqualToString:NSDeviceRGBColorSpace]?2:1;
     if(code==1 && ![spaceName isEqualToString:NSCalibratedRGBColorSpace])
      rgb=[self colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
     if(rgb==nil)
      rgb=[NSColor blackColor];
     [rgb getRed:&r green:&g blue:&b alpha:&a];
     fr=r; fg=g; fb=b; fa=a;
     [coder encodeValueOfObjCType:@encode(char) at:&code];
     [coder encodeValuesOfObjCTypes:"ffff",&fr,&fg,&fb,&fa];
    }
   }
}

-(Class)classForCoder {
	return objc_lookUpClass("NSColor");
}

/* Every color is archived as an NSColor, whatever class makes it. */
-(Class)classForKeyedArchiver {
   return objc_lookUpClass("NSColor");
}

/* The documentation of NSSecureCoding. initWithCoder: reads each object
   with its class, bounds what it reads, and gives nil for data that is
   not a color. */
+(BOOL)supportsSecureCoding {
   return YES;
}

/* The components archived under key as ASCII numbers separated by spaces
   (the reference's strings may end with a NUL): between min and max of
   them, each finite. NO when there are none or they cannot be read. */
#define MAX_COMPONENTS_LENGTH 256

static BOOL decodeComponents(NSCoder *coder,NSString *key,CGFloat *values,NSInteger min,NSInteger max,NSInteger *countp){
   NSUInteger     length=0;
   const uint8_t *bytes=[coder decodeBytesForKey:key returnedLength:&length];
   char           buffer[MAX_COMPONENTS_LENGTH+1];
   char          *cursor;
   NSInteger      count=0;

   if(bytes==NULL || length==0 || length>MAX_COMPONENTS_LENGTH)
    return NO;
   memcpy(buffer,bytes,length);
   buffer[length]='\0';
   /* A NUL ends the string: the reference's end with one. */
   cursor=buffer;
   for(;;){
    char  *end;
    double value;

    while(*cursor==' ' || *cursor=='\t' || *cursor=='\n')
     cursor++;
    if(*cursor=='\0')
     break;
    if(count>=max)
     return NO;
    value=strtod(cursor,&end);
    if(end==cursor || !isfinite(value) || (*end!='\0' && *end!=' ' && *end!='\t' && *end!='\n'))
     return NO;
    values[count++]=value;
    cursor=end;
   }
   /* Only NULs may follow the string. */
   if(strlen(buffer)<length){
    NSUInteger i;

    for(i=strlen(buffer);i<length;i++)
     if(buffer[i]!='\0')
      return NO;
   }
   if(count<min)
    return NO;
   *countp=count;
   return YES;
}

static id colorDecodingFailed(NSCoder *coder,NSString *reason){
   NSAppKitDecodingFailed(coder,reason);
   return nil;
}

/* The color a keyed archive holds, or nil. */
static NSColor *decodeKeyedColor(NSCoder *coder){
    NSInteger          colorSpace=[coder decodeIntegerForKey:@"NSColorSpace"];
    NSColor           *result=nil;
    CGFloat            values[6];
    NSInteger          count=0;

    /* A color of a space of its own (sRGB, Display P3, Gray Gamma 2.2...):
       its components in that space, as the reference archives them beside
       the calibrated values (NSRGB, NSWhite) older readers take. */
    if([coder containsValueForKey:@"NSCustomColorSpace"] && [coder containsValueForKey:@"NSComponents"]){
     NSColorSpace *space=[coder decodeObjectOfClass:[NSColorSpace class] forKey:@"NSCustomColorSpace"];

     if(space==nil || [space CGColorSpace]==NULL){
      /* A space Minkar does not know (a nib's own profile): the calibrated
         values beside it, which are there for that. A secure coder has the
         error already, and gets none. */
      if([coder requiresSecureCoding] || NSAppKitDecodingHasFailed(coder) ||
         !([coder containsValueForKey:@"NSRGB"] || [coder containsValueForKey:@"NSWhite"] || [coder containsValueForKey:@"NSCMYK"]))
       return colorDecodingFailed(coder,@"The color's space could not be read");
     }
     else {
      if(!decodeComponents(coder,@"NSComponents",values,1,6,&count))
       return colorDecodingFailed(coder,@"The color's components could not be read");
      if(count==[space numberOfColorComponents]+1)
       return [NSColor colorWithColorSpace:space components:values count:count];
     }
     /* Components that do not fit the space: the calibrated values. */
    }

    if(NSAppKitDecodingHasFailed(coder))
     return nil;

    switch(colorSpace){
     case 1:
     case 2:
      /* Red, green, blue and an alpha that may be left out (1). */
      if(!decodeComponents(coder,@"NSRGB",values,3,4,&count))
       return colorDecodingFailed(coder,@"The color's RGB components could not be read");
      if(count==3)
       values[3]=1;
      result=(colorSpace==1)?[NSColor colorWithCalibratedRed:values[0] green:values[1] blue:values[2] alpha:values[3]]:
       [NSColor colorWithDeviceRed:values[0] green:values[1] blue:values[2] alpha:values[3]];
      break;

     case 3:
     case 4:
      if(!decodeComponents(coder,@"NSWhite",values,1,2,&count))
       return colorDecodingFailed(coder,@"The color's white component could not be read");
      if(count==1)
       values[1]=1;
      result=(colorSpace==3)?[NSColor colorWithCalibratedWhite:values[0] alpha:values[1]]:
       [NSColor colorWithDeviceWhite:values[0] alpha:values[1]];
      break;

     case 5:
      if(!decodeComponents(coder,@"NSCMYK",values,4,5,&count))
       return colorDecodingFailed(coder,@"The color's CMYK components could not be read");
      if(count==4)
       values[4]=1;
      result=[NSColor colorWithDeviceCyan:values[0] magenta:values[1] yellow:values[2] black:values[3] alpha:values[4]];
      break;

     case 6:{
       NSString *catalogName=[coder decodeObjectOfClass:[NSString class] forKey:@"NSCatalogName"];
       NSString *colorName=[coder decodeObjectOfClass:[NSString class] forKey:@"NSColorName"];
       NSColor  *color=[coder decodeObjectOfClass:[NSColor class] forKey:@"NSColor"];
       NSColor  *known;

       /* An NSColor itself is never a color (each is one of its
          subclasses): it would be this archive's color, still being read. */
       if([color class]==[NSColor class])
        return colorDecodingFailed(coder,@"The color holds itself");
       if(catalogName==nil || colorName==nil || NSAppKitDecodingHasFailed(coder))
        return colorDecodingFailed(coder,@"The color's catalog or name could not be read");
       /* The catalog's own color (the system's, as it is now), as the
          reference reads it; the archive's copy only for a name the
          catalog does not have. */
       known=[[NSColorList colorListNamed:catalogName] colorWithKey:colorName];
       if(known!=nil)
        result=[NSColor colorWithCatalogName:catalogName colorName:colorName];
       else if(color!=nil)
        result=[NSColor_catalog colorWithCatalogName:catalogName colorName:colorName color:color];
       else
        return colorDecodingFailed(coder,@"The catalog has no such color and the archive gives none");
      }
      break;

     default:
      return colorDecodingFailed(coder,[NSString stringWithFormat:@"Unknown color space %ld",(long)colorSpace]);
    }
    return result;
}

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    NSColor *result=decodeKeyedColor(coder);

    /* The color is one of the subclasses' own; this one is not kept. */
    [self release];
    return [result retain];
   }

   
   else {
    /* An NSUnarchiver: as encodeWithCoder: writes it. */
    NSColor *result=nil;
    char     code=0;

    [coder decodeValueOfObjCType:@encode(char) at:&code];
    switch(code){
     case 1: case 2:{
      float r,g,b,a;

      [coder decodeValuesOfObjCTypes:"ffff",&r,&g,&b,&a];
      result=(code==1)?[NSColor colorWithCalibratedRed:r green:g blue:b alpha:a]:
       [NSColor colorWithDeviceRed:r green:g blue:b alpha:a];
     }
      break;
     case 3: case 4:{
      float w,a;

      [coder decodeValuesOfObjCTypes:"ff",&w,&a];
      result=(code==3)?[NSColor colorWithCalibratedWhite:w alpha:a]:[NSColor colorWithDeviceWhite:w alpha:a];
     }
      break;
     case 5:{
      float c,m,y,k,a;

      [coder decodeValuesOfObjCTypes:"fffff",&c,&m,&y,&k,&a];
      result=[NSColor colorWithDeviceCyan:c magenta:m yellow:y black:k alpha:a];
     }
      break;
     case 6:{
      NSString *catalog=nil,*name=nil;
      NSColor  *color=nil;

      [coder decodeValuesOfObjCTypes:"@@@",&catalog,&name,&color];
      result=[NSColor colorWithCatalogName:catalog colorName:name];
      if(result==nil)
       result=color;
      [catalog release];
      [name release];
      if(result!=color)
       [color release];
      else
       [result autorelease];
     }
      break;
     default:
      NSLog(@"-[%@ %s] unknown color space %d",[self class],sel_getName(_cmd),code);
      result=[NSColor blackColor];
      break;
    }
    /* The unarchiver holds this object until it has the one returned:
       let it go after that. */
    [self autorelease];
    return [result retain];
   }
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

+(NSColor *)alternateSelectedControlColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"alternateSelectedControlColor"];
}

+(NSColor *)alternateSelectedControlTextColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"alternateSelectedControlTextColor"];
}

+ (NSColor *)keyboardFocusIndicatorColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"keyboardFocusIndicatorColor"];
}

+(NSColor *)labelColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"labelColor"];
}

+(NSColor *)secondaryLabelColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"secondaryLabelColor"];
}

+(NSColor *)tertiaryLabelColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"tertiaryLabelColor"];
}

+(NSColor *)quaternaryLabelColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"quaternaryLabelColor"];
}

+(NSColor *)placeholderTextColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"placeholderTextColor"];
}

+(NSColor *)linkColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"linkColor"];
}

+(NSColor *)findHighlightColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"findHighlightColor"];
}

+(NSColor *)underPageBackgroundColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"underPageBackgroundColor"];
}

+(NSColor *)windowFrameTextColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"windowFrameTextColor"];
}

+(NSColor *)separatorColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"separatorColor"];
}

+(NSColor *)selectedContentBackgroundColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"selectedContentBackgroundColor"];
}

+(NSColor *)unemphasizedSelectedContentBackgroundColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"unemphasizedSelectedContentBackgroundColor"];
}

+(NSColor *)unemphasizedSelectedTextColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"unemphasizedSelectedTextColor"];
}

+(NSColor *)unemphasizedSelectedTextBackgroundColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"unemphasizedSelectedTextBackgroundColor"];
}

+(NSColor *)systemRedColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemRedColor"];
}

+(NSColor *)systemOrangeColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemOrangeColor"];
}

+(NSColor *)systemYellowColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemYellowColor"];
}

+(NSColor *)systemGreenColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemGreenColor"];
}

+(NSColor *)systemTealColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemTealColor"];
}

+(NSColor *)systemMintColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemMintColor"];
}

+(NSColor *)systemCyanColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemCyanColor"];
}

+(NSColor *)textInsertionPointColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"textInsertionPointColor"];
}

/* The colours rows of content (tables, lists) alternate between. */
+(NSArray *)alternatingContentBackgroundColors {
    return [self controlAlternatingRowBackgroundColors];
}

+(NSColor *)systemBlueColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemBlueColor"];
}

+(NSColor *)systemIndigoColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemIndigoColor"];
}

+(NSColor *)systemPurpleColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemPurpleColor"];
}

+(NSColor *)systemPinkColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemPinkColor"];
}

+(NSColor *)systemBrownColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemBrownColor"];
}

+(NSColor *)systemGrayColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"systemGrayColor"];
}

/* The tint the controls are drawn with: Atlas has one accent, the blue of
   controlAccentColor, so it is always NSBlueControlTint (NSCell.h), and
   NSControlTintDidChangeNotification is never posted. */
+(NSUInteger)currentControlTint {
    return NSBlueControlTint;
}

+(NSColor *)controlAccentColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"controlAccentColor"];
}

+(NSColor *)highlightColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"highlightColor"];
}

+(NSColor *)shadowColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"shadowColor"];
}

+(NSColor *)gridColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"gridColor"];
}

+(NSColor *)controlColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"controlColor"];
}

+(NSColor *)selectedControlColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"selectedControlColor"];
}

+(NSColor *)secondarySelectedControlColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"secondarySelectedControlColor"];
}

+(NSColor *)controlTextColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"controlTextColor"];
}

+(NSColor *)selectedControlTextColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"selectedControlTextColor"];
}

+(NSColor *)disabledControlTextColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"disabledControlTextColor"];
}

+(NSColor *)controlBackgroundColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"controlBackgroundColor"];
}

+(NSColor *)controlDarkShadowColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"controlDarkShadowColor"];
}

+(NSColor *)controlHighlightColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"controlHighlightColor"];
}

+(NSColor *)controlLightHighlightColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"controlLightHighlightColor"];
}

+(NSColor *)controlShadowColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"controlShadowColor"];
}

// overwrite this, if you need a different set of alternating background colors
// NOTE: the list may contain more then two colors
+(NSArray *)controlAlternatingRowBackgroundColors {
   return [NSArray arrayWithObjects:
    [NSColor controlBackgroundColor],
    [NSColor colorWithCatalogName:@"System" colorName:@"controlAlternatingRowColor"],
    nil];
}

+(NSColor *)textColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"textColor"];
}

+(NSColor *)textBackgroundColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"textBackgroundColor"];
}

+(NSColor *)selectedTextColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"selectedTextColor"];
}

+(NSColor *)selectedTextBackgroundColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"selectedTextBackgroundColor"];
}

+(NSColor *)headerColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"headerColor"];
}

+(NSColor *)headerTextColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"headerTextColor"];
}

+(NSColor *)scrollBarColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"scrollBarColor"];
}

+(NSColor *)knobColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"knobColor"];
}

+(NSColor *)selectedKnobColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"selectedKnobColor"];
}

+(NSColor *)windowBackgroundColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"windowBackgroundColor"];
}

+(NSColor *)windowFrameColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"windowFrameColor"];
}

+ (NSColor *)selectedMenuItemColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"selectedMenuItemColor"];
}

+ (NSColor *)selectedMenuItemTextColor {
    return [NSColor colorWithCatalogName:@"System" colorName:@"selectedMenuItemTextColor"];
}

+(NSColor *)menuBackgroundColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"menuBackgroundColor"];
}

+(NSColor *)mainMenuBarColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"windowBackgroundColor"];
   //return [NSColor colorWithCatalogName:@"System" colorName:@"mainMenuBarColor"];
}

+(NSColor *)menuItemTextColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"menuItemTextColor"];
}

/* The standard colors in the reference's spaces: grays in Generic Gray
   Gamma 2.2, the others in sRGB (calibrated colors are Generic RGB's). */
+(NSColor *)clearColor {
   return [NSColor colorWithGenericGamma22White:0 alpha:0];
}

+(NSColor *)darkGrayColor {
   return [NSColor colorWithGenericGamma22White:1.0/3.0 alpha:1.0];
}

/* The fixed colors are constants, as Cocoa documents them; the theme
   changes the system colors (systemGrayColor and the others), not these. */
+(NSColor *)grayColor {
   return [NSColor colorWithGenericGamma22White:0.5 alpha:1.0];
}

+(NSColor *)lightGrayColor {
   return [NSColor colorWithGenericGamma22White:2.0/3.0 alpha:1.0];
}

+(NSColor *)blackColor {
   return [NSColor colorWithGenericGamma22White:0 alpha:1.0];
}

+(NSColor *)blueColor {
   return [NSColor colorWithSRGBRed:0 green:0 blue:1 alpha:1.0];
}

+(NSColor *)brownColor {
   return [NSColor colorWithSRGBRed:0.6 green:0.4 blue:0.2 alpha:1.0];
}

+(NSColor *)cyanColor {
   return [NSColor colorWithSRGBRed:0 green:1 blue:1 alpha:1.0];
}

+(NSColor *)tealColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"systemTealColor"];
}

+(NSColor *)indigoColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"systemIndigoColor"];
}

+(NSColor *)greenColor {
   return [NSColor colorWithSRGBRed:0 green:1 blue:0 alpha:1.0];
}

+(NSColor *)magentaColor {
   return [NSColor colorWithSRGBRed:1 green:0 blue:1 alpha:1.0];
}

+(NSColor *)orangeColor {
   return [NSColor colorWithSRGBRed:1 green:0.5 blue:0 alpha:1.0];
}

+(NSColor *)pinkColor {
   return [NSColor colorWithCatalogName:@"System" colorName:@"systemPinkColor"];
}

+(NSColor *)purpleColor {
   return [NSColor colorWithSRGBRed:0.5 green:0 blue:0.5 alpha:1.0];
}

+(NSColor *)redColor {
   return [NSColor colorWithSRGBRed:1 green:0 blue:0 alpha:1.0];
}

+(NSColor *)yellowColor {
   return [NSColor colorWithSRGBRed:1 green:1 blue:0 alpha:1.0];
}

+(NSColor *)whiteColor {
   return [NSColor colorWithGenericGamma22White:1 alpha:1.0];
}

+(NSColor *)colorWithDeviceWhite:(CGFloat)white alpha:(CGFloat)alpha {
   return [NSColor_CGColor colorWithGray:white alpha:alpha spaceName:NSDeviceWhiteColorSpace];
}

+(NSColor *)colorWithDeviceRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
   return [NSColor_CGColor colorWithRed:red green:green blue:blue alpha:alpha spaceName:NSDeviceRGBColorSpace];
}

+(NSColor *)colorWithDeviceHue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha {
   return [NSColor_CGColor colorWithHue:hue saturation:saturation brightness:brightness alpha:alpha spaceName:NSDeviceRGBColorSpace];
}

+(NSColor *)colorWithDeviceCyan:(CGFloat)cyan magenta:(CGFloat)magenta yellow:(CGFloat)yellow black:(CGFloat)black alpha:(CGFloat)alpha {
   return [NSColor_CGColor colorWithCyan:cyan magenta:magenta yellow:yellow black:black alpha:alpha spaceName:NSDeviceCMYKColorSpace];
}

+(NSColor *)colorWithCalibratedWhite:(CGFloat)white alpha:(CGFloat)alpha {
   return [NSColor_CGColor colorWithGray:white alpha:alpha spaceName:NSCalibratedWhiteColorSpace];
}

+(NSColor *)colorWithCalibratedRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
   return [NSColor_CGColor colorWithRed:red green:green blue:blue alpha:alpha spaceName:NSCalibratedRGBColorSpace];
}

+(NSColor *)colorWithCalibratedHue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha {
   return [NSColor_CGColor colorWithHue:hue saturation:saturation brightness:brightness alpha:alpha spaceName:NSCalibratedRGBColorSpace];
}

+(NSColor *)colorWithColorSpace:(NSColorSpace *)space components:(const CGFloat *)components count:(NSInteger)numberOfComponents {
   if(space==nil || components==NULL || numberOfComponents!=[space numberOfColorComponents]+1)
    return nil;

   CGColorRef cgColor=CGColorCreate([space CGColorSpace],components);
   NSColor   *result=[NSColor_CGColor colorWithColorRef:cgColor spaceName:[space _colorSpaceName]];

   CGColorRelease(cgColor);
   return result;
}

+(NSColor *)colorWithSRGBRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
   CGFloat components[4]={red,green,blue,alpha};

   return [self colorWithColorSpace:[NSColorSpace sRGBColorSpace] components:components count:4];
}

+(NSColor *)colorWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
   return [self colorWithSRGBRed:red green:green blue:blue alpha:alpha];
}

+(NSColor *)colorWithDisplayP3Red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
   CGFloat components[4]={red,green,blue,alpha};

   return [self colorWithColorSpace:[NSColorSpace displayP3ColorSpace] components:components count:4];
}

+(NSColor *)colorWithColorSpace:(NSColorSpace *)space hue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha {
   CGFloat components[4];

   if([space colorSpaceModel]!=NSColorSpaceModelRGB)
    return nil;
   NSColorHSBToRGB(hue,saturation,brightness,&components[0],&components[1],&components[2]);
   components[3]=alpha;
   return [self colorWithColorSpace:space components:components count:4];
}

+(NSColor *)colorWithHue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha {
   return [self colorWithColorSpace:[NSColorSpace sRGBColorSpace] hue:hue saturation:saturation brightness:brightness alpha:alpha];
}

+(NSColor *)colorWithGenericGamma22White:(CGFloat)white alpha:(CGFloat)alpha {
   CGFloat components[2]={white,alpha};

   return [self colorWithColorSpace:[NSColorSpace genericGamma22GrayColorSpace] components:components count:2];
}

+(NSColor *)colorWithWhite:(CGFloat)white alpha:(CGFloat)alpha {
   return [self colorWithGenericGamma22White:white alpha:alpha];
}

+(NSColor *)colorWithCGColor:(CGColorRef)cgColor {
   NSColorSpace *space;
   NSColor      *result;

   if(cgColor==NULL)
    return nil;
   if(CGColorGetPattern(cgColor)!=NULL)
    return [NSColor_CGColor colorWithColorRef:cgColor spaceName:NSPatternColorSpace];
   space=[[NSColorSpace alloc] initWithCGColorSpace:CGColorGetColorSpace(cgColor)];
   result=[NSColor_CGColor colorWithColorRef:cgColor spaceName:[space _colorSpaceName]];
   [space release];
   return result;
}

+(NSColor *)colorWithCatalogName:(NSString *)catalogName colorName:(NSString *)colorName {
    NSColorList *list = [NSColorList colorListNamed:catalogName];
    if(!list) {
        NSLog(@"*** Unknown color catalog %@",catalogName);
        return nil;
    }

    NSColor *color = [list colorWithKey:colorName];
    if(!color) {
        NSLog(@"*** Unknown color %@ for catalog %@",colorName,catalogName);
        return nil;
    }

    // handle aliases to other catalog colors
    while([color isKindOfClass:[NSColor_catalog class]]) {
        NSValue *value = [color color];
        if([value isKindOfClass:[NSColor_catalog class]])
            color = [NSColor colorWithCatalogName:catalogName colorName:[value colorName]];
        else
            return value;
    }

    return color;
}

+(NSColor *)colorFromPasteboard:(NSPasteboard *)pasteboard {
   NSData *data=[pasteboard dataForType:NSColorPboardType];

   return [NSKeyedUnarchiver unarchiveObjectWithData:data];
}

static char patternImageKey;

static void drawPattern(void *info,CGContextRef cgContext){
   NSImage *image=(NSImage *)info;
   NSSize   size=[image size];
   NSGraphicsContext *context=[NSGraphicsContext graphicsContextWithGraphicsPort:cgContext flipped:NO];
   
   [NSGraphicsContext saveGraphicsState];
   [NSGraphicsContext setCurrentContext:context];
   [image drawInRect:NSMakeRect(0,0,size.width,size.height) fromRect:NSZeroRect operation:NSCompositeCopy fraction:1.0];
   [NSGraphicsContext restoreGraphicsState];
}

static void releasePatternInfo(void *info){
   [(NSImage *)info release];
}

+(NSColor *)colorWithPatternImage:(NSImage *)image {
   NSSize       size=[image size];
   CGPatternCallbacks callbacks={0,drawPattern,releasePatternInfo};
   [image retain];
   CGPatternRef    pattern=CGPatternCreate(image,CGRectMake(0,0,size.width,size.height),CGAffineTransformIdentity,size.width,size.height,kCGPatternTilingNoDistortion,YES,&callbacks);
   CGColorSpaceRef colorSpace=CGColorSpaceCreateDeviceRGB();
   CGFloat         components[4]={1,1,1,1};
   CGColorRef      cgColor=CGColorCreateWithPattern(colorSpace,pattern,components);
   
   NSColor *result=[[[NSColor_CGColor alloc] initWithColorRef:cgColor spaceName:NSPatternColorSpace] autorelease];

   /* Its image, for patternImage. */
   objc_setAssociatedObject(result,&patternImageKey,image,OBJC_ASSOCIATION_RETAIN);
   CGColorRelease(cgColor);
   CGColorSpaceRelease(colorSpace);
   CGPatternRelease(pattern);
   
   return result;
}

-(NSString *)colorSpaceName {
   NSInvalidAbstractInvocation();
   return nil;
}

-(NSInteger)numberOfComponents {
   NSInvalidAbstractInvocation();
   return 0;
}

-(void)getComponents:(CGFloat *)components {
   NSInvalidAbstractInvocation();
}

-(void)getWhite:(CGFloat *)white alpha:(CGFloat *)alpha {
    NSInvalidAbstractInvocation();
}

-(void)getRed:(CGFloat *)red green:(CGFloat *)green blue:(CGFloat *)blue alpha:(CGFloat *)alpha {
   NSInvalidAbstractInvocation();
}

-(void)getHue:(CGFloat *)hue saturation:(CGFloat *)saturation brightness:(CGFloat *)brightness alpha:(CGFloat *)alpha {
   NSInvalidAbstractInvocation();
}

-(void)getCyan:(CGFloat *)cyan magenta:(CGFloat *)magenta yellow:(CGFloat *)yellow black:(CGFloat *)black alpha:(CGFloat *)alpha {
    NSInvalidAbstractInvocation();
}

-(CGFloat)whiteComponent {
    CGFloat white;

    [self getWhite:&white alpha:NULL];
    return white;
}

-(CGFloat)redComponent {
   CGFloat red;

   [self getRed:&red green:NULL blue:NULL alpha:NULL];

   return red;
}

-(CGFloat)greenComponent {
   CGFloat green;

   [self getRed:NULL green:&green blue:NULL alpha:NULL];

   return green;
}

-(CGFloat)blueComponent {
   CGFloat blue;

   [self getRed:NULL green:NULL blue:&blue alpha:NULL];

   return blue;
}

-(CGFloat)hueComponent {
   CGFloat hue;

   [self getHue:&hue saturation:NULL brightness:NULL alpha:NULL];

   return hue;
}

-(CGFloat)saturationComponent {
   CGFloat saturation;

   [self getHue:NULL saturation:&saturation brightness:NULL alpha:NULL];

   return saturation;
}

-(CGFloat)brightnessComponent {
   CGFloat brightness;

   [self getHue:NULL saturation:NULL brightness:&brightness alpha:NULL];

   return brightness;
}

-(CGFloat)cyanComponent {
    CGFloat cyan;

    [self getCyan:&cyan magenta:NULL yellow:NULL black:NULL alpha:NULL];
    return cyan;
}

-(CGFloat)magentaComponent {
    CGFloat magenta;

    [self getCyan:NULL magenta:&magenta yellow:NULL black:NULL alpha:NULL];
    return magenta;
}

-(CGFloat)yellowComponent {
    CGFloat yellow;

    [self getCyan:NULL magenta:NULL yellow:&yellow black:NULL alpha:NULL];
    return yellow;
}

-(CGFloat)blackComponent {
    CGFloat black;

    [self getCyan:NULL magenta:NULL yellow:NULL black:&black alpha:NULL];
    return black;
}

-(CGFloat)alphaComponent {
    return 1.0;
}

-(NSColor *)colorWithAlphaComponent:(CGFloat)alpha {
   if (alpha >= 1.0)
    return self; 
   return nil; 
}

-(NSColorType)type {
   if([[self colorSpaceName] isEqualToString:NSNamedColorSpace])
    return NSColorTypeCatalog;
   if([[self colorSpaceName] isEqualToString:NSPatternColorSpace])
    return NSColorTypePattern;
   return NSColorTypeComponentBased;
}

/* A component a color has only when it is of one type: the color of that
   type it stands for (a dynamic color's, for the current appearance), or
   the exception the documentation gives for any other.
   MINKAR-INTERFACE-UNSOURCED: the exception's name; the documentation
   says one is raised, not which: NSInternalInconsistencyException, the
   name AppKit raises for a call the object's state does not allow. */
static NSColor *colorOfType(NSColor *color,NSColorType type,SEL selector){
   if([color type]!=type)
    [NSException raise:NSInternalInconsistencyException format:@"-[%@ %s] is only valid for a color of type %ld, not %@",
       [color class],sel_getName(selector),(long)type,color];
   return [color colorUsingType:type];
}

-(NSString *)catalogNameComponent {
   NSColor *catalog=colorOfType(self,NSColorTypeCatalog,_cmd);

   if(catalog!=self && catalog!=nil)
    return [catalog catalogNameComponent];
   return [self respondsToSelector:@selector(catalogName)]?[self catalogName]:nil;
}

-(NSString *)colorNameComponent {
   NSColor *catalog=colorOfType(self,NSColorTypeCatalog,_cmd);

   if(catalog!=self && catalog!=nil)
    return [catalog colorNameComponent];
   return [self respondsToSelector:@selector(colorName)]?[self colorName]:nil;
}

/* The image the pattern was made with (nil for a pattern made from a
   CGColor, which has none). */
-(NSImage *)patternImage {
   NSColor *pattern=colorOfType(self,NSColorTypePattern,_cmd);

   if(pattern!=self && pattern!=nil)
    return [pattern patternImage];
   return objc_getAssociatedObject(self,&patternImageKey);
}

-(NSColor *)colorUsingType:(NSColorType)type {
   if(type==[self type])
    return self;
   if(type==NSColorTypeComponentBased){
    NSColorSpace *space=[self colorSpace];

    return (space!=nil)?[self colorUsingColorSpace:space]:[self colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
   }
   return nil;
}

/* The CG color's space for component colors; subclasses that have one
   answer it. */
-(NSColorSpace *)colorSpace {
   return nil;
}

-(NSColor *)colorUsingColorSpace:(NSColorSpace *)space {
   NSColor *source;
   CGFloat  components[5];

   if(space==nil)
    return nil;
   if([self type]==NSColorTypeComponentBased && [[self colorSpace] isEqual:space])
    return self;
   /* Matched from the color's own space to the other (Little CMS through
      CoreGraphics), as the reference does. */
   {
    CGColorRef own=[self CGColor];
    CGColorRef matched=(own!=NULL && [space CGColorSpace]!=NULL)?CGColorCreateCopyByMatchingToColorSpace([space CGColorSpace],kCGRenderingIntentDefault,own,NULL):NULL;

    if(matched!=NULL){
     NSColor *result=[NSColor colorWithColorSpace:space components:CGColorGetComponents(matched) count:CGColorGetNumberOfComponents(matched)];

     CGColorRelease(matched);
     return result;
    }
   }
   switch([space colorSpaceModel]){
    case NSColorSpaceModelRGB:
     source=[self colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
     if(source==nil)
      return nil;
     [source getRed:&components[0] green:&components[1] blue:&components[2] alpha:&components[3]];
     return [NSColor colorWithColorSpace:space components:components count:4];

    case NSColorSpaceModelGray:
     source=[self colorUsingColorSpaceName:NSCalibratedWhiteColorSpace];
     if(source==nil)
      return nil;
     [source getWhite:&components[0] alpha:&components[1]];
     return [NSColor colorWithColorSpace:space components:components count:2];

    case NSColorSpaceModelCMYK:
     source=[self colorUsingColorSpaceName:NSDeviceCMYKColorSpace];
     if(source==nil)
      return nil;
     [source getCyan:&components[0] magenta:&components[1] yellow:&components[2] black:&components[3] alpha:&components[4]];
     return [NSColor colorWithColorSpace:space components:components count:5];

    default:
     return nil;
   }
}

-(CGColorRef)CGColor {
   NSColor *rgb=[self colorUsingColorSpaceName:NSCalibratedRGBColorSpace];

   return (rgb!=nil && rgb!=self)?[rgb CGColor]:NULL;
}

-(NSColor *)colorUsingColorSpaceName:(NSString *)colorSpace {
    return [self colorUsingColorSpaceName:colorSpace device:nil];
}

-(NSColor *)colorUsingColorSpaceName:(NSString *)colorSpace device:(NSDictionary *)device {
   if([[self colorSpaceName] isEqualToString:colorSpace])
    return self;

   //NSLog(@"Warning, ignoring differences between color space %@ and %@", colorSpace, [self colorSpaceName]);
   return self;
}

/* The color blended toward black (shadow) or white (highlight). */
-(NSColor *)shadowWithLevel:(CGFloat)level {
   return [self blendedColorWithFraction:level ofColor:[NSColor blackColor]];
}

-(NSColor *)highlightWithLevel:(CGFloat)level {
   return [self blendedColorWithFraction:level ofColor:[NSColor whiteColor]];
}

-(NSColor *)blendedColorWithFraction:(CGFloat)fraction ofColor:(NSColor *)color {
   NSColor *primary=[color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
   NSColor *secondary=[self colorUsingColorSpaceName:NSCalibratedRGBColorSpace];

   if(primary==nil || secondary==nil)
    return nil;
   else {
    CGFloat pr,pg,pb,pa;
    CGFloat sr,sg,sb,sa;
    CGFloat rr,rg,rb,ra;

    [primary getRed:&pr green:&pg blue:&pb alpha:&pa];
    [secondary getRed:&sr green:&sg blue:&sb alpha:&sa];

    rr=pr*fraction+sr*(1-fraction);
    rg=pg*fraction+sg*(1-fraction);
    rb=pb*fraction+sb*(1-fraction);
    ra=pa*fraction+sa*(1-fraction);

    return [NSColor colorWithCalibratedRed:rr green:rg blue:rb alpha:ra];
   }
}

-(void)set {
    [self setStroke];
    [self setFill];
}

-(void)setFill {
    NSInvalidAbstractInvocation();
}

-(void)setStroke {
    NSInvalidAbstractInvocation();
}

-(void)drawSwatchInRect:(NSRect)rect {
    // Draw some B&W triangle background so we can see the color alpha component
    [[NSColor whiteColor] setFill];
    NSRectFill(rect);
    [[NSColor blackColor] setFill];
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path moveToPoint:NSMakePoint(NSMinX(rect), NSMaxY(rect))];
    [path lineToPoint:NSMakePoint(NSMaxX(rect), NSMaxY(rect))];
    [path lineToPoint:NSMakePoint(NSMinX(rect), NSMinY(rect))];
    [path closePath];
    [path fill];
    
    [self setFill];
    NSRectFillUsingOperation(rect, NSCompositeSourceOver);
}

-(void)writeToPasteboard:(NSPasteboard *)pasteboard {
   NSData *data=[NSKeyedArchiver archivedDataWithRootObject:self];

   [pasteboard setData:data forType:NSColorPboardType];
}

@end

@implementation NSColor (NSQuartzCoreAdditions)

+(NSColor *)colorWithCIColor:(CIColor *)color {
   CGColorSpaceRef space;
   CGColorRef      cgColor;
   NSColor        *result;

   if(color==nil)
    return nil;
   space=[color colorSpace];
   if(space==NULL)
    return [NSColor colorWithCalibratedRed:[color red] green:[color green] blue:[color blue] alpha:[color alpha]];
   cgColor=CGColorCreate(space,[color components]);
   if(cgColor==NULL)
    return nil;
   result=[self colorWithCGColor:cgColor];
   CGColorRelease(cgColor);
   return result;
}

@end

@implementation CIColor (NSAppKitAdditions)

-(instancetype)initWithColor:(NSColor *)color {
   CGColorRef cgColor=[color CGColor];
   CGFloat    r,g,b,a;

   if(cgColor==NULL){
    NSColor *rgb=[color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];

    if(rgb==nil){
     [self release];
     return nil;
    }
    [rgb getRed:&r green:&g blue:&b alpha:&a];
    cgColor=CGColorCreateGenericRGB(r,g,b,a);
    self=[self initWithCGColor:cgColor];
    CGColorRelease(cgColor);
    return self;
   }
   return [self initWithCGColor:cgColor];
}

@end
