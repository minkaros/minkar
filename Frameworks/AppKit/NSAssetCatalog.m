/* SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Asset catalogs (Assets.car), as Xcode's actool compiles them: an app's
 * images are often only there. The file is a BOM store (big-endian blocks
 * and named variables) holding the catalog's trees, little-endian: the key
 * format (which attributes a rendition key has, in order), the facets
 * (each name with the attributes that identify it) and the renditions
 * (each key with its image). A rendition is a CSI header and then its
 * data: pixels compressed (none, zlib, LZVN or LZFSE through
 * libcompression, in KCBC chunks), a PDF or other raw data, or a
 * reference to a region of a packed atlas. The layout follows xcbuild's
 * libcar (BSD), which documents the format.
 *
 * Named colors (layout 1009) are not in libcar; their layout was read from
 * the designated apps' own catalogs against the color sets they were
 * compiled from (IINA 1.5.1's Assets.xcassets): after the CSI header, the
 * magic 'COLR', a version (1), a color space (1 for the sets that say
 * "srgb"; others seen only for colors made from interface files), the
 * component count, then the components as little-endian doubles (red,
 * green, blue and alpha; two for gray and alpha). The dark appearance's
 * rendition has the appearance attribute 1.
 *
 * An app's own symbols (layout 1017, format 'SVG ') are an SVG document
 * each, raw data like a PDF's: a view box, groups with matrix transforms
 * and paths, whose layers (the classes "monochrome-N") are filled. One
 * rendition for each weight (attribute 26: 1, 4 or 9, as the symbol's
 * Ultralight, Regular and Black templates) and size (attribute 27: 1 to
 * 3, small to large); the regular medium one is drawn. The same symbols'
 * bitmaps in the packed atlases use compression 11, not read: an image
 * in it keeps its size and is left transparent.
 *
 * Not read yet: compression 11 (Xcode's newer packed format) and palette
 * images.
 */

#import "NSAssetCatalog.h"
#import <AppKit/NSImage.h>
#import <AppKit/NSBitmapImageRep.h>
#import <AppKit/NSPDFImageRep.h>
#import <AppKit/NSColor.h>
#import <CoreGraphics/CoreGraphics.h>
#include <compression.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

#define COMPRESSION_LZVN_RAW 0x900

enum {
    AttributeElement = 1, AttributePart = 2, AttributeSize = 3, AttributeDirection = 4,
    AttributeAppearance = 7, AttributeDimension1 = 8, AttributeDimension2 = 9, AttributeState = 10,
    AttributeScale = 12, AttributeIdiom = 15, AttributeIdentifier = 17, AttributeDisplayGamut = 24,
    AttributeGlyphWeight = 26, AttributeGlyphSize = 27,
};

enum { LayoutPDF = 9, LayoutInternalReference = 1003, LayoutPackedImage = 1004, LayoutColor = 1009, LayoutSymbol = 1017 };
enum { InfoBytesPerRow = 1007, InfoReference = 1010 };
enum { CompressionNone = 0, CompressionZlib = 2, CompressionLZVN = 3, CompressionLZFSE = 4, CompressionDeepmap2 = 11 };

#define CSI_HEADER_SIZE 184

static uint32_t be32(const uint8_t *p) { return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3]; }
static uint16_t be16(const uint8_t *p) { return (uint16_t)(p[0] << 8 | p[1]); }
static uint32_t le32(const uint8_t *p) { return (uint32_t)p[3] << 24 | (uint32_t)p[2] << 16 | (uint32_t)p[1] << 8 | p[0]; }
static uint16_t le16(const uint8_t *p) { return (uint16_t)(p[1] << 8 | p[0]); }

/* A symbol: its outlines, filled black (a template), in its view box. */
@interface NSAssetCatalogSymbolRep : NSImageRep {
    CGPathRef _path;
    NSRect _viewBox;
}
- (instancetype)initWithPath:(CGPathRef)path viewBox:(NSRect)viewBox;
@end

@implementation NSAssetCatalogSymbolRep

- (instancetype)initWithPath:(CGPathRef)path viewBox:(NSRect)viewBox {
    if ((self = [super init]) == nil)
        return nil;
    _path = CGPathRetain(path);
    _viewBox = viewBox;
    [self setSize:viewBox.size];
    [self setAlpha:YES];
    return self;
}

- (void)dealloc {
    CGPathRelease(_path);
    [super dealloc];
}

- (id)copyWithZone:(NSZone *)zone {
    return [[[self class] allocWithZone:zone] initWithPath:_path viewBox:_viewBox];
}

- (BOOL)draw {
    NSSize size = [self size];
    return [self drawInRect:NSMakeRect(0, 0, size.width, size.height)];
}

