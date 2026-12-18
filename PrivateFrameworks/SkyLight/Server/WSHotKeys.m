/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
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

/*
 * Symbolic hotkeys (WindowServer plan, WS4a): as on the reference
 * platform, the server recognizes the system-wide shortcuts and sends
 * each one to its owner instead of delivering it as a key event:
 * Command-Tab to the Dock (which draws the app switcher), Command-Option-
 * Escape to loginwindow, Control-F2 and Command-` to the front app's
 * AppKit, the screenshots and the input sources to SystemUIServer, Option-
 * Command-D to the Dock. Numbered as the reference numbers them, with its
 * defaults; changed by /Library/Preferences/com.apple.symbolichotkeys.plist
 * at start and by the session's user (SLSSetSymbolicHotKey). The app
 * switcher and Force Quit (1-3) are fixed, as there.
 *
 * Applications' own hotkeys (Carbon's RegisterEventHotKey, through
 * SLSRegisterAppHotKey): a key and modifiers a connection registers under
 * an identifier of its own. They are kept per connection, forgotten when
 * it closes, and one key and modifiers belong to one connection at a time
 * (another one's registration is refused). The symbolic hotkeys are
 * looked at first: an enabled one with the same key and modifiers takes
 * the key. Otherwise the registered one is sent to its connection as
 * kSLSEventAppHotKey (clickCount 1) and, when the key goes up, again
 * (clickCount 0); neither the key down, its repeats nor its up reach the
 * key window. No event tap is involved: an application only hears its own
 * keys. Why each choice: the Carbon Event Manager Reference says a hot key
 * sends kEventHotKeyPressed when pressed and kEventHotKeyReleased when
 * released to the target given; the rest (the error for a key another
 * application has, the order after the symbolic hotkeys, no repeats) is
 * the maintainer's decision of 17 Dec 2026 or Minkar's own (only the
 * tree's Carbon and AppKit see this interface).
 */

#import <CoreFoundation/CoreFoundation.h>

#include <pthread.h>
#include <string.h>
#import "WSServer.h"
#import "WSConnection.h"
#import "WSWindowList.h"
#import "WSEvents.h"
#import "WindowServerServer.h"

#define kModifierMask	(WSModifierShift | WSModifierControl | WSModifierOption | \
			    WSModifierCommand)
/* NSEventModifierFlags (WSKeymap.h's values). */
enum {
	WSModifierShift		= 1 << 17,
	WSModifierControl	= 1 << 18,
	WSModifierOption	= 1 << 19,
	WSModifierCommand	= 1 << 20,
};

typedef struct {
	uint16_t keyCode;
	uint32_t modifiers;
	BOOL enabled;
	BOOL frontApp;		/* owned by the front app, not claimed */
	BOOL known;		/* a hotkey the system has (the others are ignored) */
} WSHotKey;

/* Indexed by hotkey number (0 unused), with the reference's defaults. Key
 * codes: Tab 48, Escape 53, F2 120, ` 50, 3 20, 4 21, 5 23, D 2, Space 49. */
static WSHotKey hotKeys[kSLSMaxSymbolicHotKeys + 1] = {
	[kSLSHotKeyAppSwitcher]		= { 48, WSModifierCommand, YES, NO, YES },
	[kSLSHotKeyAppSwitcherBackward]	= { 48, WSModifierCommand | WSModifierShift, YES, NO, YES },
	[kSLSHotKeyForceQuit]		= { 53, WSModifierCommand | WSModifierOption, YES, NO, YES },
	[kSLSHotKeyMenuBarFocus]	= { 120, WSModifierControl, YES, YES, YES },
	[kSLSHotKeyNextWindow]		= { 50, WSModifierCommand, YES, YES, YES },
	[kSLSHotKeyScreenshot]		= { 20, WSModifierCommand | WSModifierShift, YES, NO, YES },
	[kSLSHotKeyScreenshotToClipboard] = { 20, WSModifierCommand | WSModifierShift | WSModifierControl, YES, NO, YES },
	[kSLSHotKeyScreenshotArea]	= { 21, WSModifierCommand | WSModifierShift, YES, NO, YES },
	[kSLSHotKeyScreenshotAreaToClipboard] = { 21, WSModifierCommand | WSModifierShift | WSModifierControl, YES, NO, YES },
	[kSLSHotKeyScreenshotUI]	= { 23, WSModifierCommand | WSModifierShift, YES, NO, YES },
	[kSLSHotKeyDockHiding]		= { 2, WSModifierCommand | WSModifierOption, YES, NO, YES },
	[kSLSHotKeyPreviousInputSource]	= { 49, WSModifierControl, YES, NO, YES },
	[kSLSHotKeyNextInputSource]	= { 49, WSModifierControl | WSModifierOption, YES, NO, YES },
	/* No key matches them (0xFFFF): the sound keys send them. */
	[kSLSHotKeyVolumeUp]		= { 0xFFFF, 0, YES, NO, YES },
	[kSLSHotKeyVolumeDown]		= { 0xFFFF, 0, YES, NO, YES },
	[kSLSHotKeyVolumeMute]		= { 0xFFFF, 0, YES, NO, YES },
};

