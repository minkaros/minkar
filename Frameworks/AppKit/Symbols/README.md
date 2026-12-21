# System symbols

The images `+[NSImage imageWithSystemSymbolName:accessibilityDescription:]`
returns. They are Phosphor icons (256-unit grid; regular style, and fill
style for the names that end in `.fill`), from the phosphor-icons/core
repository at version 2.1.1, commit
`fe23e2534cdb7bec24bd8e6bd99b3676bcf0d54f`, under the MIT License
(`LICENSE`, Phosphor Icons). Chosen by the maintainer on 19 Dec 2026,
compared with Lucide and Bootstrap Icons. They are an exception to the
rule of no third-party artwork, as the menu bar's icons
(`SystemLibrary/MenuBarIcons`) and the Faience and Faenza themes
(`SystemLibrary/Icons`) are, and stay separate data files under their
license.

`pack.txt` (in `Frameworks/AppKit/symbols-fetch`) lists each name an app
asks for and the Phosphor icon drawn for it (`:fill` for the fill style).
`SHA256SUMS` pins the SVGs (unmodified) in `Sources/`; `fetch.sh` downloads
them again, checks them and renders a PDF for each name, 16 points square,
black on clear. Only the names the designated apps use are here; a name
with no image is nil, as on the reference platform for a name the system
does not have.

Installed in `AppKit.framework/Resources/Symbols/<name>.pdf`, used as
template images; the SVGs, the license and this file go beside them.
