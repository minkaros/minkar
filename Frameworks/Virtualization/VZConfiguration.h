/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Virtualization's configuration classes: what a virtual machine is made
 * of. They hold what they are given and copy as the documentation
 * describes; Minkar runs no virtual machine (VZVirtualMachine.h), so no
 * configuration is ever valid.
 */

#import <Foundation/Foundation.h>
#include <net/ethernet.h>
#include <vmnet/vmnet.h>

NS_ASSUME_NONNULL_BEGIN

#define VZ_EXPORT FOUNDATION_EXPORT

/*
 * VZErrorDomain's string is its own name, as UTM 5.0.9 writes it
 * (VZConfiguration.m).
 *
 * MINKAR-INTERFACE-UNSOURCED: the values of VZErrorCode; they are not
 * defined. One has a source: UTM 5.0.9,
 * Services/UTMAppleVirtualMachine.swift (Apache-2.0 by its own header),
 * lines 866 to 869, takes code 10007 of VZErrorDomain as
 * VZErrorInstallationFailed; it is not defined either, as nothing here
 * installs a guest. Virtualization's failures are Foundation's
 * NSCocoaErrorDomain errors (NSFeatureUnsupportedError,
 * NSFileReadNoSuchFileError, NSKeyValueValidationError), as the
 * Virtualization Swift overlay's already are.
 */
VZ_EXPORT NSErrorDomain const VZErrorDomain;

/*
 * MINKAR-INTERFACE-UNSOURCED: the values of VZDiskImageCachingMode and
 * VZDiskImageSynchronizationMode (the documentation gives the cases'
 * names, not their numbers): no case is defined. The modes are kept as
 * given; an attachment made without them keeps 0, which is not claimed to
 * be any case.
 */
typedef NSInteger VZDiskImageCachingMode;
typedef NSInteger VZDiskImageSynchronizationMode;

/* MINKAR-INTERFACE-UNSOURCED: the values of
   VZEFIVariableStoreInitializationOptions; none is defined. */
typedef NSUInteger VZEFIVariableStoreInitializationOptions;

/* ------------------------------------------------------------ boot */

@interface VZBootLoader : NSObject <NSCopying>
@end

@interface VZEFIVariableStore : NSObject
- (instancetype)initWithURL:(NSURL *)URL;
- (nullable instancetype)initCreatingVariableStoreAtURL:(NSURL *)URL
                                                options:(VZEFIVariableStoreInitializationOptions)options
                                                  error:(NSError **)error;
@property (readonly, copy) NSURL *URL;
@end

@interface VZEFIBootLoader : VZBootLoader
- (instancetype)init;
@property (nullable, strong) VZEFIVariableStore *variableStore;
@end

@interface VZLinuxBootLoader : VZBootLoader
- (instancetype)initWithKernelURL:(NSURL *)kernelURL;
@property (copy) NSURL *kernelURL;
@property (copy) NSString *commandLine;
@property (nullable, copy) NSURL *initialRamdiskURL;
@end

/* -------------------------------------------------------- platform */

@interface VZPlatformConfiguration : NSObject <NSCopying>
@end

@interface VZGenericMachineIdentifier : NSObject <NSCopying>
- (instancetype)init;
- (nullable instancetype)initWithDataRepresentation:(NSData *)dataRepresentation;
@property (readonly, copy) NSData *dataRepresentation;
@end

@interface VZGenericPlatformConfiguration : VZPlatformConfiguration
- (instancetype)init;
@property (copy) VZGenericMachineIdentifier *machineIdentifier;
@property (readonly, class, getter=isNestedVirtualizationSupported) BOOL nestedVirtualizationSupported;
@property (getter=isNestedVirtualizationEnabled) BOOL nestedVirtualizationEnabled;
@end

/* --------------------------------------------------------- storage */

@interface VZStorageDeviceAttachment : NSObject
@end

@interface VZDiskImageStorageDeviceAttachment : VZStorageDeviceAttachment
- (nullable instancetype)initWithURL:(NSURL *)url readOnly:(BOOL)readOnly error:(NSError **)error;
- (nullable instancetype)initWithURL:(NSURL *)url
                            readOnly:(BOOL)readOnly
                         cachingMode:(VZDiskImageCachingMode)cachingMode
                 synchronizationMode:(VZDiskImageSynchronizationMode)synchronizationMode
                               error:(NSError **)error;