/* The fixed ones, not changed by a preference or a user. */
static BOOL
fixed(uint32_t n)
{
	return n == kSLSHotKeyAppSwitcher || n == kSLSHotKeyAppSwitcherBackward || n == kSLSHotKeyForceQuit ||
	    n == kSLSHotKeyVolumeUp || n == kSLSHotKeyVolumeDown || n == kSLSHotKeyVolumeMute;
}
/* The computer's: the defaults with /Library/Preferences' changes. */
static WSHotKey computerHotKeys[kSLSMaxSymbolicHotKeys + 1];
static __weak WSConnection *owners[kSLSMaxSymbolicHotKeys + 1];
/* The table and its owners: claimed on the IPC queue, read by input. */
static pthread_mutex_t hotKeysLock = PTHREAD_MUTEX_INITIALIZER;
/* The key of the last hotkey sent: its key up is not delivered either. */
static int32_t swallowedKeyCode = -1;

/* An application's hotkey. */
@interface WSAppHotKey : NSObject {
@public
	__weak WSConnection *owner;
	uint32_t identifier;
	uint16_t keyCode;
	uint32_t modifiers;
}
@end

@implementation WSAppHotKey
@end

/* Every connection's, under hotKeysLock. */
static NSMutableArray<WSAppHotKey *> *appHotKeys;
/* The application hotkey whose key is down (input queue): its up goes to
 * it too. */
static WSAppHotKey *appHotKeyDown;

static NSString *const kPreferencesPath = @"/Library/Preferences/com.apple.symbolichotkeys.plist";

void
WSHotKeysStart(void)
{
	pthread_mutex_lock(&hotKeysLock);
	appHotKeys = [NSMutableArray array];
	pthread_mutex_unlock(&hotKeysLock);

	NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:kPreferencesPath];
	NSDictionary *table = prefs[@"AppleSymbolicHotKeys"];
	unsigned changed = 0;

	if (![table isKindOfClass:[NSDictionary class]]) {
		memcpy(computerHotKeys, hotKeys, sizeof(hotKeys));
		return;
	}
	for (uint32_t n = 1; n <= kSLSMaxSymbolicHotKeys; n++) {
		NSDictionary *entry = table[[NSString stringWithFormat:@"%u", n]];
		if (![entry isKindOfClass:[NSDictionary class]] || !hotKeys[n].known || fixed(n))
			continue;
		if ([entry[@"enabled"] respondsToSelector:@selector(boolValue)])
			hotKeys[n].enabled = [entry[@"enabled"] boolValue];
		NSArray *parameters = entry[@"value"][@"parameters"];
		if ([parameters isKindOfClass:[NSArray class]] && parameters.count >= 3) {
			hotKeys[n].keyCode = (uint16_t)[parameters[1] unsignedIntValue];
			hotKeys[n].modifiers = [parameters[2] unsignedIntValue] & kModifierMask;
		}
		changed++;
	}
	memcpy(computerHotKeys, hotKeys, sizeof(hotKeys));
	fprintf(stderr, "WindowServer: %u symbolic hotkey(s) from %s\n", changed,
	    kPreferencesPath.UTF8String);
}

/* An application hotkey's event for its connection (input queue). */
static void
sendAppHotKey(WSAppHotKey *k, const SLSEvent *e, BOOL down)
{
	WSConnection *owner = k->owner;

	if (owner == nil)
		return;
	SLSEvent hot = *e;
	hot.type = kSLSEventAppHotKey;
	hot.window = 0;
	hot.buttonNumber = k->identifier;
	hot.keyCode = k->keyCode;
	hot.flags = k->modifiers;
	hot.clickCount = down ? 1 : 0;
	hot.isRepeat = 0;
	WSEventsEnqueue(owner, &hot);
}

/* The application hotkey with this key and modifiers, or nil (under
 * hotKeysLock). */
static WSAppHotKey *
findAppHotKey(uint16_t keyCode, uint32_t modifiers)
{
	for (WSAppHotKey *k in appHotKeys)
		if (k->keyCode == keyCode && k->modifiers == modifiers && k->owner != nil)
			return k;
	return nil;
}

