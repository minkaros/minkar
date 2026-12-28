/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

#include <mach/mach_time.h>
#include <math.h>
#include <pixman.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#import "WSCompositor.h"
#import "WSCompositorBackend.h"
#import "WSDisplayStream.h"
#import "WSSurface.h"

@implementation WSUnderLayer
@end

@implementation WSFrameItem
- (instancetype)init
{
	if ((self = [super init]) != nil)
		_scale = 1;
	return self;
}

- (void)dealloc
{
	if (_layerNotify != MACH_PORT_NULL)
		mach_port_deallocate(mach_task_self(), _layerNotify);
}
@end

/* ---- The cursor: Atlas's arrow (/System/Library/Cursors/arrowCursor.bgra,
 * made by SystemLibrary/Cursors/gen-cursors.py: width, height, hot spot,
 * then premultiplied BGRA), or the one drawn here, hot spot at its tip ---- */

static const char *const arrow[] = {
	"X          ",
	"XX         ",
	"X.X        ",
	"X..X       ",
	"X...X      ",
	"X....X     ",
	"X.....X    ",
	"X......X   ",
	"X.......X  ",
	"X........X ",
	"X.....XXXXX",
	"X..X..X    ",
	"X.X X..X   ",
	"XX  X..X   ",
	"X    X..X  ",
	"     X..X  ",
	"      XX   ",
};
enum { kArrowWidth = 11, kArrowHeight = 17 };
#define kArrowPath	"/System/Library/Cursors/arrowCursor.bgra"

static int arrowWidth = kArrowWidth, arrowHeight = kArrowHeight, arrowHotX, arrowHotY;

/* The arrow from its file: NULL when it is missing or not one. */
static pixman_image_t *
cursorImageFromFile(void)
{
	FILE *f = fopen(kArrowPath, "rb");
	uint32_t header[4];
	uint32_t *pixels;

	if (f == NULL)
		return NULL;
	if (fread(header, sizeof(header), 1, f) != 1 || header[0] == 0 || header[1] == 0 ||
	    header[0] > 64 || header[1] > 64 || header[2] >= header[0] || header[3] >= header[1]) {
		fclose(f);
		return NULL;
	}
	pixels = malloc((size_t)header[0] * header[1] * 4);
	if (pixels == NULL || fread(pixels, 4, (size_t)header[0] * header[1], f) != (size_t)header[0] * header[1]) {
		free(pixels);
		fclose(f);
		return NULL;
	}
	fclose(f);
	arrowWidth = (int)header[0];
	arrowHeight = (int)header[1];
	arrowHotX = (int)header[2];
	arrowHotY = (int)header[3];
	return pixman_image_create_bits(PIXMAN_a8r8g8b8, arrowWidth, arrowHeight, pixels, arrowWidth * 4);
}

static pixman_image_t *cursorImage(void);

void
WSCursorArrowMetrics(int *width, int *height, int *hotX, int *hotY)
{
	(void)cursorImage();
	*width = arrowWidth;
	*height = arrowHeight;
	*hotX = arrowHotX;
	*hotY = arrowHotY;
}

WSCursorShape *
WSCursorArrowShape(void)
{
	pixman_image_t *image = cursorImage();
	int w = pixman_image_get_width(image), h = pixman_image_get_height(image);
	int stride = pixman_image_get_stride(image);
	NSMutableData *pixels = [NSMutableData dataWithLength:(NSUInteger)w * h * 4];
	const uint8_t *from = (const uint8_t *)pixman_image_get_data(image);

	for (int y = 0; y < h; y++)
		memcpy((uint8_t *)pixels.mutableBytes + (size_t)y * w * 4, from + (size_t)y * stride,
		    (size_t)w * 4);
	return [[WSCursorShape alloc] initWithPixels:pixels width:(uint32_t)w height:(uint32_t)h
	    hotX:arrowHotX hotY:arrowHotY];
}

