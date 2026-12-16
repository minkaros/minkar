/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Gate BC's keyboard (Tests/BC/bc-run.sh): keys typed into the session as
 * a user types them, through the event stream (CGEventPost at the HID
 * tap), to whatever app is in front.
 *
 *   bckeys KEY...
 *   bckeys titles PID    the titles of PID's windows on screen, one a line
 *   bckeys panel PID     the bounds of PID's panel on screen (a window above
 *                        the normal level, below the menu bar's): X Y W H
 *   bckeys click X Y [right]
 *                        a click of the left (or right) button at X, Y
 *                        (screen points, from the top left), as a user's
 *   bckeys status PID    the bounds of PID's item in the menu bar (a window
 *                        at the status level): X Y W H
 *
 * KEY is a key's name (return, esc, tab, space, delete, up, down, left,
 * right, f2, a..z, 0..9, comma, period, slash, minus), optionally after
 * modifiers joined with + (cmd+q, ctrl+f2, shift+cmd+s, alt+cmd+i), or
 * text:WORDS, typed a character at a time (letters, digits, space and
 * . , / - _). Each key goes down and up, with a short pause after it.
 */

#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

struct key {
	const char *name;
	CGKeyCode code;
};

/* The virtual key codes (ANSI layout). */
static const struct key keys[] = {
	{ "a", 0 }, { "s", 1 }, { "d", 2 }, { "f", 3 }, { "h", 4 }, { "g", 5 }, { "z", 6 },
	{ "x", 7 }, { "c", 8 }, { "v", 9 }, { "b", 11 }, { "q", 12 }, { "w", 13 }, { "e", 14 },
	{ "r", 15 }, { "y", 16 }, { "t", 17 }, { "1", 18 }, { "2", 19 }, { "3", 20 }, { "4", 21 },
	{ "6", 22 }, { "5", 23 }, { "equal", 24 }, { "9", 25 }, { "7", 26 }, { "minus", 27 },
	{ "8", 28 }, { "0", 29 }, { "o", 31 }, { "u", 32 }, { "i", 34 }, { "p", 35 },
	{ "return", 36 }, { "l", 37 }, { "j", 38 }, { "k", 40 }, { "semicolon", 41 },
	{ "comma", 43 }, { "slash", 44 }, { "n", 45 }, { "m", 46 }, { "period", 47 },
	{ "tab", 48 }, { "space", 49 }, { "delete", 51 }, { "esc", 53 }, { "f2", 120 },
	{ "home", 115 }, { "end", 119 }, { "left", 123 }, { "right", 124 }, { "down", 125 },
	{ "up", 126 },
};

static int
code_for(const char *name, CGKeyCode *code)
{
	for (size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); i++)
		if (strcmp(keys[i].name, name) == 0) {
			*code = keys[i].code;
			return 0;
		}
	return -1;
}

static void
press(CGKeyCode code, CGEventFlags flags, UniChar ch)
{
	for (int down = 1; down >= 0; down--) {
		CGEventRef e = CGEventCreateKeyboardEvent(NULL, code, down);
		CGEventSetFlags(e, flags);
		if (ch != 0)
			CGEventKeyboardSetUnicodeString(e, 1, &ch);
		CGEventPost(kCGHIDEventTap, e);
		CFRelease(e);
		usleep(30000);
	}
	usleep(120000);
}

static int
type_text(const char *text)
{
	for (const char *p = text; *p; p++) {
		char name[2] = { *p, 0 };
		CGKeyCode code;
		CGEventFlags flags = 0;

		if (*p >= 'A' && *p <= 'Z') {
			name[0] = (char)(*p - 'A' + 'a');
			flags = kCGEventFlagMaskShift;
		}
		const char *n = name;
		if (*p == ' ') n = "space";
		else if (*p == '.') n = "period";
		else if (*p == ',') n = "comma";
		else if (*p == '/') n = "slash";
		else if (*p == '-') n = "minus";
		else if (*p == '_') { n = "minus"; flags = kCGEventFlagMaskShift; }
		if (code_for(n, &code) != 0) {
			fprintf(stderr, "bckeys: cannot type '%c'\n", *p);
			return -1;
		}
		press(code, flags, (UniChar)*p);
	}
	return 0;
}

/* The window list (kCGWindowName), as an app's effect is checked: a page's
 * title in a browser's window. */
static int
titles(pid_t pid)
{
	CFArrayRef list = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID);

	if (list == NULL)
		return 1;
	for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
		CFDictionaryRef w = CFArrayGetValueAtIndex(list, i);
		CFNumberRef owner = CFDictionaryGetValue(w, kCGWindowOwnerPID);
		CFStringRef name = CFDictionaryGetValue(w, kCGWindowName);
		int p = 0;
		char text[1024];

		if (owner == NULL || !CFNumberGetValue(owner, kCFNumberIntType, &p) || p != pid || name == NULL)
			continue;
		if (CFStringGetCString(name, text, sizeof(text), kCFStringEncodingUTF8) && text[0] != '\0')
			printf("%s\n", text);
	}
	CFRelease(list);
	return 0;
}

