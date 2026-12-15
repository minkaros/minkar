/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The files lists and the Makefile.
 *
 * A files list ("files", then "files.<machine>", in the conf directory)
 * has one entry per line; '#' starts a comment:
 *
 *   path  standard  [marker...]
 *   path  optional  [not] name... [marker...]
 *
 * An optional entry is in the configuration when every name is (an option
 * or a pseudo-device; "not name" when name is not). The markers are
 * bound-checks and bound-checks-pending (the bounds-safety flags of
 * makedefs/MakeInc.def) and xnu-library (the file also goes in LIBOBJS).
 * A path under an OPTIONS directory names an option header, and the first
 * name of a source's condition may name a count header (mkheaders.c,
 * add_count_header()); any other path is a source, .c, .cpp or .s,
 * relative to sourcedir, or to the build directory when it starts with
 * "./". Objects are named after the source, without its directory: .c and
 * .s give .o, .cpp .cpo.
 *
 * The Makefile is Makefile.template with these lines replaced:
 *
 *   %OBJS      OBJS, COBJS, CXXOBJS and SOBJS
 *   %LIBOBJS   LIBOBJS
 *   %CFILES    CFILES      %CXXFILES CXXFILES      %SFILES SFILES
 *   %MACHDEP   the contents of Makefile.<machine>
 *   %RULES     the per-object flags and the rule of every object, made of
 *              makedefs/MakeInc.rule's C_RULE_*, P_RULE_* and S_RULE_*
 *
 * and SOURCE_DIR (the sourcedir line), CONFIG_DEFINES (config_defines())
 * and the makeoptions as variables before it.
 */

#define _GNU_SOURCE		/* asprintf */

#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <strings.h>

#include "config.h"

#ifndef PATH_MAX
#define PATH_MAX	1024
#endif

#define MAXTOKENS	64

static struct file_list *ftail, *htail;

static struct file_list *
new_entry(const char *fpath, const char *obj, int kind, int flags)
{
	struct file_list *fl;

	if ((fl = calloc(1, sizeof(*fl))) == NULL)
		fatal("out of memory");
	fl->f_path = ns(fpath);
	fl->f_obj = ns(obj);
	fl->f_kind = kind;
	fl->f_flags = flags;
	return fl;
}

/* "dir/name.c" -> FK_C and "name.o"; 0 for an unknown suffix. */
static int
object_of(const char *fpath, char **objp)
{
	const char *base, *dot;
	size_t len;
	int kind;

	base = strrchr(fpath, '/');
	base = base != NULL ? base + 1 : fpath;
	if ((dot = strrchr(base, '.')) == NULL)
		return 0;
	if (eq(dot, ".c"))
		kind = FK_C;
	else if (eq(dot, ".cpp"))
		kind = FK_CXX;
	else if (eq(dot, ".s"))
		kind = FK_ASM;
	else
		return 0;
	len = (size_t)(dot - base);
	if (asprintf(objp, "%.*s%s", (int)len, base,
	    kind == FK_CXX ? ".cpo" : ".o") < 0)
		fatal("out of memory");
	return kind;
}

static int
is_options_path(const char *fpath)
{
	return strncmp(fpath, "OPTIONS/", 8) == 0 ||
	       strstr(fpath, "/OPTIONS/") != NULL;
}

/*
 * The header of that name, whatever the case, made at the end of the list
 * when it is new. Header names are in lower case, as the original tool
 * writes them (san's files list has OPTIONS/CONFIG_KASAN: config_kasan.h).
 */
static struct file_list *
header_entry(const char *fpath, const char *base)
{
	struct file_list *fl;
	char *p;

	for (fl = htab; fl != NULL; fl = fl->f_next)
		if (strcasecmp(fl->f_obj, base) == 0)
			return fl;
	fl = new_entry(fpath, base, 0, 0);
	for (p = fl->f_obj; *p != '\0'; p++)
		*p = (char)tolower((unsigned char)*p);
	if (htail == NULL)
		htab = fl;
	else
		htail->f_next = fl;
	htail = fl;
	return fl;
}

static void
add_option_header(const char *fpath, int selected)
{
	struct file_list *fl;

	fl = header_entry(fpath, strrchr(fpath, '/') + 1);
	fl->f_kind |= selected;
	fl->f_flags |= HF_OPTION;
}

