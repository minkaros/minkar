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
-(BOOL)_minkarHeadingForKey:(NSString *)key angle:(CGFloat *)angle;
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

/* Minkar: an animation's begin time is set when it is added, and it is
   removed when its active time is over, both in its layer's time
   (CALayer.m); a frame draws each layer's presentation. */
-(void)beginFrameAtTime:(CFTimeInterval)currentTime timeStamp:(CVTimeStamp *)timeStamp {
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
   
   CALayer *presentation=[layer presentationLayer];
   CGPoint anchorPoint=[presentation anchorPoint];
   CGPoint position=[presentation position];
   CGRect  bounds=[presentation bounds];
   float   opacity=[presentation opacity];
   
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
   CGFloat heading=0;

   if([layer _minkarHeadingForKey:@"position" angle:&heading]){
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
