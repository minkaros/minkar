/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <architecture/byte_order.h>: the NX byte-order interface, kept for the
 * sources that still use it (<mach-o/arch.h>, <mach-o/swap.h>, kxld,
 * kext_tools). New code should use <libkern/OSByteOrder.h>, on which this
 * header is built.
 *
 *   enum NXByteOrder   NX_UnknownByteOrder, NX_LittleEndian, NX_BigEndian
 *   NXHostByteOrder()  the byte order of the machine compiled for
 *   NXSwap{Short,Int,Long,LongLong}(x)
 *                      x with its bytes reversed: 2, 4, 4 and 8 bytes. Long
 *                      reverses 4 bytes on LP64 too: <mach-o/fat.h> gives
 *                      FAT_CIGAM (0xbebafeca) as NXSwapLong(FAT_MAGIC)
 *                      (0xcafebabe), and FAT_CIGAM_64 likewise
 *   NXSwap{Big,Little}<T>ToHost(x), NXSwapHost<T>To{Big,Little}(x)
 *                      for T in Short, Int, Long, LongLong, Float, Double
 *   NXSwappedFloat, NXSwappedDouble, NXConvert{Host,Swapped}<T>To{...}()
 *                      a float or a double as the bits of an integer of its
 *                      size, so that a swapped value is never loaded into
 *                      a floating-point register
 *
 * MINKAR-INTERFACE-UNSOURCED: the types of NXSwappedFloat and
 * NXSwappedDouble and of the functions that take or give them, and the
 * argument and result type of the NXSwap*Long* functions. No allowed input
 * gives them, and they cannot be measured on the reference build without
 * compiling against the header this one replaces.
 */

#ifndef _ARCHITECTURE_BYTE_ORDER_H_
#define _ARCHITECTURE_BYTE_ORDER_H_

#include <libkern/OSByteOrder.h>

typedef unsigned int            NXSwappedFloat;
typedef unsigned long long      NXSwappedDouble;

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
	return NX_UnknownByteOrder;
#endif
}

/* Reversing the bytes. */

static __inline__ unsigned short
NXSwapShort(unsigned short x)
{
	return (unsigned short)OSSwapInt16((uint16_t)x);
}

static __inline__ unsigned int
NXSwapInt(unsigned int x)
{
	return (unsigned int)OSSwapInt32((uint32_t)x);
}

static __inline__ unsigned long
NXSwapLong(unsigned long x)
{
	return (unsigned long)OSSwapInt32((uint32_t)x);
}

static __inline__ unsigned long long
NXSwapLongLong(unsigned long long x)
{
	return (unsigned long long)OSSwapInt64((uint64_t)x);
}

/* Floating point as integer bits. */

static __inline__ NXSwappedFloat
NXConvertHostFloatToSwapped(float x)
{
	union { float f; NXSwappedFloat u; } v;

	v.f = x;
	return v.u;
}

static __inline__ float
NXConvertSwappedFloatToHost(NXSwappedFloat x)
{
	union { float f; NXSwappedFloat u; } v;

	v.u = x;
	return v.f;
}

static __inline__ NXSwappedDouble
NXConvertHostDoubleToSwapped(double x)
{
	union { double d; NXSwappedDouble u; } v;

	v.d = x;
	return v.u;
}