- (BOOL)drawInRect:(NSRect)rect {
    CGContextRef context = [[NSGraphicsContext currentContext] graphicsPort];

    if (context == NULL || NSWidth(_viewBox) <= 0 || NSHeight(_viewBox) <= 0)
        return NO;
    CGContextSaveGState(context);
    // The document's y runs down.
    CGContextTranslateCTM(context, NSMinX(rect), NSMaxY(rect));
    CGContextScaleCTM(context, NSWidth(rect) / NSWidth(_viewBox), -NSHeight(rect) / NSHeight(_viewBox));
    CGContextTranslateCTM(context, -NSMinX(_viewBox), -NSMinY(_viewBox));
    CGContextAddPath(context, _path);
    CGContextSetRGBFillColor(context, 0, 0, 0, 1);
    CGContextFillPath(context);
    CGContextRestoreGState(context);
    return YES;
}

@end

/* An attribute's value in an XML tag's text, or nil. */
static NSString *svgAttribute(NSString *tag, NSString *name) {
    NSRange at = [tag rangeOfString:[NSString stringWithFormat:@" %@=\"", name]];
    NSRange end;

    if (at.location == NSNotFound)
        return nil;
    at.location += at.length;
    end = [tag rangeOfString:@"\"" options:0 range:NSMakeRange(at.location, [tag length] - at.location)];
    if (end.location == NSNotFound)
        return nil;
    return [tag substringWithRange:NSMakeRange(at.location, end.location - at.location)];
}

/* The numbers of a list (separated by spaces, commas or signs). */
static NSUInteger svgNumbers(const char **cursor, double *numbers, NSUInteger count) {
    NSUInteger n = 0;
    const char *p = *cursor;

    while (n < count) {
        char *end;

        while (*p == ' ' || *p == ',' || *p == '\n' || *p == '\t' || *p == '\r')
            p++;
        if (!(*p == '-' || *p == '+' || *p == '.' || (*p >= '0' && *p <= '9')))
            break;
        numbers[n] = strtod(p, &end);
        if (end == p)
            break;
        p = end;
        n++;
    }
    *cursor = p;
    return n;
}

/* A transform attribute: matrix(), translate() and scale() lists. */
static CGAffineTransform svgTransform(NSString *text) {
    CGAffineTransform result = CGAffineTransformIdentity;
    const char *p = [text UTF8String];

    while (p != NULL && *p) {
        double v[6] = {0, 0, 0, 0, 0, 0};
        CGAffineTransform t;
        const char *open = strchr(p, '(');
        NSUInteger n;

        if (open == NULL)
            break;
        p = open + 1;
        n = svgNumbers(&p, v, 6);
        if (strncmp(open - 6, "matrix", 6) == 0 && n == 6)
            t = CGAffineTransformMake(v[0], v[1], v[2], v[3], v[4], v[5]);
        else if (strncmp(open - 9, "translate", 9) == 0 && n >= 1)
            t = CGAffineTransformMakeTranslation(v[0], n > 1 ? v[1] : 0);
        else if (strncmp(open - 5, "scale", 5) == 0 && n >= 1)
            t = CGAffineTransformMakeScale(v[0], n > 1 ? v[1] : v[0]);
        else
            t = CGAffineTransformIdentity;
        result = CGAffineTransformConcat(t, result);
        p = strchr(p, ')');
        if (p != NULL)
            p++;
    }
    return result;
}

/* A path's data (M, L, H, V, C, S, Q, T and Z, absolute or relative)
   added to path through transform. */