/* Input queue. */
BOOL
WSHotKeysHandle(const SLSEvent *e, WSConnection *keyOwner, SLSWindowID keyWindow,
    WSConnection *front)
{
	if (e->type == kSLSEventKeyUp && e->keyCode == swallowedKeyCode) {
		swallowedKeyCode = -1;
		WSAppHotKey *down = appHotKeyDown;
		appHotKeyDown = nil;
		if (down != nil)
			sendAppHotKey(down, e, NO);
		return YES;
	}
	if (e->type != kSLSEventKeyDown)
		return NO;
	/* A repeat of an application hotkey's key (a posted one: the server
	 * does not repeat a key it did not deliver) is not sent again. */
	if (e->isRepeat && appHotKeyDown != nil && e->keyCode == swallowedKeyCode)
		return YES;
	pthread_mutex_lock(&hotKeysLock);
	for (uint32_t n = 1; n <= kSLSMaxSymbolicHotKeys; n++) {
		WSHotKey *h = &hotKeys[n];
		if (!h->known || !h->enabled || h->keyCode != e->keyCode ||
		    (e->flags & kModifierMask) != h->modifiers)
			continue;
		SLSEvent hot = *e;
		hot.type = kSLSEventSymbolicHotKey;
		hot.buttonNumber = n;
		swallowedKeyCode = e->keyCode;
		/* The front app's hotkeys go to the key window, or the front app
		 * with none (a capture's shielding window first). */
		WSConnection *owner = h->frontApp ? (keyOwner != nil ? keyOwner : front) : owners[n];
		pthread_mutex_unlock(&hotKeysLock);
		if (owner != nil) {
			hot.window = h->frontApp ? keyWindow : 0;
			WSEventsEnqueue(owner, &hot);
		}
		return YES;
	}
	/* Then the applications' own. */
	WSAppHotKey *k = findAppHotKey(e->keyCode, e->flags & kModifierMask);
	pthread_mutex_unlock(&hotKeysLock);
	if (k == nil)
		return NO;
	swallowedKeyCode = e->keyCode;
	appHotKeyDown = k;
	sendAppHotKey(k, e, YES);
	return YES;
}

/* IPC queue: a closed connection's hotkeys go, so another application may
 * register their keys at once. */
void
WSHotKeysConnectionDied(WSConnection *c)
{
	unsigned n = 0;

	pthread_mutex_lock(&hotKeysLock);
	for (NSUInteger i = appHotKeys.count; i > 0; i--) {
		WSAppHotKey *k = appHotKeys[i - 1];
		WSConnection *owner = k->owner;
		if (owner == c || owner == nil) {
			[appHotKeys removeObjectAtIndex:i - 1];
			n++;
		}
	}
	pthread_mutex_unlock(&hotKeysLock);
	if (n != 0)
		fprintf(stderr, "WindowServer: connection %d: %u application hotkey(s) released\n",
		    c.connectionID, n);
}

/* A key that is no key (the keyboard's sound keys): the hotkey sent to
 * its owner, with the modifiers held (Shift: no feedback sound; Shift-
 * Option: quarter steps, as on the reference). */
void
WSHotKeysSystemKey(uint32_t hotkey, uint32_t flags)
{
	if (hotkey == 0 || hotkey > kSLSMaxSymbolicHotKeys)
		return;
	pthread_mutex_lock(&hotKeysLock);
	WSConnection *owner = owners[hotkey];
	pthread_mutex_unlock(&hotKeysLock);
	if (owner == nil)
		return;
	SLSEvent hot;
	memset(&hot, 0, sizeof(hot));
	hot.type = kSLSEventSymbolicHotKey;
	hot.buttonNumber = hotkey;
	hot.flags = flags & kModifierMask;
	hot.timestamp = WSNanoseconds();
	WSEventsEnqueue(owner, &hot);
}

/* ---- Routines ---- */

kern_return_t
wss_hotkey_claim(mach_port_t server, audit_token_t token, uint32_t hotkey, int32_t claim,
    int32_t *result)
{
	WSConnection *c = [WSConnection connectionForToken:token];

	if (c == nil)
		*result = kSLSErrorInvalidConnection;
	else if (hotkey == 0 || hotkey > kSLSMaxSymbolicHotKeys || !hotKeys[hotkey].known || hotKeys[hotkey].frontApp)
		*result = kSLSErrorIllegalArgument;
	else if (!WSMayControlInput(c))
		*result = kSLSErrorCannotComplete;	/* SHORTCUT(M5): the built-in policy */
	else if (claim) {
		pthread_mutex_lock(&hotKeysLock);
		owners[hotkey] = c;
		pthread_mutex_unlock(&hotKeysLock);
		*result = kSLSErrorSuccess;
	} else {
		pthread_mutex_lock(&hotKeysLock);
		if (owners[hotkey] == c)
			owners[hotkey] = nil;
		pthread_mutex_unlock(&hotKeysLock);
		*result = kSLSErrorSuccess;
	}
	return KERN_SUCCESS;
}