@property (readonly, copy) NSURL *URL;
@property (readonly, getter=isReadOnly) BOOL readOnly;
@property (readonly) VZDiskImageCachingMode cachingMode;
@property (readonly) VZDiskImageSynchronizationMode synchronizationMode;
@end

@interface VZStorageDeviceConfiguration : NSObject <NSCopying>
@property (readonly, strong) VZStorageDeviceAttachment *attachment;
@end

@interface VZVirtioBlockDeviceConfiguration : VZStorageDeviceConfiguration
- (instancetype)initWithAttachment:(VZStorageDeviceAttachment *)attachment;
+ (BOOL)validateBlockDeviceIdentifier:(NSString *)blockDeviceIdentifier error:(NSError **)error;
@property (copy) NSString *blockDeviceIdentifier;
@end

@interface VZNVMExpressControllerDeviceConfiguration : VZStorageDeviceConfiguration
- (instancetype)initWithAttachment:(VZStorageDeviceAttachment *)attachment;
@end

/* ------------------------------------------------------------- USB */

@protocol VZUSBDeviceConfiguration <NSObject>
@property (strong) NSUUID *uuid;
@end

@interface VZUSBMassStorageDeviceConfiguration : VZStorageDeviceConfiguration <VZUSBDeviceConfiguration>
- (instancetype)initWithAttachment:(VZStorageDeviceAttachment *)attachment;
@property (strong) NSUUID *uuid;
@end

@interface VZUSBPassthroughDeviceConfiguration : NSObject <NSCopying, VZUSBDeviceConfiguration>
@property (strong) NSUUID *uuid;
@end

@interface VZUSBControllerConfiguration : NSObject <NSCopying>
@property (copy) NSArray<id<VZUSBDeviceConfiguration>> *usbDevices;
@end

@interface VZXHCIControllerConfiguration : VZUSBControllerConfiguration
- (instancetype)init;
@end

/* --------------------------------------------------------- network */

@interface VZMACAddress : NSObject <NSCopying>
- (instancetype)initWithEthernetAddress:(ether_addr_t)ethernetAddress;
- (nullable instancetype)initWithString:(NSString *)string;
+ (instancetype)randomLocallyAdministeredAddress;
@property (readonly) ether_addr_t ethernetAddress;
@property (readonly, copy) NSString *string;
@property (readonly, getter=isBroadcastAddress) BOOL broadcastAddress;
@property (readonly, getter=isMulticastAddress) BOOL multicastAddress;
@property (readonly, getter=isUnicastAddress) BOOL unicastAddress;
@property (readonly, getter=isLocallyAdministeredAddress) BOOL locallyAdministeredAddress;
@property (readonly, getter=isUniversallyAdministeredAddress) BOOL universallyAdministeredAddress;
@end

@interface VZNetworkDeviceAttachment : NSObject
@end

@interface VZNATNetworkDeviceAttachment : VZNetworkDeviceAttachment
- (instancetype)init;
@end

@interface VZBridgedNetworkInterface : NSObject
@property (class, readonly, copy) NSArray<VZBridgedNetworkInterface *> *networkInterfaces;
@property (readonly, copy) NSString *identifier;
@property (nullable, readonly, copy) NSString *localizedDisplayName;
@end

@interface VZBridgedNetworkDeviceAttachment : VZNetworkDeviceAttachment
- (instancetype)initWithInterface:(VZBridgedNetworkInterface *)interface;
@property (readonly, strong) VZBridgedNetworkInterface *interface;
@end

@interface VZVmnetNetworkDeviceAttachment : VZNetworkDeviceAttachment
- (instancetype)initWithNetwork:(vmnet_network_ref)network;
@property (readonly) vmnet_network_ref network;
@end

@interface VZNetworkDeviceConfiguration : NSObject <NSCopying>
@property (copy) VZMACAddress *MACAddress;
@property (nullable, strong) VZNetworkDeviceAttachment *attachment;
@end