static void svgAddPath(CGMutablePathRef path, const CGAffineTransform *transform, NSString *data) {
    const char *p = [data UTF8String];
    char command = 0;
    double x = 0, y = 0, startX = 0, startY = 0, controlX = 0, controlY = 0;

    while (p != NULL && *p) {
        double v[6];
        BOOL relative;

        while (*p == ' ' || *p == ',' || *p == '\n' || *p == '\t' || *p == '\r')
            p++;
        if (*p == 0)
            break;
        if ((*p >= 'A' && *p <= 'Z') || (*p >= 'a' && *p <= 'z'))
            command = *p++;
        relative = command >= 'a';
        switch (command | 0x20) {
        case 'z':
            CGPathCloseSubpath(path);
            x = startX, y = startY;
            controlX = x, controlY = y;
            command = 0;
            continue;
        case 'm':
        case 'l':
        case 't':
            if (svgNumbers(&p, v, 2) != 2)
                return;
            if (relative)
                v[0] += x, v[1] += y;
            if ((command | 0x20) == 'm') {
                CGPathMoveToPoint(path, transform, v[0], v[1]);
                startX = v[0], startY = v[1];
                command = relative ? 'l' : 'L';
            }
            else if ((command | 0x20) == 't') {
                double cx = 2 * x - controlX, cy = 2 * y - controlY;
                CGPathAddQuadCurveToPoint(path, transform, cx, cy, v[0], v[1]);
                x = v[0], y = v[1];
                controlX = cx, controlY = cy;
                continue;
            }
            else
                CGPathAddLineToPoint(path, transform, v[0], v[1]);
            x = v[0], y = v[1];
            controlX = x, controlY = y;
            break;
        case 'h':
        case 'v':
            if (svgNumbers(&p, v, 1) != 1)
                return;
            if ((command | 0x20) == 'h')
                x = relative ? x + v[0] : v[0];
            else
                y = relative ? y + v[0] : v[0];
            CGPathAddLineToPoint(path, transform, x, y);
            controlX = x, controlY = y;
            break;
        case 'c':
            if (svgNumbers(&p, v, 6) != 6)
                return;
            if (relative)
                v[0] += x, v[1] += y, v[2] += x, v[3] += y, v[4] += x, v[5] += y;
            CGPathAddCurveToPoint(path, transform, v[0], v[1], v[2], v[3], v[4], v[5]);
            controlX = v[2], controlY = v[3];
            x = v[4], y = v[5];
            break;
        case 's':
            if (svgNumbers(&p, v, 4) != 4)
                return;
            if (relative)
                v[0] += x, v[1] += y, v[2] += x, v[3] += y;
            CGPathAddCurveToPoint(path, transform, 2 * x - controlX, 2 * y - controlY, v[0], v[1], v[2], v[3]);
            controlX = v[0], controlY = v[1];
            x = v[2], y = v[3];
            break;
        case 'q':
            if (svgNumbers(&p, v, 4) != 4)
                return;
            if (relative)
                v[0] += x, v[1] += y, v[2] += x, v[3] += y;
            CGPathAddQuadCurveToPoint(path, transform, v[0], v[1], v[2], v[3]);
            controlX = v[0], controlY = v[1];
            x = v[2], y = v[3];
            break;
        default: {
            // Arcs and anything else: not in the symbols seen; stop there.
            static BOOL warned;
            if (!warned) {
                warned = YES;
                NSLog(@"NSAssetCatalog: symbol path command '%c' not drawn", command);
            }
            return;
        }
        }
    }
}

/* A symbol's SVG document as an image representation, or nil. */
static NSImageRep *symbolRep(NSData *document) {
    NSString *text = [[[NSString alloc] initWithData:document encoding:NSUTF8StringEncoding] autorelease];
    NSMutableArray *transforms = [NSMutableArray array];
    CGAffineTransform current = CGAffineTransformIdentity;
    CGMutablePathRef path;
    NSRect viewBox = NSZeroRect;
    NSUInteger at = 0, length = [text length];
    NSImageRep *rep;

    if (text == nil)
        return nil;
    path = CGPathCreateMutable();
    while (at < length) {
        NSRange open = [text rangeOfString:@"<" options:0 range:NSMakeRange(at, length - at)];
        NSRange close;
        NSString *tag;

        if (open.location == NSNotFound)
            break;
        close = [text rangeOfString:@">" options:0 range:NSMakeRange(open.location, length - open.location)];
        if (close.location == NSNotFound)
            break;
        tag = [text substringWithRange:NSMakeRange(open.location, close.location - open.location + 1)];
        at = close.location + 1;
        if ([tag hasPrefix:@"<svg"]) {
            NSString *box = svgAttribute(tag, @"viewBox");
            const char *p = [box UTF8String];
            double v[4];

            if (p != NULL && svgNumbers(&p, v, 4) == 4)
                viewBox = NSMakeRect(v[0], v[1], v[2], v[3]);
        }
        else if ([tag hasPrefix:@"<g"]) {
            if ([tag hasSuffix:@"/>"])
                continue;
            [transforms addObject:[NSValue valueWithBytes:&current objCType:@encode(CGAffineTransform)]];
            NSString *transform = svgAttribute(tag, @"transform");
            if (transform != nil)
                current = CGAffineTransformConcat(svgTransform(transform), current);
        }
        else if ([tag hasPrefix:@"</g"]) {
            if ([transforms count] > 0) {
                [[transforms lastObject] getValue:&current];
                [transforms removeLastObject];
            }
        }
        else if ([tag hasPrefix:@"<path"]) {
            NSString *classes = svgAttribute(tag, @"class");
            NSString *data = svgAttribute(tag, @"d");

            // The symbol's layers; a path in none of them is not drawn.
            if (data == nil || (classes != nil && [classes rangeOfString:@"monochrome-"].location == NSNotFound))
                continue;
            CGAffineTransform t = current;
            NSString *own = svgAttribute(tag, @"transform");
            if (own != nil)
                t = CGAffineTransformConcat(svgTransform(own), current);
            svgAddPath(path, &t, data);
        }
    }
    rep = (NSIsEmptyRect(viewBox) || CGPathIsEmpty(path)) ? nil
        : [[[NSAssetCatalogSymbolRep alloc] initWithPath:path viewBox:viewBox] autorelease];
    CGPathRelease(path);
    return rep;
}

