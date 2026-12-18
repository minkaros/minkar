/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <AppKit/AppKitExport.h>

@protocol NSSpeechSynthesizerDelegate;

typedef NSString *NSSpeechSynthesizerVoiceName;
typedef NSString *NSVoiceAttributeKey;
typedef NSString *NSSpeechPropertyKey;

APPKIT_EXPORT NSVoiceAttributeKey const NSVoiceName;
APPKIT_EXPORT NSVoiceAttributeKey const NSVoiceIdentifier;
APPKIT_EXPORT NSVoiceAttributeKey const NSVoiceAge;
APPKIT_EXPORT NSVoiceAttributeKey const NSVoiceGender;
APPKIT_EXPORT NSVoiceAttributeKey const NSVoiceDemoText;
APPKIT_EXPORT NSVoiceAttributeKey const NSVoiceLocaleIdentifier;
APPKIT_EXPORT NSVoiceAttributeKey const NSVoiceSupportedCharacters;
APPKIT_EXPORT NSVoiceAttributeKey const NSVoiceIndividuallySpokenCharacters;
APPKIT_EXPORT NSVoiceAttributeKey const NSVoiceLanguage;

typedef NSString *NSVoiceGenderName;
APPKIT_EXPORT NSVoiceGenderName const NSVoiceGenderNeuter;
APPKIT_EXPORT NSVoiceGenderName const NSVoiceGenderMale;
APPKIT_EXPORT NSVoiceGenderName const NSVoiceGenderFemale;

typedef NS_ENUM(NSUInteger, NSSpeechBoundary) {
    NSSpeechImmediateBoundary = 0,
    NSSpeechWordBoundary,
    NSSpeechSentenceBoundary
};

@interface NSSpeechSynthesizer : NSObject

- (instancetype)initWithVoice:(NSSpeechSynthesizerVoiceName)voice;

- (BOOL)startSpeakingString:(NSString *)string;
- (BOOL)startSpeakingString:(NSString *)string toURL:(NSURL *)url;
- (void)stopSpeaking;
- (void)stopSpeakingAtBoundary:(NSSpeechBoundary)boundary;
- (void)pauseSpeakingAtBoundary:(NSSpeechBoundary)boundary;
- (void)continueSpeaking;

@property (readonly, getter=isSpeaking) BOOL speaking;
@property (assign) id<NSSpeechSynthesizerDelegate> delegate;
@property (readonly) NSSpeechSynthesizerVoiceName voice;
- (BOOL)setVoice:(NSSpeechSynthesizerVoiceName)voice;
@property float rate;
@property float volume;
@property BOOL usesFeedbackWindow;

- (id)objectForProperty:(NSSpeechPropertyKey)property error:(NSError **)error;
- (BOOL)setObject:(id)object forProperty:(NSSpeechPropertyKey)property error:(NSError **)error;
- (void)addSpeechDictionary:(NSDictionary *)speechDictionary;
- (NSString *)phonemesFromText:(NSString *)text;

+ (BOOL)isAnyApplicationSpeaking;
+ (NSSpeechSynthesizerVoiceName)defaultVoice;
+ (NSArray<NSSpeechSynthesizerVoiceName> *)availableVoices;
+ (NSDictionary<NSVoiceAttributeKey, id> *)attributesForVoice:(NSSpeechSynthesizerVoiceName)voice;

@end

@protocol NSSpeechSynthesizerDelegate <NSObject>
@optional
- (void)speechSynthesizer:(NSSpeechSynthesizer *)sender didFinishSpeaking:(BOOL)finishedSpeaking;
- (void)speechSynthesizer:(NSSpeechSynthesizer *)sender willSpeakWord:(NSRange)characterRange ofString:(NSString *)string;
- (void)speechSynthesizer:(NSSpeechSynthesizer *)sender willSpeakPhoneme:(short)phonemeOpcode;
- (void)speechSynthesizer:(NSSpeechSynthesizer *)sender didEncounterErrorAtIndex:(NSUInteger)characterIndex
                 ofString:(NSString *)string message:(NSString *)message;
- (void)speechSynthesizer:(NSSpeechSynthesizer *)sender didEncounterSyncMessage:(NSString *)message;
@end
