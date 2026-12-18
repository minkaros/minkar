/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSSpeechSynthesizer on eSpeak NG (/usr/libexec/espeak-ng, GPL-3.0),
 * run as a process of its own as say(1) runs it (the maintainer's choice,
 * 2026-11-23). The voices are eSpeak NG's languages (its --voices table);
 * a voice's identifier is org.minkar.speech.voice. and its language code,
 * and setVoice: also takes a voice's name or a language code.
 *
 * Speaking: eSpeak NG writes the speech as WAV, at the synthesizer's rate
 * (words per minute; eSpeak NG's default, 175) and volume (its amplitude,
 * 100 for 1.0), and afplay plays it. Each runs in a process group of its
 * own, so stopping kills it and pausing stops it (SIGSTOP) until
 * continueSpeaking (SIGCONT); both act at once, whatever the boundary.
 * startSpeakingString:toURL: has say write the file (AIFF, or WAV for a
 * .wav name). The delegate hears speechSynthesizer:didFinishSpeaking: on
 * the main queue; there are no word or phoneme callbacks.
 * isAnyApplicationSpeaking sees this process's synthesizers only.
 */

#import <AppKit/NSSpeechSynthesizer.h>
#import <Foundation/NSRaise.h>
#include <dispatch/dispatch.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

#define kESpeak "/usr/libexec/espeak-ng"
#define kAFPlay "/usr/bin/afplay"
#define kSay "/usr/bin/say"
static NSString *const kVoicePrefix = @"org.minkar.speech.voice.";

/* VLC 3.0.24 (modules/text_renderer/nsspeechsynthesizer.m, LGPL-2.1)
   reads a voice's name and language by these strings. */
NSString *const NSVoiceName = @"VoiceName";
NSString *const NSVoiceLanguage = @"VoiceLanguage";
/* MINKAR-INTERFACE-UNSOURCED: the strings; the documentation gives the
   names only. They hold their own names (decided 16 Dec 2026); see
   Docs/Licensing.md. */
NSString *const NSVoiceIdentifier = @"NSVoiceIdentifier";
NSString *const NSVoiceAge = @"NSVoiceAge";
NSString *const NSVoiceGender = @"NSVoiceGender";
NSString *const NSVoiceDemoText = @"NSVoiceDemoText";
NSString *const NSVoiceLocaleIdentifier = @"NSVoiceLocaleIdentifier";
NSString *const NSVoiceSupportedCharacters = @"NSVoiceSupportedCharacters";
NSString *const NSVoiceIndividuallySpokenCharacters = @"NSVoiceIndividuallySpokenCharacters";
NSString *const NSVoiceGenderNeuter = @"NSVoiceGenderNeuter";
NSString *const NSVoiceGenderMale = @"NSVoiceGenderMale";
NSString *const NSVoiceGenderFemale = @"NSVoiceGenderFemale";

/* A program's standard output, whole (nil if it cannot run). */
static NSData *captureOutput(const char *const argv[]) {
    int out[2];
    if (pipe(out) != 0)
        return nil;
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, out[1], 1);
    posix_spawn_file_actions_addclose(&actions, out[0]);
    posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0);
    pid_t pid;
    int failed = posix_spawn(&pid, argv[0], &actions, NULL, (char *const *)argv, environ);
    posix_spawn_file_actions_destroy(&actions);
    close(out[1]);
    if (failed != 0) {
        close(out[0]);
        return nil;
    }
    NSMutableData *data = [NSMutableData data];
    char buffer[4096];
    ssize_t got;
    while ((got = read(out[0], buffer, sizeof(buffer))) > 0 || (got < 0 && errno == EINTR))
        if (got > 0)
            [data appendBytes:buffer length:(NSUInteger)got];
    close(out[0]);
    int status;
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR)
        ;
    return data;
}

/* A sentence for each of the desktop's languages, as say's voices list. */
static NSString *demoText(NSString *language) {
    static NSDictionary *texts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        texts = [@{ @"es" : @"Hola, soy una voz en español.", @"en" : @"Hello, I am an English voice.",
                    @"fr" : @"Bonjour, je suis une voix française.", @"de" : @"Hallo, ich bin eine deutsche Stimme.",
                    @"it" : @"Ciao, sono una voce italiana.", @"pt" : @"Olá, eu sou uma voz em português." } retain];
    });
    return [language length] >= 2 ? texts[[language substringToIndex:2]] : nil;
}

