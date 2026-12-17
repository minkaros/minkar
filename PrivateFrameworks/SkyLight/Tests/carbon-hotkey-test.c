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
 * carbon-hotkey-test [ID]: an application's global hot key from end to
 * end, as an app registers one: RegisterEventHotKey for Control-Option-
 * Command-H with the EventHotKeyID {'MkHK', ID} (1 by default) on the
 * application's target, a handler for kEventHotKeyPressed and
 * kEventHotKeyReleased, and AppKit's run loop (AppKit receives the
 * window server's events and gives the hot key to Carbon). AppKit is
 * loaded at run time: this tool is built before it may link it.
 *
 * Prints "registered R" (R is RegisterEventHotKey's result; anything but
 * 0 ends it with status 2), then "hotkey pressed|released sig=MkHK id=N"
 * for each event. When /tmp/carbon-hotkey-test.unregister appears it
 * deletes it, calls UnregisterEventHotKey and prints "unregistered R".
 */

#include <Carbon/Carbon.h>
#include <dlfcn.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#define kKeyH	4	/* kVK_ANSI_H */
static const char *const kUnregisterPath = "/tmp/carbon-hotkey-test.unregister";
static EventHotKeyRef hotKey;

static OSStatus
handler(EventHandlerCallRef call, EventRef event, void *data)
{
	EventHotKeyID hk = { 0, 0 };

	(void)call;
	(void)data;
	if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL,
	    sizeof(hk), NULL, &hk) != noErr)
		return eventNotHandledErr;
	printf("hotkey %s sig=%c%c%c%c id=%u\n",
	    GetEventKind(event) == kEventHotKeyPressed ? "pressed" : "released",
	    (char)(hk.signature >> 24), (char)(hk.signature >> 16), (char)(hk.signature >> 8),
	    (char)hk.signature, (unsigned)hk.id);
	fflush(stdout);
	return noErr;
}

static void *
watchUnregister(void *arg)
{
	(void)arg;
	for (;;) {
		if (access(kUnregisterPath, F_OK) == 0) {
			unlink(kUnregisterPath);
			printf("unregistered %d\n", (int)UnregisterEventHotKey(hotKey));
			fflush(stdout);
		}
		usleep(100000);
	}
	return NULL;
}

int
main(int argc, char *argv[])
{
	EventTypeSpec kinds[] = {
		{ kEventClassKeyboard, kEventHotKeyPressed },
		{ kEventClassKeyboard, kEventHotKeyReleased },
	};
	EventHotKeyID hotKeyID = { 'MkHK', argc > 1 ? (UInt32)strtoul(argv[1], NULL, 0) : 1 };
	pthread_t thread;

	setvbuf(stdout, NULL, _IOLBF, 0);
	if (dlopen("/System/Library/Frameworks/AppKit.framework/AppKit", RTLD_NOW) == NULL) {
		printf("no AppKit: %s\n", dlerror());
		return 1;
	}
	id app = ((id (*)(id, SEL))objc_msgSend)((id)objc_getClass("NSApplication"),
	    sel_getUid("sharedApplication"));
	if (InstallApplicationEventHandler(handler, 2, kinds, NULL, NULL) != noErr)
		return 1;
	OSStatus r = RegisterEventHotKey(kKeyH, controlKey | optionKey | cmdKey, hotKeyID,
	    GetApplicationEventTarget(), 0, &hotKey);
	printf("registered %d\n", (int)r);
	if (r != noErr)
		return 2;
	unlink(kUnregisterPath);
	pthread_create(&thread, NULL, watchUnregister, NULL);
	((void (*)(id, SEL))objc_msgSend)(app, sel_getUid("run"));
	return 0;
}
