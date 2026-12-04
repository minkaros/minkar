/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The headers config writes into the build directory.
 *
 * meta_features.h, which the components' Makefile templates make every
 * source include (-include), defines every option of the configuration,
 * NAME to its value or to 1, and every pseudo-device's count, NNAME
 * (bsd_init.c tests NETHER, NGIF and NLOOP, bpf.c uses NBPFILTER without
 * including anything for it).
 *
 * <option>.h, for each OPTIONS/<option> entry of the files lists, defines
 * OPTION like meta_features.h when the entry's condition holds, and to 0
 * when it does not: sources use some of them as values, not only in #if
 * (osfmk/x86_64/pmap.c: no_shared_cr3 = DEBUG, and it #undefs DEBUG
 * before defining it to 1 for its own debugging).
 *
 * <device>.h, for each pseudo-device, defines NDEVICE to its count
 * ("loop.h", "pty.h"). A name that is both an option header and a device
 * gets one header with both.
 */

#define _GNU_SOURCE		/* asprintf */

#include "config.h"

struct header {
	char		*h_name;	/* file name */
	struct opt	*h_defs;	/* macro, value */
	struct header	*h_next;
};

static struct header *hlist;

static struct header *
header_named(const char *base)
{
	struct header *h, **hp;
	char *name;

	if (asprintf(&name, "%s.h", base) < 0)
		fatal("out of memory");
	for (hp = &hlist; (h = *hp) != NULL; hp = &h->h_next) {
		if (eq(h->h_name, name)) {
			free(name);
			return h;
		}
	}
	if ((h = calloc(1, sizeof(*h))) == NULL)
		fatal("out of memory");
	h->h_name = name;
	*hp = h;
	return h;
}

/* Adds MACRO value to a list, replacing an earlier value of MACRO. */
static void
define(struct opt **list, const char *macro, const char *value)
{
	struct opt *op, **opp;

	for (opp = list; (op = *opp) != NULL; opp = &op->op_next) {
		if (eq(op->op_name, macro)) {
			op->op_value = ns(value);
			return;
		}
	}
	if ((op = calloc(1, sizeof(*op))) == NULL)
		fatal("out of memory");
	op->op_name = ns(macro);
	op->op_value = ns(value);
	*opp = op;
}

static void
write_header(const char *base, const struct opt *defs, const char *what)
{
	const struct opt *op;
	char *name, *tmp, *guard, *file;
	FILE *fp;

	if (asprintf(&file, "%s.h", base) < 0)
		fatal("out of memory");
	name = path(file);
	guard = upper(file);
	fp = open_output(name, &tmp);
	fprintf(fp, "/* Made by config: %s. */\n", what);
	fprintf(fp, "#ifndef _CONFIG_%s_\n#define _CONFIG_%s_\n", guard, guard);
	for (op = defs; op != NULL; op = op->op_next)
		fprintf(fp, "#define %s %s\n", op->op_name, op->op_value);
	fprintf(fp, "#endif\n");
	close_output(fp, tmp, name);
	free(guard);
	free(name);
	free(file);
}

void
headers(void)
{
	struct opt *meta = NULL, *op;
	struct device *dp;
	struct file_list *fl;
	struct header *h;
	char *macro, *count, *base;

	for (op = opt; op != NULL; op = op->op_next) {
		macro = upper(op->op_name);
		define(&meta, macro, op->op_value != NULL ? op->op_value : "1");
		free(macro);
	}
	for (dp = dtab; dp != NULL; dp = dp->d_next) {
		base = upper(dp->d_name);
		if (asprintf(&macro, "N%s", base) < 0 ||
		    asprintf(&count, "%d", dev_count(dp)) < 0)
			fatal("out of memory");
		define(&meta, macro, count);
		define(&header_named(dp->d_name)->h_defs, macro, count);
		free(base);
		free(macro);
		free(count);
	}
	write_header("meta_features", meta,
	    "the options and pseudo-device counts of this configuration");

	for (fl = htab; fl != NULL; fl = fl->f_next) {
		h = header_named(fl->f_obj);
		macro = upper(fl->f_obj);
		define(&h->h_defs, macro, !fl->f_kind ? "0" :
		    option_value(fl->f_obj) != NULL ? option_value(fl->f_obj) : "1");
		free(macro);
	}
	for (h = hlist; h != NULL; h = h->h_next) {
		base = ns(h->h_name);
		base[strlen(base) - 2] = '\0';
		write_header(base, h->h_defs,
		    "the value of an option or pseudo-device in this configuration");
		free(base);
	}
}
