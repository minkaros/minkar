/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <objc/runtime.h>
#import <AppKit/NSFontManager.h>
#import <AppKit/NSAttributedString.h>
#include <stdlib.h>
#import <AppKit/NSFontPanel.h>

@interface NSFontPanel (NSFontManagerMadeInCode)
-(instancetype)_initSharedPanel;
-(NSDictionary *)_convertAttributes:(NSDictionary *)attributes;
@end
#import <AppKit/NSFontPanel.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSFontFamily.h>
#import <AppKit/NSFontTypeface.h>
#import "O2Font_FT.h"
#import <AppKit/NSNibLoading.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSRaise.h>

@implementation NSFontManager

static Class _fontManagerFactory;
static Class _fontPanelFactory;

+(NSFontManager *)sharedFontManager {
   NSString *name=@"NSFontManager";
   
   if(_fontManagerFactory!=Nil)
    name=NSStringFromClass(_fontManagerFactory);
   
   return NSThreadSharedInstance(name);
}

+(void)setFontManagerFactory:(Class)value {
   _fontManagerFactory=value;
}

+(void)setFontPanelFactory:(Class)value {
   _fontPanelFactory=value;
}

-init {
   _panel=nil;
   _action=@selector(changeFont:);
   _selectedFont=[[NSFont userFontOfSize:0] retain];
   _isMultiple=NO;
   return self;
}

-delegate {
   return _delegate;
}

-(SEL)action {
   return _action;
}

-(void)setDelegate:delegate {
   _delegate=delegate;
}

-(void)setAction:(SEL)value {
   _action=value;
}

- (NSFontAction)currentFontAction
{
    return _currentFontAction;
}

-(NSArray *)collectionNames {
   NSUnimplementedMethod();
   return nil;
}

-(BOOL)addCollection:(NSString *)name options:(NSInteger)options {
   NSUnimplementedMethod();
   return 0;
}

-(void)addFontDescriptors:(NSArray *)descriptors toCollection:(NSString *)name {
   NSUnimplementedMethod();
}

-(BOOL)removeCollection:(NSString *)name {
   NSUnimplementedMethod();
   return 0;
}

-(NSArray *)fontDescriptorsInCollection:(NSString *)name {
   NSUnimplementedMethod();
   return nil;
}

-(NSArray *)availableFonts {
   NSMutableArray *result=[NSMutableArray array];
   NSArray        *families=[NSFontFamily allFontFamilyNames];
   int             i,count=[families count];

   for(i=0;i<count;i++){
    NSString     *familyName=[families objectAtIndex:i];
    NSFontFamily *family=[NSFontFamily fontFamilyWithName:familyName];
    NSArray      *typefaces=[family typefaces];
    int           t,tcount=[typefaces count];

    for(t=0;t<tcount;t++){
     NSFontTypeface *typeface=[typefaces objectAtIndex:t];
     NSString       *name=[typeface name];

     [result addObject:name];
    }
   }

   return result;
}

-(NSArray *)availableFontFamilies {
   NSArray *families=[NSFontFamily allFontFamilyNames];

   if(![_delegate respondsToSelector:@selector(fontManager:willIncludeFont:)])
    return families;
   else {
    NSMutableArray *result=[NSMutableArray array];
    int             i,count=[families count];

    for(i=0;i<count;i++){
     NSString     *familyName=[families objectAtIndex:i];
     NSFontFamily *family=[NSFontFamily fontFamilyWithName:familyName];
     NSArray      *typefaces=[family typefaces];
     int           t,tcount=[typefaces count];

     for(t=0;t<tcount;t++){
      NSFontTypeface *typeface=[typefaces objectAtIndex:t];
      NSString       *name=[typeface name];

      if([_delegate fontManager:self willIncludeFont:name]){
       [result addObject:familyName];
       break;
      }
     }
    }

    return result;
   }
}

static NSFontTraitMask typefaceTraits(NSFontTypeface *typeface);

