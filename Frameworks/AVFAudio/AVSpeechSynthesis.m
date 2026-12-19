/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See AVSpeechSynthesis.h. AppKit's NSSpeechSynthesizer does the
 * speaking; AppKit is loaded the first time a voice is listed or an
 * utterance spoken, so that a program that never speaks does not load it.
 * A synthesizer speaks its utterances one after another, telling its
 * delegate on the main queue.
 */

#import <AVFAudio/AVFAudio.h>
#include <dlfcn.h>
#include <objc/message.h>
#include <math.h>

const float AVSpeechUtteranceMinimumSpeechRate = 0.0f;
const float AVSpeechUtteranceMaximumSpeechRate = 1.0f;
const float AVSpeechUtteranceDefaultSpeechRate = 0.5f;

#define kAppKit "/System/Library/Frameworks/AppKit.framework/AppKit"

/* What is used of NSSpeechSynthesizer (AppKit's NSSpeechSynthesizer.h). */
@protocol AVFAudioNSSpeechSynthesizer <NSObject>
+ (NSArray<NSString *> *)availableVoices;
+ (NSDictionary<NSString *, id> *)attributesForVoice:(NSString *)voice;
+ (NSString *)defaultVoice;
- (instancetype)initWithVoice:(NSString *)voice;
- (void)setRate:(float)rate;
- (void)setVolume:(float)volume;
- (void)setDelegate:(id)delegate;
- (BOOL)startSpeakingString:(NSString *)string;
- (void)stopSpeaking;
- (void)pauseSpeakingAtBoundary:(NSInteger)boundary;
- (void)continueSpeaking;
@end

static Class speechClass(void) {
    static Class cls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cls = NSClassFromString(@"NSSpeechSynthesizer");
        if (cls == Nil && dlopen(kAppKit, RTLD_LAZY | RTLD_GLOBAL) != NULL)
            cls = NSClassFromString(@"NSSpeechSynthesizer");
        if (cls == Nil)
            NSLog(@"AVFAudio: AppKit's NSSpeechSynthesizer cannot be loaded: no speech");
    });
    return cls;
}

/* The attribute keys are AppKit's NSVoice* constants, read through
   dlsym so that this file does not link AppKit. */
static NSString *voiceKey(const char *symbol) {
    NSString *const *key = (NSString *const *)dlsym(RTLD_DEFAULT, symbol);
    return key != NULL ? *key : nil;
}

@implementation AVSpeechSynthesisVoice

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (instancetype)initWithAttributes:(NSDictionary<NSString *, id> *)attributes {
    NSString *identifier = attributes[voiceKey("NSVoiceIdentifier")];
    if (identifier == nil || (self = [super init]) == nil)
        return nil;
    _identifier = [identifier copy];
    _name = [attributes[voiceKey("NSVoiceName")] copy] ?: _identifier;
    _language = [attributes[voiceKey("NSVoiceLanguage")] copy] ?: @"";
    _quality = AVSpeechSynthesisVoiceQualityDefault;
    id gender = attributes[voiceKey("NSVoiceGender")];
    if ([gender isEqual:voiceKey("NSVoiceGenderMale")])
        _gender = AVSpeechSynthesisVoiceGenderMale;
    else if ([gender isEqual:voiceKey("NSVoiceGenderFemale")])
        _gender = AVSpeechSynthesisVoiceGenderFemale;
    else
        _gender = AVSpeechSynthesisVoiceGenderUnspecified;
    return self;
}

+ (NSArray<AVSpeechSynthesisVoice *> *)speechVoices {
    static NSArray *voices;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class<AVFAudioNSSpeechSynthesizer> cls = speechClass();
        NSMutableArray *list = [NSMutableArray array];
        for (NSString *identifier in [cls availableVoices]) {
            AVSpeechSynthesisVoice *voice = [[AVSpeechSynthesisVoice alloc] initWithAttributes:[cls attributesForVoice:identifier]];
            if (voice != nil)
                [list addObject:voice];
        }
        voices = [list copy];
    });
    return voices;
}

+ (NSString *)currentLanguageCode {
    NSString *language = [[NSLocale preferredLanguages] firstObject];
    return language ?: @"en-US";
}

/* A voice of the language (en-US), else one of its base language (en). */
+ (AVSpeechSynthesisVoice *)voiceWithLanguage:(NSString *)languageCode {
    NSString *wanted = [(languageCode ?: [self currentLanguageCode]) stringByReplacingOccurrencesOfString:@"_" withString:@"-"];
    NSString *base = [wanted componentsSeparatedByString:@"-"].firstObject;
    AVSpeechSynthesisVoice *fallback = nil;
    for (AVSpeechSynthesisVoice *voice in [self speechVoices]) {
        if ([voice.language caseInsensitiveCompare:wanted] == NSOrderedSame)
            return voice;
        if (fallback == nil && [[voice.language componentsSeparatedByString:@"-"].firstObject caseInsensitiveCompare:base] ==
                                   NSOrderedSame)
            fallback = voice;
    }
    return fallback;
}

