/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const VNErrorDomain;

typedef NS_ENUM(NSInteger, VNErrorCode) {
    VNErrorOK = 0,
    VNErrorRequestCancelled,
    VNErrorInvalidFormat,
    VNErrorOperationFailed,
    VNErrorOutOfBoundsError,
    VNErrorInvalidOption,
    VNErrorIOError,
    VNErrorMissingOption,
    VNErrorNotImplemented,
    VNErrorInternalError,
    VNErrorOutOfMemory,
    VNErrorUnknownError,
    VNErrorInvalidOperation,
    VNErrorInvalidImage,
    VNErrorInvalidArgument,
    VNErrorInvalidModel,
    VNErrorUnsupportedRevision,
    VNErrorDataUnavailable,
    VNErrorTimeStampNotFound,
    VNErrorUnsupportedRequest,
};

typedef NS_ENUM(NSInteger, VNRequestTextRecognitionLevel) {
    VNRequestTextRecognitionLevelAccurate = 0,
    VNRequestTextRecognitionLevelFast = 1,
};

@class VNRequest;
typedef void (^VNRequestCompletionHandler)(VNRequest *request, NSError * _Nullable error);

@interface VNRequest : NSObject <NSCopying>
- (instancetype)init;
- (instancetype)initWithCompletionHandler:(nullable VNRequestCompletionHandler)completionHandler;
@property (readonly, nullable, copy) VNRequestCompletionHandler completionHandler;
@property (readonly, nullable, copy) NSArray *results;
@property (assign) NSUInteger revision;
@property (assign) BOOL usesCPUOnly;
- (void)cancel;
@end

@interface VNImageBasedRequest : VNRequest
@property (assign) CGRect regionOfInterest;
@end

@interface VNRecognizeTextRequest : VNImageBasedRequest
+ (nullable NSArray<NSString *> *)supportedRecognitionLanguagesForTextRecognitionLevel:(VNRequestTextRecognitionLevel)level
                                                                             revision:(NSUInteger)revision
                                                                                error:(NSError **)error;
- (nullable NSArray<NSString *> *)supportedRecognitionLanguagesAndReturnError:(NSError **)error;
@property (copy) NSArray<NSString *> *recognitionLanguages;
@property (copy) NSArray<NSString *> *customWords;
@property VNRequestTextRecognitionLevel recognitionLevel;
@property BOOL usesLanguageCorrection;
@property BOOL automaticallyDetectsLanguage;
@property float minimumTextHeight;
@end

/* Barcode symbologies (VNDetectBarcodesRequest). */
typedef NSString *VNBarcodeSymbology NS_STRING_ENUM;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyAztec;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyCode128;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyCode39;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyCode39Checksum;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyCode39FullASCII;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyCode39FullASCIIChecksum;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyCode93;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyCode93i;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyDataMatrix;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyEAN13;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyEAN8;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyI2of5;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyI2of5Checksum;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyITF14;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyPDF417;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyQR;
FOUNDATION_EXPORT VNBarcodeSymbology const VNBarcodeSymbologyUPCE;

/* Finding barcodes. Minkar has no barcode reader: no symbology is
   supported, and performing the request reports VNErrorUnsupportedRequest
   (VNImageRequestHandler). */
@interface VNDetectBarcodesRequest : VNImageBasedRequest
+ (NSArray<VNBarcodeSymbology> *)supportedSymbologies;
- (nullable NSArray<VNBarcodeSymbology> *)supportedSymbologiesAndReturnError:(NSError **)error;
@property (copy) NSArray<VNBarcodeSymbology> *symbologies;
@end

/* Finding the landmarks of faces (eyes, nose, mouth...), in the faces
   given or in those found first. Performing it reports
   VNErrorUnsupportedRequest, as for every request. */
@interface VNDetectFaceLandmarksRequest : VNImageBasedRequest
@property (copy, nullable) NSArray *inputFaceObservations;
@end

@interface VNImageRequestHandler : NSObject
- (instancetype)initWithCGImage:(CGImageRef)image options:(NSDictionary *)options;
- (instancetype)initWithURL:(NSURL *)imageURL options:(NSDictionary *)options;
- (instancetype)initWithData:(NSData *)imageData options:(NSDictionary *)options;
- (BOOL)performRequests:(NSArray<VNRequest *> *)requests error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