/* eSpeak NG's language code as BCP 47 (en-us as en-US) and as a locale
   (en_US). */
static NSString *bcp47(NSString *code) {
    NSArray *parts = [code componentsSeparatedByString:@"-"];
    if ([parts count] < 2)
        return code;
    NSMutableArray *out = [NSMutableArray arrayWithObject:parts[0]];
    for (NSUInteger i = 1; i < [parts count]; i++) {
        NSString *p = parts[i];
        [out addObject:[p length] == 2 ? [p uppercaseString] : p];
    }
    return [out componentsJoinedByString:@"-"];
}

/* Each voice's attributes, in eSpeak NG's order (by its priority, then
   language), and the eSpeak NG language of each identifier. */
static NSArray *voiceTable(void) {
    static NSArray *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const char *argv[] = { kESpeak, "--voices", NULL };
        NSData *data = captureOutput(argv);
        NSString *text = data != nil ? [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease] : nil;
        NSMutableArray *voices = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
            char pty[8], language[32], ageGender[16], name[64];
            if (sscanf([line UTF8String], "%7s %31s %15s %63s", pty, language, ageGender, name) != 4 ||
                pty[0] < '0' || pty[0] > '9')
                continue;
            NSString *code = [NSString stringWithUTF8String:language];
            if (code == nil || [seen containsObject:code])
                continue;
            [seen addObject:code];
            NSString *voiceName = [[NSString stringWithUTF8String:name] stringByReplacingOccurrencesOfString:@"_"
                                                                                                  withString:@" "];
            NSString *tag = bcp47(code);
            NSMutableDictionary *v = [NSMutableDictionary dictionary];
            v[NSVoiceIdentifier] = [kVoicePrefix stringByAppendingString:code];
            v[NSVoiceName] = voiceName != nil ? voiceName : code;
            v[NSVoiceLanguage] = tag;
            v[NSVoiceLocaleIdentifier] = [tag stringByReplacingOccurrencesOfString:@"-" withString:@"_"];
            char *slash = strchr(ageGender, '/');
            char gender = slash != NULL ? slash[1] : '\0';
            v[NSVoiceGender] = gender == 'M' ? NSVoiceGenderMale : gender == 'F' ? NSVoiceGenderFemale : NSVoiceGenderNeuter;
            int age = atoi(ageGender);
            if (age > 0)
                v[NSVoiceAge] = @(age);
            NSString *demo = demoText(code);
            if (demo != nil)
                v[NSVoiceDemoText] = demo;
            [voices addObject:v];
        }
        table = [voices copy];
    });
    return table;
}

/* A voice by identifier, name or language code (en, en-us, en_US). */
static NSDictionary *voiceNamed(NSString *wanted) {
    if (wanted == nil)
        return nil;
    NSString *asCode = [[wanted stringByReplacingOccurrencesOfString:@"_" withString:@"-"] lowercaseString];
    for (NSDictionary *v in voiceTable())
        if ([v[NSVoiceIdentifier] isEqualToString:wanted] || [v[NSVoiceName] caseInsensitiveCompare:wanted] == NSOrderedSame ||
            [[v[NSVoiceLanguage] lowercaseString] isEqualToString:asCode])
            return v;
    return nil;
}

static NSString *languageOf(NSDictionary *voice) {
    return [voice[NSVoiceIdentifier] substringFromIndex:[kVoicePrefix length]];
}

/* One utterance: the process speaking it now, and whether it was
   stopped. Shared by the synthesizer and the thread that speaks. */
@interface NSSpeechUtterance : NSObject {
@public
    pthread_mutex_t _lock;
    pid_t _pid;
    BOOL _stopped, _paused;
}
@end

@implementation NSSpeechUtterance
- (instancetype)init {
    if ((self = [super init]) != nil)
        pthread_mutex_init(&_lock, NULL);
    return self;
}
- (void)dealloc {
    pthread_mutex_destroy(&_lock);
    [super dealloc];
}

/* Runs a program in a group of its own until it ends; NO if it failed or
   the utterance was stopped. */