-(NSArray *)availableMembersOfFontFamily:(NSString *)familyName {
   NSMutableArray *result=[NSMutableArray array];
   NSFontFamily   *family=[NSFontFamily fontFamilyWithName:familyName];
   /* A family the system lacks has the faces drawn in its place. */
   if(family==nil)
    family=[NSFontFamily fontFamilyWithName:[O2Font_FT familyStandingInForFamily:familyName]];
   NSArray        *typefaces=[family typefaces];
   int             i,count=[typefaces count];

   for(i=0;i<count;i++){
    NSFontTypeface *typeface=[typefaces objectAtIndex:i];
    NSString       *name=[typeface name];
    NSString       *traitName=[typeface traitName];

    /* As on the reference: PostScript name, face name, weight (0–15,
       5 regular), traits. */
    [result addObject:[NSArray arrayWithObjects:name,traitName?traitName:@"",
      [NSNumber numberWithInteger:[typeface weight]],
      [NSNumber numberWithUnsignedInteger:typefaceTraits(typeface)], nil]];
   }

   return result;
}

-(NSArray *)availableFontNamesMatchingFontDescriptor:(NSFontDescriptor *)descriptor {
   NSUnimplementedMethod();
   return nil;
}

/* Whether a font's glyphs are all as wide: measured once per font. */
static BOOL fontIsFixedPitch(NSString *name) {
   static NSMutableDictionary *known=nil;
   NSNumber *answer;

   if(known==nil)
    known=[[NSMutableDictionary alloc] init];
   if((answer=[known objectForKey:name])==nil){
    NSFont *font=[NSFont fontWithName:name size:12];

    answer=[NSNumber numberWithBool:font!=nil && [font isFixedPitch]];
    [known setObject:answer forKey:name];
   }
   return [answer boolValue];
}

/* A typeface's traits, with NSFixedPitchFontMask when its glyphs are all
   as wide. */
static NSFontTraitMask typefaceTraits(NSFontTypeface *typeface) {
   NSFontTraitMask traits=[typeface traits];

   if(fontIsFixedPitch([typeface name]))
    traits|=NSFixedPitchFontMask;
   return traits;
}

/* Every face that has all of traits, by its PostScript name, in
   availableFonts' order; none for no traits (as the reference). */
-(NSArray *)availableFontNamesWithTraits:(NSFontTraitMask)traits {
   NSMutableArray *result=[NSMutableArray array];

   if(traits==0)
    return result;
   for(NSString *familyName in [NSFontFamily allFontFamilyNames])
    for(NSFontTypeface *typeface in [[NSFontFamily fontFamilyWithName:familyName] typefaces]){
     NSFontTraitMask have=[typeface traits];

     if(traits&NSFixedPitchFontMask && fontIsFixedPitch([typeface name]))
      have|=NSFixedPitchFontMask;
     if((have&traits)==traits)
      [result addObject:[typeface name]];
    }
   return result;
}

-(BOOL)fontNamed:(NSString *)name hasTraits:(NSFontTraitMask)traits {
	NSFont* font = [NSFont fontWithName: name size: 12];
	NSFontTraitMask fontTraits=[self traitsOfFont:font];
	return (traits & fontTraits) == traits;
}

