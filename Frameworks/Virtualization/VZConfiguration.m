/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See VZConfiguration.h.
 */

#import <Virtualization/Virtualization.h>
#import <objc/runtime.h>
#include <string.h>

/* The string is UTM's: UTM 5.0.9, Services/UTMAppleVirtualMachine.swift
   (Apache-2.0 by its own header), compares Virtualization's errors' domain
   with the literal "VZErrorDomain" (lines 834, 838, 869 and 1375). It is
   the domain's own name. */
NSErrorDomain const VZErrorDomain = @"VZErrorDomain";

__attribute__((visibility("hidden"))) NSError *_VZUnsupportedError(NSString *what) {
    return [NSError errorWithDomain:NSCocoaErrorDomain
                               code:NSFeatureUnsupportedError
                           userInfo:@{NSLocalizedDescriptionKey :
                                          [NSString stringWithFormat:@"%@: this system runs no virtual machines", what]}];
}

static BOOL _VZFail(NSError **error, NSInteger code, NSString *description) {
    if (error != NULL)
        *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                     code:code
                                 userInfo:@{NSLocalizedDescriptionKey : description}];
    return NO;
}

/*
 * A copy of a configuration object: a new object of the same class whose
 * instance variables, in every class up to NSObject, hold what the
 * original's do (objects are shared, as in a shallow copy).
 */
static id _VZCopy(id object) {
    id copy = class_createInstance([object class], 0);
    for (Class c = [object class]; c != Nil && c != [NSObject class]; c = class_getSuperclass(c)) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(c, &count);
        for (unsigned int i = 0; i < count; i++) {
            const char *type = ivar_getTypeEncoding(ivars[i]);
            if (type != NULL && type[0] == '@') {
                object_setIvarWithStrongDefault(copy, ivars[i], object_getIvar(object, ivars[i]));
            } else if (type != NULL) {
                NSUInteger size = 0;
                NSGetSizeAndAlignment(type, &size, NULL);
                ptrdiff_t offset = ivar_getOffset(ivars[i]);
                memcpy((char *)(__bridge void *)copy + offset, (const char *)(__bridge const void *)object + offset, size);
            }
        }
        free(ivars);
    }
    return copy;
}

#define VZ_COPYABLE \
    -(id)copyWithZone : (NSZone *)zone { \
        (void)zone; \
        return _VZCopy(self); \
    }

/* Initializers the abstract classes' subclasses build on. */
@interface VZStorageDeviceConfiguration ()
- (instancetype)initWithAttachment:(VZStorageDeviceAttachment *)attachment;
@end

/* ------------------------------------------------------------ boot */

@implementation VZBootLoader
VZ_COPYABLE
@end

@implementation VZEFIVariableStore

- (instancetype)initWithURL:(NSURL *)URL {
    if ((self = [super init]) != nil)
        _URL = [URL copy];
    return self;
}

/* The store's file is the virtual machine's firmware's: with no virtual
   machine, none is written. */
- (instancetype)initCreatingVariableStoreAtURL:(NSURL *)URL
                                       options:(VZEFIVariableStoreInitializationOptions)options
                                         error:(NSError **)error {
    (void)URL; (void)options;
    if (error != NULL)
        *error = _VZUnsupportedError(@"Creating an EFI variable store");
    return nil;
}

@end

@implementation VZEFIBootLoader
- (instancetype)init {
    return [super init];
}
@end

@implementation VZLinuxBootLoader

- (instancetype)initWithKernelURL:(NSURL *)kernelURL {
    if ((self = [super init]) != nil) {
        _kernelURL = [kernelURL copy];
        _commandLine = @"";
    }
    return self;
}

@end

/* -------------------------------------------------------- platform */

@implementation VZPlatformConfiguration
VZ_COPYABLE
@end

/* The identifier's data representation is Minkar's own (no binary outside
   the tree reads it; an app stores it and gives it back): a UUID's 16
   bytes. */
@implementation VZGenericMachineIdentifier {
    NSUUID *_uuid;
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _uuid = [NSUUID UUID];
    return self;
}

