/* SPDX-License-Identifier: BSD-2-Clause
   Copyright (c) 2026 The Minkar contributors
   Part of Minkar. */

/* The office documents NSAttributedString reads and writes
   (NSAttributedString.m): OpenDocument text (OASIS ODF 1.2, part 1: the
   package, content.xml, its text and style elements), Office Open XML
   WordprocessingML (ECMA-376: the package's parts and relationships,
   word/document.xml) and web archives (a property list whose main resource
   is HTML). What is kept: the text and its paragraphs, each run's font
   (family, size, bold, italic), color and underline, paragraphs'
   alignment, and links.

   Every document read is taken as untrusted: the zip reader (PKWARE's
   APPNOTE.TXT) only finds the parts it needs by name, inside the archive's
   bounds, and inflates no more than a fixed amount in all; the XML reader
   refuses a document type declaration, so no entity but XML's five and
   character references is ever expanded, internal or external, and nests
   no deeper than a fixed depth. Nothing read is written to disk or
   fetched. The limits are Minkar's own. */

#import <AppKit/NSAttributedString.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSFontManager.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSTextAttachment.h>
#import <Foundation/Foundation.h>
#include <zlib.h>
#include <string.h>

#define kMaxArchiveBytes   (64u * 1024 * 1024)   /* a document read */
#define kMaxInflatedBytes  (64u * 1024 * 1024)   /* all its parts, inflated */
#define kMaxXMLDepth       256
#define kMaxSpaces         1024                  /* one text:s */

static NSError *documentError(NSInteger code) {
   return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:nil];
}

#pragma mark - Zip (APPNOTE.TXT)

static uint16_t le16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static uint32_t le32(const uint8_t *p) { return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24); }

/* The part of the archive with the name, inflated; nil when there is none,
   or when it is damaged, encrypted, of a method other than stored and
   deflated, or larger than what *budget still allows (which it takes). */
static NSData *zipPart(NSData *archive, const char *name, size_t *budget) {
   const uint8_t *bytes = [archive bytes];
   size_t         length = [archive length], nameLength = strlen(name), end, i, entries, cdOffset, cdSize, p;

   if (length < 22 || length > kMaxArchiveBytes)
      return nil;
   /* The end of the central directory: at most a 64 KiB comment after it. */
   end = (size_t)-1;
   for (i = length - 22;; i--) {
      if (le32(bytes + i) == 0x06054b50) { end = i; break; }
      if (i == 0 || length - 22 - i >= 65535)
         break;
   }
   if (end == (size_t)-1)
      return nil;
   entries = le16(bytes + end + 10);
   cdSize = le32(bytes + end + 12);
   cdOffset = le32(bytes + end + 16);
   if (cdOffset > end || cdSize > end - cdOffset)
      return nil;

   for (p = cdOffset, i = 0; i < entries; i++) {
      if (p + 46 > cdOffset + cdSize || le32(bytes + p) != 0x02014b50)
         return nil;
      uint16_t flags = le16(bytes + p + 8), method = le16(bytes + p + 10);
      uint32_t crc = le32(bytes + p + 16), packed = le32(bytes + p + 20), size = le32(bytes + p + 24);
      size_t   n = le16(bytes + p + 28), extra = le16(bytes + p + 30), comment = le16(bytes + p + 32);
      size_t   local = le32(bytes + p + 42);

      if (p + 46 + n + extra + comment > cdOffset + cdSize)
         return nil;
      if (n != nameLength || memcmp(bytes + p + 46, name, n) != 0) {
         p += 46 + n + extra + comment;
         continue;
      }
      /* Found: its data, inside the archive, before the directory. */
      if ((flags & 1) || packed == 0xffffffff || size == 0xffffffff || local + 30 > cdOffset ||
          le32(bytes + local) != 0x04034b50)
         return nil;
      size_t start = local + 30 + le16(bytes + local + 26) + le16(bytes + local + 28);
      if (start > cdOffset || packed > cdOffset - start || size > *budget)
         return nil;

      NSMutableData *out = [NSMutableData dataWithLength:size];
      if (method == 0) {
         if (packed != size)
            return nil;
         memcpy([out mutableBytes], bytes + start, size);
      } else if (method == 8) {
         z_stream z;

         memset(&z, 0, sizeof(z));
         if (inflateInit2(&z, -MAX_WBITS) != Z_OK)
            return nil;
         z.next_in = (Bytef *)(bytes + start);
         z.avail_in = packed;
         z.next_out = [out mutableBytes];
         z.avail_out = size;
         int status = inflate(&z, Z_FINISH);
         BOOL whole = (status == Z_STREAM_END && z.total_out == size);
         inflateEnd(&z);
         if (!whole)
            return nil;
      } else
         return nil;
      if (crc32(0, [out bytes], size) != crc)
         return nil;
      *budget -= size;
      return out;
   }
   return nil;
}

static BOOL isZip(NSData *data) {
   return [data length] >= 4 && memcmp([data bytes], "PK\003\004", 4) == 0;
}

/* A zip archive of stored parts, in the order given (a package's first
   part, as ODF's mimetype, comes first and uncompressed). */
@interface _NSZipWriter : NSObject {
   NSMutableData *_archive;
   NSMutableData *_directory;
   uint16_t       _count;
}
-(void)addPart:(NSString *)name data:(NSData *)data;
-(NSData *)archive;
@end

@implementation _NSZipWriter

-init {
   self = [super init];
   _archive = [[NSMutableData alloc] init];
   _directory = [[NSMutableData alloc] init];
   return self;
}

-(void)dealloc {
   [_archive release];
   [_directory release];
   [super dealloc];
}

static void put16(NSMutableData *d, uint16_t v) { uint8_t b[2] = { (uint8_t)v, (uint8_t)(v >> 8) }; [d appendBytes:b length:2]; }
static void put32(NSMutableData *d, uint32_t v) { uint8_t b[4] = { (uint8_t)v, (uint8_t)(v >> 8), (uint8_t)(v >> 16), (uint8_t)(v >> 24) }; [d appendBytes:b length:4]; }

-(void)addPart:(NSString *)name data:(NSData *)data {
   NSData  *nameBytes = [name dataUsingEncoding:NSUTF8StringEncoding];
   uint32_t crc = (uint32_t)crc32(0, [data bytes], (uInt)[data length]), size = (uint32_t)[data length];
   uint32_t offset = (uint32_t)[_archive length];
   /* 1 January 1980, 00:00, in MS-DOS form: the archive carries no date. */
   const uint16_t time = 0, date = (0 << 9) | (1 << 5) | 1;

   put32(_archive, 0x04034b50); put16(_archive, 20); put16(_archive, 0x0800); put16(_archive, 0);
   put16(_archive, time); put16(_archive, date); put32(_archive, crc); put32(_archive, size); put32(_archive, size);
   put16(_archive, (uint16_t)[nameBytes length]); put16(_archive, 0);
   [_archive appendData:nameBytes];
   [_archive appendData:data];

   put32(_directory, 0x02014b50); put16(_directory, 20); put16(_directory, 20); put16(_directory, 0x0800);
   put16(_directory, 0); put16(_directory, time); put16(_directory, date); put32(_directory, crc);
   put32(_directory, size); put32(_directory, size); put16(_directory, (uint16_t)[nameBytes length]);
   put16(_directory, 0); put16(_directory, 0); put16(_directory, 0); put16(_directory, 0); put32(_directory, 0);
   put32(_directory, offset);
   [_directory appendData:nameBytes];
   _count++;
}

-(NSData *)archive {
   NSMutableData *result = [NSMutableData dataWithData:_archive];
   uint32_t       offset = (uint32_t)[_archive length];

   [result appendData:_directory];
   put32(result, 0x06054b50); put16(result, 0); put16(result, 0); put16(result, _count); put16(result, _count);
   put32(result, (uint32_t)[_directory length]); put32(result, offset); put16(result, 0);
   return result;
}

@end

#pragma mark - XML (strict, no document type declaration)

/* What the reader reports: each element by its namespace and local name
   ("uri|local"), its attributes keyed the same way (an attribute without a
   prefix has no namespace: "|local"), and its text. */
