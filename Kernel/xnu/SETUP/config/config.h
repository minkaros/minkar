/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * config: what the kernel's configuration parser (parser.y, lexer.l)
 * and the generators (mkheaders.c, mkioconf.c, mkmakefile.c) share.
 * Written for Minkar in a clean room, from the parser and lexer that use
 * it and from the outputs of the tool it replaces, measured case by case.
 */

#ifndef _CONFIG_H_
#define _CONFIG_H_

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define eq(a, b)	(strcmp((a), (b)) == 0)

/* A count not given in the configuration ("pseudo-device ether"). */
#define UNKNOWN		(-2)

/* A pseudo-device line of the configuration. */
struct device {
	const char	*d_name;	/* the device's name */
	int		d_type;		/* PSEUDO_DEVICE */
	int		d_flags;
	int		d_slave;	/* the count, or UNKNOWN */
	char		*d_init;	/* its init routine, or NULL */
	struct device	*d_next;
};

/* An "options" or "makeoptions" entry: name, and value or NULL. */
struct opt {
	char		*op_name;
	char		*op_value;
	struct opt	*op_next;
};

/*
 * A line of the component's "files" lists: a source file, or with
 * OPTIONS/ an option header; "standard", or "optional" and the names it
 * needs ("not" before a name turns it around). A file may have several
 * lines: it is built if any of them is satisfied.
 */
struct file_list {
	char		*f_fn;		/* as the list gives it */
	int		 f_options;	/* an OPTIONS/ line */
	int		 f_standard;
	int		 f_nneeds;
	char		**f_needs;
	struct file_list *f_first;	/* the file's first line */
	int		 f_included;	/* (first line) the file is built */
	struct file_list *f_next;
};

/* A header of the option headers, in the order they first appear. */
struct header {
	char		*h_name;	/* the header is <h_name>.h */
	int		 h_option;	/* NAME 0/1; otherwise N<NAME> count */
	struct header	*h_next;
};

/* Not used by this config; the parser's value union names it. */
struct idlst {
	char		*id;
	struct idlst	*id_next;
};

/* What the configuration file says (parser.y fills these in). */
extern char		*machinename;
extern char		*build_directory;
extern char		*object_directory;
extern char		*source_directory;
extern char		*config_directory;
extern struct device	*dtab;
extern struct opt	*opt, *opt_tail;
extern struct opt	*mkopt, *mkopt_tail;
extern int		 profiling;
extern int		 do_trace;
extern int		 yyline;

char	*ns(const char *str);
void	 newdev(struct device *dp);
void	 init_dev(struct device *dp);
void	 yyerror(const char *s);
int	 yyparse(void);
int	 yylex(void);

/* objectdir/builddir/name, in a static buffer. */
char	*path(const char *name);

/* The generators, run in this order. */
void	 mkioconf(void);
void	 mkheaders(void);
void	 makefile(void);

/* The component's files (files, then files.<machine>), read once. */
struct file_list *source_files(void);

/* Is name (any case) an option of the configuration? */
struct opt *find_option(const char *name);

/* The configured pseudo-device of that name, or NULL. */
struct device *find_device(const char *name);

/* Is there an OPTIONS/ line whose header is this name (any case)? */
int	 option_has_header(const char *name);

/* Is this line the first of a file the configuration builds? */
int	 file_wanted(const struct file_list *fl);

/* The option headers, once the files lists are read. */
struct header *option_headers(void);

/* The count a header gives a device: 1 when the configuration gave none. */
int	 device_count(const struct device *dp);

/* A string in upper case, in a new allocation. */
char	*toupper_dup(const char *s);

#endif /* _CONFIG_H_ */
