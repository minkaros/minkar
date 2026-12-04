/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ioconf.c: pseudo_inits[] (bsd/dev/busvar.h), which bsd_init.c walks
 * until an entry without a function, calling each function with its
 * count. One entry per pseudo-device that has an init function, in the
 * order of the configuration; the count is the device's (1 when the line
 * gives none). The bsd component compiles it ("./ioconf.c standard" in
 * bsd/conf/files); config writes it for every component.
 *
 * The init functions do not all have the type int (*)(int) of ps_func,
 * so ioconf.c declares them itself, that way, and includes nothing that
 * declares them otherwise.
 */

#include "config.h"

void
ioconf(void)
{
	struct device *dp, *prev;
	char *name, *tmp;
	FILE *fp;

	name = path("ioconf.c");
	fp = open_output(name, &tmp);
	fputs("/* Made by config: the pseudo-devices' init functions. */\n\n"
	    "#include <dev/busvar.h>\n\n", fp);

	for (dp = dtab; dp != NULL; dp = dp->d_next) {
		if (dp->d_init == NULL)
			continue;
		/* Declared once, however many devices share it. */
		for (prev = dtab; prev != dp; prev = prev->d_next)
			if (prev->d_init != NULL && eq(prev->d_init, dp->d_init))
				break;
		if (prev == dp)
			fprintf(fp, "extern int %s(int);\n", dp->d_init);
	}

	fputs("\nstruct pseudo_init pseudo_inits[] = {\n", fp);
	for (dp = dtab; dp != NULL; dp = dp->d_next) {
		if (dp->d_init == NULL)
			continue;
		fprintf(fp, "\t{ %d, %s },\t/* %s */\n", dev_count(dp),
		    dp->d_init, dp->d_name);
	}
	fputs("\t{ 0, 0 },\n};\n", fp);

	close_output(fp, tmp, name);
	free(name);
}
