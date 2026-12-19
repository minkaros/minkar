/*
 * Copyright (c) 2026 The Minkar Project
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * CAContext and CALayerHost: one process shows a layer tree another
 * process draws. The interface follows Chromium's
 * ui/base/cocoa/remote_layer_api.h (BSD-3-Clause), which declares the
 * classes for its GPU process (CAContext) and its browser (CALayerHost).
 *
 * Minkar: a context's ID is the ID of a small "directory" IOSurface. The
 * context draws its layer tree (renderInContext:, on the CPU) into one of
 * two content surfaces whenever the tree changes, then writes that
 * surface's ID, its size in pixels and its scale into the directory,
 * under a sequence number. A CALayerHost looks the directory up by the
 * ID (IOSurfaceLookup, across the processes of a session), and on the
 * main run loop shows the newest content surface as its contents.
 * Fences: drawing is done when the tree changes, so there is nothing to
 * wait for; a fence port is MACH_PORT_NULL, and a commit handler runs
 * once the next drawing is published.
 */

#import <QuartzCore/CALayer.h>
#import <QuartzCore/CATransaction.h>
#import <Foundation/Foundation.h>
#import <IOSurface/IOSurfaceRef.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dispatch/dispatch.h>
#import <mach/mach.h>
#include <stdatomic.h>
#include <math.h>
#include <pthread.h>

typedef uint32_t CAContextID;

@interface CAContext : NSObject {
   CAContextID  _contextId;
   IOSurfaceRef _directory;
   IOSurfaceRef _buffers[2];
   int          _current;
   CALayer     *_layer;
   NSMutableArray *_commitHandlers;
   atomic_int   _drawPending;
}
+(id)contextWithCGSConnection:(CAContextID)connection options:(NSDictionary *)options;
+(id)remoteContextWithOptions:(NSDictionary *)options;
+(id)localContext;
-(CAContextID)contextId;
-(CALayer *)layer;
-(void)setLayer:(CALayer *)layer;
-(mach_port_t)createFencePort;
-(void)setFencePort:(mach_port_t)port;
-(void)setFencePort:(mach_port_t)port commitHandler:(void (^)(void))block;
-(void)invalidate;
@end

@interface CALayerHost : CALayer {
   CAContextID  _hostedId;
   IOSurfaceRef _directory;
   uint32_t     _sequence;
   IOSurfaceRef _shown[2];
}
-(CAContextID)contextId;
-(void)setContextId:(CAContextID)value;
@end

@interface CALayer (CAContextPrivate)
-(void)_minkarSetHostView:(id)view;
-(void)setContentsChanged;
-(CGRect)_contentsFrameForSize:(CGSize)size;
@end

/* The directory, at the start of its surface's memory. The sequence is
   odd while the context writes the rest. */
#define kDirectoryMagic 0x43416378u /* 'CAcx' */

typedef struct {
   uint32_t         magic;
   _Atomic uint32_t sequence;
   uint32_t         surfaceID;
   uint32_t         width;
   uint32_t         height;
   float            scale;
} CAContextDirectory;

static IOSurfaceRef createSurface(size_t width,size_t height) {
   int         w=(int)width,h=(int)height,bpe=4;
   OSType      format='BGRA';
   CFNumberRef values[4]={
    CFNumberCreate(NULL,kCFNumberIntType,&w),
    CFNumberCreate(NULL,kCFNumberIntType,&h),
    CFNumberCreate(NULL,kCFNumberIntType,&bpe),
    CFNumberCreate(NULL,kCFNumberSInt32Type,&format),
   };
   const void *keys[4]={kIOSurfaceWidth,kIOSurfaceHeight,kIOSurfaceBytesPerElement,kIOSurfacePixelFormat};
   CFDictionaryRef properties=CFDictionaryCreate(NULL,keys,(const void **)values,4,
    &kCFTypeDictionaryKeyCallBacks,&kCFTypeDictionaryValueCallBacks);
   IOSurfaceRef surface=IOSurfaceCreate(properties);

   CFRelease(properties);
   for(int i=0;i<4;i++)
    CFRelease(values[i]);
   return surface;
}

static CAContextDirectory *directoryOf(IOSurfaceRef surface) {
   if(surface==NULL || IOSurfaceGetAllocSize(surface)<sizeof(CAContextDirectory))
    return NULL;
   return (CAContextDirectory *)IOSurfaceGetBaseAddress(surface);
}

@implementation CAContext

+(id)contextWithCGSConnection:(CAContextID)connection options:(NSDictionary *)options {
   (void)connection;
   (void)options;
   return [[[self alloc] init] autorelease];
}

+(id)remoteContextWithOptions:(NSDictionary *)options {
   return [self contextWithCGSConnection:0 options:options];
}

+(id)localContext {
   return [self contextWithCGSConnection:0 options:nil];
}

