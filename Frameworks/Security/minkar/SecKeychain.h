/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The older keychain calls, over the same items as SecItem.h.
 */

#ifndef _SECURITY_SECKEYCHAIN_H_
#define _SECURITY_SECKEYCHAIN_H_

#include "SecBase.h"
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

CF_IMPLICIT_BRIDGING_ENABLED

enum {
    kSecInternetPasswordItemClass = 'inet',
    kSecGenericPasswordItemClass = 'genp',
    kSecCertificateItemClass = 0x80001000
};

enum {
    kSecCreationDateItemAttr = 'cdat',
    kSecModDateItemAttr = 'mdat',
    kSecDescriptionItemAttr = 'desc',
    kSecCommentItemAttr = 'icmt',
    kSecCreatorItemAttr = 'crtr',
    kSecTypeItemAttr = 'type',
    kSecLabelItemAttr = 'labl',
    kSecInvisibleItemAttr = 'invi',
    kSecAccountItemAttr = 'acct',
    kSecServiceItemAttr = 'svce',
    kSecGenericItemAttr = 'gena',
    kSecSecurityDomainItemAttr = 'sdmn',
    kSecServerItemAttr = 'srvr',
    kSecPathItemAttr = 'path',
    kSecPortItemAttr = 'port',
    kSecProtocolItemAttr = 'ptcl',
    kSecAuthenticationTypeItemAttr = 'atyp'
};

/* An Internet password's protocol, as a four-character code (the APSL
   SecKeychain.h's values); 0 is any. */
typedef FourCharCode SecProtocolType;
enum {
    kSecProtocolTypeFTP = 'ftp ', kSecProtocolTypeFTPAccount = 'ftpa', kSecProtocolTypeHTTP = 'http',
    kSecProtocolTypeIRC = 'irc ', kSecProtocolTypeNNTP = 'nntp', kSecProtocolTypePOP3 = 'pop3',
    kSecProtocolTypeSMTP = 'smtp', kSecProtocolTypeSOCKS = 'sox ', kSecProtocolTypeIMAP = 'imap',
    kSecProtocolTypeLDAP = 'ldap', kSecProtocolTypeAppleTalk = 'atlk', kSecProtocolTypeAFP = 'afp ',
    kSecProtocolTypeTelnet = 'teln', kSecProtocolTypeSSH = 'ssh ', kSecProtocolTypeFTPS = 'ftps',
    kSecProtocolTypeHTTPS = 'htps', kSecProtocolTypeHTTPProxy = 'htpx', kSecProtocolTypeHTTPSProxy = 'htsx',
    kSecProtocolTypeFTPProxy = 'ftpx', kSecProtocolTypeCIFS = 'cifs', kSecProtocolTypeSMB = 'smb ',
    kSecProtocolTypeRTSP = 'rtsp', kSecProtocolTypeRTSPProxy = 'rtsx', kSecProtocolTypeDAAP = 'daap',
    kSecProtocolTypeEPPC = 'eppc', kSecProtocolTypeIPP = 'ipp ', kSecProtocolTypeNNTPS = 'ntps',
    kSecProtocolTypeLDAPS = 'ldps', kSecProtocolTypeTelnetS = 'tels', kSecProtocolTypeIMAPS = 'imps',
    kSecProtocolTypeIRCS = 'ircs', kSecProtocolTypePOP3S = 'pops', kSecProtocolTypeCVSpserver = 'cvsp',
    kSecProtocolTypeSVN = 'svn ', kSecProtocolTypeAny = 0
};

/* An Internet password's authentication type. Its four characters are kept
   in memory order, so on a little-endian machine the value is the code with
   its bytes swapped (as in the APSL SecKeychain.h); 0 is any. */
typedef FourCharCode SecAuthenticationType;
#if defined(__LITTLE_ENDIAN__) || (defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__)
#define SEC_AUTH_TYPE_(x) __builtin_bswap32(x)
#else
#define SEC_AUTH_TYPE_(x) (x)
#endif
enum {
    kSecAuthenticationTypeNTLM = SEC_AUTH_TYPE_('ntlm'), kSecAuthenticationTypeMSN = SEC_AUTH_TYPE_('msna'),
    kSecAuthenticationTypeDPA = SEC_AUTH_TYPE_('dpaa'), kSecAuthenticationTypeRPA = SEC_AUTH_TYPE_('rpaa'),
    kSecAuthenticationTypeHTTPBasic = SEC_AUTH_TYPE_('http'), kSecAuthenticationTypeHTTPDigest = SEC_AUTH_TYPE_('httd'),
    kSecAuthenticationTypeHTMLForm = SEC_AUTH_TYPE_('form'), kSecAuthenticationTypeDefault = SEC_AUTH_TYPE_('dflt'),
    kSecAuthenticationTypeAny = 0
};

