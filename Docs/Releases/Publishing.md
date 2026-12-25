# Publishing a release

The steps, in order. The maintainer confirms before the first one that leaves the build
host; nothing is tagged, pushed to `main` or uploaded before.

1. **Commit C** holds all the code. Every gate runs on it (M2 to M6, the installation from
   the medium, BC, the whole test suite), in QEMU and on PC 1. A fix after C makes a new C,
   and the gates run again.
2. **The files to publish** are made from C with `bmake release-image`, and only with it:
   the installation medium without the development images' accounts, keys and tests.
   `Minkar.img` and what `bmake installer-image` makes are for the project's tests and are
   never published. The key of the tests exists for them alone.
3. **The checker is a gate** (25 Dec 2026). `Image/check-release.sh FILE VERSION FAMILY`
   must end in `check-release: PASS` for every file, run on the very file that will be
   uploaded: for a compressed one, on what it gives when decompressed. A file that does not
   pass is not uploaded, whatever the reason. Its whole output goes into the notes.
4. **The medium itself is installed** in QEMU and must start and reach Setup.
5. **Commit D** only touches `Docs/`: the matrix and its history, the notes with C's hash,
   the gates, the checker's output, the sizes and the SHA-256. Its message carries
   `git diff --stat C D`.
6. **The maintainer sees** the diff, the notes, any notice, the hashes, the matrix and the
   checker's output, and confirms. The summary they are shown compares the release with the
   rules in [Decisions.md](../Decisions.md) and says, before anything is published, each one
   it does not meet (25 Dec 2026).
7. `main`, then the annotated tag on D, then the release page with the files and
   `SHA256SUMS`.
8. **What was uploaded is downloaded again**, compared with `SHA256SUMS`, and the checker
   run on it once more. If anything differs, the files are withdrawn at once.
