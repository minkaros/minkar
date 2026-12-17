// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The CoreMedia overlay (libswiftCoreMedia): CMTime's Swift initializers
// and comparisons, as far as the designated apps import them
// (~/importados-swift.tsv of the swift-overlays group, 17 Dec 2026).
// Swift 5.4 does not have it in the open; Minkar's own, written from the
// public documentation of CoreMedia's Swift API (CMTime(value:timescale:),
// CMTime(seconds:preferredTimescale:), seconds, and CMTime's Comparable
// operators), on the tree's CoreMedia functions (CMTime.h).

@_exported import CoreMedia

extension CMTime {
    /// A time of `value` / `timescale` seconds (CMTimeMake).
    public init(value: CMTimeValue, timescale: CMTimeScale) {
        self = CMTimeMake(value, timescale)
    }

    /// A time of `seconds`, in `preferredTimescale` (CMTimeMakeWithSeconds).
    public init(seconds: Double, preferredTimescale: CMTimeScale) {
        self = CMTimeMakeWithSeconds(seconds, preferredTimescale)
    }

    /// The time in seconds (CMTimeGetSeconds).
    public var seconds: Double {
        return CMTimeGetSeconds(self)
    }
}

// CMTimeCompare orders times as CoreMedia does (invalid, negative infinity,
// numbers, positive infinity, indefinite).
extension CMTime: Equatable, Comparable {
    public static func == (time1: CMTime, time2: CMTime) -> Bool {
        return CMTimeCompare(time1, time2) == 0
    }

    public static func < (time1: CMTime, time2: CMTime) -> Bool {
        return CMTimeCompare(time1, time2) < 0
    }

    public static func <= (time1: CMTime, time2: CMTime) -> Bool {
        return CMTimeCompare(time1, time2) <= 0
    }

    public static func > (time1: CMTime, time2: CMTime) -> Bool {
        return CMTimeCompare(time1, time2) > 0
    }

    public static func >= (time1: CMTime, time2: CMTime) -> Bool {
        return CMTimeCompare(time1, time2) >= 0
    }
}
