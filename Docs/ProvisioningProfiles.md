# Provisioning profiles

A program signed outside the trust cache may ask for a restricted entitlement
(one that is not `com.apple.security.*`, `com.apple.developer.*` or
`com.apple.application-identifier`; ADR 0001) only if its provisioning
profile allows it. Until 18 Dec 2026 such a program was always refused.
Now the kernel asks at every launch, and the profile decides. This is what
iTerm2 (`keychain-access-groups`), KeePassXC (the same) and UTM
(`com.apple.vm.device-access`, `com.apple.vm.networking`) need.

An allowed profile gives the program no privilege: it lets it start, and no
Minkar service grants anything for those entitlements.

## How

- **MinkarCodeIntegrity** (`Kernel/Extensions/MinkarCodeIntegrity`):
  `check_signature` no longer refuses a restricted entitlement outside the
  trust cache. `check_launch` (the MAC hook for launch constraints, run at
  every exec and posix_spawn after the image is loaded) asks profilecheckd
  about the main executable: its path and its CodeDirectory hash.
- **profilecheckd** (`CoreServices/profilecheckd`, a platform binary in the
  trust cache, started by launchd and kept alive) takes the requests with
  `__mac_syscall("MinkarCodeIntegrity", 2, ...)` and answers with call 3
  (`ProfileService.h`). The kernel takes these calls only from a platform
  binary with the entitlement `org.minkar.code-integrity.profile-service`,
  and from one process at a time.
- **Fail closed.** With no service, a full queue, no answer within 30
  seconds, or an interrupted wait, the launch is refused. Platform binaries
  never depend on profilecheckd.
- `profilecheckd -c PATH` judges a program without the kernel and says why.
  Refusals are in the kernel's log (`MinkarCodeIntegrity: refused PATH:
  restricted entitlement NAME outside the trust cache: WHY`) and in
  `/var/log/profilecheckd.log`.

## What is checked

In order; any failure refuses.

1. **The code signature** (Security, libsecurity_codesigning on the tree's
   CMS): it verifies, draws to the vendor's roots (`anchor apple generic`),
   and its team (the certificate's OU) is the CodeDirectory's. It must be
   the signature the kernel loaded: the same CodeDirectory hash. The pages
   are the kernel's to check, and the bundle's resources are not looked at.
   The result is kept by CodeDirectory hash.
2. **The profile**, `Contents/embedded.provisionprofile` of the bundle whose
   `Contents/MacOS` holds the executable. It is read at every launch. It must
   be a CMS message whose content is a property list.
3. **R2. Its signer's chain** draws to the vendor's roots only, judged at the
   profile's `CreationDate`.
4. **R5. Its signer** is the vendor's profile signer:
   - the leaf has the extension `1.2.840.113635.100.4.11`;
   - its key usage allows digital signatures;
   - its issuer has the extension `1.2.840.113635.100.6.2.1`;
   - its subject is exactly CN "Mac OS X Provisioning Profile Signing",
     O "Apple Inc.", C "US".
5. **R2.** Its `ExpirationDate` is after the launch's date.
6. `Platform` contains `OSX`. `ProvisionsAllDevices` is true and there is no
   `ProvisionedDevices` (Minkar has no device identifier).
7. **R4 and R3.** `TeamIdentifier` contains the signature's team. The
   signature's certificate is one of `DeveloperCertificates`, byte for byte,
   whatever its date. The profile's `com.apple.developer.team-identifier`,
   if it has one, is the team.
8. **R4.** The profile's `com.apple.application-identifier` is
   `TEAM.BUNDLEID` of this app, or `TEAM.*`. The signature's own
   application identifier, if it has one, is `TEAM.BUNDLEID`.
9. **Every restricted entitlement** the signature asks for is in the
   profile's `Entitlements`:
   - a true boolean only if the profile's is true (a false one asks for
     nothing);
   - each string equal to one of the profile's values, or under one that
     ends in `.*` (`TEAM.*` allows `TEAM.x`, not `TEAMX.x`; a lone `*`
     allows nothing).

**R1. The code's certificate** is judged at its time stamp's date when the
time stamp verifies: its authority's chain at the stamp's own date, with
the extended key usage `id-kp-timeStamping`, which must be critical. A
signature with no time stamp is judged now. A time stamp that is present but
does not verify refuses the signature: this is stricter than the rule
decided (which falls back to now), and still within it.

## Sources

- R1: RFC 3161, §2.3 ("This extension MUST be critical."), §2.4.2, §1 and
  §4. That the authority's chain is judged at `genTime` is inferred from
  §1 and §4: the maintainer's rule.
- R2: https://developer.apple.com/support/developer-id/ ("will evaluate
  the validity of your Developer ID provisioning profile at every app
  launch"; profiles are "valid for 18 years from the creation date" ...
  "regardless of the expiration date of your Developer ID certificate").
  That the signer's chain is judged at `CreationDate` is the maintainer's
  rule.
- R3, R4: the vendor's technical note TN3125, "Inside Code Signing:
  Provisioning Profiles" (the profile is "a property list wrapped within a
  CMS signature"; "The entitlements in the profile act as an allowlist";
  "Every entitlement claimed by the app must be in the profile's allowlist";
  `TEAMID.*`). Comparing the certificate byte for byte and not by date is
  the maintainer's rule.
- R5: the vendor's published Security (APSL 2.0, in the tree),
  `Frameworks/Security/OSX/sec/Security/SecPolicy.c`,
  `SecPolicyCreateOSXProvisioningProfileSigning`: "Require provisioning
  profile leaf marker OID (1.2.840.113635.100.4.11)", "Require intermediate
  marker OID (1.2.840.113635.100.6.2.1)", "Require key usage that allows
  signing". Requiring the exact subject is the maintainer's rule
  (18 Dec 2026); the name is the one the same Security gives its profile
  signer, `OSX/libsecurity_keychain/regressions/si-20-sectrust-provisioning.c`,
  line 37 (group cr/unsourced-12, Licensing.md).

## Known limits

- **Revocation is not checked**, neither for the profile's signer (the
  vendor's policy asks for OCSP) nor for the code's certificate. Minkar has
  no revocation checking yet.
- Only bundles: a program that is not `BUNDLE/Contents/MacOS/NAME` and asks
  for a restricted entitlement is refused.

## Tests

- `profilecheck-match-test` (in the image): the entitlement rules. With
  `signer LEAF INTERMEDIATE ROOT` it applies R5 to the given certificates.
- `image/profiles.sh` (minkar-tests) checks, over the published apps and
  copies of them:
  - the three apps are allowed, and the kernel lets iTerm2 start;
  - the signer rule against certificates made by a test authority: no
    extension, another subject, another issuer, a key that may not sign;
  - refused: no profile, a changed byte, another team's profile, a profile
    signed by a test authority, an executable out of its bundle, an expired
    profile (the clock moved twenty years on);
  - no service (refused at once), launchd starting it again, and a second
    service refused.
