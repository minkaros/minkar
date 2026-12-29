/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
 
 Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
 
 The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
 
 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - Christopher Lloyd <cjwl@objc.net>
#import <AppKit/NSRichTextWriter.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSFontManager.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSTextAttachment.h>
#import <AppKit/NSFileWrapper.h>
#import <objc/runtime.h>

@implementation NSRichTextWriter

-initWithAttributedString:(NSAttributedString *)attributedString range:(NSRange)range {
    _attributedString=[attributedString retain];
    _string=[[_attributedString string] retain];
    _range=range;
    _data=[NSMutableData new];
    return self;
}

-(void)dealloc {
    [_attributedString release];
    [_string release];
    [_data release];
    [super dealloc];
}

+(NSData *)dataWithAttributedString:(NSAttributedString *)attributedString range:(NSRange)range {
    NSRichTextWriter *writer=[[self alloc] initWithAttributedString:attributedString range:range];
    NSData           *result=[[[writer generateData] retain] autorelease];
    
    [writer release];
    
    return result;
}

-(void)appendCString:(const char *)cString {
    [_data appendBytes:cString length:strlen(cString)];
}

/* In blocks of a fixed size: a stack array as long as the range and an
   alloca() of up to 9 bytes a character (a text of a document with no
   change of attributes, copied or saved) ran past a thread's stack. Each
   character is written on its own, so the bytes are the same. */
enum { kRichTextBlock=256, kRichTextMaxBytes=9 }; // unicode is encoded as '\uXXXXXX?'

-(void)appendStringFromRange:(NSRange)range {
    unichar        buffer[kRichTextBlock];
    unsigned char  ansi[kRichTextBlock*kRichTextMaxBytes+1];
    NSUInteger     done;

    for(done=0;done<range.length;done+=kRichTextBlock){
        NSUInteger i,length=MIN((NSUInteger)kRichTextBlock,range.length-done),ansiLength=0;

        [_string getCharacters:buffer range:NSMakeRange(range.location+done,length)];
        for(i=0;i<length;i++){
            unichar code=buffer[i];

            if(code=='\n'){
                ansi[ansiLength++]='\\';
                ansi[ansiLength++]='\n';
            }
            else if(code=='\\' || code=='{' || code=='}'){
                /* Minkar: braces are escaped too, as RTF requires, so that text
                   with them is read back as it was. */
                ansi[ansiLength++]='\\';
                ansi[ansiLength++]=code;
            }
            else if(code>127){
                // "= \u<code>?" where "?" is a substitution char for readers not supporting

                int len = snprintf((char*)ansi+ansiLength, sizeof(ansi)-ansiLength, "\\u%d?", code);
                ansiLength += len;
            }
            else {
                ansi[ansiLength++]=code;
            }
        }

        [_data appendBytes:ansi length:ansiLength];
    }
}

/* Minkar: RTFD's text (RTFDFileWrapperFromRange:documentAttributes:): each
   attachment character whose attachment has a file is written as a
   NeXTGraphic group naming the file, which goes beside the text in the
   package under that name; NSRichTextReader reads such a group back as the
   attachment (the name up to the next control word). The size is the cell's,
   in twips. Other characters of the range are written as text. */
static char fileWrappersKey;

