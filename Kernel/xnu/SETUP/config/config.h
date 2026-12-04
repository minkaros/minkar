/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * config: turns a kernel configuration (written by doconf from the MASTER
 * files) and a component's conf directory (files, files.<machine>,
 * Makefile.template, Makefile.<machine>) into that component's build
 * directory: a Makefile, meta_features.h, one header per OPTIONS/ entry,
 * one count header per pseudo-device and ioconf.c.
 *
 * The parser (parser.y) and the lexer (lexer.l) are shared with the rest
 * of the tool; what they need from here is declared below.
 */

#ifndef CONFIG_H
#define CONFIG_H

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* A pseudo-device line: "pseudo-device name [count] [init function]". */
struct device {
	char		*d_name;	/* name, as written */
	int		d_type;		/* PSEUDO_DEVICE (parser.h) */
	int		d_flags;
	int		d_slave;	/* count, or UNKNOWN when none was given */
	char		*d_init;	/* init function, or NULL */
	struct device	*d_next;
};

/* d_slave when the line gives no count; a count of 1 is used for it. */
#define UNKNOWN		-2

/* An "options" or "makeoptions" entry: name, and value or NULL. */
struct opt {
	char		*op_name;
	char		*op_value;
	struct opt	*op_next;
};

/* One entry of a files list that the configuration selects. */
struct file_list {
	char		*f_path;	/* as written in the files list */
	char		*f_obj;		/* object name, without directory */
	int		f_kind;		/* FK_* below */
	int		f_flags;	/* FF_* below */
	struct file_list *f_next;
};

#define FK_C		1	/* .c   -> .o   */
#define FK_CXX		2	/* .cpp -> .cpo */
#define FK_ASM		3	/* .s   -> .o   */

#define FF_LIBRARY	0x1	/* xnu-library: also in LIBOBJS */
#define FF_BOUNDS	0x2	/* bound-checks */
#define FF_BOUNDS_PEND	0x4	/* bound-checks-pending */

#define HF_COUNT	0x1	/* htab: a count header, NNAME */
#define HF_OPTION	0x2	/* htab: an OPTIONS/ entry */

/* A list of names (the parser's %union refers to it). */
struct idlst {
	char		*id;
	struct idlst	*id_next;
};

#define eq(a, b)	(strcmp((a), (b)) == 0)

/* The configuration, filled in by the parser (externs.c). */
extern struct device	*dtab;
extern struct opt	*opt, *opt_tail;
extern struct opt	*mkopt, *mkopt_tail;
extern char		*machinename;
extern char		*build_directory;
extern char		*object_directory;
extern char		*source_directory;
extern char		*config_directory;	/* -c */
extern int		profiling;		/* -p */
extern int		do_trace;
extern int		yyline;

/*
 * The files the configuration selects, in the order of the lists, and the
 * headers, in the order their names first appear there: OPTIONS/ entries
 * (f_obj is the header's name, f_kind is 1 when the entry's condition
 * holds; f_flags has HF_OPTION) and count headers (HF_COUNT).
 */
extern struct file_list	*ftab;
extern struct file_list	*htab;

/* Parser and lexer. */
extern FILE	*yyin;
int	yyparse(void);
void	yyerror(const char *);
char	*ns(const char *);
void	newdev(struct device *);
void	init_dev(struct device *);

/* main.c */
char	*path(const char *);
char	*upper(const char *);
int	dev_count(const struct device *);
const struct device *find_device(const char *);
int	is_enabled(const char *);
const char *option_value(const char *);
FILE	*open_output(const char *, char **);
int	close_output(FILE *, char *, const char *);
void	fatal(const char *, ...) __attribute__((format(printf, 1, 2), noreturn));

/* mkmakefile.c, mkheaders.c, mkioconf.c */
void	read_files(void);
void	makefile(void);
void	headers(void);
void	ioconf(void);

/* searchp.c, openp.c */
int	searchp(const char *, const char *, char *, size_t,
	    int (*)(const char *, void *), void *);
FILE	*openp(const char *, const char *, char *, size_t, const char *);

#endif /* CONFIG_H */