@implementation NSAssetCatalog

/* One catalog for each bundle, read once. */
+ (NSAssetCatalog *)catalogForBundle:(NSBundle *)bundle {
    static NSMutableDictionary *catalogs;
    NSString *path = [bundle pathForResource:@"Assets" ofType:@"car"];
    NSAssetCatalog *catalog;

    if (path == nil)
        return nil;
    @synchronized(self) {
        if (catalogs == nil)
            catalogs = [[NSMutableDictionary alloc] init];
        catalog = [catalogs objectForKey:path];
        if (catalog == nil) {
            catalog = [[[self alloc] initWithContentsOfFile:path] autorelease];
            [catalogs setObject:(catalog != nil ? (id)catalog : (id)[NSNull null]) forKey:path];
        }
    }
    return [catalog isKindOfClass:self] ? catalog : nil;
}

- (instancetype)initWithContentsOfFile:(NSString *)path {
    if ((self = [super init]) == nil)
        return nil;
    _data = [[NSData alloc] initWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:NULL];
    if (_data == nil || ![self _readStore]) {
        [self release];
        return nil;
    }
    return self;
}

- (void)dealloc {
    [_data release];
    [_variables release];
    [_facets release];
    [_renditions release];
    free(_keyFormat);
    [super dealloc];
}

#pragma mark - The BOM store

- (NSData *)_block:(uint32_t)index {
    const uint8_t *bytes = [_data bytes];
    NSUInteger length = [_data length];
    uint32_t address, size;

    if (index >= _blockCount)
        return nil;
    address = be32(bytes + _indexOffset + 4 + 8 * index);
    size = be32(bytes + _indexOffset + 8 + 8 * index);
    if ((NSUInteger)address + size > length)
        return nil;
    return [_data subdataWithRange:NSMakeRange(address, size)];
}

/* Each key and value of a tree, from its leftmost leaf along the leaves. */
- (void)_tree:(NSString *)name each:(void (^)(NSData *key, NSData *value))body {
    NSNumber *variable = [_variables objectForKey:name];
    NSData *tree = variable != nil ? [self _block:[variable unsignedIntValue]] : nil;
    NSData *node;
    int guard = 0;

    if ([tree length] < 21 || memcmp([tree bytes], "tree", 4) != 0)
        return;
    node = [self _block:be32((const uint8_t *)[tree bytes] + 8)];
    while (node != nil && [node length] >= 12 && be16([node bytes]) == 0 && guard++ < 64)
        node = [self _block:be32((const uint8_t *)[node bytes] + 12)];
    while (node != nil && [node length] >= 12 && guard++ < 100000) {
        const uint8_t *p = [node bytes];
        uint16_t count = be16(p + 2);
        uint32_t forward = be32(p + 4);

        for (uint16_t i = 0; i < count && 12 + 8 * (NSUInteger)(i + 1) <= [node length]; i++) {
            NSData *value = [self _block:be32(p + 12 + 8 * i)];
            NSData *key = [self _block:be32(p + 16 + 8 * i)];

            if (key != nil && value != nil)
                body(key, value);
        }
        if (forward == 0)
            break;
        node = [self _block:forward];
    }
}

