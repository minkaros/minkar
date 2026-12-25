#import <OpenGL/gl.h>
#import <OpenGL/CGLPrivate.h>
#import <QuartzCore/CARenderer.h>
#import <QuartzCore/CALayer.h>
#import <QuartzCore/CAAnimation.h>
#import <QuartzCore/CAMediaTimingFunction.h>
#import <QuartzCore/CAKeyframeAnimation.h>
#include <math.h>

@interface CAKeyframeAnimation (MinkarPath)
-(BOOL)_pathPoint:(CGPoint *)point angle:(CGFloat *)angle atProgress:(double)progress;
@end

#import <QuartzCore/CASpringAnimation.h>
#import <CoreVideo/CoreVideo.h>
#import <OpenGL/OpenGL.h>
#import <Onyx2D/O2Surface.h>

@interface CALayer(private)
-(void)_setContext:(CALayerContext *)context;
-(void)_setTextureId:(NSNumber *)value;
-(NSNumber *)_textureId;
@end

@implementation CARenderer

-(CGRect)bounds {
   return _bounds;
}

-(void)setBounds:(CGRect)value {
   _bounds=value;
}

@synthesize layer=_rootLayer;

-initWithCGLContext:(void *)cglContext options:(NSDictionary *)options {
   _cglContext=cglContext;
   _bounds=CGRectZero;
   _rootLayer=nil;
   return self;
}

+(CARenderer *)rendererWithCGLContext:(void *)cglContext options:(NSDictionary *)options {
   return [[[self alloc] initWithCGLContext:cglContext options:options] autorelease];
}

static void startAnimationsInLayer(CALayer *layer,CFTimeInterval currentTime){
   NSArray *keys=[layer animationKeys];
   
   for(NSString *key in keys){
    CAAnimation *check=[layer animationForKey:key];
    
    if([check beginTime]==0.0)
     [check setBeginTime:currentTime];
    if(currentTime>[check beginTime]+[check duration]){
     [layer removeAnimationForKey:key];
    }
    
   }
   
   for(CALayer *child in layer.sublayers)
    startAnimationsInLayer(child,currentTime);
}

-(void)beginFrameAtTime:(CFTimeInterval)currentTime timeStamp:(CVTimeStamp *)timeStamp {
   startAnimationsInLayer(_rootLayer,currentTime);
}

static inline float cubed(float value){
   return value*value*value;
}

static inline float squared(float value){
   return value*value;
}

static float applyMediaTimingFunction(CAMediaTimingFunction *function,float t){
   float result;
   float cp1[2];
   float cp2[2];
   
   [function getControlPointAtIndex:1 values:cp1];
   [function getControlPointAtIndex:2 values:cp2];
   
   double x=cubed(1.0-t)*0.0+3*squared(1-t)*t*cp1[0]+3*(1-t)*squared(t)*cp2[0]+cubed(t)*1.0;
   double y=cubed(1.0-t)*0.0+3*squared(1-t)*t*cp1[1]+3*(1-t)*squared(t)*cp2[1]+cubed(t)*1.0;
   
// this is wrong
   return y;
}

static float mediaTimingScale(CAAnimation *animation,CFTimeInterval currentTime){
   CFTimeInterval begin=[animation beginTime];
   CFTimeInterval duration=[animation duration];
   CFTimeInterval delta=currentTime-begin;
   double         zeroToOne=delta/duration;
   CAMediaTimingFunction *function=[animation timingFunction];

   /* Minkar: a spring's progress is its own, in seconds. */
   if([animation isKindOfClass:[CASpringAnimation class]])
    return [(CASpringAnimation *)animation _progressAtTime:delta];
   
   if(function==nil)
    function=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionDefault];

   return applyMediaTimingFunction(function,zeroToOne);
}

