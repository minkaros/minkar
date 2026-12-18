// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The Virtualization overlay (libswiftVirtualization): VZVirtualMachine's
// start, pause and resume with a Result handler (API 20), as far as the
// designated apps import them (~/importados-swift.tsv of the
// swift-overlays group, 17 Dec 2026). Swift 5.4 does not have it; Minkar's
// own, written from the public documentation of Virtualization's Swift
// API (start(completionHandler:), pause(completionHandler:),
// resume(completionHandler:)) and of the Objective-C methods they stand on
// (startWithCompletionHandler:, pauseWithCompletionHandler:,
// resumeWithCompletionHandler:, whose handler gets an NSError or nil).
//
// The tree has no Virtualization framework: each method carries the
// apps' symbol name with @_silgen_name, in an extension of NSObject (the
// same calling convention as a method of VZVirtualMachine), behind the
// MinkarABI SPI, and calls the Objective-C method when the object has it.
// When it does not, it is a noisy stub and the handler gets
// CocoaError.featureUnsupported. Only the library is installed.

@_exported import Foundation

private typealias VMReply = @convention(block) (NSError?) -> Void
private typealias VMIMP = @convention(c) (AnyObject, Selector, VMReply) -> Void

extension NSObject {
    /// Calls `selector` (a method taking a handler that gets an NSError or
    /// nil), or says it is a stub and fails.
    private func _minkarVirtualMachine(_ selector: Selector, _ what: StaticString,
                                       _ completionHandler: @escaping (Result<Void, Error>) -> Void) {
        guard responds(to: selector) else {
            _minkarStub(what)
            completionHandler(.failure(CocoaError(.featureUnsupported)))
            return
        }
        let imp = unsafeBitCast(method(for: selector), to: VMIMP.self)
        imp(self, selector) { error in
            completionHandler(error.map { .failure($0) } ?? .success(()))
        }
    }

    /// VZVirtualMachine.start(completionHandler:).
    @_spi(MinkarABI)
    @_silgen_name("$sSo16VZVirtualMachineC14VirtualizationE5start17completionHandleryys6ResultOyyts5Error_pGc_tF")
    public func _minkarVirtualMachineStart(completionHandler: @escaping (Result<Void, Error>) -> Void) {
        _minkarVirtualMachine(Selector(("startWithCompletionHandler:")),
                              "VZVirtualMachine.start(completionHandler:)", completionHandler)
    }

    /// VZVirtualMachine.pause(completionHandler:).
    @_spi(MinkarABI)
    @_silgen_name("$sSo16VZVirtualMachineC14VirtualizationE5pause17completionHandleryys6ResultOyyts5Error_pGc_tF")
    public func _minkarVirtualMachinePause(completionHandler: @escaping (Result<Void, Error>) -> Void) {
        _minkarVirtualMachine(Selector(("pauseWithCompletionHandler:")),
                              "VZVirtualMachine.pause(completionHandler:)", completionHandler)
    }

    /// VZVirtualMachine.resume(completionHandler:).
    @_spi(MinkarABI)
    @_silgen_name("$sSo16VZVirtualMachineC14VirtualizationE6resume17completionHandleryys6ResultOyyts5Error_pGc_tF")
    public func _minkarVirtualMachineResume(completionHandler: @escaping (Result<Void, Error>) -> Void) {
        _minkarVirtualMachine(Selector(("resumeWithCompletionHandler:")),
                              "VZVirtualMachine.resume(completionHandler:)", completionHandler)
    }
}
