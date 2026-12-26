# ADR 0010: Asking the user before an app notifies or records

Who decides whether an app may show notifications or record from the microphone, where the
decision is kept, and how the user is asked, for anyone working on notificationd, audiod,
UserNotifications, AVFoundation or System Preferences' Permissions. Status: accepted,
2026-12-26 (group cr/app-permissions-1).

## Context

Until now an app was granted both without anyone asking the user:
`requestAuthorizationWithOptions:completionHandler:` answered yes at once, every
`NSUserNotificationCenter` delivery was shown, and every audio session of audiod was given
what the device's input recorded, whether the app had asked for it or not.
`AVCaptureDevice` answered "restricted" for everything. The designated apps that ask are
iTerm2, KeepingYouAwake, TextMate, Transmission, UTM and VSCodium
(`UNUserNotificationCenter`), Firefox, KeePassXC, TextMate, UTM and VLC
(`NSUserNotificationCenter`), and Firefox, VLC and VSCodium for the microphone
(`AVCaptureDevice requestAccessForMediaType:`).

Two services do the work: notificationd, which hands notifications to the presenter, and
audiod, which copies what an input records into each client's shared area. Both are root's
launchd daemons. Each could keep its own decisions, but then there would be two stores, two
agents to ask the user, two sets of messages for System Preferences and two copies of the
code signature checks. The accessibility permission (accessibilityd) and the keychain
(keychaind and the Keychain Agent) already show how such a decision is kept and asked for.

## Decision

- **One small service, `permissionsd`** (`CoreServices/permissionsd`, root's, started by
  launchd on its first request), keeps every user's decisions for both permissions. It is
  the only writer: `/private/var/db/permissions/<uid>.plist`, root's, in a directory of
  root's that only root may read (0700). An app never opens it, and nothing it writes
  elsewhere (its preferences, the notification center's domain) changes a decision.
- **What a decision is about:** the app's code, by its designated requirement, checked
  against the audit token the kernel gives with each message, as accessibilityd and
  keychaind do; never its path, name or bundle identifier, which are kept only to show.
  An answer is that requirement's, compared as text, and not that of any code that
  satisfies it: an app writes its own designated requirement, and one that every program
  satisfies would otherwise carry its answer to all of them.
  The states are *not asked*, *allowed* and *denied*. Code without a valid signature (or
  without a designated requirement) has no requirement to keep: what the user chose for it
  holds while that process lives (its pid and pid version), and is forgotten when it ends.
- **Who checks is the service that does the work**, each time, by the token of the
  process it works for: notificationd before it shows a notification or
  keeps a scheduled one (and, for a scheduled one shown after the app quit, by the
  requirement kept with it); audiod for every session, when it starts and again whenever
  a decision changes. An app that talks to notificationd or audiod directly, without the
  frameworks, meets the same checks. Only root may ask permissionsd about another
  process's token.
- **What denied means:** notificationd does not hand the notification to the presenter,
  so it is not shown, heard or kept in the center's list; UserNotifications does not
  deliver it, so its badge is not set either. A badge an app sets on its own Dock tile
  (NSDockTile) is not a notification and needs no permission, as the public
  documentation of NSDockTile describes it. An allowed app gets only the options it was
  granted: no sound without the sound option, no badge without the badge option, and no
  banner without the alert option (then the presenter plays no sound either).
  audiod writes silence where the session's input would be: the app's IO goes on, with
  zeros, never with what the microphone recorded. Not asked is the same as denied.
- **Minkar's own apps** (platform binaries of the static trust cache) are not asked about
  notifications: they are the system's. They are asked about the microphone like any app.
- **Asking the user:** an app asks permissionsd (`request`). When nothing is decided it
  gets a ticket, good only for that process and that permission, and gives it to the
  Permission Agent (`org.minkar.permissionagent`, a LaunchAgent in the user's graphical
  session), which asks permissionsd what to ask, shows the window and gives permissionsd
  the answer. permissionsd knows the agent by the kernel's record of its code signature
  (a platform binary with the agent's signing identifier, of the same user), never by
  anything a message says. A process without a graphical session has nobody to ask, and
  stays not asked. The window is the Keychain Agent's kind: *Don't Allow* is the default,
  *Allow* must be clicked, a minute without an answer is no (for that question; nothing is
  kept), the window takes only the user's own input (`SPTUserInputOnly`), the app's name
  and its usage description are shown as clean text in quotes (`SystemPromptText.h`), one
  window at a time, and an app that insists is not asked again for a while.
- **The microphone's usage description** is the app's `NSMicrophoneUsageDescription`, shown
  in quotes as the app's own words. An app without one is not asked: its request is
  answered no and nothing is kept (the reference platform ends such an app; Minkar does
  not, so the gate's unattended apps go on).
- **Where the frameworks ask:** `UNUserNotificationCenter` when the app asks for
  authorization; `NSUserNotificationCenter`, which has no such call, at an app's first
  notification; `AVCaptureDevice requestAccessForMediaType:` for audio; and the HAL output
  unit when it starts with its input enabled (the path of `AudioQueueNewInput` and of
  AudioUnit recording), without waiting for the answer. A HAL IO procedure started directly
  on a device is not a reason to ask (audiod gives every session the device's input, and
  most of them only play): it gets silence until the app is allowed.
- **Changing one's mind:** System Preferences' Applications pane, Permissions, lists both
  permissions with the accessibility one, and can allow, deny or forget (back to not asked)
  each entry. permissionsd answers those messages only to System Preferences, by its code
  signature, and to root, as accessibilityd answers `AXW_OP_LIST` and `AXW_OP_REVOKE`. A
  change is posted (notify(3) `org.minkar.permissions.changed`); audiod checks its sessions
  again at once, so a recording in progress turns to silence. The Notifications pane's
  *Allow notifications* switch is the same decision, read from and written to permissionsd;
  the domain's own `allowed` key is no longer what decides.

## Consequences

- An app that asks and is refused keeps working: its notifications are not shown, its
  recording is silence; every call returns as documented for a refusal.
- The gate's apps run with nobody at the screen: they are never allowed the microphone
  and never allowed notifications (their windows time out to no), which is what a refusal
  looks like to them.
- The messages between the frameworks, the agent, the services and System Preferences are
  Minkar's own (`CoreServices/permissionsd/Permissions.h`, not installed); the interface
  the apps see is only the public API.
- Not done here: UserNotifications' provisional authorization is asked like any other
  (the reference grants it without asking); the camera has no device, so its requests are
  answered no without asking; the hardened runtime's audio-input entitlement is not
  checked; screen and system audio capture (process taps) are another permission.
