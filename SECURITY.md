# Security

## Which versions get fixes

Only the latest 25.x release does. A fix comes out as a new release, not as a patch for an
older one: to have it, move to the latest.

| Version | Fixes |
| --- | --- |
| 25.5.3 (the latest 25.x) | Yes |
| 25.5.2 | No: move to 25.5.3 |
| 25.5.1 | No: move to 25.5.3 |
| 25.5.0 | No: move to 25.5.3. Its images were withdrawn |
| 19.6.0 | No: **end of life** since 25 December 2026. It gets no fixes of any kind; do not use it |

Minkar is a Pre Alpha: do not use it for anything that depends on its security. **While it
is one, do not use it with data whose origin you do not trust**: files, disk images and
apps from people or places you do not know.

## How soon a fix comes out

Decided on 27 December 2026:

| Kind | What it is | When it comes out |
| --- | --- | --- |
| Urgent | It can be used over the network, or without anything done by the user | In a release of its own, at once |
| Grouped | It takes opening a file prepared for it | Kept private, and out with the next correction, within 14 days at most |

A problem that is being kept is not described in the public repository, its issues or its
commits until the release that fixes it.

## Reporting a security problem

**Do not describe it in a public issue, a pull request or a discussion.**

1. On GitHub, open the repository's **Security** tab and choose **Report a vulnerability**.
   Only the maintainers see the report.
2. If that button is not there, open an issue that says only that you want to report a
   security problem, with no details, and wait to be told where to send them.

Say, as far as you know: the version (`sw_vers`), the part of the system, how to make it
happen, and what somebody could do with it. Please do not include other people's data, and
do not test on systems that are not yours.

Once there is a fix, it is published with a notice on the page of each release it
affects, saying what was wrong and what to do. You are credited in it if you want to be.