- (BOOL)run:(const char *const[])argv {
    posix_spawnattr_t attr;
    posix_spawn_file_actions_t actions;
    posix_spawnattr_init(&attr);
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);
    posix_spawnattr_setpgroup(&attr, 0);
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0);
    pid_t pid = 0;
    pthread_mutex_lock(&_lock);
    int failed = _stopped ? ECANCELED : posix_spawn(&pid, argv[0], &actions, &attr, (char *const *)argv, environ);
    if (failed == 0) {
        _pid = pid;
        if (_paused)
            kill(-pid, SIGSTOP);
    }
    pthread_mutex_unlock(&_lock);
    posix_spawn_file_actions_destroy(&actions);
    posix_spawnattr_destroy(&attr);
    if (failed != 0)
        return NO;
    int status = 0;
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR)
        ;
    pthread_mutex_lock(&_lock);
    _pid = 0;
    BOOL stopped = _stopped;
    pthread_mutex_unlock(&_lock);
    return !stopped && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

- (void)signal:(int)sig stop:(BOOL)stop pause:(int)pause {
    pthread_mutex_lock(&_lock);
    if (stop)
        _stopped = YES;
    if (pause >= 0)
        _paused = pause != 0;
    if (_pid != 0) {
        kill(-_pid, sig);
        if (stop)
            kill(-_pid, SIGCONT);
    }
    pthread_mutex_unlock(&_lock);
}
@end

static volatile int32_t speakingCount;

@implementation NSSpeechSynthesizer {
    NSDictionary *_voice;
    float _rate, _volume;
    BOOL _usesFeedbackWindow;
    id<NSSpeechSynthesizerDelegate> _delegate;
    NSSpeechUtterance *_current;
}

+ (BOOL)isAnyApplicationSpeaking {
    return __atomic_load_n(&speakingCount, __ATOMIC_SEQ_CST) > 0;
}

+ (NSArray *)availableVoices {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSDictionary *v in voiceTable())
        [ids addObject:v[NSVoiceIdentifier]];
    return ids;
}

+ (NSDictionary *)attributesForVoice:(NSString *)voice {
    return voiceNamed(voice);
}

/* The user's first preferred language that has a voice, else English,
   else the first voice. */
+ (NSString *)defaultVoice {
    for (NSString *language in [NSLocale preferredLanguages]) {
        NSDictionary *v = voiceNamed(language);
        if (v == nil && [language length] > 2)
            v = voiceNamed([language substringToIndex:2]);
        if (v != nil)
            return v[NSVoiceIdentifier];
    }
    NSDictionary *v = voiceNamed(@"en");
    if (v == nil)
        v = [voiceTable() firstObject];
    return v[NSVoiceIdentifier];
}

- (instancetype)init {
    return [self initWithVoice:nil];
}

- (instancetype)initWithVoice:(NSString *)voice {
    if ((self = [super init]) == nil)
        return nil;
    _rate = 175;
    _volume = 1;
    if (![self setVoice:voice]) {
        [self release];
        return nil;
    }
    return self;
}

- (void)dealloc {
    [self stopSpeaking];
    [_current release];
    [_voice release];
    [super dealloc];
}

- (NSString *)voice {
    return _voice[NSVoiceIdentifier];
}

- (BOOL)setVoice:(NSString *)voice {
    NSDictionary *v = voiceNamed(voice != nil ? voice : [NSSpeechSynthesizer defaultVoice]);
    if (v == nil)
        return NO;
    [_voice release];
    _voice = [v retain];
    return YES;
}

- (float)rate {
    return _rate;
}
- (void)setRate:(float)rate {
    if (rate > 0)
        _rate = rate;
}
- (float)volume {
    return _volume;
}
- (void)setVolume:(float)volume {
    _volume = volume < 0 ? 0 : volume > 1 ? 1 : volume;
}
- (BOOL)usesFeedbackWindow {
    return _usesFeedbackWindow;
}
- (void)setUsesFeedbackWindow:(BOOL)uses {
    _usesFeedbackWindow = uses;
}
- (id<NSSpeechSynthesizerDelegate>)delegate {
    return _delegate;
}
- (void)setDelegate:(id<NSSpeechSynthesizerDelegate>)delegate {
    _delegate = delegate;
}

- (BOOL)isSpeaking {
    return _current != nil;
}

