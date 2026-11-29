# Menu bar icons

The icons of the menu bar's status items (the volume, network and
displays extras). They are Bootstrap Icons (16 px grid, outline style),
from the twbs/icons repository at tag v1.13.2, commit
`afbfcbcb9bea79ea9923fa9ef82ea03d7ee6c01f`, under the MIT License
(`LICENSE`, The Bootstrap Authors). Chosen by the maintainer on
28 Nov 2026, in place of Lucide's. They are an exception to the rule of
no third-party artwork, as the Faience and Faenza themes are
(`../Icons/README.md`), and stay separate data files under their license.
No brand icons are taken from the set.

`pack.txt` lists each icon: the name it is installed under and the
Bootstrap Icons icon it comes from. `SHA256SUMS` pins the SVGs in `svg/`
(unmodified); `fetch.sh` downloads them again, checks them and renders
`png/` (36 px, 18 points at 2x) and `png/large/` (192 px, for the volume keys' level, drawn at 96 points). `audio-volume-mediumhigh` is derived here, not downloaded: `volume-up` without its outer
wave (two waves, between `volume-down`'s one and `volume-up`'s three), as the MIT license
allows. Only the icons the menu bar uses are
here.

Installed in `/System/Library/MenuBarIcons/<name>.png`, black on clear:
the status items use them as template images, which the menu bar draws
in its own color. The SVGs, the license and this file go beside them.