@protocol _NSXMLHandler
-(void)start:(NSString *)element attributes:(NSDictionary *)attributes;
-(void)end:(NSString *)element;
-(void)text:(NSString *)text;
@end

typedef struct {
   const uint8_t *b;
   size_t         n, i;
} XMLInput;

static BOOL isNameChar(uint8_t c) {
   return c == ':' || c == '_' || c == '-' || c == '.' || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
          (c >= '0' && c <= '9') || c >= 0x80;
}

static BOOL skipSpace(XMLInput *in) {
   while (in->i < in->n && (in->b[in->i] == ' ' || in->b[in->i] == '\t' || in->b[in->i] == '\n' || in->b[in->i] == '\r'))
      in->i++;
   return in->i < in->n;
}

static BOOL startsWith(XMLInput *in, const char *s) {
   size_t l = strlen(s);
   return in->n - in->i >= l && memcmp(in->b + in->i, s, l) == 0;
}

/* Skips past the next occurrence of s. */
static BOOL skipPast(XMLInput *in, const char *s) {
   size_t l = strlen(s);
   for (; in->i + l <= in->n; in->i++)
      if (memcmp(in->b + in->i, s, l) == 0) {
         in->i += l;
         return YES;
      }
   return NO;
}

static NSString *nameAt(XMLInput *in) {
   size_t start = in->i;
   while (in->i < in->n && isNameChar(in->b[in->i]))
      in->i++;
   if (in->i == start)
      return nil;
   return [[[NSString alloc] initWithBytes:in->b + start length:in->i - start encoding:NSUTF8StringEncoding] autorelease];
}

/* Text with its references replaced: XML's five entities and character
   references; any other entity is an error (none can be declared). */
static NSString *decodeText(const uint8_t *b, size_t n) {
   NSMutableString *out = [NSMutableString string];
   size_t           i = 0, run = 0;

   while (i < n) {
      if (b[i] != '&') {
         i++;
         continue;
      }
      if (i > run) {
         NSString *piece = [[NSString alloc] initWithBytes:b + run length:i - run encoding:NSUTF8StringEncoding];
         if (piece == nil)
            return nil;
         [out appendString:piece];
         [piece release];
      }
      size_t semi = i + 1;
      while (semi < n && semi - i <= 12 && b[semi] != ';')
         semi++;
      if (semi >= n || b[semi] != ';')
         return nil;
      const char *ref = (const char *)b + i + 1;
      size_t      refLength = semi - i - 1;
      if (refLength == 3 && memcmp(ref, "amp", 3) == 0) [out appendString:@"&"];
      else if (refLength == 2 && memcmp(ref, "lt", 2) == 0) [out appendString:@"<"];
      else if (refLength == 2 && memcmp(ref, "gt", 2) == 0) [out appendString:@">"];
      else if (refLength == 4 && memcmp(ref, "quot", 4) == 0) [out appendString:@"\""];
      else if (refLength == 4 && memcmp(ref, "apos", 4) == 0) [out appendString:@"'"];
      else if (refLength >= 2 && ref[0] == '#') {
         unsigned long code = 0;
         BOOL          hex = (ref[1] == 'x');
         size_t        k;

         for (k = hex ? 2 : 1; k < refLength; k++) {
            char c = ref[k];
            int  digit = (c >= '0' && c <= '9') ? c - '0' : (hex && c >= 'a' && c <= 'f') ? c - 'a' + 10 :
                         (hex && c >= 'A' && c <= 'F') ? c - 'A' + 10 : -1;
            if (digit < 0 || code > 0x10ffff)
               return nil;
            code = code * (hex ? 16 : 10) + (unsigned long)digit;
         }
         if (k == (hex ? 2u : 1u) || code == 0 || code > 0x10ffff || (code >= 0xd800 && code <= 0xdfff))
            return nil;
         if (code > 0xffff) {
            unichar pair[2] = { (unichar)(0xd800 + ((code - 0x10000) >> 10)), (unichar)(0xdc00 + ((code - 0x10000) & 0x3ff)) };
            CFStringAppendCharacters((CFMutableStringRef)out, pair, 2);
         } else {
            unichar c = (unichar)code;
            CFStringAppendCharacters((CFMutableStringRef)out, &c, 1);
         }
      } else
         return nil;
      i = run = semi + 1;
   }
   if (n > run) {
      NSString *piece = [[NSString alloc] initWithBytes:b + run length:n - run encoding:NSUTF8StringEncoding];
      if (piece == nil)
         return nil;
      [out appendString:piece];
      [piece release];
   }
   return out;
}

/* "prefix:local" in the scopes' namespaces; nil for an unknown prefix. */
static NSString *resolveName(NSString *qualified, NSArray *scopes, BOOL isAttribute) {
   NSRange   colon = [qualified rangeOfString:@":"];
   NSString *prefix = colon.location == NSNotFound ? @"" : [qualified substringToIndex:colon.location];
   NSString *local = colon.location == NSNotFound ? qualified : [qualified substringFromIndex:NSMaxRange(colon)];
   NSString *uri = nil;

   if ([prefix isEqualToString:@"xml"])
      uri = @"http://www.w3.org/XML/1998/namespace";
   else if (isAttribute && [prefix length] == 0)
      uri = @"";
   else
      for (NSDictionary *scope in [scopes reverseObjectEnumerator])
         if ((uri = [scope objectForKey:prefix]) != nil)
            break;
   if (uri == nil)
      uri = [prefix length] == 0 ? @"" : nil;
   return uri == nil ? nil : [NSString stringWithFormat:@"%@|%@", uri, local];
}

static BOOL parseXML(NSData *data, id <_NSXMLHandler> handler) {
   XMLInput        in = { [data bytes], [data length], 0 };
   NSMutableArray *stack = [NSMutableArray array], *scopes = [NSMutableArray array];
   BOOL            seenRoot = NO;

   if (in.n >= 3 && memcmp(in.b, "\xef\xbb\xbf", 3) == 0)
      in.i = 3;
   while (in.i < in.n) {
      if (in.b[in.i] != '<') {
         size_t start = in.i;
         while (in.i < in.n && in.b[in.i] != '<')
            in.i++;
         if ([stack count] == 0)
            continue;   /* outside the root: only white space is allowed, and ignored */
         NSString *text = decodeText(in.b + start, in.i - start);
         if (text == nil)
            return NO;
         [handler text:text];
         continue;
      }
      if (startsWith(&in, "<?")) {
         if (!skipPast(&in, "?>"))
            return NO;
         continue;
      }
      if (startsWith(&in, "<!--")) {
         if (!skipPast(&in, "-->"))
            return NO;
         continue;
      }
      if (startsWith(&in, "<![CDATA[")) {
         size_t start = in.i + 9;
         in.i = start;
         if (!skipPast(&in, "]]>") || [stack count] == 0)
            return NO;
         NSString *text = [[[NSString alloc] initWithBytes:in.b + start length:in.i - 3 - start encoding:NSUTF8StringEncoding] autorelease];
         if (text == nil)
            return NO;
         [handler text:text];
         continue;
      }
      if (startsWith(&in, "<!"))
         return NO;   /* a document type declaration, with its entities: refused */
      if (startsWith(&in, "</")) {
         in.i += 2;
         NSString *name = nameAt(&in);
         skipSpace(&in);
         if (name == nil || in.i >= in.n || in.b[in.i] != '>' || [stack count] == 0 ||
             ![[[stack lastObject] objectAtIndex:0] isEqualToString:name])
            return NO;
         in.i++;
         [handler end:[[stack lastObject] objectAtIndex:1]];
         [stack removeLastObject];
         [scopes removeLastObject];
         continue;
      }
      /* A start tag. */
      in.i++;
      NSString            *name = nameAt(&in);
      NSMutableDictionary *raw = [NSMutableDictionary dictionary], *scope = [NSMutableDictionary dictionary];
      BOOL                 empty = NO;

      if (name == nil || (seenRoot && [stack count] == 0) || [stack count] >= kMaxXMLDepth)
         return NO;
      for (;;) {
         if (!skipSpace(&in))
            return NO;
         if (in.b[in.i] == '>') { in.i++; break; }
         if (startsWith(&in, "/>")) { in.i += 2; empty = YES; break; }
         NSString *attribute = nameAt(&in);
         skipSpace(&in);
         if (attribute == nil || in.i >= in.n || in.b[in.i] != '=')
            return NO;
         in.i++;
         skipSpace(&in);
         if (in.i >= in.n || (in.b[in.i] != '"' && in.b[in.i] != '\''))
            return NO;
         uint8_t quote = in.b[in.i++];
         size_t  start = in.i;
         while (in.i < in.n && in.b[in.i] != quote && in.b[in.i] != '<')
            in.i++;
         if (in.i >= in.n || in.b[in.i] != quote)
            return NO;
         NSString *value = decodeText(in.b + start, in.i - start);
         in.i++;
         if (value == nil || [raw objectForKey:attribute] != nil)
            return NO;
         if ([attribute isEqualToString:@"xmlns"])
            [scope setObject:value forKey:@""];
         else if ([attribute hasPrefix:@"xmlns:"])
            [scope setObject:value forKey:[attribute substringFromIndex:6]];
         else
            [raw setObject:value forKey:attribute];
      }
      [scopes addObject:scope];
      NSString            *element = resolveName(name, scopes, NO);
      NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
      if (element == nil)
         return NO;
      for (NSString *attribute in raw) {
         NSString *key = resolveName(attribute, scopes, YES);
         if (key == nil)
            return NO;
         [attributes setObject:[raw objectForKey:attribute] forKey:key];
      }
      seenRoot = YES;
      [handler start:element attributes:attributes];
      if (empty) {
         [handler end:element];
         [scopes removeLastObject];
      } else
         [stack addObject:[NSArray arrayWithObjects:name, element, nil]];
   }
   return seenRoot && [stack count] == 0;
}