static pixman_image_t *
cursorImage(void)
{
	static pixman_image_t *image;
	static uint32_t pixels[kArrowWidth * kArrowHeight];

	if (image == NULL)
		image = cursorImageFromFile();
	if (image == NULL) {
		for (int y = 0; y < kArrowHeight; y++)
			for (int x = 0; x < kArrowWidth; x++) {
				char c = arrow[y][x];
				pixels[y * kArrowWidth + x] = c == 'X' ? 0xff000000 :
				    c == '.' ? 0xffffffff : 0;
			}
		image = pixman_image_create_bits(PIXMAN_a8r8g8b8, kArrowWidth, kArrowHeight,
		    pixels, kArrowWidth * 4);
	}
	return image;
}

/* ---- Statistics, for every display ---- */

static pthread_mutex_t statsLock = PTHREAD_MUTEX_INITIALIZER;
static SLSServerStats stats;

/* The last samples of each measurement (G4.6), for their percentiles. */
enum { kSamples = 1024 };
typedef struct {
	uint32_t us[kSamples];
	unsigned count, next;
} Samples;
static Samples frameSamples, composeSamples, damageSamples, inputSamples;
static uint64_t pendingInput;	/* the oldest input not yet shown (mach time) */
static uint64_t mainRefreshMicros;

static void
addSample(Samples *s, uint64_t us)
{
	s->us[s->next] = us > UINT32_MAX ? UINT32_MAX : (uint32_t)us;
	s->next = (s->next + 1) % kSamples;
	if (s->count < kSamples)
		s->count++;
}

static int
compareUInt32(const void *a, const void *b)
{
	uint32_t x = *(const uint32_t *)a, y = *(const uint32_t *)b;
	return x < y ? -1 : x > y;
}

/* The pth percentile (0-100) of the samples kept, 0 without any. */
static uint64_t
percentile(const Samples *s, unsigned p)
{
	uint32_t sorted[kSamples];

	if (s->count == 0)
		return 0;
	memcpy(sorted, s->us, s->count * sizeof(sorted[0]));
	qsort(sorted, s->count, sizeof(sorted[0]), compareUInt32);
	unsigned i = (s->count * p + 99) / 100;
	return sorted[i == 0 ? 0 : i - 1];
}

static uint64_t
micros(uint64_t ticks)
{
	static mach_timebase_info_data_t tb;

	if (tb.denom == 0)
		mach_timebase_info(&tb);
	return ticks * tb.numer / tb.denom / 1000;
}

static NSMutableArray<WSCompositor *> *compositors;
static _Atomic uint64_t compositorGPU;

void
WSDamageGlobalRect(SLSRect rect)
{
	for (WSCompositor *c in compositors)
		[c damageGlobalRect:rect];
}

/* Ticks with nothing to do before the display link sleeps. */
static const unsigned kIdleTicks = 2;

/* A layer under a window's content at (x, y) of the window, in clip:
 * one to one, or scaled to its drawn size (a video's frame). */
static void
drawUnderLayer(id<WSCompositorBackend> backend, WSUnderLayer *under, int x, int y, SLSIntRect clip,
    double alpha)
{
	WSSurface *surface = under.surface;

	if (under.drawWidth == surface.width && under.drawHeight == surface.height && !under.flipped)
		[backend drawSurface:surface x:x + under.x y:y + under.y clip:clip alpha:alpha];
	else
		[backend drawSurface:surface x:x + under.x y:y + under.y width:(int)under.drawWidth
		    height:(int)under.drawHeight flipped:under.flipped clip:clip alpha:alpha];
}

/*
 * A window's rounded shape at x, y (w x h): the rectangle less its corners
 * outside a circle of kWSShadowCornerRadius, as AppKit clears them
 * (NSThemeFrame), one span a row in the corners' rows.
 */
static void
roundedShape(pixman_region32_t *shape, int x, int y, int w, int h)
{
	const int r = kWSShadowCornerRadius;

	pixman_region32_init_rect(shape, x, y + r, (unsigned)w, (unsigned)(h - 2 * r));
	for (int row = 0; row < r; row++) {
		double dy = r - row - 0.5;
		int inset = (int)ceil(r - sqrt((double)r * r - dy * dy));
		pixman_region32_union_rect(shape, shape, x + inset, y + row, (unsigned)(w - 2 * inset), 1);
		pixman_region32_union_rect(shape, shape, x + inset, y + h - 1 - row, (unsigned)(w - 2 * inset), 1);
	}
}

