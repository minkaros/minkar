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
_Checked: 2026-12-16 on b4c79666c8; ProductVersion 26.0; the gate took 13 minutes._

7 of 16 apps work; 2 more show a window.

### The API 19 set (BC4)

| App | Version | Minimum | Architectures | Result | Menus | Reason |
| --- | --- | --- | --- | --- | --- | --- |
| Firefox | 160.0 | 10.15 | arm64, x86_64 | `works` | yes | as minkar; a window at 0,22, 1280x708; menus, About, a local page loaded, its title shown, Quit and a second launch |
| HexFiend | 2.18.1 | 10.14.6 | arm64, x86_64 | `works` | yes | as minkar; a window at 167,275, 367x442; menus, About, a byte typed into a file and a copy saved, Quit and a second launch |
| KeepingYouAwake | 1.6.8 | 10.13 | arm64, x86_64 | `window` | no | as minkar; its item in the menu bar at 1003,11; works: menu: a secondary click on its item opened no menu (it shows a panel, 416x169, at 432,316) |
| Platypus | 5.4.1 | 10.11 | arm64, x86_64 | `works` | yes | as minkar; a window at 308,127, 664x546; menus, About, an app made from a script runs it, Quit and a second launch |
| Sloth | 3.4 | 10.13 | arm64, x86_64 | `works` | yes | as minkar; a window at 322,97, 892x633; menus, About, its list of open files has rows (launchd (147)), Quit and a second launch |
| TextMate | 2.0.23 | 10.12 | arm64, x86_64 | `works` | yes | as minkar; a window at 426,164, 427x425; menus, About, a document typed into and saved, Quit and a second launch |

### The next designated apps (BC5 on)

