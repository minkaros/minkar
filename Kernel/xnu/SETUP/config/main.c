/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * config: turns a kernel configuration (the options and pseudo-devices
 * doconf picks out of MASTER) and a component's "files" lists into what
 * builds the component: a Makefile, ioconf.c and one header per option.
 *
 *	config [-c confdir] [-o objectdir] [-b builddir] [-d dir] [-p] file
 *
 * confdir holds the component's files, files.<machine>,
 * Makefile.template and Makefile.<machine>; the output goes to
 * objectdir/builddir, which the configuration's objectdir and builddir
 * lines override (".." and the configuration's name by default). -p
 * builds for profiling. -d is accepted and has no effect.
 *
 * Written for Minkar in a clean room, from the configuration parser
 * (parser.y, lexer.l), doconf, the build's use of the outputs and what
 * the tool it replaces wrote for every component, architecture and
 * kernel configuration of the tree, measured file by file.
 */

#include <ctype.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "config.h"

extern FILE *yyin;

char		*machinename;
char		*build_directory;
char		*object_directory;
char		*source_directory;
char		*config_directory = ".";
struct device	*dtab;
struct opt	*opt, *opt_tail;
struct opt	*mkopt, *mkopt_tail;
int		 profiling;
int		 do_trace;
int		 yyline;
static int	 parse_errors;

static void
usage(void)
{
	fprintf(stderr, "usage: config [ -bcdo dir ] [ -p ] sysname\n");
	exit(1);
}

char *
path(const char *name)
{
	static char buf[4096];

	snprintf(buf, sizeof(buf), "%s/%s/%s", object_directory,
	    build_directory, name);
	return buf;
}

char *
toupper_dup(const char *s)
{
	char *u = ns(s), *p;

	for (p = u; *p != '\0'; p++)
		*p = (char)toupper((unsigned char)*p);
	return u;
}

struct opt *
find_option(const char *name)
{
	struct opt *op;

	for (op = opt; op != NULL; op = op->op_next)
		if (strcasecmp(op->op_name, name) == 0)
			return op;
	return NULL;
}

struct device *
find_device(const char *name)
{
	struct device *dp;

	for (dp = dtab; dp != NULL; dp = dp->d_next)
		if (eq(dp->d_name, name))
			return dp;
	return NULL;
}

int
main(int argc, char **argv)
{
	const char *objdir = NULL, *blddir = NULL;
	const char *sysname;
	int ch;

	opterr = 0;
	while ((ch = getopt(argc, argv, "b:c:d:o:p")) != -1) {
		switch (ch) {
		case 'b':
			blddir = optarg;
			break;
		case 'c':
			config_directory = optarg;
			break;
		case 'd':
			break;
		case 'o':
			objdir = optarg;
			break;
		case 'p':
			profiling = 1;
			break;
		default:
			usage();
		}
	}
	if (optind != argc - 1)
		usage();
	sysname = argv[optind];

	if ((yyin = fopen(sysname, "r")) == NULL) {
		perror(sysname);
		exit(2);
	}
	if (yyparse() != 0)
		parse_errors = 1;
	fclose(yyin);

	if (object_directory == NULL)
		object_directory = ns(objdir != NULL ? objdir : "..");
	if (build_directory == NULL)
		build_directory = ns(blddir != NULL ? blddir : sysname);
	if (source_directory == NULL)
		source_directory = ns("..");

	mkioconf();
	mkheaders();
	makefile();
	return 0;
}