/* How long the boot screen may stay before the first frame. */
#define kFirstFrameHoldNanos	(3 * NSEC_PER_SEC)

/* Whether windows with content (or shielding windows) cover the display. */
static BOOL
coversDisplay(NSArray<WSFrameItem *> *items, double ox, double oy, uint32_t width,
    uint32_t height)
{
	pixman_region32_t covered;
	pixman_region32_init(&covered);
	for (WSFrameItem *item in items) {
		WSSurface *surface = item.surface;
		if (!item.solid && (surface == nil || !surface.committed || item.alpha <= 0))
			continue;
		int x = (int)floor(item.frame.x - ox), y = (int)floor(item.frame.y - oy);
		int w = (int)ceil(item.frame.width), h = (int)ceil(item.frame.height);
		if (w > 0 && h > 0)
			pixman_region32_union_rect(&covered, &covered, x, y, (unsigned)w, (unsigned)h);
	}
	pixman_box32_t all = { 0, 0, (int32_t)width, (int32_t)height };
	BOOL covers = pixman_region32_contains_rectangle(&covered, &all) == PIXMAN_REGION_IN;
	pixman_region32_fini(&covered);
	return covers;
}

@implementation WSCompositor {
	WSDisplay *_display;
	dispatch_queue_t _render;
	dispatch_source_t _link;
	pthread_mutex_t _lock;		/* _damage, _pending, _sleeping, the origin */
	pixman_region32_t _damage;
	uint64_t _damageSince;		/* when _damage stopped being empty */
	uint64_t _periodMicros;		/* the display link's */
	BOOL _pending;			/* a frame is on its way */
	BOOL _sleeping;			/* the link is suspended */
	/* IPC queue only: the boot screen stays until the first frame. */
	BOOL _shown;			/* a frame was presented */
	uint64_t _holdUntil;		/* mach time; held no longer than this */
	unsigned _idle;			/* ticks in a row with nothing to do */
	double _originX, _originY;	/* the display's, global */
	uint32_t _width, _height;
	/* Render queue only: */
	pixman_region32_t _live;	/* where live surfaces showed last frame */
	NSMutableArray<WSDisplayStream *> *_streams;
	id<WSCompositorBackend> _backend;	/* draws and presents the frames */
}

+ (void)getStats:(SLSServerStats *)out
{
	pthread_mutex_lock(&statsLock);
	*out = stats;
	out->frameMicrosP50 = percentile(&frameSamples, 50);
	out->frameMicrosP95 = percentile(&frameSamples, 95);
	out->frameMicrosP99 = percentile(&frameSamples, 99);
	out->frameMicrosMax = percentile(&frameSamples, 100);
	out->damageMicrosP50 = percentile(&damageSamples, 50);
	out->damageMicrosP95 = percentile(&damageSamples, 95);
	out->inputMicrosP50 = percentile(&inputSamples, 50);
	out->inputMicrosP95 = percentile(&inputSamples, 95);
	out->inputSamples = inputSamples.count;
	out->refreshMicros = mainRefreshMicros;
	out->composeMicrosP50 = percentile(&composeSamples, 50);
	out->composeMicrosP95 = percentile(&composeSamples, 95);
	pthread_mutex_unlock(&statsLock);
}

+ (void)resetStats
{
	pthread_mutex_lock(&statsLock);
	memset(&stats, 0, sizeof(stats));
	memset(&frameSamples, 0, sizeof(frameSamples));
	memset(&composeSamples, 0, sizeof(composeSamples));
	memset(&damageSamples, 0, sizeof(damageSamples));
	memset(&inputSamples, 0, sizeof(inputSamples));
	pendingInput = 0;
	pthread_mutex_unlock(&statsLock);
}

- (instancetype)initWithDisplay:(WSDisplay *)display
{
	if ((self = [super init]) == nil)
		return nil;
	_display = display;
	pthread_mutex_init(&_lock, NULL);
	pixman_region32_init(&_damage);
	pixman_region32_init(&_live);
	_render = dispatch_queue_create("org.minkar.WindowServer.render",
	    dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL,
	    QOS_CLASS_USER_INTERACTIVE, 0));
	if (![self setUpBuffers])
		return nil;
	if (compositors == nil)
		compositors = [NSMutableArray array];
	[compositors addObject:self];
	return self;
}

