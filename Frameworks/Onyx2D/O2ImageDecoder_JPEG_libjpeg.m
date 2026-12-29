#import "O2ImageDecoder_JPEG_libjpeg.h"
#include <limits.h>
#include <stdint.h>

#import "O2Defines_libjpeg.h"

#ifdef LIBJPEG_PRESENT

#import <jpeglib.h>
#include <stdlib.h>
#include <string.h>

@implementation O2ImageDecoder_JPEG_libjpeg

typedef struct o2jpg_error_mgr {
struct jpeg_error_mgr err;
jmp_buf jmp; // Additional info about where to go on error
} o2jpg_error_mgr;

/* Minkar: the largest image this reader decoded before: the RGBA output's
   size was checked against UINT_MAX (4 GiB). Now before anything is started
   or reserved, and in 64 bits. */
static int o2jpegOutputFits(JDIMENSION width, JDIMENSION height)
{
	return width != 0 && height != 0 && (uint64_t)width * height * 4 <= UINT_MAX;
}

// Use libjpeg to do the decoding
static void o2error_exit(j_common_ptr cinfo)
{
	o2jpg_error_mgr *o2err = (o2jpg_error_mgr *)cinfo->err;
    
	// Doesn't hurt to display what went wrong
	(*cinfo->err->output_message)(cinfo);
	
	// Jump to our error handling code
	longjmp(o2err->jmp, 1);
}

/* Minkar's own limit: a progressive JPEG with more scans than this is not
   read. Each scan may walk the whole image again with almost no data (a run
   of end-of-block codes), so a small file could keep the reader busy for
   minutes; 500 is what libjpeg-turbo's TurboJPEG uses for its
   TJFLAG_LIMITSCANS (BSD/lib/libjpeg/turbojpeg.c, djpeg's -maxscans). */
#define O2JPEGMaxScans 500

static void o2progress(j_common_ptr cinfo)
{
	if (cinfo->is_decompressor && ((j_decompress_ptr)cinfo)->input_scan_number > O2JPEGMaxScans) {
		NSLog(@"JPEG image has more than %d scans: not read", O2JPEGMaxScans);
		longjmp(((o2jpg_error_mgr *)cinfo->err)->jmp, 1);
	}
}

/* Minkar: what a JPEG may make libjpeg do, set before the header is
   read: no more scans than O2JPEGMaxScans. */
static void o2limit(j_decompress_ptr cinfo, struct jpeg_progress_mgr *progress)
{
	memset(progress, 0, sizeof(*progress));
	progress->progress_monitor = o2progress;
	cinfo->progress = progress;
}

/* Minkar: the output is freed when libjpeg gives up (it was lost with each
   bad file), and the size is checked before anything is reserved. */