@interface VZVirtioNetworkDeviceConfiguration : VZNetworkDeviceConfiguration
- (instancetype)init;
@end

/* ---------------------------------------------- serial and console */

@interface VZSerialPortAttachment : NSObject
@end

@interface VZFileHandleSerialPortAttachment : VZSerialPortAttachment
- (instancetype)initWithFileHandleForReading:(nullable NSFileHandle *)fileHandleForReading
                        fileHandleForWriting:(nullable NSFileHandle *)fileHandleForWriting;
@property (nullable, readonly, strong) NSFileHandle *fileHandleForReading;
@property (nullable, readonly, strong) NSFileHandle *fileHandleForWriting;
@end

@interface VZSpiceAgentPortAttachment : VZSerialPortAttachment
- (instancetype)init;
@property BOOL sharesClipboard;
@property (class, readonly, copy) NSString *spiceAgentPortName;
@end

@interface VZSerialPortConfiguration : NSObject <NSCopying>
@property (nullable, strong) VZSerialPortAttachment *attachment;
@end

@interface VZVirtioConsoleDeviceSerialPortConfiguration : VZSerialPortConfiguration
- (instancetype)init;
@end

@interface VZConsolePortConfiguration : NSObject <NSCopying>
@property (nullable, strong) VZSerialPortAttachment *attachment;
@end

@interface VZVirtioConsolePortConfiguration : VZConsolePortConfiguration
- (instancetype)init;
@property (nullable, copy) NSString *name;
@property BOOL isConsole;
@end

@interface VZVirtioConsolePortConfigurationArray : NSObject <NSCopying>
@property uint32_t maximumPortCount;
- (nullable VZVirtioConsolePortConfiguration *)objectAtIndexedSubscript:(NSUInteger)portIndex;
- (void)setObject:(nullable VZVirtioConsolePortConfiguration *)configuration atIndexedSubscript:(NSUInteger)portIndex;
@end

@interface VZConsoleDeviceConfiguration : NSObject <NSCopying>
@end

@interface VZVirtioConsoleDeviceConfiguration : VZConsoleDeviceConfiguration
- (instancetype)init;
@property (readonly, strong) VZVirtioConsolePortConfigurationArray *ports;
@end

/* ---------------------------------------------- entropy and memory */

@interface VZEntropyDeviceConfiguration : NSObject <NSCopying>
@end

@interface VZVirtioEntropyDeviceConfiguration : VZEntropyDeviceConfiguration
- (instancetype)init;
@end

@interface VZMemoryBalloonDeviceConfiguration : NSObject <NSCopying>
@end

@interface VZVirtioTraditionalMemoryBalloonDeviceConfiguration : VZMemoryBalloonDeviceConfiguration
- (instancetype)init;
@end

/* ----------------------------------------------------------- audio */

@interface VZAudioInputStreamSource : NSObject
@end

@interface VZHostAudioInputStreamSource : VZAudioInputStreamSource
- (instancetype)init;
@end

@interface VZAudioOutputStreamSink : NSObject
@end

@interface VZHostAudioOutputStreamSink : VZAudioOutputStreamSink
- (instancetype)init;
@end

@interface VZVirtioSoundDeviceStreamConfiguration : NSObject <NSCopying>
@end

@interface VZVirtioSoundDeviceInputStreamConfiguration : VZVirtioSoundDeviceStreamConfiguration
- (instancetype)init;
@property (nullable, strong) VZAudioInputStreamSource *source;
@end

@interface VZVirtioSoundDeviceOutputStreamConfiguration : VZVirtioSoundDeviceStreamConfiguration
- (instancetype)init;
@property (nullable, strong) VZAudioOutputStreamSink *sink;
@end

@interface VZAudioDeviceConfiguration : NSObject <NSCopying>
@end

@interface VZVirtioSoundDeviceConfiguration : VZAudioDeviceConfiguration
- (instancetype)init;
@property (copy) NSArray<VZVirtioSoundDeviceStreamConfiguration *> *streams;
@end

/* -------------------------------------------- keyboards and pointers */

@interface VZKeyboardConfiguration : NSObject <NSCopying>
@end

