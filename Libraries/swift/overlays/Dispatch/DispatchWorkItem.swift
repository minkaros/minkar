// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// DispatchWorkItem's initializer without a quality of service, which the
// designated apps' binaries import (~/importados-swift.tsv of the
// swift-overlays group, 17 Dec 2026) beside Swift 5.4's
// init(qos:flags:block:): the same work item, at .unspecified.

extension DispatchWorkItem {
    public convenience init(flags: DispatchWorkItemFlags, block: @escaping @convention(block) () -> Void) {
        self.init(qos: .unspecified, flags: flags, block: block)
    }
}
