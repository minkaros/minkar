/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Minkar: timing and the values of animations (CAAnimationEvaluation.h
 * says where the rules come from).
 */

#import "CAAnimationEvaluation.h"
#import <QuartzCore/CALayer.h>
#import <QuartzCore/CAAnimation.h>
#import <QuartzCore/CABasicAnimation.h>
#import <QuartzCore/CAKeyframeAnimation.h>
#import <QuartzCore/CASpringAnimation.h>
#import <QuartzCore/CAAnimationGroup.h>
#import <QuartzCore/CAMediaTimingFunction.h>
#import <QuartzCore/CATransform3D.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <math.h>
#include <string.h>

@interface CAKeyframeAnimation (MinkarPath)
-(BOOL)_pathPoint:(CGPoint *)point angle:(CGFloat *)angle atProgress:(double)progress;
@end

/* ---- time ------------------------------------------------------------- */

void CATimingValuesOf(id<CAMediaTiming> object,CATimingValues *v) {
   NSString *fill=[object fillMode];

   v->beginTime=[object beginTime];
   v->timeOffset=[object timeOffset];
   v->duration=[object duration];
   v->repeatDuration=[object repeatDuration];
   v->speed=[object speed];
   v->repeatCount=[object repeatCount];
   v->autoreverses=[object autoreverses];
   v->fillsBackwards=[fill isEqualToString:kCAFillModeBackwards] || [fill isEqualToString:kCAFillModeBoth];
   v->fillsForwards=[fill isEqualToString:kCAFillModeForwards] || [fill isEqualToString:kCAFillModeBoth];
}

CFTimeInterval CATimingLocalTime(const CATimingValues *v,CFTimeInterval parentTime) {
   return (parentTime-v->beginTime)*v->speed+v->timeOffset;
}

BOOL CATimingParentTime(const CATimingValues *v,CFTimeInterval localTime,CFTimeInterval *parentTime) {
   if(v->speed==0)
    return NO;
   *parentTime=(localTime-v->timeOffset)/v->speed+v->beginTime;
   return YES;
}

CFTimeInterval CATimingActiveDuration(const CATimingValues *v,CFTimeInterval basicDuration) {
   CFTimeInterval pass=basicDuration*(v->autoreverses?2:1);

   if(v->repeatDuration>0)
    return v->repeatDuration;
   if(v->repeatCount>0)
    return isinf(v->repeatCount)?INFINITY:pass*v->repeatCount;
   return pass;
}

BOOL CATimingSimpleTime(const CATimingValues *v,CFTimeInterval basicDuration,CFTimeInterval parentTime,
                        CFTimeInterval *simpleTime,double *iteration) {
   CFTimeInterval t=CATimingLocalTime(v,parentTime),active,pass,within;
   double         n;
   BOOL           atEnd=NO;

   *iteration=0;
   if(isnan(t))
    return NO;
   if(!(basicDuration>0)){
    *simpleTime=t;
    return YES;
   }
   active=CATimingActiveDuration(v,basicDuration);
   if(t<0){
    if(!v->fillsBackwards)
     return NO;
    t=0;
   }
   if(t>=active){
    if(!v->fillsForwards)
     return NO;
    t=active;
    atEnd=YES;
   }
   pass=basicDuration*(v->autoreverses?2:1);
   n=floor(t/pass);
   within=t-n*pass;
   /* At the very end the last pass is over, not a new one begun. */
   if(atEnd && t>0 && within<=0){
    n-=1;
    within=pass;
   }
   if(v->autoreverses && within>basicDuration)
    within=pass-within;
   *simpleTime=MIN(basicDuration,MAX(0,within));
   *iteration=n;
   return YES;
}

CFTimeInterval CAAnimationBasicDuration(CAAnimation *animation) {
   CFTimeInterval duration=[animation duration];

   return (duration>0)?duration:0.25;
}

/* The cubic Bezier from (0,0) through the two control points to (1,1):
   its x is solved for the curve's parameter (Newton's method, bisection
   when that does not converge), and its y there is the result. */