/*
 * The first name of a source's condition gets a count header when it is a
 * pseudo-device or is not in the configuration (an option that is not a
 * pseudo-device does not; loop is both and gets one), and on a line that
 * names a source again, whatever it is: the original tool does so
 * (bsd: kern_core.c, then again for config_ucoredump, gives
 * "#define NCONFIG_UCOREDUMP 0" with the option on).
 */
static void
add_count_header(const char *name, int again)
{
	if (!again && find_device(name) == NULL && option_value(name) != NULL)
		return;
	header_entry(name, name)->f_flags |= HF_COUNT;
}

/* Whether a source path was on an earlier line of the lists. */
static int
seen_before(const char *fpath)
{
	static struct idlst *seen;
	struct idlst *id;

	for (id = seen; id != NULL; id = id->id_next)
		if (eq(id->id, fpath))
			return 1;
	if ((id = calloc(1, sizeof(*id))) == NULL)
		fatal("out of memory");
	id->id = ns(fpath);
	id->id_next = seen;
	seen = id;
	return 0;
}

static void
add_source(const char *list, int line, const char *fpath, int flags)
{
	struct file_list *fl;
	char *obj;
	int kind;

	if ((kind = object_of(fpath, &obj)) == 0)
		fatal("%s:%d: %s: not a .c, .cpp or .s file", list, line, fpath);
	for (fl = ftab; fl != NULL; fl = fl->f_next) {
		if (!eq(fl->f_obj, obj))
			continue;
		if (eq(fl->f_path, fpath)) {
			fl->f_flags |= flags;
			free(obj);
			return;
		}
		fatal("%s:%d: %s and %s both make %s", list, line,
		    fl->f_path, fpath, obj);
	}
	fl = new_entry(fpath, obj, kind, flags);
	free(obj);
	if (ftail == NULL)
		ftab = fl;
	else
		ftail->f_next = fl;
	ftail = fl;
}

static void
read_list(const char *name, int required)
{
	char where[PATH_MAX], buf[4096];
	char *tok[MAXTOKENS], *p, *save;
	FILE *fp;
	int line = 0, n, i, selected, negate, flags, names, again;

	if ((fp = openp(config_directory, name, where, sizeof(where), "r")) == NULL) {
		if (!required && errno == ENOENT)
			return;
		fatal("%s/%s: %s", config_directory, name, strerror(errno));
	}
	while (fgets(buf, sizeof(buf), fp) != NULL) {
		line++;
		if (strchr(buf, '\n') == NULL && !feof(fp))
			fatal("%s:%d: line too long", where, line);
		if ((p = strchr(buf, '#')) != NULL)
			*p = '\0';
		n = 0;
		for (p = strtok_r(buf, " \t\r\n", &save); p != NULL;
		    p = strtok_r(NULL, " \t\r\n", &save)) {
			if (n == MAXTOKENS)
				fatal("%s:%d: too many words", where, line);
			tok[n++] = p;
		}
		if (n == 0)
			continue;
		if (n < 2)
			fatal("%s:%d: %s: standard or optional expected",
			    where, line, tok[0]);

		if (eq(tok[1], "standard"))
			selected = 1;
		else if (eq(tok[1], "optional"))
			selected = -1;		/* decided by the names */
		else
			fatal("%s:%d: %s: standard or optional expected, not %s",
			    where, line, tok[0], tok[1]);

		flags = 0;
		negate = 0;
		names = 0;
		again = is_options_path(tok[0]) ? -1 : seen_before(tok[0]);
		for (i = 2; i < n; i++) {
			if (eq(tok[i], "bound-checks")) {
				flags |= FF_BOUNDS;
			} else if (eq(tok[i], "bound-checks-pending")) {
				flags |= FF_BOUNDS_PEND;
			} else if (eq(tok[i], "xnu-library")) {
				flags |= FF_LIBRARY;
			} else if (eq(tok[i], "not")) {
				negate = !negate;
			} else {
				if (selected == 1 && !eq(tok[1], "optional"))
					fatal("%s:%d: %s: a standard file has no "
					    "condition", where, line, tok[i]);
				if (names++ == 0 && again >= 0)
					add_count_header(tok[i], again);
				if (is_enabled(tok[i]) == negate)
					selected = 0;
				negate = 0;
			}
		}
		if (negate)
			fatal("%s:%d: \"not\" without a name", where, line);
		if (selected == -1)
			selected = names > 0;

		if (is_options_path(tok[0])) {
			add_option_header(tok[0], selected);
			continue;
		}
		if (selected)
			add_source(where, line, tok[0], flags);
	}
	if (ferror(fp))
		fatal("%s: read error", where);
	fclose(fp);
}