kern_return_t
wss_hotkey_get(mach_port_t server, uint32_t hotkey, int32_t *result, uint32_t *keycode,
    uint32_t *modifiers, int32_t *enabled)
{
	*keycode = 0;
	*modifiers = 0;
	*enabled = 0;
	if (hotkey == 0 || hotkey > kSLSMaxSymbolicHotKeys || !hotKeys[hotkey].known) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	*keycode = hotKeys[hotkey].keyCode;
	*modifiers = hotKeys[hotkey].modifiers;
	*enabled = hotKeys[hotkey].enabled;
	*result = kSLSErrorSuccess;
	return KERN_SUCCESS;
}

/* The session's user's own key for a hotkey (System Preferences'
 * Keyboard Shortcuts); the fixed ones stay. */
kern_return_t
wss_hotkey_set(mach_port_t server, audit_token_t token, uint32_t hotkey, uint32_t keycode,
    uint32_t modifiers, int32_t enabled, int32_t *result)
{
	WSConnection *c = [WSConnection connectionForToken:token];

	if (c == nil)
		*result = kSLSErrorInvalidConnection;
	else if (hotkey > kSLSMaxSymbolicHotKeys || (hotkey != 0 && (!hotKeys[hotkey].known || fixed(hotkey))))
		*result = kSLSErrorIllegalArgument;
	else if (!WSMayControlInput(c))
		*result = kSLSErrorCannotComplete;
	else if (hotkey == 0) {
		pthread_mutex_lock(&hotKeysLock);
		memcpy(hotKeys, computerHotKeys, sizeof(hotKeys));
		pthread_mutex_unlock(&hotKeysLock);
		*result = kSLSErrorSuccess;
	} else {
		pthread_mutex_lock(&hotKeysLock);
		hotKeys[hotkey].keyCode = (uint16_t)keycode;
		hotKeys[hotkey].modifiers = modifiers & kModifierMask;
		hotKeys[hotkey].enabled = enabled != 0;
		pthread_mutex_unlock(&hotKeysLock);
		*result = kSLSErrorSuccess;
	}
	return KERN_SUCCESS;
}

kern_return_t
wss_app_hotkey_register(mach_port_t server, audit_token_t token, uint32_t keycode,
    uint32_t modifiers, uint32_t identifier, int32_t *result)
{
	WSConnection *c = [WSConnection connectionForToken:token];
	uint32_t mods = modifiers & kModifierMask;
	unsigned mine = 0;

	if (c == nil) {
		*result = kSLSErrorInvalidConnection;
		return KERN_SUCCESS;
	}
	/* Key codes are a byte's (the keymap's, WSKeymap.h); 0xFFFF is the
	 * symbolic hotkeys' "no key". */
	if (keycode > 0xFF) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	pthread_mutex_lock(&hotKeysLock);
	WSAppHotKey *taken = findAppHotKey((uint16_t)keycode, mods);
	for (WSAppHotKey *k in appHotKeys)
		if (k->owner == c) {
			mine++;
			if (k->identifier == identifier)
				taken = k;
		}
	if (taken != nil)
		*result = taken->owner == c ? kSLSErrorIllegalArgument : kSLSErrorCannotComplete;
	else if (mine >= kSLSMaxAppHotKeys)
		*result = kSLSErrorRangeCheck;
	else {
		WSAppHotKey *k = [[WSAppHotKey alloc] init];
		k->owner = c;
		k->identifier = identifier;
		k->keyCode = (uint16_t)keycode;
		k->modifiers = mods;
		[appHotKeys addObject:k];
		*result = kSLSErrorSuccess;
	}
	pthread_mutex_unlock(&hotKeysLock);
	return KERN_SUCCESS;
}

kern_return_t
wss_app_hotkey_unregister(mach_port_t server, audit_token_t token, uint32_t identifier,
    int32_t *result)
{
	WSConnection *c = [WSConnection connectionForToken:token];

	if (c == nil) {
		*result = kSLSErrorInvalidConnection;
		return KERN_SUCCESS;
	}
	*result = kSLSErrorIllegalArgument;
	pthread_mutex_lock(&hotKeysLock);
	for (NSUInteger i = 0; i < appHotKeys.count; i++) {
		WSAppHotKey *k = appHotKeys[i];
		if (k->owner == c && k->identifier == identifier) {
			[appHotKeys removeObjectAtIndex:i];
			*result = kSLSErrorSuccess;
			break;
		}
	}
	pthread_mutex_unlock(&hotKeysLock);
	return KERN_SUCCESS;
}