/* The first of PID's windows on screen whose level is from LOW to HIGH:
 * above the normal level and below the menu bar's, a panel or an alert;
 * the status level, its item in the menu bar. */
static int
windowAt(pid_t pid, int low, int high)
{
	CFArrayRef list = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID);
	int found = 1;

	if (list == NULL)
		return 1;
	for (CFIndex i = 0; i < CFArrayGetCount(list) && found; i++) {
		CFDictionaryRef w = CFArrayGetValueAtIndex(list, i);
		CFNumberRef owner = CFDictionaryGetValue(w, kCGWindowOwnerPID);
		CFNumberRef layer = CFDictionaryGetValue(w, kCGWindowLayer);
		CFDictionaryRef bounds = CFDictionaryGetValue(w, kCGWindowBounds);
		int p = 0, l = 0;
		CGRect r;

		if (owner == NULL || layer == NULL || bounds == NULL ||
		    !CFNumberGetValue(owner, kCFNumberIntType, &p) || p != pid ||
		    !CFNumberGetValue(layer, kCFNumberIntType, &l) || l < low || l > high ||
		    !CGRectMakeWithDictionaryRepresentation(bounds, &r))
			continue;
		printf("%d %d %d %d\n", (int)r.origin.x, (int)r.origin.y, (int)r.size.width,
		    (int)r.size.height);
		found = 0;
	}
	CFRelease(list);
	return found;
}

/* A click at X, Y: the pointer moves there, the button goes down and up. */
static int
click(double x, double y, int right)
{
	CGPoint at = CGPointMake(x, y);
	CGEventType types[] = { kCGEventMouseMoved,
	    right ? kCGEventRightMouseDown : kCGEventLeftMouseDown,
	    right ? kCGEventRightMouseUp : kCGEventLeftMouseUp };

	for (int i = 0; i < 3; i++) {
		CGEventRef e = CGEventCreateMouseEvent(NULL, types[i], at,
		    right ? kCGMouseButtonRight : kCGMouseButtonLeft);

		if (e == NULL)
			return 1;
		CGEventPost(kCGHIDEventTap, e);
		CFRelease(e);
		usleep(100000);
	}
	return 0;
}

int
main(int argc, char *argv[])
{
	if (argc == 3 && strcmp(argv[1], "titles") == 0)
		return titles((pid_t)atoi(argv[2]));
	if (argc == 3 && strcmp(argv[1], "panel") == 0)
		return windowAt((pid_t)atoi(argv[2]), 1, 23);
	if (argc == 3 && strcmp(argv[1], "status") == 0)
		return windowAt((pid_t)atoi(argv[2]), 25, 25);
	if (argc == 4 && strcmp(argv[1], "click") == 0)
		return click(atof(argv[2]), atof(argv[3]), 0);
	if (argc == 5 && strcmp(argv[1], "click") == 0 && strcmp(argv[4], "right") == 0)
		return click(atof(argv[2]), atof(argv[3]), 1);
	if (argc < 2) {
		fprintf(stderr, "usage: bckeys KEY...\n");
		return 2;
	}
	for (int i = 1; i < argc; i++) {
		if (strncmp(argv[i], "text:", 5) == 0) {
			if (type_text(argv[i] + 5) != 0)
				return 1;
			continue;
		}
		char spec[64];
		strlcpy(spec, argv[i], sizeof(spec));
		CGEventFlags flags = 0;
		char *name = spec, *plus;
		while ((plus = strchr(name, '+')) != NULL) {
			*plus = '\0';
			if (strcmp(name, "cmd") == 0) flags |= kCGEventFlagMaskCommand;
			else if (strcmp(name, "shift") == 0) flags |= kCGEventFlagMaskShift;
			else if (strcmp(name, "alt") == 0) flags |= kCGEventFlagMaskAlternate;
			else if (strcmp(name, "ctrl") == 0) flags |= kCGEventFlagMaskControl;
			else {
				fprintf(stderr, "bckeys: no modifier %s\n", name);
				return 1;
			}
			name = plus + 1;
		}
		CGKeyCode code;
		if (code_for(name, &code) != 0) {
			fprintf(stderr, "bckeys: no key %s\n", name);
			return 1;
		}
		if (strcmp(name, "f2") == 0 || strcmp(name, "up") == 0 || strcmp(name, "down") == 0 ||
		    strcmp(name, "left") == 0 || strcmp(name, "right") == 0 || strcmp(name, "home") == 0 ||
		    strcmp(name, "end") == 0)
			flags |= kCGEventFlagMaskSecondaryFn;
		press(code, flags, 0);
	}
	return 0;
}
