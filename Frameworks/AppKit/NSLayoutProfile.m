/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

#import <AppKit/NSLayoutProfile.h>
#import <CoreFoundation/CoreFoundation.h>
#include <pthread.h>
#include <stdlib.h>
#include <stdio.h>
#include <os/log.h>

/* libdyld: the SDK version in the main executable's LC_BUILD_VERSION (or
   LC_VERSION_MIN_MACOSX), packed 0xMMMMmmpp; 0 when it has none. */
extern uint32_t dyld_get_program_sdk_version(void);

static int _profile = NSLayoutProfile25;
static pthread_once_t _profileOnce = PTHREAD_ONCE_INIT;

int _NSLayoutProfileForSDKVersion(uint32_t sdk) {
    uint32_t major = sdk >> 16;

    if(sdk == 0)
        return NSLayoutProfile25;	/* no version: the newest behavior */
    if(major <= 10)
        return NSLayoutProfile19;
    if(major <= 15)
        return NSLayoutProfile20;
    return NSLayoutProfile25;
}

static int forcedValue(int value) {
    if(value >= 25) return NSLayoutProfile25;
    if(value >= 20) return NSLayoutProfile20;
    if(value > 0) return NSLayoutProfile19;
    return 0;
}

static int forcedProfile(const char **from) {
    const char *env = getenv("MINKAR_LAYOUT_PROFILE");
    int value;

    if(env != NULL && (value = forcedValue(atoi(env))) != 0) {
        *from = "MINKAR_LAYOUT_PROFILE";
        return value;
    }
    CFPropertyListRef pref = CFPreferencesCopyAppValue(CFSTR("MinkarLayoutProfile"),
        kCFPreferencesCurrentApplication);
    value = 0;
    if(pref != NULL) {
        if(CFGetTypeID(pref) == CFNumberGetTypeID()) {
            int n = 0;
            CFNumberGetValue(pref, kCFNumberIntType, &n);
            value = forcedValue(n);
        } else if(CFGetTypeID(pref) == CFStringGetTypeID())
            value = forcedValue(CFStringGetIntValue(pref));
        CFRelease(pref);
    }
    if(value != 0)
        *from = "MinkarLayoutProfile";
    return value;
}

static void chooseProfile(void) {
    uint32_t sdk = dyld_get_program_sdk_version();
    const char *from = NULL;
    int forced = forcedProfile(&from);

    _profile = _NSLayoutProfileForSDKVersion(sdk);
    if(forced != 0) {
        os_log(OS_LOG_DEFAULT, "AppKit: layout profile %d forced by %s (the app's SDK %u.%u gives %d)",
            forced, from, sdk >> 16, (sdk >> 8) & 0xff, _profile);
        _profile = forced;
    }
}

int _NSLayoutProfileCurrent(void) {
    pthread_once(&_profileOnce, chooseProfile);
    return _profile;
}
