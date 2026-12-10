# Notepad for Mac

<img src="Resources/Notepad.png" alt="Notepad for Mac logo" width="160">

Notepad for Mac is a free, open-source Windows Notepad alternative built for macOS. It’s a lightweight plain-text editor with a clean Mac design, tabs, and drafts that reopen where you left off.

I missed Windows Notepad after switching to a Mac, so I built the notepad I wanted. Open it for a quick note or a plain-text file, and turn on extras like Markdown, checklists, or a Kanban board in Settings when you need them.

**[Download Notepad 1.8.5 preview for Mac (.dmg)](https://github.com/kudala-bharani/notepad-for-mac/releases/download/v1.8.5-preview/Notepad-1.8.5.dmg)**

macOS 13 Ventura or later · Apple silicon and Intel · [Installation instructions](#install) · [Website](https://kudala-bharani.github.io/notepad/)

This started as something I built for myself. I’m sharing it for anyone who wants the same experience, and anyone who wants to help improve it. Bug reports, feature ideas, and pull requests are welcome.

## Settings and writing

On a fresh install, Notepad opens a short overview of its features and where to find them. Choose **Start Writing** to open a blank note in the plain-text editor. Open or save `.txt` and Markdown files, keep notes in tabs, and use Find and Undo within each note. Optional editing tools start off on a fresh install.

Choose **Notepad → Settings…** or press **⌘,** to open Settings in a tab. The first time you open Settings after launching Notepad, **What’s New** shows highlights for your installed version. Switch sections from the Settings sidebar or use the category picker in a narrow window.

Use **Find a setting** to search across Settings sections. Change a setting directly in the results or click its section and group heading to jump to it. In Settings, **⌘F** focuses search, and Escape clears the query.

### Editing

| Setting | What it enables |
| --- | --- |
| **Markdown formatting** | Live Markdown, the Format menu’s text styles, and **Edit → Paste as Markdown**. |
| **Wrap long lines** | Fit long lines to the editor width. On by default for new installations. |
| **Check spelling as you type** | Show macOS spelling hints in new and reopened notes. Automatic correction stays off. |
| **Make pasted URLs clickable** | Turn a pasted standalone HTTP or HTTPS address into a link, independently of Markdown. |
| **Checkboxes** | Click to check or uncheck tasks, independently of Markdown. |
| **Move completed checkboxes to the bottom** | Keep unfinished tasks above completed tasks in the same list. Requires **Checkboxes**. |
| **Drag to reorder checklist items** | Drag the handle beside an item to move it and its nested items. Nearby rows slide aside. Requires **Checkboxes**. Undo restores the previous order. |

### Kanban board

Turn on **Kanban board** under **Settings → Editing → Organization**, then choose **View → Kanban Board**. The board opens in a tab with **To Do**, **Doing**, and **Done** columns. The columns stack in a narrow window.

Use **Add Card** to write a plain-text card in any column. Drag a card to reorder it or move it between columns. Click the card to edit it, or click its trash button to delete it after confirming. Cards and their order are saved locally and stay available when you turn the board off and back on.

### Tabs & Drafts

- **Show tabs in a sidebar** lists tabs on the left, with **New Tab** and optional **Search** buttons above them. Drag the sidebar’s right edge to resize it, or double-click the edge to reset its width. Notepad remembers your chosen width. Drag an empty part of the sidebar to move the window.
- **Automatically hide tabs** lets you move the pointer to the window edge to slide the tabs into view. Press **⌥⌘T** to keep them visible and give the editor its own space.
- The top tab bar shows a **+** button beside a single note. With several top tabs, move the pointer over the bar to reveal **+**. As space runs out, the tabs shrink. Use **All Tabs** to reach tabs that are out of view.
- **Drag to reorder tabs** is on by default and respects your saved preference. Drag a tab left or right in the top bar, or up or down in the sidebar. Nearby tabs slide aside, and Notepad saves the new order with your drafts.
- **Pinned tabs** keeps important notes in a compact group. Right-click a note tab and choose **Pin Tab**, or use the **Window** menu. Pins appear below the sidebar controls or at the left of the top tab bar. Turn off the option to return to your ordinary tab order.
- **Restore tabs and drafts on launch** is on by default and reopens your notes automatically. You can also choose **File → Restore Saved Tabs** whenever you need them.
- **Search across notes** adds a magnifying-glass button at the right end of the top bar or in the sidebar header. Click it or press **⌘F** to open the centered search panel. Results are grouped by note and highlight matches in titles and sentences. Click a result, or use the arrow keys and **Return** to jump to the match. Use **⇧⌘F** to find text in the current note while this option is on.

### Appearance

Choose **System**, **Light**, or **Dark** under **Theme**. The **Font** menu offers System, Monospaced, and installed font families. **Text size** applies to open and new notes. Notepad remembers both settings. Code stays monospaced.

In **Editor Transparency**, adjust **Background transparency** from opaque to 65%.

## Updates

Choose **Notepad → Check for Updates…** to look for a new version. Use **Automatically check for updates** under **Settings → Updates** to control checks at launch and while the app runs. When a background check finds a new version, click the download button in the title bar to see the update. The update dialog shows the release notes when available. After updating, open **Settings → What’s New** to see the installed version’s highlights and links to related settings.

If your copy predates the update menu, install the current disk image once.

## Install

Notepad runs on macOS 13 Ventura or later. The public disk image is signed with Developer ID and notarized by Apple. It includes one app for both Apple silicon and Intel Macs.

### Install from a disk image

1. Use the download link above, or open the [1.8.5 preview release](https://github.com/kudala-bharani/notepad-for-mac/releases/tag/v1.8.5-preview) and click **Notepad-1.8.5.dmg** under **Assets**.
2. Double-click the `.dmg` in Finder. Drag **Notepad** onto the **Applications** shortcut in the window.
3. Eject the disk image in Finder, then open **Notepad** from Applications. You can delete the downloaded disk image after that.

**Updating a previous installation?** Quit Notepad with **⌘Q** first. Drag the app from the disk image into the folder that contains your existing copy and choose **Replace**. The source installer uses your home Applications folder. To open it in Finder, press **⇧⌘G**, enter `~/Applications`, and press Return. Your drafts and Kanban cards are stored separately from the app. See [Drafts and files](#drafts-and-files) for how to reopen saved notes.

### Install from the source ZIP

1. On the repository’s main page, click the green **Code** button and choose **Download ZIP**.
2. In Finder, open **Downloads** and double-click the ZIP to extract it. If your browser already extracted it, open the folder. Keep the files together until installation finishes.
3. If Notepad is running, quit it with **⌘Q**. In the extracted folder, double-click **Install Notepad.command**.
4. A Terminal window opens and runs the installer. It builds Notepad on your Mac, installs it at `~/Applications/Notepad.app`, and launches it. After that you can open Notepad from Spotlight.

If Terminal asks for Apple’s Command Line Tools, run `xcode-select --install` in Terminal, finish Apple’s installation, then double-click **Install Notepad.command** again. The source installer builds and signs its copy locally. If Finder blocks the command file, dismiss the alert, open **System Settings → Privacy & Security**, and choose **Open Anyway** for **Install Notepad.command** under **Security**. [More installation details](INSTALL.txt)

## Writing and formatting

With **Markdown formatting** on, Notepad formats Markdown as you type. The **Format** menu also lets you apply paragraph and inline styles to existing text. The checkbox shortcut works when **Checkboxes** is on.

| Type or press | Result |
| --- | --- |
| `#` then Space at the start of a line | Heading 1. Use up to six hashes for other heading levels. |
| A new heading marker at the start of an existing heading | Changes that line’s heading level. |
| Return at the end of a heading | Starts regular text on the next line. |
| Return at the start of a heading with text | Inserts a regular line above it and preserves the heading below. |
| `**bold**` | Bold text. You can also type two stars, put the caret between them, and start writing. |
| `_italic_` or `__italic__` | Italic text while typing. You can also write between two prewritten underscores. |
| `~~text~~` | Strikethrough. |
| `>` then Space at the start of a line | Quote. |
| `-` then Space, or `1.` then Space | Bulleted or numbered list. |
| Tab at the start of a list item | Indents the item into a sublist. Shift-Tab moves it back a level. |
| `[]` or `[ ]` at the start of a line | Checkbox. Click it or use **Format → Toggle Checkbox** to change its state. |
| `[text](https://example.com)` | Link. |
| A word between single backticks | Inline code. |
| Three backticks on a line, then Return | Code block. Type three backticks on their own line and press Return to finish. |

Return continues an enabled list at its current level. On an empty nested item, Return moves back a level. On an empty top-level item, Return ends the list. With completed-item sorting on, changing a checkbox's state may move it within its uninterrupted task list, keeping any nested children with it.

When writing between prewritten emphasis markers, press Right Arrow or Escape to finish that typing style. Live typing accepts `__italic__` as a convenience. Opening a Markdown file follows the usual convention that double underscores mean bold.

**Edit → Paste as Markdown** formats supported Markdown from your clipboard. With **Make pasted URLs clickable** enabled, pasting a web address on its own creates a link. Links are kept with saved drafts.

Open a `.md` or `.markdown` file with formatting off to edit its source text. Save as `.md` to keep supported Markdown formatting, or save as `.txt` to write the visible text.

## Keyboard shortcuts

Open **Notepad → Settings → Shortcuts** to look up commands and change their key combinations. You can restore a shortcut individually or reset all shortcuts.

| Default shortcut | Action |
| --- | --- |
| ⌘, | Open Settings |
| ⌘T | New tab |
| ⌃Tab / ⌃⇧Tab | Select next or previous tab |
| ⌘W | Close tab |
| ⇧⌘T | Reopen a recently closed tab |
| ⌘O | Open a file |
| ⌘S | Save the current tab as a file |
| ⇧⌘S | Save As |
| ⌘F | Search across open notes when **Search across notes** is enabled, or find in the current note when it is off |
| ⇧⌘F | Find in the current note when **Search across notes** is enabled |
| ⌘G / ⇧⌘G | Find next or previous match |
| ⌘Z / ⇧⌘Z | Undo / redo |
| ⌘B / ⌘I | Apply bold or italic to selected text with Markdown enabled |
| ⌥⇧⌘V | Paste as Markdown with Markdown enabled |
| ⌘+ or ⌘= / ⌘− / ⌘0 | Increase / decrease / reset text size |

## Drafts and files

Notepad saves open tabs and their formatting in `~/Library/Application Support/com.kudala.notepad/session.json`. It keeps Kanban cards separately in `kanban.json` in the same folder. Updating the app preserves this data.

Notepad saves drafts even when automatic tab restore is off. Use **File → Restore Saved Tabs** to bring back drafts from a previous launch, or **⇧⌘T** to reopen a recently closed note. To save a standalone file, press **⌘S**. When you edit an existing file, Notepad keeps those changes in its draft until you save them to the file.

You can remove the downloaded ZIP and source folder after installation. Move any notes you saved inside that folder before deleting it.

## Build and contribute

Notepad uses Objective-C with AppKit and Foundation for its editor and SwiftUI for parts of the tab bar and sidebar. Building from source requires Apple’s Command Line Tools or Xcode with Swift and the macOS 13.3 SDK or later.

To build without installing, run this from the repository folder on your Mac.

```bash
./scripts/build.sh
```

Run the native checks with this command.

```bash
./scripts/test.sh
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for setup, project structure, and what to include in a bug report or pull request. Small fixes, editing improvements, and accessibility work are welcome. For larger features, open an issue first so we can discuss how they fit the simple scratchpad workflow.

This is an early community release. Native editing behavior and draft recovery are the most important areas to test across macOS versions.

## License

[MIT](LICENSE). Created by Kudala Bharani Kumar Reddy. The tab bar and sidebar include [MIT-licensed components from Search](Resources/Search-LICENSE.txt).
