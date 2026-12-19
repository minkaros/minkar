/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Vision/Vision.h>

NSString *const VNErrorDomain = @"com.apple.Vision";

@implementation VNRequest {
    VNRequestCompletionHandler _handler;
}

- (instancetype)init {
    return [self initWithCompletionHandler:nil];
}

- (instancetype)initWithCompletionHandler:(VNRequestCompletionHandler)completionHandler {
    if ((self = [super init]) != nil)
        _handler = [completionHandler copy];
    return self;
}

- (VNRequestCompletionHandler)completionHandler {
    return _handler;
}

- (NSArray *)results {
    return nil;
}

- (id)copyWithZone:(NSZone *)zone {
    VNRequest *copy = [[[self class] alloc] initWithCompletionHandler:_handler];
    copy.revision = self.revision;
    copy.usesCPUOnly = self.usesCPUOnly;
    return copy;
}

- (void)cancel {
}

@end

@implementation VNImageBasedRequest

- (instancetype)initWithCompletionHandler:(VNRequestCompletionHandler)completionHandler {
    if ((self = [super initWithCompletionHandler:completionHandler]) != nil)
        _regionOfInterest = CGRectMake(0, 0, 1, 1);
    return self;
}

@end

@implementation VNRecognizeTextRequest

+ (NSArray<NSString *> *)supportedRecognitionLanguagesForTextRecognitionLevel:(VNRequestTextRecognitionLevel)level
                                                                     revision:(NSUInteger)revision
                                                                        error:(NSError **)error {
    return @[];
}

- (NSArray<NSString *> *)supportedRecognitionLanguagesAndReturnError:(NSError **)error {
    return @[];
}

- (instancetype)initWithCompletionHandler:(VNRequestCompletionHandler)completionHandler {
    if ((self = [super initWithCompletionHandler:completionHandler]) != nil) {
        _recognitionLanguages = @[];
        _customWords = @[];
        _usesLanguageCorrection = YES;
    }
    return self;
}

@end

/* MINKAR-INTERFACE-UNSOURCED: the strings of the barcode symbologies; no
   allowed input gives them, so each is its own name. */
VNBarcodeSymbology const VNBarcodeSymbologyAztec = @"VNBarcodeSymbologyAztec";
VNBarcodeSymbology const VNBarcodeSymbologyCode128 = @"VNBarcodeSymbologyCode128";
VNBarcodeSymbology const VNBarcodeSymbologyCode39 = @"VNBarcodeSymbologyCode39";
VNBarcodeSymbology const VNBarcodeSymbologyCode39Checksum = @"VNBarcodeSymbologyCode39Checksum";
VNBarcodeSymbology const VNBarcodeSymbologyCode39FullASCII = @"VNBarcodeSymbologyCode39FullASCII";
VNBarcodeSymbology const VNBarcodeSymbologyCode39FullASCIIChecksum = @"VNBarcodeSymbologyCode39FullASCIIChecksum";
VNBarcodeSymbology const VNBarcodeSymbologyCode93 = @"VNBarcodeSymbologyCode93";
VNBarcodeSymbology const VNBarcodeSymbologyCode93i = @"VNBarcodeSymbologyCode93i";
VNBarcodeSymbology const VNBarcodeSymbologyDataMatrix = @"VNBarcodeSymbologyDataMatrix";
VNBarcodeSymbology const VNBarcodeSymbologyEAN13 = @"VNBarcodeSymbologyEAN13";
VNBarcodeSymbology const VNBarcodeSymbologyEAN8 = @"VNBarcodeSymbologyEAN8";
VNBarcodeSymbology const VNBarcodeSymbologyI2of5 = @"VNBarcodeSymbologyI2of5";
VNBarcodeSymbology const VNBarcodeSymbologyI2of5Checksum = @"VNBarcodeSymbologyI2of5Checksum";
VNBarcodeSymbology const VNBarcodeSymbologyITF14 = @"VNBarcodeSymbologyITF14";
VNBarcodeSymbology const VNBarcodeSymbologyPDF417 = @"VNBarcodeSymbologyPDF417";
VNBarcodeSymbology const VNBarcodeSymbologyQR = @"VNBarcodeSymbologyQR";
VNBarcodeSymbology const VNBarcodeSymbologyUPCE = @"VNBarcodeSymbologyUPCE";

@implementation VNDetectBarcodesRequest

+ (NSArray<VNBarcodeSymbology> *)supportedSymbologies {
    return @[];
}

- (NSArray<VNBarcodeSymbology> *)supportedSymbologiesAndReturnError:(NSError **)error {
    return @[];
}

/* All the supported symbologies, as documented: none. */
- (instancetype)initWithCompletionHandler:(VNRequestCompletionHandler)completionHandler {
    if ((self = [super initWithCompletionHandler:completionHandler]) != nil)
        _symbologies = @[];
    return self;
}

@end

@implementation VNDetectFaceLandmarksRequest
@end

@implementation VNImageRequestHandler

- (instancetype)initWithCGImage:(CGImageRef)image options:(NSDictionary *)options {
    return [super init];
}

- (instancetype)initWithURL:(NSURL *)imageURL options:(NSDictionary *)options {
    return [super init];
}

- (instancetype)initWithData:(NSData *)imageData options:(NSDictionary *)options {
    return [super init];
}

- (BOOL)performRequests:(NSArray<VNRequest *> *)requests error:(NSError **)error {
    NSError *unsupported = [NSError errorWithDomain:VNErrorDomain code:VNErrorUnsupportedRequest
        userInfo:@{ NSLocalizedDescriptionKey: @"Image analysis is not available on this system." }];
    for (VNRequest *request in requests)
        if (request.completionHandler != nil)
            request.completionHandler(request, unsupported);
    if (error != NULL)
        *error = unsupported;
    return NO;
}

@end
