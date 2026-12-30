# The icons of Atlas's apps

Each app's icon: its source (`.svgz`, a compressed SVG) and the PNG its
bundle holds. They come, unmodified, from two icon themes by Matthieu James,
both under the GNU General Public License, version 3 (`COPYING`, `AUTHORS`):

- **Faience**, from `faience-icon-theme-master.zip`
  (SHA-256 `cbf7361be70e8b836c1f7ece211c562d2510519815eee555f3434ecbbc21a4a9`);
- **Faenza**, for the icons Faience lacks, from faenza-icon-theme commit
  `f361c7ecef7286e8785544567ae8be6fa2a723ec`
  (tarball SHA-256 `5db75bbc9c790fbd1c8247c3598fc4408bdee933d8a4c20201136512e2c76544`).

They are separate data files that keep their license: no code links with
them, and the apps' code stays under its own (BSD-2-Clause).

| App | Source |
|-----|--------|
| ArchiveManager | `Faience/apps/scalable/file-roller.svg` |
| Calculator | `Faience/apps/scalable/accessories-calculator.svg` |
| Disks | `Faience/apps/scalable/gparted.svg` |
| DocumentViewer | `Faience/apps/scalable/gnome-documents.svg` |
| ImageViewer | `Faenza/apps/scalable/f-spot.svg` |
| Logs | `Faenza/apps/scalable/logviewer.svg` |
| Screenshot | `Faience/apps/scalable/gnome-screenshot.svg` |
| SystemInformation | `Faenza/apps/scalable/hardinfo.svg` |
| SystemMonitor | `Faience/apps/scalable/utilities-system-monitor.svg` |
| Terminal | `Faience/apps/scalable/utilities-terminal.svg` |
| TextEditor | `Faience/apps/scalable/accessories-text-editor.svg` |

The PNGs are rendered from the sources with `rsvg-convert`: `TextEditor.png` at 512 pixels, the others at 256.