static void appendEscapedXML(NSMutableString *xml, NSString *text) {
   NSUInteger i, length = [text length];

   for (i = 0; i < length; i++) {
      unichar c = [text characterAtIndex:i];

      switch (c) {
      case '&': [xml appendString:@"&amp;"]; break;
      case '<': [xml appendString:@"&lt;"]; break;
      case '>': [xml appendString:@"&gt;"]; break;
      case '"': [xml appendString:@"&quot;"]; break;
      default:
         /* XML 1.0 has no other control characters. */
         if (c >= 0x20 || c == '\t' || c == '\n' || c == '\r')
            CFStringAppendCharacters((CFMutableStringRef)xml, &c, 1);
         break;
      }
   }
}

#pragma mark - Runs

/* A run's look, as both formats keep it. */
typedef struct {
   NSString *family;      /* nil: the default */
   CGFloat   size;        /* 0: the default */
   int       bold, italic, underline;   /* -1: not said */
   NSColor  *color;
   NSString *link;
} RunStyle;

static RunStyle emptyStyle(void) {
   RunStyle s = { nil, 0, -1, -1, -1, nil, nil };
   return s;
}

/* Later wins where it says something. */
static RunStyle mergeStyle(RunStyle base, RunStyle over) {
   if (over.family != nil) base.family = over.family;
   if (over.size > 0) base.size = over.size;
   if (over.bold >= 0) base.bold = over.bold;
   if (over.italic >= 0) base.italic = over.italic;
   if (over.underline >= 0) base.underline = over.underline;
   if (over.color != nil) base.color = over.color;
   if (over.link != nil) base.link = over.link;
   return base;
}

static NSDictionary *attributesForStyle(RunStyle s, NSParagraphStyle *paragraph) {
   NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
   CGFloat              size = s.size > 0 ? MIN(s.size, 1638) : 12;
   NSFontTraitMask      traits = (s.bold > 0 ? NSBoldFontMask : 0) | (s.italic > 0 ? NSItalicFontMask : 0);
   NSFont              *font = nil;

   if (s.family != nil)
      font = [[NSFontManager sharedFontManager] fontWithFamily:s.family traits:traits weight:5 size:size];
   if (font == nil) {
      font = [NSFont userFontOfSize:size];
      if (traits != 0)
         font = [[NSFontManager sharedFontManager] convertFont:font toHaveTrait:traits] ?: font;
   }
   if (font != nil)
      [attributes setObject:font forKey:NSFontAttributeName];
   if (s.color != nil)
      [attributes setObject:s.color forKey:NSForegroundColorAttributeName];
   if (s.underline > 0)
      [attributes setObject:[NSNumber numberWithInteger:NSUnderlineStyleSingle] forKey:NSUnderlineStyleAttributeName];
   if (s.link != nil) {
      NSURL *url = [NSURL URLWithString:s.link];
      if (url != nil)
         [attributes setObject:url forKey:NSLinkAttributeName];
   }
   if (paragraph != nil)
      [attributes setObject:paragraph forKey:NSParagraphStyleAttributeName];
   return attributes;
}

static NSColor *colorFromHex(NSString *hex) {
   unsigned value = 0;

   if ([hex hasPrefix:@"#"])
      hex = [hex substringFromIndex:1];
   if ([hex length] != 6 || ![[NSScanner scannerWithString:hex] scanHexInt:&value])
      return nil;
   return [NSColor colorWithCalibratedRed:((value >> 16) & 0xff) / 255.0 green:((value >> 8) & 0xff) / 255.0
                                     blue:(value & 0xff) / 255.0 alpha:1];
}

