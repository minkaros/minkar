/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Services inside AppKit (NSServices.m): what NSApplication, NSMenu and
 * the public functions call.
 */

#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>

@class NSMenu, NSPasteboard;

/* setServicesProvider: (nil: none). */
void _NSServicesSetProvider(id provider);
/* registerServicesMenuSendTypes:returnTypes: (types add up). */
void _NSServicesRegisterTypes(NSArray *sendTypes, NSArray *returnTypes);
/* NSPerformService. */
BOOL _NSServicesPerform(NSString *itemName, NSPasteboard *pboard);
/* NSUpdateDynamicServices. */
void _NSServicesUpdateDynamic(void);
/* The Services menu brought up to date (only that menu: others are left
   alone), and whether a menu is it. */
void _NSServicesMenuUpdate(NSMenu *menu);
BOOL _NSServicesMenuIsServicesMenu(NSMenu *menu);
/* launchservicesd's index of services (an array of NSServices entries),
   read again with rescan; release it. For the tests. */
NSArray *_NSServicesCopyIndex(BOOL rescan);
