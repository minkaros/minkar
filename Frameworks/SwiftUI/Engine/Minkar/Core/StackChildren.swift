// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The children a stack lays out with its cache. In SwiftCrossUI the
// generated tuple views' children (TupleViewChildren) did this; the tuples
// are not built (SU2 step 2), so a stack's content is a ForEach, whose
// children keep the same cache.

protocol StackChildren: ViewGraphNodeChildren {
    @MainActor
    var stackLayoutCache: StackLayoutCache { get nonmutating set }
}