CFTypeID SecKeychainGetTypeID(void);
CFTypeID SecKeychainItemGetTypeID(void);
CFTypeID SecKeychainSearchGetTypeID(void);

OSStatus SecKeychainCopyDefault(SecKeychainRef *keychain);
/* A keychain by its path; whether it exists is found when it is used. */
OSStatus SecKeychainOpen(const char *pathName, SecKeychainRef *keychain);
OSStatus SecKeychainSearchCreateFromAttributes(CFTypeRef keychainOrArray, SecItemClass itemClass,
                                               const SecKeychainAttributeList *attrList, SecKeychainSearchRef *searchRef);
OSStatus SecKeychainSearchCopyNext(SecKeychainSearchRef searchRef, SecKeychainItemRef *itemRef);
OSStatus SecKeychainItemCopyContent(SecKeychainItemRef itemRef, SecItemClass *itemClass, SecKeychainAttributeList *attrList,
                                    UInt32 *length, void **outData);
OSStatus SecKeychainItemFreeContent(SecKeychainAttributeList *attrList, void *data);
OSStatus SecKeychainItemCopyAttributesAndData(SecKeychainItemRef itemRef, SecKeychainAttributeInfo *info, SecItemClass *itemClass,
                                              SecKeychainAttributeList **attrList, UInt32 *length, void **outData);
OSStatus SecKeychainItemFreeAttributesAndData(SecKeychainAttributeList *attrList, void *data);
OSStatus SecKeychainItemModifyAttributesAndData(SecKeychainItemRef itemRef, const SecKeychainAttributeList *attrList,
                                                UInt32 length, const void *data);
/* The same as SecKeychainItemModifyAttributesAndData (group
   cr/cyberduck-skim-swift, 19 Dec 2026). */
OSStatus SecKeychainItemModifyContent(SecKeychainItemRef itemRef, const SecKeychainAttributeList *attrList, UInt32 length,
                                      const void *data);
OSStatus SecKeychainItemDelete(SecKeychainItemRef itemRef);
OSStatus SecKeychainAddGenericPassword(SecKeychainRef keychain, UInt32 serviceNameLength, const char *serviceName,
                                       UInt32 accountNameLength, const char *accountName, UInt32 passwordLength,
                                       const void *passwordData, SecKeychainItemRef *itemRef);
OSStatus SecKeychainFindGenericPassword(CFTypeRef keychainOrArray, UInt32 serviceNameLength, const char *serviceName,
                                        UInt32 accountNameLength, const char *accountName, UInt32 *passwordLength,
                                        void **passwordData, SecKeychainItemRef *itemRef);

OSStatus SecKeychainAddInternetPassword(SecKeychainRef keychain, UInt32 serverNameLength, const char *serverName,
                                        UInt32 securityDomainLength, const char *securityDomain,
                                        UInt32 accountNameLength, const char *accountName, UInt32 pathLength,
                                        const char *path, UInt16 port, SecProtocolType protocol,
                                        SecAuthenticationType authenticationType, UInt32 passwordLength,
                                        const void *passwordData, SecKeychainItemRef *itemRef);
OSStatus SecKeychainFindInternetPassword(CFTypeRef keychainOrArray, UInt32 serverNameLength, const char *serverName,
                                         UInt32 securityDomainLength, const char *securityDomain,
                                         UInt32 accountNameLength, const char *accountName, UInt32 pathLength,
                                         const char *path, UInt16 port, SecProtocolType protocol,
                                         SecAuthenticationType authenticationType, UInt32 *passwordLength,
                                         void **passwordData, SecKeychainItemRef *itemRef);