double CAMediaTimingFunctionValueAt(CAMediaTimingFunction *function,double x) {
   float  p1[2],p2[2];
   double s,lo=0,hi=1;
   int    i;

   if(function==nil)
    return x;
   if(x<=0)
    return 0;
   if(x>=1)
    return 1;
   [function getControlPointAtIndex:1 values:p1];
   [function getControlPointAtIndex:2 values:p2];
#define BEZ(a,b,u) (3*(1-(u))*(1-(u))*(u)*(a)+3*(1-(u))*(u)*(u)*(b)+(u)*(u)*(u))
#define DBEZ(a,b,u) (3*(1-(u))*(1-(u))*(a)+6*(1-(u))*(u)*((b)-(a))+3*(u)*(u)*(1-(b)))
   s=x;
   for(i=0;i<8;i++){
    double err=BEZ(p1[0],p2[0],s)-x,slope=DBEZ(p1[0],p2[0],s);

    if(fabs(err)<1e-7)
     return BEZ(p1[1],p2[1],s);
    if(fabs(slope)<1e-6)
     break;
    s-=err/slope;
    if(s<0 || s>1)
     break;
   }
   for(i=0;i<60;i++){
    s=(lo+hi)/2;
    if(BEZ(p1[0],p2[0],s)<x)
     lo=s;
    else
     hi=s;
   }
   return BEZ(p1[1],p2[1],(lo+hi)/2);
#undef BEZ
#undef DBEZ
}

/* ---- values ------------------------------------------------------------
   A value is taken apart into numbers to interpolate: an NSNumber is one,
   an NSValue of a structure of doubles (CGPoint, CGSize, CGRect,
   CATransform3D...) is its fields, a CGColorRef is its components. Any
   other object cannot be interpolated: the first value shows until half
   way, the second after (Minkar's choice). */

enum { VALUE_NONE, VALUE_NUMBER, VALUE_STRUCT, VALUE_COLOR, VALUE_OBJECT };

#define MAX_FIELDS 16

typedef struct {
   int             kind;
   int             count;
   double          v[MAX_FIELDS];
   const char     *type;     /* VALUE_STRUCT: the encoding (of a live NSValue) */
   CGColorSpaceRef space;    /* VALUE_COLOR: not retained (the color's) */
   id              object;
} Value;

/* How many doubles a structure's encoding holds, or -1 when it holds
   anything else. */
static int doublesInEncoding(const char *type) {
   int count=0;

   if(type==NULL || *type!='{')
    return -1;
   for(;*type!='\0';type++){
    if(*type=='{'){
     while(*type!='\0' && *type!='=' && *type!='}')
      type++;
     if(*type=='\0')
      return -1;
     if(*type=='}')
      continue;
    }
    else if(*type=='}')
     continue;
    else if(*type=='d')
     count++;
    else
     return -1;
   }
   return count;
}

static BOOL isColor(id object) {
   if(object==nil || [object isKindOfClass:[NSValue class]] || [object isKindOfClass:[NSString class]] ||
      [object isKindOfClass:[NSArray class]] || [object isKindOfClass:[NSDictionary class]])
    return NO;
   return CFGetTypeID((CFTypeRef)object)==CGColorGetTypeID();
}

static Value valueOf(id object) {
   Value value;

   memset(&value,0,sizeof(value));
   value.object=object;
   if(object==nil)
    value.kind=VALUE_NONE;
   else if([object isKindOfClass:[NSNumber class]]){
    value.kind=VALUE_NUMBER;
    value.count=1;
    value.v[0]=[object doubleValue];
   }
   else if([object isKindOfClass:[NSValue class]]){
    const char *type=[object objCType];
    int         count=doublesInEncoding(type);
    NSUInteger  size=0;

    if(count>0 && count<=MAX_FIELDS){
     NSGetSizeAndAlignment(type,&size,NULL);
     if(size==count*sizeof(double)){
      value.kind=VALUE_STRUCT;
      value.count=count;
      value.type=type;
      [object getValue:value.v];
      return value;
     }
    }
    value.kind=VALUE_OBJECT;
   }
   else if(isColor(object)){
    CGColorRef color=(CGColorRef)object;
    size_t     count=CGColorGetNumberOfComponents(color);
    const CGFloat *components=CGColorGetComponents(color);

    if(count>0 && count<=MAX_FIELDS && components!=NULL){
     value.kind=VALUE_COLOR;
     value.count=(int)count;
     value.space=CGColorGetColorSpace(color);
     for(size_t i=0;i<count;i++)
      value.v[i]=components[i];
    }
    else
     value.kind=VALUE_OBJECT;
   }
   else
    value.kind=VALUE_OBJECT;
   return value;
}

static id objectOf(const Value *value) {
   switch(value->kind){
    case VALUE_NUMBER:
     return [NSNumber numberWithDouble:value->v[0]];
    case VALUE_STRUCT:
     return [NSValue valueWithBytes:value->v objCType:value->type];
    case VALUE_COLOR: {
     CGFloat    components[MAX_FIELDS];
     CGColorRef color;

     for(int i=0;i<value->count;i++)
      components[i]=value->v[i];
     color=CGColorCreate(value->space,components);
     return (color!=NULL)?[(id)color autorelease]:value->object;
    }
    default:
     return value->object;
   }
}