| App | Version | Minimum | Architectures | Result | Menus | Reason |
| --- | --- | --- | --- | --- | --- | --- |
| Cyberduck | 9.6.0 | 10.13 | arm64, x86_64 | `window` | yes | as minkar; a window at 2,257, 621x529; works: no check of its own action yet |
| IINA | 1.5.1 | 11 | arm64, x86_64 | `no-load` | no | as minkar; dyld[2391]: Library not loaded: /System/Library/PrivateFrameworks/PIP.framework/Versions/A/PIP Referenced from: <6C3E684E-70D8-35EE-AB4A-DEF847BECBE9> /Applications/IINA.app/Contents/MacOS/IINA Reason: tried: '/System/Library/PrivateFrameworks/PIP.framework/Versions/A/PIP' (no such file,  |
| iTerm2 | 3.7.8 | 13.0 | arm64, x86_64 | `signature` | no | as minkar; MinkarCodeIntegrity: refused /Applications/iTerm.app/Contents/MacOS/iTerm2: restricted entitlement keychain-access-groups outside the trust cache |
| KeePassXC | 2.8.0 | 12.0 | x86_64 | `signature` | no | as minkar; MinkarCodeIntegrity: refused /Applications/KeePassXC.app/Contents/MacOS/KeePassXC: restricted entitlement keychain-access-groups outside the trust cache |
| LibreOffice | 26.8.3 | 11.0.0 | x86_64 | `no-load` | no | as minkar; dyld[2834]: Library not loaded: /System/Library/Frameworks/Kerberos.framework/Versions/A/Kerberos Referenced from: <86541FA5-8982-3C73-909D-AF830383A5A3> /Applications/LibreOffice.app/Contents/Frameworks/libmergedlo.dylib Reason: tried: '/System/Library/Frameworks/Kerberos.framework/Versi |
| Skim | 1.7.19 | 10.13 | arm64, x86_64 | `works` | yes | as minkar; a window at 334,104, 480x382; menus, About, a PDF opened, Quit and a second launch |
| Transmission | 4.1.4 | 12.0 | arm64, x86_64 | `no-load` | no | as minkar; dyld[1893]: Library not loaded: /System/Library/Frameworks/QuickLookUI.framework/Versions/A/QuickLookUI Referenced from: <31BF0B62-47E8-3703-BDF9-DB0914696214> /Applications/Transmission.app/Contents/MacOS/Transmission Reason: tried: '/System/Library/Frameworks/QuickLookUI.framework/Versi |
| UTM | 5.0.9 | 12.0 | arm64, x86_64 | `signature` | no | as minkar; MinkarCodeIntegrity: refused /Applications/UTM.app/Contents/MacOS/UTM: restricted entitlement com.apple.vm.device-access outside the trust cache |
| VLC | 3.0.24 | 10.7.5 | arm64, x86_64 | `works` | yes | as minkar; a window at 418,22, 716x355; menus, About, a sound file opened, its name on the window, Quit and a second launch |
| VSCodium | 1.143.17232 | 12.0 | x86_64 | `install` | no | hdiutil attach: hdiutil: attach failed - no mountable file systems |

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
| KeepingYouAwake | `window` | 0 | — |
| Transmission | `no-load` | 1 | QuickLookUI |
| Cyberduck | `window` | 2 | JavaRuntimeSupport, Kerberos |
| KeePassXC | `signature` | 4 | ColorSync, libncurses.5.4.dylib, Network, PCSC |
| LibreOffice | `no-load` | 6 | CoreUI (private), Kerberos, libedit.3.dylib, libffi.dylib, OpenCL, QuickLookThumbnailing |
| IINA | `no-load` | 13 | ColorSync, CoreDisplay, CryptoKit, JavaScriptCore, libcharset.1.dylib, libswiftAppKit.dylib, libswiftNetwork.dylib, libswiftos.dylib, libswiftUniformTypeIdentifiers.dylib, PIP (private), QuickLookThumbnailing, SafariServices, SwiftUI |
| UTM | `signature` | 14 | CryptoKit, Hypervisor, libarchive.2.dylib, libncurses.5.4.dylib, libsasl2.2.dylib, libswiftAppKit.dylib, libswiftNetwork.dylib, libswiftos.dylib, libswiftUniformTypeIdentifiers.dylib, libswiftVirtualization.dylib, MetalFX, ParavirtualizedGraphics, SwiftUI, vmnet |
| iTerm2 | `signature` | 17 | Charts, Contacts, CryptoKit, DeviceCheck, JavaScriptCore, libaprutil-1.0.dylib, libncurses.5.4.dylib, libsandbox.1.dylib, libswiftAppKit.dylib, libswiftAVFoundation.dylib, libswiftCoreMedia.dylib, libswiftNetwork.dylib, libswiftos.dylib, libswiftUniformTypeIdentifiers.dylib, libswiftWebKit.dylib, QuickLookUI, SwiftUI |
| VSCodium | `install` | 17 | AVFAudio, CoreBluetooth, CoreHaptics, CoreMediaIO, CoreML, CoreWLAN, CryptoTokenKit, ForceFeedback, GameController, GSS, libpmenergy.dylib, libpmsample.dylib, libsandbox.1.dylib, MediaAccessibility, Network, QuickLookUI, StoreKit |
<!-- compat:libraries:end -->

## Frameworks the designated apps ask for

Every framework a designated app imports that Minkar does not have, and the ones it has
only in part, from
[progress/frameworks.tsv](progress/frameworks.tsv): how many of the 17 apps import it, and
how many of the distinct symbols they import Minkar exports (a noisy stub counts as
exported). To refresh the data, run `tools/symbols/symbol-inventory.py` over the apps and
then `tools/compat/matrix.py --frameworks <its report> Docs/progress/frameworks.tsv`.

Status: **Plan** — in the roadmap; **Partial** — the framework exists with part of its
API; **Decide** — no plan yet; **Out** — outside the decided scope (the vendor's cloud
services) or deprecated.

<!-- compat:frameworks:begin -->
| Framework | Apps | Symbols in Minkar | Status |
| --- | ---: | ---: | --- |
| Metal | 9 | 17 of 60 | Plan (GPU track) |
| VideoToolbox | 6 | 38 of 78 | Partial |
| CoreImage | 5 | 41 of 49 | Partial |
| LocalAuthentication | 5 | 1 of 1 | Partial |
| MediaPlayer | 5 | 17 of 25 | Partial |
| Accelerate | 4 | 47 of 47 | Partial |
| CoreLocation | 4 | 7 of 7 | Partial |
| CoreMIDI | 4 | 25 of 25 | Partial |
| QuickLookThumbnailing | 4 | 0 of 5 | Decide |
| QuickLookUI | 4 | 0 of 5 | Decide |
| ScreenCaptureKit | 4 | 13 of 14 | Partial |
| Accessibility | 3 | 3 of 3 | Partial |
| AuthenticationServices | 3 | 35 of 38 | Partial |
| ColorSync | 3 | 0 of 10 | Plan |
| CryptoKit | 3 | 0 of 45 | Decide |
| IOBluetooth | 3 | 1 of 8 | Partial |
| MetalKit | 3 | 2 of 7 | Plan (GPU track) |
| Network | 3 | 0 of 14 | Decide |
| SwiftUI | 3 | 0 of 1022 | Plan (lane SU) |
| Vision | 3 | 2 of 21 | Partial |
| AudioUnit | 2 | 15 of 15 | Plan (AU9) |
| Kerberos | 2 | 0 of 27 | Decide |
| OpenDirectory | 2 | 8 of 8 | Partial |
| ScriptingBridge | 2 | 2 of 2 | Partial |
| AccessoryAccess | 1 | 0 of 3 | Decide |
| AppIntents | 1 | 0 of 216 | Decide |
| AVFAudio | 1 | 0 of 5 | Decide |
| Charts | 1 | 0 of 61 | Decide |
| Contacts | 1 | 0 of 10 | Decide |
| CoreBluetooth | 1 | 0 of 10 | Decide |
| CoreDisplay | 1 | 0 of 1 | Decide |
| CoreHaptics | 1 | 0 of 9 | Decide |
| CoreMediaIO | 1 | 0 of 1 | Decide |
| CoreML | 1 | 0 of 9 | Decide |
| CoreWLAN | 1 | 0 of 1 | Decide |
| CryptoTokenKit | 1 | 0 of 1 | Decide |
| DeviceCheck | 1 | 0 of 1 | Out |
| DiskImageKit | 1 | 0 of 33 | Decide |
| ForceFeedback | 1 | 0 of 9 | Decide |
| FoundationModels | 1 | 0 of 70 | Decide |
| GameController | 1 | 0 of 12 | Decide |
| GSS | 1 | 0 of 7 | Decide |
| Hypervisor | 1 | 0 of 19 | Decide |
| JavaRuntimeSupport | 1 | 0 of 23 | Decide |
| MediaAccessibility | 1 | 0 of 1 | Decide |
| MetalFX | 1 | 0 of 4 | Decide |
| ParavirtualizedGraphics | 1 | 0 of 5 | Decide |
| PCSC | 1 | 0 of 13 | Decide |
| PIP (private) | 1 | 0 of 2 | Decide |
| SafariServices | 1 | 0 of 3 | Decide |
| SecurityInterface | 1 | 0 of 3 | Decide |
| StoreKit | 1 | 0 of 3 | Out |
| Symbols | 1 | 0 of 6 | Decide |
| TipKit | 1 | 0 of 28 | Decide |
| Virtualization | 1 | 0 of 63 | Decide |
| VisionKit | 1 | 0 of 40 | Decide |
| vmnet | 1 | 0 of 20 | Decide |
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
