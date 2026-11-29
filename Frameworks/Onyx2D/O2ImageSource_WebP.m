/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Onyx2D/O2ImageSource_WebP.h>
#import <Onyx2D/O2DataProvider.h>
#import <Onyx2D/O2ColorSpace.h>
#import <Onyx2D/O2Image.h>
#include <dlfcn.h>
#include <string.h>

/* libwebp's simple decoding API (decode.h), stable since 0.1. */
typedef int (*WebPGetInfoFn)(const uint8_t *data, size_t size, int *width, int *height);
typedef uint8_t *(*WebPDecodeRGBAFn)(const uint8_t *data, size_t size, int *width, int *height);
typedef void (*WebPFreeFn)(void *ptr);

static WebPGetInfoFn webpGetInfo;
static WebPDecodeRGBAFn webpDecodeRGBA;
static WebPFreeFn webpFree;

/* The library WebKit installs (BSD/lib/libwebp), opened once. */
static BOOL loadWebP(void)
{
    static int loaded = -1;

    if (loaded < 0) {
        void *lib = dlopen("/usr/lib/webkit/libwebp.7.dylib", RTLD_LAZY | RTLD_LOCAL);

        if (lib != NULL) {
            webpGetInfo = (WebPGetInfoFn)dlsym(lib, "WebPGetInfo");
            webpDecodeRGBA = (WebPDecodeRGBAFn)dlsym(lib, "WebPDecodeRGBA");
            webpFree = (WebPFreeFn)dlsym(lib, "WebPFree");
        }
        loaded = webpGetInfo != NULL && webpDecodeRGBA != NULL;
    }
    return loaded;
}

@implementation O2ImageSource_WebP

/* "RIFF", its size, then "WEBP". */
+ (BOOL)isPresentInDataProvider:(O2DataProvider *)provider
{
    unsigned char check[12];

    if ([provider getBytes:check range:NSMakeRange(0, sizeof(check))] != sizeof(check))
        return NO;
    return memcmp(check, "RIFF", 4) == 0 && memcmp(check + 8, "WEBP", 4) == 0;
}

- (id)initWithDataProvider:(O2DataProvider *)provider options:(NSDictionary *)options
{
    [super initWithDataProvider:provider options:options];
    _webp = (NSData *)O2DataProviderCopyData(provider);
    return self;
}

- (void)dealloc
{
    [_webp release];
    [super dealloc];
}

- (CFStringRef)type
{
    return (CFStringRef)@"org.webmproject.webp";
}

- (unsigned)count
{
    return 1;
}

- (O2Image *)createImageAtIndex:(unsigned)index options:(NSDictionary *)options
{
    int width = 0, height = 0;
    uint8_t *pixels;

    if (index != 0 || !loadWebP())
        return nil;
    if (!webpGetInfo([_webp bytes], [_webp length], &width, &height) || width <= 0 || height <= 0)
        return nil;
    pixels = webpDecodeRGBA([_webp bytes], [_webp length], &width, &height);
    if (pixels == NULL)
        return nil;

    size_t bytesPerRow = (size_t)width * 4;
    NSData *bitmap = [[NSData alloc] initWithBytes:pixels length:bytesPerRow * (size_t)height];
    if (webpFree != NULL)
        webpFree(pixels);
    else
        free(pixels);

    O2DataProvider *provider = O2DataProviderCreateWithCFData((CFDataRef)bitmap);
    O2ColorSpace *colorSpace = O2ColorSpaceCreateDeviceRGB();
    /* WebPDecodeRGBA gives R, G, B, A, the alpha not premultiplied. */
    O2Image *image = [[O2Image alloc] initWithWidth:width height:height bitsPerComponent:8 bitsPerPixel:32
        bytesPerRow:bytesPerRow colorSpace:colorSpace
        bitmapInfo:kO2BitmapByteOrder32Big | kO2ImageAlphaLast decoder:NULL provider:provider
        decode:NULL interpolate:NO renderingIntent:kO2RenderingIntentDefault];

    [colorSpace release];
    [provider release];
    [bitmap release];
    return image;
}

@end
