/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * lsl::UUID: a 128-bit identifier (a Mach-O LC_UUID, a shared cache's or a
 * volume's UUID) held by value, as dyld's callers use it:
 *
 * - made empty (all zero bytes), or from the 16 raw bytes it starts at
 *   (a uuid_t, a uint8_t* or a std::byte* into a serialized buffer), also
 *   implicitly ("lsl::UUID u = rawUUID;" in ExternallyViewableState.cpp);
 * - empty() and a boolean test: whether it is not all zeros (an image
 *   without LC_UUID, a volume that did not report one);
 * - begin()/end() over its 16 bytes, in the order they were given (the
 *   compact info serializes them that way, ProcessAtlas.cpp);
 * - compared for equality and ordered, byte by byte (OrderedSet,
 *   OrderedMap and std::lower_bound sort and search them);
 * - dumpStr(): its text form (8-4-4-4-12 hexadecimal digits, upper case,
 *   as dyld's other messages print UUIDs) into a buffer of at least 37
 *   characters (ProcessSnapshot::dump() in ProcessAtlas.cpp).
 */

#ifndef LSL_UUID_h
#define LSL_UUID_h

#include <stdint.h>
#include <string.h>

#include <compare>
#include <cstddef>

#include "Defines.h"

namespace lsl {

struct VIS_HIDDEN UUID {
	static constexpr size_t kSize = 16;

	UUID() = default;
	UUID(const uint8_t *bytes) { copyFrom(bytes); }
	UUID(const std::byte *bytes) { copyFrom(bytes); }

	bool empty() const {
		for (std::byte b : _bytes) {
			if (b != std::byte{0})
				return false;
		}
		return true;
	}
	explicit operator bool() const { return !empty(); }

	const std::byte *begin() const { return &_bytes[0]; }
	const std::byte *end() const { return &_bytes[kSize]; }

	void dumpStr(char *out) const {
		static const char kHex[] = "0123456789ABCDEF";
		char *p = out;
		for (size_t i = 0; i < kSize; ++i) {
			if (i == 4 || i == 6 || i == 8 || i == 10)
				*p++ = '-';
			uint8_t v = (uint8_t)_bytes[i];
			*p++ = kHex[v >> 4];
			*p++ = kHex[v & 0xf];
		}
		*p = '\0';
	}

	friend bool operator==(const UUID &a, const UUID &b) {
		return memcmp(a._bytes, b._bytes, kSize) == 0;
	}
	friend std::strong_ordering operator<=>(const UUID &a, const UUID &b) {
		int c = memcmp(a._bytes, b._bytes, kSize);
		if (c < 0)
			return std::strong_ordering::less;
		if (c > 0)
			return std::strong_ordering::greater;
		return std::strong_ordering::equal;
	}

private:
	void copyFrom(const void *bytes) {
		if (bytes != nullptr)
			memcpy(_bytes, bytes, kSize);
	}

	std::byte _bytes[kSize] = {};
};

static_assert(sizeof(UUID) == UUID::kSize, "a UUID is its 16 bytes");

} // namespace lsl

#endif /* LSL_UUID_h */
