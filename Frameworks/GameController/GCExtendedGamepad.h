/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Input profiles. Only a connected controller has one, and Minkar never
 * has a connected controller.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class GCController, GCControllerButtonInput, GCControllerDirectionPad, GCDualSenseAdaptiveTrigger;

@interface GCPhysicalInputProfile : NSObject
@property (nonatomic, readonly, weak, nullable) GCController *device;
@property (nonatomic, readonly) NSTimeInterval lastEventTimestamp;
@end

@interface GCExtendedGamepad : GCPhysicalInputProfile
@property (nonatomic, readonly, weak, nullable) GCController *controller;
@property (nonatomic, readonly, nullable) GCControllerDirectionPad *dpad;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *buttonA;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *buttonB;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *buttonX;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *buttonY;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *buttonMenu;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *buttonOptions;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *buttonHome;
@property (nonatomic, readonly, nullable) GCControllerDirectionPad *leftThumbstick;
@property (nonatomic, readonly, nullable) GCControllerDirectionPad *rightThumbstick;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *leftShoulder;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *rightShoulder;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *leftTrigger;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *rightTrigger;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *leftThumbstickButton;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *rightThumbstickButton;
@end

@interface GCDualShockGamepad : GCExtendedGamepad
@property (nonatomic, readonly, nullable) GCControllerButtonInput *touchpadButton;
@property (nonatomic, readonly, nullable) GCControllerDirectionPad *touchpadPrimary;
@property (nonatomic, readonly, nullable) GCControllerDirectionPad *touchpadSecondary;
@end

@interface GCDualSenseGamepad : GCExtendedGamepad
@property (nonatomic, readonly, nullable) GCControllerButtonInput *touchpadButton;
@property (nonatomic, readonly, nullable) GCControllerDirectionPad *touchpadPrimary;
@property (nonatomic, readonly, nullable) GCControllerDirectionPad *touchpadSecondary;
@end

@interface GCXboxGamepad : GCExtendedGamepad
@property (nonatomic, readonly, nullable) GCControllerButtonInput *paddleButton1;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *paddleButton2;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *paddleButton3;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *paddleButton4;
@property (nonatomic, readonly, nullable) GCControllerButtonInput *buttonShare;
@end

NS_ASSUME_NONNULL_END