void
read_files(void)
{
	char *name;

	read_list("files", 1);
	if (asprintf(&name, "files.%s", machinename) < 0)
		fatal("out of memory");
	read_list(name, 0);
	free(name);
}

/* Where a source is, as the Makefile names it. */
static void
put_source(FILE *fp, const struct file_list *fl)
{
	if (strncmp(fl->f_path, "./", 2) == 0)
		fputs(fl->f_path, fp);
	else if (source_directory != NULL)
		fprintf(fp, "%s/%s", source_directory, fl->f_path);
	else
		fprintf(fp, "$(SRCROOT)/%s", fl->f_path);
}

/* "NAME= \" and one word per line; kind 0 means every object. */
static void
put_list(FILE *fp, const char *var, int kind, int library, int sources)
{
	struct file_list *fl;

	fprintf(fp, "%s=", var);
	for (fl = ftab; fl != NULL; fl = fl->f_next) {
		if (kind != 0 && fl->f_kind != kind)
			continue;
		if (library && !(fl->f_flags & FF_LIBRARY))
			continue;
		fputs(" \\\n\t", fp);
		if (sources)
			put_source(fp, fl);
		else
			fputs(fl->f_obj, fp);
	}
	fputs("\n\n", fp);
}

static void
put_rules(FILE *fp)
{
	struct file_list *fl;
	const char *r;

	for (fl = ftab; fl != NULL; fl = fl->f_next) {
		if (fl->f_flags & FF_BOUNDS)
			fprintf(fp, "%s_CFLAGS_ADD += $(CFLAGS_BOUND_CHECKS)\n",
			    fl->f_obj);
		if (fl->f_flags & FF_BOUNDS_PEND)
			fprintf(fp, "%s_CFLAGS_ADD += $(CFLAGS_BOUND_CHECKS_PENDING)\n",
			    fl->f_obj);
	}
	fputs("\n", fp);

	for (fl = ftab; fl != NULL; fl = fl->f_next) {
		fprintf(fp, "%s: ", fl->f_obj);
		put_source(fp, fl);
		fputs("\n", fp);
		switch (fl->f_kind) {
		case FK_C:
			r = "C";
			fprintf(fp, "\t${%s_RULE_0}\n\t${%s_RULE_1A} $<\n"
			    "\t${%s_RULE_2}\n\t${%s_RULE_3}\n\t${%s_RULE_4}\n",
			    r, r, r, r, r);
			break;
		case FK_CXX:
			r = "P";
			fprintf(fp, "\t${%s_RULE_0}\n\t${%s_RULE_1A} $<\n"
			    "\t${%s_RULE_2}\n\t${%s_RULE_3}\n\t${%s_RULE_4}\n",
			    r, r, r, r, r);
			break;
		default:
			r = "S";
			fprintf(fp, "\t${%s_RULE_0}\n\t${%s_RULE_1A} $<\n"
			    "\t${%s_RULE_2}\n", r, r, r);
			break;
		}
		fputs("\n", fp);
	}

	/* What the compilers' -MD wrote, for the next build. */
	fputs("-include $(wildcard $(OBJS:o=d))\n", fp);
}

/* Makefile.<machine>, or nothing when there is none. */
static void
put_machdep(FILE *fp)
{
	char where[PATH_MAX], *name;
	FILE *in;
	int c;

	if (asprintf(&name, "Makefile.%s", machinename) < 0)
		fatal("out of memory");
	in = openp(config_directory, name, where, sizeof(where), "r");
	if (in == NULL) {
		if (errno != ENOENT)
			fatal("%s/%s: %s", config_directory, name, strerror(errno));
		free(name);
		return;
	}
	while ((c = getc(in)) != EOF)
		putc(c, fp);
	if (ferror(in))
		fatal("%s: read error", where);
	fclose(in);
	free(name);
}

