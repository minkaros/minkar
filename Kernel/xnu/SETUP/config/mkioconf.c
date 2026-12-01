/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ioconf.c: the table of pseudo-devices that have an init routine, with
 * their counts, which the kernel calls at boot. Written for Minkar in a
 * clean room (see main.c).
 */

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>

#include "config.h"

void
mkioconf(void)
{
	struct device *dp;
	FILE *fp;

	if ((fp = fopen(path("ioconf.c"), "w")) == NULL) {
		perror(path("ioconf.c"));
		exit(1);
	}
	fprintf(fp, "#include <dev/busvar.h>\n\n\n");
	for (dp = dtab; dp != NULL; dp = dp->d_next)
		if (dp->d_init != NULL)
			fprintf(fp, "extern int %s(int);\n", dp->d_init);
	fprintf(fp, "\nstruct pseudo_init pseudo_inits[] = {\n");
	for (dp = dtab; dp != NULL; dp = dp->d_next)
		if (dp->d_init != NULL)
			fprintf(fp, "\t{%d,\t%s},\n", device_count(dp), dp->d_init);
	fprintf(fp, "\t{0,\t0},\n};\n");
	fclose(fp);
}
