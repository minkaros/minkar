/* SPDX-License-Identifier: BSD-2-Clause
   Copyright (c) 2026 The Minkar contributors
   Part of Minkar. */

#import <Foundation/NSObject.h>

@class NSPanel, NSViewController;

/* The spelling checker's substitutions panel (NSSpellChecker's
   substitutionsPanel): what the text view in front substitutes as one
   types, and an accessory view controller's view below. One per
   application, made when first asked for. */
@interface _NSSubstitutionsPanelController : NSObject

+(_NSSubstitutionsPanelController *)sharedController;
-(NSPanel *)panel;
-(void)update;
-(NSViewController *)accessoryViewController;
-(void)setAccessoryViewController:(NSViewController *)controller;

@end
