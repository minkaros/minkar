/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * decomment: a file without its C comments (and, with "r", without any
 * white space), on the standard output. The build runs it on each
 * header it installs: a header with nothing left is not installed.
 *
 * It does not know strings or characters: a comment marker inside one
 * starts a comment all the same. A "/" that ends the file is dropped,
 * and an unterminated comment runs to the end.
 *
 * Written for Minkar in a clean room, from the build's use of it
 * (makedefs/MakeInc.rule) and from what the tool it replaces printed for
 * each input, measured case by case.
 */

#include <ctype.h>
#include <stdio.h>
#include <string.h>

static int strip_space;

static void
emit(int c)
{
	if (strip_space && isspace(c))
		return;
	putchar(c);
}

int
main(int argc, char **argv)
{
	FILE *f;
	int c, next;

	if (argc < 2 || argc > 3 || (argc == 3 && strcmp(argv[2], "r") != 0)) {
		printf("usage: %s infile [r(emove whitespace)]\n", argv[0]);
		return 1;
	}
	strip_space = argc == 3;

	if ((f = fopen(argv[1], "r")) == NULL) {
		fprintf(stderr, "Error opening %s\n", argv[1]);
		perror("fopen");
		return 1;
	}

	while ((c = getc(f)) != EOF) {
		if (c != '/') {
			emit(c);
			continue;
		}
		next = getc(f);
		if (next == '*') {
			/* A block comment, up to its closing star and slash. */
			int prev = 0;

			while ((c = getc(f)) != EOF) {
				if (prev == '*' && c == '/')
					break;
				prev = c;
			}
			if (c == EOF)
				break;
		} else if (next == '/') {
			/* A line comment: the newline that ends it stays. */
			while ((c = getc(f)) != EOF && c != '\n')
				;
			if (c == EOF)
				break;
			emit(c);
		} else if (next == EOF) {
			break;
		} else {
			emit('/');
			ungetc(next, f);
		}
	}
	fclose(f);
	return 0;
}