-(NSFont *)fontWithFamily:(NSString *)familyName traits:(NSFontTraitMask)traits weight:(NSInteger)weight size:(CGFloat)size {
	/* Of the typefaces with the italic and bold traits asked for, the one
	   nearest weight (a hint; 9 when bold is asked for). */
	NSFontFamily *family=[NSFontFamily fontFamilyWithName:familyName];
	NSArray      *typefaces=[family typefaces];

	/* Minkar: a family asked for by a face's name, or by its name without
	   spaces ("DejaVuSans" for "DejaVu Sans", as a substituted font's
	   family comes back). */
	if([typefaces count]==0 && familyName!=nil){
		NSFontFamily *byFace=[NSFontFamily fontFamilyWithTypefaceName:familyName];
		NSString     *compact=[familyName stringByReplacingOccurrencesOfString:@" " withString:@""];

		if([[byFace typefaces] count]>0)
			family=byFace;
		else for(NSString *name in [NSFontFamily allFontFamilyNames])
			if([[name stringByReplacingOccurrencesOfString:@" " withString:@""] caseInsensitiveCompare:compact]==NSOrderedSame){
				family=[NSFontFamily fontFamilyWithName:name];
				break;
			}
		typefaces=[family typefaces];
	}
	NSString     *fontName=nil;
	int           target=(traits&NSBoldFontMask)?9:weight,bestDistance=0;

	for(NSFontTypeface *typeface in typefaces){
		NSFontTraitMask checkTraits=[typeface traits];

		if(((traits&NSItalicFontMask)==(checkTraits&NSItalicFontMask)) &&
		   ((traits&NSBoldFontMask)==(checkTraits&NSBoldFontMask))) {
			int distance=abs([typeface weight]-target);

			if(fontName==nil || distance<bestDistance){
				fontName=[typeface name];
				bestDistance=distance;
			}
		}
	}
	
	if (fontName == nil) {
		// match something!
		if ([typefaces count] > 0) {
			NSFontTypeface *typeface=[typefaces objectAtIndex:0];
			fontName = [typeface name];
		}
	}
	
	NSFont *font = nil;
	if (fontName != nil) {
		font = [NSFont fontWithName:fontName size:size];
	} else {
		NSLog(@"unable to match any font in faces '%@' of family '%@' with traits mask: %d", typefaces, familyName, traits);
		/* The family by its own name rather than no font. */
		font = [NSFont fontWithName:familyName size:size];
	}
	
	return font;
}

-(NSInteger)weightOfFont:(NSFont *)font {
   NSFontTypeface *typeface=[NSFontFamily fontTypefaceWithName:[font fontName]];

   return (typeface!=nil)?[typeface weight]:5;
}

-(NSFontTraitMask)traitsOfFont:(NSFont *)font {
   NSFontTypeface *typeface=[NSFontFamily fontTypefaceWithName:[font fontName]];

   return typeface!=nil?typefaceTraits(typeface):([font isFixedPitch]?NSFixedPitchFontMask:0);
}

-(NSString *)localizedNameForFamily:(NSString *)family face:(NSString *)face {
	if (face == nil) {
		return family;
	}
	return [NSString stringWithFormat: @"%@ %@", family, face];
}

-(void)setFontPanel:(NSFontPanel *)panel {
   panel=[panel retain];
   [_panel release];
   _panel=panel;
}

-(NSFontPanel *)fontPanel:(BOOL)create {
   /* Made in code, as the reference lays it out (it was a nib). */
   if(_panel==nil && create)
    _panel=[[NSFontPanel alloc] _initSharedPanel];

	if(![_panel setFrameUsingName:@"NSFontPanel"]) {
		[_panel center];
	}
    [_panel setFrameAutosaveName:@"NSFontPanel"];
	
	
   [_panel setPanelFont:_selectedFont isMultiple:_isMultiple];
   return _panel;
}

/* The font manager is one: its target is kept beside its instance
   variables, as a zeroing reference. */
static id actionTarget;
extern id objc_storeWeakOrNil(id *location,id object);   /* objc4's runtime ABI */

-target {
   return objc_loadWeak(&actionTarget);
}

-(void)setTarget:target {
   objc_storeWeakOrNil(&actionTarget,target);
}

-(BOOL)sendAction {
   return [NSApp sendAction:_action to:[self target] from:[NSFontManager sharedFontManager]];
}

-(BOOL)isEnabled {
   NSUnimplementedMethod();
   return 0;
}

-(BOOL)isMultiple {
   return _isMultiple;
}

-(NSFont *)selectedFont {
   return _selectedFont;
}

