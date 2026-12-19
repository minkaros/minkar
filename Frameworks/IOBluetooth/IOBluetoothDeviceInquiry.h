/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <IOKit/IOReturn.h>
#import <IOBluetooth/IOBluetoothDevice.h>

@class IOBluetoothDeviceInquiry;

@protocol IOBluetoothDeviceInquiryDelegate <NSObject>
@optional
- (void)deviceInquiryStarted:(IOBluetoothDeviceInquiry *)sender;
- (void)deviceInquiryDeviceFound:(IOBluetoothDeviceInquiry *)sender device:(IOBluetoothDevice *)device;
- (void)deviceInquiryUpdatingDeviceNamesStarted:(IOBluetoothDeviceInquiry *)sender devicesRemaining:(uint32_t)devicesRemaining;
- (void)deviceInquiryDeviceNameUpdated:(IOBluetoothDeviceInquiry *)sender device:(IOBluetoothDevice *)device
                      devicesRemaining:(uint32_t)devicesRemaining;
- (void)deviceInquiryComplete:(IOBluetoothDeviceInquiry *)sender error:(IOReturn)error aborted:(BOOL)aborted;
@end

/* A search for nearby devices. Without a controller none can be made:
   start gives kIOReturnNoDevice and no delegate method is called. */
@interface IOBluetoothDeviceInquiry : NSObject
+ (instancetype)inquiryWithDelegate:(id)delegate;
- (instancetype)initWithDelegate:(id)delegate;
@property (weak) id delegate;
@property (assign) uint8_t inquiryLength;
@property (assign) BOOL updateNewDeviceNames;
@property (assign) uint32_t searchType;
- (IOReturn)start;
- (IOReturn)stop;
- (NSArray *)foundDevices;
- (void)clearFoundDevices;
- (void)setSearchCriteria:(uint32_t)inServiceClassMajor majorDeviceClass:(uint32_t)inMajorDeviceClass
          minorDeviceClass:(uint32_t)inMinorDeviceClass;
@end
