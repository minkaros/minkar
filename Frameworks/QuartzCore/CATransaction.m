#import <QuartzCore/CATransaction.h>
#import <dispatch/dispatch.h>
#import <QuartzCore/CALayerContext.h>
#import <Foundation/NSString.h>
#import <Foundation/NSNumber.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSThread-Private.h>
#import "CATransactionGroup.h"

NSString * const kCATransactionAnimationDuration=@"kCATransactionAnimationDuration";
NSString * const kCATransactionDisableActions=@"kCATransactionDisableActions";
NSString * const kCATransactionAnimationTimingFunction=@"kCATransactionAnimationTimingFunction";
NSString * const kCATransactionCompletionBlock=@"kCATransactionCompletionBlock";

@implementation CATransaction

static NSMutableArray *transactionStack(){
   NSMutableDictionary *shared=[NSCurrentThread() sharedDictionary];
   id                   stack=[shared objectForKey:@"CATransactionStack"];
   
   if(stack==nil){
    stack=[NSMutableArray array];
    [shared setObject:stack forKey:@"CATransactionStack"];
   }
      
   return stack;
}

static CATransactionGroup *currentTransactionGroup(){
   id stack=transactionStack();
   
   CATransactionGroup *result=[stack lastObject];

   return result;
}

static CATransactionGroup *createImplicitTransactionGroupIfNeeded(){
   CATransactionGroup *check=currentTransactionGroup();
   
   if(check==nil){
    check=[[CATransactionGroup alloc] init];
   
    [transactionStack() addObject:check];
    [[NSRunLoop currentRunLoop] performSelector:@selector(commit) target:[CATransaction class] argument:nil order:0 modes:[NSArray arrayWithObject:NSDefaultRunLoopMode]];
   }
   
   return check;
}


+(BOOL)disableActions {
   return [[self valueForKey:kCATransactionDisableActions] boolValue];
}

+(CFTimeInterval)animationDuration {
   return [[self valueForKey:kCATransactionAnimationDuration] doubleValue];
}

+(CAMediaTimingFunction *)animationTimingFunction {
   return [self valueForKey:kCATransactionAnimationTimingFunction];
}

/* Minkar: the completion block, kept with the transaction; changes take
   effect at once in Minkar, so it runs when the transaction is
   committed, or (without one begun) once the run loop turns. */
static NSString *const completionBlockKey=@"completionBlock";

+(void (^)(void))completionBlock {
   return [self valueForKey:completionBlockKey];
}

+(void)setCompletionBlock:(void (^)(void))block {
   void (^copy)(void)=[[block copy] autorelease];

   if([transactionStack() count]==0){
    if(copy)
     dispatch_async(dispatch_get_main_queue(),copy);
    return;
   }
   [self setValue:copy forKey:completionBlockKey];
}

+valueForKey:(NSString *)key {
   CATransactionGroup *group=createImplicitTransactionGroupIfNeeded();
   
   return [group valueForKey:key];
}

+(void)setAnimationDuration:(CFTimeInterval)value {
   [self setValue:[NSNumber numberWithDouble:value] forKey:kCATransactionAnimationDuration];
}

+(void)setAnimationTimingFunction:(CAMediaTimingFunction *)value {
   [self setValue:value forKey:kCATransactionAnimationTimingFunction];
}

+(void)setDisableActions:(BOOL)value {
   [self setValue:[NSNumber numberWithBool:value] forKey:kCATransactionDisableActions];
}

+(void)setValue:value forKey:(NSString *)key {
   CATransactionGroup *group=createImplicitTransactionGroupIfNeeded();
   
   [group setValue:value forKey:key];
}

+(void)begin {
   CATransactionGroup *group=[[CATransactionGroup alloc] init];
   
   [transactionStack() addObject:group];
}

/* Commit handlers by phase: not public API, but Chromium's compositor
   (ui/accelerated_widget_mac/ca_transaction_observer.mm, BSD-licensed)
   declares +addCommitHandler:forPhase: itself and calls it on every frame,
   with the phases in this order: before layout, before the tree is sent,
   after it is sent. A handler belongs to the thread's outermost
   transaction (an implicit one is begun when none is), and runs, once, when
   that transaction commits; one added while handlers run belongs to the
   next commit. Minkar applies changes at once, so the phases run one after
   the other at the commit. */
enum {
   MinkarTransactionPhasePreLayout=0,
   MinkarTransactionPhasePreCommit=1,
   MinkarTransactionPhasePostCommit=2,
   MinkarTransactionPhaseCount=3
};

static NSMutableArray *commitHandlers(void){
   NSMutableDictionary *shared=[NSCurrentThread() sharedDictionary];
   NSMutableArray      *phases=[shared objectForKey:@"CATransactionCommitHandlers"];

   if(phases==nil){
    phases=[NSMutableArray arrayWithObjects:[NSMutableArray array],[NSMutableArray array],[NSMutableArray array],nil];
    [shared setObject:phases forKey:@"CATransactionCommitHandlers"];
   }
   return phases;
}

+(void)addCommitHandler:(void (^)(void))block forPhase:(unsigned int)phase {
   if(block==nil)
    return;
   if(phase>=MinkarTransactionPhaseCount){
    NSLog(@"+[CATransaction addCommitHandler:forPhase:]: unknown phase %u, the handler is not kept",phase);
    return;
   }
   createImplicitTransactionGroupIfNeeded();
   [[commitHandlers() objectAtIndex:phase] addObject:[[block copy] autorelease]];
}

static void runCommitHandlers(void){
   NSMutableArray *phases=commitHandlers();
   NSArray        *taken[MinkarTransactionPhaseCount];
   int             i;

   for(i=0;i<MinkarTransactionPhaseCount;i++){
    taken[i]=[[phases objectAtIndex:i] copy];
    [[phases objectAtIndex:i] removeAllObjects];
   }
   for(i=0;i<MinkarTransactionPhaseCount;i++){
    for(void (^handler)(void) in taken[i])
     handler();
    [taken[i] release];
   }
}

+(void)commit {
   CATransactionGroup *group=[[transactionStack() lastObject] retain];
   void (^block)(void)=[group valueForKey:completionBlockKey];

   if(group==nil)
    return;
   [transactionStack() removeLastObject];
   if([transactionStack() count]==0)
    runCommitHandlers();
   if(block)
    dispatch_async(dispatch_get_main_queue(),block);
   [group release];
}

+(void)flush {
}

+(void)lock {
}

+(void)unlock {
}

@end
