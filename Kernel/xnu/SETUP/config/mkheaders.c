/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The headers config writes into the build directory, one line each, as
 * the original tool does (measured from its output):
 *
 * <option>.h, for each OPTIONS/<option> entry of the files lists, is
 * "#define OPTION value": the option's value, 1 when it has none, 0 when
 * the entry's condition does not hold. Sources use some of them as values,
 * not only in #if (osfmk/x86_64/pmap.c: no_shared_cr3 = DEBUG).
 *
 * <name>.h, for a name of a source's condition (mkmakefile.c,
 * add_count_header()), is "#define NNAME count": the pseudo-device's count,
 * 0 when there is none (bsd_init.c tests NETHER, NGIF and NLOOP; bpf.c
 * sizes its table with NBPFILTER). For a pseudo-device it replaces an
 * option header of the same name (ether.h is NETHER, not ETHER); for any
 * other name the option header stays (bridgestp.h is BRIDGESTP 0).
 *
 * meta_features.h, which the components' Makefile templates make every
 * source include, includes all of them, in the order their names first
 * appear in the files lists. The options themselves reach the compiler as
 * CONFIG_DEFINES (mkmakefile.c).
 */

#define _GNU_SOURCE		/* asprintf */

#include "config.h"

static void
write_header(const char *file, const char *text)
{
	char *name, *tmp;
	FILE *fp;

	name = path(file);
	fp = open_output(name, &tmp);
	fputs(text, fp);
	close_output(fp, tmp, name);
	free(name);
}

/* Appends to a growing string. */
static void
append(char **sp, size_t *lenp, const char *text)
{
	size_t n = strlen(text);

	if ((*sp = realloc(*sp, *lenp + n + 1)) == NULL)
		fatal("out of memory");
	memcpy(*sp + *lenp, text, n + 1);
	*lenp += n;
}

void
headers(void)
{
	struct file_list *fl;
	const struct device *dp;
	const char *value;
	char *meta = NULL, *macro, *line, *file;
	size_t metalen = 0;

	append(&meta, &metalen, "");
	for (fl = htab; fl != NULL; fl = fl->f_next) {
		macro = upper(fl->f_obj);
		dp = find_device(fl->f_obj);
		if ((fl->f_flags & HF_COUNT) &&
		    (dp != NULL || !(fl->f_flags & HF_OPTION))) {
			if (asprintf(&line, "#define N%s %d\n", macro,
			    dp != NULL ? dev_count(dp) : 0) < 0)
				fatal("out of memory");
		} else {
			value = !fl->f_kind ? "0" :
			    option_value(fl->f_obj) != NULL ?
			    option_value(fl->f_obj) : "1";
			if (asprintf(&line, "#define %s %s\n", macro, value) < 0)
				fatal("out of memory");
		}
		if (asprintf(&file, "%s.h", fl->f_obj) < 0)
			fatal("out of memory");
		write_header(file, line);
		append(&meta, &metalen, "#include <");
		append(&meta, &metalen, file);
		append(&meta, &metalen, ">\n");
		free(file);
		free(line);
		free(macro);
	}
	write_header("meta_features.h", meta);
	free(meta);
}
