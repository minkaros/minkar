# Contributing to Minkar

How to help Minkar: where to start, the rules for code and documentation, and how work
reaches `devel`. For anyone about to send a first change. Last reviewed: 2027-01-01.
Spanish copy: [CONTRIBUTING.es.md](CONTRIBUTING.es.md).

## Where to start

1. **Pick an app that does not run yet.** [Compatibility.md](Compatibility.md) lists each
   designated app, how far its published binary gets (`no-load`, `at-start`,
   `no-window`…) and the reason, often the missing library or symbol. That reason is the
   task.
2. **Read a framework's stub log.** Every unimplemented method or function logs its first
   call under the subsystem `org.minkar.stubs`. Run the app in the image, then
   `log show --predicate 'subsystem == "org.minkar.stubs"'`: the calls listed are what the
   app needs, in the order it used them.
3. **Pass the tests before proposing a change.** Build the stage you touched (`bmake
   ONLY_STAGE=<stage> <stage>`), then `bmake layers-check`, gate M2 (`boottest GATE=M2`)
   for anything in the base system, gate M4 for the window server or AppKit, gate BC
   (`bmake bc-check`) for a change aimed at an app, and `bmake progress` with no
   difference. [BUILDING.md](BUILDING.md) says how.

Other ways to help: test on your hardware ([Hardware.md](Hardware.md)), report bugs, and
improve the documentation.

## Code of Conduct

We expect everyone interacting with this project to adhere to the [Contributor Covenant](CODE_OF_CONDUCT.md).

## What is needed