/*
 * Which backend draws: pixman, unless the environment's WSCompositor or the
 * preference Compositor (org.minkar.WindowServer) says "vulkan". A display
 * whose GPU has no Vulkan driver falls back to pixman.
 */
static Class
backendClass(void)
{
	NSString *name = nil;
	const char *env = getenv("WSCompositor");

	if (env != NULL)
		name = @(env);
	else {
		CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("Compositor"),
		    CFSTR("org.minkar.WindowServer"));
		if (value != NULL && CFGetTypeID(value) == CFStringGetTypeID())
			name = [(__bridge NSString *)value copy];
		if (value != NULL)
			CFRelease(value);
	}
	/* name may be nil, whose compare: answers 0, NSOrderedSame. */
	return name != nil && [name caseInsensitiveCompare:@"vulkan"] == NSOrderedSame ?
	    [WSVulkanBackend class] : [WSPixmanBackend class];
}

+ (uint64_t)gpuEntryID
{
	return atomic_load(&compositorGPU);
}

/* The backend's buffers, for the current mode. */
- (BOOL)setUpBuffers
{
	uint32_t width = _display.width, height = _display.height;

	if (_backend == nil)
		_backend = [[backendClass() alloc] init];
	BOOL ready = [_backend setUpForDisplay:_display width:width height:height];
	if (!ready && ![_backend isKindOfClass:[WSPixmanBackend class]]) {
		fprintf(stderr, "WindowServer: display 0x%x: %s cannot draw here; pixman does\n",
		    _display.displayID, NSStringFromClass([_backend class]).UTF8String);
		_backend = [[WSPixmanBackend alloc] init];
		ready = [_backend setUpForDisplay:_display width:width height:height];
	}
	if (!ready) {
		fprintf(stderr, "WindowServer: display 0x%x: cannot map the framebuffer\n",
		    _display.displayID);
		return NO;
	}
	fprintf(stderr, "WindowServer: display 0x%x: %ux%u, %s\n", _display.displayID, width, height,
	    _backend.backendDescription.UTF8String);
	atomic_store(&compositorGPU, [_backend isKindOfClass:[WSVulkanBackend class]] ? _display.gpuEntryID : 0);
	pthread_mutex_lock(&_lock);
	_width = width;
	_height = height;
	_originX = _display.x;
	_originY = _display.y;
	pthread_mutex_unlock(&_lock);
	if (_link != NULL)	/* a new mode may run at another rate */
		[self followRefreshRate];
	[self damageAll];
	return YES;
}

/* The display link's period: the current mode's refresh rate. */
- (void)followRefreshRate
{
	const SLSDisplayMode *mode = [_display currentMode];
	double hz = (mode != NULL && mode->refreshRate >= 20) ? mode->refreshRate : 60;
	uint64_t interval = (uint64_t)(NSEC_PER_SEC / hz);
	_periodMicros = interval / 1000;
	if (_display.flags & kSLSDisplayMain) {
		pthread_mutex_lock(&statsLock);
		mainRefreshMicros = _periodMicros;
		pthread_mutex_unlock(&statsLock);
	}

	dispatch_source_set_timer(_link, dispatch_time(DISPATCH_TIME_NOW, interval), interval,
	    interval / 10);
}

- (void)start
{
	/* The display link ticks at the refresh rate while there is work, and
	 * sleeps after kIdleTicks ticks with none; damage wakes it. */
	_link = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, _render);
	[self followRefreshRate];
	__unsafe_unretained WSCompositor *me = self;	/* compositors live for good */
	dispatch_source_set_event_handler(_link, ^{ [me tick]; });
	mach_timebase_info_data_t tb;
	mach_timebase_info(&tb);
	_holdUntil = mach_absolute_time() + kFirstFrameHoldNanos * tb.denom / tb.numer;
	dispatch_resume(_link);
}

/* Called with _lock held, after damage was added. */
- (void)wakeLink
{
	if (_sleeping) {
		_sleeping = NO;
		dispatch_resume(_link);
	}
}

