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
