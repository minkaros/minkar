/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A growable array of pointers, for ctfconvert and ctfmerge. Written for
 * Minkar from how the tools use it (merge.c, tdata.c, output.c, ctf.c).
 *
 * An array is created by its first array_add; a NULL array is empty. The
 * callbacks of array_iter, array_filter and array_sort take the elements
 * themselves (merge.c's remap list holds tdesc_t ** elements, which its
 * filter callback writes through). array_iter and array_filter add up
 * their callback's results and stop at the first negative one, which they
 * return (as list_iter does).
 */

#ifndef	_ARRAY_H
#define	_ARRAY_H

#ifdef __cplusplus
extern "C" {
#endif

typedef struct array array_t;

/* array_filter's callback: keep the element, or take it out. */
#define	ARRAY_KEEP	0
#define	ARRAY_REMOVE	1

/* Appends data, creating the array if *ap is NULL. */
void	array_add(array_t **ap, void *data);

/* Appends *srcp's elements to *dstp and frees *srcp, leaving it NULL. */
void	array_concat(array_t **dstp, array_t **srcp);

/* Calls freefn(element, arg) on each element (if freefn is not NULL)
 * and empties the array, keeping it. */
void	array_clear(array_t *a, void (*freefn)(void *, void *), void *arg);

/* array_clear, then frees the array and sets *ap to NULL. */
void	array_free(array_t **ap, void (*freefn)(void *, void *), void *arg);

/* The element at idx; a negative idx counts from the end (-1, the last).
 * NULL when out of range. */
void	*array_get(array_t *a, int idx);

int	array_count(array_t *a);

int	array_iter(array_t *a, int (*fn)(void *, void *), void *arg);

/* Removes the elements whose callback returns ARRAY_REMOVE, keeping the
 * others in order; returns how many it removed. */
int	array_filter(array_t *a, int (*fn)(void *, void *), void *arg);

/* Sorts in place (stable), cmp comparing two elements. */
void	array_sort(array_t *a, int (*cmp)(void *, void *));

#ifdef __cplusplus
}
#endif

#endif /* _ARRAY_H */
