# Menu bar icons

The icons of the menu bar's status items (the volume, network and
displays extras). They are Phosphor icons (256-unit grid, regular style),
from the phosphor-icons/core repository at version 2.1.1, commit
`fe23e2534cdb7bec24bd8e6bd99b3676bcf0d54f`, under the MIT License
(`LICENSE`, Phosphor Icons): the same set and version as the system
symbols (`Frameworks/AppKit/Symbols`). Chosen by the maintainer on
19 Dec 2026, in place of Bootstrap Icons (28 Nov 2026), so that Atlas's
icons look alike. They are an exception to the rule of no third-party
artwork, as the Faience and Faenza themes are (`../Icons/README.md`), and
stay separate data files under their license. No brand icons are taken
from the set.

`pack.txt` lists each icon: the name it is installed under and the
Phosphor icon it comes from. `SHA256SUMS` pins the SVGs in `svg/`
(unmodified); `fetch.sh` downloads them again, checks them and renders
`png/` (36 px, 18 points at 2x) and `png/large/` (192 px, for the volume
keys' level, drawn at 96 points). The volume has three levels besides
muted: Phosphor's speaker has no, one or two waves. Only the icons the
menu bar uses are here.

Installed in `/System/Library/MenuBarIcons/<name>.png`, black on clear:
the status items use them as template images, which the menu bar draws
in its own color. The SVGs, the license and this file go beside them.