-(void)_configureMenu:(NSMenu *)menu forFont:(NSFont *)font {
   NSArray *items=[menu itemArray];
   int      i,count=[items count];

   for(i=0;i<count;i++){
    NSMenuItem *item=[items objectAtIndex:i];

    if([item hasSubmenu])
     [self _configureMenu:[item submenu] forFont:font];
    else if(sel_isEqual([item action],@selector(addFontTrait:)) && [item target]==self){
     unsigned        tag=[item tag];
     NSFontTraitMask traits=[self traitsOfFont:font];

     if(tag&(NSItalicFontMask|NSUnitalicFontMask)){
      if(traits&NSItalicFontMask){
       [item setTag:NSUnitalicFontMask];
       [item setTitle: NSLocalizedStringFromTableInBundle(@"Unitalic", nil, [NSBundle bundleForClass: [NSFontManager class]], @"Remove the italic font trait")];
      }
      else {
       [item setTag:NSItalicFontMask];
       [item setTitle: NSLocalizedStringFromTableInBundle(@"Italic", nil, [NSBundle bundleForClass: [NSFontManager class]], @"Add the italic font trait")];
      }
     }
     if(tag&(NSBoldFontMask|NSUnboldFontMask)){
      if(traits& NSBoldFontMask){
       [item setTag:NSUnboldFontMask];
       [item setTitle: NSLocalizedStringFromTableInBundle(@"Unbold", nil, [NSBundle bundleForClass: [NSFontManager class]], @"Remove the bold font trait")];
      }
      else {
       [item setTag:NSBoldFontMask];
		[item setTitle: NSLocalizedStringFromTableInBundle(@"Bold", nil, [NSBundle bundleForClass: [NSFontManager class]], @"Add the bold font trait")];
      }
     }
    }
   }
}

/* The font of the selection's attributes (NSFontAttributeName), as the
   font panel shows it. */
-(void)setSelectedAttributes:(NSDictionary *)attributes isMultiple:(BOOL)flag {
   NSFont *font=[attributes objectForKey:NSFontAttributeName];

   if(font!=nil)
    [self setSelectedFont:font isMultiple:flag];
}

-(void)setSelectedFont:(NSFont *)font isMultiple:(BOOL)flag {
   [_selectedFont autorelease];
   _selectedFont=[font retain];
   _isMultiple=flag;

   [[self fontPanel:NO] setPanelFont:font isMultiple:flag];
   [self _configureMenu:[NSApp mainMenu] forFont:font];
}

- (void)_udpdateSelectedFont
{
    if (_selectedFont) {
        NSFont *font = [self convertFont:_selectedFont];
        if (font && font != _selectedFont) {
            [self setSelectedFont:font isMultiple:_isMultiple];
        }
    }
}

-(NSFont *)convertFont:(NSFont *)font {
    
    if (font == nil) {
        return nil;
    }
    switch(_currentFontAction){
            
        case NSNoFontChangeAction:
            break;
            
        case NSViaPanelFontAction:
            font=[_panel panelConvertFont:font];
            break;
            
        case NSAddTraitFontAction:
            font=[self convertFont:font toHaveTrait:_currentTrait];
            break;
            
        case NSSizeUpFontAction:
            font=[self convertFont:font toSize:[font pointSize]+1];
            break;
            
        case NSSizeDownFontAction:{
            float ps=[font pointSize];
            if(ps>1) {
                ps-=1;
            }
            font=[self convertFont:font toSize:ps];
        }
            break;
            
        case NSHeavierFontAction:
            font=[self convertWeight:YES ofFont:font];
            break;
            
        case NSLighterFontAction:
            font=[self convertWeight:NO ofFont:font];
            break;
            
        case NSRemoveTraitFontAction:
            font=[self convertFont:font toNotHaveTrait:_currentTrait];
            break;
    }
    
    return font;
}


-(NSFont *)convertFont:(NSFont *)font toSize:(CGFloat)size {
   if(size==[font pointSize])
    return font;

   return [NSFont fontWithName:[font fontName] size:size];
}