static NSString *hexFromColor(NSColor *color) {
   color = [color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
   if (color == nil)
      return nil;
   return [NSString stringWithFormat:@"%02X%02X%02X", (int)lround([color redComponent] * 255),
           (int)lround([color greenComponent] * 255), (int)lround([color blueComponent] * 255)];
}

static NSParagraphStyle *paragraphWithAlignment(NSTextAlignment alignment) {
   NSMutableParagraphStyle *style = [[[NSParagraphStyle defaultParagraphStyle] mutableCopy] autorelease];
   [style setAlignment:alignment];
   return style;
}

/* What a run of the string is, to write it. */
static RunStyle styleOfAttributes(NSDictionary *attributes) {
   RunStyle s = emptyStyle();
   NSFont  *font = [attributes objectForKey:NSFontAttributeName];
   id       link = [attributes objectForKey:NSLinkAttributeName];

   if (font != nil) {
      NSFontTraitMask traits = [[NSFontManager sharedFontManager] traitsOfFont:font];
      s.family = [font familyName];
      s.size = [font pointSize];
      s.bold = (traits & NSBoldFontMask) ? 1 : 0;
      s.italic = (traits & NSItalicFontMask) ? 1 : 0;
   }
   s.color = [attributes objectForKey:NSForegroundColorAttributeName];
   s.underline = [[attributes objectForKey:NSUnderlineStyleAttributeName] integerValue] != 0 ? 1 : 0;
   if ([link isKindOfClass:[NSURL class]])
      s.link = [link absoluteString];
   else if ([link isKindOfClass:[NSString class]])
      s.link = link;
   return s;
}

/* Each paragraph of the range: its text without its end, and where it
   starts. */
static void enumerateParagraphs(NSAttributedString *string, NSRange range, void (^block)(NSRange content)) {
   NSString  *text = [string string];
   NSUInteger location = range.location;

   while (location < NSMaxRange(range)) {
      NSUInteger start, end, contentsEnd;
      [text getParagraphStart:&start end:&end contentsEnd:&contentsEnd forRange:NSMakeRange(location, 0)];
      start = MAX(start, range.location);
      end = MIN(end, NSMaxRange(range));
      contentsEnd = MIN(contentsEnd, NSMaxRange(range));
      block(NSMakeRange(start, contentsEnd - start));
      if (end <= location)
         break;
      location = end;
   }
   /* A range that ends with a paragraph's end has no empty paragraph after it. */
}

#pragma mark - OpenDocument text

static NSString *const kODFOffice = @"urn:oasis:names:tc:opendocument:xmlns:office:1.0";
static NSString *const kODFStyle = @"urn:oasis:names:tc:opendocument:xmlns:style:1.0";
static NSString *const kODFText = @"urn:oasis:names:tc:opendocument:xmlns:text:1.0";
static NSString *const kODFFO = @"urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0";
static NSString *const kODFSVG = @"urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0";
static NSString *const kXLink = @"http://www.w3.org/1999/xlink";
static NSString *const kODFMimeType = @"application/vnd.oasis.opendocument.text";

#define Q(ns, local) [NSString stringWithFormat:@"%@|%@", ns, local]

static CGFloat pointsFromLength(NSString *length) {
   double value = [length doubleValue];

   if ([length hasSuffix:@"pt"]) return value;
   if ([length hasSuffix:@"in"]) return value * 72;
   if ([length hasSuffix:@"cm"]) return value * 72 / 2.54;
   if ([length hasSuffix:@"mm"]) return value * 72 / 25.4;
   if ([length hasSuffix:@"pc"]) return value * 12;
   if ([length hasSuffix:@"px"]) return value * 0.75;
   return 0;
}

static NSString *unquotedFamily(NSString *family) {
   family = [family stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
   NSRange comma = [family rangeOfString:@","];
   if (comma.location != NSNotFound)
      family = [family substringToIndex:comma.location];
   family = [family stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"'\" "]];
   return [family length] > 0 ? family : nil;
}

@interface _NSODTReader : NSObject <_NSXMLHandler> {
@public
   NSMutableAttributedString *_result;
   NSMutableDictionary       *_textStyles;       /* name: NSValue of a RunStyle box */
   NSMutableDictionary       *_paragraphStyles;  /* name: NSNumber alignment */
   NSMutableDictionary       *_paragraphText;    /* name: RunStyle box (a paragraph style's text) */
   NSMutableDictionary       *_fontFaces;        /* name: family */
   NSMutableArray            *_runs;             /* RunStyle boxes, innermost last */
   NSMutableArray            *_ignored;          /* element names whose text is not the document's */
   NSString                  *_styleName, *_styleFamily;
   BOOL                       _inText;
   NSUInteger                 _paragraphStart;
   int                        _paragraphDepth;
   NSTextAlignment            _alignment;
}
@end

/* A RunStyle kept in a collection. */
@interface _NSRunStyleBox : NSObject {
@public
   RunStyle style;
}
+(_NSRunStyleBox *)boxWithStyle:(RunStyle)style;
@end

@implementation _NSRunStyleBox
+(_NSRunStyleBox *)boxWithStyle:(RunStyle)s {
   _NSRunStyleBox *box = [[[self alloc] init] autorelease];
   box->style = s;
   [s.family retain];
   [s.color retain];
   [s.link retain];
   return box;
}
-(void)dealloc {
   [style.family release];
   [style.color release];
   [style.link release];
   [super dealloc];
}
@end

static RunStyle currentRun(NSArray *runs) {
   RunStyle s = emptyStyle();
   for (_NSRunStyleBox *box in runs)
      s = mergeStyle(s, box->style);
   return s;
}

@implementation _NSODTReader

-init {
   self = [super init];
   _result = [[NSMutableAttributedString alloc] init];
   _textStyles = [[NSMutableDictionary alloc] init];
   _paragraphStyles = [[NSMutableDictionary alloc] init];
   _paragraphText = [[NSMutableDictionary alloc] init];
   _fontFaces = [[NSMutableDictionary alloc] init];
   _runs = [[NSMutableArray alloc] init];
   _ignored = [[NSMutableArray alloc] init];
   return self;
}

-(void)dealloc {
   [_result release];
   [_textStyles release];
   [_paragraphStyles release];
   [_paragraphText release];
   [_fontFaces release];
   [_runs release];
   [_ignored release];
   [_styleName release];
   [_styleFamily release];
   [super dealloc];
}

-(RunStyle)textProperties:(NSDictionary *)a {
   RunStyle  s = emptyStyle();
   NSString *v;

   if ((v = [a objectForKey:Q(kODFStyle, @"font-name")]) != nil)
      s.family = [_fontFaces objectForKey:v] ?: unquotedFamily(v);
   if ((v = [a objectForKey:Q(kODFFO, @"font-family")]) != nil)
      s.family = unquotedFamily(v);
   if ((v = [a objectForKey:Q(kODFFO, @"font-size")]) != nil && pointsFromLength(v) > 0)
      s.size = pointsFromLength(v);
   if ((v = [a objectForKey:Q(kODFFO, @"color")]) != nil)
      s.color = colorFromHex(v);
   if ((v = [a objectForKey:Q(kODFFO, @"font-weight")]) != nil)
      s.bold = ([v isEqualToString:@"bold"] || [v intValue] >= 600) ? 1 : 0;
   if ((v = [a objectForKey:Q(kODFFO, @"font-style")]) != nil)
      s.italic = ([v isEqualToString:@"italic"] || [v isEqualToString:@"oblique"]) ? 1 : 0;
   if ((v = [a objectForKey:Q(kODFStyle, @"text-underline-style")]) != nil)
      s.underline = [v isEqualToString:@"none"] ? 0 : 1;
   return s;
}

-(void)start:(NSString *)e attributes:(NSDictionary *)a {
   if ([_ignored count] > 0) {
      [_ignored addObject:e];
      return;
   }
   if ([e isEqualToString:Q(kODFStyle, @"font-face")]) {
      NSString *name = [a objectForKey:Q(kODFStyle, @"name")], *family = [a objectForKey:Q(kODFSVG, @"font-family")];
      if (name != nil && unquotedFamily(family) != nil)
         [_fontFaces setObject:unquotedFamily(family) forKey:name];
   } else if ([e isEqualToString:Q(kODFStyle, @"style")]) {
      [_styleName release];
      [_styleFamily release];
      _styleName = [[a objectForKey:Q(kODFStyle, @"name")] copy];
      _styleFamily = [[a objectForKey:Q(kODFStyle, @"family")] copy];
      NSString *parent = [a objectForKey:Q(kODFStyle, @"parent-style-name")];
      if (_styleName != nil && parent != nil) {
         if ([_styleFamily isEqualToString:@"paragraph"]) {
            if ([_paragraphStyles objectForKey:parent] != nil)
               [_paragraphStyles setObject:[_paragraphStyles objectForKey:parent] forKey:_styleName];
            if ([_paragraphText objectForKey:parent] != nil)
               [_paragraphText setObject:[_paragraphText objectForKey:parent] forKey:_styleName];
         } else if ([_textStyles objectForKey:parent] != nil)
            [_textStyles setObject:[_textStyles objectForKey:parent] forKey:_styleName];
      }
   } else if ([e isEqualToString:Q(kODFStyle, @"text-properties")] && _styleName != nil) {
      NSMutableDictionary *table = [_styleFamily isEqualToString:@"paragraph"] ? _paragraphText : _textStyles;
      _NSRunStyleBox      *old = [table objectForKey:_styleName];
      RunStyle             s = mergeStyle(old != nil ? old->style : emptyStyle(), [self textProperties:a]);
      [table setObject:[_NSRunStyleBox boxWithStyle:s] forKey:_styleName];
   } else if ([e isEqualToString:Q(kODFStyle, @"paragraph-properties")] && _styleName != nil &&
              [_styleFamily isEqualToString:@"paragraph"]) {
      NSString       *align = [a objectForKey:Q(kODFFO, @"text-align")];
      NSTextAlignment alignment = NSNaturalTextAlignment;
      if ([align isEqualToString:@"center"]) alignment = NSCenterTextAlignment;
      else if ([align isEqualToString:@"end"] || [align isEqualToString:@"right"]) alignment = NSRightTextAlignment;
      else if ([align isEqualToString:@"justify"]) alignment = NSJustifiedTextAlignment;
      else if ([align isEqualToString:@"start"] || [align isEqualToString:@"left"]) alignment = NSLeftTextAlignment;
      if (align != nil)
         [_paragraphStyles setObject:[NSNumber numberWithInteger:alignment] forKey:_styleName];
   } else if ([e isEqualToString:Q(kODFOffice, @"text")])
      _inText = YES;
   else if (!_inText)
      return;
   else if ([e isEqualToString:Q(kODFText, @"note")] || [e isEqualToString:Q(kODFOffice, @"annotation")] ||
            [e isEqualToString:Q(kODFText, @"tracked-changes")])
      [_ignored addObject:e];
   else if ([e isEqualToString:Q(kODFText, @"p")] || [e isEqualToString:Q(kODFText, @"h")]) {
      NSString       *name = [a objectForKey:Q(kODFText, @"style-name")];
      _NSRunStyleBox *text = name != nil ? [_paragraphText objectForKey:name] : nil;

      if (_paragraphDepth++ > 0)
         return;
      _paragraphStart = [_result length];
      _alignment = name != nil && [_paragraphStyles objectForKey:name] != nil ?
                   (NSTextAlignment)[[_paragraphStyles objectForKey:name] integerValue] : NSNaturalTextAlignment;
      [_runs removeAllObjects];
      [_runs addObject:text ?: [_NSRunStyleBox boxWithStyle:emptyStyle()]];
   } else if ([e isEqualToString:Q(kODFText, @"span")]) {
      NSString       *name = [a objectForKey:Q(kODFText, @"style-name")];
      _NSRunStyleBox *box = name != nil ? [_textStyles objectForKey:name] : nil;
      [_runs addObject:box ?: [_NSRunStyleBox boxWithStyle:emptyStyle()]];
   } else if ([e isEqualToString:Q(kODFText, @"a")]) {
      RunStyle s = emptyStyle();
      s.link = [a objectForKey:Q(kXLink, @"href")];
      [_runs addObject:[_NSRunStyleBox boxWithStyle:s]];
   } else if ([e isEqualToString:Q(kODFText, @"s")]) {
      NSInteger count = [a objectForKey:Q(kODFText, @"c")] ? [[a objectForKey:Q(kODFText, @"c")] integerValue] : 1;
      count = MAX(1, MIN(count, kMaxSpaces));
      [self literal:[@"" stringByPaddingToLength:(NSUInteger)count withString:@" " startingAtIndex:0]];
   } else if ([e isEqualToString:Q(kODFText, @"tab")])
      [self literal:@"\t"];
   else if ([e isEqualToString:Q(kODFText, @"line-break")])
      [self literal:[NSString stringWithFormat:@"%C", (unichar)0x2028]];
}

-(void)end:(NSString *)e {
   if ([_ignored count] > 0) {
      [_ignored removeLastObject];
      return;
   }
   if ([e isEqualToString:Q(kODFStyle, @"style")]) {
      [_styleName release];
      _styleName = nil;
   } else if ([e isEqualToString:Q(kODFOffice, @"text")])
      _inText = NO;
   else if (_inText && ([e isEqualToString:Q(kODFText, @"p")] || [e isEqualToString:Q(kODFText, @"h")])) {
      if (--_paragraphDepth > 0)
         return;
      [_result appendAttributedString:[[[NSAttributedString alloc] initWithString:@"\n"
          attributes:attributesForStyle(currentRun(_runs), nil)] autorelease]];
      NSRange paragraph = NSMakeRange(_paragraphStart, [_result length] - _paragraphStart);
      [_result addAttribute:NSParagraphStyleAttributeName value:paragraphWithAlignment(_alignment) range:paragraph];
      [_runs removeAllObjects];
   } else if (_inText && ([e isEqualToString:Q(kODFText, @"span")] || [e isEqualToString:Q(kODFText, @"a")]) &&
              [_runs count] > 1)
      [_runs removeLastObject];
}

/* Text kept as it is (text:s, text:tab, text:line-break). */
-(void)literal:(NSString *)text {
   if (!_inText || _paragraphDepth == 0 || [_ignored count] > 0)
      return;
   [_result appendAttributedString:[[[NSAttributedString alloc] initWithString:text
       attributes:attributesForStyle(currentRun(_runs), nil)] autorelease]];
}

/* White space in a paragraph's text collapses to one space, and none at
   its start (ODF 1.2, part 1, 6.1.2); text:s and text:tab keep it. */
-(void)text:(NSString *)text {
   if (!_inText || _paragraphDepth == 0 || [_ignored count] > 0)
      return;
   NSMutableString *collapsed = [NSMutableString string];
   BOOL             space = [_result length] == _paragraphStart ||
                            [[_result string] characterAtIndex:[_result length] - 1] == ' ';

   for (NSUInteger i = 0; i < [text length]; i++) {
      unichar c = [text characterAtIndex:i];
      if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
         if (!space)
            [collapsed appendString:@" "];
         space = YES;
      } else {
         CFStringAppendCharacters((CFMutableStringRef)collapsed, &c, 1);
         space = NO;
      }
   }
   if ([collapsed length] > 0)
      [self literal:collapsed];
}

