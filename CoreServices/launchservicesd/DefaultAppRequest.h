/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

/*
 * Asking the user before an application becomes the one that opens web
 * links (http, https) or web pages (HTML): AppKit's NSWorkspace sends the
 * request to the Default Application Agent (DefaultAppAgent/main.m), in
 * the user's session, which asks the user in a window of its own and
 * makes the change only when the user agrees. The asking application
 * cannot answer for the user: it only learns the outcome.
 *
 * An XPC pipe request (a dictionary):
 *   "kind"    "scheme" or "type"
 *   "value"   the scheme ("http", "https") or the type ("public.html")
 *   "app"     the path of the application to make the default
 * The reply: "status", one of the values below.
 */

#ifndef DEFAULT_APP_REQUEST_H
#define DEFAULT_APP_REQUEST_H

#define kDefaultAppAgentService	"org.minkar.launchservices.defaultappagent"

enum {
	kDefaultAppChanged	= 0,	/* the user agreed; the change is made */
	kDefaultAppDeclined	= 1,	/* the user declined, or did not answer */
	kDefaultAppInvalid	= 2,	/* not an application that opens it, or not a
					   request this agent asks about */
	kDefaultAppFailed	= 3,	/* agreed, and the change could not be saved */
};

#endif
