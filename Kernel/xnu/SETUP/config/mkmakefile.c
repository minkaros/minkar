/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The component's Makefile: Makefile.template, with the configuration's
 * defines and make variables ahead of it, and its %OBJS, %CFILES,
 * %CXXFILES, %SFILES, %MACHDEP and %RULES lines replaced by the files
 * the configuration has, Makefile.<machine> and a rule for each file.
 * Also the reading of the files lists. Written for Minkar in a clean
 * room (see main.c).
 */

#include <ctype.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "config.h"

static struct file_list *files;

static FILE *
open_or_die(const char *name, const char *mode)
{
	FILE *fp = fopen(name, mode);

	if (fp == NULL) {
		perror(name);
		exit(1);
	}
	return fp;
}

static struct header *headers, **headers_tail = &headers;

static struct header *
header_named(const char *name)
{
	struct header *h;

	for (h = headers; h != NULL; h = h->h_next)
		if (eq(h->h_name, name))
			return h;
	h = calloc(1, sizeof(*h));
	h->h_name = ns(name);
	*headers_tail = h;
	headers_tail = &h->h_next;
	return h;
}

/* Reads one files list ("path standard" or "path optional name..."). */
static void
read_list(const char *name, struct file_list ***tailp)
{
	char line[4096], *p, *word;
	FILE *fp;

	fp = open_or_die(name, "r");
	while (fgets(line, sizeof(line), fp) != NULL) {
		struct file_list *fl, *first;
		char *words[64];
		int n = 0;

		/* A comment is a line that starts with "#". */
		for (p = line; *p == ' ' || *p == '\t'; p++)
			;
		if (*p == '#')
			continue;
		for (word = strtok(line, " \t\n"); word != NULL && n < 64;
		    word = strtok(NULL, " \t\n"))
			words[n++] = word;
		if (n == 0)
			continue;
		if (n < 2) {
			fprintf(stderr, "%s: No type for %s.\n", name, words[0]);
			exit(1);
		}
		if (!eq(words[1], "standard") && !eq(words[1], "optional")) {
			fprintf(stderr, "%s: %s must be optional or standard\n",
			    name, words[0]);
			exit(1);
		}
		if (eq(words[1], "standard") && n > 3) {
			fprintf(stderr, "%s: syntax error describing %s\n", name,
			    words[0]);
			exit(1);
		}
		if (eq(words[1], "optional") && n < 3) {
			fprintf(stderr, "%s: what is %s optional on?\n", name,
			    words[0]);
			exit(1);
		}

		fl = calloc(1, sizeof(*fl));
		fl->f_fn = ns(words[0]);
		fl->f_options = strncmp(words[0], "OPTIONS/", 8) == 0;
		fl->f_standard = eq(words[1], "standard");
		if (n > 2 && !fl->f_standard) {
			fl->f_needs = calloc((size_t)(n - 2), sizeof(char *));
			for (int i = 2; i < n; i++)
				fl->f_needs[fl->f_nneeds++] = ns(words[i]);
		}
		/*
		 * A standard line is a file of its own; an optional one adds
		 * to the file's earlier line, if it has one.
		 */
		fl->f_first = fl;
		if (!fl->f_options && !fl->f_standard)
			for (first = files; first != NULL; first = first->f_next)
				if (!first->f_options && eq(first->f_fn, fl->f_fn)) {
					fl->f_first = first;
					break;
				}
		**tailp = fl;
		*tailp = &fl->f_next;
	}
	fclose(fp);
}

/* An option set without a value: only these satisfy a line's needs. */
static struct opt *
plain_option(const char *name)
{
	struct opt *op;

	for (op = opt; op != NULL; op = op->op_next)
		if (op->op_value == NULL && strcasecmp(op->op_name, name) == 0)
			return op;
	return NULL;
}

int
device_count(const struct device *dp)
{
	return dp->d_slave == UNKNOWN ? 1 : dp->d_slave;
}

/*
 * One pass over the lines, in order. A line's first need gives a header
 * (an OPTIONS/ line: NAME 1 or 0, or N<NAME> for a device; another line:
 * N<NAME>, unless the name is an option not preceded by "not"). The
 * needs must all hold for the line to bring its file in: a name holds if
 * it is an option set without a value or a device, "not name" if it is no device. An option
 * set that an OPTIONS/ line has named counts as a device for the lines
 * after it. Another line for a file already in only gives its header.
 */