The open work is in [ROADMAP.md](ROADMAP.md) and the [open issues](https://github.com/minkaros/minkar/issues).
The skills needed most: C and C++, Objective-C, Swift, x86-64 assembly, the toolchain and
linker, Darwin kernel and kext programming, and graphics.


## Join the community

Join the [discussions](https://github.com/minkaros/minkar/discussions) to meet other users and developers.

## Reporting Issues

If you have found a security issue, please _do not_ open a GitHub issue. Please email minkaros@outlook.com instead.

For everything else, please first check the [open issues](https://github.com/minkaros/minkar/issues) to make sure it doesn't already exist. If it does, you can add a "me too" comment with additional information or give it a "+1" response to bump the priority. If not, please log a new issue giving as much detail as you can how to reproduce the problem.

## Ground rules

Please don't submit general questions or support requests to the issue tracker. There are [discussion boards](https://github.com/minkaros/minkar/discussions) for that.

Follow the code of conduct.

New code is licensed under the BSD 2-clause license.

No new file under versions 1.x of the APSL may enter, by its own header or by the license text of the component it comes from: Minkar is replacing those it still has ([Licensing.md](Licensing.md)), and the CI checks it.

If you have _ever_ seen the reference platform's proprietary code (not APSL-licensed or other open-source stuff) then you may *not* contribute code to Minkar. Sorry :( However, you may be able to contribute in other ways!

## Language

Everything committed is in English: code, comments, commit messages and
user interface strings. The interface is translated through `*.lproj`
bundles (English is the development language, and the base for tests and
screenshots); a translation never replaces the English strings in the
code.

Documentation is written in English. Only the documents that bring
someone into the project are translated: `README.md`, `Docs/ROADMAP.md`,
`Docs/BUILDING.md`, `Docs/CONTRIBUTING.md` and `Docs/Compatibility.md`, each
with a Spanish copy next to it as `<name>.es.md`. A translation is a copy of
the English document and is updated in the same commit.

## Branches

| Branch | What it is | When it moves |
| --- | --- | --- |
| `devel` | Where the work goes, on Darwin 25 | With each batch that has passed T1 |
| `release-25.5` | The corrections of the version in force, 25.5.x (`release-X.Y` in general) | With each correction |
| `main` | The latest published version | Only when a version is published |
| `darwin19` | Darwin 19's line | Never: it is frozen |

- A correction (x.y.Z) is made on `release-X.Y`. When it is published, `main` advances to it,
  and it is merged into `devel` the same day.
- `devel` reaches `main` with the next minor release (x.Y.0), by fast-forward: no merge commit.
- Propose a change against `devel`; one that corrects the published version says so.

A branch never pins a toolchain release that is not published: the release
of `minkaros/minkar-toolchain` named in `tools/toolchain/MANIFEST.bin` and
`MANIFEST.src` (the same one in both; `fetch.sh` checks it) is tagged and
has both archives uploaded before the commit that pins it is pushed, so the
branch builds from a clean clone.

The CI builds `devel` and boots it up to gate M2. On `main` it runs gate BC too.

### Darwin 19's line: `darwin19`

Darwin 19's line is the branch `darwin19`: it is frozen and nobody works on it; its release, the tag `v19.6.0`, is at
its end of life and gets no fixes ([SECURITY.md](../SECURITY.md)). Until 12 Dec 2026 `devel` was Darwin 19's line and
Darwin 25 was brought up on a branch named `darwin25`; texts written before that date
use those names ([Decisions.md](Decisions.md)).

## Changing one of Atlas's apps

The eleven apps that are not part of the core live in
[minkaros/minkar-apps](https://github.com/minkaros/minkar-apps), and a change to one of them
is proposed there, against its `devel`. The Dock, Files, the login window, the menu bar,
Force Quit and System Preferences stay here.

1. Build the app with the SDK alone, as that repository's
   [BUILDING.md](https://github.com/minkaros/minkar-apps/blob/devel/BUILDING.md) says.
2. Put it in an image: `APPS_SOURCE=<your checkout>` builds your copy instead of the pinned
   commit ([BUILDING.md](BUILDING.md)).
3. Run its test, `Tests/<App>.test.sh`; a change in what the app does changes its test too.

One commit per app, so that each can be undone alone. The image takes the change when
`Apps/MANIFEST` here pins the new commit, which whoever integrates it does once T1 passes.

### When an app needs an interface the SDK does not have

An app uses only what the SDK has. It does not declare a private function by hand, nor copy
a header or a value from this tree. In this order:

1. **Look for public API that does it**, even if the code is a little longer.
2. **If the Cocoa API has it and Minkar does not**, it is a gap here: propose it in this
   repository, with the public documentation it is written from and its test.
3. **If no public API does it**, open an issue here before writing any code: what the app
   needs, what was tried and why it is not enough, and the smallest header that would do.
   The maintainer decides on that header. An interface of Minkar's own goes in a header of
   its own, apart from those of the Cocoa API.

Once it is in `devel`, `SDK_VERSION` in `Apps/Makefile` rises, and the app's `MANIFEST` asks
for that version in the commit that starts to use it.

## Test levels

| Level | When | What runs |
| --- | --- | --- |
| T0 | Each commit, 8 minutes at most | Static checks, the build, the component's own tests |
| T1 | Each batch before it enters `devel`, about 30 minutes | Gate BC with every app, one pass; the image tests the change reaches, without the long ones; gates M3 and M4 if it reaches them |
| T2 | Each night, on `devel` | Gate BC in three passes, the whole test suite, gates M2 to M6, the installation |
| T3 | Each checkpoint and version | PC 1 with a clean installation, performance, and the gates without hardware acceleration |

- A test that fails is run again once, alone. If it passes, it goes to the list of unstable
  ones and does not block. A wait is never made longer to hide a failure.
- An app is `works` only when it passes gate BC three times in a row.
- A milestone or a version needs T2 or T3 on its own commit.
- The app tests of [minkar-apps](https://github.com/minkaros/minkar-apps) are part of T1.

The image test suite is not in this repository yet: whoever reviews a change runs it. What
you can run yourself is in [Where to start](#where-to-start), step 3.

## Development shortcuts

A temporary solution taken during development is marked in the code with
the milestone that removes it:

    // SHORTCUT(<removed by>): <what and why>; taken in <milestone>.

For example `SHORTCUT(WS4a)`, `SHORTCUT(Phase 5)` or `SHORTCUT(D3)`. Each
shortcut also has a row in its document's shortcut table
([WindowServer.md](WindowServer.md#development-shortcuts-still-open), sections 3.5 and 4.5 of
[Atlas.md](Atlas.md)). A milestone
closes only when `git grep -n 'SHORTCUT(<milestone>)'` finds nothing.

## Progress pages

`bmake progress` writes every generated part of the documentation; only what lies between
a page's markers is generated:

- [Progress.md](Progress.md)'s summary and SVGs, and the README's status, from
  [progress/status.toml](progress/status.toml);
- [Compatibility.md](Compatibility.md)'s matrix and frameworks table, from
  `progress/compatibility.tsv` and `progress/frameworks.tsv`;
- [Userland.md](Userland.md)'s command tables, from `progress/commands.tsv`.

The commit that closes a milestone also updates `status.toml` and runs `bmake progress`;
the work board keeps the six most recent done items. CI fails when the committed pages are
not what `bmake progress` writes.

`status.toml`'s `commit` and `updated` name the tree the pages summarize: the last commit
outside `Docs/` and its date. `bmake progress` warns when `commit` is older, and
`tools/check/status-age.py`, in T0, when the file is older than the latest version. The commit
that closes a version brings it up to date, with the dates of review.

## Writing documentation

So that the documentation stays short and current:

- A document describes how something is, or what is missing. It does not tell how it got
  there: that is in the commits.
- Each document opens with one or two sentences saying what it is and for whom, and the
  date of its last review.
- A milestone is one line: its name, its state and, when done, its commit; at most 200
  characters, without history.
- No paragraph over 600 characters in the documents for newcomers (README, the index,
  ROADMAP, CONTRIBUTING, BUILDING's quick start).
- Lists for enumerations; short prose to explain a why.
- What a generated page shows (Progress.md, Compatibility.md) is not repeated by hand
  elsewhere.
- How something works today goes to the document of that part; a decision goes to an ADR
  if it is architecture, otherwise to a line in [Decisions.md](Decisions.md).
- Use "API N", "the reference platform", "PC 1" and "PC 2"; no commercial names of the
  reference platform.
- [README.md](README.md) lists every document; a new one gets its line there.

Have fun and do great things!
