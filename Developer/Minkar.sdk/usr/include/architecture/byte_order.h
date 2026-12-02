/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The old NeXT byte-order calls, kept for the programs that still use
 * them: <libkern/OSByteOrder.h> has the current ones. A "long" here is
 * 32 bits, as in the format these calls were made for; a float or a
 * double travels as its bits in an NXSwappedFloat or NXSwappedDouble.
 * Written for Minkar in a clean room, from the interface of the system's
 * header (names and types, as the compiler reports them) and the values
 * its calls give, measured one by one.
 */

#ifndef _ARCHITECTURE_BYTE_ORDER_H_
#define _ARCHITECTURE_BYTE_ORDER_H_

#include <libkern/OSByteOrder.h>

typedef unsigned long		NXSwappedFloat;
typedef unsigned long long	NXSwappedDouble;

static __inline__ unsigned short
NXSwapShort(unsigned short x)
{
	return (unsigned short)OSSwapInt16(x);
}

static __inline__ unsigned int
NXSwapInt(unsigned int x)
{
	return OSSwapInt32(x);
}

static __inline__ unsigned long
NXSwapLong(unsigned long x)
{
	return (unsigned long)OSSwapInt32((uint32_t)x);
}

static __inline__ unsigned long long
NXSwapLongLong(unsigned long long x)
{
	return OSSwapInt64(x);
}

static __inline__ NXSwappedFloat
NXConvertHostFloatToSwapped(float x)
{
	union { float f; uint32_t u; } v;

	v.f = x;
	return (NXSwappedFloat)v.u;
}

static __inline__ float
NXConvertSwappedFloatToHost(NXSwappedFloat x)
{
	union { float f; uint32_t u; } v;

	v.u = (uint32_t)x;
	return v.f;
}

static __inline__ NXSwappedDouble
NXConvertHostDoubleToSwapped(double x)
{
	union { double d; uint64_t u; } v;

	v.d = x;
	return (NXSwappedDouble)v.u;
}

static __inline__ double
NXConvertSwappedDoubleToHost(NXSwappedDouble x)
{
	union { double d; uint64_t u; } v;

	v.u = (uint64_t)x;
	return v.d;
}

static __inline__ NXSwappedFloat
NXSwapFloat(NXSwappedFloat x)
{
	return (NXSwappedFloat)OSSwapInt32((uint32_t)x);
}

static __inline__ NXSwappedDouble
NXSwapDouble(NXSwappedDouble x)
{
	return (NXSwappedDouble)OSSwapInt64((uint64_t)x);
}

enum NXByteOrder {
	NX_UnknownByteOrder,
	NX_LittleEndian,
	NX_BigEndian
};

static __inline__ enum NXByteOrder
NXHostByteOrder(void)
{
#if defined(__LITTLE_ENDIAN__)
	return NX_LittleEndian;
#elif defined(__BIG_ENDIAN__)
	return NX_BigEndian;
#else
	return OSHostByteOrder() == OSLittleEndian ? NX_LittleEndian :
	    OSHostByteOrder() == OSBigEndian ? NX_BigEndian :
	    NX_UnknownByteOrder;
#endif
}

/*
 * Big- and little-endian values to and from the host's order: a swap
 * when the orders differ, the value itself otherwise.
 */
#if defined(__BIG_ENDIAN__)
#define _NX_FROM_BIG(swap, x)		(x)
#define _NX_FROM_LITTLE(swap, x)	swap(x)
#else
#define _NX_FROM_BIG(swap, x)		swap(x)
#define _NX_FROM_LITTLE(swap, x)	(x)
#endif

static __inline__ unsigned short
NXSwapBigShortToHost(unsigned short x)
{
	return _NX_FROM_BIG(NXSwapShort, x);
}

static __inline__ unsigned int
NXSwapBigIntToHost(unsigned int x)
{
	return _NX_FROM_BIG(NXSwapInt, x);
}

static __inline__ unsigned long
NXSwapBigLongToHost(unsigned long x)
{
	return _NX_FROM_BIG(NXSwapLong, (uint32_t)x);
}