/* The Keychain Manager's older names of the errors (the same values). */
enum {
    errKCNotAvailable = -25291, errKCReadOnly = -25292, errKCAuthFailed = -25293,
    errKCNoSuchKeychain = -25294, errKCInvalidKeychain = -25295, errKCDuplicateKeychain = -25296,
    errKCDuplicateCallback = -25297, errKCInvalidCallback = -25298, errKCDuplicateItem = -25299,
    errKCItemNotFound = -25300, errKCBufferTooSmall = -25301, errKCDataTooLarge = -25302,
    errKCNoSuchAttr = -25303, errKCInvalidItemRef = -25304, errKCInvalidSearchRef = -25305,
    errKCNoSuchClass = -25306, errKCNoDefaultKeychain = -25307, errKCInteractionNotAllowed = -25308,
};

/* An attribute's format in SecKeychainAttributeInfo (CDSA's). */
#ifndef CSSM_DB_ATTRIBUTE_FORMAT_STRING
typedef uint32_t CSSM_DB_ATTRIBUTE_FORMAT;
enum {
    CSSM_DB_ATTRIBUTE_FORMAT_STRING = 0, CSSM_DB_ATTRIBUTE_FORMAT_SINT32 = 1,
    CSSM_DB_ATTRIBUTE_FORMAT_UINT32 = 2, CSSM_DB_ATTRIBUTE_FORMAT_BIG_NUM = 3,
    CSSM_DB_ATTRIBUTE_FORMAT_REAL = 4, CSSM_DB_ATTRIBUTE_FORMAT_TIME_DATE = 5,
    CSSM_DB_ATTRIBUTE_FORMAT_BLOB = 6, CSSM_DB_ATTRIBUTE_FORMAT_MULTI_UINT32 = 7,
    CSSM_DB_ATTRIBUTE_FORMAT_COMPLEX = 8,
};
#endif



/* Keychain events (Keychain.c), with the values of the tree's APSL
   Security (OSX/libsecurity_keychain/lib/SecKeychain.h). A callback hears
   of the items this process adds, updates and deletes; there is no server
   to tell it of other processes' changes. */
typedef CF_ENUM(UInt32, SecKeychainEvent) {
    kSecLockEvent = 1,
    kSecUnlockEvent = 2,
    kSecAddEvent = 3,
    kSecDeleteEvent = 4,
    kSecUpdateEvent = 5,
    kSecPasswordChangedEvent = 6,
    kSecDefaultChangedEvent = 9,
    kSecKeychainListChangedEvent = 11,
    kSecTrustSettingsChangedEvent = 12
};

typedef CF_OPTIONS(UInt32, SecKeychainEventMask) {
    kSecLockEventMask = 1 << kSecLockEvent,
    kSecUnlockEventMask = 1 << kSecUnlockEvent,
    kSecAddEventMask = 1 << kSecAddEvent,
    kSecDeleteEventMask = 1 << kSecDeleteEvent,
    kSecUpdateEventMask = 1 << kSecUpdateEvent,
    kSecPasswordChangedEventMask = 1 << kSecPasswordChangedEvent,
    kSecDefaultChangedEventMask = 1 << kSecDefaultChangedEvent,
    kSecKeychainListChangedMask = 1 << kSecKeychainListChangedEvent,
    kSecTrustSettingsChangedEventMask = 1 << kSecTrustSettingsChangedEvent,
    kSecEveryEventMask = 0xffffffff
};

typedef struct SecKeychainCallbackInfo {
    UInt32 version;
    SecKeychainItemRef item;
    SecKeychainRef keychain;
    pid_t pid;
} SecKeychainCallbackInfo;

typedef OSStatus (*SecKeychainCallback)(SecKeychainEvent keychainEvent, SecKeychainCallbackInfo *info, void *context);

OSStatus SecKeychainAddCallback(SecKeychainCallback callbackFunction, SecKeychainEventMask eventMask, void *userContext);

typedef CF_ENUM(int, SecPreferencesDomain) {
    kSecPreferencesDomainUser,
    kSecPreferencesDomainSystem,
    kSecPreferencesDomainCommon,
    kSecPreferencesDomainDynamic
};

/* The user's domain has the store as its default; Minkar has no system
   keychain, so the others have none. */
OSStatus SecKeychainCopyDomainDefault(SecPreferencesDomain domain, SecKeychainRef *keychain);

CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif
