/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The view that shows a virtual machine's display. As no machine ever
 * runs (VZVirtualMachine.h), it shows nothing.
 */

#import <AppKit/AppKit.h>
#import <Virtualization/VZVirtualMachine.h>

NS_ASSUME_NONNULL_BEGIN

@interface VZVirtualMachineView : NSView
@property (nullable, strong) VZVirtualMachine *virtualMachine;
@property BOOL capturesSystemKeys;
@property BOOL automaticallyReconfiguresDisplay;
@end

NS_ASSUME_NONNULL_END