static __inline__ unsigned long long
NXSwapBigLongLongToHost(unsigned long long x)
{
	return _NX_FROM_BIG(NXSwapLongLong, x);
}

static __inline__ double
NXSwapBigDoubleToHost(NXSwappedDouble x)
{
	return NXConvertSwappedDoubleToHost(_NX_FROM_BIG(NXSwapDouble, x));
}

static __inline__ float
NXSwapBigFloatToHost(NXSwappedFloat x)
{
	return NXConvertSwappedFloatToHost(_NX_FROM_BIG(NXSwapFloat, x));
}

static __inline__ unsigned short
NXSwapHostShortToBig(unsigned short x)
{
	return _NX_FROM_BIG(NXSwapShort, x);
}

static __inline__ unsigned int
NXSwapHostIntToBig(unsigned int x)
{
	return _NX_FROM_BIG(NXSwapInt, x);
}

static __inline__ unsigned long
NXSwapHostLongToBig(unsigned long x)
{
	return _NX_FROM_BIG(NXSwapLong, (uint32_t)x);
}

static __inline__ unsigned long long
NXSwapHostLongLongToBig(unsigned long long x)
{
	return _NX_FROM_BIG(NXSwapLongLong, x);
}

static __inline__ NXSwappedDouble
NXSwapHostDoubleToBig(double x)
{
	return _NX_FROM_BIG(NXSwapDouble, NXConvertHostDoubleToSwapped(x));
}

static __inline__ NXSwappedFloat
NXSwapHostFloatToBig(float x)
{
	return _NX_FROM_BIG(NXSwapFloat, NXConvertHostFloatToSwapped(x));
}

static __inline__ unsigned short
NXSwapLittleShortToHost(unsigned short x)
{
	return _NX_FROM_LITTLE(NXSwapShort, x);
}

static __inline__ unsigned int
NXSwapLittleIntToHost(unsigned int x)
{
	return _NX_FROM_LITTLE(NXSwapInt, x);
}

static __inline__ unsigned long
NXSwapLittleLongToHost(unsigned long x)
{
	return _NX_FROM_LITTLE(NXSwapLong, (uint32_t)x);
}

static __inline__ unsigned long long
NXSwapLittleLongLongToHost(unsigned long long x)
{
	return _NX_FROM_LITTLE(NXSwapLongLong, x);
}

static __inline__ double
NXSwapLittleDoubleToHost(NXSwappedDouble x)
{
	return NXConvertSwappedDoubleToHost(_NX_FROM_LITTLE(NXSwapDouble, x));
}

static __inline__ float
NXSwapLittleFloatToHost(NXSwappedFloat x)
{
	return NXConvertSwappedFloatToHost(_NX_FROM_LITTLE(NXSwapFloat, x));
}

static __inline__ unsigned short
NXSwapHostShortToLittle(unsigned short x)
{
	return _NX_FROM_LITTLE(NXSwapShort, x);
}

static __inline__ unsigned int
NXSwapHostIntToLittle(unsigned int x)
{
	return _NX_FROM_LITTLE(NXSwapInt, x);
}

static __inline__ unsigned long
NXSwapHostLongToLittle(unsigned long x)
{
	return _NX_FROM_LITTLE(NXSwapLong, (uint32_t)x);
}

static __inline__ unsigned long long
NXSwapHostLongLongToLittle(unsigned long long x)
{
	return _NX_FROM_LITTLE(NXSwapLongLong, x);
}

static __inline__ NXSwappedDouble
NXSwapHostDoubleToLittle(double x)
{
	return _NX_FROM_LITTLE(NXSwapDouble, NXConvertHostDoubleToSwapped(x));
}

static __inline__ NXSwappedFloat
NXSwapHostFloatToLittle(float x)
{
	return _NX_FROM_LITTLE(NXSwapFloat, NXConvertHostFloatToSwapped(x));
}

#undef _NX_FROM_BIG
#undef _NX_FROM_LITTLE

#endif /* _ARCHITECTURE_BYTE_ORDER_H_ */
