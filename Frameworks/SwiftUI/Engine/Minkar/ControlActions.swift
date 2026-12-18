// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// A control's action as a closure, for the AppKit backend (in place of
// SwiftCrossUI's two gist-derived helpers, ObjectAssociation.swift and
// NSControl+ActionClosure.swift, which prepare.sh leaves out: the gist
// states no license). Setting onAction makes a small target object that
// calls the closure, keeps it with the control, and points the control's
// target and action at it.
import AppKit
import ObjectiveC

@MainActor
private final class ControlActionTarget: NSObject {
    let closure: (NSControl) -> Void

    init(_ closure: @escaping (NSControl) -> Void) {
        self.closure = closure
    }

    @objc func performAction(_ sender: Any?) {
        if let control = sender as? NSControl {
            closure(control)
        }
    }
}

@MainActor
private var controlActionTargetKey: UInt8 = 0

extension NSControl {
    var onAction: ((NSControl) -> Void)? {
        get {
            (objc_getAssociatedObject(self, &controlActionTargetKey) as? ControlActionTarget)?.closure
        }
        set {
            guard let newValue else {
                objc_setAssociatedObject(self, &controlActionTargetKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                target = nil
                action = nil
                return
            }
            let actionTarget = ControlActionTarget(newValue)
            objc_setAssociatedObject(self, &controlActionTargetKey, actionTarget, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            target = actionTarget
            action = #selector(ControlActionTarget.performAction(_:))
        }
    }
}