static unsigned char *stbi_jpeg_load_from_memory(const uint8_t const *buffer, int len, int *x, int *y)
{
	struct jpeg_decompress_struct cinfo;
	struct jpeg_progress_mgr progress;
	o2jpg_error_mgr jerr;
	/* Changed after setjmp and read after longjmp. */
	unsigned char *volatile outputImage = NULL;
    
	memset(&cinfo, 0, sizeof(cinfo));
	cinfo.err = jpeg_std_error(&jerr.err);
	// Use our own exit routine - we don't want to exit the app when something goes wrong
	jerr.err.error_exit = o2error_exit;
	// We need to use setjmp since the error exit method must no return
	if (setjmp(jerr.jmp)) {
		// Do some cleaning and return an empty image
		jpeg_destroy_decompress(&cinfo);
		free(outputImage);
		return 0;
	}
	jpeg_create_decompress(&cinfo);
	o2limit(&cinfo, &progress);
	
	/// Read the data from our memory buffer
	jpeg_mem_src( &cinfo, (unsigned char *)buffer, len );
    
	// Setup the jpeg header and set the decompress options
	jpeg_read_header(&cinfo, TRUE);

	if (!o2jpegOutputFits(cinfo.image_width, cinfo.image_height)) {
		NSLog(@"JPEG image of %ux%u is not read: too large, or empty", cinfo.image_width, cinfo.image_height);
		jpeg_destroy_decompress(&cinfo);
		return NULL;
	}
    
	// We only support RGBA format for the output format
	if (cinfo.jpeg_color_space == JCS_CMYK || cinfo.jpeg_color_space == JCS_YCCK) {
		// libjpeg doesn't know how to do the CMYK->RGBx conversion - we'll have to do it
		// ourself
		cinfo.out_color_space = JCS_CMYK;
	} else {
#ifdef JCS_ALPHA_EXTENSIONS
		// libjpeg turbo can convert the output data directly to the RGBA buffer format we want
		cinfo.out_color_space = JCS_EXT_RGBA;
#else
		cinfo.out_color_space = JCS_RGB;
#endif
	}
    int wantedPixelSize = cinfo.output_components = cinfo.out_color_components = 4;
	
	
	jpeg_start_decompress( &cinfo );
	*x = cinfo.output_width;
	*y = cinfo.output_height;
	
	// Number of bytes in a decompressed row
	size_t bytesPerRow = (size_t)cinfo.output_width*wantedPixelSize;
	if (cinfo.output_components != wantedPixelSize || !o2jpegOutputFits(cinfo.output_width, cinfo.output_height)) {
		jpeg_destroy_decompress(&cinfo);
		return NULL; /* too big - let constructor fail */
	}
	
	// Buffer for the final decompressed data
	outputImage = (unsigned char*)malloc(bytesPerRow*cinfo.output_height);
	if (outputImage) {
#ifdef JCS_ALPHA_EXTENSIONS
        // Scanline buffers pointers - they'll point directly to the final image buffer
        /* Minkar: four at most (libjpeg's largest rec_outbuf_height), not a number from the file. */
        JSAMPROW scanlineBuffer[4];
#else
        // Scanline buffers
        JSAMPARRAY scanlineBuffer = (*cinfo.mem->alloc_sarray)((j_common_ptr) &cinfo, JPOOL_IMAGE, bytesPerRow, cinfo.rec_outbuf_height);
#endif
        
        while(cinfo.output_scanline < cinfo.output_height) {
            JDIMENSION currentLine = cinfo.output_scanline;
            JDIMENSION count;
#ifdef JCS_ALPHA_EXTENSIONS
            // We'll decode directly into the final buffer, never past its last row
            JDIMENSION rows = MIN(MIN((JDIMENSION)cinfo.rec_outbuf_height, (JDIMENSION)4), cinfo.output_height - currentLine);
            for (JDIMENSION i = 0; i < rows; ++i) {
                scanlineBuffer[i] = outputImage + (currentLine + i)*bytesPerRow;
            }
            count = jpeg_read_scanlines(&cinfo, scanlineBuffer, rows);
            if (count == 0)
                break;
            if (cinfo.out_color_space == JCS_CMYK) {
                // Convert from CMYK to RGBA: the rows libjpeg gave
                for (JDIMENSION i = 0; i < count; ++i) {
                    unsigned char *out = outputImage + (currentLine++)*bytesPerRow;
                    for (int j = 0; j < cinfo.output_width; ++j) {
                        unsigned char c = out[0];
                        unsigned char m = out[1];
                        unsigned char y = out[2];
                        unsigned char k = out[3];
                        int r = (c*k)/255;
                        int g = (m*k)/255;
                        int b = (y*k)/255;
                        
                        *out++ = r;
                        *out++ = g;
                        *out++ = b;
                        *out++ = 0xff; // add the alpha component
                    }
                }
            }
#else
            count = jpeg_read_scanlines(&cinfo, scanlineBuffer, cinfo.rec_outbuf_height);
            if (count == 0)
                break;
            for (JDIMENSION i = 0; i < count; ++i) {
                char *out = outputImage + (currentLine++)*bytesPerRow;
                const char *scanline = scanlineBuffer[i];
                for (int j = 0; j < cinfo.output_width; ++j) {
                    if (cinfo.out_color_space == JCS_CMYK) {
                        // Convert from CMYK to RGBA
                        unsigned char c = *scanline++;
                        unsigned char m = *scanline++;
                        unsigned char y = *scanline++;
                        unsigned char k = *scanline++;
                        int r = (c*k)/255;
                        int g = (m*k)/255;
                        int b = (y*k)/255;
                        
                        *out++ = r;
                        *out++ = g;
                        *out++ = b;
                        *out++ = 0xff; // add the alpha component
                    } else {
                        // Convert from RGB to RGBA
                        *out++ = *scanline++;
                        *out++ = *scanline++;
                        *out++ = *scanline++;
                        *out++ = 0xff; // add the alpha component
                    }
                }
            }
#endif
        }
	}
	if (outputImage == NULL || cinfo.output_scanline < cinfo.output_height) {
		/* Minkar: no memory, or libjpeg gives no more rows: the image is
		   not read, and there is nothing to finish. */
		jpeg_destroy_decompress(&cinfo);
		free(outputImage);
		return NULL;
	}
	// We're done - do some cleanup
	jpeg_finish_decompress( &cinfo );
	jpeg_destroy_decompress( &cinfo );
	
	return outputImage;
}

