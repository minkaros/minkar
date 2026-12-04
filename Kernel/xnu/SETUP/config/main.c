/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * config [-c confdir] [-p] configfile
 *
 * Reads configfile (the output of doconf: options, makeoptions,
 * pseudo-device, machine, builddir, objectdir and sourcedir lines), then
 * the files lists and Makefile templates of confdir (default "."), and
 * writes into objectdir/builddir:
 *
 *   Makefile          the template, with its %OBJS, %LIBOBJS, %CFILES,
 *                     %CXXFILES, %SFILES, %MACHDEP and %RULES lines filled in
 *   meta_features.h   every option (NAME value, 1 when it has none) and
 *                     every pseudo-device count (NNAME count)
 *   <option>.h        one per OPTIONS/<option> entry of the files lists
 *   <device>.h        one per pseudo-device, with its count
 *   ioconf.c          pseudo_inits[], the pseudo-devices' init functions
 *
 * A file is only rewritten when its contents change. -p is accepted for
 * doconf's -profile and changes nothing: profiling is a kernel
 * configuration of the makedefs, not of config.
 */

#define _GNU_SOURCE		/* asprintf */

#include <errno.h>
#include <stdarg.h>
#include <strings.h>
#include <sys/stat.h>
#include <unistd.h>

#include "parser.h"
#include "config.h"

static char *outdir;

static void
usage(void)
{
	fprintf(stderr, "usage: config [-c confdir] [-p] configfile\n");
	exit(2);
}

void
fatal(const char *fmt, ...)
{
	va_list ap;

	fprintf(stderr, "config: ");
	va_start(ap, fmt);
	vfprintf(stderr, fmt, ap);
	va_end(ap);
	fprintf(stderr, "\n");
	exit(1);
}

/* The name of a file in the build directory. */
char *
path(const char *name)
{
	char *p;

	if (asprintf(&p, "%s/%s", outdir, name) < 0)
		fatal("out of memory");
	return p;
}

/* A name as a C macro: upper case, '-' and '.' as '_'. */
char *
upper(const char *name)
{
	char *s, *p;

	s = ns(name);
	for (p = s; *p != '\0'; p++) {
		if (*p >= 'a' && *p <= 'z')
			*p = (char)(*p - 'a' + 'A');
		else if (*p == '-' || *p == '.')
			*p = '_';
	}
	return s;
}

/* A pseudo-device's count; a line without one counts as 1. */
int
dev_count(const struct device *dp)
{
	return dp->d_slave == UNKNOWN || dp->d_slave < 0 ? 1 : dp->d_slave;
}

/* The pseudo-device of that name, whatever the case, or NULL. */
const struct device *
find_device(const char *name)
{
	struct device *dp;

	for (dp = dtab; dp != NULL; dp = dp->d_next)
		if (strcasecmp(dp->d_name, name) == 0)
			return dp;
	return NULL;
}

/*
 * Whether a name of the files lists is in the configuration: an option or a
 * pseudo-device of that name, whatever the case (the files lists write
 * options in lower case, the MASTER files in either).
 */
int
is_enabled(const char *name)
{
	struct opt *op;
	struct device *dp;

	for (op = opt; op != NULL; op = op->op_next)
		if (strcasecmp(op->op_name, name) == 0)
			return 1;
	for (dp = dtab; dp != NULL; dp = dp->d_next)
		if (strcasecmp(dp->d_name, name) == 0)
			return 1;
	return 0;
}

/* An option's value: the last one given, "1" when it has none, or NULL. */
const char *
option_value(const char *name)
{
	struct opt *op;
	const char *val = NULL;

	for (op = opt; op != NULL; op = op->op_next)
		if (strcasecmp(op->op_name, name) == 0)
			val = op->op_value != NULL ? op->op_value : "1";
	return val;
}

/*
 * Output files are written next to their final name and only replace it
 * when the contents differ, so that an unchanged configuration does not
 * rebuild the kernel.
 */
FILE *
open_output(const char *name, char **tmpp)
{
	FILE *fp;

	if (asprintf(tmpp, "%s.new", name) < 0)
		fatal("out of memory");
	if ((fp = fopen(*tmpp, "w")) == NULL)
		fatal("%s: %s", *tmpp, strerror(errno));
	return fp;
}

static int
same_contents(const char *a, const char *b)
{
	FILE *fa, *fb;
	int ca, cb, same = 0;

	if ((fa = fopen(a, "r")) == NULL)
		return 0;
	if ((fb = fopen(b, "r")) != NULL) {
		do {
			ca = getc(fa);
			cb = getc(fb);
		} while (ca == cb && ca != EOF);
		same = ca == cb;
		fclose(fb);
	}
	fclose(fa);
	return same;
}

int
close_output(FILE *fp, char *tmp, const char *name)
{
	if (ferror(fp) | fclose(fp))
		fatal("%s: write error", tmp);
	if (same_contents(tmp, name)) {
		unlink(tmp);
	} else if (rename(tmp, name) != 0) {
		fatal("%s: %s", name, strerror(errno));
	}
	free(tmp);
	return 0;
}

int
main(int argc, char **argv)
{
	const char *file;
	int ch;

	while ((ch = getopt(argc, argv, "c:p")) != -1) {
		switch (ch) {
		case 'c':
			config_directory = optarg;
			break;
		case 'p':
			profiling = 1;
			break;
		default:
			usage();
		}
	}
	argc -= optind;
	argv += optind;
	if (argc != 1)
		usage();
	file = argv[0];
	if (config_directory == NULL)
		config_directory = ".";

	if ((yyin = fopen(file, "r")) == NULL)
		fatal("%s: %s", file, strerror(errno));
	if (yyparse() != 0)
		fatal("%s: cannot parse", file);
	fclose(yyin);

	if (machinename == NULL)
		fatal("%s: no machine line", file);
	if (object_directory == NULL)
		object_directory = ".";
	if (build_directory == NULL)
		build_directory = ".";
	if (asprintf(&outdir, "%s/%s", object_directory, build_directory) < 0)
		fatal("out of memory");
	if (mkdir(outdir, 0777) != 0 && errno != EEXIST)
		fatal("%s: %s", outdir, strerror(errno));

	read_files();
	headers();
	ioconf();
	makefile();
	return 0;
}