static BOOL sameShape(const Value *a,const Value *b) {
   if(a->kind!=b->kind || a->count!=b->count)
    return NO;
   if(a->kind==VALUE_STRUCT)
    return strcmp(a->type,b->type)==0;
   return a->kind==VALUE_NUMBER || a->kind==VALUE_COLOR;
}

static BOOL isTransform(const Value *a) {
   return a->kind==VALUE_STRUCT && strcmp(a->type,@encode(CATransform3D))==0;
}

static Value interpolate(const Value *a,const Value *b,double t) {
   Value result;

   if(a->kind==VALUE_NONE)
    return *b;
   if(b->kind==VALUE_NONE || !sameShape(a,b))
    return (t<0.5)?*a:*b;
   result=*a;
   for(int i=0;i<a->count;i++)
    result.v[i]=a->v[i]+(b->v[i]-a->v[i])*t;
   return result;
}

/* a plus b (a transform: b, then a); NO when they do not add up. */
static BOOL addValues(const Value *a,const Value *b,Value *sum) {
   if(!sameShape(a,b))
    return NO;
   *sum=*a;
   if(isTransform(a)){
    CATransform3D x,y,r;

    memcpy(&x,a->v,sizeof(x));
    memcpy(&y,b->v,sizeof(y));
    r=CATransform3DConcat(y,x);
    memcpy(sum->v,&r,sizeof(r));
    return YES;
   }
   for(int i=0;i<a->count;i++)
    sum->v[i]=a->v[i]+b->v[i];
   return YES;
}

/* A transform's inverse (Gauss-Jordan with partial pivoting); NO when it
   has none. */
static BOOL invertTransform(CATransform3D t,CATransform3D *inverse) {
   double a[4][8];
   const CGFloat *m=&t.m11;

   for(int i=0;i<4;i++)
    for(int j=0;j<8;j++)
     a[i][j]=(j<4)?m[i*4+j]:((j-4)==i);
   for(int c=0;c<4;c++){
    int pivot=c;

    for(int r=c+1;r<4;r++)
     if(fabs(a[r][c])>fabs(a[pivot][c]))
      pivot=r;
    if(fabs(a[pivot][c])<1e-12)
     return NO;
    if(pivot!=c)
     for(int j=0;j<8;j++){
      double x=a[c][j];
      a[c][j]=a[pivot][j];
      a[pivot][j]=x;
     }
    {
     double d=a[c][c];
     for(int j=0;j<8;j++)
      a[c][j]/=d;
    }
    for(int r=0;r<4;r++)
     if(r!=c){
      double f=a[r][c];
      for(int j=0;j<8;j++)
       a[r][j]-=f*a[c][j];
     }
   }
   {
    CGFloat *o=&inverse->m11;
    for(int i=0;i<4;i++)
     for(int j=0;j<4;j++)
      o[i*4+j]=a[i][j+4];
   }
   return YES;
}

/* a less b, field by field (a transform: a undone by b's inverse). */
static BOOL subtractValues(const Value *a,const Value *b,Value *difference) {
   if(!sameShape(a,b))
    return NO;
   *difference=*a;
   if(isTransform(a)){
    CATransform3D x,y,yi,r;

    memcpy(&x,a->v,sizeof(x));
    memcpy(&y,b->v,sizeof(y));
    if(!invertTransform(y,&yi))
     return NO;
    r=CATransform3DConcat(yi,x);
    memcpy(difference->v,&r,sizeof(r));
    return YES;
   }
   for(int i=0;i<a->count;i++)
    difference->v[i]=a->v[i]-b->v[i];
   return YES;
}

/* value plus times (b less a): a cumulative animation's later passes. */
static void accumulate(Value *value,const Value *a,const Value *b,double times) {
   Value step;

   if(times<=0 || !subtractValues(b,a,&step) || !sameShape(value,&step))
    return;
   if(isTransform(value)){
    Value sum;
    for(int n=0;n<(int)times && n<1000;n++)
     if(addValues(value,&step,&sum))
      *value=sum;
    return;
   }
   for(int i=0;i<value->count;i++)
    value->v[i]+=step.v[i]*times;
}

/* ---- key paths ---------------------------------------------------------
   A layer property is read and written through its getter and setter (the
   instance variables are the layer's own); a key path's further parts are
   fields of a structure (a point's x and y, a size's width and height, a
   rectangle's origin and size) or, for a transform, the Core Animation
   Programming Guide's key-value coding extensions: rotation.x, rotation.y,
   rotation.z (rotation alone is z), scale.x, scale.y, scale.z (scale alone
   all three), translation.x, translation.y, translation.z (translation
   alone an NSSize of x and y). */