-init {
   if((self=[super init])==nil)
    return nil;
   /* 8 BGRA pixels hold the directory. */
   _directory=createSurface(8,1);
   CAContextDirectory *d=directoryOf(_directory);
   if(d!=NULL){
    memset(d,0,sizeof(*d));
    d->magic=kDirectoryMagic;
    _contextId=IOSurfaceGetID(_directory);
   }
   _commitHandlers=[NSMutableArray new];
   return self;
}

-(void)dealloc {
   [self invalidate];
   [_commitHandlers release];
   [super dealloc];
}

-(void)invalidate {
   CAContextDirectory *d=directoryOf(_directory);

   [_layer _minkarSetHostView:nil];
   [_layer release];
   _layer=nil;
   if(d!=NULL){
    atomic_fetch_add_explicit(&d->sequence,1,memory_order_acq_rel);
    d->surfaceID=0;
    d->width=d->height=0;
    atomic_fetch_add_explicit(&d->sequence,1,memory_order_release);
   }
   for(int i=0;i<2;i++){
    if(_buffers[i]!=NULL)
     CFRelease(_buffers[i]);
    _buffers[i]=NULL;
   }
   if(_directory!=NULL)
    CFRelease(_directory);
   _directory=NULL;
   _contextId=0;
}

-(CAContextID)contextId {
   return _contextId;
}

-(CALayer *)layer {
   return [[_layer retain] autorelease];
}

-(void)setLayer:(CALayer *)layer {
   if(layer==_layer)
    return;
   [_layer _minkarSetHostView:nil];
   [layer retain];
   [_layer release];
   _layer=layer;
   /* Told of every change in the tree, as a hosting view is. */
   [_layer _minkarSetHostView:self];
   [self _minkarLayerTreeDidChange];
}

-(mach_port_t)createFencePort {
   return MACH_PORT_NULL;
}

-(void)setFencePort:(mach_port_t)port {
   (void)port;
}

-(void)setFencePort:(mach_port_t)port commitHandler:(void (^)(void))block {
   (void)port;
   if(block==nil)
    return;
   @synchronized(self){
    [_commitHandlers addObject:[[block copy] autorelease]];
   }
   [self _minkarLayerTreeDidChange];
}

/* The tree changed (on any thread): drawn once on the main thread, however
   many changes come before. */
-(void)_minkarLayerTreeDidChange {
   if(atomic_exchange(&_drawPending,1))
    return;
   [self performSelectorOnMainThread:@selector(_minkarDraw) withObject:nil waitUntilDone:NO
     modes:[NSArray arrayWithObject:NSRunLoopCommonModes]];
}

-(void)_minkarDraw {
   CAContextDirectory *d=directoryOf(_directory);
   CALayer            *layer=[[_layer retain] autorelease];
   NSArray            *handlers;
   uint32_t            surfaceID=0;
   size_t              width=0,height=0;
   CGFloat             scale=1;

   atomic_store(&_drawPending,0);
   @synchronized(self){
    handlers=[[_commitHandlers copy] autorelease];
    [_commitHandlers removeAllObjects];
   }
   if(d!=NULL && layer!=nil){
    CGRect bounds=[layer bounds];

    scale=[layer contentsScale];
    if(!(scale>0))
     scale=1;
    width=(size_t)ceil(bounds.size.width*scale);
    height=(size_t)ceil(bounds.size.height*scale);
    if(width>0 && height>0 && width<=16384 && height<=16384){
     int          next=1-_current;
     IOSurfaceRef surface=_buffers[next];

     if(surface==NULL || IOSurfaceGetWidth(surface)!=width || IOSurfaceGetHeight(surface)!=height){
      if(surface!=NULL)
       CFRelease(surface);
      surface=_buffers[next]=createSurface(width,height);
     }
     if(surface!=NULL && IOSurfaceLock(surface,0,NULL)==KERN_SUCCESS){
      void *base=IOSurfaceGetBaseAddress(surface);
      size_t rowBytes=IOSurfaceGetBytesPerRow(surface);
      CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
      CGContextRef context=base!=NULL?CGBitmapContextCreate(base,width,height,8,rowBytes,space,
       kCGImageAlphaPremultipliedFirst|kCGBitmapByteOrder32Little):NULL;

      CGColorSpaceRelease(space);
      if(context!=NULL){
       CGContextClearRect(context,CGRectMake(0,0,width,height));
       CGContextScaleCTM(context,scale,scale);
       CGContextTranslateCTM(context,-bounds.origin.x,-bounds.origin.y);
       [layer renderInContext:context];
       CGContextRelease(context);
       surfaceID=IOSurfaceGetID(surface);
       _current=next;
      }
      IOSurfaceUnlock(surface,0,NULL);
     }
    }
   }
   if(d!=NULL){
    atomic_fetch_add_explicit(&d->sequence,1,memory_order_acq_rel);
    d->surfaceID=surfaceID;
    d->width=(uint32_t)(surfaceID?width:0);
    d->height=(uint32_t)(surfaceID?height:0);
    d->scale=(float)scale;
    atomic_fetch_add_explicit(&d->sequence,1,memory_order_release);
   }
   for(void (^block)(void) in handlers)
    block();
}