@end

static NSAttributedString *finished(NSMutableAttributedString *result) {
   /* The last paragraph's end is not kept: what was written is read back. */
   if ([result length] > 0 && [[result string] characterAtIndex:[result length] - 1] == '\n')
      [result deleteCharactersInRange:NSMakeRange([result length] - 1, 1)];
   return result;
}

NSAttributedString *_NSAttributedStringFromOpenDocument(NSData *data, NSError **error) {
   size_t        budget = kMaxInflatedBytes;
   NSData       *mimetype = isZip(data) ? zipPart(data, "mimetype", &budget) : nil;
   NSData       *content = isZip(data) ? zipPart(data, "content.xml", &budget) : nil;
   NSData       *styles = isZip(data) ? zipPart(data, "styles.xml", &budget) : nil;
   _NSODTReader *reader;

   if (content == nil || (mimetype != nil && ![[[[NSString alloc] initWithData:mimetype encoding:NSUTF8StringEncoding] autorelease]
                                              hasPrefix:@"application/vnd.oasis.opendocument.text"])) {
      if (error != NULL)
         *error = documentError(NSFileReadCorruptFileError);
      return nil;
   }
   reader = [[[_NSODTReader alloc] init] autorelease];
   /* The named styles first, then the document with its automatic ones. */
   if (styles != nil && !parseXML(styles, reader)) {
      if (error != NULL)
         *error = documentError(NSFileReadCorruptFileError);
      return nil;
   }
   if (!parseXML(content, reader)) {
      if (error != NULL)
         *error = documentError(NSFileReadCorruptFileError);
      return nil;
   }
   return finished(reader->_result);
}

static NSString *odfTextProperties(RunStyle s) {
   NSMutableString *p = [NSMutableString string];
   NSString        *hex = s.color != nil ? hexFromColor(s.color) : nil;

   if (s.family != nil) {
      NSMutableString *family = [NSMutableString string];
      appendEscapedXML(family, s.family);
      [p appendFormat:@" fo:font-family=\"'%@'\"", family];
   }
   if (s.size > 0)
      [p appendFormat:@" fo:font-size=\"%gpt\"", (double)s.size];
   if (hex != nil)
      [p appendFormat:@" fo:color=\"#%@\"", [hex lowercaseString]];
   if (s.bold > 0)
      [p appendString:@" fo:font-weight=\"bold\""];
   if (s.italic > 0)
      [p appendString:@" fo:font-style=\"italic\""];
   if (s.underline > 0)
      [p appendString:@" style:text-underline-style=\"solid\" style:text-underline-width=\"auto\" style:text-underline-color=\"font-color\""];
   return p;
}

/* A run's text in a paragraph: tabs, line breaks and runs of spaces as
   ODF's elements. */
static void appendODFText(NSMutableString *xml, NSString *text) {
   NSUInteger i = 0, length = [text length];

   while (i < length) {
      unichar c = [text characterAtIndex:i];
      if (c == '\t') {
         [xml appendString:@"<text:tab/>"];
         i++;
      } else if (c == 0x2028) {
         [xml appendString:@"<text:line-break/>"];
         i++;
      } else if (c == ' ' && (i == 0 || i + 1 == length || [text characterAtIndex:i + 1] == ' ')) {
         NSUInteger count = 0;
         while (i < length && [text characterAtIndex:i] == ' ') {
            count++;
            i++;
         }
         [xml appendFormat:@"<text:s text:c=\"%lu\"/>", (unsigned long)count];
      } else {
         NSUInteger start = i;
         while (i < length) {
            unichar d = [text characterAtIndex:i];
            if (d == '\t' || d == 0x2028 || (d == ' ' && (i + 1 == length || [text characterAtIndex:i + 1] == ' ')))
               break;
            i++;
         }
         appendEscapedXML(xml, [text substringWithRange:NSMakeRange(start, i - start)]);
      }
   }
}

