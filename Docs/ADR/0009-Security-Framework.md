# ADR 0009: Security.framework

How Minkar provides the Security framework, for anyone working on keychains, certificates,
authorization or code signing queries. Status: accepted, 2026-11-09; recorded 2026-11-21; the keychain's part
replaced on 2026-12-25 (below).

## Context

Every designated app imports Security. The reference platform publishes its Security
sources under the APSL, but they are large, need their own daemons and build system, and
were not needed all at once. The apps' first needs were few: keychain passwords,
certificates and keys, authorization and code signing queries.

## Decision

- **Now:** Minkar's own subset with the public API: authorization for administrators by
  rule (no authentication dialog yet); keychain passwords through `SecItem` and the older
  calls, kept in a file only the user can read and not encrypted yet; keys and
  certificates on libcrypto; digest and verify transforms; code signing queries that
  report code as not signed.
- **Later:** the APSL Security sources (in `Frameworks/Security`) replace the subset, with
  an encrypted keychain service ([Compatibility.md](../Compatibility.md#system-services-minkar-lacks)).

## Consequences

- Apps link and run now; secrets are protected only by file permissions until the APSL
  sources come in.
- The subset's interface is the public one, so replacing it does not change the apps.

## 2026-12-25: the keychain is a service of Minkar's own

The passwords were in one file, not encrypted: any program of the user could read all of
them, and so could whoever had the disk. The APSL sources that were to replace it are about
130,000 lines with their own daemons. The maintainer chose a small service first; the APSL
sources may still replace it later, as the apps only see the public interface.

- **Service:** `keychaind`, root's, started by launchd. Security's `SecItem` and older calls
  ask it; no other process opens the file.
- **Encryption:** `~/Library/Keychains/login.minkar-keychain`, 0600. The items are one
  AES-256-GCM message under a random key; that key is kept in the same file, wrapped with
  AES-256-GCM under a key PBKDF2-HMAC-SHA-512 makes from the user's login password and a
  random salt. A changed byte makes the file fail to open, never open wrong.
- **Who may read a secret:** the app that added the item, known by its signature (its
  designated requirement, checked with the message's audit token), or those its `SecAccess`
  names. Any other gets `errSecAuthFailed`; there is no dialog to allow it yet. Changing or
  deleting an item needs the same. An item's attributes (its service, its account) are not
  secret, as the public documentation says: the user's other apps can see them.
  Entitlements do not give access.
  Code without a valid signature has no identity: it can neither keep an item nor read one
  (an ad hoc signature is enough; every designated app is signed).
- **Locked and unlocked:** the login window gives the password just checked to the service,
  which unlocks the user's keychain; ending the session locks it. After an automatic login
  it is locked, and the first app that needs it makes Minkar ask for the password (a caller
  that forbids asking gets `errSecInteractionNotAllowed`).
- **Changing the password** wraps the key again. When the old one is not known (an
  administrator sets another), the keychain keeps the old password
  and asks for it; once it is given, the keychain follows the new one.
- **The old file:** its items are taken in when the keychain is made, read back from the
  new file and compared; only then is it removed. It said nothing of whose each item was:
  the first app that asks for one's secret becomes its owner.
- **Not covered:** root while the user is logged in; a program that shows a window of its own
  asking for the password; one that starts an app without the hardened runtime with a library
  of its own inside (`DYLD_INSERT_LIBRARIES`), and so asks as that app; and an older copy of
  the file put back in its place.

## 2026-12-26: the user is asked (group cr/keychain-access-1)

- **Another app's item:** keychaind no longer answers `errSecAuthFailed` at once. It gives
  the app a ticket, bound to that process (its audit token: the pid and its version), the
  operation and the item as it is, and the app takes it to the Keychain Agent of its
  session. The agent shows the app's name and the item's (clean, short text,
  `SystemPromptText.h`) and asks: **Deny** (the default: Return, or a minute with no
  answer), **Allow** (this once), **Always Allow**. The agent tells keychaind the answer;
  keychaind checks that the sender is the agent by the kernel's record of its code
  signature (a valid platform binary with the agent's identifier, of the same user), keeps
  the answer on the ticket, and gives the secret to the app when it asks again with it. The
  agent never has the secret. A denial is `errSecUserCanceled`.
- **Always Allow** adds the app's designated requirement to the item's readers: it may then
  read the secret, not change or delete the item. Never by path or name; an app without a
  valid signature has no requirement, so it is only offered Allow.
- **Access control:** an item whose `kSecAttrAccessControl` asks for user presence or the
  device passcode asks for the login password in the same window, and keychaind checks it
  (OpenDirectory) with the backoff of unlocking. The app's `kSecUseOperationPrompt` is shown
  as its own text, in quotes. Biometry, a companion device and an application password,
  which Minkar does not have, cannot be met: `errSecAuthFailed`, without asking.
  `kSecAccessControlOr` takes one constraint; otherwise all are needed.
- **Never asked:** `kSecUseAuthenticationUIFail` gives `errSecInteractionNotAllowed`,
  `kSecUseAuthenticationUISkip` passes the item over, and so does a process with no agent to
  ask (no graphical session). The older calls (`SecKeychainFindGenericPassword`,
  `SecKeychainItemCopyContent`, `SecKeychainItemCopyAttributesAndData`, ...) follow the same
  rules. Changing another app's item is still refused without asking.
- **Hostile cases:** one window at a time, the others wait; an app that quits, or an item
  that changes or goes, ends its question as denied; an app just denied is not asked again
  for 10 seconds, and one is asked at most three times a minute, so a thousand requests are
  not a thousand windows; keychaind keeps at most 16 questions per user, each for at most
  150 seconds, and three wrong passwords end one.