static void
evaluate(void)
{
	struct file_list *fl;
	struct header *optdevs = NULL;	/* options OPTIONS/ lines named */

	for (fl = files; fl != NULL; fl = fl->f_next) {
		const char *w;
		int i = 0, negate = 0, ok = 1;

		if (fl->f_nneeds > 0 && eq(fl->f_needs[0], "not")) {
			negate = 1;
			i = 1;
		}
		w = i < fl->f_nneeds ? fl->f_needs[i] : NULL;

		if (fl->f_options) {
			if (w != NULL) {
				struct header *h = header_named(w);

				h->h_option = 1;
				if (find_option(w) != NULL) {
					struct header *d = calloc(1, sizeof(*d));

					d->h_name = ns(w);
					d->h_next = optdevs;
					optdevs = d;
				}
			}
			continue;
		}
		if (fl->f_standard) {
			fl->f_first->f_included = 1;
			continue;
		}
		if (fl->f_first != fl && fl->f_first->f_included) {
			if (w != NULL)
				header_named(w);
			continue;
		}
		if (w != NULL && (negate || plain_option(w) == NULL))
			header_named(w);

		negate = 0;
		for (i = 0; i < fl->f_nneeds && ok; i++) {
			const char *need = fl->f_needs[i];

			if (eq(need, "not")) {
				negate = 1;
				continue;
			}
			if (negate) {
				struct header *d;

				ok = find_device(need) == NULL;
				for (d = optdevs; d != NULL && ok; d = d->h_next)
					if (eq(d->h_name, need))
						ok = 0;
			}
			else
				ok = plain_option(need) != NULL ||
				    find_device(need) != NULL;
			negate = 0;
		}
		if (ok)
			fl->f_first->f_included = 1;
	}
}

struct file_list *
source_files(void)
{
	static int done;
	struct file_list **tail = &files;
	char name[4096];

	if (done)
		return files;
	done = 1;
	snprintf(name, sizeof(name), "%s/files", config_directory);
	read_list(name, &tail);
	snprintf(name, sizeof(name), "%s/files.%s", config_directory,
	    machinename != NULL ? machinename : "(null)");
	read_list(name, &tail);
	evaluate();
	return files;
}

struct header *
option_headers(void)
{
	source_files();
	return headers;
}

int
option_has_header(const char *name)
{
	struct header *h;

	for (h = option_headers(); h != NULL; h = h->h_next)
		if (h->h_option && strcasecmp(h->h_name, name) == 0)
			return 1;
	return 0;
}

int
file_wanted(const struct file_list *fl)
{
	return !fl->f_options && fl->f_first == fl && fl->f_included;
}

/*
 * A file's kind is the last letter of its name: c (C), p (C++, .cpp) or
 * s (assembler) put it in CFILES, CXXFILES or SFILES; any other still
 * gets an object and a rule. The object and its dependency file are the
 * name without its directory, its last letter turned into o and d.
 */
static int
kind_of(const char *fn)
{
	size_t len = strlen(fn);

	return len > 0 ? (unsigned char)fn[len - 1] : 0;
}

static char *
with_last(const char *fn, int letter)
{
	const char *base = strrchr(fn, '/');
	char *o;
	size_t len;

	base = base != NULL ? base + 1 : fn;
	o = ns(base);
	len = strlen(o);
	if (len > 0)
		o[len - 1] = (char)letter;
	return o;
}

/* A file under "./" is named as it is, the others from $(SOURCE_DIR). */
static void
print_path(FILE *fp, const char *fn)
{
	if (strncmp(fn, "./", 2) == 0)
		fputs(fn, fp);
	else
		fprintf(fp, "$(SOURCE_DIR)/%s", fn);
}

/* name=obj obj ..., wrapped before column 72. */
static void
object_list(FILE *fp, const char *name, int which)
{
	struct file_list *fl;
	int pos;

	fprintf(fp, "%s=", name);
	pos = (int)strlen(name) + 1;
	for (fl = files; fl != NULL; fl = fl->f_next) {
		char *o;
		int len;

		if (fl->f_options || !file_wanted(fl))
			continue;
		if (which >= 0 && kind_of(fl->f_fn) != which)
			continue;
		o = with_last(fl->f_fn, 'o');
		len = (int)strlen(o);
		if (pos + len > 72) {
			fputs("\\\n\t", fp);
			pos = 8;
		}
		fprintf(fp, "%s ", o);
		pos += len + 1;
		free(o);
	}
	fputs("\n", fp);
}

/* name=\ followed by the files, one a line. */
static void
file_list_lines(FILE *fp, const char *name, int which)
{
	struct file_list *fl;
	int first = 1;

	fprintf(fp, "%s=", name);
	for (fl = files; fl != NULL; fl = fl->f_next) {
		if (fl->f_options || !file_wanted(fl) ||
		    kind_of(fl->f_fn) != which)
			continue;
		fputs(first ? "\\\n\t" : " \\\n\t", fp);
		print_path(fp, fl->f_fn);
		first = 0;
	}
	fputs(first ? "\n" : " \n", fp);
}

