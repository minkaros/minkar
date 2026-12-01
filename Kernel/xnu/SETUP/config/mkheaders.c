/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The option headers mkmakefile.c's reading of the files lists names:
 * name.h defines N<NAME> as the count of a pseudo-device of that name,
 * or, for the first need of an OPTIONS/ line, NAME as 1 or 0 (whether
 * the option is set), or else N<NAME> as 0. meta_features.h includes
 * them all. A header is written only when its contents change, so that
 * what includes it is not rebuilt for nothing. Written for Minkar in a
 * clean room (see main.c).
 */

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "config.h"

/* Writes path(name.h) with text, unless it already holds just that. */
static void
write_header(const char *file, const char *text)
{
	FILE *fp;
	size_t len = strlen(text), n;
	char *old;

	if ((fp = fopen(path(file), "r")) != NULL) {
		old = malloc(len + 2);
		n = fread(old, 1, len + 1, fp);
		fclose(fp);
		if (n == len && memcmp(old, text, len) == 0) {
			free(old);
			return;
		}
		free(old);
	}
	if ((fp = fopen(path(file), "w")) == NULL) {
		perror(path(file));
		exit(1);
	}
	fputs(text, fp);
	fclose(fp);
}

void
mkheaders(void)
{
	struct header *h;
	char text[1024], file[1024];
	char *meta;
	size_t metalen = 0;

	for (h = option_headers(); h != NULL; h = h->h_next) {
		struct device *dp = find_device(h->h_name);
		char *upper = toupper_dup(h->h_name);

		if (dp != NULL)
			snprintf(text, sizeof(text), "#define N%s %d\n", upper,
			    device_count(dp));
		else if (h->h_option)
			snprintf(text, sizeof(text), "#define %s %d\n", upper,
			    find_option(h->h_name) != NULL);
		else
			snprintf(text, sizeof(text), "#define N%s 0\n", upper);
		free(upper);
		snprintf(file, sizeof(file), "%s.h", h->h_name);
		write_header(file, text);
		metalen += strlen(h->h_name) + 16;
	}

	if (option_headers() == NULL)
		return;
	meta = malloc(metalen + 1);
	meta[0] = '\0';
	for (h = option_headers(); h != NULL; h = h->h_next) {
		strcat(meta, "#include <");
		strcat(meta, h->h_name);
		strcat(meta, ".h>\n");
	}
	write_header("meta_features.h", meta);
	free(meta);
}
