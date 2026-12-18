/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The damped harmonic oscillator m x'' + c x' + k x = 0, the displacement
 * x starting at 1 (fromValue) with speed -initialVelocity, solved in its
 * three regimes. The defaults (mass 1, stiffness 100, damping 10, initial
 * velocity 0) are the documented ones.
 */

#import <QuartzCore/CASpringAnimation.h>
#import <Foundation/NSZone.h>
#include <math.h>

/* Settled: within this fraction of the distance, from then on. */
#define kSettled 0.001

@implementation CASpringAnimation

-initWithKeyPath:(NSString *)keyPath {
   self=[super initWithKeyPath:keyPath];
   if(self!=nil){
    _mass=1;
    _stiffness=100;
    _damping=10;
    _initialVelocity=0;
   }
   return self;
}

-init {
   return [self initWithKeyPath:nil];
}

-copyWithZone:(NSZone *)zone {
   CASpringAnimation *copy=[super copyWithZone:zone];

   copy->_mass=_mass;
   copy->_stiffness=_stiffness;
   copy->_damping=_damping;
   copy->_initialVelocity=_initialVelocity;
   return copy;
}

-(CGFloat)mass { return _mass; }
-(void)setMass:(CGFloat)value { _mass=value; }
-(CGFloat)stiffness { return _stiffness; }
-(void)setStiffness:(CGFloat)value { _stiffness=value; }
-(CGFloat)damping { return _damping; }
-(void)setDamping:(CGFloat)value { _damping=value; }
-(CGFloat)initialVelocity { return _initialVelocity; }
-(void)setInitialVelocity:(CGFloat)value { _initialVelocity=value; }

/* The displacement, 1 at t = 0 and 0 at rest. */
static double displacement(double m,double k,double c,double v0,double t){
   if(m<=0 || k<=0)
    return 0;
   if(c<0)
    c=0;
   double w0=sqrt(k/m);
   double zeta=c/(2*sqrt(k*m));

   if(zeta<1){
    double wd=w0*sqrt(1-zeta*zeta);
    return exp(-zeta*w0*t)*(cos(wd*t)+((zeta*w0-v0)/wd)*sin(wd*t));
   }
   if(zeta==1)
    return exp(-w0*t)*(1+(w0-v0)*t);
   double root=w0*sqrt(zeta*zeta-1);
   double r1=-zeta*w0+root,r2=-zeta*w0-root;
   double a=(-v0-r2)/(r1-r2);
   return a*exp(r1*t)+(1-a)*exp(r2*t);
}

-(double)_progressAtTime:(CFTimeInterval)time {
   if(time<=0)
    return 0;
   return 1-displacement(_mass,_stiffness,_damping,_initialVelocity,time);
}

/* The time after which the spring stays within kSettled of rest, sampled
   at 1/240 s over at most a minute. */
-(CFTimeInterval)settlingDuration {
   const double step=1.0/240,limit=60;
   double last=0;

   for(double t=0;t<=limit;t+=step)
    if(fabs(displacement(_mass,_stiffness,_damping,_initialVelocity,t))>=kSettled)
     last=t+step;
   return last;
}

@end