- (void)damageGlobalRect:(SLSRect)r
{
	pthread_mutex_lock(&_lock);
	double x0 = floor(r.x - _originX), y0 = floor(r.y - _originY);
	double x1 = ceil(r.x + r.width - _originX), y1 = ceil(r.y + r.height - _originY);
	if (x0 < 0) x0 = 0;
	if (y0 < 0) y0 = 0;
	if (x1 > _width) x1 = _width;
	if (y1 > _height) y1 = _height;
	if (x1 > x0 && y1 > y0) {
		if (!pixman_region32_not_empty(&_damage))
			_damageSince = mach_absolute_time();
		pixman_region32_union_rect(&_damage, &_damage, (int)x0, (int)y0,
		    (unsigned)(x1 - x0), (unsigned)(y1 - y0));
		[self wakeLink];
	}
	pthread_mutex_unlock(&_lock);
}

- (void)damageAll
{
	pthread_mutex_lock(&_lock);
	if (!pixman_region32_not_empty(&_damage))
		_damageSince = mach_absolute_time();
	pixman_region32_union_rect(&_damage, &_damage, 0, 0, _width, _height);
	[self wakeLink];
	pthread_mutex_unlock(&_lock);
}

- (void)addStream:(id)stream
{
	dispatch_async(_render, ^{
		if (self->_streams == nil)
			self->_streams = [NSMutableArray array];
		[self->_streams addObject:stream];
		/* Its first frame: everything it shows. */
		[self damageAll];
	});
}

- (id)removeStreamWithID:(uint32_t)streamID
{
	__block WSDisplayStream *found = nil;

	dispatch_sync(_render, ^{
		for (WSDisplayStream *s in self->_streams)
			if (s.streamID == streamID)
				found = s;
		if (found != nil) {
			[found stop];
			[self->_streams removeObject:found];
		}
	});
	return found;
}

- (void)removeStreamsOfOwner:(id)owner
{
	dispatch_async(_render, ^{
		for (WSDisplayStream *s in [self->_streams copy])
			if (s.owner == owner || s.owner == nil) {
				[s stop];
				[self->_streams removeObject:s];
			}
	});
}

/* Render queue: the frame to the streams that take it with or without
 * the cursor; what one cannot take yet is drawn again at the next tick. */
- (void)offerFrame:(pixman_region32_t *)damage cursor:(BOOL)cursor
    again:(pixman_region32_t *)again
{
	for (WSDisplayStream *s in _streams) {
		if (s.showsCursor != cursor)
			continue;
		pixman_region32_t pending;
		pixman_region32_init(&pending);
		if (![s offerFrame:[_backend frameImage] damage:damage pending:&pending])
			pixman_region32_union(again, again, &pending);
		pixman_region32_fini(&pending);
	}
}

- (void)displayChanged
{
	dispatch_async(_render, ^{
		[self setUpBuffers];
	});
}

/* The display link: a frame when there is damage; asleep after a few
 * ticks with none (a frame on its way keeps it awake). */