- (BOOL)_readStore {
    const uint8_t *bytes = [_data bytes];
    NSUInteger length = [_data length];
    uint32_t variablesOffset, count, offset;

    if (length < 32 || memcmp(bytes, "BOMStore", 8) != 0)
        return NO;
    _indexOffset = be32(bytes + 16);
    variablesOffset = be32(bytes + 24);
    if (_indexOffset + 4 > length || variablesOffset + 4 > length)
        return NO;
    _blockCount = be32(bytes + _indexOffset);
    if (_indexOffset + 4 + 8 * (NSUInteger)_blockCount > length)
        return NO;

    _variables = [[NSMutableDictionary alloc] init];
    count = be32(bytes + variablesOffset);
    offset = variablesOffset + 4;
    for (uint32_t i = 0; i < count && offset + 5 <= length; i++) {
        uint32_t index = be32(bytes + offset);
        uint8_t nameLength = bytes[offset + 4];
        NSString *name;

        if (offset + 5 + nameLength > length)
            break;
        name = [[[NSString alloc] initWithBytes:bytes + offset + 5 length:nameLength encoding:NSASCIIStringEncoding] autorelease];
        if (name != nil)
            [(NSMutableDictionary *)_variables setObject:[NSNumber numberWithUnsignedInt:index] forKey:name];
        offset += 5 + nameLength;
    }

    // The attributes of a rendition key, in order.
    NSNumber *format = [_variables objectForKey:@"KEYFORMAT"];
    NSData *formatBlock = format != nil ? [self _block:[format unsignedIntValue]] : nil;
    if ([formatBlock length] < 12)
        return NO;
    _keyCount = le32((const uint8_t *)[formatBlock bytes] + 8);
    if ([formatBlock length] < 12 + 4 * (NSUInteger)_keyCount)
        return NO;
    _keyFormat = calloc(_keyCount ? _keyCount : 1, sizeof(uint32_t));
    for (uint32_t i = 0; i < _keyCount; i++)
        _keyFormat[i] = le32((const uint8_t *)[formatBlock bytes] + 12 + 4 * i);

    // Names: each facet's identifier.
    _facets = [[NSMutableDictionary alloc] init];
    [self _tree:@"FACETKEYS" each:^(NSData *key, NSData *value) {
        const uint8_t *p = [value bytes];
        NSString *name = [[[NSString alloc] initWithData:key encoding:NSUTF8StringEncoding] autorelease];
        uint16_t attributes;

        if ([value length] < 6 || name == nil)
            return;
        attributes = le16(p + 4);
        for (uint16_t i = 0; i < attributes && 6 + 4 * (NSUInteger)(i + 1) <= [value length]; i++)
            if (le16(p + 6 + 4 * i) == AttributeIdentifier)
                [(NSMutableDictionary *)_facets setObject:[NSNumber numberWithUnsignedShort:le16(p + 8 + 4 * i)] forKey:name];
    }];

    // Renditions by their key's bytes.
    _renditions = [[NSMutableDictionary alloc] init];
    [self _tree:@"RENDITIONS" each:^(NSData *key, NSData *value) {
        [(NSMutableDictionary *)_renditions setObject:value forKey:key];
    }];
    return [_renditions count] > 0;
}

/* A rendition key's attribute, 0 when the format has not it. */
- (uint16_t)_attribute:(uint32_t)identifier ofKey:(NSData *)key {
    for (uint32_t i = 0; i < _keyCount && 2 * (NSUInteger)(i + 1) <= [key length]; i++)
        if (_keyFormat[i] == identifier)
            return le16((const uint8_t *)[key bytes] + 2 * i);
    return 0;
}

#pragma mark - Renditions

/* The pixels of a bitmap rendition, uncompressed. */
- (NSData *)_pixelsOf:(NSData *)rendition length:(NSUInteger)expected {
    const uint8_t *p = [rendition bytes];
    NSUInteger infoLength = le32(p + 168);
    NSUInteger at = CSI_HEADER_SIZE + infoLength;
    uint32_t compression, length;
    const uint8_t *compressed;
    NSMutableData *pixels;
    NSUInteger done = 0;

    if ([rendition length] < at + 16 || memcmp(p + at, "MLEC", 4) != 0)
        return nil;
    compression = le32(p + at + 8);
    length = le32(p + at + 12);
    compressed = p + at + 16;
    /* Chunked data (KCBC, a band of rows each): the field is the number of
       chunks, and they run to the rendition's end. */
    if ([rendition length] >= at + 36 && memcmp(compressed, "KCBC", 4) == 0)
        length = (uint32_t)([rendition length] - at - 16);
    if (at + 16 + (NSUInteger)length > [rendition length])
        return nil;
    pixels = [NSMutableData dataWithLength:expected];
    /* Compression 11 ('dmp2': LZFSE streams of predicted pixels) is not
       read yet: the image keeps its size and is left transparent, so an
       app that needs it gets one (said once). */
    if (compression == CompressionDeepmap2) {
        static BOOL said;
        if (!said) {
            said = YES;
            NSLog(@"NSAssetCatalog: compression 11 (dmp2) not read yet; such images are left transparent");
        }
        return pixels;
    }

    // The data may come in chunks, each with a KCBC header.
    const uint8_t *end = compressed + length;
    while (done < expected && compressed < end) {
        uint32_t chunk = (uint32_t)(end - compressed);

        if (end - compressed >= 20 && memcmp(compressed, "KCBC", 4) == 0) {
            chunk = le32(compressed + 16);
            compressed += 20;
            if (compressed + chunk > end)
                return nil;
        }
        size_t produced = 0;
        uint8_t *out = (uint8_t *)[pixels mutableBytes] + done;

        switch (compression) {
        case CompressionNone:
            produced = MIN((NSUInteger)chunk, expected - done);
            memcpy(out, compressed, produced);
            break;
        case CompressionZlib: {
            z_stream stream;

            memset(&stream, 0, sizeof(stream));
            if (inflateInit2(&stream, 16 + MAX_WBITS) != Z_OK)
                return nil;
            stream.next_in = (Bytef *)compressed;
            stream.avail_in = chunk;
            stream.next_out = out;
            stream.avail_out = (uInt)(expected - done);
            inflate(&stream, Z_FINISH);
            produced = (expected - done) - stream.avail_out;
            inflateEnd(&stream);
            break;
        }
        case CompressionLZVN:
        case CompressionLZFSE:
            produced = compression_decode_buffer(out, expected - done, compressed, chunk, NULL,
                compression == CompressionLZVN ? (compression_algorithm)COMPRESSION_LZVN_RAW : COMPRESSION_LZFSE);
            break;
        default:
            return nil;
        }
        if (produced == 0)
            return nil;
        done += produced;
        compressed += chunk;
    }
    return done == expected ? pixels : nil;
}