static void
copy_file(FILE *out, const char *name)
{
	FILE *in = open_or_die(name, "r");
	char buf[8192];
	size_t n;

	while ((n = fread(buf, 1, sizeof(buf), in)) > 0)
		fwrite(buf, 1, n, out);
	fclose(in);
}

static void
rules(FILE *fp)
{
	struct file_list *fl;

	for (fl = files; fl != NULL; fl = fl->f_next) {
		const char *fn, *slash;
		char *o, *d;
		char dir[4096];
		int k, r;

		if (fl->f_options || !file_wanted(fl))
			continue;
		k = kind_of(fl->f_fn);
		fn = strncmp(fl->f_fn, "./", 2) == 0 ? fl->f_fn + 2 : NULL;

		/* The directory, as the rules want it, with its slash. */
		if (fn != NULL) {
			slash = strrchr(fn, '/');
			snprintf(dir, sizeof(dir), "%.*s",
			    slash != NULL ? (int)(slash - fn + 1) : 0, fn);
		} else {
			slash = strrchr(fl->f_fn, '/');
			snprintf(dir, sizeof(dir), "$(SOURCE_DIR)/%.*s",
			    slash != NULL ? (int)(slash - fl->f_fn + 1) : 0,
			    fl->f_fn);
		}

		/* The rule set: the kind's letter, made capital by subtraction. */
		r = k - ('a' - 'A');
		o = with_last(fl->f_fn, 'o');
		d = with_last(fl->f_fn, 'd');

		fprintf(fp, "-include %s\n", d);
		fprintf(fp, "%s: ", o);
		if (fn != NULL)
			fputs(fn, fp);
		else
			print_path(fp, fl->f_fn);
		fputs("\n", fp);
		fprintf(fp, "\t${%c_RULE_0}\n", r);
		fprintf(fp, "\t${%c_RULE_1A}%s${%c_RULE_1B}\n", r, dir, r);
		fprintf(fp, "\t${%c_RULE_2}\n", r);
		if (k != 's') {
			fprintf(fp, "\t${%c_RULE_3}\n", r);
			fprintf(fp, "\t$(if ${%c_RULE_4A},${%c_RULE_4A}%s${%c_RULE_4B})\n",
			    r, r, dir, r);
		}
		free(o);
		free(d);
	}
}

void
makefile(void)
{
	char name[4096], line[8192];
	struct opt *op;
	FILE *in, *fp;

	source_files();
	snprintf(name, sizeof(name), "%s/Makefile.template", config_directory);
	in = open_or_die(name, "r");
	fp = open_or_die(path("Makefile"), "w");

	fprintf(fp, "SOURCE_DIR=%s\n", source_directory);
	fprintf(fp, "export CONFIG_DEFINES =");
	if (profiling)
		fprintf(fp, " -DGPROF");
	for (op = opt; op != NULL; op = op->op_next) {
		if (option_has_header(op->op_name))
			continue;
		if (op->op_value != NULL)
			fprintf(fp, " -D%s=\"%s\"", op->op_name, op->op_value);
		else
			fprintf(fp, " -D%s", op->op_name);
	}
	fputs("\n", fp);
	for (op = mkopt; op != NULL; op = op->op_next)
		fprintf(fp, "%s=%s\n", op->op_name,
		    op->op_value != NULL ? op->op_value : "");

	while (fgets(line, sizeof(line), in) != NULL) {
		if (line[0] != '%') {
			fputs(line, fp);
			continue;
		}
		if (strncmp(line, "%OBJS", 5) == 0) {
			object_list(fp, "OBJS", -1);
		} else if (strncmp(line, "%CFILES", 7) == 0) {
			file_list_lines(fp, "CFILES", 'c');
			object_list(fp, "COBJS", 'c');
		} else if (strncmp(line, "%CXXFILES", 9) == 0) {
			file_list_lines(fp, "CXXFILES", 'p');
			object_list(fp, "CXXOBJS", 'p');
		} else if (strncmp(line, "%SFILES", 7) == 0) {
			file_list_lines(fp, "SFILES", 's');
			object_list(fp, "SOBJS", 's');
		} else if (strncmp(line, "%MACHDEP", 8) == 0) {
			snprintf(name, sizeof(name), "%s/Makefile.%s",
			    config_directory,
			    machinename != NULL ? machinename : "(null)");
			copy_file(fp, name);
		} else if (strncmp(line, "%RULES", 6) == 0) {
			rules(fp);
		} else {
			fputs(line, fp);
		}
	}
	fclose(in);
	fclose(fp);
}
