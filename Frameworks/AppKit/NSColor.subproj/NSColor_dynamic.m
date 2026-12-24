/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A color made by a block for each appearance (API 19): every use asks the
 * block for the color of the current appearance.
 */

#import <AppKit/NSColor.h>
#import <AppKit/NSAppearance.h>
#import "../NSAssetCatalog.h"

@interface NSColor(NSAppKitPrivate)
-(CGColorRef)CGColorRef;
@end

@interface NSColor_dynamic : NSColor {
    NSColorName _name;
    NSColor *(^_provider)(NSAppearance *);
}
@end

@implementation NSColor_dynamic

-initWithName:(NSColorName)name provider:(NSColor *(^)(NSAppearance *))provider {
   _name=[name copy];
   _provider=[provider copy];
   return self;
}

-(void)dealloc {
   [_name release];
   [_provider release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

/* The color for the appearance drawing uses now. */
-(NSColor *)_resolved {
   NSColor *color=_provider([NSAppearance currentAppearance]);

   return (color!=nil)?color:[NSColor clearColor];
}

-(NSString *)description {
   return [NSString stringWithFormat:@"<%@ %@: %@>",[self class],_name,[self _resolved]];
}

-(BOOL)isEqual:other {
   return other==self;
}

-(NSUInteger)hash {
   return (NSUInteger)self;
}

-(NSString *)colorSpaceName { return [[self _resolved] colorSpaceName]; }
-(NSColorSpace *)colorSpace { return [[self _resolved] colorSpace]; }
-(NSColor *)colorUsingColorSpaceName:(NSString *)space device:(NSDictionary *)device { return [[self _resolved] colorUsingColorSpaceName:space device:device]; }
-(NSColor *)colorUsingColorSpace:(NSColorSpace *)space { return [[self _resolved] colorUsingColorSpace:space]; }
-(NSColor *)colorUsingType:(NSColorType)type { return [[self _resolved] colorUsingType:type]; }
-(NSColorType)type { return [[self _resolved] type]; }
-(CGColorRef)CGColorRef { return [[self _resolved] CGColorRef]; }
-(CGColorRef)CGColor { return [[self _resolved] CGColor]; }
-(void)set { [[self _resolved] set]; }
-(void)setFill { [[self _resolved] setFill]; }
-(void)setStroke { [[self _resolved] setStroke]; }
-(NSInteger)numberOfComponents { return [[self _resolved] numberOfComponents]; }
-(void)getComponents:(CGFloat *)components { [[self _resolved] getComponents:components]; }
-(CGFloat)alphaComponent { return [[self _resolved] alphaComponent]; }
-(NSColor *)colorWithAlphaComponent:(CGFloat)alpha { return [[self _resolved] colorWithAlphaComponent:alpha]; }
-(void)getWhite:(CGFloat *)white alpha:(CGFloat *)alpha { [[self _resolved] getWhite:white alpha:alpha]; }
-(void)getRed:(CGFloat *)red green:(CGFloat *)green blue:(CGFloat *)blue alpha:(CGFloat *)alpha { [[self _resolved] getRed:red green:green blue:blue alpha:alpha]; }
-(void)getHue:(CGFloat *)hue saturation:(CGFloat *)saturation brightness:(CGFloat *)brightness alpha:(CGFloat *)alpha { [[self _resolved] getHue:hue saturation:saturation brightness:brightness alpha:alpha]; }
-(void)getCyan:(CGFloat *)cyan magenta:(CGFloat *)magenta yellow:(CGFloat *)yellow black:(CGFloat *)black alpha:(CGFloat *)alpha { [[self _resolved] getCyan:cyan magenta:magenta yellow:yellow black:black alpha:alpha]; }

@end

@implementation NSColor(NSDynamicColor)

+(NSColor *)colorWithName:(NSColorName)name dynamicProvider:(NSColor *(^)(NSAppearance *appearance))provider {
   return [[[NSColor_dynamic alloc] initWithName:name provider:provider] autorelease];
}

+(NSColor *)colorNamed:(NSColorName)name bundle:(NSBundle *)bundle {
   NSColor *light,*dark=nil;

   if(name==nil)
    return nil;
   light=[[NSAssetCatalog catalogForBundle:bundle?bundle:[NSBundle mainBundle]] colorNamed:name dark:&dark];
   if(light==nil || dark==nil)
    return light;
   return [self colorWithName:name dynamicProvider:^NSColor *(NSAppearance *appearance){
      NSAppearanceName match=[appearance bestMatchFromAppearancesWithNames:[NSArray arrayWithObjects:NSAppearanceNameAqua,NSAppearanceNameDarkAqua,nil]];
      return [match isEqualToString:NSAppearanceNameDarkAqua]?dark:light;
   }];
}

+(NSColor *)colorNamed:(NSColorName)name {
   return [self colorNamed:name bundle:nil];
}

/* The system fill colors (API 23; KeePassXC asks for them through Qt).
   Atlas's own, derived from its label color (AtlasAppearance.plist, light
   and dark): the label's grey of the appearance shown, more transparent
   at each level. Each use reads the label color again, so a fill follows
   the appearance as the label does. */
static NSColor *systemFill(NSColorName name,CGFloat alpha) {
   return [NSColor colorWithName:name dynamicProvider:^NSColor *(NSAppearance *appearance){
      return [[NSColor labelColor] colorWithAlphaComponent:alpha];
   }];
}

+(NSColor *)systemFillColor {
   static NSColor *color;

   if(color==nil)
    color=[systemFill(@"systemFillColor",0.20) retain];
   return color;
}

+(NSColor *)secondarySystemFillColor {
   static NSColor *color;

   if(color==nil)
    color=[systemFill(@"secondarySystemFillColor",0.16) retain];
   return color;
}

+(NSColor *)tertiarySystemFillColor {
   static NSColor *color;

   if(color==nil)
    color=[systemFill(@"tertiarySystemFillColor",0.12) retain];
   return color;
}

+(NSColor *)quaternarySystemFillColor {
   static NSColor *color;

   if(color==nil)
    color=[systemFill(@"quaternarySystemFillColor",0.08) retain];
   return color;
}

+(NSColor *)quinarySystemFillColor {
   static NSColor *color;

   if(color==nil)
    color=[systemFill(@"quinarySystemFillColor",0.05) retain];
   return color;
}

-(NSColor *)colorWithSystemEffect:(NSInteger)systemEffect {
   static BOOL warned;

   if(systemEffect!=0 && !warned){
    warned=YES;
    NSLog(@"-[NSColor colorWithSystemEffect:] effect %ld not applied (its values are not known yet)",(long)systemEffect);
   }
   return self;
}

@end