/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   Minkar: the two values of a keyframe animation to interpolate between at
   a time, and how far between them (linear between key times, through the
   segment's timing function when it has one). */
static BOOL keyframeSegment(CAKeyframeAnimation *animation,CFTimeInterval currentTime,id *from,id *to,double *t){
   NSArray   *values=[animation values];
   NSArray   *keyTimes=[animation keyTimes];
   NSArray   *functions=[animation timingFunctions];
   NSUInteger count=[values count],i;
   CFTimeInterval duration=[animation duration];
   double     now;

   if(count==0)
    return NO;
   now=duration>0?(currentTime-[animation beginTime])/duration:1;
   if([animation timingFunction]!=nil)
    now=applyMediaTimingFunction([animation timingFunction],now);
   if(now<0) now=0;
   if(now>1) now=1;
   if(count==1){
    *from=*to=[values objectAtIndex:0];
    *t=0;
    return YES;
   }
   for(i=0;i<count-1;i++){
    double end=[keyTimes count]==count?[[keyTimes objectAtIndex:i+1] doubleValue]:(double)(i+1)/(count-1);
    if(now<=end || i==count-2){
     double start=[keyTimes count]==count?[[keyTimes objectAtIndex:i] doubleValue]:(double)i/(count-1);
     double local=end>start?(now-start)/(end-start):1;
     if(local<0) local=0;
     if(local>1) local=1;
     if(i<[functions count])
      local=applyMediaTimingFunction([functions objectAtIndex:i],local);
     *from=[values objectAtIndex:i];
     *to=[values objectAtIndex:i+1];
     *t=local;
     return YES;
    }
   }
   return NO;
}

static float interpolateFloatInLayerKey(CALayer *layer,NSString *key,CFTimeInterval currentTime){
   CAAnimation *animation=[layer animationForKey:key];
   
   if(animation==nil)
    return [[layer valueForKey:key] floatValue];

   if([animation isKindOfClass:[CAKeyframeAnimation class]]){
    id fromValue,toValue;
    double t;
    if(!keyframeSegment((CAKeyframeAnimation *)animation,currentTime,&fromValue,&toValue,&t))
     return [[layer valueForKey:key] floatValue];
    return [fromValue floatValue]+([toValue floatValue]-[fromValue floatValue])*t;
   }
   
   if([animation isKindOfClass:[CABasicAnimation class]]){
    CABasicAnimation *basic=(CABasicAnimation *)animation;
    
    id fromValue=[basic fromValue];
    id toValue=[basic toValue];
    
    if(toValue==nil)
     toValue=[layer valueForKey:key];
    
    float fromFloat=[fromValue floatValue];
    float toFloat=[toValue floatValue];
        
    float        resultFloat;
    double timingScale=mediaTimingScale(animation,currentTime);
    
    resultFloat=fromFloat+(toFloat-fromFloat)*timingScale;
        
    return resultFloat;
   }
   
   return 0;
}

/* Minkar: a keyframe animation's progress at a time, through its timing
   function, from 0 to 1. */
static double keyframeProgress(CAKeyframeAnimation *animation,CFTimeInterval currentTime){
   CFTimeInterval duration=[animation duration];
   double         now=duration>0?(currentTime-[animation beginTime])/duration:1;

   if([animation timingFunction]!=nil)
    now=applyMediaTimingFunction([animation timingFunction],now);
   return MIN(1,MAX(0,now));
}

/* Minkar: where a keyframe animation's path puts the layer, and, with a
   rotation mode, the angle it turns to; NO when the key's animation has no
   path. */
static BOOL pathPointInLayerKey(CALayer *layer,NSString *key,CFTimeInterval currentTime,CGPoint *point,CGFloat *angle){
   CAAnimation *animation=[layer animationForKey:key];

   if(![animation isKindOfClass:[CAKeyframeAnimation class]] || [(CAKeyframeAnimation *)animation path]==NULL)
    return NO;
   return [(CAKeyframeAnimation *)animation _pathPoint:point angle:angle atProgress:keyframeProgress((CAKeyframeAnimation *)animation,currentTime)];
}

static CGPoint interpolatePointInLayerKey(CALayer *layer,NSString *key,CFTimeInterval currentTime){
   CAAnimation *animation=[layer animationForKey:key];
   CGPoint      onPath;
   
   if(animation==nil)
    return [[layer valueForKey:key] pointValue];

   if(pathPointInLayerKey(layer,key,currentTime,&onPath,NULL))
    return onPath;

   if([animation isKindOfClass:[CAKeyframeAnimation class]]){
    id fromValue,toValue;
    double t;
    if(!keyframeSegment((CAKeyframeAnimation *)animation,currentTime,&fromValue,&toValue,&t))
     return [[layer valueForKey:key] pointValue];
    CGPoint a=[fromValue pointValue],b=[toValue pointValue];
    return CGPointMake(a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t);
   }
   
   if([animation isKindOfClass:[CABasicAnimation class]]){
    CABasicAnimation *basic=(CABasicAnimation *)animation;
    
    id fromValue=[basic fromValue];
    id toValue=[basic toValue];
    
    if(toValue==nil)
     toValue=[layer valueForKey:key];
    
    CGPoint fromPoint=[fromValue pointValue];
    CGPoint toPoint=[toValue pointValue];
        
    CGPoint        resultPoint;
    double timingScale=mediaTimingScale(animation,currentTime);
    
    resultPoint.x=fromPoint.x+(toPoint.x-fromPoint.x)*timingScale;
    resultPoint.y=fromPoint.y+(toPoint.y-fromPoint.y)*timingScale;
        
    return resultPoint;
   }
   
   return CGPointMake(0,0);
}

static CGRect interpolateRectInLayerKey(CALayer *layer,NSString *key,CFTimeInterval currentTime){
   CAAnimation *animation=[layer animationForKey:key];

   if(animation==nil){
    return [[layer valueForKey:key] rectValue];
   }

   if([animation isKindOfClass:[CAKeyframeAnimation class]]){
    id fromValue,toValue;
    double t;
    if(!keyframeSegment((CAKeyframeAnimation *)animation,currentTime,&fromValue,&toValue,&t))
     return [[layer valueForKey:key] rectValue];
    CGRect a=[fromValue rectValue],b=[toValue rectValue];
    return CGRectMake(a.origin.x+(b.origin.x-a.origin.x)*t,a.origin.y+(b.origin.y-a.origin.y)*t,
                      a.size.width+(b.size.width-a.size.width)*t,a.size.height+(b.size.height-a.size.height)*t);
   }
   
   if([animation isKindOfClass:[CABasicAnimation class]]){
    CABasicAnimation *basic=(CABasicAnimation *)animation;
    
    id fromValue=[basic fromValue];
    id toValue=[basic toValue];
    
    if(toValue==nil)
     toValue=[layer valueForKey:key];
    
    CGRect fromRect=[fromValue rectValue];
    CGRect toRect=[toValue rectValue];
    
    double timingScale=mediaTimingScale(animation,currentTime);
    
    CGRect        resultRect;
    
    resultRect.origin.x=fromRect.origin.x+(toRect.origin.x-fromRect.origin.x)*timingScale;
    resultRect.origin.y=fromRect.origin.y+(toRect.origin.y-fromRect.origin.y)*timingScale;
    resultRect.size.width=fromRect.size.width+(toRect.size.width-fromRect.size.width)*timingScale;
    resultRect.size.height=fromRect.size.height+(toRect.size.height-fromRect.size.height)*timingScale;
        
    return resultRect;
   }
   
   return CGRectMake(0,0,0,0);
}

static GLint interpolationFromName(NSString *name){
   if(name==kCAFilterLinear)
    return GL_LINEAR;
   else if(name==kCAFilterNearest)
    return GL_NEAREST;
   else if([name isEqualToString:kCAFilterLinear])
    return GL_LINEAR;
   else if([name isEqualToString:kCAFilterNearest])
    return GL_NEAREST;
   else
    return GL_LINEAR;   
}

void CATexImage2DCGImage(CGImageRef image){
    size_t            imageWidth=CGImageGetWidth(image);
    size_t            imageHeight=CGImageGetHeight(image);
    CGBitmapInfo      bitmapInfo=CGImageGetBitmapInfo(image);
   
    CGDataProviderRef provider=CGImageGetDataProvider(image);
    CFDataRef         data=CGDataProviderCopyData(provider);
    const uint8_t    *pixelBytes=CFDataGetBytePtr(data);
   
   
    GLenum glFormat=GL_BGRA_EXT;
    GLenum glType=GL_UNSIGNED_BYTE;
   
    CGImageAlphaInfo alphaInfo=bitmapInfo&kCGBitmapAlphaInfoMask;
    CGBitmapInfo     byteOrder=bitmapInfo&kCGBitmapByteOrderMask;
   
    switch(alphaInfo){
   
        case kCGImageAlphaNone:
            break;

        case kCGImageAlphaPremultipliedLast:
            if(byteOrder==kO2BitmapByteOrder32Big){
                glFormat=GL_RGBA;
                glType=GL_UNSIGNED_BYTE;
            }
            break;

        case kCGImageAlphaPremultipliedFirst: // ARGB
            if(byteOrder==kCGBitmapByteOrder32Little){
                glFormat=GL_BGRA_EXT;
                glType=GL_UNSIGNED_BYTE;
            }
            break;

        case kCGImageAlphaLast:
            break;

        case kCGImageAlphaFirst:
            break;

        case kCGImageAlphaNoneSkipLast:
            break;

        case kCGImageAlphaNoneSkipFirst:
            break;

        case kCGImageAlphaOnly:
            break;
    }

    glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA,imageWidth,imageHeight,0,glFormat,glType,pixelBytes);
}