+ (AVSpeechSynthesisVoice *)voiceWithIdentifier:(NSString *)identifier {
    for (AVSpeechSynthesisVoice *voice in [self speechVoices])
        if ([voice.identifier isEqualToString:identifier])
            return voice;
    return nil;
}

- (NSDictionary<NSString *, id> *)audioFileSettings {
    return @{};
}

- (BOOL)isEqual:(id)object {
    return [object isKindOfClass:[AVSpeechSynthesisVoice class]] &&
           [((AVSpeechSynthesisVoice *)object).identifier isEqualToString:_identifier];
}

- (NSUInteger)hash {
    return _identifier.hash;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"[AVSpeechSynthesisVoice %p] Language: %@, Name: %@, Identifier: %@", self, _language,
                                      _name, _identifier];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_identifier forKey:@"identifier"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *identifier = [coder decodeObjectOfClass:[NSString class] forKey:@"identifier"];
    return identifier != nil ? [AVSpeechSynthesisVoice voiceWithIdentifier:identifier] : nil;
}

@end

@implementation AVSpeechUtterance

+ (BOOL)supportsSecureCoding {
    return YES;
}

+ (instancetype)speechUtteranceWithString:(NSString *)string {
    return [[self alloc] initWithString:string];
}

- (instancetype)initWithString:(NSString *)string {
    if ((self = [super init]) != nil) {
        _speechString = [string copy];
        _rate = AVSpeechUtteranceDefaultSpeechRate;
        _pitchMultiplier = 1.0f;
        _volume = 1.0f;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    AVSpeechUtterance *copy = [[AVSpeechUtterance alloc] initWithString:_speechString];
    copy.voice = _voice;
    copy.rate = _rate;
    copy.pitchMultiplier = _pitchMultiplier;
    copy.volume = _volume;
    copy.preUtteranceDelay = _preUtteranceDelay;
    copy.postUtteranceDelay = _postUtteranceDelay;
    return copy;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_speechString forKey:@"speechString"];
    [coder encodeObject:_voice forKey:@"voice"];
    [coder encodeFloat:_rate forKey:@"rate"];
    [coder encodeFloat:_pitchMultiplier forKey:@"pitchMultiplier"];
    [coder encodeFloat:_volume forKey:@"volume"];
    [coder encodeDouble:_preUtteranceDelay forKey:@"preUtteranceDelay"];
    [coder encodeDouble:_postUtteranceDelay forKey:@"postUtteranceDelay"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self initWithString:[coder decodeObjectOfClass:[NSString class] forKey:@"speechString"] ?: @""]) == nil)
        return nil;
    _voice = [coder decodeObjectOfClass:[AVSpeechSynthesisVoice class] forKey:@"voice"];
    if ([coder containsValueForKey:@"rate"]) {
        _rate = [coder decodeFloatForKey:@"rate"];
        _pitchMultiplier = [coder decodeFloatForKey:@"pitchMultiplier"];
        _volume = [coder decodeFloatForKey:@"volume"];
        _preUtteranceDelay = [coder decodeDoubleForKey:@"preUtteranceDelay"];
        _postUtteranceDelay = [coder decodeDoubleForKey:@"postUtteranceDelay"];
    }
    return self;
}

@end

/* The rate in words per minute for NSSpeechSynthesizer: the default rate
   is its own default, 175, and each step of 0.5 halves or doubles it
   (Minkar's own scale; eSpeak NG keeps the result within its range). */
static float wordsPerMinute(float rate) {
    rate = rate < AVSpeechUtteranceMinimumSpeechRate ? AVSpeechUtteranceMinimumSpeechRate
           : rate > AVSpeechUtteranceMaximumSpeechRate ? AVSpeechUtteranceMaximumSpeechRate
                                                       : rate;
    return 175.0f * powf(4.0f, rate - AVSpeechUtteranceDefaultSpeechRate);
}

@interface AVSpeechSynthesizer ()
- (void)speechSynthesizer:(id)sender didFinishSpeaking:(BOOL)finishedSpeaking;
@end

@implementation AVSpeechSynthesizer {
    NSMutableArray<AVSpeechUtterance *> *_queue;
    AVSpeechUtterance *_current;
    id<AVFAudioNSSpeechSynthesizer> _engine;
    BOOL _stopping;
    NSUInteger _generation;
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _queue = [NSMutableArray array];
    return self;
}

- (void)dealloc {
    [_engine setDelegate:nil];
    [_engine stopSpeaking];
}

- (BOOL)isSpeaking {
    return _current != nil || _queue.count > 0;
}

