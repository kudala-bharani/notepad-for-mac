# Using Notepad for Mac

[Install Notepad](../README.md#install) · [Settings](#settings-and-writing) · [Updates](#updates) · [Formatting](#writing-and-formatting) · [Shortcuts](#keyboard-shortcuts) · [Drafts](#drafts-and-files)

## Settings and writing

On a fresh install, Notepad opens a short overview of its features and where to find them. Choose **Start Writing** to open a blank note in the plain-text editor. Open or save `.txt` and Markdown files, keep notes in tabs, and use Find and Undo within each note. Markdown, checkboxes, and Kanban are off by default.

Choose **Notepad → Settings…** or press **⌘,** to open Settings in a tab. The first time you open Settings after launching Notepad, **What’s New** shows highlights for your installed version. Switch sections from the Settings sidebar or use the category picker in a narrow window.

Use **Find a setting** to search across Settings sections. Change a setting directly in the results or click its section and group heading to jump to it. In Settings, **⌘F** focuses search, and Escape clears the query.

### Editing

| Setting | What it enables |
| --- | --- |
| **Markdown formatting** | Live Markdown, the Format menu’s text styles, **Edit → Copy as Markdown**, and **Edit → Paste as Markdown**. |
| **Wrap long lines** | Fit long lines to the editor width. On by default for new installations. |
| **Show line numbers** | Number each line beside the editor. A wrapped line keeps one number, and copied text and saved files never include them. |
| **Check spelling as you type** | Show macOS spelling hints in new and reopened notes. Automatic correction stays off. |
| **Make pasted URLs clickable** | Turn a pasted standalone HTTP or HTTPS address into a link, independently of Markdown. |
| **Show word and character count** | Show the length of the current note at the bottom of the editor. Select text to count only the selection. |
| **Insert date and time** | Add **Edit → Insert Date and Time**, which types the current date and time at the caret or over the selection. It follows the formats in **System Settings → General → Language & Region**. You can give it a shortcut under **Notepad → Settings → Shortcuts**. |
| **Checkboxes** | Click to check or uncheck tasks, independently of Markdown. |
| **Move completed checkboxes to the bottom** | Keep unfinished tasks above completed tasks in the same list. Requires **Checkboxes**. |
| **Drag to reorder checklist items** | Drag the handle beside an item to move it and its nested items. Nearby rows slide aside. Requires **Checkboxes**. Undo restores the previous order. |

### Kanban board

Turn on **Kanban board** under **Settings → Editing → Organization**, then choose **View → Kanban Board**. The board opens in a tab with **To Do**, **Doing**, and **Done** columns, each showing how many cards it holds. The columns stack in a narrow window.

Use **Add Card** to write a plain-text card in any column. Drag a card to reorder it or move it between columns. Click the card to edit it, or click its trash button to delete it after confirming. Cards and their order are saved locally and stay available when you turn the board off and back on.

### Tabs & Drafts

- **Show tabs in a sidebar** lists tabs on the left, with **New Tab** and optional **Search** buttons above them. Drag the sidebar’s right edge to resize it, or double-click the edge to reset its width. Notepad remembers your chosen width. Drag an empty part of the sidebar to move the window.
- **Automatically hide tabs** lets you move the pointer to the window edge to slide the tabs into view. Press **⌥⌘T** to keep them visible and give the editor its own space.
- **Always on top** keeps the Notepad window above other apps’ windows, so you can read or take notes while you work in them. It doesn’t apply in full screen. You can also switch it with **Window → Always on Top**.
- The top tab bar shows a **+** button beside a single note. With several top tabs, move the pointer over the bar to reveal **+**. As space runs out, the tabs shrink. Use **All Tabs** to reach tabs that are out of view. When open files share a name, the menu adds the folder that tells them apart.
- **Drag to reorder tabs** is on by default and respects your saved preference. Drag a tab left or right in the top bar, or up or down in the sidebar. Nearby tabs slide aside, and Notepad saves the new order with your drafts. To move the current tab from the keyboard, use **Window → Move Tab Earlier** or **Move Tab Later**, even with this option off. You can give them shortcuts under **Notepad → Settings → Shortcuts**.
- **Pinned tabs** keeps important notes in a compact group. Right-click a note tab and choose **Pin Tab**, or use the **Window** menu. Pins appear below the sidebar controls or at the left of the top tab bar. Turn off the option to return to your ordinary tab order.
- **Duplicate tabs** adds **Duplicate Tab** to the menu you get by right-clicking a note tab. It opens a copy with the same text, formatting, and checkboxes, including edits you haven’t saved. The copy is a separate, unpinned draft, so saving it asks for a new file and leaves the original alone.
- **Rename tabs** adds **Rename Tab…** to the menu you get by right-clicking an unsaved draft’s tab. The title appears in the tabs, **All Tabs**, and note search, and your text stays as it is. Clear it to go back to the first line. Once you save the draft, its tab shows the filename. Turning off the option shows the usual titles and keeps yours for when you turn it back on.
- **Restore tabs and drafts on launch** is on by default and reopens your notes automatically. You can also choose **File → Restore Saved Tabs** whenever you need them.
- **Suggest filenames for new drafts** fills in the first line of a draft as its filename the first time you save it. You can change the name before saving. Files that are already saved keep their names.
- **Export all open notes** adds **File → Export All Open Notes…**, which saves a copy of every open note in a folder you choose, including pinned notes and edits you haven’t saved. Formatted notes are saved as Markdown and the rest keep their format. If a name is taken, Notepad adds a number instead of replacing the file. Your tabs, drafts, and original files stay as they are.
- **Search across notes** adds a magnifying-glass button at the right end of the top bar or in the sidebar header. Click it or press **⌘F** to open the centered search panel. Results are grouped by note and highlight matches in titles and sentences. Click a result, or use the arrow keys and **Return** to jump to the match. Use **⇧⌘F** to find text in the current note while this option is on.

### Appearance

Choose **System**, **Light**, or **Dark** under **Theme**. The **Font** menu offers System, Monospaced, and installed font families. **Text size** applies to open and new notes. Notepad remembers both settings. Code stays monospaced.

In **Editor Transparency**, adjust **Background transparency** from opaque to 65%.

## Updates

Choose **Notepad → Check for Updates…** to look for a new version. Use **Automatically check for updates** under **Settings → Updates** to control checks at launch and while the app runs. When a background check finds a new version, click the download button in the title bar to see the update. The update dialog shows the release notes when available. After updating, open **Settings → What’s New** to see the installed version’s highlights and links to related settings.

If your copy predates the update menu, quit with **⌘Q** and [download the current disk image](../README.md#install). Drag the new copy into the folder that contains your existing app and choose **Replace**. The source installer uses `~/Applications`. To open that folder in Finder, press **⇧⌘G**, enter `~/Applications`, and press Return. Your [drafts and Kanban cards](#drafts-and-files) are stored separately from the app.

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
| `~~text~~` | Strikethrough. To add or remove it on existing text, select the text and choose **Format → Strikethrough**. |
| `>` then Space at the start of a line | Quote. |
| `-` then Space | Bulleted list. |
| `1.` or `1)` then Space at the start of a line | Numbered list. |
| Tab at the start of a list item | Indents the item into a sublist. Shift-Tab moves it back a level. |
| `[]` or `[ ]` at the start of a line | Checkbox. Click it or use **Format → Toggle Checkbox** to change its state. |
| `[text](https://example.com)` | Link. |
| A word between single backticks | Inline code. |
| Three backticks on a line, then Return | Code block. Type three backticks on their own line and press Return to finish. |

Return continues an enabled list at its current level. On an empty nested item, Return moves back a level. On an empty top-level item, Return ends the list. With completed-item sorting on, changing a checkbox's state may move it within its uninterrupted task list, keeping any nested children with it.

When writing between prewritten emphasis markers, press Right Arrow or Escape to finish that typing style. Live typing accepts `__italic__` as a convenience. Opening a Markdown file follows the usual convention that double underscores mean bold.

**Edit → Copy as Markdown** puts the selected text on the clipboard as Markdown source, ready to paste into an issue or a README. Part of a line is copied without its heading or list marker. Ordinary **⌘C** still copies the visible text.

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

If the file is already open, **⇧⌘T** recovers any unsaved edits from the closed tab as a separate untitled draft. If the closed tab had no edits, Notepad selects the existing tab.

To find the current note’s file, choose **File → Reveal in Finder**. This doesn’t save the note, so any unsaved edits stay in its draft. The command is unavailable for untitled drafts and for files that have been moved or deleted. You can assign it a shortcut in **Notepad → Settings → Shortcuts**.

## Install from the source ZIP

1. On the repository’s main page, click the green **Code** button and choose **Download ZIP**.
2. In Finder, open **Downloads** and double-click the ZIP to extract it. If your browser already extracted it, open the folder. Keep the files together until installation finishes.
3. If Notepad is running, quit it with **⌘Q**. In the extracted folder, double-click **Install Notepad.command**.
4. A Terminal window opens and runs the installer. It builds Notepad on your Mac, installs it at `~/Applications/Notepad.app`, and launches it. After that you can open Notepad from Spotlight.

If Terminal asks for Apple’s Command Line Tools, run `xcode-select --install` in Terminal, finish Apple’s installation, then double-click **Install Notepad.command** again. The source installer builds and signs its copy locally. If Finder blocks the command file, dismiss the alert, open **System Settings → Privacy & Security**, and choose **Open Anyway** for **Install Notepad.command** under **Security**. [More installation details](../INSTALL.txt)

You can remove the downloaded ZIP and source folder after installation. Move any notes you saved inside that folder before deleting it.