@interface VZUSBKeyboardConfiguration : VZKeyboardConfiguration
- (instancetype)init;
@end

@interface VZPointingDeviceConfiguration : NSObject <NSCopying>
@end

@interface VZUSBScreenCoordinatePointingDeviceConfiguration : VZPointingDeviceConfiguration
- (instancetype)init;
@end

/* -------------------------------------------------------- graphics */

@interface VZGraphicsDeviceConfiguration : NSObject <NSCopying>
@end

@interface VZVirtioGraphicsScanoutConfiguration : NSObject <NSCopying>
- (instancetype)initWithWidthInPixels:(NSInteger)widthInPixels heightInPixels:(NSInteger)heightInPixels;
@property NSInteger widthInPixels;
@property NSInteger heightInPixels;
@end

@interface VZVirtioGraphicsDeviceConfiguration : VZGraphicsDeviceConfiguration
- (instancetype)init;
@property (copy) NSArray<VZVirtioGraphicsScanoutConfiguration *> *scanouts;
@end

/* ------------------------------------------------ directory sharing */

@interface VZSharedDirectory : NSObject
- (instancetype)initWithURL:(NSURL *)url readOnly:(BOOL)readOnly;
@property (copy) NSURL *URL;
@property (getter=isReadOnly) BOOL readOnly;
@end

@interface VZDirectoryShare : NSObject
@end

@interface VZMultipleDirectoryShare : VZDirectoryShare
- (instancetype)init;
- (instancetype)initWithDirectories:(NSDictionary<NSString *, VZSharedDirectory *> *)directories;
+ (BOOL)validateName:(NSString *)name error:(NSError **)error;
+ (NSString *)canonicalizedNameFromName:(NSString *)name;
@property (readonly, copy) NSDictionary<NSString *, VZSharedDirectory *> *directories;
@end

@interface VZDirectorySharingDeviceConfiguration : NSObject <NSCopying>
@end

@interface VZVirtioFileSystemDeviceConfiguration : VZDirectorySharingDeviceConfiguration
- (instancetype)initWithTag:(NSString *)tag;
+ (BOOL)validateTag:(NSString *)tag error:(NSError **)error;
@property (copy) NSString *tag;
@property (nullable, strong) VZDirectoryShare *share;
@end

/* ------------------------------------------------- the whole machine */

@interface VZVirtualMachineConfiguration : NSObject <NSCopying>
- (instancetype)init;
@property (strong, nullable) VZBootLoader *bootLoader;
@property (strong) VZPlatformConfiguration *platform;
@property NSUInteger CPUCount;
@property uint64_t memorySize;
@property (copy) NSArray<VZAudioDeviceConfiguration *> *audioDevices;
@property (copy) NSArray<VZConsoleDeviceConfiguration *> *consoleDevices;
@property (copy) NSArray<VZDirectorySharingDeviceConfiguration *> *directorySharingDevices;
@property (copy) NSArray<VZEntropyDeviceConfiguration *> *entropyDevices;
@property (copy) NSArray<VZGraphicsDeviceConfiguration *> *graphicsDevices;
@property (copy) NSArray<VZKeyboardConfiguration *> *keyboards;
@property (copy) NSArray<VZMemoryBalloonDeviceConfiguration *> *memoryBalloonDevices;
@property (copy) NSArray<VZNetworkDeviceConfiguration *> *networkDevices;
@property (copy) NSArray<VZPointingDeviceConfiguration *> *pointingDevices;
@property (copy) NSArray<VZSerialPortConfiguration *> *serialPorts;
@property (copy) NSArray<VZStorageDeviceConfiguration *> *storageDevices;
@property (copy) NSArray<VZUSBControllerConfiguration *> *usbControllers;
@property (class, readonly) NSUInteger minimumAllowedCPUCount;
@property (class, readonly) NSUInteger maximumAllowedCPUCount;
@property (class, readonly) uint64_t minimumAllowedMemorySize;
@property (class, readonly) uint64_t maximumAllowedMemorySize;
- (BOOL)validateWithError:(NSError **)error;
- (BOOL)validateSaveRestoreSupportWithError:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