-(void)_renderLayer:(CALayer *)layer z:(float)z currentTime:(CFTimeInterval)currentTime {
   NSNumber *textureId=[layer _textureId];
   GLuint    texture=[textureId unsignedIntValue];
   GLboolean loadPixelData=GL_FALSE;
   
   if(texture==0)
    loadPixelData=GL_TRUE;
   else {
   
    if(glIsTexture(texture)==GL_FALSE){
     loadPixelData=GL_TRUE;
    }
    glBindTexture(GL_TEXTURE_2D,texture);
    
   }

    if(loadPixelData){
        CGImageRef image=layer.contents;
    
        CATexImage2DCGImage(image);

        GLint minFilter=interpolationFromName(layer.minificationFilter);
        GLint magFilter=interpolationFromName(layer.magnificationFilter);
   
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,minFilter);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,magFilter);

        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_REPEAT);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_REPEAT);
   }
   
   CGPoint anchorPoint=interpolatePointInLayerKey(layer,@"anchorPoint",currentTime);
   CGPoint position=interpolatePointInLayerKey(layer,@"position",currentTime);
   CGRect  bounds=interpolateRectInLayerKey(layer,@"bounds",currentTime);
   float   opacity=interpolateFloatInLayerKey(layer,@"opacity",currentTime);
   
   GLfloat textureVertices[4*2];
   GLfloat vertices[4*3];
   
   textureVertices[0]=0;
   textureVertices[1]=1;
   textureVertices[2]=1;
   textureVertices[3]=1;
   textureVertices[4]=0;
   textureVertices[5]=0;
   textureVertices[6]=1;
   textureVertices[7]=0;

   vertices[0]=0;
   vertices[1]=0;
   vertices[2]=z;
   
   vertices[3]=bounds.size.width;
   vertices[4]=0;
   vertices[5]=z;
   
   vertices[6]=0;
   vertices[7]=bounds.size.height;
   vertices[8]=z;

   vertices[9]=bounds.size.width;
   vertices[10]=bounds.size.height;
   vertices[11]=z;
   

   glPushMatrix();
 //  glTranslatef(width/2,height/2,0);
   glTexCoordPointer(2, GL_FLOAT, 0, textureVertices);
   glVertexPointer(3, GL_FLOAT, 0, vertices);
   
   
   /* Minkar: a layer moving along a path with a rotation mode turns to the
      path's direction, around its anchor point. */
   CGPoint onPath;
   CGFloat heading=0;

   CAAnimation *positionAnimation=[layer animationForKey:@"position"];

   if([positionAnimation isKindOfClass:[CAKeyframeAnimation class]] &&
      [[(CAKeyframeAnimation *)positionAnimation rotationMode] length]>0 &&
      pathPointInLayerKey(layer,@"position",currentTime,&onPath,&heading)){
    glTranslatef(position.x,position.y,0);
    glRotatef(heading*180/M_PI,0,0,1);
    glTranslatef(-(bounds.size.width*anchorPoint.x),-(bounds.size.height*anchorPoint.y),0);
   }
   else
    glTranslatef(position.x-(bounds.size.width*anchorPoint.x),position.y-(bounds.size.height*anchorPoint.y),0);
  // glTranslatef(position.x,position.y,0);
  // glScalef(bounds.size.width,bounds.size.height,1);
   
 //  glRotatef(1,0,0,1);
   glColor4f(opacity,opacity,opacity,opacity);

   glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);

   /* Minkar: a flipped layer's sublayers are placed from its top down. */
   if([layer isGeometryFlipped]){
    glTranslatef(0,bounds.size.height,0);
    glScalef(1,-1,1);
   }
   for(CALayer *child in layer.sublayers)
    [self _renderLayer:child z:z+1 currentTime:currentTime];

   glPopMatrix();
}

/* Every frame draws the whole tree, so the area a frame updates is the
   renderer's bounds, whatever rectangles are added. */
-(CGRect)updateBounds {
   return _bounds;
}

-(void)addUpdateRect:(CGRect)rect {
}

-(void)render {
   //glMatrixMode(GL_MODELVIEW);                                           
   glLoadIdentity();

   glClearColor(0, 0, 0, 0);
   glClear(GL_COLOR_BUFFER_BIT|GL_DEPTH_BUFFER_BIT);

   glEnable(GL_DEPTH_TEST);
   glDepthFunc(GL_LEQUAL);					

   //glEnable( GL_TEXTURE_2D );
   //glEnableClientState(GL_VERTEX_ARRAY);
   //glEnableClientState(GL_TEXTURE_COORD_ARRAY);

   glEnable (GL_BLEND);
   glBlendFunc(GL_ONE,GL_ONE_MINUS_SRC_ALPHA);
   
   glAlphaFunc ( GL_GREATER, 0 ) ;
   //glEnable ( GL_ALPHA_TEST ) ;
  
   [self _renderLayer:_rootLayer z:0 currentTime:CACurrentMediaTime()];

   glFlush();
}

-(void)endFrame {
}

@end
