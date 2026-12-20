# Compatibility

How far each designated app's published binary gets on Minkar, and which frameworks those
apps ask for that Minkar does not provide yet. For anyone choosing what to work on next.
Last reviewed: 2026-12-14. Spanish copy: [Compatibility.es.md](Compatibility.es.md).

Framework work is ordered by this page and the noisy-stub log, whatever API level a symbol
belongs to. The generated parts (between the `compat:` markers) come from `bmake progress`;
do not edit them by hand.

## The matrix

Gate BC (`bmake bc-check`; lane BC in [ROADMAP.md](ROADMAP.md)) installs each designated
app's published binary in the image as a user would, starts it as the session's user, and
records how far it got in [progress/compatibility.tsv](progress/compatibility.tsv)
(`BC_UPDATE=yes` writes it).

The matrix below is Darwin 25's (`devel`, System Integrity Protection at `0x3FB`). Every app
gets as far as on 19.6.0 (`v19.6.0`, Darwin 19), stage for stage. Of the designated
binaries only iTerm2's and VSCodium's use chained fixups, and neither reaches dyld yet:
iTerm2 stops at its signature, VSCodium at its APFS disk image.

<!-- compat:matrix:begin -->
_Checked: 2026-12-18 on 42fbf08e8d; ProductVersion 26.0; the gate took 12 minutes._

10 of 16 apps work; 1 more show a window.

### The API 19 set (BC4)

| App | Version | Minimum | Architectures | Result | Menus | Reason |
| --- | --- | --- | --- | --- | --- | --- |
| Firefox | 160.0 | 10.15 | arm64, x86_64 | `works` | yes | as minkar; a window at 0,22, 1280x708; menus, About, a local page loaded, its title shown, Quit and a second launch |
| HexFiend | 2.18.1 | 10.14.6 | arm64, x86_64 | `works` | yes | as minkar; a window at 167,275, 367x442; menus, About, a byte typed into a file and a copy saved, Quit and a second launch |
| KeepingYouAwake | 1.6.8 | 10.13 | arm64, x86_64 | `works` | no | as minkar; its item in the menu bar at 1020,11; its menu, on and off (caffeinate running), Quit and a second launch |
| Platypus | 5.4.1 | 10.11 | arm64, x86_64 | `works` | yes | as minkar; a window at 308,127, 664x546; menus, About, an app made from a script runs it, Quit and a second launch |
| Sloth | 3.4 | 10.13 | arm64, x86_64 | `works` | yes | as minkar; a window at 322,97, 892x633; menus, About, its list of open files has rows (launchd (151)), Quit and a second launch |
| TextMate | 2.0.23 | 10.12 | arm64, x86_64 | `works` | yes | as minkar; a window at 426,164, 427x425; menus, About, a document typed into and saved, Quit and a second launch |

### The next designated apps (BC5 on)

