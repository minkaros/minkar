/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * config's global state (config.h).
 */

#include "config.h"

struct device	*dtab;
struct opt	*opt, *opt_tail;
struct opt	*mkopt, *mkopt_tail;
char		*machinename;
char		*build_directory;
char		*object_directory;
char		*source_directory;
char		*config_directory;
int		profiling;
int		do_trace;
int		yyline = 1;

struct file_list *ftab;
struct file_list *htab;
