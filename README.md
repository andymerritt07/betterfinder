# BetterFinder

A Windows Explorer–style file manager for macOS, with smart organization built in.

**[Read the full help guide →](GUIDE.md)** (also in the app under Help > BetterFinder Help)

## Install or update

Paste into Terminal (Applications > Utilities > Terminal):

```bash
curl -fsSL https://raw.githubusercontent.com/andymerritt07/betterfinder/main/install.sh | bash
```

After that, BetterFinder checks for new versions by itself and asks before updating.

## Build & run

```bash
./build.sh            # builds BetterFinder.app in this folder
./build.sh --install  # also copies it to /Applications
./build.sh --publish  # universal build, released on GitHub; installed copies offer the update
```

Requires macOS 14+ and the Xcode command-line tools (no full Xcode needed).

## What it does

- **One window, many tabs.** No lost Finder windows. Tabs are restored on relaunch.
  Press **⌥⌘E** from any app to bring BetterFinder forward; it also lives in the menu bar.
- **Explorer-style layout:** back/forward/up, a clickable breadcrumb address bar (click the `>` to
  jump to sibling folders, click empty space or press ⌘L to type a path), a labeled command bar,
  a preview/details pane, and a status bar with selection size and free space.
- **Everything visible:** New, Cut/Copy/Paste, Rename (F2), Share, Delete, Sort, Group, View,
  Copy Path, Compress/Extract, Open in Terminal, Open With, Pin to Quick Access, all in the
  command bar and right-click menus.
- **Smart search:** plain-English queries like `pdfs last week`, `photos bigger than 5mb`,
  `invoice 2024`, `installers older than 3 months`. Searches the folder and its subfolders.
- **Smart grouping:** group by date (Today / Yesterday / Last week…), type, size, or name.
  Each folder remembers its own view; Downloads and Desktop default to date groups.
- **Organize assistant (✨):** finds duplicates, old installers, screenshots, stale files, and loose
  files to sort by type. You review everything first, deletions go to the Trash, and ⌘Z undoes it all.
- **Frequently Used** folders are learned from how you navigate.
- **Network shares that stay connected:** press ⌘K (or type `\\server\share` in the address bar).
  Saved shares appear under **Network** in the sidebar with a status dot, and reconnect on their own
  after sleep, Wi-Fi changes, or a dropped connection, using the password saved in your Keychain.
  Turn on **Open at Login** (BetterFinder menu or menu bar icon) so they come back after a restart.
- **Bring in Finder windows:** opens your current Finder windows as tabs (and optionally closes them).

All file operations (move, rename, trash, paste, organize) can be undone with ⌘Z.
