# BetterFinder Help Guide

BetterFinder is a file manager for the Mac that works like Windows File Explorer:

- one window with tabs
- a labeled command bar instead of hidden menus
- a clickable address bar where you can also type a path
- plain-English search
- an **Organize** helper that tidies folders for you
- Windows network shares that stay connected

Almost everything you do to files can be undone with **⌘Z**.

**Contents**

1. [Installing and updating](#1-installing-and-updating)
2. [The window at a glance](#2-the-window-at-a-glance)
3. [Getting around](#3-getting-around)
4. [Tabs](#4-tabs)
5. [The sidebar](#5-the-sidebar)
6. [Views, sorting and grouping](#6-views-sorting-and-grouping)
7. [Working with files](#7-working-with-files)
8. [Undo](#8-undo)
9. [Smart search](#9-smart-search)
10. [Organize this folder](#10-organize-this-folder)
11. [Network shares](#11-network-shares)
12. [The preview pane](#12-the-preview-pane)
13. [Folder colors and themes](#13-folder-colors-and-themes)
14. [Menu bar icon, global shortcut and Open at Login](#14-menu-bar-icon-global-shortcut-and-open-at-login)
15. [Keyboard shortcuts](#15-keyboard-shortcuts)
16. [Troubleshooting](#16-troubleshooting)
17. [Where your settings are kept](#17-where-your-settings-are-kept)

---

## 1. Installing and updating

**To install or update,** open Terminal (Applications > Utilities > Terminal), paste this line, and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/andymerritt07/betterfinder/main/install.sh | bash
```

This one line:

- downloads the latest version and checks it
- quits BetterFinder if it's running
- puts the new copy in Applications
- opens it

**To install by hand:**

1. Download `BetterFinder.zip` from the [latest release](https://github.com/andymerritt07/betterfinder/releases/latest) and unzip it.
2. Open it. If you open it straight from Downloads, it offers **Install & Relaunch** to copy itself into Applications.
3. If macOS refuses to open it the first time, do either of these:
   - Run `xattr -dr com.apple.quarantine /Applications/BetterFinder.app` in Terminal.
   - Go to System Settings > Privacy & Security and click **Open Anyway**.

**Automatic updates:**

- **When it checks:** a few seconds after launch, every 2 hours, and when you switch back to it.
- **The prompt:** when there's a new version it shows *"A new version of BetterFinder is available"*, with what's new.
  - **Update & Relaunch** installs it, then BetterFinder quits and reopens with your tabs.
  - **Later** skips that version.
- **To check now,** choose **BetterFinder > Check for Updates…**.

**Permissions you may be asked for:**

- **Desktop, Documents and Downloads:** macOS asks the first time BetterFinder opens each one. Click **Allow**.
- **Full Disk Access** (optional): lets BetterFinder see every folder without prompts. Turn it on in System Settings > Privacy & Security > Full Disk Access.
- **Automation > Finder:** only asked for the first time you use **Bring In Open Finder Windows as Tabs**.

---

## 2. The window at a glance

```
┌────────────┬───────────────────────────────────────────────────────────┐
│            │ Tabs:  [Documents] [Downloads] [+]                        │
│  Sidebar   │ ◀ ▶ ▲ ⟳   Home > Documents > Projects       🔍 Search      │
│            │ New▾ Cut Copy Paste Rename Share Delete Sort▾ Group▾ …     │
│ Quick      ├──────────────────────────────────────────┬────────────────┤
│ Access     │                                          │                │
│ Smart      │   File list (Details or Large Icons)     │  Preview pane  │
│ Views      │                                          │                │
│ Frequently │                                          │                │
│ Used       │                                          │                │
│ Locations  │                                          │                │
│ Network    ├──────────────────────────────────────────┴────────────────┤
│            │ 42 items · 3 selected · 12.4 MB         210 GB available  │
└────────────┴───────────────────────────────────────────────────────────┘
```

- **Tab strip:** one tab per folder.
- **Navigation bar:**
  - Back, Forward, Up and Refresh buttons.
  - The address bar.
  - The search box.
- **Command bar,** with labeled buttons:
  - **New ▾**, **Cut**, **Copy**, **Paste**, **Rename**, **Share**, **Delete**
  - **Sort ▾**, **Group ▾**, **View ▾**
  - **✨ Organize**, **Theme ▾**, **More ▾**
  - **Details**, which shows or hides the preview pane.
- **File list:** the folder's contents.
- **Preview pane:** a preview of the selected file, and its details.
- **Status bar:**
  - the number of items
  - how many are selected and their total size
  - free space on the disk
  - a Details / Large Icons switch

The window remembers your open tabs. Closing the window doesn't quit BetterFinder: it keeps running in the menu bar, ready for **⌥⌘E**.

---

## 3. Getting around

**Open a folder or file:**

- **Double-click** it, or select it and press **Return** (or **⌘O** / **⌘↓**).
- If you select several items and open them:
  - each folder opens in its own tab
  - each file opens in its app

**Back, forward and up:**

- **Back:** **⌘[**, or **Backspace** (⌫), as in Windows.
- **Forward:** **⌘]**.
- **Up to the enclosing folder:** **⌘↑**. The folder you came from stays selected.

### The address bar

It normally shows the path as **breadcrumbs**, for example `Home > Documents > Projects`.

- **Click a crumb** to jump to that folder.
- **Click a `>` arrow** between crumbs to see that folder's subfolders and jump straight into one.
- **Drop files on a crumb** to move them there.

**Typing a path:**

1. Click the empty part of the bar, or press **⌘L** (or **⇧⌘G**).
2. Type a path and press **Return**. **Esc** cancels.

What you can type:

| Type | Goes to |
|---|---|
| `~/Documents/Projects` | That folder (`~` means your home folder) |
| `/Applications` | Any folder on the Mac |
| `~/Downloads/report.pdf` | Opens the folder, selects the file, and opens it |
| `\\fileserver\Shared` | Connects to a Windows share and opens it (see [section 11](#11-network-shares)) |
| `smb://fileserver/Shared/Team` | The same, Mac style; `afp://` and `nfs://` also work |

The **copy** button at the right end of the address bar copies the current folder's path.

### The Go menu

The **Go** menu jumps to common places:

| Place | Shortcut |
|---|---|
| Home | ⇧⌘H |
| Desktop | ⇧⌘D |
| Documents | ⇧⌘O |
| Downloads | ⌥⌘L |
| Applications | ⇧⌘A |
| Recent Files | ⇧⌘F |

---

## 4. Tabs

**Opening tabs:**

- **⌘T** or the **+** button opens a new tab in the current folder.
- **Right-click a folder** and choose **Open in New Tab**.

**Closing tabs:**

- **⌘W** closes the current tab. When it's the last tab, ⌘W closes the window.

**Moving between tabs:**

- **⌃Tab** / **⌃⇧Tab** goes to the next or previous tab.
- **⌘1** to **⌘9** jumps to a tab.

**Right-click a tab** for:

- **New Tab**, **Duplicate Tab**, **Close Tab**, **Close Other Tabs**
- **Pin to Quick Access**

**Drop files onto a tab** to move them into that tab's folder.

**Your tabs come back** when you reopen BetterFinder.

### Bringing in Finder windows

**File > Bring In Open Finder Windows as Tabs** turns every open Finder window into a BetterFinder tab. It's also under **More ▾** and the menu bar icon.

BetterFinder lists the windows it found, and you choose:

- **Open as Tabs & Close in Finder**
- **Open as Tabs**

---

## 5. The sidebar

| Section | What's there |
|---|---|
| **Quick Access** | Your pinned folders. Home, Desktop, Documents and Downloads are pinned to start with. Drag them to reorder. |
| **Smart Views** | **Recent Files:** files you've opened anywhere in your home folder in the last 30 days, newest first. |
| **Frequently Used** | Up to 6 folders BetterFinder learns you visit often. It appears once you've visited a folder a few times. |
| **Locations** | iCloud Drive, Applications, and your disks, including USB drives. |
| **Network** | Your saved network shares with a status dot, any other mounted network drives, and **Connect to Share…**. |

**Pinning a folder to Quick Access:** right-click the folder (in the list, the sidebar, a tab, or the folder's background) and choose **Pin to Quick Access**. **Unpin from Quick Access** removes it.

**Right-click a sidebar folder** for:

- **Open in New Tab**
- **Pin to Quick Access** / **Unpin from Quick Access**
- **Organize…**
- **Folder Color ▸**
- **Copy Path**
- **Show in Finder**

**Drop files on a sidebar folder** to move them there.

---

## 6. Views, sorting and grouping

### Two layouts

Switch with **View ▾**, the switch in the status bar, or **⌃⌘1** / **⌃⌘2**.

- **Details:** a list with **Name**, **Date Modified**, **Type** and **Size** columns.
  - Click a column header to sort by it. Click it again to reverse the order.
- **Large Icons:** a grid with real thumbnails of photos, videos, PDFs and documents.
  - Click to select, **⌘-click** to add or remove one item, **⇧-click** to select a range.
  - In this layout you can drop files onto a folder icon to move them into it.

### Sorting

**Sort ▾** sorts by **Name**, **Date Modified**, **Type** or **Size**, **Ascending** or **Descending**.

- Folders always come first.
- Numbers sort the way people expect: "file2" comes before "file10".

### Grouping

**Group ▾** splits the list into labeled sections. Each section header shows how many items it has.

| Group by | Sections |
|---|---|
| **Date Modified** | Today, Yesterday, Earlier this week, Last week, Earlier this month, Last month, Earlier this year, then by year |
| **Type** | Folders, Applications, Images, Videos, Music & Audio, PDFs, Documents, Spreadsheets, Presentations, Archives, Installers & Disk Images, Code, Other |
| **Size** | Empty, Tiny (under 16 KB), Small, Medium, Large, Huge (over 1 GB) |
| **Name** | A to Z, and "# 0–9 & symbols" |

### Each folder remembers its own view

Sorting, grouping and layout are saved per folder. Some folders start with sensible defaults:

- **Downloads and Desktop:** newest first, grouped by date.
- **Pictures, Movies and Applications:** Large Icons.
- **Everything else:** Details, sorted by name.

### Hidden files

**⇧⌘.** (Shift-Command-period) shows or hides hidden files. You can also use **View ▾ > Hidden Files** or right-click the background. Hidden files appear faded.

---

## 7. Working with files

### Creating

- **New ▾ > Folder** (**⇧⌘N**) creates "New Folder". You can type its name right away.
- **New ▾ > Text Document** creates an empty "New Text Document.txt".

### Selecting

- **⌘A** selects everything.
- **More ▾** also has **Invert Selection** and **Select None**.
- **Esc** deselects.

### Copy, cut and paste

| Action | Keys | Notes |
|---|---|---|
| Copy | ⌘C | Then **⌘V** in another folder to paste a copy |
| Cut | ⌘X | Then **⌘V** to **move** the files, as in Windows |
| Paste | ⌘V | Files copied in Apple's Finder or other apps paste too |
| Duplicate | ⌘D | Makes "name copy" next to the original |

**Name clashes:** BetterFinder never overwrites a file. If a file with the same name is already there, the new one is called "Report (2).pdf", then "Report (3).pdf", and so on.

### Drag and drop

You can drag files onto:

- the file list
- a folder icon (in Large Icons)
- a tab
- a breadcrumb
- a sidebar folder

What a drag does:

- **Within the same disk** it moves the files. **To another disk** it copies them.
- **Hold ⌥ (Option)** while dropping to always copy.
- **To other apps:** you can drag files out, for example into an email.

### Renaming

- Press **F2**, or click **Rename**, or right-click and choose **Rename…**.
- Changing only the capitalization works too, for example "report" to "Report".

### Deleting

- **Delete** in the command bar, **⌘⌫** (Command-Backspace), or the **⌦** forward-delete key moves items to the **Trash**.
- **Plain Backspace (⌫) does *not* delete.** It goes back, as in Windows.
- Deleting is always undoable with ⌘Z.

### Zip files

- **Compress to ZIP:**
  - One item becomes "name.zip".
  - Several items from one folder become "Archive.zip".
- **Extract Here:** unzips into a new folder named after the zip.

Long jobs (copying, compressing, extracting) run in the background with a message at the bottom of the window. You can keep working while they run.

### Right-click menu on files and folders

- **Open**, **Open in New Tab** (folders), **Open With ▸** (files)
- **Open Containing Folder:** in search results and Recent Files, goes to where the file lives.
- **Cut**, **Copy**, **Copy as Path**, **Paste Into Folder**
- **Rename…**, **Duplicate**, **Compress to ZIP**, **Extract Here**
- **Folder Color ▸**
- For a single folder:
  - **Pin to Quick Access**
  - **Open in Terminal**
  - **Organize This Folder…**
- **Show in Finder:** opens the item in Apple's Finder, for anything BetterFinder doesn't do, such as Get Info or tags.
- **Move to Trash**

### Right-click on the empty background

- **New ▸**, **Paste**
- **Sort By ▸**, **Group By ▸**, **View ▸**
- **Refresh**
- **Organize This Folder…**, **Open in Terminal**, **Copy Folder Path**, **Pin to Quick Access**
- **Show Hidden Files**

### More ▾

The **More ▾** button collects the rest:

- **Select All**, **Invert Selection**, **Select None**
- **Copy Path**, **Duplicate**
- **Compress to ZIP**, **Extract Here**
- **Open in Terminal**, **Show in Finder**
- **Pin to Quick Access**
- **Connect to Network Share…**
- **Bring In Open Finder Windows as Tabs**

### Sharing

**Share** opens the Mac's share menu, with AirDrop, Mail, Messages and so on.

### Live updates

Folders update by themselves when files change, including changes made by other apps.

---

## 8. Undo

**⌘Z undoes almost any file change, and ⇧⌘Z redoes it.** That includes:

- moves, cut-and-paste, and drag-and-drop
- renames
- moving to the Trash: the item goes back where it was
- copies, duplicates, new folders and documents, zip and unzip: the new item goes to the Trash
- a whole **Organize** run, all in one step

The Edit menu shows what will be undone, for example "Undo Move to Trash".

---

## 9. Smart search

Click the search box or press **⌘F**, and type what you're looking for in plain English.

- **What it searches:** the current folder **and everything inside it**.
- **Clearing:** **Esc** or the ⓧ clears the search.
- **What it understood:** a banner above the results shows how your search was read, for example *"Showing PDFs · changed last week"*.

**Examples:**

| Try | Finds |
|---|---|
| `invoice` | Files with "invoice" in the name |
| `pdfs last week` | PDFs changed last week |
| `photos bigger than 5mb` | Images over 5 MB |
| `invoice 2024` | Files named "invoice" changed in 2024 |
| `installers older than 3 months` | .dmg/.pkg files not changed in 3 months |
| `videos over 1gb` | Large videos |
| `spreadsheets this month` | Excel/Numbers/CSV files changed this month |
| `*.psd` or `.png` | Files with that extension |
| `big` / `large` / `huge` | Files over 100 MB |

**What it understands:**

- **Kinds:**
  - pdfs; images, photos, pictures, screenshots; videos, movies
  - music, songs, audio; documents, docs; spreadsheets, excel
  - presentations, slides, powerpoint, keynote
  - archives, zips; installers, dmg
  - code, scripts; apps; folders
- **File extensions:** e.g. `png`, `docx`, `mp4`, `zip`, or `.ext`.
- **Size:**
  - `bigger than 10mb`, `over 2gb`, `smaller than 100kb`, `under 1mb`
  - With no unit, MB is assumed.
- **Dates:**
  - `today`, `yesterday`, `this week`, `last week`, `this month`, `last month`, `this year`, `last year`
  - `last 3 days`, `past 2 weeks`, `older than 6 months`, `recent`
  - A year, such as `2023`

**Other words** must all appear in the file name. Capitals and accents don't matter.

**In Recent Files,** search filters the recent list.

**Speed limits:** search skips app bundles, `node_modules` and `.git` folders, and stops after 1,500 results so it stays fast. It looks at file names, not what's inside files.

---

## 10. Organize this folder

**Organize** looks at a folder and suggests ways to tidy it. **Nothing changes until you click Apply.**

**To open it,** use any of these:

- the **✨ Organize** button
- **Organize > Organize This Folder…** (**⌥⌘O**)
- right-click a folder
- the banner that appears in folders with 40 or more loose files

The banner's **×** hides it for that folder for good.

**What it can suggest:**

| Suggestion | What it does |
|---|---|
| **Remove duplicate files** | Finds files with exactly the same contents. It keeps the original (shortest name, then oldest) and moves the copies to the Trash |
| **Clear out old installers** | .dmg, .pkg and .iso files more than 2 weeks old go to the Trash |
| **Gather screenshots** | Screenshots and screen recordings move into a **Screenshots** folder |
| **Archive files you haven't touched in 6+ months** | In Downloads and Desktop only, old files move into an **Archive** folder |
| **Sort loose files into folders by type** | Files move into Images, Videos, Audio, PDFs, Documents, Spreadsheets, Presentations, Archives, Installers, Code or Apps |
| **Remove empty folders** | Empty subfolders go to the Trash |

**Reviewing before you apply:**

- **Untick** any suggestion you don't want.
- Click **Review N items** to see each file and where it will go, and untick single files.
- Click **Apply** when you're happy.

**Undoing:** everything that's deleted goes to the Trash, not away for good, and **⌘Z** undoes the whole run.

**What it looks at:** only the top level of the folder you're organizing, not its subfolders.

---

## 11. Network shares

BetterFinder connects to Windows (SMB) file shares and **keeps them connected**. It reconnects after sleep, Wi-Fi changes, a dropped connection, or a restart.

### Connecting

1. Press **⌘K**, or click **Connect to Share…** at the bottom of the sidebar. Or type the address straight into the address bar.
2. Type the share the Windows way, e.g. `\\fileserver\Shared`. These also work:
   - `smb://fileserver/Shared`
   - `\\fileserver\Shared\Team\Reports`: anything after the share name opens as a folder
   - `afp://` and `nfs://` addresses
3. Leave **Keep this share connected (reconnect automatically)** ticked.
4. Click **Connect**.
5. The first time, macOS asks for your username and password. **Tick "Remember this password in my keychain"** so BetterFinder can reconnect by itself later.

### The Network section of the sidebar

Each saved share shows a status:

| Icon | Meaning |
|---|---|
| 🟢 green dot | Connected |
| spinner | Connecting |
| 🔑 orange key | Needs you to sign in: click it |
| ⚠️ orange triangle | The server can't be reached right now. BetterFinder keeps trying |
| ○ hollow circle | Not connected: click to connect |

**Right-click a share** for:

- **Open in New Tab**
- **Connect** / **Disconnect** / **Sign In & Connect…**
- **Reconnect Automatically** (on or off)
- **Copy Windows Path (\\server\share)** and **Copy smb:// Address**
- **Remove from Sidebar**

**Shares you connected in Finder** also show up under Network. Right-click one and choose **Keep Connected** to have BetterFinder look after it too.

**Disconnecting:** when you choose **Disconnect**, BetterFinder stops reconnecting that share until you connect it again yourself.

### Keeping shares after a restart

Turn on **Open at Login (keeps shares connected)**. It's in the BetterFinder menu and the menu bar icon menu. BetterFinder then starts with your Mac and reconnects your shares.

### How passwords are kept

BetterFinder never stores passwords itself. It uses the password macOS saves in your Keychain when you tick "Remember this password". Background reconnects never pop up a login box. If a password is needed, the share shows the key icon instead.

---

## 12. The preview pane

Show or hide it with **Details** in the command bar, **View ▾ > Preview Pane**, or **⌥⌘P**.

**One item selected:**

- a large preview
- name and kind
- **Open** and **Open With…** buttons
- size, or the number of items for a folder
- image dimensions
- modified and created dates
- where it is
- the first part of the text, for text and code files

**Several items selected:** how many, their total size, and what kinds they are.

**Nothing selected:** a summary of the folder, with how many folders and files it has, the total size, and "What's in here" by kind.

**Quick Look:** press **Space** on a selection for a full-size preview, exactly like Finder. Space again closes it.

---

## 13. Folder colors and themes

### Folder colors

Right-click one or more folders, in the list or the sidebar, and choose **Folder Color ▸**. The choices are Red, Orange, Yellow, Green, Teal, Blue, Purple, Pink, Gray, or **No Color**.

- **Where it shows:** the folder icon is tinted everywhere in BetterFinder.
- **What it changes:** colors are kept by BetterFinder only. They don't change the folder or its Finder tags.
- **Following the folder:** a color follows the folder when you rename or move it in BetterFinder, not when you do that in Finder.
- **Subfolders:** they keep their own color, or none.

### Color themes

Click **Theme ▾** in the command bar to see previews, or use **View > Color Theme**.

- **System** (default): follows your Mac's light or dark mode and accent color.
- **Dark:** Midnight, Graphite, Nord, Dracula, Forest, Ember.
- **Light:** Paper, Ocean, Mint, Rosé, Lavender.

---

## 14. Menu bar icon, global shortcut and Open at Login

- **⌥⌘E** (Option-Command-E) brings BetterFinder to the front **from any app**.
- **The 📁 icon in the menu bar** is always there while BetterFinder runs. Its menu has:
  - **Show BetterFinder**
  - your **Quick Access** and **Frequently Used** folders
  - **Recent Files**
  - **Bring In Open Finder Windows as Tabs**
  - your **Network Shares**, with ● connected or ○ not connected; click one to connect and open it
  - **Connect to Share…**
  - **Open at Login (keeps shares connected)**
  - **Quit BetterFinder**
- **Closing the window** leaves BetterFinder running in the menu bar. Use **Quit** from the icon, or ⌘Q, to quit.

---

## 15. Keyboard shortcuts

Also listed in **Help > Keyboard Shortcuts** inside the app.

| Shortcut | Action |
|---|---|
| **⌥⌘E** | Show BetterFinder from any app |
| ⌘T / ⌘W | New tab / close tab |
| ⌃Tab / ⌃⇧Tab | Next / previous tab |
| ⌘1 – ⌘9 | Jump to tab |
| ⌘L or ⇧⌘G | Type a path |
| ⌘F | Search |
| ⌘[ or ⌫ / ⌘] | Back / forward |
| ⌘↑ | Up to the enclosing folder |
| ⌘R | Refresh |
| Return, ⌘O, ⌘↓ | Open |
| Space | Quick Look |
| F2 | Rename |
| ⌘C / ⌘X / ⌘V | Copy / cut / paste files |
| ⌘D | Duplicate |
| ⌘A | Select all |
| Esc | Clear search, or deselect |
| ⌘⌫ or ⌦ | Move to Trash |
| ⌘Z / ⇧⌘Z | Undo / redo any file change |
| ⇧⌘N | New folder |
| ⌥⌘O | Organize this folder |
| ⌘K | Connect to a network share |
| ⌃⌘1 / ⌃⌘2 | Details / Large Icons |
| ⌥⌘P | Show / hide the preview pane |
| ⇧⌘. | Show / hide hidden files |
| ⇧⌘H, ⇧⌘D, ⇧⌘O, ⌥⌘L, ⇧⌘A | Go to Home, Desktop, Documents, Downloads, Applications |
| ⇧⌘F | Recent Files |

---

## 16. Troubleshooting

**"Can't open this folder".**
macOS is protecting it. Click **Open Privacy Settings** and allow BetterFinder, or give it **Full Disk Access**. Then click **Try Again**.

**A network share shows a key icon.**
Click it and sign in. Tick **"Remember this password in my keychain"** so it can reconnect by itself.

**A network share shows a warning triangle.**
The server can't be reached. Check Wi-Fi or VPN. BetterFinder keeps retrying every minute and right after the network comes back.

**Shares don't come back after a restart.**
Turn on **Open at Login** in the BetterFinder menu.

**"Bring In Open Finder Windows" says it couldn't read Finder.**
Allow it in System Settings > Privacy & Security > Automation > BetterFinder > Finder.

**I pressed Backspace and went back instead of deleting.**
That's on purpose, as in Windows Explorer. Use **⌘⌫** or the **Delete** button to move files to the Trash.

**I need Get Info, tags or an alias.**
Right-click and choose **Show in Finder**, then use Finder for those.

**"Open at Login" won't turn on.**
Make sure BetterFinder is in your Applications folder, then try again.

**"BetterFinder is damaged and can't be opened".**
Run `xattr -dr com.apple.quarantine /Applications/BetterFinder.app` in Terminal, or reinstall with the one-line installer.

---

## 17. Where your settings are kept

All of BetterFinder's settings are in the Mac's standard preferences for `local.betterfinder.app`:

- open tabs
- Quick Access pins
- per-folder views
- folder colors
- theme
- saved network shares
- dismissed tidy banners

BetterFinder stores **no passwords**. Network share passwords live in your macOS Keychain, saved by macOS itself.

**To remove BetterFinder:**

1. Turn off **Open at Login**.
2. Quit from the menu bar icon.
3. Drag BetterFinder from Applications to the Trash.