static NSString *odfAlignment(NSTextAlignment alignment) {
   switch (alignment) {
   case NSLeftTextAlignment: return @"start";
   case NSRightTextAlignment: return @"end";
   case NSCenterTextAlignment: return @"center";
   case NSJustifiedTextAlignment: return @"justify";
   default: return nil;
   }
}

NSData *_NSOpenDocumentFromAttributedString(NSAttributedString *string, NSRange range) {
   NSMutableString     *body = [NSMutableString string], *styles = [NSMutableString string];
   NSMutableDictionary *textStyles = [NSMutableDictionary dictionary], *paragraphStyles = [NSMutableDictionary dictionary];
   NSString            *text = [string string];

   enumerateParagraphs(string, range, ^(NSRange content) {
      NSParagraphStyle *paragraph = content.length > 0 || content.location < [string length] ?
          [string attribute:NSParagraphStyleAttributeName atIndex:MIN(content.location, [string length] - 1) effectiveRange:NULL] : nil;
      NSString         *align = odfAlignment([paragraph alignment]);
      NSString         *paragraphName = nil;

      if (align != nil) {
         paragraphName = [paragraphStyles objectForKey:align];
         if (paragraphName == nil) {
            paragraphName = [NSString stringWithFormat:@"P%lu", (unsigned long)[paragraphStyles count] + 1];
            [paragraphStyles setObject:paragraphName forKey:align];
            [styles appendFormat:@"<style:style style:name=\"%@\" style:family=\"paragraph\"><style:paragraph-properties fo:text-align=\"%@\"/></style:style>\n",
             paragraphName, align];
         }
         [body appendFormat:@"<text:p text:style-name=\"%@\">", paragraphName];
      } else
         [body appendString:@"<text:p>"];

      NSUInteger location = content.location;
      while (location < NSMaxRange(content)) {
         NSRange       run;
         NSDictionary *attributes = [string attributesAtIndex:location longestEffectiveRange:&run inRange:content];
         RunStyle      s = styleOfAttributes(attributes);
         NSString     *properties = odfTextProperties(s), *name = nil;
         NSString     *piece = [[text substringWithRange:run] stringByReplacingOccurrencesOfString:
                                  [NSString stringWithFormat:@"%C", (unichar)NSAttachmentCharacter] withString:@""];

         if ([properties length] > 0) {
            name = [textStyles objectForKey:properties];
            if (name == nil) {
               name = [NSString stringWithFormat:@"T%lu", (unsigned long)[textStyles count] + 1];
               [textStyles setObject:name forKey:properties];
               [styles appendFormat:@"<style:style style:name=\"%@\" style:family=\"text\"><style:text-properties%@/></style:style>\n", name, properties];
            }
         }
         if (s.link != nil) {
            [body appendString:@"<text:a xlink:type=\"simple\" xlink:href=\""];
            appendEscapedXML(body, s.link);
            [body appendString:@"\">"];
         }
         if (name != nil)
            [body appendFormat:@"<text:span text:style-name=\"%@\">", name];
         appendODFText(body, piece);
         if (name != nil)
            [body appendString:@"</text:span>"];
         if (s.link != nil)
            [body appendString:@"</text:a>"];
         location = NSMaxRange(run);
      }
      [body appendString:@"</text:p>\n"];
   });

   NSString *content = [NSString stringWithFormat:
      @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
      @"<office:document-content xmlns:office=\"%@\" xmlns:style=\"%@\" xmlns:text=\"%@\" xmlns:fo=\"%@\" xmlns:xlink=\"%@\" office:version=\"1.2\">\n"
      @"<office:automatic-styles>\n%@</office:automatic-styles>\n"
      @"<office:body>\n<office:text>\n%@</office:text>\n</office:body>\n</office:document-content>\n",
      kODFOffice, kODFStyle, kODFText, kODFFO, kXLink, styles, body];
   NSString *manifest = [NSString stringWithFormat:
      @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
      @"<manifest:manifest xmlns:manifest=\"urn:oasis:names:tc:opendocument:xmlns:manifest:1.0\" manifest:version=\"1.2\">\n"
      @" <manifest:file-entry manifest:full-path=\"/\" manifest:version=\"1.2\" manifest:media-type=\"%@\"/>\n"
      @" <manifest:file-entry manifest:full-path=\"content.xml\" manifest:media-type=\"text/xml\"/>\n"
      @"</manifest:manifest>\n", kODFMimeType];
   _NSZipWriter *zip = [[[_NSZipWriter alloc] init] autorelease];

   [zip addPart:@"mimetype" data:[kODFMimeType dataUsingEncoding:NSASCIIStringEncoding]];
   [zip addPart:@"content.xml" data:[content dataUsingEncoding:NSUTF8StringEncoding]];
   [zip addPart:@"META-INF/manifest.xml" data:[manifest dataUsingEncoding:NSUTF8StringEncoding]];
   return [zip archive];
}

#pragma mark - Office Open XML (WordprocessingML)

static NSString *const kOOXMLMain = @"http://schemas.openxmlformats.org/wordprocessingml/2006/main";
static NSString *const kOOXMLStrictMain = @"http://purl.oclc.org/ooxml/wordprocessingml/main";
static NSString *const kOOXMLRelationships = @"http://schemas.openxmlformats.org/officeDocument/2006/relationships";
static NSString *const kOOXMLStrictRelationships = @"http://purl.oclc.org/ooxml/officeDocument/relationships";
static NSString *const kOPCRelationships = @"http://schemas.openxmlformats.org/package/2006/relationships";

/* A document's relationships: the external targets by identifier. */
@interface _NSOOXMLRelationships : NSObject <_NSXMLHandler> {
@public
   NSMutableDictionary *_targets;
}
@end

@implementation _NSOOXMLRelationships
-init {
   self = [super init];
   _targets = [[NSMutableDictionary alloc] init];
   return self;
}
-(void)dealloc {
   [_targets release];
   [super dealloc];
}
-(void)start:(NSString *)e attributes:(NSDictionary *)a {
   if (![e isEqualToString:Q(kOPCRelationships, @"Relationship")])
      return;
   NSString *identifier = [a objectForKey:@"|Id"], *target = [a objectForKey:@"|Target"];
   if (identifier != nil && target != nil && [[a objectForKey:@"|TargetMode"] isEqualToString:@"External"])
      [_targets setObject:target forKey:identifier];
}
-(void)end:(NSString *)e {}
-(void)text:(NSString *)t {}
@end

/* A WordprocessingML element's on or off property (w:b, w:i):
   on unless its value says off. */
static int onOff(NSDictionary *a, NSString *w) {
   NSString *value = [a objectForKey:Q(w, @"val")];
   return (value == nil || !([value isEqualToString:@"0"] || [value isEqualToString:@"false"] || [value isEqualToString:@"off"])) ? 1 : 0;
}

@interface _NSOOXMLReader : NSObject <_NSXMLHandler> {
@public
   NSMutableAttributedString *_result;
   NSDictionary              *_links;
   NSString                  *_w, *_r;          /* the namespaces in use */
   RunStyle                   _run;
   NSString                  *_link;
   BOOL                       _inBody, _inRun, _inText, _inRunProperties, _inParagraphProperties;
   int                        _ignored;
   NSUInteger                 _paragraphStart;
   NSTextAlignment            _alignment;
}
@end

@implementation _NSOOXMLReader

-init {
   self = [super init];
   _result = [[NSMutableAttributedString alloc] init];
   _w = kOOXMLMain;
   _r = kOOXMLRelationships;
   return self;
}

-(void)dealloc {
   [_result release];
   [_links release];
   [_link release];
   [_run.family release];
   [_run.color release];
   [super dealloc];
}

-(void)setRun:(RunStyle)s {
   [s.family retain];
   [s.color retain];
   [_run.family release];
   [_run.color release];
   _run = s;
}

-(void)append:(NSString *)text {
   RunStyle s = _run;
   s.link = _link;
   [_result appendAttributedString:[[[NSAttributedString alloc] initWithString:text attributes:attributesForStyle(s, nil)] autorelease]];
}