- (void)tick
{
	pthread_mutex_lock(&_lock);
	/* Live surfaces (an app drawing into a captured display) show again
	 * at every frame, as a scanout would. */
	if (pixman_region32_not_empty(&_live))
		pixman_region32_union(&_damage, &_damage, &_live);
	BOOL damaged = pixman_region32_not_empty(&_damage);
	BOOL work = damaged && !_pending;
	if (work)
		_pending = YES;
	BOOL idle = !damaged && !_pending;
	_idle = idle ? _idle + 1 : 0;
	if (idle && _idle >= kIdleTicks && !_sleeping) {
		_sleeping = YES;
		_idle = 0;
		dispatch_suspend(_link);
	}
	pthread_mutex_unlock(&_lock);
	if (idle) {
		pthread_mutex_lock(&statsLock);
		stats.idleTicks++;
		pthread_mutex_unlock(&statsLock);
	}
	if (!work)
		return;
	/* The windows and the damage are taken together, on the IPC queue. */
	dispatch_async(WSIPCQueue, ^{
		NSArray<WSFrameItem *> *items = WSWindowSnapshot();
		/* Until windows cover the display (the login window's, the
		 * desktop's), the boot screen stays: a first frame of black
		 * between the kernel's logo and them was a blink. */
		if (!self->_shown) {
			pthread_mutex_lock(&self->_lock);
			BOOL hold = mach_absolute_time() < self->_holdUntil &&
			    !coversDisplay(items, self->_originX, self->_originY, self->_width,
			    self->_height);
			if (hold)
				self->_pending = NO;
			pthread_mutex_unlock(&self->_lock);
			if (hold)
				return;
			self->_shown = YES;
		}
		SLSPoint cursor;
		WSCursorShape *shape = nil;
		BOOL cursorVisible = WSCursorSnapshot(&cursor, &shape);
		BOOL fading = NO;
		NSData *colors = WSDisplayColorTable(self->_display, &fading);
		pixman_region32_t *damage = malloc(sizeof(*damage));

		pixman_region32_init(damage);
		pthread_mutex_lock(&self->_lock);
		pixman_region32_copy(damage, &self->_damage);
		pixman_region32_clear(&self->_damage);
		uint64_t damageSince = self->_damageSince;
		self->_damageSince = 0;
		double ox = self->_originX, oy = self->_originY;
		pthread_mutex_unlock(&self->_lock);
		/* A fade going on: the next frame, the whole display again. */
		if (fading)
			[self damageAll];
		/* The inputs this frame answers (the pointer's moves). */
		pthread_mutex_lock(&statsLock);
		uint64_t input = pendingInput;
		pendingInput = 0;
		pthread_mutex_unlock(&statsLock);
		dispatch_async(self->_render, ^{
			[self composite:items damage:damage cursor:cursor shape:shape
			    visible:cursorVisible colors:colors originX:ox originY:oy];
			[self measureDamageSince:damageSince input:input];
			pixman_region32_fini(damage);
			free(damage);
			pthread_mutex_lock(&self->_lock);
			self->_pending = NO;
			pthread_mutex_unlock(&self->_lock);
		});
	});
}