static __inline__ double
NXConvertSwappedDoubleToHost(NXSwappedDouble x)
{
	union { double d; NXSwappedDouble u; } v;

	v.u = x;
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

/*
 * Between a byte order and the host's: a swap when they differ, the value
 * itself when they do not.
 */

#if defined(__BIG_ENDIAN__)
#define __NX_FROM_BIG(swap, x)          (x)
#define __NX_FROM_LITTLE(swap, x)       swap(x)
#else
#define __NX_FROM_BIG(swap, x)          swap(x)
#define __NX_FROM_LITTLE(swap, x)       (x)
#endif

/*
 * A Long is a 4-byte quantity in this interface: <mach-o/fat.h> gives
 * FAT_CIGAM (0xbebafeca) as NXSwapLong(FAT_MAGIC) (0xcafebabe). So the
 * Long conversions between little-endian and the host give those 4 bytes
 * whether or not they swap them, as the big-endian ones do through
 * NXSwapLong: on a little-endian host the upper half of an LP64 long is
 * not carried over.
 */
#if defined(__BIG_ENDIAN__)
#define __NX_LITTLE_LONG(x)             NXSwapLong(x)
#else
#define __NX_LITTLE_LONG(x)             ((unsigned long)(uint32_t)(x))
#endif

static __inline__ unsigned short
NXSwapBigShortToHost(unsigned short x)
{
	return __NX_FROM_BIG(NXSwapShort, x);
}

static __inline__ unsigned int
NXSwapBigIntToHost(unsigned int x)
{
	return __NX_FROM_BIG(NXSwapInt, x);
}

static __inline__ unsigned long
NXSwapBigLongToHost(unsigned long x)
{
	return __NX_FROM_BIG(NXSwapLong, x);
}

static __inline__ unsigned long long
NXSwapBigLongLongToHost(unsigned long long x)
{
	return __NX_FROM_BIG(NXSwapLongLong, x);
}

static __inline__ double
NXSwapBigDoubleToHost(NXSwappedDouble x)
{
	return NXConvertSwappedDoubleToHost(__NX_FROM_BIG(NXSwapDouble, x));
}

static __inline__ float
NXSwapBigFloatToHost(NXSwappedFloat x)
{
	return NXConvertSwappedFloatToHost(__NX_FROM_BIG(NXSwapFloat, x));
}

static __inline__ unsigned short
NXSwapHostShortToBig(unsigned short x)
{
	return __NX_FROM_BIG(NXSwapShort, x);
}

static __inline__ unsigned int
NXSwapHostIntToBig(unsigned int x)
{
	return __NX_FROM_BIG(NXSwapInt, x);
}

static __inline__ unsigned long
NXSwapHostLongToBig(unsigned long x)
{
	return __NX_FROM_BIG(NXSwapLong, x);
}

static __inline__ unsigned long long
NXSwapHostLongLongToBig(unsigned long long x)
{
	return __NX_FROM_BIG(NXSwapLongLong, x);
}

static __inline__ NXSwappedDouble
NXSwapHostDoubleToBig(double x)
{
	return __NX_FROM_BIG(NXSwapDouble, NXConvertHostDoubleToSwapped(x));
}

static __inline__ NXSwappedFloat
NXSwapHostFloatToBig(float x)
{
	return __NX_FROM_BIG(NXSwapFloat, NXConvertHostFloatToSwapped(x));
}

static __inline__ unsigned short
NXSwapLittleShortToHost(unsigned short x)
{
	return __NX_FROM_LITTLE(NXSwapShort, x);
}

static __inline__ unsigned int
NXSwapLittleIntToHost(unsigned int x)
{
	return __NX_FROM_LITTLE(NXSwapInt, x);
}

static __inline__ unsigned long
NXSwapLittleLongToHost(unsigned long x)
{
	return __NX_LITTLE_LONG(x);
}

static __inline__ unsigned long long
NXSwapLittleLongLongToHost(unsigned long long x)
{
	return __NX_FROM_LITTLE(NXSwapLongLong, x);
}

static __inline__ double
NXSwapLittleDoubleToHost(NXSwappedDouble x)
{
	return NXConvertSwappedDoubleToHost(__NX_FROM_LITTLE(NXSwapDouble, x));
}

static __inline__ float
NXSwapLittleFloatToHost(NXSwappedFloat x)
{
	return NXConvertSwappedFloatToHost(__NX_FROM_LITTLE(NXSwapFloat, x));
}

static __inline__ unsigned short
NXSwapHostShortToLittle(unsigned short x)
{
	return __NX_FROM_LITTLE(NXSwapShort, x);
}

static __inline__ unsigned int
NXSwapHostIntToLittle(unsigned int x)
{
	return __NX_FROM_LITTLE(NXSwapInt, x);
}

static __inline__ unsigned long
NXSwapHostLongToLittle(unsigned long x)
{
	return __NX_LITTLE_LONG(x);
}

static __inline__ unsigned long long
NXSwapHostLongLongToLittle(unsigned long long x)
{
	return __NX_FROM_LITTLE(NXSwapLongLong, x);
}

static __inline__ NXSwappedDouble
NXSwapHostDoubleToLittle(double x)
{
	return __NX_FROM_LITTLE(NXSwapDouble, NXConvertHostDoubleToSwapped(x));
}

static __inline__ NXSwappedFloat
NXSwapHostFloatToLittle(float x)
{
	return __NX_FROM_LITTLE(NXSwapFloat, NXConvertHostFloatToSwapped(x));
}

#undef __NX_FROM_BIG
#undef __NX_FROM_LITTLE
#undef __NX_LITTLE_LONG

#endif /* _ARCHITECTURE_BYTE_ORDER_H_ */