- (BOOL)_canConvertFont:(NSFont*)font toHaveTrait: (NSFontTraitMask)addTraits
{
	NSFontFamily   *family = [NSFontFamily fontFamilyWithTypefaceName: [font fontName]];
	NSFontTypeface *typeface = [family typefaceWithName: [font fontName]];
	NSFontTraitMask traits = [typeface traits];
	
	if(addTraits & NSItalicFontMask) {
		traits |= NSItalicFontMask;
	}
	
	if(addTraits & NSBoldFontMask) {
		traits |= NSBoldFontMask;
	}
	
	if(addTraits & NSUnboldFontMask) {
		traits &= ~NSBoldFontMask;
	}
	
	if(addTraits & NSUnitalicFontMask) {
		traits &= ~NSItalicFontMask;
	}
	
	NSFontTypeface* newface = [family typefaceWithTraits:traits];
	return newface != nil;
}

-(NSFont *)convertFont:(NSFont *)font toHaveTrait:(NSFontTraitMask)addTraits {
    if (font == nil) {
        return nil;
    }

   NSFontFamily   *family=[NSFontFamily fontFamilyWithTypefaceName:[font fontName]];
   NSFontTypeface *typeface=[family typefaceWithName:[font fontName]];
   NSFontTraitMask traits=[typeface traits];
   NSFontTypeface *newface;

   if(addTraits&NSItalicFontMask)
    traits|=NSItalicFontMask;
   if(addTraits&NSBoldFontMask)
    traits|=NSBoldFontMask;
   if(addTraits&NSUnboldFontMask)
    traits&=~NSBoldFontMask;
   if(addTraits&NSUnitalicFontMask)
    traits&=~NSItalicFontMask;

   newface=[family typefaceWithTraits:traits];

	if(newface!=nil) {
		return [NSFont fontWithName:[newface name] size:[font pointSize]];
	}
   NSLog(@"%s failed, %@ %d",sel_getName(_cmd),[font fontName],addTraits);
   return font;
}

-(NSFont *)convertFont:(NSFont *)font toNotHaveTrait:(NSFontTraitMask)trait {
    if (font == nil) {
        return nil;
    }

	NSFontFamily   *family=[NSFontFamily fontFamilyWithName: [font familyName]];
	NSFontTypeface *typeface=[family typefaceWithName:[font fontName]];
	NSFontTraitMask traits=[typeface traits];
	traits &= ~trait; // remove the traits
	NSFontTypeface *newface;
		
	newface=[family typefaceWithTraits:traits];
	/* No face without every trait asked (the RTF writer asks for the
	   plain one with all of them): bold and italic alone taken away, the
	   face's other traits kept. */
	if(newface==nil)
		newface=[family typefaceWithTraits:[typeface traits] & ~(trait & (NSBoldFontMask|NSItalicFontMask))];
	
	if(newface!=nil) {
		return [NSFont fontWithName:[newface name] size:[font pointSize]];
	}
	NSLog(@"%s failed, %@ %d",sel_getName(_cmd),[font fontName],trait);
	return font;
}

-(NSFont *)convertFont:(NSFont *)font toFace:(NSString *)typeface {
    if (font == nil) {
        return nil;
    }

	NSFont *convertedFont = [NSFont fontWithName: typeface size: [font pointSize]];
    if (convertedFont) {
        return convertedFont;
    }
    
    // Return the original font if the conversion fails - same as Apple
    return font;
}

-(NSFont *)convertFont:(NSFont *)font toFamily:(NSString *)family {
    if (font == nil) {
        return nil;
    }

	// Get the current traits so we try and match them...
	NSFontFamily   *fontFamily=[NSFontFamily fontFamilyWithName: [font familyName]];
	NSFontTypeface *typeface=[fontFamily typefaceWithName:[font fontName]];
	NSFontTraitMask traits=[typeface traits];
	return [self fontWithFamily: family traits: traits weight: 5 size: [font pointSize]];
}