static const char *skipQualifiers(const char *type) {
   while(*type!='\0' && strchr("rnNoORV",*type)!=NULL)
    type++;
   return type;
}

static SEL getterFor(id object,NSString *key) {
   SEL selector=NSSelectorFromString(key);

   if([object respondsToSelector:selector])
    return selector;
   if([key length]>0){
    NSString *is=[@"is" stringByAppendingString:[[[key substringToIndex:1] uppercaseString] stringByAppendingString:[key substringFromIndex:1]]];

    selector=NSSelectorFromString(is);
    if([object respondsToSelector:selector])
     return selector;
   }
   return NULL;
}

static id readKey(id object,NSString *key) {
   SEL                getter=getterFor(object,key);
   NSMethodSignature *signature;
   NSInvocation      *invocation;
   const char        *type;
   NSUInteger         size=0;

   if(getter==NULL){
    @try {
     return [object valueForKey:key];
    }
    @catch(NSException *exception){
     return nil;
    }
   }
   signature=[object methodSignatureForSelector:getter];
   if(signature==nil || [signature numberOfArguments]!=2)
    return nil;
   type=skipQualifiers([signature methodReturnType]);
   NSGetSizeAndAlignment(type,&size,NULL);
   if(size==0 || size>sizeof(double)*MAX_FIELDS)
    return nil;
   invocation=[NSInvocation invocationWithMethodSignature:signature];
   [invocation setSelector:getter];
   [invocation invokeWithTarget:object];
   {
    double buffer[MAX_FIELDS];

    memset(buffer,0,sizeof(buffer));
    [invocation getReturnValue:buffer];
    switch(*type){
     case '@': return *(id *)buffer;
     case '^': return (strncmp(type,"^{CG",4)==0)?*(id *)buffer:nil;
     case 'c': return [NSNumber numberWithChar:*(char *)buffer];
     case 'B': return [NSNumber numberWithBool:*(bool *)buffer];
     case 'C': return [NSNumber numberWithUnsignedChar:*(unsigned char *)buffer];
     case 's': return [NSNumber numberWithShort:*(short *)buffer];
     case 'S': return [NSNumber numberWithUnsignedShort:*(unsigned short *)buffer];
     case 'i': return [NSNumber numberWithInt:*(int *)buffer];
     case 'I': return [NSNumber numberWithUnsignedInt:*(unsigned int *)buffer];
     case 'l': return [NSNumber numberWithLong:*(long *)buffer];
     case 'L': return [NSNumber numberWithUnsignedLong:*(unsigned long *)buffer];
     case 'q': return [NSNumber numberWithLongLong:*(long long *)buffer];
     case 'Q': return [NSNumber numberWithUnsignedLongLong:*(unsigned long long *)buffer];
     case 'f': return [NSNumber numberWithFloat:*(float *)buffer];
     case 'd': return [NSNumber numberWithDouble:*(double *)buffer];
     case '{': return [NSValue valueWithBytes:buffer objCType:type];
     default:  return nil;
    }
   }
}