-(void)start:(NSString *)e attributes:(NSDictionary *)a {
   if ([e hasSuffix:@"|document"] && [e hasPrefix:kOOXMLStrictMain]) {
      _w = kOOXMLStrictMain;
      _r = kOOXMLStrictRelationships;
   }
   if (_ignored > 0) {
      _ignored++;
      return;
   }
   if ([e isEqualToString:Q(_w, @"body")])
      _inBody = YES;
   if (!_inBody)
      return;
   /* Deleted text, and what is not the document's text. */
   if ([e isEqualToString:Q(_w, @"del")] || [e isEqualToString:Q(_w, @"instrText")] ||
       [e isEqualToString:Q(_w, @"footnoteReference")] || [e isEqualToString:Q(_w, @"commentReference")]) {
      _ignored = 1;
      return;
   }
   if ([e isEqualToString:Q(_w, @"p")]) {
      _paragraphStart = [_result length];
      _alignment = NSNaturalTextAlignment;
   } else if ([e isEqualToString:Q(_w, @"pPr")])
      _inParagraphProperties = YES;
   else if ([e isEqualToString:Q(_w, @"jc")] && _inParagraphProperties && !_inRunProperties) {
      NSString *v = [a objectForKey:Q(_w, @"val")];
      if ([v isEqualToString:@"center"]) _alignment = NSCenterTextAlignment;
      else if ([v isEqualToString:@"right"] || [v isEqualToString:@"end"]) _alignment = NSRightTextAlignment;
      else if ([v isEqualToString:@"both"] || [v isEqualToString:@"distribute"]) _alignment = NSJustifiedTextAlignment;
      else if ([v isEqualToString:@"left"] || [v isEqualToString:@"start"]) _alignment = NSLeftTextAlignment;
   } else if ([e isEqualToString:Q(_w, @"hyperlink")]) {
      NSString *identifier = [a objectForKey:Q(_r, @"id")];
      [_link release];
      _link = [(identifier != nil ? [_links objectForKey:identifier] : nil) copy];
   } else if ([e isEqualToString:Q(_w, @"r")]) {
      _inRun = YES;
      [self setRun:emptyStyle()];
   } else if ([e isEqualToString:Q(_w, @"rPr")])
      _inRunProperties = YES;
   else if (_inRun && _inRunProperties && !_inParagraphProperties) {
      RunStyle s = _run;
      if ([e isEqualToString:Q(_w, @"rFonts")])
         s.family = [a objectForKey:Q(_w, @"ascii")] ?: [a objectForKey:Q(_w, @"hAnsi")];
      else if ([e isEqualToString:Q(_w, @"sz")] && [[a objectForKey:Q(_w, @"val")] doubleValue] > 0)
         s.size = [[a objectForKey:Q(_w, @"val")] doubleValue] / 2;
      else if ([e isEqualToString:Q(_w, @"color")])
         s.color = colorFromHex([a objectForKey:Q(_w, @"val")]);
      else if ([e isEqualToString:Q(_w, @"b")])
         s.bold = onOff(a, _w);
      else if ([e isEqualToString:Q(_w, @"i")])
         s.italic = onOff(a, _w);
      else if ([e isEqualToString:Q(_w, @"u")])
         s.underline = [[a objectForKey:Q(_w, @"val")] isEqualToString:@"none"] ? 0 : 1;
      [self setRun:s];
   } else if (_inRun && [e isEqualToString:Q(_w, @"t")])
      _inText = YES;
   else if (_inRun && [e isEqualToString:Q(_w, @"tab")])
      [self append:@"\t"];
   else if (_inRun && ([e isEqualToString:Q(_w, @"br")] || [e isEqualToString:Q(_w, @"cr")]))
      [self append:[NSString stringWithFormat:@"%C", (unichar)0x2028]];
}

-(void)end:(NSString *)e {
   if (_ignored > 0) {
      _ignored--;
      return;
   }
   if ([e isEqualToString:Q(_w, @"body")])
      _inBody = NO;
   else if ([e isEqualToString:Q(_w, @"pPr")])
      _inParagraphProperties = NO;
   else if ([e isEqualToString:Q(_w, @"rPr")])
      _inRunProperties = NO;
   else if ([e isEqualToString:Q(_w, @"t")])
      _inText = NO;
   else if ([e isEqualToString:Q(_w, @"r")])
      _inRun = NO;
   else if ([e isEqualToString:Q(_w, @"hyperlink")]) {
      [_link release];
      _link = nil;
   } else if ([e isEqualToString:Q(_w, @"p")] && _inBody) {
      [self setRun:emptyStyle()];
      [self append:@"\n"];
      [_result addAttribute:NSParagraphStyleAttributeName value:paragraphWithAlignment(_alignment)
                      range:NSMakeRange(_paragraphStart, [_result length] - _paragraphStart)];
   }
}

-(void)text:(NSString *)text {
   if (_inText && _inRun && _ignored == 0)
      [self append:text];
}

@end

NSAttributedString *_NSAttributedStringFromOfficeOpenXML(NSData *data, NSError **error) {
   size_t                 budget = kMaxInflatedBytes;
   NSData                *document = isZip(data) ? zipPart(data, "word/document.xml", &budget) : nil;
   NSData                *relationships = document != nil ? zipPart(data, "word/_rels/document.xml.rels", &budget) : nil;
   _NSOOXMLRelationships *links = [[[_NSOOXMLRelationships alloc] init] autorelease];
   _NSOOXMLReader        *reader;

   if (document == nil || (relationships != nil && !parseXML(relationships, links))) {
      if (error != NULL)
         *error = documentError(NSFileReadCorruptFileError);
      return nil;
   }
   reader = [[[_NSOOXMLReader alloc] init] autorelease];
   reader->_links = [links->_targets copy];
   if (!parseXML(document, reader)) {
      if (error != NULL)
         *error = documentError(NSFileReadCorruptFileError);
      return nil;
   }
   return finished(reader->_result);
}

static NSString *ooxmlAlignment(NSTextAlignment alignment) {
   switch (alignment) {
   case NSLeftTextAlignment: return @"left";
   case NSRightTextAlignment: return @"right";
   case NSCenterTextAlignment: return @"center";
   case NSJustifiedTextAlignment: return @"both";
   default: return nil;
   }
}

static void appendOOXMLText(NSMutableString *xml, NSString *text) {
   NSUInteger i = 0, length = [text length];

   while (i < length) {
      unichar c = [text characterAtIndex:i];
      if (c == '\t') {
         [xml appendString:@"<w:tab/>"];
         i++;
      } else if (c == 0x2028) {
         [xml appendString:@"<w:br/>"];
         i++;
      } else {
         NSUInteger start = i;
         while (i < length && [text characterAtIndex:i] != '\t' && [text characterAtIndex:i] != 0x2028)
            i++;
         [xml appendString:@"<w:t xml:space=\"preserve\">"];
         appendEscapedXML(xml, [text substringWithRange:NSMakeRange(start, i - start)]);
         [xml appendString:@"</w:t>"];
      }
   }
}

