/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * lsl::Vector<T>: a growable array whose storage comes from an
 * lsl::Allocator, for dyld, which has neither operator new nor a C++
 * library to link (minkar/libcxx_support.cpp). Its interface is the part
 * of std::vector's that dyld's callers use, with an allocator passed by
 * reference where they pass one:
 *
 * - Vector(Allocator&), Vector(first, last, Allocator&), a copy onto a
 *   given allocator (ProcessAtlas.cpp) and moves; Vector<T>::make(Allocator&),
 *   a vector that lives in the allocator (ExternallyViewableState.cpp);
 * - contiguous storage: the iterators are pointers (std::lower_bound,
 *   "i - begin()" in ProcessAtlas.cpp, std::span over data()/size());
 * - STACK_ALLOC_VECTOR(type, name, count): a Vector<type> named name whose
 *   first count elements fit in a stack allocator of the caller's frame
 *   (Allocator.h's STACK_ALLOCATOR); it grows past that like any other.
 *
 * Growth asks the allocator to extend the block in place first
 * (Allocator::realloc), then moves the elements to a block twice as big.
 */

#ifndef LSL_Vector_h
#define LSL_Vector_h

#include <stddef.h>
#include <stdint.h>

#include <iterator>
#include <new>
#include <type_traits>
#include <utility>

#include "Defines.h"
#include "Allocator.h"

namespace lsl {

template<typename T>
struct VIS_HIDDEN Vector {
	using value_type =		T;
	using size_type =		size_t;
	using iterator =		T*;
	using const_iterator =		const T*;

	explicit Vector(Allocator& allocator) : _allocator(&allocator) {}

	template<class InputIt>
	    requires (!std::is_integral_v<InputIt>)
	Vector(InputIt first, InputIt last, Allocator& allocator) : _allocator(&allocator) {
		if constexpr (std::is_base_of_v<std::forward_iterator_tag,
		    typename std::iterator_traits<InputIt>::iterator_category>)
			reserve((size_type)std::distance(first, last));
		for (; first != last; ++first)
			emplace_back(*first);
	}

	Vector(const Vector& other, Allocator& allocator) : _allocator(&allocator) {
		reserve(other._size);
		for (const T& v : other)
			emplace_back(v);
	}

	Vector(Vector&& other) noexcept
	    : _allocator(other._allocator), _data(other._data), _size(other._size),
	      _capacity(other._capacity) {
		other._data = nullptr;
		other._size = 0;
		other._capacity = 0;
	}

	~Vector() { release(); }

	Vector& operator=(Vector&& other) noexcept {
		if (this != &other) {
			release();
			_allocator = other._allocator;
			_data = other._data;
			_size = other._size;
			_capacity = other._capacity;
			other._data = nullptr;
			other._size = 0;
			other._capacity = 0;
		}
		return *this;
	}

	// A vector placed in the allocator it allocates from.
	static Vector* make(Allocator& allocator) {
		void* storage = allocator.aligned_alloc(alignof(Vector), sizeof(Vector));
		return new (storage) Vector(allocator);
	}

	Allocator* allocator() const { return _allocator; }

	size_type size() const { return _size; }
	bool empty() const { return _size == 0; }

	T* data() { return _data; }
	const T* data() const { return _data; }
	iterator begin() { return _data; }
	iterator end() { return _data + _size; }
	const_iterator begin() const { return _data; }
	const_iterator end() const { return _data + _size; }

	T& operator[](size_type i) {
		assert(i < _size);
		return _data[i];
	}
	const T& operator[](size_type i) const {
		assert(i < _size);
		return _data[i];
	}

	const T& back() const { return (*this)[_size - 1]; }

	void reserve(size_type n) {
		if (n <= _capacity)
			return;
		if (_data != nullptr && _allocator->realloc(_data, n * sizeof(T))) {
			_capacity = n;
			return;
		}
		T* fresh = (T*)_allocator->aligned_alloc(alignof(T) < 16 ? 16 : alignof(T), n * sizeof(T));
		assert(fresh != nullptr);
		for (size_type i = 0; i < _size; ++i) {
			new (&fresh[i]) T(std::move(_data[i]));
			_data[i].~T();
		}
		if (_data != nullptr)
			_allocator->free(_data);
		_data = fresh;
		_capacity = n;
	}

	void resize(size_type n) {
		if (n < _size) {
			destroy(_data + n, _data + _size);
			_size = n;
			return;
		}
		reserve(n);
		for (; _size < n; ++_size)
			new (&_data[_size]) T();
	}

	void clear() {
		destroy(_data, _data + _size);
		_size = 0;
	}

	void push_back(const T& value) { emplace_back(value); }
	void push_back(T&& value) { emplace_back(std::move(value)); }

	template<class... Args>
	T& emplace_back(Args&&... args) {
		if (_size == _capacity) {
			// The argument may be an element of this vector: build the
			// new element before the storage moves.
			T tmp(std::forward<Args>(args)...);
			grow(_size + 1);
			new (&_data[_size]) T(std::move(tmp));
		} else {
			new (&_data[_size]) T(std::forward<Args>(args)...);
		}
		return _data[_size++];
	}

	void pop_back() {
		assert(_size > 0);
		_data[--_size].~T();
	}

	iterator insert(const_iterator pos, size_type count, const T& value) {
		size_type at = (size_type)(pos - _data);
		assert(at <= _size);
		if (count == 0)
			return _data + at;
		T copy(value);
		if (_size + count > _capacity)
			grow(_size + count);
		openGap(at, count);
		for (size_type i = 0; i < count; ++i)
			new (&_data[at + i]) T(copy);
		_size += count;
		return _data + at;
	}

	template<class InputIt>
	    requires (!std::is_integral_v<InputIt>)
	iterator insert(const_iterator pos, InputIt first, InputIt last) {
		size_type at = (size_type)(pos - _data);
		assert(at <= _size);
		if constexpr (std::is_base_of_v<std::forward_iterator_tag,
		    typename std::iterator_traits<InputIt>::iterator_category>) {
			size_type count = (size_type)std::distance(first, last);
			if (count == 0)
				return _data + at;
			// The range may be part of this vector: copy it out first.
			Vector copy(first, last, *_allocator);
			if (_size + count > _capacity)
				grow(_size + count);
			openGap(at, count);
			for (size_type i = 0; i < count; ++i)
				new (&_data[at + i]) T(std::move(copy._data[i]));
			_size += count;
		} else {
			size_type i = at;
			for (; first != last; ++first, ++i)
				emplace(_data + i, *first);
		}
		return _data + at;
	}

	iterator erase(const_iterator pos) {
		return erase(pos, pos + 1);
	}

	iterator erase(const_iterator first, const_iterator last) {
		size_type from = (size_type)(first - _data);
		size_type to = (size_type)(last - _data);
		assert(from <= to && to <= _size);
		if (from == to)
			return _data + from;
		size_type out = from;
		for (size_type in = to; in < _size; ++in, ++out)
			_data[out] = std::move(_data[in]);
		destroy(_data + out, _data + _size);
		_size = out;
		return _data + from;
	}

private:
	static void destroy(T* first, T* last) {
		if constexpr (!std::is_trivially_destructible_v<T>) {
			for (; first != last; ++first)
				first->~T();
		}
	}

	void grow(size_type needed) {
		size_type n = _capacity ? _capacity * 2 : 4;
		if (n < needed)
			n = needed;
		reserve(n);
	}

	// Moves elements [at, _size) count places up, into raw storage the
	// caller has reserved, leaving [at, at + count) destroyed.
	void openGap(size_type at, size_type count) {
		for (size_type i = _size; i > at; --i) {
			new (&_data[i - 1 + count]) T(std::move(_data[i - 1]));
			_data[i - 1].~T();
		}
	}

	void release() {
		clear();
		if (_data != nullptr)
			_allocator->free(_data);
		_data = nullptr;
		_capacity = 0;
	}

	Allocator*	_allocator = nullptr;
	T*		_data = nullptr;
	size_type	_size = 0;
	size_type	_capacity = 0;
};

} // namespace lsl

// A Vector<_type> named _name with room for _count elements in a stack
// allocator of the calling frame (its storage lives until the function
// returns; the vector and its allocator end with the enclosing scope).
#define STACK_ALLOC_VECTOR(_type, _name, _count) \
	STACK_ALLOCATOR(__##_name##_vectorAllocator, sizeof(_type) * (_count) + 64); \
	lsl::Vector<_type> _name(__##_name##_vectorAllocator); \
	_name.reserve(_count)

#endif /* LSL_Vector_h */