- (void)composite:(NSArray<WSFrameItem *> *)items damage:(pixman_region32_t *)damage
    cursor:(SLSPoint)cursor shape:(WSCursorShape *)shape visible:(BOOL)cursorVisible
    colors:(NSData *)colors originX:(double)ox originY:(double)oy
{
	uint64_t start = mach_absolute_time();
	int nboxes = 0;
	pixman_box32_t *boxes;

	/* The frame may be smaller than the damage after a mode change. */
	pixman_region32_intersect_rect(damage, damage, 0, 0, _backend.frameWidth, _backend.frameHeight);
	boxes = pixman_region32_rectangles(damage, &nboxes);
	if (nboxes == 0)
		return;
	[_backend beginFrame:damage];

	pixman_region32_clear(&_live);
	for (WSFrameItem *item in items) {
		int x = (int)floor(item.frame.x - ox), y = (int)floor(item.frame.y - oy);

		if (item.solid) {
			[_backend fillBlackX:x y:y width:(int)ceil(item.frame.width)
			    height:(int)ceil(item.frame.height)];
			continue;
		}
		WSSurface *surface = item.surface;
		if (surface == nil || !surface.committed || item.alpha <= 0)
			continue;
		/* A sheet opening or closing: its picture and its shadow scaled
		 * about its centre, faded; its layers wait until it is shown. */
		if (item.scale != 1) {
			int w = (int)lround(surface.width * item.scale);
			int h = (int)lround(surface.height * item.scale);
			int sx = x + ((int)surface.width - w) / 2, sy = y + ((int)surface.height - h) / 2;
			if (w <= 0 || h <= 0)
				continue;
			if (item.shadow)
				[_backend drawShadowX:sx y:sy width:w height:h alpha:item.alpha];
			[_backend drawSurface:surface x:sx y:sy width:w height:h flipped:NO
			    clip:(SLSIntRect){ sx, sy, w, h } alpha:item.alpha];
			continue;
		}
		/* The shadow first, black through its mask, faded with the
		 * window's alpha. */
		if (item.shadow)
			[_backend drawShadowX:x y:y width:(int)ceil(item.frame.width)
			    height:(int)ceil(item.frame.height) alpha:item.alpha];
		if ([surface live])
			pixman_region32_union_rect(&_live, &_live, x, y, surface.width,
			    surface.height);
		/* Its layers under its content, which shows over them where it
		 * is clear (an app's tree of surfaces: Firefox's tiles); in a
		 * rounded window, only inside its rounded shape (its corners
		 * are clear, and the layers showed square through them). */
		pixman_region32_t shape;
		BOOL cut = item.rounded && item.underLayers.count > 0;
		if (cut)
			roundedShape(&shape, x, y, (int)ceil(item.frame.width), (int)ceil(item.frame.height));
		for (WSUnderLayer *under in item.underLayers) {
			SLSIntRect c = under.clip;
			if (!cut) {
				drawUnderLayer(_backend, under, x, y,
				    (SLSIntRect){ x + c.x, y + c.y, c.width, c.height }, item.alpha);
				continue;
			}
			pixman_region32_t part;
			pixman_region32_init_rect(&part, x + c.x, y + c.y, (unsigned)c.width, (unsigned)c.height);
			pixman_region32_intersect(&part, &part, &shape);
			int nparts = 0;
			pixman_box32_t *pb = pixman_region32_rectangles(&part, &nparts);
			for (int k = 0; k < nparts; k++)
				drawUnderLayer(_backend, under, x, y,
				    (SLSIntRect){ pb[k].x1, pb[k].y1, pb[k].x2 - pb[k].x1, pb[k].y2 - pb[k].y1 },
				    item.alpha);
			pixman_region32_fini(&part);
		}
		if (cut)
			pixman_region32_fini(&shape);
		[_backend drawSurface:surface x:x y:y alpha:item.alpha];
		/* Its layer over it (a CAMetalLayer's drawable); each present
		 * damages it, so it is not drawn again at every frame. */
		WSSurface *layer = item.layerSurface;
		if (layer != nil)
			[_backend drawSurface:layer x:x + item.layerRect.x y:y + item.layerRect.y
			    alpha:item.alpha];
		/* Under a sheet: dimmed, all of it (its title bar and toolbar
		 * too), inside its rounded shape. */
		if (item.dimColor != 0) {
			int w = (int)ceil(item.frame.width), h = (int)ceil(item.frame.height);
			pixman_region32_t dim;
			if (item.rounded)
				roundedShape(&dim, x, y, w, h);
			else
				pixman_region32_init_rect(&dim, x, y, (unsigned)w, (unsigned)h);
			int ndim = 0;
			pixman_box32_t *db = pixman_region32_rectangles(&dim, &ndim);
			for (int k = 0; k < ndim; k++)
				[_backend fillColor:item.dimColor x:db[k].x1 y:db[k].y1
				    width:db[k].x2 - db[k].x1 height:db[k].y2 - db[k].y1];
			pixman_region32_fini(&dim);
		}
	}
	[_backend endWindows];

	/* Streams without the cursor take the frame now. */
	pixman_region32_t again;
	pixman_region32_init(&again);
	if (_streams.count > 0)
		[self offerFrame:damage cursor:NO again:&again];

	/*
	 * The cursor: the front app's own, at its hot spot, or the arrow. The
	 * frame keeps no cursor between frames (streams may not want it): it
	 * is drawn whole, presented where the frame changed, and taken away.
	 */
	pixman_image_t *cursorSource = NULL;
	int cx = 0, cy = 0, cw = 0, ch = 0;
	if (cursorVisible && shape != nil) {
		cursorSource = pixman_image_create_bits(PIXMAN_a8r8g8b8, shape.width,
		    shape.height, (uint32_t *)shape.pixels.bytes, shape.width * 4);
		cx = (int)floor(cursor.x - shape.hotX - ox);
		cy = (int)floor(cursor.y - shape.hotY - oy);
		cw = shape.width;
		ch = shape.height;
	} else if (cursorVisible) {
		cursorSource = pixman_image_ref(cursorImage());
		cx = (int)floor(cursor.x - arrowHotX - ox);
		cy = (int)floor(cursor.y - arrowHotY - oy);
		cw = arrowWidth;
		ch = arrowHeight;
	}
	if (cursorSource != NULL) {
		[_backend drawCursor:cursorSource x:cx y:cy width:cw height:ch];
		pixman_image_unref(cursorSource);
	}

	/* Present: the damaged area, through the display's colour table
	 * (transfer table and fade) when it has one. */
	uint64_t composed = mach_absolute_time();
	uint64_t area = [_backend present:damage colors:colors];
	/* Devices that show only what they are told: each box, or with many
	 * the box around them all. */
	if (nboxes > 8) {
		pixman_box32_t *all = pixman_region32_extents(damage);
		[_display flushX:all->x1 y:all->y1 width:all->x2 - all->x1 height:all->y2 - all->y1];
	} else
		for (int i = 0; i < nboxes; i++)
			[_display flushX:boxes[i].x1 y:boxes[i].y1 width:boxes[i].x2 - boxes[i].x1
			    height:boxes[i].y2 - boxes[i].y1];

	/* Layers set since the last frame are on the screen now (a flip
	 * returns once the display took the frame): their apps pace by it. */
	for (WSFrameItem *item in items)
		if (item.layerFresh && item.layerNotify != MACH_PORT_NULL) {
			SLSLayerShown m;
			memset(&m, 0, sizeof(m));
			m.header.msgh_bits = MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND, 0);
			m.header.msgh_size = sizeof(m);
			m.header.msgh_remote_port = item.layerNotify;
			m.header.msgh_id = kSLSLayerShownMessageID;
			m.window = item.windowID;
			m.surface = [(WSIOSurfaceBacking *)item.layerSurface surfaceID];
			m.time = mach_absolute_time();
			mach_msg(&m.header, MACH_SEND_MSG | MACH_SEND_TIMEOUT, sizeof(m), 0,
			    MACH_PORT_NULL, 0, MACH_PORT_NULL);
		}

	/* Streams with the cursor; then the frame without it again. What a
	 * stream could not take yet is drawn again at the next tick. */
	if (_streams.count > 0)
		[self offerFrame:damage cursor:YES again:&again];
	[_backend removeCursor];
	if (pixman_region32_not_empty(&again)) {
		pthread_mutex_lock(&_lock);
		pixman_region32_union(&_damage, &_damage, &again);
		[self wakeLink];
		pthread_mutex_unlock(&_lock);
	}
	pixman_region32_fini(&again);

	uint64_t us = micros(mach_absolute_time() - start);
	pthread_mutex_lock(&statsLock);
	addSample(&frameSamples, us);
	addSample(&composeSamples, micros(composed - start));
	stats.frames++;
	stats.damagedPixels += area;
	stats.lastDamagedPixels = area;
	stats.lastFrameMicros = us;
	stats.totalFrameMicros += us;
	pthread_mutex_unlock(&statsLock);
}

