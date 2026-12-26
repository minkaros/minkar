/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * LaunchServices: which applications open an item (the Cocoa API's
 * LSInfo.h). Answered by launchservicesd's database.
 */

#ifndef LAUNCHSERVICES_LSINFO_H
#define LAUNCHSERVICES_LSINFO_H

#include <CoreFoundation/CoreFoundation.h>

CF_ASSUME_NONNULL_BEGIN
CF_EXTERN_C_BEGIN

/* Result codes. */
enum {
	kLSAppInTrashErr			= -10660,
	kLSUnknownErr				= -10810,
	kLSNotAnApplicationErr			= -10811,
	kLSDataUnavailableErr			= -10813,
	kLSApplicationNotFoundErr		= -10814,
	kLSDataErr				= -10817,
	kLSLaunchInProgressErr			= -10818,
	kLSServerCommunicationErr		= -10822,
	kLSCannotSetInfoErr			= -10823,
	kLSIncompatibleSystemVersionErr		= -10825,
	kLSNoLaunchPermissionErr		= -10826,
	kLSNoExecutableErr			= -10827,
	kLSMultipleSessionsNotSupportedErr	= -10829,
};

typedef CF_OPTIONS(UInt32, LSRolesMask) {
	kLSRolesNone	= 0x00000001,
	kLSRolesViewer	= 0x00000002,
	kLSRolesEditor	= 0x00000004,
	kLSRolesShell	= 0x00000008,
	kLSRolesAll	= 0xFFFFFFFF,
};

/* The application that opens an item by default, or NULL. */
CFURLRef _Nullable LSCopyDefaultApplicationURLForURL(CFURLRef inURL, LSRolesMask inRoleMask,
    CFErrorRef _Nullable *_Nullable outError);
/* All the applications that open an item, best first, or NULL. */
CFArrayRef _Nullable LSCopyApplicationURLsForURL(CFURLRef inURL, LSRolesMask inRoleMask);
/* Whether an application opens an item (LSCanURLAcceptURL). The flags
 * are taken without effect; their values have no source. */
typedef OptionBits LSAcceptanceFlags;
OSStatus LSCanURLAcceptURL(CFURLRef inItemURL, CFURLRef inTargetURL, LSRolesMask inRoleMask,
    LSAcceptanceFlags inFlags, Boolean *outAcceptsItem);
/* The applications with a bundle identifier, or NULL. */
CFArrayRef _Nullable LSCopyApplicationURLsForBundleIdentifier(CFStringRef inBundleIdentifier,
    CFErrorRef _Nullable *_Nullable outError);
/* Reads an application bundle again, or adds one from another folder. */
OSStatus LSRegisterURL(CFURLRef inURL, Boolean inUpdate);

/* By type identifier: the bundle identifiers of the applications that
 * open a type in a role, best first; the best one; its URL. */
CFArrayRef _Nullable LSCopyAllRoleHandlersForContentType(CFStringRef inContentType,
    LSRolesMask inRole) CF_RETURNS_RETAINED;
CFStringRef _Nullable LSCopyDefaultRoleHandlerForContentType(CFStringRef inContentType,
    LSRolesMask inRole) CF_RETURNS_RETAINED;
CFURLRef _Nullable LSCopyDefaultApplicationURLForContentType(CFStringRef inContentType,
    LSRolesMask inRoleMask, CFErrorRef _Nullable *_Nullable outError) CF_RETURNS_RETAINED;
/* By URL scheme (CFBundleURLTypes): the bundle identifiers of the
 * applications that open it, and the preferred one. */
CFArrayRef _Nullable LSCopyAllHandlersForURLScheme(CFStringRef inURLScheme) CF_RETURNS_RETAINED;
CFStringRef _Nullable LSCopyDefaultHandlerForURLScheme(CFStringRef inURLScheme) CF_RETURNS_RETAINED;
/* The user's default application for a URL scheme or a content type (by
   bundle identifier), kept in the user's preferences. For the web
   browser's (http, https, HTML) the system asks the user first, and the
   call waits for the answer: userCanceledErr (-128) when the user keeps
   the current one, kLSApplicationNotFoundErr when the application is not
   installed or does not open it. */
OSStatus LSSetDefaultHandlerForURLScheme(CFStringRef inURLScheme, CFStringRef inHandlerBundleID);
OSStatus LSSetDefaultRoleHandlerForContentType(CFStringRef inContentType, LSRolesMask inRole,
    CFStringRef inHandlerBundleID);

struct FSRef;

/* The older calls: by MIME type, by extension, an item's attribute. */
OSStatus LSCopyApplicationForMIMEType(CFStringRef inMIMEType, LSRolesMask inRoleMask,
    CFURLRef _Nullable *_Nullable outAppURL);
OSStatus LSGetApplicationForInfo(OSType inType, OSType inCreator, CFStringRef _Nullable inExtension,
    LSRolesMask inRoleMask, struct FSRef *_Nullable outAppRef, CFURLRef _Nullable *_Nullable outAppURL);
OSStatus LSCopyItemAttribute(const struct FSRef *inItem, LSRolesMask inRoles, CFStringRef inAttributeName,
    CFTypeRef _Nullable *_Nonnull outValue);

/* Group cr/cyberduck-skim-swift, 19 Dec 2026 (Cyberduck imports them). An
   item's name as shown (kLSItemDisplayName's). */
OSStatus LSCopyDisplayNameForRef(const struct FSRef *inRef, CFStringRef _Nullable *_Nonnull outDisplayName);
/* The kind shown for items of a type code, a creator and an extension
   (kLSUnknownType, kLSUnknownCreator and NULL leave each out): the
   description of the type they name. */
OSStatus LSCopyKindStringForTypeInfo(OSType inType, OSType inCreator, CFStringRef _Nullable inExtension,
    CFStringRef _Nullable *_Nonnull outKindString);
/* Sets an item's attribute: kLSItemQuarantineProperties (a dictionary, or
   NULL to take the quarantine off) and kLSItemExtensionIsHidden; any
   other is kLSCannotSetInfoErr. */
OSStatus LSSetItemAttribute(const struct FSRef *inItem, LSRolesMask inRoles, CFStringRef inAttributeName,
    CFTypeRef _Nullable inValue);

enum {
	kLSUnknownType		= 0,
	kLSUnknownCreator	= 0,
};

/* LSCopyItemAttribute's attributes. */
CF_EXPORT const CFStringRef kLSItemContentType;
CF_EXPORT const CFStringRef kLSItemFileType;
CF_EXPORT const CFStringRef kLSItemFileCreator;
CF_EXPORT const CFStringRef kLSItemExtension;
CF_EXPORT const CFStringRef kLSItemDisplayName;
CF_EXPORT const CFStringRef kLSItemDisplayKind;
CF_EXPORT const CFStringRef kLSItemRoleHandlerDisplayName;
CF_EXPORT const CFStringRef kLSItemIsInvisible;
CF_EXPORT const CFStringRef kLSItemExtensionIsHidden;
CF_EXPORT const CFStringRef kLSItemQuarantineProperties;

CF_EXTERN_C_END
CF_ASSUME_NONNULL_END

#endif
