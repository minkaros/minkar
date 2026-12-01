/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The array of array.h.
 */

#include <stdlib.h>
#include <string.h>

#include "array.h"
#include "memory.h"

struct array {
	void	**a_data;
	int	a_count;
	int	a_cap;
};

static void
array_reserve(array_t *a, int need)
{
	int cap;

	if (need <= a->a_cap)
		return;
	cap = a->a_cap != 0 ? a->a_cap : 16;
	while (cap < need)
		cap *= 2;
	a->a_data = xrealloc(a->a_data, sizeof (void *) * (size_t)cap);
	a->a_cap = cap;
}

void
array_add(array_t **ap, void *data)
{
	array_t *a = *ap;

	if (a == NULL) {
		a = xcalloc(sizeof (*a));
		*ap = a;
	}
	array_reserve(a, a->a_count + 1);
	a->a_data[a->a_count++] = data;
}

void
array_concat(array_t **dstp, array_t **srcp)
{
	array_t *src = *srcp;
	array_t *dst;

	if (src == NULL)
		return;
	if (*dstp == NULL) {
		*dstp = src;
		*srcp = NULL;
		return;
	}
	dst = *dstp;
	array_reserve(dst, dst->a_count + src->a_count);
	memcpy(dst->a_data + dst->a_count, src->a_data,
	    sizeof (void *) * (size_t)src->a_count);
	dst->a_count += src->a_count;
	free(src->a_data);
	free(src);
	*srcp = NULL;
}

void
array_clear(array_t *a, void (*freefn)(void *, void *), void *private)
{
	int i;

	if (a == NULL)
		return;
	if (freefn != NULL) {
		for (i = 0; i < a->a_count; i++)
			freefn(a->a_data[i], private);
	}
	a->a_count = 0;
}

void
array_free(array_t **ap, void (*freefn)(void *, void *), void *private)
{
	array_t *a = *ap;

	if (a == NULL)
		return;
	array_clear(a, freefn, private);
	free(a->a_data);
	free(a);
	*ap = NULL;
}

void *
array_get(array_t *a, int idx)
{
	if (a == NULL)
		return (NULL);
	if (idx < 0)
		idx += a->a_count;
	if (idx < 0 || idx >= a->a_count)
		return (NULL);
	return (a->a_data[idx]);
}

int
array_count(array_t *a)
{
	return (a != NULL ? a->a_count : 0);
}

int
array_iter(array_t *a, int (*fn)(void *, void *), void *private)
{
	int sum = 0;
	int rc;
	int i;

	if (a == NULL)
		return (0);
	for (i = 0; i < a->a_count; i++) {
		if ((rc = fn(a->a_data[i], private)) < 0)
			return (rc);
		sum += rc;
	}
	return (sum);
}

int
array_filter(array_t *a, int (*fn)(void *, void *), void *private)
{
	int removed = 0;
	int kept = 0;
	int rc;
	int i;

	if (a == NULL)
		return (0);
	for (i = 0; i < a->a_count; i++) {
		rc = fn(a->a_data[i], private);
		if (rc < 0) {
			/* Keep the rest, unvisited, and stop. */
			memmove(a->a_data + kept, a->a_data + i,
			    sizeof (void *) * (size_t)(a->a_count - i));
			a->a_count = kept + (a->a_count - i);
			return (rc);
		}
		if (rc == ARRAY_REMOVE)
			removed++;
		else
			a->a_data[kept++] = a->a_data[i];
	}
	a->a_count = kept;
	return (removed);
}

/* A stable merge sort: equal elements keep their order. */
static void
array_msort(void **v, void **tmp, int n, int (*cmp)(void *, void *))
{
	int mid, i, j, k;

	if (n < 2)
		return;
	mid = n / 2;
	array_msort(v, tmp, mid, cmp);
	array_msort(v + mid, tmp, n - mid, cmp);
	for (i = 0, j = mid, k = 0; i < mid && j < n; )
		tmp[k++] = cmp(v[j], v[i]) < 0 ? v[j++] : v[i++];
	while (i < mid)
		tmp[k++] = v[i++];
	while (j < n)
		tmp[k++] = v[j++];
	memcpy(v, tmp, sizeof (void *) * (size_t)n);
}

void
array_sort(array_t *a, int (*cmp)(void *, void *))
{
	void **tmp;

	if (a == NULL || a->a_count < 2)
		return;
	tmp = xmalloc(sizeof (void *) * (size_t)a->a_count);
	array_msort(a->a_data, tmp, a->a_count, cmp);
	free(tmp);
}