/* Render queue, after a frame is presented: how long its damage and its
 * input waited for the screen. */
- (void)measureDamageSince:(uint64_t)since input:(uint64_t)input
{
	uint64_t now = mach_absolute_time();

	pthread_mutex_lock(&statsLock);
	if (since != 0 && since <= now) {
		uint64_t us = micros(now - since);
		addSample(&damageSamples, us);
		if (_periodMicros != 0 && us > 2 * _periodMicros)
			stats.lateFrames++;
	}
	/* IOHIDSystem's time, if it is a time of this boot's clock. */
	if (input != 0 && input <= now && micros(now - input) < 1000000)
		addSample(&inputSamples, micros(now - input));
	pthread_mutex_unlock(&statsLock);
}

@end

void
WSStatsNoteInput(uint64_t when)
{
	if (when == 0)
		when = mach_absolute_time();
	pthread_mutex_lock(&statsLock);
	if (pendingInput == 0)
		pendingInput = when;
	pthread_mutex_unlock(&statsLock);
}

void
WSStatsCountCommit(void)
{
	pthread_mutex_lock(&statsLock);
	stats.commits++;
	pthread_mutex_unlock(&statsLock);
}

void
WSStatsCountEvent(void)
{
	pthread_mutex_lock(&statsLock);
	stats.events++;
	pthread_mutex_unlock(&statsLock);
}