static void writeKey(id object,NSString *key,id value) {
   NSString          *name;
   SEL                setter;
   NSMethodSignature *signature;
   NSInvocation      *invocation;
   const char        *type;
   NSUInteger         size=0;
   double             buffer[MAX_FIELDS];

   if([key length]==0)
    return;
   name=[NSString stringWithFormat:@"set%@%@:",[[key substringToIndex:1] uppercaseString],[key substringFromIndex:1]];
   setter=NSSelectorFromString(name);
   if(![object respondsToSelector:setter]){
    @try {
     [object setValue:value forKey:key];
    }
    @catch(NSException *exception){
    }
    return;
   }
   signature=[object methodSignatureForSelector:setter];
   if(signature==nil || [signature numberOfArguments]!=3)
    return;
   type=skipQualifiers([signature getArgumentTypeAtIndex:2]);
   NSGetSizeAndAlignment(type,&size,NULL);
   if(size==0 || size>sizeof(buffer))
    return;
   memset(buffer,0,sizeof(buffer));
   switch(*type){
    case '@': *(id *)buffer=value; break;
    case '^':
     if(strncmp(type,"^{CG",4)!=0)
      return;
     *(id *)buffer=value;
     break;
    case 'c': case 'B':
     if(![value respondsToSelector:@selector(doubleValue)]) return;
     if(*type=='B') *(bool *)buffer=([value doubleValue]>=0.5);
     else *(char *)buffer=([value doubleValue]>=0.5);
     break;
    case 'C': *(unsigned char *)buffer=(unsigned char)lround([value doubleValue]); break;
    case 's': *(short *)buffer=(short)lround([value doubleValue]); break;
    case 'S': *(unsigned short *)buffer=(unsigned short)lround([value doubleValue]); break;
    case 'i': *(int *)buffer=(int)lround([value doubleValue]); break;
    case 'I': *(unsigned int *)buffer=(unsigned int)lround([value doubleValue]); break;
    case 'l': case 'q': *(long long *)buffer=llround([value doubleValue]); break;
    case 'L': case 'Q': *(unsigned long long *)buffer=(unsigned long long)llround([value doubleValue]); break;
    case 'f': *(float *)buffer=[value floatValue]; break;
    case 'd': *(double *)buffer=[value doubleValue]; break;
    case '{': {
     NSUInteger valueSize=0;

     if(![value isKindOfClass:[NSValue class]])
      return;
     NSGetSizeAndAlignment([value objCType],&valueSize,NULL);
     if(valueSize!=size)
      return;
     [value getValue:buffer];
     break;
    }
    default:
     return;
   }
   invocation=[NSInvocation invocationWithMethodSignature:signature];
   [invocation setSelector:setter];
   [invocation setArgument:buffer atIndex:2];
   [invocation invokeWithTarget:object];
}

/* Where a field is in a structure of doubles: its first double and how
   many it takes, and the encoding of what it is. */
static BOOL fieldOf(const char *type,NSString *field,int *first,int *count,const char **fieldType) {
   if(strcmp(type,@encode(CGPoint))==0){
    if([field isEqualToString:@"x"]){ *first=0; *count=1; *fieldType=@encode(double); return YES; }
    if([field isEqualToString:@"y"]){ *first=1; *count=1; *fieldType=@encode(double); return YES; }
   }
   else if(strcmp(type,@encode(CGSize))==0){
    if([field isEqualToString:@"width"]){ *first=0; *count=1; *fieldType=@encode(double); return YES; }
    if([field isEqualToString:@"height"]){ *first=1; *count=1; *fieldType=@encode(double); return YES; }
   }
   else if(strcmp(type,@encode(CGRect))==0){
    if([field isEqualToString:@"origin"]){ *first=0; *count=2; *fieldType=@encode(CGPoint); return YES; }
    if([field isEqualToString:@"size"]){ *first=2; *count=2; *fieldType=@encode(CGSize); return YES; }
   }
   return NO;
}

/* A transform taken apart: translation, scale and rotation about x, y and
   z (scale, then the rotations about x, y and z, then the translation).
   The rotations are found exactly when the transform turns about one axis
   only. */
typedef struct {
   double tx,ty,tz,sx,sy,sz,rx,ry,rz;
} TransformParts;

static TransformParts partsOf(CATransform3D m) {
   TransformParts p;

   p.tx=m.m41; p.ty=m.m42; p.tz=m.m43;
   p.sx=sqrt(m.m11*m.m11+m.m12*m.m12+m.m13*m.m13);
   p.sy=sqrt(m.m21*m.m21+m.m22*m.m22+m.m23*m.m23);
   p.sz=sqrt(m.m31*m.m31+m.m32*m.m32+m.m33*m.m33);
   {
    double r11=p.sx>0?m.m11/p.sx:1,r12=p.sx>0?m.m12/p.sx:0,r13=p.sx>0?m.m13/p.sx:0;
    double r23=p.sy>0?m.m23/p.sy:0,r33=p.sz>0?m.m33/p.sz:1;

    p.ry=asin(MAX(-1,MIN(1,-r13)));
    p.rx=atan2(r23,r33);
    p.rz=atan2(r12,r11);
   }
   return p;
}

static CATransform3D transformOf(TransformParts p) {
   CATransform3D t=CATransform3DMakeScale(p.sx,p.sy,p.sz);

   if(p.rx!=0) t=CATransform3DConcat(t,CATransform3DMakeRotation(p.rx,1,0,0));
   if(p.ry!=0) t=CATransform3DConcat(t,CATransform3DMakeRotation(p.ry,0,1,0));
   if(p.rz!=0) t=CATransform3DConcat(t,CATransform3DMakeRotation(p.rz,0,0,1));
   return CATransform3DConcat(t,CATransform3DMakeTranslation(p.tx,p.ty,p.tz));
}

