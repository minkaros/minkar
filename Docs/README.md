# Minkar's documentation

Every document in `Docs/`, one line each, grouped by what the reader wants. Last
reviewed: 2026-12-25.

## Start here

- [README](../README.md) — what Minkar is, what works, where to start.
- [BUILDING.md](BUILDING.md) — build the tree, make an image and boot it in QEMU.
- [CONTRIBUTING.md](CONTRIBUTING.md) — how to contribute, the first tasks, the rules for code and documentation.

## Plan and status

- [ROADMAP.md](ROADMAP.md) — the goal, the releases, and every open phase and lane.
- [Progress.md](Progress.md) — the state at a glance, generated from `progress/status.toml`.
- [Compatibility.md](Compatibility.md) — how far each designated app gets, and the frameworks they ask for.
- [Releases/25.5.1.md](Releases/25.5.1.md) — the notes of Minkar 25.5.1, a security release: what was wrong, what to do.
- [Releases/25.5.2.md](Releases/25.5.2.md) — the notes of Minkar 25.5.2, a security release: what was wrong, what to do.
- [Releases/25.5.3.md](Releases/25.5.3.md) — the notes of Minkar 25.5.3, a security release: what was wrong, what to do.
- [Releases/Publishing.md](Releases/Publishing.md) — the steps to publish a release, and its gates.
- [SECURITY.md](../SECURITY.md) — which versions get fixes, and how to report a security problem.

## Design and reference

- [Atlas.md](Atlas.md) — the desktop: its rules, how each part is built, the open milestones.
- [WindowServer.md](WindowServer.md) — the window server: process, protocol, compositing, input.
- [SwiftUI.md](SwiftUI.md) — SwiftUI's design: Minkar's own layer on a SwiftCrossUI-based engine.
- [GPU.md](GPU.md) — the GPU families, their steps, the performance requirement and the measurements.
- [Structure.md](Structure.md) — the repository's structure and the steps that move parts out.
- [SourceMap.md](SourceMap.md) — where things are in the tree, and in what order they build.
- [Userland.md](Userland.md) — the commands: policy, origins and coverage.
- [Licensing.md](Licensing.md) — replacing the code still under the APSL 1.x: state and milestones, the clean room, and the interface values without a source.
- [Hardware.md](Hardware.md) — the reference machines and what works on each.
- [BootArgs.md](BootArgs.md) — the loader's and the kernel's boot arguments.

## Decisions

- [Decisions.md](Decisions.md) — every decision, one line each, newest first.
- [ADR/](ADR/) — architecture decision records: [0001](ADR/0001-Kernel-Entitlements.md) kernel entitlements, [0002](ADR/0002-GPU-First-Family.md) the GPU families, [0003](ADR/0003-Kernel-Upgrade.md) the move to Darwin 25, [0004](ADR/0004-App-Sandbox.md) the app sandbox, [0005](ADR/0005-Audio-And-Media.md) audio and media, [0006](ADR/0006-WebKit.md) WebKit, [0007](ADR/0007-Product-Version.md) the release and the reported version, [0008](ADR/0008-CF-Bridge-Symbols.md) the bridged classes, [0009](ADR/0009-Security-Framework.md) Security, [0010](ADR/0010-App-Permissions.md) asking for notifications and the microphone.

## Past releases

Kept as history. None of them gets fixes: do not use them.

- [Releases/25.5.0.md](Releases/25.5.0.md) — the notes of Minkar 25.5.0; its images were withdrawn.
- [Releases/19.6.0.md](Releases/19.6.0.md) — the notes of Minkar 19.6.0, the first release: end of life.