/* The text in a file of its own, for eSpeak NG's and say's -f. */
static NSString *temporaryFile(NSString *suffix, NSData *contents) {
    NSString *pattern = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"speech-XXXXXX" stringByAppendingString:suffix]];
    char *path = strdup([pattern fileSystemRepresentation]);
    int fd = mkstemps(path, (int)[suffix length]);
    if (fd < 0) {
        free(path);
        return nil;
    }
    if (contents != nil)
        (void)write(fd, [contents bytes], [contents length]);
    close(fd);
    NSString *result = [NSString stringWithUTF8String:path];
    free(path);
    return result;
}

- (BOOL)speak:(NSString *)string to:(NSURL *)url {
    [self stopSpeaking];
    NSString *textFile = temporaryFile(@".txt", [string dataUsingEncoding:NSUTF8StringEncoding]);
    if (textFile == nil || _voice == nil)
        return NO;
    NSString *wavFile = url == nil ? temporaryFile(@".wav", nil) : nil;
    if (url == nil && wavFile == nil) {
        unlink([textFile fileSystemRepresentation]);
        return NO;
    }
    NSSpeechUtterance *utterance = [[NSSpeechUtterance alloc] init];
    _current = utterance;
    __atomic_add_fetch(&speakingCount, 1, __ATOMIC_SEQ_CST);

    NSString *language = languageOf(_voice);
    NSString *rate = [NSString stringWithFormat:@"%d", (int)(_rate + 0.5f)];
    NSString *amplitude = [NSString stringWithFormat:@"%d", (int)(_volume * 100 + 0.5f)];
    NSString *path = [url path];
    /* The blocks keep self and these objects while the utterance runs. */
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL done;
        if (path != nil) {
            const char *say[] = { kSay, "-v", [language UTF8String], "-r", [rate UTF8String], "-o",
                                  [path fileSystemRepresentation], "-f", [textFile fileSystemRepresentation], NULL };
            done = [utterance run:say];
        } else {
            const char *speak[] = { kESpeak, "-v", [language UTF8String], "-s", [rate UTF8String], "-a",
                                    [amplitude UTF8String], "-w", [wavFile fileSystemRepresentation], "-f",
                                    [textFile fileSystemRepresentation], NULL };
            const char *play[] = { kAFPlay, [wavFile fileSystemRepresentation], NULL };
            done = [utterance run:speak] && [utterance run:play];
            unlink([wavFile fileSystemRepresentation]);
        }
        unlink([textFile fileSystemRepresentation]);
        dispatch_async(dispatch_get_main_queue(), ^{
            [self utterance:utterance finished:done];
        });
    });
    return YES;
}

- (void)utterance:(NSSpeechUtterance *)utterance finished:(BOOL)done {
    __atomic_sub_fetch(&speakingCount, 1, __ATOMIC_SEQ_CST);
    if (_current == utterance) {
        _current = nil;
        [utterance release];
    }
    if ([_delegate respondsToSelector:@selector(speechSynthesizer:didFinishSpeaking:)])
        [_delegate speechSynthesizer:self didFinishSpeaking:done];
}

- (BOOL)startSpeakingString:(NSString *)string {
    return [self speak:string to:nil];
}

- (BOOL)startSpeakingString:(NSString *)string toURL:(NSURL *)url {
    if (url == nil || ![url isFileURL])
        return NO;
    return [self speak:string to:url];
}

/* The utterance is dropped here; its thread still tells the delegate. */
- (void)stopSpeaking {
    if (_current == nil)
        return;
    [_current signal:SIGTERM stop:YES pause:-1];
    [_current release];
    _current = nil;
}

- (void)stopSpeakingAtBoundary:(NSSpeechBoundary)boundary {
    [self stopSpeaking];
}

- (void)pauseSpeakingAtBoundary:(NSSpeechBoundary)boundary {
    [_current signal:SIGSTOP stop:NO pause:1];
}

- (void)continueSpeaking {
    [_current signal:SIGCONT stop:NO pause:0];
}

- (id)objectForProperty:(NSString *)property error:(NSError **)error {
    NSUnimplementedMethod();
    return nil;
}

- (BOOL)setObject:(id)object forProperty:(NSString *)property error:(NSError **)error {
    NSUnimplementedMethod();
    return NO;
}

- (void)addSpeechDictionary:(NSDictionary *)speechDictionary {
    NSUnimplementedMethod();
}

- (NSString *)phonemesFromText:(NSString *)text {
    NSUnimplementedMethod();
    return nil;
}

@end