NSData *_NSOfficeOpenXMLFromAttributedString(NSAttributedString *string, NSRange range) {
   NSMutableString *body = [NSMutableString string], *links = [NSMutableString string];
   NSString        *text = [string string];
   __block NSUInteger linkCount = 0;

   enumerateParagraphs(string, range, ^(NSRange content) {
      NSParagraphStyle *paragraph = [string length] > 0 ?
          [string attribute:NSParagraphStyleAttributeName atIndex:MIN(content.location, [string length] - 1) effectiveRange:NULL] : nil;
      NSString         *align = ooxmlAlignment([paragraph alignment]);

      [body appendString:@"<w:p>"];
      if (align != nil)
         [body appendFormat:@"<w:pPr><w:jc w:val=\"%@\"/></w:pPr>", align];
      NSUInteger location = content.location;
      while (location < NSMaxRange(content)) {
         NSRange       run;
         NSDictionary *attributes = [string attributesAtIndex:location longestEffectiveRange:&run inRange:content];
         RunStyle      s = styleOfAttributes(attributes);
         NSString     *hex = s.color != nil ? hexFromColor(s.color) : nil;
         NSString     *piece = [[text substringWithRange:run] stringByReplacingOccurrencesOfString:
                                  [NSString stringWithFormat:@"%C", (unichar)NSAttachmentCharacter] withString:@""];

         if (s.link != nil) {
            linkCount++;
            [links appendFormat:@"<Relationship Id=\"rIdLink%lu\" Type=\"%@/hyperlink\" Target=\"", (unsigned long)linkCount, kOOXMLRelationships];
            appendEscapedXML(links, s.link);
            [links appendString:@"\" TargetMode=\"External\"/>\n"];
            [body appendFormat:@"<w:hyperlink r:id=\"rIdLink%lu\">", (unsigned long)linkCount];
         }
         [body appendString:@"<w:r><w:rPr>"];
         if (s.family != nil) {
            NSMutableString *family = [NSMutableString string];
            appendEscapedXML(family, s.family);
            [body appendFormat:@"<w:rFonts w:ascii=\"%@\" w:hAnsi=\"%@\" w:cs=\"%@\"/>", family, family, family];
         }
         if (s.bold > 0)
            [body appendString:@"<w:b/>"];
         if (s.italic > 0)
            [body appendString:@"<w:i/>"];
         if (hex != nil)
            [body appendFormat:@"<w:color w:val=\"%@\"/>", hex];
         if (s.size > 0)
            [body appendFormat:@"<w:sz w:val=\"%ld\"/>", (long)lround(s.size * 2)];
         if (s.underline > 0)
            [body appendString:@"<w:u w:val=\"single\"/>"];
         [body appendString:@"</w:rPr>"];
         appendOOXMLText(body, piece);
         [body appendString:@"</w:r>"];
         if (s.link != nil)
            [body appendString:@"</w:hyperlink>"];
         location = NSMaxRange(run);
      }
      [body appendString:@"</w:p>\n"];
   });

   NSString *document = [NSString stringWithFormat:
      @"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
      @"<w:document xmlns:w=\"%@\" xmlns:r=\"%@\">\n<w:body>\n%@<w:sectPr/>\n</w:body>\n</w:document>\n",
      kOOXMLMain, kOOXMLRelationships, body];
   NSString *types =
      @"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
      @"<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">\n"
      @"<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>\n"
      @"<Default Extension=\"xml\" ContentType=\"application/xml\"/>\n"
      @"<Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/>\n"
      @"</Types>\n";
   NSString *packageLinks = [NSString stringWithFormat:
      @"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
      @"<Relationships xmlns=\"%@\">\n"
      @"<Relationship Id=\"rId1\" Type=\"%@/officeDocument\" Target=\"word/document.xml\"/>\n"
      @"</Relationships>\n", kOPCRelationships, kOOXMLRelationships];
   NSString *documentLinks = [NSString stringWithFormat:
      @"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
      @"<Relationships xmlns=\"%@\">\n%@</Relationships>\n", kOPCRelationships, links];
   _NSZipWriter *zip = [[[_NSZipWriter alloc] init] autorelease];

   [zip addPart:@"[Content_Types].xml" data:[types dataUsingEncoding:NSUTF8StringEncoding]];
   [zip addPart:@"_rels/.rels" data:[packageLinks dataUsingEncoding:NSUTF8StringEncoding]];
   [zip addPart:@"word/document.xml" data:[document dataUsingEncoding:NSUTF8StringEncoding]];
   [zip addPart:@"word/_rels/document.xml.rels" data:[documentLinks dataUsingEncoding:NSUTF8StringEncoding]];
   return [zip archive];
}

#pragma mark - Web archives

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the keys of a web archive's
   resource. "WebMainResource" is in the tree (CoreFoundation's
   CFBundle_Grok.c finds web archives by it); the others are named here
   after the documented properties of WebKit's WebResource (data, MIMEType,
   textEncodingName, URL, frameName), with no source for their strings.
   Only the writer uses them: the reader takes the main resource's one data
   value, and its encoding from whichever of its strings is a character set
   name. */
static NSString *const kWebMainResource = @"WebMainResource";
static NSString *const kWebResourceData = @"WebResourceData";
static NSString *const kWebResourceMIMEType = @"WebResourceMIMEType";
static NSString *const kWebResourceTextEncodingName = @"WebResourceTextEncodingName";
static NSString *const kWebResourceURL = @"WebResourceURL";
static NSString *const kWebResourceFrameName = @"WebResourceFrameName";

BOOL _NSDataIsWebArchive(NSData *data) {
   const char *bytes = [data bytes];
   NSUInteger  length = MIN([data length], 512), i;

   if ([data length] < 8 || !(memcmp(bytes, "bplist00", 8) == 0 || memcmp(bytes, "<?xml", 5) == 0))
      return NO;
   for (i = 0; i + 15 <= length; i++)
      if (memcmp(bytes + i, "WebMainResource", 15) == 0)
         return YES;
   return NO;
}

/* The main resource's text, as HTML (or plain text when its type says
   so), read by the readers the caller has. */
NSData *_NSWebArchiveMainResource(NSData *data, BOOL *isPlainText, NSError **error) {
   id            plist = nil;
   NSDictionary *main = nil;
   NSData       *resource = nil;
   NSStringEncoding encoding = NSUTF8StringEncoding;

   *isPlainText = NO;
   if ([data length] <= kMaxArchiveBytes)
      plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
   if ([plist isKindOfClass:[NSDictionary class]])
      main = [plist objectForKey:kWebMainResource];
   if ([main isKindOfClass:[NSDictionary class]])
      for (id key in main) {
         id value = [main objectForKey:key];
         if ([value isKindOfClass:[NSData class]]) {
            if (resource != nil) {
               resource = nil;   /* more than one: not one this reader knows */
               break;
            }
            resource = value;
         } else if ([value isKindOfClass:[NSString class]]) {
            CFStringEncoding cf = CFStringConvertIANACharSetNameToEncoding((CFStringRef)value);
            if (cf != kCFStringEncodingInvalidId)
               encoding = CFStringConvertEncodingToNSStringEncoding(cf);
            if ([value isEqualToString:@"text/plain"])
               *isPlainText = YES;
         }
      }
   if (resource == nil) {
      if (error != NULL)
         *error = documentError(NSFileReadCorruptFileError);
      return nil;
   }
   /* In UTF-8 for the reader. */
   NSString *text = [[[NSString alloc] initWithData:resource encoding:encoding] autorelease];
   if (text == nil) {
      if (error != NULL)
         *error = documentError(NSFileReadInapplicableStringEncodingError);
      return nil;
   }
   return [text dataUsingEncoding:NSUTF8StringEncoding];
}

NSData *_NSWebArchiveFromHTML(NSData *html) {
   NSDictionary *main = [NSDictionary dictionaryWithObjectsAndKeys:
      html, kWebResourceData,
      @"text/html", kWebResourceMIMEType,
      @"UTF-8", kWebResourceTextEncodingName,
      @"about:blank", kWebResourceURL,
      @"", kWebResourceFrameName, nil];
   NSDictionary *archive = [NSDictionary dictionaryWithObject:main forKey:kWebMainResource];

   return [NSPropertyListSerialization dataWithPropertyList:archive format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
}

/* What an archive is, from its first bytes: an OpenDocument text or a
   WordprocessingML document; nil for neither. */
NSString *_NSOfficeTypeOfZip(NSData *data, NSString *openDocument, NSString *officeOpenXML) {
   size_t budget = 1024 * 1024;

   if (!isZip(data))
      return nil;
   NSData *mimetype = zipPart(data, "mimetype", &budget);
   if (mimetype != nil && [[[[NSString alloc] initWithData:mimetype encoding:NSUTF8StringEncoding] autorelease]
                             hasPrefix:@"application/vnd.oasis.opendocument.text"])
      return openDocument;
   /* Its directory names the part; it is not inflated to find it. */
   const uint8_t *b = [data bytes];
   for (NSUInteger i = 0; i + 17 <= [data length]; i++)
      if (memcmp(b + i, "word/document.xml", 17) == 0)
         return officeOpenXML;
   return nil;
}
