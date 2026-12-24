#import <Onyx2D/O2Font.h>

#import <stddef.h>
#import <pthread.h>
#import <ft2build.h>
#import FT_FREETYPE_H
#import FT_RENDER_H
#import FT_MULTIPLE_MASTERS_H
#import FT_ADVANCES_H
#import <fontconfig.h>

@interface O2Font_FT : O2Font {
    FT_Face _face;
    CGFloat _pixelSize;
    NSString *_path;		/* the file the face is read from, or nil */
    FT_Long _faceIndex;		/* the face in that file (a collection has several) */
    NSData *_data;		/* the bytes the face is read from, or nil */
    NSDictionary *_variations;	/* axis name -> value, for an instance */
    pthread_mutex_t _faceLock;	/* the face is used by one thread at a time */
    BOOL _faceLockMade;
}

@property (readonly) FT_Face face;
/* A FreeType face is not to be used by two threads at once (its glyph
 * slot, size and streams are shared): -face and what it gives are used
 * between these, which nest. */
- (void)lockFace;
- (void)unlockFace;
/* Sets the face's size, only when it changes: FreeType runs the font's
 * hinting program again on every change, the same size or not. */
- (void)setPixelSize:(CGFloat)size;
/* The installed family drawn in place of one the system lacks, or nil. */
+ (NSString *)familyStandingInForFamily:(NSString *)name;

@end

FT_Library O2FontSharedFreeTypeLibrary();
FcConfig *O2FontSharedFontConfig();
