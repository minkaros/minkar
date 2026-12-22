/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See GCController.h. No controller object is ever made: the classes are
 * here so that an app can name them and find that none is connected.
 */

#import <GameController/GameController.h>
#include <math.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings; the documentation gives the
   names, not the strings. Each holds its own name (decided 16 Dec 2026).
   Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
NSString *const GCControllerDidConnectNotification = @"GCControllerDidConnectNotification";
NSString *const GCControllerDidDisconnectNotification = @"GCControllerDidDisconnectNotification";
GCHapticsLocality const GCHapticsLocalityDefault = @"GCHapticsLocalityDefault";
GCHapticsLocality const GCHapticsLocalityLeftHandle = @"GCHapticsLocalityLeftHandle";
GCHapticsLocality const GCHapticsLocalityRightHandle = @"GCHapticsLocalityRightHandle";
GCHapticsLocality const GCHapticsLocalityLeftTrigger = @"GCHapticsLocalityLeftTrigger";
GCHapticsLocality const GCHapticsLocalityRightTrigger = @"GCHapticsLocalityRightTrigger";
/* MINKAR-INTERFACE-UNSOURCED-WAITING: the value; the documentation describes an
   infinite duration. Searched for in group cr/unsourced-11 (21 Dec 2026)
   without a source; not searched again (Docs/Licensing.md). */
const float GCHapticDurationInfinite = INFINITY;

@implementation GCPhysicalInputProfile
@end

@implementation GCExtendedGamepad
@end

@implementation GCDualShockGamepad
@end

@implementation GCDualSenseGamepad
@end

@implementation GCXboxGamepad
@end

static BOOL monitorBackgroundEvents;

@implementation GCController

+ (GCController *)current {
    return nil;
}

+ (BOOL)shouldMonitorBackgroundEvents {
    return monitorBackgroundEvents;
}

+ (void)setShouldMonitorBackgroundEvents:(BOOL)value {
    monitorBackgroundEvents = value;
}

+ (NSArray<GCController *> *)controllers {
    return @[];
}

/* There is no Bluetooth to discover controllers with: discovery ends at
   once, having found none. */
+ (void)startWirelessControllerDiscoveryWithCompletionHandler:(void (^)(void))completionHandler {
    if (completionHandler != nil)
        dispatch_async(dispatch_get_main_queue(), completionHandler);
}

+ (void)stopWirelessControllerDiscovery {
}

- (NSString *)productCategory {
    return @"";
}

- (GCPhysicalInputProfile *)physicalInputProfile {
    return self.extendedGamepad;
}

@end
