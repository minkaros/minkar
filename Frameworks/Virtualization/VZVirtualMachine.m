/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See VZVirtualMachine.h. Minkar's kernel offers no virtualization to
 * processes (see Hypervisor.framework): a machine is made from any
 * configuration, but every request to run it fails, on the machine's
 * queue, with NSFeatureUnsupportedError; it never has a device. Starting
 * one says so once in the system log.
 */

#import <Virtualization/Virtualization.h>
#import <Foundation/NSRaise.h>

__attribute__((visibility("hidden"))) extern NSError *_VZUnsupportedError(NSString *what);

/* ------------------------------------------ devices of a running machine */

/* None of these is ever made: no machine runs. */
@implementation VZGraphicsDisplay

- (CGSize)sizeInPixels {
    return CGSizeMake(0, 0);
}

- (BOOL)reconfigureWithSizeInPixels:(CGSize)sizeInPixels error:(NSError **)error {
    (void)sizeInPixels;
    NSUnimplementedMethod();
    if (error != NULL)
        *error = _VZUnsupportedError(@"Reconfiguring a virtual machine's display");
    return NO;
}

@end

@implementation VZGraphicsDevice
- (NSArray<VZGraphicsDisplay *> *)displays {
    return @[];
}
@end

@implementation VZDirectorySharingDevice
@end

@implementation VZVirtioFileSystemDevice
- (NSString *)tag {
    return @"";
}
@end

@implementation VZUSBMassStorageDevice {
    NSUUID *_uuid;
}

- (instancetype)initWithConfiguration:(VZUSBMassStorageDeviceConfiguration *)configuration {
    if ((self = [super init]) != nil)
        _uuid = configuration.uuid;
    return self;
}

- (VZUSBController *)usbController {
    return nil;
}

- (NSUUID *)uuid {
    return _uuid;
}

@end

@implementation VZUSBPassthroughDevice {
    NSUUID *_uuid;
}

- (instancetype)initWithConfiguration:(VZUSBPassthroughDeviceConfiguration *)configuration {
    if ((self = [super init]) != nil)
        _uuid = configuration.uuid;
    return self;
}

- (VZUSBController *)usbController {
    return nil;
}

- (NSUUID *)uuid {
    return _uuid;
}

@end

@implementation VZUSBController

- (NSArray<id<VZUSBDevice>> *)usbDevices {
    return @[];
}

- (void)attachDevice:(id<VZUSBDevice>)device completionHandler:(void (^)(NSError *))completionHandler {
    (void)device;
    NSUnimplementedMethod();
    completionHandler(_VZUnsupportedError(@"Attaching a USB device to a virtual machine"));
}

- (void)detachDevice:(id<VZUSBDevice>)device completionHandler:(void (^)(NSError *))completionHandler {
    (void)device;
    NSUnimplementedMethod();
    completionHandler(_VZUnsupportedError(@"Detaching a USB device from a virtual machine"));
}

@end

/* ----------------------------------------------------- the machine */

@implementation VZVirtualMachine {
    VZVirtualMachineConfiguration *_configuration;
}

+ (BOOL)isSupported {
    return NO;
}

- (instancetype)initWithConfiguration:(VZVirtualMachineConfiguration *)configuration {
    return [self initWithConfiguration:configuration queue:dispatch_get_main_queue()];
}

- (instancetype)initWithConfiguration:(VZVirtualMachineConfiguration *)configuration queue:(dispatch_queue_t)queue {
    if ((self = [super init]) != nil) {
        _configuration = [configuration copy];
        _queue = queue;
    }
    return self;
}

- (VZVirtualMachineState)state {
    return 0;
}

- (BOOL)canStart {
    return NO;
}

- (BOOL)canStop {
    return NO;
}

- (BOOL)canPause {
    return NO;
}

- (BOOL)canResume {
    return NO;
}

- (BOOL)canRequestStop {
    return NO;
}

- (NSArray *)consoleDevices {
    return @[];
}

- (NSArray<VZDirectorySharingDevice *> *)directorySharingDevices {
    return @[];
}

- (NSArray<VZGraphicsDevice *> *)graphicsDevices {
    return @[];
}

- (NSArray *)memoryBalloonDevices {
    return @[];
}

- (NSArray *)networkDevices {
    return @[];
}

- (NSArray *)socketDevices {
    return @[];
}

- (NSArray<VZUSBController *> *)usbControllers {
    return @[];
}

/* The handler gets the failure on the machine's queue, as every result. */
- (void)_fail:(NSString *)what handler:(void (^)(NSError *))completionHandler {
    NSError *error = _VZUnsupportedError(what);
    dispatch_async(_queue, ^{
        completionHandler(error);
    });
}

- (void)startWithCompletionHandler:(void (^)(NSError *))completionHandler {
    NSUnimplementedMethod();
    [self _fail:@"Starting a virtual machine" handler:completionHandler];
}

- (void)stopWithCompletionHandler:(void (^)(NSError *))completionHandler {
    [self _fail:@"Stopping a virtual machine" handler:completionHandler];
}

- (void)pauseWithCompletionHandler:(void (^)(NSError *))completionHandler {
    [self _fail:@"Pausing a virtual machine" handler:completionHandler];
}

- (void)resumeWithCompletionHandler:(void (^)(NSError *))completionHandler {
    [self _fail:@"Resuming a virtual machine" handler:completionHandler];
}

- (BOOL)requestStopWithError:(NSError **)error {
    if (error != NULL)
        *error = _VZUnsupportedError(@"Asking a virtual machine to stop");
    return NO;
}

- (void)saveMachineStateToURL:(NSURL *)saveFileURL completionHandler:(void (^)(NSError *))completionHandler {
    (void)saveFileURL;
    [self _fail:@"Saving a virtual machine's state" handler:completionHandler];
}

- (void)restoreMachineStateFromURL:(NSURL *)saveFileURL completionHandler:(void (^)(NSError *))completionHandler {
    (void)saveFileURL;
    [self _fail:@"Restoring a virtual machine's state" handler:completionHandler];
}

@end