/* A transform extension's value, or nil when the path is not one. */
static id transformPart(CATransform3D m,NSArray *parts) {
   TransformParts p=partsOf(m);
   NSString      *what=[parts objectAtIndex:0],*axis=([parts count]>1)?[parts objectAtIndex:1]:nil;

   if([parts count]>2)
    return nil;
   if([what isEqualToString:@"rotation"]){
    if(axis==nil || [axis isEqualToString:@"z"]) return [NSNumber numberWithDouble:p.rz];
    if([axis isEqualToString:@"x"]) return [NSNumber numberWithDouble:p.rx];
    if([axis isEqualToString:@"y"]) return [NSNumber numberWithDouble:p.ry];
   }
   else if([what isEqualToString:@"scale"]){
    if(axis==nil) return [NSNumber numberWithDouble:(p.sx+p.sy+p.sz)/3];
    if([axis isEqualToString:@"x"]) return [NSNumber numberWithDouble:p.sx];
    if([axis isEqualToString:@"y"]) return [NSNumber numberWithDouble:p.sy];
    if([axis isEqualToString:@"z"]) return [NSNumber numberWithDouble:p.sz];
   }
   else if([what isEqualToString:@"translation"]){
    if(axis==nil) return [NSValue valueWithBytes:&(CGSize){p.tx,p.ty} objCType:@encode(CGSize)];
    if([axis isEqualToString:@"x"]) return [NSNumber numberWithDouble:p.tx];
    if([axis isEqualToString:@"y"]) return [NSNumber numberWithDouble:p.ty];
    if([axis isEqualToString:@"z"]) return [NSNumber numberWithDouble:p.tz];
   }
   return nil;
}

static BOOL setTransformPart(CATransform3D *m,NSArray *parts,id value) {
   TransformParts p=partsOf(*m);
   NSString      *what=[parts objectAtIndex:0],*axis=([parts count]>1)?[parts objectAtIndex:1]:nil;
   double         d=[value respondsToSelector:@selector(doubleValue)]?[value doubleValue]:0;

   if([parts count]>2)
    return NO;
   if([what isEqualToString:@"rotation"]){
    if(axis==nil || [axis isEqualToString:@"z"]) p.rz=d;
    else if([axis isEqualToString:@"x"]) p.rx=d;
    else if([axis isEqualToString:@"y"]) p.ry=d;
    else return NO;
   }
   else if([what isEqualToString:@"scale"]){
    if(axis==nil) p.sx=p.sy=p.sz=d;
    else if([axis isEqualToString:@"x"]) p.sx=d;
    else if([axis isEqualToString:@"y"]) p.sy=d;
    else if([axis isEqualToString:@"z"]) p.sz=d;
    else return NO;
   }
   else if([what isEqualToString:@"translation"]){
    if(axis==nil){
     CGSize size={0,0};

     if(![value isKindOfClass:[NSValue class]] || strcmp([value objCType],@encode(CGSize))!=0)
      return NO;
     [value getValue:&size];
     p.tx=size.width;
     p.ty=size.height;
    }
    else if([axis isEqualToString:@"x"]) p.tx=d;
    else if([axis isEqualToString:@"y"]) p.ty=d;
    else if([axis isEqualToString:@"z"]) p.tz=d;
    else return NO;
   }
   else
    return NO;
   *m=transformOf(p);
   return YES;
}

/* The value of the fields a path names inside a structure value. */
static id fieldValue(id whole,NSArray *parts) {
   NSValue    *value=whole;
   const char *type;
   double      v[MAX_FIELDS];

   if(![value isKindOfClass:[NSValue class]] || [value isKindOfClass:[NSNumber class]])
    return nil;
   type=[value objCType];
   if(strcmp(type,@encode(CATransform3D))==0){
    CATransform3D m;

    [value getValue:&m];
    return transformPart(m,parts);
   }
   if(doublesInEncoding(type)<=0 || doublesInEncoding(type)>MAX_FIELDS)
    return nil;
   [value getValue:v];
   {
    int first=0,count=doublesInEncoding(type);
    const char *fieldType=type;

    for(NSString *field in parts){
     int at,n;
     const char *inner;

     if(!fieldOf(fieldType,field,&at,&n,&inner))
      return nil;
     first+=at;
     count=n;
     fieldType=inner;
    }
    if(count==1)
     return [NSNumber numberWithDouble:v[first]];
    return [NSValue valueWithBytes:v+first objCType:fieldType];
   }
}