| App | Version | Minimum | Architectures | Result | Menus | Reason |
| --- | --- | --- | --- | --- | --- | --- |
| Cyberduck | 9.6.0 | 10.13 | arm64, x86_64 | `window` | yes | as minkar; a window at 374,204, 532x392; works: no check of its own action yet |
| IINA | 1.5.1 | 11 | arm64, x86_64 | `no-load` | no | as minkar; dyld[2414]: Library not loaded: /System/Library/PrivateFrameworks/PIP.framework/Versions/A/PIP Referenced from: <6C3E684E-70D8-35EE-AB4A-DEF847BECBE9> /Applications/IINA.app/Contents/MacOS/IINA Reason: tried: '/System/Library/PrivateFrameworks/PIP.framework/Versions/A/PIP' (no such file,  |
| iTerm2 | 3.7.8 | 13.0 | arm64, x86_64 | `no-load` | no | as minkar; dyld[1604]: Library not loaded: /usr/lib/libaprutil-1.0.dylib Referenced from: <4832CBF2-1972-3106-9D71-45BD06069A51> /Applications/iTerm.app/Contents/MacOS/iTerm2 Reason: tried: '/usr/lib/libaprutil-1.0.dylib' (no such file, no dyld cache)  |
| KeePassXC | 2.8.0 | 12.0 | x86_64 | `no-load` | no | as minkar; dyld[2277]: Library not loaded: /System/Library/Frameworks/PCSC.framework/Versions/A/PCSC Referenced from: <C2516E20-6F4A-3B35-AB8B-2893E1CA7165> /Applications/KeePassXC.app/Contents/MacOS/KeePassXC Reason: tried: '/System/Library/Frameworks/PCSC.framework/Versions/A/PCSC' (no such file,  |
| LibreOffice | 26.8.3 | 11.0.0 | x86_64 | `works` | yes | as minkar; a window at 128,70, 1024x588; menus, About, a text document typed into and saved, Quit and a second launch |
| Skim | 1.7.19 | 10.13 | arm64, x86_64 | `works` | yes | as minkar; a window at 334,104, 480x382; menus, About, a PDF opened, Quit and a second launch |
| Transmission | 4.1.4 | 12.0 | arm64, x86_64 | `works` | yes | as minkar; a window at 71,309, 480x309; menus, About, a torrent opened, its name shown, Quit and a second launch |
| UTM | 5.0.9 | 12.0 | arm64, x86_64 | `no-load` | no | as minkar; dyld[2728]: Library not loaded: /System/Library/Frameworks/SwiftUI.framework/Versions/A/SwiftUI Referenced from: <2104DE3A-AF91-3CEC-9564-A27EAB40FF40> /Applications/UTM.app/Contents/MacOS/UTM Reason: tried: '/System/Library/Frameworks/SwiftUI.framework/Versions/A/SwiftUI' (no such file,  |
| VLC | 3.0.24 | 10.7.5 | arm64, x86_64 | `works` | yes | as minkar; a window at 418,22, 716x355; menus, About, a sound file opened, its name on the window, Quit and a second launch |
| VSCodium | 1.143.17232 | 12.0 | x86_64 | `no-load` | no | as minkar; dyld[3114]: Library not loaded: /System/Library/Frameworks/AVFAudio.framework/Versions/A/AVFAudio Referenced from: <4C4C44E5-5555-3144-A12E-92EF29D7B335> /Applications/VSCodium.app/Contents/Frameworks/Electron Framework.framework/Versions/A/Electron Framework Reason: tried: '/System/Libra |

Results, from the least far to the furthest:

- `install`: the archive could not be installed
- `signature`: the kernel refused its signature
- `no-load`: dyld could not load it (a library or a symbol is missing)
- `before-main`: it ended before its libraries' initializers had run
- `at-start`: it ended after them, before showing a window
- `no-window`: it runs, but showed no window
- `min-version`: its minimum version is above the one Minkar reports, and it did not show a window (the reason says how far it got)
- `not-run`: the gate did not reach it
- `window`: it shows a window (the reason says how far the works checks got)
- `works`: past its window, its menus work (its About opens and closes), an action of its own does what it should, checked by its effect, it quits cleanly and starts again
<!-- compat:matrix:end -->

An app that lives in the menu bar (`LSUIElement` in its Info.plist, such as KeepingYouAwake)
has no window to show (decided 2026-12-16): for it, `window` means its item shows in the
menu bar, and `works` means, in this order, that a secondary click on the item opens its
menu and Escape closes it, a click turns it on and its effect shows (KeepingYouAwake:
`caffeinate` runs), another click turns it off and the effect ends, Quit from its menu
ends it within 30 seconds with no crash and nothing it started left running, and a
second launch shows its item again. A first-run question an app asks before its window
(VLC's) is answered once as a user would, with the choice that turns on no network
access and no updates; the checks that follow are the same.

## Libraries each app still lacks

For each designated app that does not work yet, the system libraries and frameworks its
binaries require (a weak link does not count) that Minkar does not have, the fewest
first. Gate BC reads them from the load commands of the app's own binaries and writes
[progress/missing-libraries.tsv](progress/missing-libraries.tsv) with each pass that
updates the matrix. Each pass also adds a line to
[progress/compatibility-history.tsv](progress/compatibility-history.tsv), which only
grows: the date, the commit, ProductVersion, how many apps work and show a window, and
what changed.

<!-- compat:libraries:begin -->
| App | Result | Missing | Libraries it requires that Minkar lacks |
| --- | --- | ---: | --- |
| Cyberduck | `window` | 1 | JavaRuntimeSupport |
| KeePassXC | `no-load` | 4 | ColorSync, libncurses.5.4.dylib, Network, PCSC |
| IINA | `no-load` | 7 | ColorSync, CoreDisplay, libcharset.1.dylib, libswiftNetwork.dylib, PIP (private), SafariServices, SwiftUI |
| iTerm2 | `no-load` | 8 | Charts, Contacts, DeviceCheck, libaprutil-1.0.dylib, libncurses.5.4.dylib, libsandbox.1.dylib, libswiftNetwork.dylib, SwiftUI |
| UTM | `no-load` | 9 | Hypervisor, libarchive.2.dylib, libncurses.5.4.dylib, libsasl2.2.dylib, libswiftNetwork.dylib, MetalFX, ParavirtualizedGraphics, SwiftUI, vmnet |
| VSCodium | `no-load` | 16 | AVFAudio, CoreBluetooth, CoreHaptics, CoreMediaIO, CoreML, CoreWLAN, CryptoTokenKit, ForceFeedback, GameController, GSS, libpmenergy.dylib, libpmsample.dylib, libsandbox.1.dylib, MediaAccessibility, Network, StoreKit |
<!-- compat:libraries:end -->

## Frameworks the designated apps ask for

Every framework a designated app imports that Minkar does not have, and the ones it has
only in part, from [progress/frameworks.tsv](progress/frameworks.tsv): how many of the
designated apps import it, how many distinct symbols they import from it, and, of those,
how many Minkar implements, how many are noisy stubs (functions whose code calls
`_minkar_stub`, `<minkar/stub.h>`), how many are functions whose code only returns, and
how many are missing. The classes go together: a noisy stub, or a function that only
returns, is exported, so an app links, but it does not do the work. An Objective-C class counts as
implemented; its stubbed methods are counted by the selector inventory. To refresh the
data, run `tools/symbols/symbol-inventory.py` over the apps (it writes `stubs.tsv`) and
`tools/symbols/trivial-functions.py` into the same report, then
`tools/compat/matrix.py --frameworks <the report> Docs/progress/frameworks.tsv`.

Status: **Plan** — in the roadmap; **Partial** — the framework exists with part of its
API; **Decide** — no plan yet; **Out** — outside the decided scope (the vendor's cloud
services) or deprecated.

<!-- compat:frameworks:begin -->
Of the 12619 symbols the designated apps import from the system, 11164 are implemented, 34 are noisy stubs, 77 are functions whose code only returns (nothing, zero, a constant or their argument) and 1344 are missing. The functions that only return are under review: each is justified in one line (`tools/symbols/trivial-reviewed.tsv`, counted as implemented), or becomes a noisy stub.

| Framework | Apps | Symbols | Implemented | Noisy stubs | Only return | Missing | Status |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| AppKit | 16 | 847 | 834 | 0 | 4 | 9 | Partial |
| CoreFoundation | 16 | 542 | 540 | 0 | 2 | 0 | Partial |
| CoreServices | 16 | 182 | 167 | 4 | 0 | 11 | Partial |
| Foundation | 16 | 936 | 890 | 1 | 2 | 43 | Partial |
| Security | 16 | 292 | 268 | 14 | 1 | 9 | Partial |
| ApplicationServices | 14 | 210 | 205 | 4 | 1 | 0 | Partial |
| CoreGraphics | 14 | 423 | 416 | 2 | 4 | 1 | Partial |
| Carbon | 10 | 55 | 51 | 1 | 1 | 2 | Partial |
| ImageIO | 10 | 32 | 31 | 0 | 1 | 0 | Partial |
| CoreText | 9 | 148 | 146 | 1 | 1 | 0 | Partial |
| Metal | 8 | 60 | 59 | 0 | 1 | 0 | Plan (GPU track) |
| CoreImage | 5 | 49 | 47 | 0 | 0 | 2 | Partial |
| VideoToolbox | 5 | 78 | 73 | 0 | 5 | 0 | Partial |
| Accelerate | 4 | 47 | 47 | 0 | 0 | 0 | Partial |
| CFNetwork | 4 | 46 | 44 | 0 | 0 | 2 | Partial |
| LocalAuthentication | 4 | 1 | 1 | 0 | 0 | 0 | Partial |
| MediaPlayer | 4 | 25 | 25 | 0 | 0 | 0 | Partial |
| ColorSync | 3 | 10 | 9 | 1 | 0 | 0 | Plan |
| CoreLocation | 3 | 7 | 7 | 0 | 0 | 0 | Partial |
| CoreMIDI | 3 | 25 | 24 | 0 | 1 | 0 | Partial |
| MetalKit | 3 | 7 | 7 | 0 | 0 | 0 | Plan (GPU track) |
| ScreenCaptureKit | 3 | 14 | 14 | 0 | 0 | 0 | Partial |
| SwiftUI | 3 | 1022 | 182 | 0 | 12 | 828 | Plan (lane SU) |
| Accessibility | 2 | 3 | 3 | 0 | 0 | 0 | Partial |
| AudioUnit | 2 | 15 | 15 | 0 | 0 | 0 | Plan (AU9) |
| AuthenticationServices | 2 | 38 | 38 | 0 | 0 | 0 | Partial |
| IOBluetooth | 2 | 8 | 7 | 1 | 0 | 0 | Partial |
| OpenDirectory | 2 | 8 | 8 | 0 | 0 | 0 | Partial |
| ScriptingBridge | 2 | 2 | 2 | 0 | 0 | 0 | Partial |
| Vision | 2 | 21 | 21 | 0 | 0 | 0 | Partial |
| AppIntents | 1 | 216 | 0 | 0 | 0 | 216 | Decide |
| CoreDisplay | 1 | 1 | 0 | 1 | 0 | 0 | Partial |
| DeviceCheck | 1 | 1 | 1 | 0 | 0 | 0 | Out |
| DiskImageKit | 1 | 33 | 0 | 0 | 0 | 33 | Decide |
| FoundationModels | 1 | 70 | 0 | 0 | 0 | 70 | Decide |
| Hypervisor | 1 | 19 | 18 | 1 | 0 | 0 | Partial |
| JavaRuntimeSupport | 1 | 23 | 0 | 0 | 0 | 23 | Decide |
| StoreKit | 1 | 3 | 3 | 0 | 0 | 0 | Out |
| Symbols | 1 | 6 | 0 | 0 | 0 | 6 | Decide |
| TipKit | 1 | 28 | 0 | 0 | 0 | 28 | Decide |
| VisionKit | 1 | 40 | 0 | 0 | 0 | 40 | Decide |
| vmnet | 1 | 20 | 17 | 3 | 0 | 0 | Partial |
<!-- compat:frameworks:end -->

Status and notes, written by hand: the table takes the status from here, and lists a
framework Minkar has only when it has a line here. A missing framework without a line is
Decide. Symbols missing from the frameworks Minkar has are in the noisy-stub log.

- **Accelerate**: Partial — vDSP (arithmetic, Fourier transforms, filters), vForce and the vImage conversions the apps import (AU9); BLAS and LAPACK when an app asks for them.
- **AudioUnit**: Plan (AU9) — the output unit exists; hosting third-party units and CoreAudioKit in AU9.
- **Accessibility**: Partial — custom content and the non-blinking insertion point setting; no screen reader.
- **AuthenticationServices**: Partial — no sign-on providers; passkey requests end unhandled (no authenticator yet).
- **ColorSync**: Plan — on Little CMS.
- **CoreImage**: Partial — CIFilter's registry, image units and a context over CoreGraphics; kernels and most filters left.
- **CoreLocation**: Partial — location services off.
- **CoreMIDI**: Partial — the MIDI server, virtual endpoints between processes and the IAC Driver (AU8); no MIDI hardware drivers yet.
- **DeviceCheck**: Out — the vendor's cloud service.
- **IOBluetooth**: Partial — no Bluetooth driver.
- **LocalAuthentication**: Partial — nothing to authenticate with yet.
- **MediaPlayer**: Partial — now playing and remote commands.
- **Metal**: Plan (GPU track) — the API exists without a device; darling-metal and Indium.
- **MetalKit**: Plan (GPU track) — `MTKView` draws for its delegate without a drawable.
- **OpenDirectory**: Partial — Directory Services through `directoryd`; local nodes only.
- **ScreenCaptureKit**: Partial — displays, windows and applications captured at point resolution; no audio, no cursor drawn.
- **ScriptingBridge**: Partial — the classes exist; no application is reached yet (no Open Scripting Architecture).
- **StoreKit**: Out — the vendor's cloud service.
- **SwiftUI**: Plan (lane SU) — Minkar's own public layer on a SwiftCrossUI-based engine; see [SwiftUI.md](SwiftUI.md).
- **VideoToolbox**: Partial — decoding (H.264, HEVC, VP9, AV1) through FFmpeg; no encoder.
- **Vision**: Partial — no text recognition.

**No designated app imports these yet** (they leave the list when one does): Accounts,
AGL, AppleScriptKit, AppleScriptObjC, AudioVideoBridging, Automator, BusinessChat,
CalendarStore, CloudKit, Collaboration, ContactsUI, CoreAudioKit, CoreSpotlight,
DirectoryService, DriverKit, DVDPlayback, EndpointSecurity, EventKit, ExecutionPolicy,
ExternalAccessory, FileProvider, FileProviderUI, FinderSync, GameKit, GameplayKit, GLKit,
GLUT, ICADevices, ImageCaptureCore, InputMethodKit, InstallerPlugins, IOBluetoothUI,
IOUSBHost, JavaVM, LDAP, LinkPresentation, MapKit, MediaLibrary, MediaToolbox,
MetalPerformanceShaders, ModelIO, MultipeerConnectivity, NaturalLanguage, NetFS,
NetworkExtension, NotificationCenter, OpenAL, OpenCL, PencilKit, Photos, PhotosUI, PushKit,
Python, RealityKit, Ruby, SceneKit, ScreenSaver, SecurityFoundation, Social, SoundAnalysis,
Speech, SpriteKit, SyncServices, SystemExtensions, Tk, TWAIN, VideoSubscriberAccount.

## What Minkar provides

Accelerate (vDSP, vForce, vImage's conversions), Accessibility (part), AddressBook, AppKit,
ApplicationServices (with PrintCore), AudioToolbox, AudioUnit (the
output unit), AVFoundation, AVKit, Carbon, CFNetwork, Cocoa, Combine, CoreAudio, CoreData,
CoreFoundation, CoreGraphics, CoreImage (part), CoreMedia, CoreServices, CoreText,
CoreVideo, DiskArbitration, ExceptionHandling, Foundation, ImageIO, IOKit, IOSurface,
MediaPlayer, OpenDirectory (part), OpenGL (Mesa, in views and layers), OSAKit, PDFKit,
PreferencePanes, Quartz, QuartzCore, QuickLook, ScreenCaptureKit, ScriptingBridge (part), Security (a subset), SecurityInterface (the lock),
ServiceManagement,
System, SystemConfiguration, UniformTypeIdentifiers, UserNotifications, VideoToolbox
(decoding), WebKit (on WPE WebKit's engine), XCTest, and JavaScriptCore (private, inside WPE WebKit).
Present but waiting on hardware or a later block: CoreMIDI, Metal, MetalKit, Vision,
CoreLocation, LocalAuthentication, AuthenticationServices, IOBluetooth.

## System services Minkar lacks

| Service | Status | Notes |
| --- | --- | --- |
| Search indexing | Plan (25.x, K4) | `MDItem` and `mdls`, `mdfind` (it searches the disk), `mdutil`; no indexer yet (decided 2026-11-23) |
| Printing to printers | Partial | Network printers that take PDF (IPP Everywhere) through `cupsd`, PrintCore and the Printers pane; USB printers in 19.6.0 |
| Wi-Fi and Bluetooth | Decide | No drivers yet |
| Camera and video capture | Decide | |
| Authorization (authd, rights, administrator's password) | Done | APSL authd and client, Atlas's Authorization Agent, `AuthorizationExecuteWithPrivileges`, the panes' lock (SecurityInterface) |
| Keychain with encryption | Plan | The current Security subset is replaced by the APSL Security sources |
| Backups (`tmutil`) | Plan (25.x) | Moved with backups (decided 2026-11-23) |
| Accessibility (screen reader, accessibility server) | Decide | The Accessibility framework's settings and custom content exist |
| Voice assistant, dictation, cloud storage, app store, device handoff | Out | The vendor's services |