-(NSFont *)convertWeight:(BOOL)heavierNotLighter ofFont:(NSFont *)font {
    if (font == nil) {
        return nil;
    }

   /* The family's next typeface heavier or lighter, keeping italic. */
   NSFontFamily   *family=[NSFontFamily fontFamilyWithTypefaceName:[font fontName]];
   NSFontTypeface *current=[family typefaceWithName:[font fontName]];
   NSFontTypeface *best=nil;

   if(current==nil)
    return font;
   for(NSFontTypeface *typeface in [family typefaces]){
    int weight=[typeface _weightRank];

    if(([typeface traits]&NSItalicFontMask)!=([current traits]&NSItalicFontMask))
     continue;
    if(heavierNotLighter?(weight<=[current _weightRank] || (best!=nil && weight>=[best _weightRank]))
                        :(weight>=[current _weightRank] || (best!=nil && weight<=[best _weightRank])))
     continue;
    best=typeface;
   }
   return (best!=nil)?[NSFont fontWithName:[best name] size:[font pointSize]]:font;
}

/* The font panel's effect being sent (an underline, a color...) applied
   to a text's attributes; unchanged when none is being sent. */
-(NSDictionary *)convertAttributes:(NSDictionary *)attributes {
   if(_panel!=nil && [_panel respondsToSelector:@selector(_convertAttributes:)])
    return [_panel _convertAttributes:attributes];
   return attributes;
}

-(void)_fontPanelChangedAttributes:(NSFontPanel *)panel {
   [NSApp sendAction:@selector(changeAttributes:) to:nil from:self];
}

-(void)addFontTrait:sender {
    _currentTrait = [sender tag];
    _currentFontAction = NSAddTraitFontAction;

    [self sendAction];
    
    [self _udpdateSelectedFont];
}

-(void)modifyFont:sender {
    _currentFontAction=[sender tag];
   
    [self sendAction];
    
    [self _udpdateSelectedFont];
}

-(void)modifyFontViaPanel:sender {
    _currentFontAction = NSViaPanelFontAction;
    
    [self sendAction];
    
    [self _udpdateSelectedFont];
}

-(void)removeFontTrait:sender {
    _currentTrait = [sender tag];
    _currentFontAction = NSRemoveTraitFontAction;
    
    [self sendAction];
    
    [self _udpdateSelectedFont];
}

-(void)orderFrontFontPanel:sender {
   [[NSFontPanel sharedFontPanel] orderFront:sender];
}

-(void)orderFrontStylesPanel:sender {
   NSUnimplementedMethod();
}

#pragma mark -
#pragma mark Font Menu Support

- (BOOL)validateMenuItem:(NSMenuItem*)item
{
	BOOL valid = YES;
	SEL action = [item action];
	if (action == @selector(addFontTrait:)) {
		NSInteger tag = [item tag];
		valid = [self _canConvertFont: [self selectedFont] toHaveTrait: tag];
	}
	return valid;
}


static char fontMenuKey;
-(NSMenu *)_fontMenu {
   id value=objc_getAssociatedObject(self,&fontMenuKey);
   return (value!=nil)?value:nil;
}
-(void)setFontMenu:(NSMenu *)value {
   objc_setAssociatedObject(self,&fontMenuKey,value,OBJC_ASSOCIATION_RETAIN);
}

/* The font menu, made when asked for one that does not exist yet. */
-(NSMenu *)fontMenu:(BOOL)create {
   NSMenu *menu=[self _fontMenu];

   if(menu==nil && create){
    menu=[[[NSMenu alloc] initWithTitle:@"Font"] autorelease];
    [menu addItemWithTitle:@"Show Fonts" action:@selector(orderFrontFontPanel:) keyEquivalent:@"t"];
    [menu addItemWithTitle:@"Bold" action:@selector(addFontTrait:) keyEquivalent:@"b"];
    [menu addItemWithTitle:@"Italic" action:@selector(addFontTrait:) keyEquivalent:@"i"];
    [[menu itemAtIndex:1] setTag:NSBoldFontMask];
    [[menu itemAtIndex:2] setTag:NSItalicFontMask];
    [self setFontMenu:menu];
   }
   return menu;
}

@end
