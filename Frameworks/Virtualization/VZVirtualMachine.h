/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A virtual machine and the devices it has while it runs. Minkar's kernel
 * offers no virtualization to processes: VZVirtualMachine.isSupported is
 * NO, a machine can be made from a configuration but never starts, and so
 * it never has a device.
 */

#import <Virtualization/VZConfiguration.h>
#import <dispatch/dispatch.h>

NS_ASSUME_NONNULL_BEGIN

@class VZVirtualMachine, VZUSBController;

/*
 * MINKAR-INTERFACE-UNSOURCED: the values of VZVirtualMachineState (the
 * documentation gives the cases' names, not their numbers): none is
 * defined. A machine never leaves the state it is made in, which reads
 * as 0, not claimed to be any case.
 */
typedef NSInteger VZVirtualMachineState;

@protocol VZVirtualMachineDelegate <NSObject>
@optional
- (void)guestDidStopVirtualMachine:(VZVirtualMachine *)virtualMachine;
- (void)virtualMachine:(VZVirtualMachine *)virtualMachine didStopWithError:(NSError *)error;
@end

/* ------------------------------------------ devices of a running machine */

@interface VZGraphicsDisplay : NSObject
@property (readonly) CGSize sizeInPixels;
- (BOOL)reconfigureWithSizeInPixels:(CGSize)sizeInPixels error:(NSError **)error;
@end

@interface VZGraphicsDevice : NSObject
@property (readonly, copy) NSArray<VZGraphicsDisplay *> *displays;
@end

@interface VZDirectorySharingDevice : NSObject
@end

@interface VZVirtioFileSystemDevice : VZDirectorySharingDevice
@property (readonly, copy) NSString *tag;
@property (nullable, strong) VZDirectoryShare *share;
@end

@protocol VZUSBDevice <NSObject>
@property (readonly, weak, nullable) VZUSBController *usbController;
@property (readonly) NSUUID *uuid;
@end

@interface VZUSBMassStorageDevice : NSObject <VZUSBDevice>
- (instancetype)initWithConfiguration:(VZUSBMassStorageDeviceConfiguration *)configuration;
@end

@interface VZUSBPassthroughDevice : NSObject <VZUSBDevice>
- (instancetype)initWithConfiguration:(VZUSBPassthroughDeviceConfiguration *)configuration;
@end

@interface VZUSBController : NSObject
@property (readonly, copy) NSArray<id<VZUSBDevice>> *usbDevices;
- (void)attachDevice:(id<VZUSBDevice>)device completionHandler:(void (^)(NSError *_Nullable error))completionHandler;
- (void)detachDevice:(id<VZUSBDevice>)device completionHandler:(void (^)(NSError *_Nullable error))completionHandler;
@end

/* ----------------------------------------------------- the machine */

@interface VZVirtualMachine : NSObject
- (instancetype)initWithConfiguration:(VZVirtualMachineConfiguration *)configuration;
- (instancetype)initWithConfiguration:(VZVirtualMachineConfiguration *)configuration queue:(dispatch_queue_t)queue;
@property (class, readonly, getter=isSupported) BOOL supported;
@property (readonly) dispatch_queue_t queue;
@property (readonly) VZVirtualMachineState state;
@property (weak, nullable) id<VZVirtualMachineDelegate> delegate;
@property (readonly) BOOL canStart;
@property (readonly) BOOL canStop;
@property (readonly) BOOL canPause;
@property (readonly) BOOL canResume;
@property (readonly) BOOL canRequestStop;
@property (readonly, copy) NSArray *consoleDevices;
@property (readonly, copy) NSArray<VZDirectorySharingDevice *> *directorySharingDevices;
@property (readonly, copy) NSArray<VZGraphicsDevice *> *graphicsDevices;
@property (readonly, copy) NSArray *memoryBalloonDevices;
@property (readonly, copy) NSArray *networkDevices;
@property (readonly, copy) NSArray *socketDevices;
@property (readonly, copy) NSArray<VZUSBController *> *usbControllers;
- (void)startWithCompletionHandler:(void (^)(NSError *_Nullable errorOrNil))completionHandler;
- (void)stopWithCompletionHandler:(void (^)(NSError *_Nullable errorOrNil))completionHandler;
- (void)pauseWithCompletionHandler:(void (^)(NSError *_Nullable errorOrNil))completionHandler;
- (void)resumeWithCompletionHandler:(void (^)(NSError *_Nullable errorOrNil))completionHandler;
- (BOOL)requestStopWithError:(NSError **)error;
- (void)saveMachineStateToURL:(NSURL *)saveFileURL completionHandler:(void (^)(NSError *_Nullable errorOrNil))completionHandler;
- (void)restoreMachineStateFromURL:(NSURL *)saveFileURL completionHandler:(void (^)(NSError *_Nullable errorOrNil))completionHandler;
@end

NS_ASSUME_NONNULL_END