/* Minkar: the samples of a PDF's DCTDecode stream, in the image's own
   components, 8 bits each, with nothing between them: gray, RGB (from
   YCbCr) or CMYK (from YCCK), as the PDF Reference's DCTDecode filter
   gives them; the image's color space and Decode array take it from
   there. Data that breaks off gives the rows there are, then zeros. */
+(NSData *)componentsOfJPEG:(NSData *)jpeg {
	struct jpeg_decompress_struct cinfo;
	struct jpeg_progress_mgr progress;
	o2jpg_error_mgr jerr;
	/* What is changed after setjmp and read after longjmp. */
	NSMutableData *volatile result = nil;

	memset(&cinfo, 0, sizeof(cinfo));
	cinfo.err = jpeg_std_error(&jerr.err);
	jerr.err.error_exit = o2error_exit;
	if (setjmp(jerr.jmp)) {
		jpeg_destroy_decompress(&cinfo);
		return result;
	}
	jpeg_create_decompress(&cinfo);
	o2limit(&cinfo, &progress);
	jpeg_mem_src(&cinfo, (unsigned char *)[jpeg bytes], [jpeg length]);
	jpeg_read_header(&cinfo, TRUE);
	if (!o2jpegOutputFits(cinfo.image_width, cinfo.image_height)) {
		NSLog(@"JPEG image of %ux%u in a PDF is not read: too large, or empty", cinfo.image_width, cinfo.image_height);
		jpeg_destroy_decompress(&cinfo);
		return nil;
	}
	switch (cinfo.jpeg_color_space) {
	case JCS_GRAYSCALE:
		cinfo.out_color_space = JCS_GRAYSCALE;
		break;
	case JCS_CMYK:
	case JCS_YCCK:
		cinfo.out_color_space = JCS_CMYK;
		break;
	case JCS_RGB:
	case JCS_YCbCr:
		cinfo.out_color_space = JCS_RGB;
		break;
	default:
		break;
	}
	jpeg_start_decompress(&cinfo);

	size_t rowBytes = (size_t)cinfo.output_width * cinfo.output_components;

	/* libjpeg's dimensions are 16 bits: this does not overflow. */
	result = [NSMutableData dataWithLength:rowBytes * cinfo.output_height];
	if (result == nil) {
		jpeg_destroy_decompress(&cinfo);
		return nil;
	}
	while (cinfo.output_scanline < cinfo.output_height) {
		JSAMPROW row = (JSAMPROW)[result mutableBytes] + rowBytes * cinfo.output_scanline;

		/* Minkar: no row given means no more: the rest stays zero. */
		if (jpeg_read_scanlines(&cinfo, &row, 1) == 0) {
			jpeg_destroy_decompress(&cinfo);
			return result;
		}
	}
	jpeg_finish_decompress(&cinfo);
	jpeg_destroy_decompress(&cinfo);
	return result;
}

-initWithDataProvider:(O2DataProviderRef)dataProvider {
    
    _compressionType=O2ImageCompressionJPEG;
    _dataProvider=[dataProvider retain];
    
    CFDataRef encodedData=O2DataProviderCopyData(dataProvider);
    CFIndex encodedLength=CFDataGetLength(encodedData);
    const uint8_t *encodedBytes=CFDataGetBytePtr(encodedData);
    
    int      comp;
    uint8_t *bitmap;
    
    int width,height;
    
    bitmap=stbi_jpeg_load_from_memory(encodedBytes,encodedLength,&width,&height);
    
    CFRelease(encodedData);
    
    if(bitmap==NULL){
        [self dealloc];
        return nil;
    }
    
    _width=width;
    _height=height;
    _bitsPerComponent=8;
    _bitsPerPixel=32;
    _bytesPerRow=(_bitsPerPixel/(sizeof(char)*8))*_width;
    _colorSpace=O2ColorSpaceCreateDeviceRGB();
    _bitmapInfo=kO2BitmapByteOrder32Big|kO2ImageAlphaPremultipliedLast;
    
    _pixelData=(CFDataRef)[[NSData alloc] initWithBytesNoCopy:bitmap length:_bytesPerRow*_height freeWhenDone:YES];
    
    return self;
}

-(void)dealloc {
    [_dataProvider release];
    [_colorSpace release];
    /* Minkar: none when the JPEG was not read; CFRelease(NULL) ends the app. */
    if(_pixelData!=NULL)
        CFRelease(_pixelData);
    [super dealloc];
}

-(CFDataRef)createPixelData {
    return CFRetain(_pixelData);
}

@end

#endif