- (void)tell:(SEL)selector utterance:(AVSpeechUtterance *)utterance {
    id<AVSpeechSynthesizerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:selector])
        ((void (*)(id, SEL, id, id))objc_msgSend)(delegate, selector, self, utterance);
}

- (void)speakUtterance:(AVSpeechUtterance *)utterance {
    if (utterance == nil)
        [NSException raise:NSInvalidArgumentException format:@"AVSpeechSynthesizer: no utterance"];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self->_queue addObject:utterance];
        if (self->_current == nil)
            [self speakNext];
    });
}

/* On the main queue: the next utterance, after its pre-utterance delay. */
- (void)speakNext {
    if (_current != nil || _queue.count == 0)
        return;
    AVSpeechUtterance *utterance = _queue.firstObject;
    [_queue removeObjectAtIndex:0];
    _current = utterance;
    NSUInteger generation = ++_generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(utterance.preUtteranceDelay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       if (self->_generation == generation && self->_current == utterance)
                           [self start:utterance];
                   });
}

- (void)start:(AVSpeechUtterance *)utterance {
    Class<AVFAudioNSSpeechSynthesizer> cls = speechClass();
    AVSpeechSynthesisVoice *voice = utterance.voice ?: [AVSpeechSynthesisVoice voiceWithLanguage:nil];
    id<AVFAudioNSSpeechSynthesizer> engine = cls != Nil ? [(id<AVFAudioNSSpeechSynthesizer>)[(id)cls alloc] initWithVoice:voice.identifier] : nil;
    [self tell:@selector(speechSynthesizer:didStartSpeechUtterance:) utterance:utterance];
    [engine setRate:wordsPerMinute(utterance.rate)];
    [engine setVolume:utterance.volume];
    [engine setDelegate:self];
    _engine = engine;
    _paused = NO;
    if (engine == nil || ![engine startSpeakingString:utterance.speechString])
        [self speechSynthesizer:engine didFinishSpeaking:NO];
}

/* NSSpeechSynthesizer's delegate, on the main queue. An utterance that
   was not spoken through (stopped, or the synthesizer failed) is
   cancelled; one that was is finished after its post-utterance delay. */
- (void)speechSynthesizer:(id)sender didFinishSpeaking:(BOOL)finishedSpeaking {
    AVSpeechUtterance *utterance = _current;
    if (sender != _engine || utterance == nil)
        return;
    [_engine setDelegate:nil];
    _engine = nil;
    _paused = NO;
    if (!finishedSpeaking) {
        if (!_stopping)
            NSLog(@"AVSpeechSynthesizer: the utterance could not be spoken");
        _current = nil;
        [self tell:@selector(speechSynthesizer:didCancelSpeechUtterance:) utterance:utterance];
        [self speakNext];
        return;
    }
    NSUInteger generation = _generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(utterance.postUtteranceDelay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       if (self->_generation != generation || self->_current != utterance)
                           return;
                       self->_current = nil;
                       [self tell:@selector(speechSynthesizer:didFinishSpeechUtterance:) utterance:utterance];
                       [self speakNext];
                   });
}

/* Stops at once (the synthesizer has no word boundary to wait for): the
   current utterance and those queued are cancelled. Must be called on
   the main queue, like the delegate's methods. */
- (BOOL)stopSpeakingAtBoundary:(AVSpeechBoundary)boundary {
    if (!self.isSpeaking)
        return NO;
    NSArray<AVSpeechUtterance *> *queued = [_queue copy];
    [_queue removeAllObjects];
    AVSpeechUtterance *current = _current;
    _generation++;
    if (_engine != nil) {
        _stopping = YES;
        [_engine stopSpeaking];
        [self speechSynthesizer:_engine didFinishSpeaking:NO];
        _stopping = NO;
    } else if (current != nil) {
        _current = nil;
        [self tell:@selector(speechSynthesizer:didCancelSpeechUtterance:) utterance:current];
    }
    for (AVSpeechUtterance *utterance in queued)
        [self tell:@selector(speechSynthesizer:didCancelSpeechUtterance:) utterance:utterance];
    return YES;
}

- (BOOL)pauseSpeakingAtBoundary:(AVSpeechBoundary)boundary {
    if (_engine == nil || _paused)
        return NO;
    [_engine pauseSpeakingAtBoundary:0];
    _paused = YES;
    [self tell:@selector(speechSynthesizer:didPauseSpeechUtterance:) utterance:_current];
    return YES;
}

- (BOOL)continueSpeaking {
    if (_engine == nil || !_paused)
        return NO;
    [_engine continueSpeaking];
    _paused = NO;
    [self tell:@selector(speechSynthesizer:didContinueSpeechUtterance:) utterance:_current];
    return YES;
}

@end