- (instancetype)initWithDataRepresentation:(NSData *)dataRepresentation {
    if (dataRepresentation.length != sizeof(uuid_t))
        return nil;
    if ((self = [super init]) != nil)
        _uuid = [[NSUUID alloc] initWithUUIDBytes:dataRepresentation.bytes];
    return self;
}

- (NSData *)dataRepresentation {
    uuid_t bytes;
    [_uuid getUUIDBytes:bytes];
    return [NSData dataWithBytes:bytes length:sizeof(bytes)];
}

- (BOOL)isEqual:(id)object {
    return [object isKindOfClass:[VZGenericMachineIdentifier class]] &&
           [((VZGenericMachineIdentifier *)object)->_uuid isEqual:_uuid];
}

- (NSUInteger)hash {
    return _uuid.hash;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

@end

@implementation VZGenericPlatformConfiguration

- (instancetype)init {
    if ((self = [super init]) != nil)
        _machineIdentifier = [[VZGenericMachineIdentifier alloc] init];
    return self;
}

+ (BOOL)isNestedVirtualizationSupported {
    return NO;
}

@end

/* --------------------------------------------------------- storage */

@implementation VZStorageDeviceAttachment
@end

@implementation VZDiskImageStorageDeviceAttachment

- (instancetype)initWithURL:(NSURL *)url readOnly:(BOOL)readOnly error:(NSError **)error {
    return [self initWithURL:url readOnly:readOnly cachingMode:0 synchronizationMode:0 error:error];
}

/* The image must be a file that exists. */
- (instancetype)initWithURL:(NSURL *)url
                   readOnly:(BOOL)readOnly
                cachingMode:(VZDiskImageCachingMode)cachingMode
        synchronizationMode:(VZDiskImageSynchronizationMode)synchronizationMode
                      error:(NSError **)error {
    BOOL directory = NO;
    if (!url.isFileURL || ![[NSFileManager defaultManager] fileExistsAtPath:url.path isDirectory:&directory] ||
        directory) {
        _VZFail(error, NSFileReadNoSuchFileError, [NSString stringWithFormat:@"No disk image at %@", url]);
        return nil;
    }
    if ((self = [super init]) != nil) {
        _URL = [url copy];
        _readOnly = readOnly;
        _cachingMode = cachingMode;
        _synchronizationMode = synchronizationMode;
    }
    return self;
}

@end

@implementation VZStorageDeviceConfiguration

- (instancetype)initWithAttachment:(VZStorageDeviceAttachment *)attachment {
    if ((self = [super init]) != nil)
        _attachment = attachment;
    return self;
}

VZ_COPYABLE
@end

@implementation VZVirtioBlockDeviceConfiguration

- (instancetype)initWithAttachment:(VZStorageDeviceAttachment *)attachment {
    if ((self = [super initWithAttachment:attachment]) != nil)
        _blockDeviceIdentifier = @"";
    return self;
}

/* ASCII, at most the 20 bytes of a virtio block device's identifier
   (VIRTIO_BLK_ID_BYTES, the Virtio specification 1.2, section 5.2.6). */
+ (BOOL)validateBlockDeviceIdentifier:(NSString *)blockDeviceIdentifier error:(NSError **)error {
    NSData *ascii = [blockDeviceIdentifier dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:NO];
    if (ascii == nil)
        return _VZFail(error, NSKeyValueValidationError, @"A block device identifier must be ASCII");
    if (ascii.length > 20)
        return _VZFail(error, NSKeyValueValidationError, @"A block device identifier is at most 20 bytes");
    return YES;
}

@end

@implementation VZNVMExpressControllerDeviceConfiguration
- (instancetype)initWithAttachment:(VZStorageDeviceAttachment *)attachment {
    return [super initWithAttachment:attachment];
}
@end

/* ------------------------------------------------------------- USB */

@implementation VZUSBMassStorageDeviceConfiguration
@synthesize uuid = _uuid;

- (instancetype)initWithAttachment:(VZStorageDeviceAttachment *)attachment {
    if ((self = [super initWithAttachment:attachment]) != nil)
        _uuid = [NSUUID UUID];
    return self;
}

@end

/* A host USB device given to a virtual machine: without one running, no
   device is ever given. */
@implementation VZUSBPassthroughDeviceConfiguration
@synthesize uuid = _uuid;

- (instancetype)init {
    if ((self = [super init]) != nil)
        _uuid = [NSUUID UUID];
    return self;
}

VZ_COPYABLE
@end

@implementation VZUSBControllerConfiguration

- (instancetype)init {
    if ((self = [super init]) != nil)
        _usbDevices = @[];
    return self;
}

VZ_COPYABLE
@end

@implementation VZXHCIControllerConfiguration
- (instancetype)init {
    return [super init];
}
@end

/* --------------------------------------------------------- network */

/*
 * IEEE 802's address bits: the first octet's bit 0 is the group (multicast)
 * bit, its bit 1 the locally administered bit; the broadcast address is all
 * ones (IEEE Std 802-2014, section 8.2).
 */
@implementation VZMACAddress {
    ether_addr_t _address;
}

- (instancetype)initWithEthernetAddress:(ether_addr_t)ethernetAddress {
    if ((self = [super init]) != nil)
        _address = ethernetAddress;
    return self;
}

/* Six two-digit hexadecimal octets separated by colons. */
- (instancetype)initWithString:(NSString *)string {
    const char *s = string.UTF8String;
    ether_addr_t address;
    if (s == NULL || strlen(s) != 17)
        return nil;
    for (int i = 0; i < 6; i++) {
        unsigned value = 0;
        for (int j = 0; j < 2; j++) {
            char c = s[i * 3 + j];
            value <<= 4;
            if (c >= '0' && c <= '9')
                value |= (unsigned)(c - '0');
            else if (c >= 'a' && c <= 'f')
                value |= (unsigned)(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F')
                value |= (unsigned)(c - 'A' + 10);
            else
                return nil;
        }
        if (i < 5 && s[i * 3 + 2] != ':')
            return nil;
        address.octet[i] = (u_char)value;
    }
    return [self initWithEthernetAddress:address];
}

/* Random, locally administered and unicast. */
+ (instancetype)randomLocallyAdministeredAddress {
    ether_addr_t address;
    arc4random_buf(address.octet, sizeof(address.octet));
    address.octet[0] = (u_char)((address.octet[0] & ~0x01) | 0x02);
    return [[self alloc] initWithEthernetAddress:address];
}

- (ether_addr_t)ethernetAddress {
    return _address;
}

- (NSString *)string {
    const u_char *o = _address.octet;
    return [NSString stringWithFormat:@"%02x:%02x:%02x:%02x:%02x:%02x", o[0], o[1], o[2], o[3], o[4], o[5]];
}

- (BOOL)isBroadcastAddress {
    for (int i = 0; i < 6; i++)
        if (_address.octet[i] != 0xff)
            return NO;
    return YES;
}

- (BOOL)isMulticastAddress {
    return (_address.octet[0] & 0x01) != 0;
}

- (BOOL)isUnicastAddress {
    return !self.multicastAddress;
}

- (BOOL)isLocallyAdministeredAddress {
    return (_address.octet[0] & 0x02) != 0;
}

- (BOOL)isUniversallyAdministeredAddress {
    return !self.locallyAdministeredAddress;
}

- (BOOL)isEqual:(id)object {
    return [object isKindOfClass:[VZMACAddress class]] &&
           memcmp(((VZMACAddress *)object)->_address.octet, _address.octet, sizeof(_address.octet)) == 0;
}

- (NSUInteger)hash {
    NSUInteger h = 0;
    for (int i = 0; i < 6; i++)
        h = h * 31 + _address.octet[i];
    return h;
}

- (NSString *)description {
    return self.string;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

@end

@implementation VZNetworkDeviceAttachment
@end

@implementation VZNATNetworkDeviceAttachment
- (instancetype)init {
    return [super init];
}
@end

/* Minkar offers no host interface to bridge a virtual machine to. */
@implementation VZBridgedNetworkInterface
+ (NSArray<VZBridgedNetworkInterface *> *)networkInterfaces {
    return @[];
}
@end

@implementation VZBridgedNetworkDeviceAttachment
- (instancetype)initWithInterface:(VZBridgedNetworkInterface *)interface {
    if ((self = [super init]) != nil)
        _interface = interface;
    return self;
}
@end

@implementation VZVmnetNetworkDeviceAttachment
- (instancetype)initWithNetwork:(vmnet_network_ref)network {
    if ((self = [super init]) != nil)
        _network = network;
    return self;
}
@end

@implementation VZNetworkDeviceConfiguration

- (instancetype)init {
    if ((self = [super init]) != nil)
        _MACAddress = [VZMACAddress randomLocallyAdministeredAddress];
    return self;
}

VZ_COPYABLE
@end

@implementation VZVirtioNetworkDeviceConfiguration
- (instancetype)init {
    return [super init];
}
@end

/* ---------------------------------------------- serial and console */

@implementation VZSerialPortAttachment
@end

@implementation VZFileHandleSerialPortAttachment
- (instancetype)initWithFileHandleForReading:(NSFileHandle *)fileHandleForReading
                        fileHandleForWriting:(NSFileHandle *)fileHandleForWriting {
    if ((self = [super init]) != nil) {
        _fileHandleForReading = fileHandleForReading;
        _fileHandleForWriting = fileHandleForWriting;
    }
    return self;
}
@end

@implementation VZSpiceAgentPortAttachment

- (instancetype)init {
    if ((self = [super init]) != nil)
        _sharesClipboard = YES;
    return self;
}

/* The port name is the SPICE protocol's, not the vendor's: the name of the
   virtio-serial port the guest's SPICE agent (spice-vdagent) opens. The
   SPICE project's public documentation, the Spice User Manual
   (https://www.spice-space.org/spice-user-manual.html, section Agent,
   Configuration, Using QEMU), gives it in QEMU's options for the agent:
   "-device virtserialport,chardev=vdagent,name=com.redhat.spice.0".
   UTM 5.0.9 gives QEMU's agent port the same name:
   Configuration/UTMQemuConfiguration+Arguments.swift (Apache-2.0 by its own
   header; SHA-256
   f3b7c907ace284ce72d947f50014f5d2a725a5ff202136b76bceadad773bc801), line
   1338, "virtserialport,chardev=vdagent,name=com.redhat.spice.0". (Group
   cr/unsourced-13, 21 Dec 2026; the manual's text checked against the
   page on 22 Dec 2026.) */
+ (NSString *)spiceAgentPortName {
    return @"com.redhat.spice.0";
}

@end

@implementation VZSerialPortConfiguration
VZ_COPYABLE
@end

@implementation VZVirtioConsoleDeviceSerialPortConfiguration
- (instancetype)init {
    return [super init];
}
@end

@implementation VZConsolePortConfiguration
VZ_COPYABLE
@end

@implementation VZVirtioConsolePortConfiguration
- (instancetype)init {
    return [super init];
}
@end

/* The ports by index. A port beyond maximumPortCount, when one is set, is
   refused as an out-of-range index. */
@implementation VZVirtioConsolePortConfigurationArray {
    NSMutableDictionary<NSNumber *, VZVirtioConsolePortConfiguration *> *_ports;
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _ports = [NSMutableDictionary dictionary];
    return self;
}

- (VZVirtioConsolePortConfiguration *)objectAtIndexedSubscript:(NSUInteger)portIndex {
    return _ports[@(portIndex)];
}

- (void)setObject:(VZVirtioConsolePortConfiguration *)configuration atIndexedSubscript:(NSUInteger)portIndex {
    if (_maximumPortCount != 0 && portIndex >= _maximumPortCount)
        [NSException raise:NSRangeException
                    format:@"Console port %lu is beyond the maximum of %u", (unsigned long)portIndex, _maximumPortCount];
    if (configuration == nil)
        [_ports removeObjectForKey:@(portIndex)];
    else
        _ports[@(portIndex)] = configuration;
}

- (id)copyWithZone:(NSZone *)zone {
    VZVirtioConsolePortConfigurationArray *copy = [[VZVirtioConsolePortConfigurationArray alloc] init];
    copy->_maximumPortCount = _maximumPortCount;
    for (NSNumber *index in _ports)
        copy->_ports[index] = [_ports[index] copyWithZone:zone];
    return copy;
}

@end

@implementation VZConsoleDeviceConfiguration
VZ_COPYABLE
@end

@implementation VZVirtioConsoleDeviceConfiguration

- (instancetype)init {
    if ((self = [super init]) != nil)
        _ports = [[VZVirtioConsolePortConfigurationArray alloc] init];
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    VZVirtioConsoleDeviceConfiguration *copy = [[VZVirtioConsoleDeviceConfiguration alloc] init];
    copy->_ports = [_ports copyWithZone:zone];
    return copy;
}

@end

/* ---------------------------------------------- entropy and memory */

@implementation VZEntropyDeviceConfiguration
VZ_COPYABLE
@end

@implementation VZVirtioEntropyDeviceConfiguration
- (instancetype)init {
    return [super init];
}
@end

@implementation VZMemoryBalloonDeviceConfiguration
VZ_COPYABLE
@end

@implementation VZVirtioTraditionalMemoryBalloonDeviceConfiguration
- (instancetype)init {
    return [super init];
}
@end

/* ----------------------------------------------------------- audio */

@implementation VZAudioInputStreamSource
@end

@implementation VZHostAudioInputStreamSource
- (instancetype)init {
    return [super init];
}
@end

@implementation VZAudioOutputStreamSink
@end

@implementation VZHostAudioOutputStreamSink
- (instancetype)init {
    return [super init];
}
@end

@implementation VZVirtioSoundDeviceStreamConfiguration
VZ_COPYABLE
@end

@implementation VZVirtioSoundDeviceInputStreamConfiguration
- (instancetype)init {
    return [super init];
}
@end

@implementation VZVirtioSoundDeviceOutputStreamConfiguration
- (instancetype)init {
    return [super init];
}
@end

@implementation VZAudioDeviceConfiguration
VZ_COPYABLE
@end

@implementation VZVirtioSoundDeviceConfiguration
- (instancetype)init {
    if ((self = [super init]) != nil)
        _streams = @[];
    return self;
}
@end

/* -------------------------------------------- keyboards and pointers */

@implementation VZKeyboardConfiguration
VZ_COPYABLE
@end

@implementation VZUSBKeyboardConfiguration
- (instancetype)init {
    return [super init];
}
@end

@implementation VZPointingDeviceConfiguration
VZ_COPYABLE
@end

@implementation VZUSBScreenCoordinatePointingDeviceConfiguration
- (instancetype)init {
    return [super init];
}
@end

/* -------------------------------------------------------- graphics */

@implementation VZGraphicsDeviceConfiguration
VZ_COPYABLE
@end

@implementation VZVirtioGraphicsScanoutConfiguration

- (instancetype)initWithWidthInPixels:(NSInteger)widthInPixels heightInPixels:(NSInteger)heightInPixels {
    if ((self = [super init]) != nil) {
        _widthInPixels = widthInPixels;
        _heightInPixels = heightInPixels;
    }
    return self;
}

VZ_COPYABLE
@end

@implementation VZVirtioGraphicsDeviceConfiguration
- (instancetype)init {
    if ((self = [super init]) != nil)
        _scanouts = @[];
    return self;
}
@end

/* ------------------------------------------------ directory sharing */

@implementation VZSharedDirectory
- (instancetype)initWithURL:(NSURL *)url readOnly:(BOOL)readOnly {
    if ((self = [super init]) != nil) {
        _URL = [url copy];
        _readOnly = readOnly;
    }
    return self;
}
@end

@implementation VZDirectoryShare
@end

/*
 * A name is the name of a directory in the guest's view: not empty, not
 * "." or "..", and without "/" or NUL. Canonicalizing replaces each "/"
 * and NUL with "_", and gives "_" for an empty name, "_." for "." and "_.."
 * for ".." (Minkar's own rule: no guest reads it while none runs).
 */
static NSCharacterSet *_VZForbiddenNameCharacters(void) {
    NSMutableCharacterSet *set = [NSMutableCharacterSet characterSetWithRange:NSMakeRange(0, 1)];
    [set addCharactersInString:@"/"];
    return set;
}

@implementation VZMultipleDirectoryShare

- (instancetype)init {
    return [self initWithDirectories:@{}];
}

- (instancetype)initWithDirectories:(NSDictionary<NSString *, VZSharedDirectory *> *)directories {
    if ((self = [super init]) != nil)
        _directories = [directories copy];
    return self;
}

+ (BOOL)validateName:(NSString *)name error:(NSError **)error {
    if (name.length == 0 || [name isEqualToString:@"."] || [name isEqualToString:@".."] ||
        [name rangeOfCharacterFromSet:_VZForbiddenNameCharacters()].location != NSNotFound)
        return _VZFail(error, NSKeyValueValidationError,
                       [NSString stringWithFormat:@"\"%@\" is not a valid shared directory name", name]);
    return YES;
}

+ (NSString *)canonicalizedNameFromName:(NSString *)name {
    NSArray<NSString *> *parts = [name componentsSeparatedByCharactersInSet:_VZForbiddenNameCharacters()];
    NSString *s = [parts componentsJoinedByString:@"_"];
    if (s.length == 0 || [s isEqualToString:@"."] || [s isEqualToString:@".."])
        s = [@"_" stringByAppendingString:s];
    return s;
}

@end

@implementation VZDirectorySharingDeviceConfiguration
VZ_COPYABLE
@end

@implementation VZVirtioFileSystemDeviceConfiguration

- (instancetype)initWithTag:(NSString *)tag {
    if ((self = [super init]) != nil)
        _tag = [tag copy];
    return self;
}

/* Not empty, and at most the 36 bytes of a virtio file system device's
   tag in UTF-8 (the Virtio specification 1.2, section 5.11.4). */
+ (BOOL)validateTag:(NSString *)tag error:(NSError **)error {
    NSUInteger length = [tag lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if (length == 0)
        return _VZFail(error, NSKeyValueValidationError, @"A file system tag cannot be empty");
    if (length > 36)
        return _VZFail(error, NSKeyValueValidationError, @"A file system tag is at most 36 bytes");
    return YES;
}

@end

/* ------------------------------------------------- the whole machine */

@implementation VZVirtualMachineConfiguration

/* One processor, no memory, the generic platform and no devices. */
- (instancetype)init {
    if ((self = [super init]) != nil) {
        _platform = [[VZGenericPlatformConfiguration alloc] init];
        _CPUCount = 1;
        _audioDevices = @[];
        _consoleDevices = @[];
        _directorySharingDevices = @[];
        _entropyDevices = @[];
        _graphicsDevices = @[];
        _keyboards = @[];
        _memoryBalloonDevices = @[];
        _networkDevices = @[];
        _pointingDevices = @[];
        _serialPorts = @[];
        _storageDevices = @[];
        _usbControllers = @[];
    }
    return self;
}

/* The host's limits: one processor up to those it has, its memory. */
+ (NSUInteger)minimumAllowedCPUCount {
    return 1;
}

+ (NSUInteger)maximumAllowedCPUCount {
    return [NSProcessInfo processInfo].activeProcessorCount;
}

+ (uint64_t)minimumAllowedMemorySize {
    return 0;
}

+ (uint64_t)maximumAllowedMemorySize {
    return [NSProcessInfo processInfo].physicalMemory;
}

/* No virtual machine runs here, so no configuration is valid. */
- (BOOL)validateWithError:(NSError **)error {
    if (error != NULL)
        *error = _VZUnsupportedError(@"Validating a virtual machine configuration");
    return NO;
}

- (BOOL)validateSaveRestoreSupportWithError:(NSError **)error {
    if (error != NULL)
        *error = _VZUnsupportedError(@"Saving a virtual machine's state");
    return NO;
}

VZ_COPYABLE
@end