/* Raw data (a PDF, an SVG, a data set), LZFSE-compressed when it starts
   with an LZFSE block ("bvx"). */
static NSData *rawData(NSData *data) {
    if ([data length] < 4 || memcmp([data bytes], "bvx", 3) != 0)
        return data;
    for (size_t capacity = 4 * [data length] + 4096; capacity <= 256 * 1024 * 1024; capacity *= 4) {
        NSMutableData *out = [NSMutableData dataWithLength:capacity];
        size_t length = compression_decode_buffer([out mutableBytes], capacity, [data bytes], [data length], NULL, COMPRESSION_LZFSE);

        if (length == 0)
            return nil;
        if (length < capacity) {
            [out setLength:length];
            return out;
        }
    }
    return nil;
}

/* A bitmap of a rendition's pixels (or of a region of them). */
static CGImageRef createImage(NSData *pixels, uint32_t format, uint32_t width, uint32_t height, NSUInteger bytesPerRow,
                              NSRect region) {
    CGColorSpaceRef space;
    CGDataProviderRef provider;
    CGImageRef image, cropped;

    /* Gray and alpha (premultiplied, two bytes a pixel) as 32-bit pixels:
       the drawing code takes those. */
    if (format == 'GA8 ') {
        NSMutableData *wide = [NSMutableData dataWithLength:(NSUInteger)width * 4 * height];
        const uint8_t *in = [pixels bytes];
        uint8_t *out = [wide mutableBytes];

        if ((NSUInteger)bytesPerRow * height > [pixels length])
            return NULL;
        for (uint32_t y = 0; y < height; y++)
            for (uint32_t x = 0; x < width; x++) {
                const uint8_t *g = in + (NSUInteger)y * bytesPerRow + 2 * x;
                uint8_t *o = out + ((NSUInteger)y * width + x) * 4;

                o[0] = o[1] = o[2] = g[0];
                o[3] = g[1];
            }
        pixels = wide;
        bytesPerRow = (NSUInteger)width * 4;
    }
    space = CGColorSpaceCreateDeviceRGB();
    provider = CGDataProviderCreateWithCFData((CFDataRef)pixels);
    image = CGImageCreate(width, height, 8, 32, bytesPerRow, space,
                          kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little,
                          provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(space);
    if (image == NULL || NSIsEmptyRect(region))
        return image;
    cropped = CGImageCreateWithImageInRect(image, NSRectToCGRect(region));
    CGImageRelease(image);
    return cropped;
}

/* A rendition as an image representation, or nil. */
- (NSImageRep *)_representationOf:(NSData *)rendition {
    const uint8_t *p = [rendition bytes];
    uint32_t width, height, scale, format, infoLength;
    uint16_t layout;
    NSUInteger bytesPerRow = 0;
    NSData *source = rendition;
    NSRect region = NSZeroRect;

    if ([rendition length] < CSI_HEADER_SIZE || memcmp(p, "ISTC", 4) != 0)
        return nil;
    width = le32(p + 12);
    height = le32(p + 16);
    scale = le32(p + 20);
    format = le32(p + 24);
    layout = le16(p + 36);
    infoLength = le32(p + 168);
    if (CSI_HEADER_SIZE + (NSUInteger)infoLength > [rendition length])
        return nil;

    // The information list: bytes per row, a reference into an atlas.
    for (NSUInteger at = CSI_HEADER_SIZE; at + 8 <= CSI_HEADER_SIZE + infoLength;) {
        uint32_t magic = le32(p + at), length = le32(p + at + 4);

        if (at + 8 + length > CSI_HEADER_SIZE + infoLength)
            break;
        if (magic == InfoBytesPerRow && length >= 4)
            bytesPerRow = le32(p + at + 8);
        else if (magic == InfoReference && length >= 30 && memcmp(p + at + 8, "KLNI", 4) == 0) {
            // The atlas a region is in: by its key's attributes (identifier,
            // value pairs; the others are 0).
            uint16_t pairsLength = le16(p + at + 34);
            NSMutableData *key;
            uint8_t *k;

            region = NSMakeRect(le32(p + at + 16), le32(p + at + 20), le32(p + at + 24), le32(p + at + 28));
            if (30 + (NSUInteger)pairsLength > length)
                break;
            /* The key's attributes are written straight into the key, which
               starts as zeros (a stack array as long as the format's
               _keyCount, a number of the file, ran past the stack). */
            key = [NSMutableData dataWithLength:2 * (NSUInteger)_keyCount];
            k = [key mutableBytes];
            if (key == nil || (k == NULL && _keyCount != 0))
                return nil;
            for (NSUInteger pair = 0; pair + 4 <= pairsLength; pair += 4) {
                uint16_t identifier = le16(p + at + 38 + pair), value = le16(p + at + 40 + pair);

                for (uint32_t i = 0; i < _keyCount; i++)
                    if (identifier != 0 && _keyFormat[i] == identifier) {
                        k[2 * i] = value & 0xff;
                        k[2 * i + 1] = value >> 8;
                    }
            }
            source = [_renditions objectForKey:key];
        }
        at += 8 + length;
    }
    if (source == nil)
        return nil;

    if (layout == LayoutPDF || format == 'PDF ') {
        NSUInteger at = CSI_HEADER_SIZE + infoLength;

        NSData *document;

        if ([rendition length] < at + 12 || memcmp(p + at, "DWAR", 4) != 0)
            return nil;
        document = rawData([rendition subdataWithRange:NSMakeRange(at + 12, MIN((NSUInteger)le32(p + at + 8), [rendition length] - at - 12))]);
        if ([document length] < 5 || memcmp([document bytes], "%PDF-", 5) != 0)
            return nil;
        return [NSPDFImageRep imageRepWithData:document];
    }

    // A bitmap: its own pixels, or the atlas' it refers to.
    const uint8_t *s = [source bytes];
    uint32_t sourceWidth = le32(s + 12), sourceHeight = le32(s + 16), sourceFormat = le32(s + 24);
    if (source != rendition) {
        uint32_t sourceInfo = le32(s + 168);

        bytesPerRow = 0;
        for (NSUInteger at = CSI_HEADER_SIZE; at + 8 <= CSI_HEADER_SIZE + sourceInfo;) {
            uint32_t magic = le32(s + at), length = le32(s + at + 4);

            if (magic == InfoBytesPerRow && length >= 4)
                bytesPerRow = le32(s + at + 8);
            at += 8 + length;
        }
    }
    if (sourceFormat != 'ARGB' && sourceFormat != 'GA8 ')
        return nil;
    /* A region of an atlas is counted from its bottom edge; a CGImage's
       rectangles from its top. */
    if (!NSIsEmptyRect(region))
        region.origin.y = sourceHeight - NSMaxY(region);
    if (bytesPerRow == 0)
        bytesPerRow = sourceWidth * (sourceFormat == 'GA8 ' ? 2 : 4);

    NSData *pixels = [self _pixelsOf:source length:bytesPerRow * sourceHeight];
    CGImageRef image = pixels != nil ? createImage(pixels, sourceFormat, sourceWidth, sourceHeight, bytesPerRow, region) : NULL;
    NSBitmapImageRep *rep;

    if (image == NULL)
        return nil;
    rep = [[[NSBitmapImageRep alloc] initWithCGImage:image] autorelease];
    CGImageRelease(image);
    // Its size in points: pixels over its scale (100 is 1x).
    if (scale >= 100) {
        CGFloat factor = scale / 100.0;
        [rep setSize:NSMakeSize([rep pixelsWide] / factor, [rep pixelsHigh] / factor)];
    }
    (void)width;
    (void)height;
    return rep;
}

#pragma mark - Images by name

/* A color rendition's color. */
static NSColor *colorOf(NSData *rendition) {
    const uint8_t *p = [rendition bytes];
    NSUInteger length = [rendition length];
    uint32_t infoLength, space, count;
    double components[4];

    if (length < CSI_HEADER_SIZE || le16(p + 36) != LayoutColor)
        return nil;
    infoLength = le32(p + 168);
    if ((NSUInteger)CSI_HEADER_SIZE + infoLength + 16 > length)
        return nil;
    p += CSI_HEADER_SIZE + infoLength;
    length -= CSI_HEADER_SIZE + infoLength;
    if (memcmp(p, "RLOC", 4) != 0 || le32(p + 4) != 1)
        return nil;
    space = le32(p + 8);
    count = le32(p + 12);
    if ((count != 2 && count != 4) || 16 + 8 * (NSUInteger)count > length)
        return nil;
    for (uint32_t i = 0; i < count; i++) {
        uint64_t bits = (uint64_t)le32(p + 20 + 8 * i) << 32 | le32(p + 16 + 8 * i);
        memcpy(&components[i], &bits, sizeof(double));
    }
    if (count == 2)
        return [NSColor colorWithGenericGamma22White:components[0] alpha:components[1]];
    if (space != 1) {
        static BOOL warned;
        if (!warned) {
            warned = YES;
            NSLog(@"NSAssetCatalog: color space %u of a named color drawn as sRGB", space);
        }
    }
    return [NSColor colorWithSRGBRed:components[0] green:components[1] blue:components[2] alpha:components[3]];
}

- (NSColor *)colorNamed:(NSString *)name dark:(NSColor **)dark {
    NSNumber *identifier = [_facets objectForKey:name];
    NSColor *light = nil;

    if (dark != NULL)
        *dark = nil;
    if (identifier == nil)
        return nil;
    for (NSData *key in _renditions) {
        NSColor *color;
        uint16_t appearance;

        if ([self _attribute:AttributeIdentifier ofKey:key] != [identifier unsignedShortValue])
            continue;
        appearance = [self _attribute:AttributeAppearance ofKey:key];
        if (appearance > 1 || (color = colorOf([_renditions objectForKey:key])) == nil)
            continue;
        if (appearance == 0 && light == nil)
            light = color;
        else if (appearance == 1 && dark != NULL && *dark == nil)
            *dark = color;
    }
    return light;
}

/* A symbol of the app's own (its SVG renditions), as a template image; nil
   when the name is not a symbol. */
- (NSImage *)_symbolNamed:(NSNumber *)identifier {
    NSData *best = nil;
    int bestRank = INT_MAX;

    for (NSData *key in _renditions) {
        NSData *rendition;
        int rank;

        if ([self _attribute:AttributeIdentifier ofKey:key] != [identifier unsignedShortValue] ||
            [self _attribute:AttributeAppearance ofKey:key] != 0)
            continue;
        rendition = [_renditions objectForKey:key];
        if ([rendition length] < CSI_HEADER_SIZE || le16((const uint8_t *)[rendition bytes] + 36) != LayoutSymbol)
            continue;
        // Regular (4) before the others, then medium (2), small, large.
        rank = abs((int)[self _attribute:AttributeGlyphWeight ofKey:key] - 4) * 10 +
               abs((int)[self _attribute:AttributeGlyphSize ofKey:key] - 2) * 2 +
               ([self _attribute:AttributeGlyphSize ofKey:key] > 2);
        if (rank < bestRank) {
            bestRank = rank;
            best = rendition;
        }
    }
    if (best == nil)
        return nil;

    const uint8_t *p = [best bytes];
    NSUInteger at = CSI_HEADER_SIZE + le32(p + 168);
    NSData *document;
    NSImageRep *rep;
    NSImage *image;

    if ([best length] < at + 12 || memcmp(p + at, "DWAR", 4) != 0)
        return nil;
    document = rawData([best subdataWithRange:NSMakeRange(at + 12, MIN((NSUInteger)le32(p + at + 8), [best length] - at - 12))]);
    if ((rep = symbolRep(document)) == nil)
        return nil;
    image = [[[NSImage alloc] initWithSize:[rep size]] autorelease];
    [image addRepresentation:rep];
    [image setTemplate:YES];
    return image;
}

- (NSArray *)namesOfImages {
    return [_facets allKeys];
}

/* The image of this name: a representation for each scale, the light
   appearance's (Minkar draws in light). */
- (NSImage *)imageNamed:(NSString *)name {
    NSNumber *identifier = [_facets objectForKey:name];
    NSMutableDictionary *byScale = [NSMutableDictionary dictionary];
    NSImage *image;

    if (identifier == nil)
        return nil;
    if ((image = [self _symbolNamed:identifier]) != nil)
        return image;
    for (NSData *key in _renditions) {
        uint16_t scale;

        if ([self _attribute:AttributeIdentifier ofKey:key] != [identifier unsignedShortValue])
            continue;
        if ([self _attribute:AttributeAppearance ofKey:key] != 0)
            continue;
        scale = [self _attribute:AttributeScale ofKey:key];
        if ([byScale objectForKey:[NSNumber numberWithUnsignedShort:scale]] != nil)
            continue;
        NSImageRep *rep = [self _representationOf:[_renditions objectForKey:key]];

        if (rep != nil)
            [byScale setObject:rep forKey:[NSNumber numberWithUnsignedShort:scale]];
    }
    if ([byScale count] == 0)
        return nil;
    image = [[[NSImage alloc] initWithSize:NSZeroSize] autorelease];
    for (NSNumber *scale in [[byScale allKeys] sortedArrayUsingSelector:@selector(compare:)])
        [image addRepresentation:[byScale objectForKey:scale]];
    [image setSize:[[[image representations] objectAtIndex:0] size]];
    return image;
}

@end
