/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Keys and certificates from PEM or DER data (not added to a keychain).
 */

#ifndef _SECURITY_SECIMPORTEXPORT_H_
#define _SECURITY_SECIMPORTEXPORT_H_

#include "SecBase.h"
#include <AvailabilityMacros.h>

#ifdef __cplusplus
extern "C" {
#endif

CF_IMPLICIT_BRIDGING_ENABLED

typedef uint32_t SecExternalFormat;
enum {
    kSecFormatUnknown = 0,
    kSecFormatOpenSSL,
    kSecFormatSSH,
    kSecFormatBSAFE,
    kSecFormatRawKey,
    kSecFormatWrappedPKCS8,
    kSecFormatWrappedOpenSSL,
    kSecFormatWrappedSSH,
    kSecFormatWrappedLSH,
    kSecFormatX509Cert,
    kSecFormatPEMSequence,
    kSecFormatPKCS7,
    kSecFormatPKCS12,
    kSecFormatNetscapeCertSequence,
    kSecFormatSSHv2
};

typedef uint32_t SecExternalItemType;
enum {
    kSecItemTypeUnknown = 0,
    kSecItemTypePrivateKey,
    kSecItemTypePublicKey,
    kSecItemTypeSessionKey,
    kSecItemTypeCertificate,
    kSecItemTypeAggregate
};

typedef uint32_t SecItemImportExportFlags;
enum { kSecItemPemArmour = 0x00000001 };

typedef struct {
    uint32_t version;
    uint32_t flags;
    CFTypeRef passphrase;
    CFStringRef alertTitle;
    CFStringRef alertPrompt;
    SecAccessRef accessRef;
    CFArrayRef keyUsage;
    CFArrayRef keyAttributes;
} SecItemImportExportKeyParameters;

OSStatus SecItemImport(CFDataRef importedData, CFStringRef fileNameOrExtension, SecExternalFormat *inputFormat,
                       SecExternalItemType *itemType, SecItemImportExportFlags flags,
                       const SecItemImportExportKeyParameters *keyParams, SecKeychainRef importKeychain, CFArrayRef *outItems);
OSStatus SecItemExport(CFTypeRef secItemOrArray, SecExternalFormat outputFormat, SecItemImportExportFlags flags,
                       const SecItemImportExportKeyParameters *keyParams, CFDataRef *exportedData);



/* PKCS #12 (Crypto.c). The strings are those of the tree's APSL Security
   (OSX/libsecurity_keychain/lib/SecImportExport.c). The items are given
   back, not added to a keychain. */
CF_EXPORT const CFStringRef kSecImportExportPassphrase;
CF_EXPORT const CFStringRef kSecImportItemIdentity;
CF_EXPORT const CFStringRef kSecImportItemCertChain;

OSStatus SecPKCS12Import(CFDataRef pkcs12_data, CFDictionaryRef options, CFArrayRef *items);

/* The older import and export, into and from a keychain (Keychain.c;
   group cr/cyberduck-skim-swift, 19 Dec 2026). The names and values follow
   the tree's APSL 2.0 Security (keychain/headers/SecImportExport.h). */
typedef CF_OPTIONS(uint32_t, SecKeyImportExportFlags) {
    kSecKeyImportOnlyOne = 0x00000001,
    kSecKeySecurePassphrase = 0x00000002,
    kSecKeyNoAccessControl = 0x00000004
};

#define SEC_KEY_IMPORT_EXPORT_PARAMS_VERSION 0

typedef struct {
    uint32_t version;                   /* SEC_KEY_IMPORT_EXPORT_PARAMS_VERSION */
    SecKeyImportExportFlags flags;
    CFTypeRef passphrase;               /* a CFString or CFData (PKCS #12) */
    CFStringRef alertTitle;
    CFStringRef alertPrompt;
    SecAccessRef accessRef;             /* import only */
    CSSM_KEYUSE keyUsage;               /* import only */
    CSSM_KEYATTR_FLAGS keyAttributes;   /* import only */
} SecKeyImportExportParameters;

OSStatus SecKeychainItemImport(CFDataRef importedData, CFStringRef fileNameOrExtension, SecExternalFormat *inputFormat,
                               SecExternalItemType *itemType, SecItemImportExportFlags flags,
                               const SecKeyImportExportParameters *keyParams, SecKeychainRef importKeychain,
                               CFArrayRef CF_RETURNS_RETAINED *outItems)
    DEPRECATED_IN_MAC_OS_X_VERSION_10_7_AND_LATER;
OSStatus SecKeychainItemExport(CFTypeRef keychainItemOrArray, SecExternalFormat outputFormat, SecItemImportExportFlags flags,
                               const SecKeyImportExportParameters *keyParams, CFDataRef CF_RETURNS_RETAINED *exportedData)
    DEPRECATED_IN_MAC_OS_X_VERSION_10_7_AND_LATER;

CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif
