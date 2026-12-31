# Atlas

Atlas is Minkar's desktop: the session (login, menu bar, Dock, Files, System Preferences)
and the apps a person needs every day. This document holds its design rules, how each
part is built, and the milestones still open; for contributors to the desktop. Last
reviewed: 2026-12-10. Phases 5 and 6 of [ROADMAP.md](ROADMAP.md).

Where the reference platform has a known design (which process does what, preference
keys, public APIs, standard menus), Atlas follows it. A shortcut is allowed during
development only when this document lists it with the milestone that removes it, and the
code marks it `// SHORTCUT(<milestone>):`.

## 1. Scope and rules

- **Everything is a Cocoa app or bundle**, written against the public Cocoa API, so the
  desktop is a continuous test of AppKit and Foundation. What an app needs that the
  frameworks lack is added to the frameworks, never worked around in the app.
- **Its own visual language.** No third-party fonts, sounds or artwork, with two
  exceptions for icons: the Faience and Faenza themes by Matthieu James (GPL-3), separate
  data files with their license and SVG sources in `SystemLibrary/Icons` (installed in
  `/System/Library/Icons`), without brand icons; and Phosphor (MIT; chosen 19 Dec 2026),
  pinned by commit and SHA-256, for the menu bar's status items (regular style, since
  19 Dec 2026 in place of Bootstrap Icons, for one look; in `SystemLibrary/MenuBarIcons`,
  installed in `/System/Library/MenuBarIcons`, only the icons the menu bar uses) and for
  the system symbols apps ask for by name (`NSImage(systemSymbolName:)`; regular and fill
  styles; in `Frameworks/AppKit/symbols-fetch`, installed in AppKit's `Symbols`
  resources, only the names the designated apps use). No code links with them.
- **Look.** Folders are blue (Faience-Azur), with sand and orange as alternatives. App
  icons are 512×512 PNG in the bundle (AppKit reads no `.icns` yet). The menu bar follows the
  appearance (General in System Preferences): light (pale, dark text) or dark
  (charcoal, light text); its template icons are drawn in its text color. The interface font is Inter and the fixed-pitch font Agave
  (both SIL OFL 1.1).
- **Window measures** (the maintainer's design of 15 Dec 2026, revised on 23 Dec 2026).
  Every window's close, minimize and zoom buttons are 14 × 16 frames, 20 points from
  one to the next: the geometry apps lay their title bars out around, cited from open
  source (Firefox's `nsCocoaWindow.mm` and `nsNativeThemeCocoa.mm`, the JetBrains
  Runtime's `AWTWindow.m`), so the three fit the 70 points an app such as VSCodium
  reserves for them; 16 high in every layout profile (the maintainer, 23 Dec 2026). Atlas's own: 14-point discs in the middle of the frames (6 between
  discs), 11 points from the window's left, centered in the title bar. A unified row (an app's `NSWindowToolbarStyleUnified` or the automatic style, layout profiles 20 and 25; 24 Dec 2026) is the toolbar's height, its items after the buttons, the buttons centered in it, the title hidden (23 Dec 2026). Files' bar is 39 points high, its 23-point controls (back and forward
  60 × 23, the view modes 90 × 23) with 8 points above and below. Apps measure the
  standard buttons' frames (Firefox lays out its tab strip with them): no measure apps
  read changes unless the maintainer asks for it (test `appkit-window-button-frames`).
- **Bars and controls** (the maintainer's design, applied on 20 Dec 2026; Atlas's own, not
  taken from the reference platform). An app's window bar is its title bar, with the
  window's buttons and the app's controls in it, and no title where the controls say where
  one is. Two heights: **39 points** for a bar of controls, **36 points** for a bar of tabs
  or modes; controls are **23 points** high, and a row of small symbol buttons **18**.
  - 39-point bar, 23-point controls: Files; System Preferences (back and forward, Show
    All, search; when a pane shows, its bordered buttons, pop-ups and boxed text fields
    become 23 points high too); System Monitor (quit, inspect, tabs, search); Text Editor
    (its tabs in the title bar); AppKit's open and save panels, in every app that shows
    them (back and forward, view and grouping menus, the folder, search; the save
    panel's name field).
  - 39-point bar with 18-point buttons and a 23-point search field: Logs.
  - 36-point bar: Terminal (its tabs); Calculator (history and modes, two 20-point
    buttons); Text Editor's formatting bar under its title bar, 23-point controls.
  Commits `5df27e98a3`, `ee0df3805c`, `1330f47c00`, `365e1c640a`, `20a1f83269`,
  `491aecf428`, `be6dbb8e77`, `45eab0fd8c`, `9f1ad5f1ab`, `a7f19282f6`. The panels' bar
  leaves an app's accessory view as the app made it (test `appkit-panel-accessory`).
- **Window tabs** (the maintainer's choice, 31 Dec 2026). AppKit draws them, the same in
  every app (`NSWindowTabBar.m`): the selected tab opens on the bar under it, in its color,
  with a 2-point line of the accent color along its top (a lighter one in the dark
  appearance); the others are their title alone, with a box while the pointer is over them.
  The selected tab and the one under the pointer show the cross that closes them; the
  middle button does too. A 25-point strip under the title bar and the toolbar; or, for a
  window that asks for it (`minkarTabPlacement`, `MinkarWindowTabs.h`), the 39-point title
  bar, as in Text Editor, with a page beside each title and a menu beside the +. Test
  `window-tabs-look`.
- **Cursors.** Atlas's own (`SystemLibrary/Cursors/gen-cursors.py`, drawn from their
  geometry when the system is built): black glyphs outlined in white with a soft shadow,
  the hands white outlined in black, colored badges for copy, link, help and not allowed,
  and a turning wheel for busy apps; at 1x and 2x, each as large as the reference's same
  cursor. Installed in `/System/Library/Cursors`.
- **Generic names.** The only proper names are Minkar, the system, and Atlas, its
  desktop. Every app is named for what it does, with the common words free desktops use
  (Files, Text Editor, System Monitor, Logs). The bundle has no spaces
  (`TextEditor.app`), its identifier is `org.minkar.<Name>`, and the Spanish name comes
  with the app's translation (Archivos, Editor de texto).
- **On the command-line tools.** Where Minkar has the command (`top`, `log`,
  `screencapture`, `diskutil`, `hdiutil`, `system_profiler`, `tar`), the app is its
  interface and shares its code or output.
- **English and Spanish.** Every app is localized in both; English is the language of
  development, tests and screenshots.
- **Places.** The session's parts in `/System/Library/CoreServices`, the apps in
  `/System/Applications`, utilities in `/System/Applications/Utilities`.
- **Tests.** Each milestone adds image tests (behavior through files, the pasteboard and
  `screendump`) and QMP interaction to the local suite, with the gates still green.

## 2. Status

| Part | Milestones | Done | Open |
| --- | --- | --- | --- |
| Menus (chapter 3) | MB0–MB4 | MB0, MB1, MB2, MB3 | MB4 (25.x) |
| Dock (chapter 4) | D0–D4 | D0, D1, D2, D3 | D4 (partial; 25.x) |
| Files (chapter 4) | K0–K4 | K0, K1, K2, K3 | K4 (25.x) |
| Applications (chapter 5) | A0–A10 | A0, A1, A2, A3, A4 | A5–A10 (25.x) |
| Notifications (5.4) | N0–N2 | N0, N1, N2 | — |
| Window and text services (5.5) | W0–W4 | W0, W1, W2, W3 | W4 (to decide) |

The session's other parts (LoginWindow, System Preferences, the visual language) are
items of Phase 5 in [ROADMAP.md](ROADMAP.md).

## 3. Menus

- **Menus live in each app.** AppKit draws the app's menu bar and menus and tracks them in
  the app's own process. The window server only reserves the menu bar's place on each
  display and says which app is in front.
- **Status items** are windows of their own app.
- **SystemUIServer** only hosts the system's Menu Extras.

### 3.1 Who does what

| Job | Who |
| --- | --- |
| The menu bar's place on each display, its height, the front app, the status area layout | Window server |
| The front app's menu bar (system menu, app menu, the app's menus) in a window at `kCGMainMenuWindowLevel` | The app (AppKit) |
| Opening and tracking menus, submenus and context menus, in windows at `kCGPopUpMenuWindowLevel` | The app (AppKit) |
| Status items (`NSStatusItem`), each a window at `kCGStatusWindowLevel` | The app that owns them |
| System Menu Extras (clock, volume, network, displays, notifications) as loadable bundles | SystemUIServer |
| From API 20: the system status cluster and its popovers | A separate control-center app |
| What the system menu's items do (restart, shut down, log out, sleep, force quit) | loginwindow |
| The Services menu's contents | The services daemon (pasteboard server) |

Each part of the bar is its own borderless window, composited by the window server into
one strip. When the front app changes, the window server swaps the menu bar windows;
status item windows stay. Files is always running, so it is the front app when no other
is. A hung app cannot open its menus; the window server shows the busy cursor over it,
and Force Quit stays available.

### 3.2 Behavior to follow

**Menu bar**

- One menu bar per display, showing the front app's menus; the app menu in bold with the
  app's name.
- The system menu first, with the Minkar logo: About This Computer, System Preferences…,
  Recent Items, Force Quit…, Sleep, Restart…, Shut Down…, Lock Screen, Log Out *user*….
  The same in every app.
- The app menu's standard items: About *App*, Preferences…, Services, Hide *App*, Hide
  Others, Show All, Quit *App*. Apps without a main menu still get the system menu and an
  app menu with Quit.
- The app's menus, then the status area on the right; when space runs out the app's menus
  are cut from the end.
- Hidden in full screen and shown when the pointer reaches the top; optional auto-hide.
- `-[NSScreen visibleFrame]` excludes the menu bar on every display that shows one.

**Tracking**

- Press, drag and release selects an item; a click opens a menu that stays open until
  another click.
- Keyboard: arrows, Return, Escape, type-select; Control-F2 moves focus to the menu bar.
- Submenus open after a short delay and stay open while the pointer moves towards them.
- Long menus scroll. Holding Option shows alternate items (`isAlternate`).
- `NSMenuDelegate`'s calls; validation when a menu opens and before a key equivalent
  fires, through `validateMenuItem:` or `validateUserInterfaceItem:`.

**Key equivalents**

- In the documented order: the key window and its views (`performKeyEquivalent:`), then
  the main menu, each item validated first.
- Shortcuts reserved by the system go from the window server to their owner, numbered as
  the reference numbers them (its com.apple.symbolichotkeys domain): Command-Tab and
  Option-Command-D to the Dock, Command-Option-Escape to loginwindow, Control-F2 and
  Command-` to the front app, Shift-Command-3 (with Control: the pasteboard) and
  Control-Space, Control-Option-Space to SystemUIServer. The user changes them in the Keyboard
  pane's Shortcuts tab; the app switcher and Force Quit are fixed, as on the reference.

**Standard menus**

- Window menu: every window listed, Minimize, Zoom, Bring All to Front.
- Open Recent: `NSDocumentController` with LaunchServices' shared file lists.
- Help menu: a search field that finds menu items (and help books, later).
- Services menu: built from the `NSServices` entries in apps' `Info.plist` by the services
  daemon.
- View menu: Enter Full Screen for windows that support it.

**Other menus and status items**

- Context menus (`menuForEvent:`, Control-click, `popUpContextMenu:withEvent:forView:`),
  pop-up buttons, Dock menus (`applicationDockMenu:`).
- `NSStatusBar`/`NSStatusItem` with `button`, `menu`, `length`, `visible`, `autosaveName`,
  `behavior`; the window server lays items out right to left with the Menu Extras;
  Command-drag reorders them and the order is kept.
- Menu bar, menus and items expose their accessibility roles.

### 3.3 Architecture

- **AppKit:** `NSMenuBarWindow` (one per display, with an `NSMenuBarView`),
  `NSMenuWindow` and `NSMenuView` for menus and submenus; the tracking loop runs in
  `NSEventTrackingRunLoopMode` with the pointer captured by the window server; the system
  menu comes from a shared definition, and its actions are requests to loginwindow and to
  System Preferences; `NSStatusBar` and `NSStatusItem` are Minkar's own.
- **Window server (SkyLight):** reserves the menu bar's place per display and publishes its
  height; tells each app when it becomes or stops being the front app; lays out the status
  area; handles the reserved shortcuts; captures the pointer for an open menu.
- **SystemUIServer:** hosts Menu Extra bundles (`.menu`) from
  `/System/Library/CoreServices/Menu Extras`, listed in its `menuExtras` defaults, and the
  keyboard's sound keys (`VolumeKeys`: sixteen steps, quarter steps with Shift-Option,
  mute, the level shown over every window).
- **Services:** launchservicesd keeps the services list (`NSServices` of every application
  it reads) and the providers' ports; AppKit builds the Services menu and runs a service
  through a pasteboard (`NSPerformService`, `NSUpdateDynamicServices`). See 3.7.

### 3.4 Milestones

- [x] MB0 — Menus in each app, the system menu, basic status items. `9d510ec6c2`
- [x] MB1 — Menu Extras as `.menu` bundles and the full status item API. Local test `menubar-extras`.
- [x] MB2 — Window menu, Open Recent, Help search, alternates, scrolling, Enter Full Screen, accessibility. Tests `menus-mb2`, `menus`.
- [x] MB3 — The full system menu: Recent Items, Force Quit, Sleep, Lock Screen. Tests `system-menu`, `loginwindow`, `lock-screen`.
- [ ] **MB4 — Services and the menu bar's behavior** (25.x): the services daemon and
  menu; hiding in full screen; auto-hide.

Measured the same way in the VM and on the physical machines: the time from a click on a
menu title to the menu on screen.

### 3.5 Decisions and development shortcuts

| Question | Decision (target) | Development shortcut | Removed by |
| --- | --- | --- | --- |
| System menu | Minkar logo, the reference platform's items, actions through loginwindow, Lock Screen | — | MB3, done |
| Confirming Restart, Shut Down and Log Out | loginwindow's panel, with its countdown | The app that asks shows an alert; Option skips it (`NSMenuBarWindow.m`) | Phase 5 (LoginWindow) |
| About This Computer | Atlas's own window | A plain alert with the system's name, version, kernel, processor, memory and display (`NSMenuBarWindow.m`) | Phase 5 |
| Services menu | launchservicesd's index, the provider's port and a pasteboard (3.7) | — | MB4 (services part, group cr/services) |
| System status cluster | API 19: Menu Extras in SystemUIServer; API 20: a separate control-center app | None | The app set that raises `ProductVersion` to 11.0 |
| Look | Atlas visual language | 22-point items, the system font and colors (`NSMenuView.h`) | Phase 5, item 7 |

### 3.6 References

Public descriptions of observed behavior only; no vendor code, headers or binaries.

- "Who owns the menu bar", pkgdemon: <https://pkgdemon.github.io/apple-menu-ownership.html>
- The public AppKit documentation for `NSMenu`, `NSMenuItem`, `NSMenuDelegate`,
  `NSStatusBar`, `NSStatusItem`, `NSMenuItemValidation` and `NSServices`.

### 3.7 Services

From the public documentation (the Services Implementation Guide, the `NSServices` keys of
the Information Property List Key Reference, `NSApplication`, `NSResponder`,
`NSServicesMenuRequestor`, `NSPasteboard`, `NSPerformService`, `NSUpdateDynamicServices`).

- **The index.** launchservicesd reads `NSServices` from each application's `Info.plist` as
  it reads the rest (`LSDatabase.c`). An entry needs `NSMessage` and `NSMenuItem`'s
  `default`; it is kept as written, with `NSPortName` filled in when left out (the
  application's name) and the bundle's path and identifier. AppKit asks for it with
  LaunchServices' interface version 6 (`LSSessionCopyServices`), at most every two seconds;
  `NSUpdateDynamicServices` registers the bundles in `~/Library/Services` and
  `~/Applications` and has every application read again.
- **Types.** The older names are the types `NSPasteboard` documents for them
  (`NSStringPboardType` is `public.utf8-plain-text`, `NSFilenamesPboardType` is taken as
  `public.file-url`, ...). An application's send type meets a service's when it is that type
  or conforms to it; a service's return type meets an application's the other way round.
  `NSSendFileTypes` makes a service take files. `NSFilenamesPboardType` and `public.file-url`
  are each read from the other by the pasteboard, with every file: a list of paths is also
  one `public.file-url` item per file, and the file URL items are the list of paths.
- **The provider.** `setServicesProvider:` keeps the provider (an associated object: no
  instance variable changes) and registers one receive port with launchservicesd under each
  `NSPortName` of the application's own `NSServices` and its name. A thread receives the
  requests; the provider's `<NSMessage>:userData:error:` runs on the main thread (common
  modes, the modal and tracking modes too) with the request's pasteboard, and the error it
  sets goes back in the reply.
- **The requestor.** `registerServicesMenuSendTypes:returnTypes:` adds up the application's
  types. The Services menu (`servicesMenu`) is filled as it opens or as its key equivalents
  are looked at: the services whose send types meet the application's (or, for a service
  that takes nothing, whose return types do), grouped by the `/` of their `NSMenuItem`
  paths, with `NSKeyEquivalent`'s `default` as a Command key equivalent; "No Services Apply"
  when there are none. An item is enabled when the responder chain (key window's first
  responder, its window and the window's delegate, the main window's, then `NSApp` and its
  delegate) gives a requestor for a pair of types. Choosing it: the requestor's
  `writeSelectionToPasteboard:types:` on a unique pasteboard, the provider's port (the
  application launched without activation when it does not run, and asked for up to 20
  seconds while it registers), the request, then `readSelectionFromPasteboard:` when the pair
  had a return type. A requestor that only sends may use a service that also returns; what
  comes back is then not read. An `NSTextView` is a requestor by itself (it registers its
  plain and rich text types the first time one takes the focus): for a type it writes when
  it has a selection, for a type it reads when it is editable, and what comes back replaces
  the selection; a secure text view sends nothing.
- **`NSPerformService(name, pboard)`:** the same on the caller's pasteboard, by the item's
  path (or its last part); YES when the provider ran without an error.
- **The wait.** The requestor waits at most `NSTimeout` (30 seconds without it); on the main
  thread its run loop runs a mode of its own where only the reply and its pasteboard
  promises are served, so a provider can read promised data and no event is handled.
- **Security.** launchservicesd gives a provider's port only to a process of the user that
  registered it, and the provider answers only requests whose sender (the message's audit
  trailer) is its own user. A sandboxed provider is not refused yet: no documented permission
  for providing services was at hand to check for, so none is checked; no existing check is
  relaxed.
- **Not done:** the Services preferences (which services show, their shortcuts), localized
  item names (`ServicesMenu.strings`), and `NSRequiredContext` beyond
  `NSApplicationIdentifier` (the other conditions are not checked: the service shows).
- **Tests:** `/usr/local/tests/services/services-test.sh` with its own provider and
  requestor apps (`Frameworks/AppKit/tests/services`), run in the desktop session.

### 3.8 Accessibility between processes

From the public documentation (`AXUIElement`, `AXObserver`, `AXIsProcessTrustedWithOptions`,
the NSAccessibility protocols and constants, `NSAccessibilityPostNotification`) and the uses
of the designated apps (group cr/accessibility).

- **Transport.** accessibilityd (`CoreServices/accessibilityd`, a root launchd daemon,
  service `org.minkar.accessibility`) is the only process with a send right to the port each
  AppKit app answers on: `-[NSApplication finishLaunching]` creates it and registers it
  (`Frameworks/AppKit/NSAccessibilityServer.m`). A client's `AXUIElement` call goes to
  accessibilityd with a reply right of the client's; when the client may make it, the
  request is forwarded to the app with that reply right, and the app answers the client
  directly, on its main thread (common, tracking and modal modes). Every send to an app is
  made without waiting; the client waits at most its messaging timeout (6 seconds unless set,
  `AXUIElementSetMessagingTimeout`), so an app that does not answer never holds the client or
  the daemon (`kAXErrorCannotComplete`). A request a process makes about itself on its main
  thread is answered in place. The messages are `Frameworks/ApplicationServices/AXWire.h`.
- **Elements.** An element is the app's pid and a number the app gives the object the first
  time it names it; the application is 0. AppKit gives the standard classes their roles,
  values, children, parents, frames, actions (`AXPress`, `AXRaise`, increment and decrement)
  and settable attributes; ignored elements are skipped in children and parents as
  `NSAccessibilityUnignoredChildren` does; positions are in the top-left space of the main
  screen. The system-wide element answers its focused application and focused element, and
  the element at a point (the front window there, by the window list, then its app).
- **Observers.** `AXObserverAddNotification` gives the app a send right to the observer's
  port; the app keeps the registration (by element, or on the application for every element)
  and sends each notification, with or without its user info, straight to the observers
  registered for it, without waiting. With none registered, posting returns at once and sends
  no message. AppKit posts by itself: window created (first shown), moved, resized, main, key,
  miniaturized and back; focused element; application activated, deactivated, hidden, shown;
  menu opened and closed (`kAXMenuOpenedNotification`, `kAXMenuClosedNotification`); element
  destroyed (when the object is freed, or the window closes); the value of cells and text
  views; the selected text. Announcements (`AXAnnouncementRequested`) reach observers like any
  other notification; there is no screen reader.
- **Permission.** Without the user's permission every request about another process is
  refused with `kAXErrorAPIDisabled`, and `AXIsProcessTrusted` says NO; a process may always
  ask about its own elements. The permission is a list of designated code signing requirements
  in `/private/var/db/accessibility/Trusted.plist` (root's, 0600, in a 0700 directory of
  root's); a file of anyone else's, or that others may write, trusts nobody. accessibilityd
  checks each client by the audit token of its message (`SecCodeCopyGuestWithAttributes`,
  `SecCodeCheckValidity`): its signature as the kernel holds it, not its path or name, so a
  copy with another signature is not trusted, and unsigned code never is. The app must also
  run as the same user, in the same audit session. When the list changes, the clients that
  lost the permission lose their registrations. No setting, variable or entitlement changes
  any of this. A password field (`NSSecureTextField`, or the `AXSecureTextField` subrole) gives
  no text: its value, selected text, character count and ranges answer `kAXErrorNoValue`, and
  its notifications carry no user info.
- **Asking the user.** `AXIsProcessTrustedWithOptions` with `kAXTrustedCheckOptionPrompt`
  answers as without it, records the request (`accessibilityctl requests`) and has the
  Accessibility Agent (`CoreServices/accessibilityd/AccessibilityAgent`, a LaunchAgent) show
  its window, which names the app by its running code. Don't Allow is the default, and what no
  answer in a minute means; after Allow, accessibilityd, which takes
  grants from that agent only, asks for an administrator's name and password itself (each time:
  the right's own rule shares no earlier one) and writes the app's code requirement. The window takes the user's own input only: no event an
  app posts, and no accessibility client, reaches it. A declined app is not asked about again
  for an hour.
- **Administration.** `/usr/sbin/accessibilityctl` (root only): `grant PATH`,
  `revoke PATH|IDENTIFIER`, `reset`, `list`, `requests`. It writes the file atomically and
  tells accessibilityd.
- **Taking it away.** System Preferences, Applications, Permissions lists who has it and takes it
  away at once, with no password (`AXW_OP_LIST`, `AXW_OP_REVOKE`: accessibilityd answers them to
  System Preferences, known by its code signature, and to root).
- **Not done:** a screen reader, event taps,
  text markers, apps of Minkar's that do not use AppKit.
- **Tests:** `/usr/local/tests/accessibility/ax-test.sh` with its own app and client
  (`CoreServices/accessibilityd/tests`), run as root in the desktop session.

## 4. Dock and Files

Files is Minkar's own file manager; the Dock has its own core, with the reference
platform's preference keys and tile data format.

### 4.1 Who does what

| Job | Process |
| --- | --- |
| Dock tiles, running-app indicators, minimized windows, stacks, Trash tile | Dock |
| Desktop picture, one window per display at `kCGDesktopWindowLevel` | Dock |
| App switcher (Command-Tab, from the window server's symbolic hotkey table) | Dock |
| File browser windows, desktop icons at `kCGDesktopIconWindowLevel`, Trash contents and emptying, Open With, Get Info | Files |
| Starting the Dock and Files at login, and again if they exit | loginwindow |

Spaces, a window overview and an app launcher grid are out of scope; the Dock's model
keeps room for them.

### 4.2 Dock architecture

- **Model.** `DockModel` with sections: persistent apps, recent and running apps,
  persistent others (folders and stacks), the Downloads stack, Trash. `DockTile` is plain
  data (URL, bundle ID, kind, flags, badge, windows). Views only display the model.
- **Views.** One Dock window per display, tiles as Core Animation layers (bounce,
  magnification, autohide slide), so nothing is redrawn while nothing changes.
- **Data sources.** `NSWorkspace` launch, terminate, activate, hide and unhide
  notifications and `NSRunningApplication`; icons through LaunchServices; activation with
  `activateWithOptions:`.
- **Minimized windows.** The Dock owns them: AppKit's `miniaturize:` asks the Dock, which
  runs the animation (`mineffect`) and keeps the tile with the window's image from
  `CGWindowListCreateImage`; the window server orders the window out and in and tells the
  Dock.
- **Dock tile service.** `org.minkar.dock.server` (MIG) for `NSDockTile` (badge, content
  view), `requestUserAttention:` (bounce) and `applicationDockMenu:`.
- **Preferences.** Domain `org.minkar.dock`, with the reference platform's keys:
  `persistent-apps`, `persistent-others`, `tilesize`, `magnification`, `largesize`,
  `orientation`, `autohide`, `autohide-delay`, `autohide-time-modifier`, `mineffect`,
  `show-recents`; tile data in the reference format (`tile-data`, `file-data`,
  `_CFURLString`).
- **Desktop pictures.** One window per display keyed by the display ID;
  `setDesktopImageURL:forScreen:options:error:` stores the choice and the Dock follows it.
- **App switcher.** The Dock claims Command-Tab and Command-Shift-Tab, shows the regular
  apps in the order they were used, and activates the one chosen when Command is released.

### 4.3 Files architecture

- **App.** `org.minkar.Files`, installed as `/System/Library/CoreServices/Files.app`;
  always running in a session.
- **Windows.** Toolbar, sidebar (favorites, volumes from DiskArbitration, locations), path
  bar, and icon, list and column views; navigation history, sorting, per-folder view
  settings.
- **Opening.** Through LaunchServices: default app per UTI, Open With, apps by bundle.
- **File operations.** Copy, move, duplicate, rename, new folder, alias; with progress,
  cancel and undo; off the main thread. Drags between apps go through the window server
  (`SLSPostDragEvent`) and the shared drag pasteboard; a drop takes the drag's file names,
  else its file URL (an app that writes the file as the drag starts, as Firefox does).
- **Trash.** `~/.Trash` and `/.Trashes/<uid>` on other volumes; Put Back from the
  `org.minkar.trash.put-back` attribute `trashItemAtURL:` sets, so any app's trashed items
  can be put back.
- **Desktop.** A window per display at `kCGDesktopIconWindowLevel` with the mounted
  volumes (with eject) and `~/Desktop`, followed through FSEvents and NSWorkspace's volume
  notifications.
- **Reveal.** `open -R`, `activateFileViewerSelectingURLs:`, `LSRevealInFiles`.
- **Disk images.** A double-clicked image is attached and its volume opened.

### 4.4 Milestones

- [x] D0 — `NSRunningApplication` complete and the desktop picture API. `cf62bba724`, `606d680705`
- [x] D1 — The Dock's new core, preferences in the reference keys, desktop pictures. `8cfe7115db`, `f6c2d254be`
- [x] D2 — Reordering, tile menus, autohide, magnification, Open at Login, minimizing into tiles. `5c083e0b97`; test `dock-minimize`
- [x] D3 — Dock tile service, minimized windows, the app switcher. Local test `dock-d3`.
- [ ] **D4 — Stacks and Trash** (25.x). Done: the Trash tile (files dropped go to the Trash, volumes are ejected; tests `drag-apps`, `desktop-icons`). Left: stacks, other volumes' `.Trashes`.
- [x] K0 — Prerequisites: fseventsd and FSEvents, LaunchServices' Open With, AppKit's file views (tests `fsevents`, `appkit-file-views`). `d87116be1c`
- [x] K1 — Browsing: sidebar, icon, list and column views, opening, Get Info, reveal. `896749b380`, `906f12eae4`
- [x] K2 — File operations with progress and undo, drag and drop, Trash with Put Back, Open With. Tests `files-ops`, `drag-apps`.
- [x] K3 — Desktop icons and volumes with eject, disk image double-click. Test `desktop-icons`.
- [ ] **K4 — Later work** (25.x): search on the metadata index (`mdfind`), tags, previews;
  the bar in AppKit's public colors, as the apps' (under a user's theme without the dark
  appearance it is gray 43, and theirs 45).

Measured the same way in the VM and on the physical machines: idle CPU of the Dock and
Files (near zero), and the time from a Dock click to the app's first window.

### 4.5 Decisions and development shortcuts

| Question | Decision (target) | Development shortcut | Removed by |
| --- | --- | --- | --- |
| Dock preferences | Domain `org.minkar.dock`, reference keys and tile data format | — | — |
| Who draws the desktop | The Dock the pictures, Files the icons | — | — |
| Minimizing animation | The reference platform's genie | Drawn as a scale effect | Atlas visual language |
| Look | Atlas visual language guide | Plain system controls and colors | The guide |

## 5. Applications

The apps a desktop for daily use needs, Minkar's own and in Cocoa. Shared foundations
first (A0), so every app gets the same About window, preferences, help, localization and
document handling. A0–A4 are required for Minkar 19.6.0; A5–A10 and the second set follow
in 25.x (there is no 19.6.x; decided 8 Dec 2026); a web browser (Firefox) and an IDE are long-term work.

### 5.1 The apps

| Milestone | App (Spanish name) | What it does | Built on |
| --- | --- | --- | --- |
| A0 | (foundations) | About and Preferences windows, Help menu, Spanish and English, `NSDocument` | AppKit |
| A1 | Terminal (Terminal) | VT100/xterm emulator over a pty, tabs, scrollback, Agave | libvterm (MIT), CoreText |
| A2 | Text Editor (Editor de texto) | Plain text and RTF, find and replace, encodings, line endings, printing | `NSDocument`, Cocoa Text System |
| A3 | System Monitor (Monitor del sistema) | Processes, CPU, memory, energy, disk, network; quit and force quit | libproc, `sysctl` |
| A4 | Logs (Registros) | Logs live and past, with searches; crash and panic reports | `logd`, `log`, `os_log` |
| A5 | Screenshot (Captura de pantalla) | Screen, window or selection to a file or the pasteboard; the system shortcuts | `screencapture`, `CGWindowList` |
| A6a | Image Viewer (Visor de imágenes) | Images: zoom, rotation, slideshow, export | ImageIO |
| A6b | Document Viewer (Visor de documentos) | PDF: pages, zoom, search, export | PDFKit |
| A7 | Disks (Discos) | Disks, partitions and volumes: mount, eject, erase, check, disk images | DiskArbitration, `diskutil`, `hdiutil` |
| A8 | System Information (Información del sistema) | Hardware and software report | `system_profiler`, IOKit |
| A9 | Calculator (Calculadora) | Basic, scientific and programmer modes | AppKit |
| A10 | Archive Manager (Gestor de archivadores) | zip, tar and xz archives from Files | libarchive, `ditto` |

The second set, also 25.x: Fonts (CoreText font management), Passwords and Keys
(Security), Color Picker (ColorSync on Little CMS), Script Editor (`osascript`), Help (the
Help menu), Characters (ICU).

### 5.2 Milestones

- [x] A0 — App foundations and the template `Developer/Templates/AtlasApp`. `5a721456ef`, `fbef0a5927`; test `atlas-app`
- [x] A1 — Terminal on libvterm 0.3.3, with tabs and Preferences. `d7b7c4f405`; test `terminal`
- [x] A2 — Text Editor: plain and rich text, encodings, find and replace, the ruler, printing (tests `text-editor-*`, `appkit-text-ruler`). `01ee8bd8e6`
- [x] A3 — System Monitor. `5a1c89ed68`; test `system-monitor`. Per-process energy waits for the power driver's data.
- [x] A4 — Logs on `log --style ndjson`. `033761cf48`; test `logs`. Nothing writes crash reports yet.
- [x] A5 — Screenshot: whole screen, window and selection (`screencapture -i`);
  Command-Shift-3, 4 and 5 through the symbolic hotkey table; files on the desktop named
  by date; the pasteboard. `9beb15c507`; test `screenshot`
- [x] A6a — Image Viewer: PNG, JPEG, TIFF, GIF, BMP and WebP through ImageIO (WebP added
  to it); zoom, turns, the folder's images, slideshow, export. `7ee5ab3e38`; test `image-viewer`
- [x] A6b — Document Viewer: PDF through PDFKit; pages, zoom, search, selection and
  copy. `28bf2e6235`; test `document-viewer`
- [x] A7 — Disks: volumes and partitions, mount and eject, erase (HFS+, FAT, exFAT),
  First Aid, disk images, as the reference's. `fde8aca638`; test `disks`
- [x] A8 — System Information: `system_profiler`'s report, browsable, as the reference's;
  PCI, USB, graphics and audio added to `system_profiler`. `f4dde57a1e`; test `system-information`
- [x] A9 — Calculator: basic, scientific and programmer modes, paper tape, keyboard
  entry, as the reference's. `bb7ec2a499`; test `calculator`
- [x] A10 — Archive Manager: zip, tar, gzip, bzip2 and xz expanded from Files beside
  themselves, as the reference's; a selection compressed. `186517ebe2`; test `archive-manager`

### 5.3 Dependencies of the open apps

| Needed by | Dependency |
| --- | --- |
| A2 | RTF reading and writing, printing (`NSAttributedString`, `NSPrintOperation`) |
| A5 | `CGWindowListCreateImage`; the window server's symbolic hotkeys |
| A6a, A6b | ImageIO and PDFKit |
| A7 | Erase and check from a program (DiskArbitration, `newfs_*`, `fsck_*`) |
| All | Icons: the maintainer's designs |

### 5.4 Notification center (N0–N2)

`NSUserNotificationCenter` and `UserNotifications` hand notifications to the session
service `notificationd` over Mach; SystemUIServer presents them (banners at the top right,
alerts, the list as the rightmost Menu Extra with Clear and Do Not Disturb), and the Dock
draws badges. Settings live in `org.minkar.notificationcenter` and the Notifications pane.
Scheduled notifications are kept by notificationd on disk.

- [x] N0 — Delivery, banners and sounds. Test `notifications`.
- [x] N1 — The list, the settings pane and Do Not Disturb. `2910fb0cb8`
- [x] N2 — Alerts with actions and replies, scheduled notifications, badges. `7b55914d9a`, `51e1316988`

Left for later: a click on a notification shown after its app quit does not start the
app.

### 5.5 Window and text services the system adds (W0–W4)

The system adds items to every app's menus. W0–W3 are part of Minkar 19.6.0.

- [x] **W0 — Window tabs:** the tab bar, the Window menu's tab items, Prefer tabs (tests `appkit-window-tabs`, `text-editor-tabs`, `window-tabs-look`). Not yet: Show All Tabs.
- [x] **W1 — Tiling:** the Window menu's items, the zoom button's menu (test `window-tiling`). Not yet: the other half's window, the divider (they need spaces).
- [x] **W2 — Window restoration:** Quit and Keep Windows, restoration classes at launch (test `text-editor-restore`). Not yet: saving while running, NSDocument's own.
- [x] **W3 — Emoji & Symbols:** the Edit menu's item and the Characters panel, Noto Emoji in one color (test `text-editor-characters`). Not yet: color emoji, sequences.
- [ ] **W4 — Dictation.** *To decide:* it needs an on-device speech recognizer; until then
  the item is not shown.

## 6. Gates

- **M5:** from boot, a graphical session starts, an app opens from the Dock, Files
  browses, and the resolution changes from System Preferences, in the Atlas visual
  language; MB1 is part of it. Passed on PC 1 on 26 Nov 2026 (the tests' `tools/m5-gate.sh`).
- **M6 and Minkar 19.6.0** (a desktop for daily use): MB2 and MB3, D2 and D3, K2 and K3,
  the apps A0–A4, notifications N0–N1 and the window services W0–W3; the browser is not
  required.
- **25.x:** MB4, D4, K4, the apps A5–A10 and the second set.
