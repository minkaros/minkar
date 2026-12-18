/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * libncurses.5.4: a compatibility library for binaries linked against
 * /usr/lib/libncurses.5.4.dylib. It re-exports the tree's ncurses
 * (libncurses.6) and adds what that library, built reentrant
 * (--enable-reentrant, ../Makefile), has only as functions: the
 * terminfo variables cur_term, boolnames, numnames and strnames, which
 * those binaries read as data (ncurses's term_variables(3x) and
 * curs_terminfo(3x), in ../man).
 *
 * - boolnames, numnames and strnames are NULL-terminated arrays of the
 *   capability names. They are filled when the library loads from
 *   libncurses.6's own tables (_nc_boolnames() and the rest, which the
 *   reentrant build exports in their place), so their order is always the
 *   one libncurses.6's TERMINAL structures use.
 * - cur_term is "the global variable" setupterm stores the terminal in
 *   (curs_terminfo(3x), "The Terminal State"). libncurses.6 keeps it per
 *   screen and gives it through _nc_cur_term(). Every function of the
 *   interface that sets it (setupterm, restartterm, set_curterm,
 *   del_curterm, tgetent, newterm, initscr, set_term, delscreen; same
 *   pages and curs_initscr(3x), curs_termcap(3x)) is defined here: each calls
 *   libncurses.6's and then copies its cur_term into this variable. A
 *   program that assigns cur_term itself instead of calling set_curterm is
 *   not followed: libncurses.6 does not see the assignment.
 * - The TERMINAL a binary reaches through cur_term is libncurses.6's; its
 *   first member is the TERMTYPE (term.h: "TERMTYPE is the first data in
 *   TERMINAL"), as the CUR macro of term.h reads it.
 */

#include <dlfcn.h>
#include <stdio.h>
#include <curses.h>
#include <term.h>

/* The reentrant term.h turns these names into calls; here they are the
   variables. */
#undef cur_term
#undef boolnames
#undef numnames
#undef strnames

NCURSES_EXPORT_VAR(TERMINAL *) cur_term;
NCURSES_EXPORT_VAR(NCURSES_CONST char *) boolnames[BOOLCOUNT + 1];
NCURSES_EXPORT_VAR(NCURSES_CONST char *) numnames[NUMCOUNT + 1];
NCURSES_EXPORT_VAR(NCURSES_CONST char *) strnames[STRCOUNT + 1];

/* libncurses.6's accessors (the reentrant build's names). */
extern NCURSES_EXPORT(TERMINAL *) _nc_cur_term(void);
extern NCURSES_EXPORT(NCURSES_CONST char * const *) _nc_boolnames(void);
extern NCURSES_EXPORT(NCURSES_CONST char * const *) _nc_numnames(void);
extern NCURSES_EXPORT(NCURSES_CONST char * const *) _nc_strnames(void);

static void
copy_names(NCURSES_CONST char **to, size_t count, NCURSES_CONST char * const *from)
{
	size_t i = 0;

	if (from != NULL)
		for (; i < count && from[i] != NULL; i++)
			to[i] = from[i];
	for (; i <= count; i++)
		to[i] = NULL;
}

/* libncurses.6's definition of a function this library also defines. */
static void *
real(const char *name)
{
	static void *handle;
	Dl_info info;

	if (handle == NULL && dladdr((const void *)_nc_cur_term, &info) != 0 &&
	    info.dli_fname != NULL)
		handle = dlopen(info.dli_fname, RTLD_LAZY | RTLD_NOLOAD);
	return handle != NULL ? dlsym(handle, name) : NULL;
}

#define REAL(type, name) \
	static __typeof__(type) real_##name; \
	if (real_##name == NULL) \
		real_##name = (type)real(#name)

static void
sync_cur_term(void)
{
	cur_term = _nc_cur_term();
}

__attribute__((constructor)) static void
ncurses54_init(void)
{
	copy_names(boolnames, BOOLCOUNT, _nc_boolnames());
	copy_names(numnames, NUMCOUNT, _nc_numnames());
	copy_names(strnames, STRCOUNT, _nc_strnames());
	sync_cur_term();
}

NCURSES_EXPORT(int)
setupterm(const char *term, int filedes, int *errret)
{
	REAL(int (*)(const char *, int, int *), setupterm);
	int r = real_setupterm != NULL ? real_setupterm(term, filedes, errret) : ERR;
	sync_cur_term();
	return r;
}

NCURSES_EXPORT(int)
restartterm(NCURSES_CONST char *term, int filedes, int *errret)
{
	REAL(int (*)(NCURSES_CONST char *, int, int *), restartterm);
	int r = real_restartterm != NULL ? real_restartterm(term, filedes, errret) : ERR;
	sync_cur_term();
	return r;
}

NCURSES_EXPORT(TERMINAL *)
set_curterm(TERMINAL *nterm)
{
	REAL(TERMINAL *(*)(TERMINAL *), set_curterm);
	TERMINAL *r = real_set_curterm != NULL ? real_set_curterm(nterm) : NULL;
	sync_cur_term();
	return r;
}

NCURSES_EXPORT(int)
del_curterm(TERMINAL *oterm)
{
	REAL(int (*)(TERMINAL *), del_curterm);
	int r = real_del_curterm != NULL ? real_del_curterm(oterm) : ERR;
	sync_cur_term();
	return r;
}

NCURSES_EXPORT(int)
tgetent(char *bp, const char *name)
{
	REAL(int (*)(char *, const char *), tgetent);
	int r = real_tgetent != NULL ? real_tgetent(bp, name) : ERR;
	sync_cur_term();
	return r;
}

NCURSES_EXPORT(SCREEN *)
newterm(NCURSES_CONST char *type, FILE *outfd, FILE *infd)
{
	REAL(SCREEN *(*)(NCURSES_CONST char *, FILE *, FILE *), newterm);
	SCREEN *r = real_newterm != NULL ? real_newterm(type, outfd, infd) : NULL;
	sync_cur_term();
	return r;
}

NCURSES_EXPORT(WINDOW *)
initscr(void)
{
	REAL(WINDOW *(*)(void), initscr);
	WINDOW *r = real_initscr != NULL ? real_initscr() : NULL;
	sync_cur_term();
	return r;
}

NCURSES_EXPORT(SCREEN *)
set_term(SCREEN *screen)
{
	REAL(SCREEN *(*)(SCREEN *), set_term);
	SCREEN *r = real_set_term != NULL ? real_set_term(screen) : NULL;
	sync_cur_term();
	return r;
}

NCURSES_EXPORT(void)
delscreen(SCREEN *screen)
{
	REAL(void (*)(SCREEN *), delscreen);
	if (real_delscreen != NULL)
		real_delscreen(screen);
	sync_cur_term();
}