@end

/* Live hosts, looked at by one timer on the main run loop. */
static NSHashTable    *liveHosts;
static NSLock         *liveHostsLock;
static CFRunLoopTimerRef hostTimer;

static void hostTimerFired(CFRunLoopTimerRef timer,void *info);

static void addLiveHost(CALayerHost *host) {
   static dispatch_once_t once;
   dispatch_once(&once,^{
    liveHosts=[[NSHashTable weakObjectsHashTable] retain];
    liveHostsLock=[NSLock new];
   });
   [liveHostsLock lock];
   [liveHosts addObject:host];
   if(hostTimer==NULL){
    hostTimer=CFRunLoopTimerCreate(NULL,CFAbsoluteTimeGetCurrent(),1.0/60,0,0,hostTimerFired,NULL);
    CFRunLoopAddTimer(CFRunLoopGetMain(),hostTimer,kCFRunLoopCommonModes);
   }
   [liveHostsLock unlock];
}

static void removeLiveHost(CALayerHost *host) {
   if(liveHostsLock==nil)
    return;
   [liveHostsLock lock];
   [liveHosts removeObject:host];
   [liveHostsLock unlock];
}

@implementation CALayerHost

-(void)dealloc {
   removeLiveHost(self);
   for(int i=0;i<2;i++)
    if(_shown[i]!=NULL)
     CFRelease(_shown[i]);
   if(_directory!=NULL)
    CFRelease(_directory);
   [super dealloc];
}

-(CAContextID)contextId {
   return _hostedId;
}

-(void)setContextId:(CAContextID)value {
   IOSurfaceRef directory=value!=0?IOSurfaceLookup(value):NULL;

   if(directory!=NULL && directoryOf(directory)!=NULL && directoryOf(directory)->magic!=kDirectoryMagic){
    CFRelease(directory);
    directory=NULL;
   }
   @synchronized(self){
    if(_directory!=NULL)
     CFRelease(_directory);
    _directory=directory;
    _hostedId=value;
    _sequence=0;
   }
   [self setContents:nil];
   if(directory!=NULL){
    addLiveHost(self);
    if(pthread_main_np())
     [self _minkarRefresh];
   }
   else
    removeLiveHost(self);
}

/* The newest drawing, if the context published another. */
-(void)_minkarRefresh {
   CAContextDirectory *d;
   uint32_t            sequence,surfaceID,width,height;
   float               scale;
   IOSurfaceRef        surface=NULL;

   @synchronized(self){
    d=directoryOf(_directory);
    if(d==NULL)
     return;
    sequence=atomic_load_explicit(&d->sequence,memory_order_acquire);
    if((sequence&1) || sequence==_sequence)
     return;
    surfaceID=d->surfaceID;
    width=d->width;
    height=d->height;
    scale=d->scale;
    if(atomic_load_explicit(&d->sequence,memory_order_acquire)!=sequence)
     return;
    _sequence=sequence;
    if(surfaceID!=0){
     for(int i=0;i<2;i++)
      if(_shown[i]!=NULL && IOSurfaceGetID(_shown[i])==surfaceID)
       surface=_shown[i];
     if(surface==NULL){
      surface=IOSurfaceLookup(surfaceID);
      if(surface!=NULL){
       if(_shown[1]!=NULL)
        CFRelease(_shown[1]);
       _shown[1]=_shown[0];
       _shown[0]=surface;
      }
     }
     if(surface!=NULL && (IOSurfaceGetWidth(surface)!=width || IOSurfaceGetHeight(surface)!=height))
      surface=NULL;
    }
    [[(id)surface retain] autorelease];
   }
   if(scale>0)
    [self setContentsScale:scale];
   if(surface!=NULL && [self contents]==(id)surface)
    [self setContentsChanged];
   else
    [self setContents:(id)surface];
}

/* Shown at its own size from the host's origin, as the hosted tree's
   root is placed, whatever the host's bounds. */
-(CGRect)_contentsFrameForSize:(CGSize)size {
   CGRect bounds=[self bounds];

   return CGRectMake(bounds.origin.x,bounds.origin.y,size.width,size.height);
}

@end

static void hostTimerFired(CFRunLoopTimerRef timer,void *info) {
   NSArray *hosts;

   (void)timer;
   (void)info;
   [liveHostsLock lock];
   hosts=[[liveHosts allObjects] retain];
   [liveHostsLock unlock];
   /* Weak entries: a host being freed is not listed; the array keeps
      the listed ones alive meanwhile. */
   for(CALayerHost *host in hosts)
    [host _minkarRefresh];
   [hosts release];
}
