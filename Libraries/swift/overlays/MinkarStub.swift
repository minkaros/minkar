// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Noisy stubs in Minkar's own overlays: a function an app calls that
// Minkar does not implement says so once, in the system log (subsystem
// org.minkar.stubs), through libsystem_trace's _minkar_stub, as the
// C and Objective-C stubs do (<minkar/stub.h>). Compiled into each of
// those overlays (internal to each).

@_implementationOnly import _MinkarOverlaySupport

/// Logs `what` once, naming the overlay's image (the address of `dso`).
@inline(never)
internal func _minkarStub(_ what: StaticString, _ dso: UnsafeRawPointer = #dsohandle) {
    if what.hasPointerRepresentation {
        _minkar_stub(UnsafeRawPointer(what.utf8Start).assumingMemoryBound(to: CChar.self), dso)
    } else {
        what.description.withCString { _minkar_stub($0, dso) }
    }
}