static id withField(id whole,NSArray *parts,id part) {
   NSValue    *value=whole;
   const char *type;
   double      v[MAX_FIELDS];

   if(![value isKindOfClass:[NSValue class]] || [value isKindOfClass:[NSNumber class]])
    return nil;
   type=[value objCType];
   if(strcmp(type,@encode(CATransform3D))==0){
    CATransform3D m;

    [value getValue:&m];
    if(!setTransformPart(&m,parts,part))
     return nil;
    return [NSValue valueWithBytes:&m objCType:@encode(CATransform3D)];
   }
   if(doublesInEncoding(type)<=0 || doublesInEncoding(type)>MAX_FIELDS)
    return nil;
   [value getValue:v];
   {
    int first=0,count=doublesInEncoding(type);
    const char *fieldType=type;

    for(NSString *field in parts){
     int at,n;
     const char *inner;

     if(!fieldOf(fieldType,field,&at,&n,&inner))
      return nil;
     first+=at;
     count=n;
     fieldType=inner;
    }
    if(count==1){
     if(![part respondsToSelector:@selector(doubleValue)])
      return nil;
     v[first]=[part doubleValue];
    }
    else {
     NSUInteger size=0;

     if(![part isKindOfClass:[NSValue class]] || strcmp([part objCType],fieldType)!=0)
      return nil;
     NSGetSizeAndAlignment(fieldType,&size,NULL);
     if(size!=count*sizeof(double))
      return nil;
     [part getValue:v+first];
    }
    return [NSValue valueWithBytes:v objCType:type];
   }
}

id CALayerValueForKeyPath(CALayer *layer,NSString *keyPath) {
   NSArray *parts=[keyPath componentsSeparatedByString:@"."];
   id       whole;

   if([parts count]==0)
    return nil;
   whole=readKey(layer,[parts objectAtIndex:0]);
   if([parts count]==1)
    return whole;
   return fieldValue(whole,[parts subarrayWithRange:NSMakeRange(1,[parts count]-1)]);
}

void CALayerSetValueForKeyPath(CALayer *layer,NSString *keyPath,id value) {
   NSArray  *parts=[keyPath componentsSeparatedByString:@"."];
   NSString *key;

   if([parts count]==0 || value==nil)
    return;
   key=[parts objectAtIndex:0];
   if([parts count]>1){
    value=withField(readKey(layer,key),[parts subarrayWithRange:NSMakeRange(1,[parts count]-1)],value);
    if(value==nil)
     return;
   }
   writeKey(layer,key,value);
}

/* ---- animations -------------------------------------------------------- */

/* The fraction of a pass, through the animation's timing function (nil is
   linear pacing, as the timingFunction page says). */
static double pacedFraction(CAAnimation *animation,CFTimeInterval simple,CFTimeInterval basic) {
   double fraction=(basic>0)?simple/basic:1;

   return CAMediaTimingFunctionValueAt([animation timingFunction],MIN(1,MAX(0,fraction)));
}

/* Where a key frame animation's values put the property at a fraction:
   the two values around it and how far between them (linear between key
   times, spread evenly without them, each piece through its own timing
   function; discrete holds each value until the next key time). */
static BOOL keyframeValue(CAKeyframeAnimation *animation,double now,Value *result,Value *first,Value *last) {
   NSArray   *values=[animation values];
   NSArray   *keyTimes=[animation keyTimes];
   NSArray   *functions=[animation timingFunctions];
   NSUInteger count=[values count],i;
   BOOL       discrete=[[animation calculationMode] isEqualToString:kCAAnimationDiscrete];

   if(count==0)
    return NO;
   *first=valueOf([values objectAtIndex:0]);
   *last=valueOf([values objectAtIndex:count-1]);
   if([keyTimes count]!=count)
    keyTimes=nil;
   now=MIN(1,MAX(0,now));
   if(count==1){
    *result=*first;
    return YES;
   }
   if(discrete){
    NSUInteger index=0;

    if(keyTimes!=nil){
     for(i=0;i<count;i++)
      if([[keyTimes objectAtIndex:i] doubleValue]<=now)
       index=i;
    }
    else
     index=MIN(count-1,(NSUInteger)floor(now*count));
    *result=valueOf([values objectAtIndex:index]);
    return YES;
   }
   for(i=0;i<count-1;i++){
    double end=keyTimes?[[keyTimes objectAtIndex:i+1] doubleValue]:(double)(i+1)/(count-1);

    if(now<=end || i==count-2){
     double start=keyTimes?[[keyTimes objectAtIndex:i] doubleValue]:(double)i/(count-1);
     double local=(end>start)?(now-start)/(end-start):1;
     Value  a,b;

     local=MIN(1,MAX(0,local));
     if(i<[functions count])
      local=CAMediaTimingFunctionValueAt([functions objectAtIndex:i],local);
     a=valueOf([values objectAtIndex:i]);
     b=valueOf([values objectAtIndex:i+1]);
     *result=interpolate(&a,&b,local);
     return YES;
    }
   }
   return NO;
}