/*
 * CONFIG_DEFINES, which makedefs/MakeInc.def puts in DEFINES: the options
 * as -D flags, for what is preprocessed without meta_features.h, such as
 * the MIG definitions (mach_types.defs tests CONFIG_ARCADE). Same names
 * and values as meta_features.h, so a source that has both sees the same
 * macro twice. Exported: the generated-file subdirectories (COMP_SUBDIRS)
 * are built by sub-makes.
 *
 * MINKAR-OWN-INTERFACE (Docs/Decisions.md, 2026-12-15), read only by the
 * kernel's own build: the contents of CONFIG_DEFINES (which options, their
 * order, and how each flag and value is written). No written source gives it,
 * and the reference build keeps only the kernel, the kexts and the image, not
 * the Makefiles config made for it, so the output cannot be compared; what is
 * written here is what the tree's consumers need (MakeInc.def's DEFINES), and
 * waits for a source.
 */
static void
config_defines(FILE *out)
{
	struct opt *op, *later;
	const char *val, *c;
	char *macro;

	fputs("export CONFIG_DEFINES =", out);
	for (op = opt; op != NULL; op = op->op_next) {
		/* The last value given wins, as in meta_features.h. */
		for (later = op->op_next; later != NULL; later = later->op_next)
			if (strcasecmp(later->op_name, op->op_name) == 0)
				break;
		if (later != NULL)
			continue;
		macro = upper(op->op_name);
		val = op->op_value != NULL ? op->op_value : "1";
		fprintf(out, " \\\n\t-D'%s=", macro);
		for (c = val; *c != '\0'; c++) {
			if (*c == '\'')
				fatal("option %s: a value with a quote", op->op_name);
			if (*c == '$')
				fputc('$', out);
			fputc(*c, out);
		}
		fputc('\'', out);
		free(macro);
	}
	fputs("\n", out);
}

void
makefile(void)
{
	char where[PATH_MAX], line[4096], *word, *end, *name, *tmp;
	struct opt *op;
	FILE *in, *out;
	int lineno = 0;

	in = openp(config_directory, "Makefile.template", where, sizeof(where), "r");
	if (in == NULL)
		fatal("%s/Makefile.template: %s", config_directory, strerror(errno));
	name = path("Makefile");
	out = open_output(name, &tmp);

	fprintf(out, "# Made by config from %s: do not edit.\n", where);
	/* The templates name sources as $(SOURCE_DIR)/... (genassym.c). */
	if (source_directory != NULL)
		fprintf(out, "SOURCE_DIR=%s\n", source_directory);
	config_defines(out);
	for (op = mkopt; op != NULL; op = op->op_next)
		fprintf(out, "%s=%s\n", op->op_name,
		    op->op_value != NULL ? op->op_value : "");
	fputs("\n", out);

	while (fgets(line, sizeof(line), in) != NULL) {
		lineno++;
		if (line[0] != '%') {
			fputs(line, out);
			continue;
		}
		word = line + 1;
		end = word + strcspn(word, " \t\r\n");
		*end = '\0';
		if (eq(word, "OBJS")) {
			put_list(out, "OBJS", 0, 0, 0);
			put_list(out, "COBJS", FK_C, 0, 0);
			put_list(out, "CXXOBJS", FK_CXX, 0, 0);
			put_list(out, "SOBJS", FK_ASM, 0, 0);
		} else if (eq(word, "LIBOBJS")) {
			put_list(out, "LIBOBJS", 0, 1, 0);
		} else if (eq(word, "CFILES")) {
			put_list(out, "CFILES", FK_C, 0, 1);
		} else if (eq(word, "CXXFILES")) {
			put_list(out, "CXXFILES", FK_CXX, 0, 1);
		} else if (eq(word, "SFILES")) {
			put_list(out, "SFILES", FK_ASM, 0, 1);
		} else if (eq(word, "MACHDEP")) {
			put_machdep(out);
		} else if (eq(word, "RULES")) {
			put_rules(out);
		} else {
			fatal("%s:%d: unknown %%%s", where, lineno, word);
		}
	}
	if (ferror(in))
		fatal("%s: read error", where);
	fclose(in);
	close_output(out, tmp, name);
	free(name);
}