-(void)appendAttachment:(NSTextAttachment *)attachment range:(NSRange)range fileWrappers:(NSMutableDictionary *)wrappers {
    NSFileWrapper *wrapper=[attachment fileWrapper];
    NSUInteger     i;

    for(i=range.location;i<NSMaxRange(range);i++){
        if([_string characterAtIndex:i]!=NSAttachmentCharacter || wrapper==nil){
            [self appendStringFromRange:NSMakeRange(i,1)];
            continue;
        }
        NSString *name=[wrapper preferredFilename];
        NSString *base,*extension;
        NSUInteger counter=1;
        NSSize    size=[[attachment attachmentCell] cellSize];

        if([name length]==0)
            name=[wrapper filename];
        if([name length]==0 || [name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\\{}/"]].location!=NSNotFound)
            name=@"Attachment";
        base=[name stringByDeletingPathExtension];
        extension=[name pathExtension];
        while([wrappers objectForKey:name]!=nil && [wrappers objectForKey:name]!=wrapper)
            name=[NSString stringWithFormat:@"%@ %lu%@%@",base,(unsigned long)counter++,[extension length]?@".":@"",extension];
        [wrappers setObject:wrapper forKey:name];
        [self appendCString:"{{\\NeXTGraphic "];
        [self appendCString:[name UTF8String]];
        [self appendCString:[[NSString stringWithFormat:@" \\width%ld \\height%ld}}",(long)(size.width*20),(long)(size.height*20)] UTF8String]];
    }
}

+(NSData *)RTFDTextWithAttributedString:(NSAttributedString *)attributedString range:(NSRange)range fileWrappers:(NSMutableDictionary *)wrappers {
    NSRichTextWriter *writer=[[self alloc] initWithAttributedString:attributedString range:range];
    NSData           *result;

    objc_setAssociatedObject(writer,&fileWrappersKey,wrappers,OBJC_ASSOCIATION_RETAIN);
    result=[[[writer generateData] retain] autorelease];
    objc_setAssociatedObject(writer,&fileWrappersKey,nil,OBJC_ASSOCIATION_RETAIN);
    [writer release];
    return result;
}

-(void)writeRichText {
    [self appendCString:"{\\rtf1\\ansi "];
    
    // Pass 1 : create the font & color tables
    NSMutableArray *colors = [NSMutableArray array];
    NSMutableArray *fonts = [NSMutableArray array];
    
    NSUInteger  location=_range.location;
    NSUInteger  limit=NSMaxRange(_range);
    while(location<limit){
        NSRange         effectiveRange;
        NSDictionary   *attributes=[_attributedString attributesAtIndex:location effectiveRange:&effectiveRange];
        NSFont         *font=[attributes objectForKey:NSFontAttributeName];
        NSColor        *fontColor = [attributes objectForKey:NSForegroundColorAttributeName];
        NSColor        *backgroundColor = [attributes objectForKey:NSBackgroundColorAttributeName];
        NSColor        *underlineColor = [attributes objectForKey:NSUnderlineColorAttributeName];
        
        fontColor = [fontColor colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
        backgroundColor = [backgroundColor colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
        underlineColor = [underlineColor colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
        
        // Put there the font name without the italic/bold.. attributes
        NSFont *plainFont = [[NSFontManager sharedFontManager] convertFont:font toNotHaveTrait:0xFFFFFF];
        NSString *fontName = [plainFont fontName];
        if (fontName && [fonts containsObject:fontName] == NO) {
            [fonts addObject:fontName];
        }
        if (fontColor && [colors containsObject:fontColor] == NO) {
            [colors addObject:fontColor];
        }
        if (backgroundColor && [colors containsObject:backgroundColor] == NO) {
            [colors addObject:backgroundColor];
            NSColor *whiteColor = [NSColor colorWithCalibratedRed:1. green:1. blue:1. alpha:1.];
            if ([colors containsObject:whiteColor] == NO) {
                [colors addObject:whiteColor];
            }
        }
        if (underlineColor && [colors containsObject:underlineColor] == NO) {
            [colors addObject:underlineColor];
        }
        
        if(effectiveRange.location<location){
            effectiveRange.length=NSMaxRange(effectiveRange)-location;
            effectiveRange.location=location;
        }
        if(NSMaxRange(effectiveRange)>limit)
            effectiveRange.length=limit-effectiveRange.location;
        
        location=NSMaxRange(effectiveRange);
    }
    
    // Output the tables
    if (colors.count) {
        [self appendCString:"{\\colortbl "];
        for (NSColor *color in colors) {
            NSString *str = [NSString stringWithFormat:@"\\red%ld\\green%ld\\blue%ld;", lroundf(color.redComponent*255), lroundf(color.greenComponent*255), lroundf(color.blueComponent*255)];
            [self appendCString:[str UTF8String]];
        }
        [self appendCString:"}"];
    }
    if (fonts.count) {
        [self appendCString:"{\\fonttbl "];
        int i = 0;
        for (NSString *fontName in fonts) {
            NSString *str = [NSString stringWithFormat:@"\\f%d\\fnil\\fcharset0 %@;", i++, fontName];
            [self appendCString:[str UTF8String]];
        }
        [self appendCString:"}"];
    }
    NSUInteger currentFontIdx = NSNotFound;
    BOOL isBold = NO;
    BOOL isItalic = NO;
    NSUInteger currentColorIdx = NSNotFound;
    NSUInteger currentBackgroundColorIdx = NSNotFound;
    NSUInteger currentUnderlineColorIdx = NSNotFound;
    NSInteger currentUnderlineStyle = NSUnderlineStyleNone;
    BOOL isStruck = NO;
    NSParagraphStyle *currentParagraph = nil;
    
    // Pass 2 : output the text & attributes
    location=_range.location;
    limit=NSMaxRange(_range);
    while(location<limit){
        NSRange         effectiveRange;
        NSDictionary   *attributes=[_attributedString attributesAtIndex:location effectiveRange:&effectiveRange];
        NSFont         *font=[attributes objectForKey:NSFontAttributeName];
        NSFont *plainFont = [[NSFontManager sharedFontManager] convertFont:font toNotHaveTrait:0xFFFFFF];
        NSFontTraitMask traits=[[NSFontManager sharedFontManager] traitsOfFont:font];
        NSColor *color = [attributes objectForKey:NSForegroundColorAttributeName];
        NSColor *backgroundColor = [attributes objectForKey:NSBackgroundColorAttributeName];
        NSColor *underlineColor = [attributes objectForKey:NSUnderlineColorAttributeName];
        NSInteger underlineStyle = [[attributes objectForKey:NSUnderlineStyleAttributeName] integerValue];
        
        if(effectiveRange.location<location){
            effectiveRange.length=NSMaxRange(effectiveRange)-location;
            effectiveRange.location=location;
        }
        if(NSMaxRange(effectiveRange)>limit)
            effectiveRange.length=limit-effectiveRange.location;
        
        /* Minkar: the paragraph's alignment, line height multiple and
           indents (\pard resets them), where a paragraph's style changes. */
        NSParagraphStyle *paragraph = [attributes objectForKey:NSParagraphStyleAttributeName];
        if (paragraph != currentParagraph && ![paragraph isEqual:currentParagraph]) {
            NSParagraphStyle *p = paragraph ?: [NSParagraphStyle defaultParagraphStyle];
            const char *align = "\\ql";
            switch ([p alignment]) {
                case NSCenterTextAlignment: align = "\\qc"; break;
                case NSRightTextAlignment: align = "\\qr"; break;
                case NSJustifiedTextAlignment: align = "\\qj"; break;
                default: break;
            }
            NSMutableString *pard = [NSMutableString stringWithFormat:@"\\pard%s", align];
            if ([p lineHeightMultiple] > 0 && [p lineHeightMultiple] != 1)
                [pard appendFormat:@"\\sl%ld\\slmult1", lround([p lineHeightMultiple] * 240)];
            if ([p headIndent] != 0 || [p firstLineHeadIndent] != 0)
                [pard appendFormat:@"\\li%ld\\fi%ld", lround([p headIndent] * 20),
                    lround(([p firstLineHeadIndent] - [p headIndent]) * 20)];
            [pard appendString:@" "];
            [self appendCString:[pard UTF8String]];
            currentParagraph = paragraph;
        }

        BOOL struck = [[attributes objectForKey:NSStrikethroughStyleAttributeName] integerValue] != 0;
        if (struck != isStruck)
            [self appendCString:struck ? "\\strike " : "\\strike0 "];
        isStruck = struck;

        if((traits&NSBoldFontMask) && (isBold == NO))
            [self appendCString:"\\b "];
        
        if(((traits&NSBoldFontMask) == 0) && (isBold == YES))
            [self appendCString:"\\b0 "];
        isBold = (traits&NSBoldFontMask) != 0;
        
        if((traits&NSItalicFontMask) && isItalic == NO)
            [self appendCString:"\\i "];
        
        if(((traits&NSItalicFontMask) == 0) && (isItalic == YES))
            [self appendCString:"\\i0 "];
        isItalic = (traits&NSItalicFontMask) != 0;
        
        if (underlineStyle != currentUnderlineStyle) {
            switch (underlineStyle) {
                case NSUnderlineStyleNone:
                    [self appendCString:"\\ulnone "];
                    break;
                case NSUnderlineStyleSingle:
                    [self appendCString:"\\ul "];
                    break;
                case NSUnderlineStyleThick:
                    [self appendCString:"\\ulth "];
                    break;
                case NSUnderlineStyleDouble:
                    [self appendCString:"\\uldb "];
                    break;
                default:
                    break;
            }
            currentUnderlineStyle = underlineStyle;
        }
        
        if (color) {
            color = [color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
            NSUInteger idx = [colors indexOfObject:color];
            if (idx != NSNotFound && idx != currentColorIdx) {
                NSString *colorNum = [NSString stringWithFormat:@"\\cf%ld ", (unsigned long)idx];
                [self appendCString:[colorNum UTF8String]];
                currentColorIdx = idx;
            }
        }
        if (underlineColor) {
            underlineColor = [underlineColor colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
            NSUInteger idx = [colors indexOfObject:underlineColor];
            if (idx != NSNotFound && idx != currentUnderlineColorIdx) {
                NSString *colorNum = [NSString stringWithFormat:@"\\ulc%ld ", (unsigned long)idx];
                [self appendCString:[colorNum UTF8String]];
                currentUnderlineColorIdx = idx;
            }
        }
        if (backgroundColor == nil && currentBackgroundColorIdx != NSNotFound) {
            backgroundColor = [NSColor whiteColor];
        }
        if (backgroundColor) {
            backgroundColor = [backgroundColor colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
            NSUInteger idx = [colors indexOfObject:backgroundColor];
            if (idx != NSNotFound && idx != currentBackgroundColorIdx) {
                NSString *colorNum = [NSString stringWithFormat:@"\\cb%ld ", (unsigned long)idx];
                [self appendCString:[colorNum UTF8String]];
                currentBackgroundColorIdx = idx;
            }
        }
        
        if (font) {
            NSUInteger idx = [fonts indexOfObject:[plainFont fontName]];
            if (idx != NSNotFound && idx != currentFontIdx) {
                NSString *fontNum = [NSString stringWithFormat:@"\\f%ld ", (unsigned long)idx];
                [self appendCString:[fontNum UTF8String]];
                currentFontIdx = idx;
            }
            NSString *fontSize = [NSString stringWithFormat:@"\\fs%d ", (int)([font pointSize]*2.)];
            [self appendCString:[fontSize UTF8String]];
        }
        
        NSTextAttachment *attachment=[attributes objectForKey:NSAttachmentAttributeName];
        NSMutableDictionary *wrappers=objc_getAssociatedObject(self,&fileWrappersKey);

        if(attachment!=nil && wrappers!=nil)
            [self appendAttachment:attachment range:effectiveRange fileWrappers:wrappers];
        else
            [self appendStringFromRange:effectiveRange];
        
        location=NSMaxRange(effectiveRange);
    }
    [self appendCString:"}"];
}

-(NSData *)generateData {
    [self writeRichText];
    return _data;
}

@end
