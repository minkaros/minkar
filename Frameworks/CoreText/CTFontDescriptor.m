/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <CoreText/CTFontDescriptor.h>

#define KEY(name, value) const CFStringRef name = CFSTR(value)

/* Shared with AppKit's NSFontDescriptor (NSFont*Attribute, NSFont*Trait). */
KEY(kCTFontNameAttribute, "NSFontNameAttribute");
KEY(kCTFontFamilyNameAttribute, "NSFontFamilyAttribute");
KEY(kCTFontStyleNameAttribute, "NSFontFaceAttribute");
KEY(kCTFontDisplayNameAttribute, "NSFontVisibleNameAttribute");
KEY(kCTFontTraitsAttribute, "NSFontTraitsAttribute");
KEY(kCTFontSizeAttribute, "NSFontSizeAttribute");
KEY(kCTFontMatrixAttribute, "NSFontMatrixAttribute");
KEY(kCTFontCharacterSetAttribute, "NSFontCharacterSetAttribute");
KEY(kCTFontFixedAdvanceAttribute, "NSFontFixedAdvanceAttribute");
KEY(kCTFontFeatureSettingsAttribute, "NSCTFontFeatureSettingsAttribute");
KEY(kCTFontSymbolicTrait, "NSFontSymbolicTrait");
KEY(kCTFontWeightTrait, "NSFontWeightTrait");
KEY(kCTFontWidthTrait, "NSFontWidthTrait");
KEY(kCTFontSlantTrait, "NSFontSlantTrait");
KEY(kCTFontFeatureTypeIdentifierKey, "CTFeatureTypeIdentifier");
KEY(kCTFontFeatureSelectorIdentifierKey, "CTFeatureSelectorIdentifier");
/* kCTFontFeatureTypeSelectorsKey (21 Dec 2026, group cr/unsourced-10):
   Firefox 160.0, gfx/thebes/CoreTextFontList.cpp (MPL-2.0), line 701,
   reads the array of selectors of each feature dictionary that
   CTFontCopyFeatures gives with the key "CTFeatureTypeSelectors" (next
   to "CTFeatureTypeIdentifier", line 686, and
   "CTFeatureSelectorIdentifier", line 713, the values above); the
   documentation names that key kCTFontFeatureTypeSelectorsKey. */
KEY(kCTFontFeatureTypeSelectorsKey, "CTFeatureTypeSelectors");
/* MINKAR-INTERFACE-UNSOURCED: the strings of these two; the
   documentation gives the names, not the strings, and no allowed input
   has them. They hold their own names (decided 16 Dec 2026); see
   Docs/Licensing.md. */
KEY(kCTFontFeatureTypeNameKey, "kCTFontFeatureTypeNameKey");
KEY(kCTFontFeatureSelectorNameKey, "kCTFontFeatureSelectorNameKey");

/* CoreText's own. */
KEY(kCTFontURLAttribute, "NSCTFontURLAttribute");
KEY(kCTFontVariationAttribute, "NSCTFontVariationAttribute");
KEY(kCTFontVariationAxesAttribute, "NSCTFontVariationAxesAttribute");
KEY(kCTFontLanguagesAttribute, "NSCTFontLanguagesAttribute");
/* MINKAR-INTERFACE-UNSOURCED: the string; the documentation gives the
   name, not the string. See Docs/Licensing.md. */
KEY(kCTFontEnabledAttribute, "kCTFontEnabledAttribute");
/* MINKAR-INTERFACE-UNSOURCED: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026); see
   Docs/Licensing.md. */
KEY(kCTFontCascadeListAttribute, "kCTFontCascadeListAttribute");
KEY(kCTFontFormatAttribute, "NSCTFontFormatAttribute");
KEY(kCTFontFeaturesAttribute, "NSCTFontFeaturesAttribute");
KEY(kCTFontOpenTypeFeatureTag, "CTFeatureOpenTypeTag");
KEY(kCTFontOpenTypeFeatureValue, "CTFeatureOpenTypeValue");

KEY(kCTFontVariationAxisIdentifierKey, "NSCTVariationAxisIdentifier");
KEY(kCTFontVariationAxisMinimumValueKey, "NSCTVariationAxisMinimumValue");
KEY(kCTFontVariationAxisMaximumValueKey, "NSCTVariationAxisMaximumValue");
KEY(kCTFontVariationAxisDefaultValueKey, "NSCTVariationAxisDefaultValue");
KEY(kCTFontVariationAxisNameKey, "NSCTVariationAxisName");

KEY(kCTFontCopyrightNameKey, "CTFontCopyrightName");
KEY(kCTFontFamilyNameKey, "CTFontFamilyName");
KEY(kCTFontSubFamilyNameKey, "CTFontSubFamilyName");
KEY(kCTFontStyleNameKey, "CTFontSubFamilyName");
KEY(kCTFontUniqueNameKey, "CTFontUniqueName");
KEY(kCTFontFullNameKey, "CTFontFullName");
KEY(kCTFontVersionNameKey, "CTFontVersionName");
KEY(kCTFontPostScriptNameKey, "CTFontPostScriptName");

KEY(kCTFontManagerRegisteredFontsChangedNotification, "CTFontManagerFontChangedNotification");