static void applyPropertyAnimation(CAPropertyAnimation *animation,CALayer *presentation,CALayer *model,
                                   CFTimeInterval simple,CFTimeInterval basic,double iteration) {
   NSString *keyPath=[animation keyPath];
   Value     current,result,first,last;

   if([keyPath length]==0)
    return;
   current=valueOf(CALayerValueForKeyPath(presentation,keyPath));

   if([animation isKindOfClass:[CAKeyframeAnimation class]]){
    CAKeyframeAnimation *keyframe=(CAKeyframeAnimation *)animation;
    double               now=pacedFraction(animation,simple,basic);
    CGPoint              point;
    CGFloat              angle=0;

    if([keyframe path]!=NULL && [keyframe _pathPoint:&point angle:&angle atProgress:now]){
     result=valueOf([NSValue valueWithBytes:&point objCType:@encode(CGPoint)]);
     first=last=result;
    }
    else if(!keyframeValue(keyframe,now,&result,&first,&last))
     return;
   }
   else if([animation isKindOfClass:[CABasicAnimation class]]){
    CABasicAnimation *b=(CABasicAnimation *)animation;
    Value             from=valueOf([b fromValue]),to=valueOf([b toValue]),by=valueOf([b byValue]);
    Value             sum;
    double            t;

    /* The combinations the fromValue, toValue and byValue pages give. */
    if(from.kind!=VALUE_NONE && to.kind!=VALUE_NONE){
     first=from; last=to;
    }
    else if(from.kind!=VALUE_NONE && by.kind!=VALUE_NONE){
     first=from; last=addValues(&from,&by,&sum)?sum:from;
    }
    else if(by.kind!=VALUE_NONE && to.kind!=VALUE_NONE){
     last=to; first=subtractValues(&to,&by,&sum)?sum:to;
    }
    else if(from.kind!=VALUE_NONE){
     first=from; last=current;
    }
    else if(to.kind!=VALUE_NONE){
     first=current; last=to;
    }
    else if(by.kind!=VALUE_NONE){
     first=current; last=addValues(&current,&by,&sum)?sum:current;
    }
    else
     return;
    if([animation isKindOfClass:[CASpringAnimation class]])
     t=[(CASpringAnimation *)animation _progressAtTime:simple];
    else
     t=pacedFraction(animation,simple,basic);
    result=interpolate(&first,&last,t);
   }
   else
    return;

   if([animation isCumulative])
    accumulate(&result,&first,&last,iteration);
   if([animation isAdditive]){
    Value sum;

    if(addValues(&current,&result,&sum))
     result=sum;
   }
   CALayerSetValueForKeyPath(presentation,keyPath,objectOf(&result));
}

void CAAnimationApplyToPresentation(CAAnimation *animation,CALayer *presentation,CALayer *model,CFTimeInterval layerTime) {
   CATimingValues timing;
   CFTimeInterval basic=CAAnimationBasicDuration(animation),simple;
   double         iteration;

   CATimingValuesOf(animation,&timing);
   if(!CATimingSimpleTime(&timing,basic,layerTime,&simple,&iteration))
    return;
   if([animation isKindOfClass:[CAAnimationGroup class]]){
    /* The group's animations run in its time, cut to its duration. */
    for(CAAnimation *child in [(CAAnimationGroup *)animation animations])
     if([child isKindOfClass:[CAAnimation class]])
      CAAnimationApplyToPresentation(child,presentation,model,simple);
    return;
   }
   if([animation isKindOfClass:[CAPropertyAnimation class]])
    applyPropertyAnimation((CAPropertyAnimation *)animation,presentation,model,simple,basic,iteration);
}

BOOL CAAnimationHeadingAtTime(CAAnimation *animation,CFTimeInterval layerTime,CGFloat *angle) {
   CAKeyframeAnimation *keyframe=(CAKeyframeAnimation *)animation;
   CATimingValues       timing;
   CFTimeInterval       basic=CAAnimationBasicDuration(animation),simple;
   double               iteration;
   CGPoint              point;

   if(![animation isKindOfClass:[CAKeyframeAnimation class]] || [keyframe path]==NULL || [[keyframe rotationMode] length]==0)
    return NO;
   CATimingValuesOf(animation,&timing);
   if(!CATimingSimpleTime(&timing,basic,layerTime,&simple,&iteration))
    return NO;
   return [keyframe _pathPoint:&point angle:angle atProgress:pacedFraction(animation,simple,basic)];
}
