<p align="center">
  <img src="Resources/Notepad.png" width="84" alt="">
</p>

<h1 align="center">Notepad for Mac</h1>

<p align="center">
  A native plain-text editor for macOS. Open a tab, jot something down, and quit.<br>
  Your drafts come back when you do, even if you never named a file.
</p>

<p align="center">
  <a href="https://github.com/kudala-bharani/notepad-for-mac/releases/download/v1.8.10-preview/Notepad-1.8.10.dmg"><strong>Download for Mac</strong></a>
  · <a href="https://kudala-bharani.github.io/notepad/">Website</a>
  · <a href="docs/guide.md">User guide</a>
  · <a href="#build-and-contribute">Build from source</a>
</p>

![Adding a launch checklist to the Lunar Office tab, quitting Notepad and reopening the restored draft](docs/preview.webp)

[View the dark mode screenshot](docs/notepad-dark.png) · [Keyboard shortcuts](docs/guide.md#keyboard-shortcuts) · [How I built Notepad](https://bharani-kudala.me/projects/notepad-for-mac/)

I missed Windows Notepad when I switched to a Mac. I wanted somewhere to put a thought without having to name a file or decide where to save it. So I built Notepad.

## Install

[Download the 1.8.10 preview](https://github.com/kudala-bharani/notepad-for-mac/releases/tag/v1.8.10-preview) for **macOS 13 Ventura or later**. The signed and notarized disk image works on Apple silicon and Intel Macs.

Open the `.dmg` and drag **Notepad** into **Applications**. For future versions, choose **Notepad → Check for Updates…**.

[Installation help](INSTALL.txt) · [Install from the source ZIP](docs/guide.md#install-from-the-source-zip) · [Update an existing copy](docs/guide.md#updates)

## Try it with two drafts

1. On first launch, choose **Start Writing** and type `Weekend plans`.
2. Press **⌘T**, type `Find a quiet café`, then quit with **⌘Q**. Leave both tabs unsaved.
3. Reopen Notepad. With the default settings, both notes return with the café note selected. Close it with **⌘W** and bring it back with **⇧⌘T**.

Press **⌘,** to turn on [live Markdown](docs/guide.md#writing-and-formatting), [checklists](docs/guide.md#editing), or a [Kanban board](docs/guide.md#kanban-board). You can also [pin tabs, move them to a sidebar, and search across notes](docs/guide.md#tabs--drafts), or [change the font and theme](docs/guide.md#appearance).

## Drafts and files

**⌘S** writes a standalone file. Choose `.txt` for the visible text or `.md` to keep supported Markdown formatting. Edits to an existing file stay in your draft until you save.

Notepad stores your drafts in `~/Library/Application Support/com.kudala.notepad/session.json` and your Kanban board in `kanban.json` in the same folder. Even with automatic restore off, Notepad saves drafts. Choose **File → Restore Saved Tabs** to [bring them back](docs/guide.md#drafts-and-files).

### How draft recovery works

```mermaid
flowchart LR
    tabs["SwiftUI tabs and sidebar"] --> app["App controller"]
    editor["AppKit text editor"] --> app
    app --> session["Notes and tab order"]
    session -->|Autosave| archive["session.json"]
    archive -->|Restore| session
    app -->|Save| file["Text or Markdown file"]
```

The [Objective-C app controller](Sources/main.m) starts a 350 ms timer on the first edit. Further keystrokes share that timer, so continuous typing still triggers a save. The [session store](Sources/SessionStore.m) writes the whole session atomically, keeping the text, formatting, selection, and tab order together. A larger set of open notes means more data to write each time.

A file can change in another editor while its tab is open. Before saving edits back to that file, Notepad checks it against the last snapshot. If the versions differ, you can save a copy, cancel, or replace the file.

## Make your first contribution

If the [two-draft check](#try-it-with-two-drafts) fails, [report what happened](https://github.com/kudala-bharani/notepad-for-mac/issues/new?template=bug_report.yml) with your macOS version and steps. Use sample text in screenshots and keep your session file private.

[Good first issues](https://github.com/kudala-bharani/notepad-for-mac/issues?q=is%3Aissue%20is%3Aopen%20label%3A%22good%20first%20issue%22) · [All open issues](https://github.com/kudala-bharani/notepad-for-mac/issues) · [Suggest a feature](https://github.com/kudala-bharani/notepad-for-mac/issues/new?template=feature_request.yml)

### Build and contribute

Use a Mac with Git and Apple’s Command Line Tools or Xcode, including Swift and the macOS 13.3 SDK or later. From the repository root, run the [native tests](Tests/NotepadTests.m) and open **Notepad Dev**.

```bash
./scripts/test.sh
./scripts/dev.sh
```

The first app build downloads and verifies Sparkle, then signs the app locally. You can run it without an Apple developer account. Notepad Dev starts with sample notes and keeps its own drafts, board, and settings. Use sample files when testing Save because it writes to the files you open.

[Set up your fork](CONTRIBUTING.md#set-up) · [Find source files](CONTRIBUTING.md#project-structure) · [Test a change](CONTRIBUTING.md#test-a-change) · [Send a pull request](CONTRIBUTING.md#send-a-pull-request) · [macOS build results](https://github.com/kudala-bharani/notepad-for-mac/actions/workflows/macos.yml)

## Contributors

Thanks to the people who helped improve Notepad.

<a href="https://github.com/2deva"><img src="https://github.com/2deva.png?size=80" alt="@2deva" width="40"></a>
<a href="https://github.com/Haasini-kudala"><img src="https://github.com/Haasini-kudala.png?size=80" alt="@Haasini-kudala" width="40"></a>
<a href="https://github.com/hnln9063"><img src="https://github.com/hnln9063.png?size=80" alt="@hnln9063" width="40"></a>
<a href="https://github.com/iaghp"><img src="https://github.com/iaghp.png?size=80" alt="@iaghp" width="40"></a>

- [@2deva](https://github.com/2deva) added [spell check](https://github.com/kudala-bharani/notepad-for-mac/pull/20) and improved the [checkbox cursor](https://github.com/kudala-bharani/notepad-for-mac/pull/19).
- [@Haasini-kudala](https://github.com/Haasini-kudala) improved [tab clicks](https://github.com/kudala-bharani/notepad-for-mac/pull/66) and [checklist ordering](https://github.com/kudala-bharani/notepad-for-mac/pull/21).
- H N Lakshmi Narasimha ([@hnln9063](https://github.com/hnln9063)) fixed [Save As conflicts](https://github.com/kudala-bharani/notepad-for-mac/pull/165) and the [`1)` list shortcut](https://github.com/kudala-bharani/notepad-for-mac/pull/166), and reported issues with draft recovery, list numbering, and task markers.
- ILIA ([@iaghp](https://github.com/iaghp)) added [Reveal in Finder](https://github.com/kudala-bharani/notepad-for-mac/pull/175), [folder names for matching filenames in All Tabs](https://github.com/kudala-bharani/notepad-for-mac/pull/176), and an optional [word and character count](https://github.com/kudala-bharani/notepad-for-mac/pull/177).
  In 1.8.8, ILIA also contributed [filename suggestions](https://github.com/kudala-bharani/notepad-for-mac/pull/180), [tab duplication](https://github.com/kudala-bharani/notepad-for-mac/pull/181), [exporting all open notes](https://github.com/kudala-bharani/notepad-for-mac/pull/182), [line numbers](https://github.com/kudala-bharani/notepad-for-mac/pull/183), and [VoiceOver support and keyboard reordering for tabs](https://github.com/kudala-bharani/notepad-for-mac/pull/184).
  In 1.8.9, ILIA restored [tab actions in VoiceOver](https://github.com/kudala-bharani/notepad-for-mac/pull/187) and reported the incorrect message after closing a tab.
  In 1.8.10, ILIA contributed all seven changes, including [Always on Top](https://github.com/kudala-bharani/notepad-for-mac/pull/199), [custom draft titles](https://github.com/kudala-bharani/notepad-for-mac/pull/195), [Copy as Markdown](https://github.com/kudala-bharani/notepad-for-mac/pull/193), [Strikethrough in the Format menu](https://github.com/kudala-bharani/notepad-for-mac/pull/196), [Insert Date and Time](https://github.com/kudala-bharani/notepad-for-mac/pull/194), [Kanban card counts](https://github.com/kudala-bharani/notepad-for-mac/pull/197), and [confirmation before resetting all shortcuts](https://github.com/kudala-bharani/notepad-for-mac/pull/198).

OpenAI’s coding assistant helped build [Notepad Dev](https://github.com/kudala-bharani/notepad-for-mac/pull/145) and write regression tests for draft storage.

[All contributors](https://github.com/kudala-bharani/notepad-for-mac/graphs/contributors)

## License

[MIT](LICENSE). Created by Kudala Bharani Kumar Reddy. The tab bar and sidebar include [MIT-licensed components from Search](Resources/Search-LICENSE.txt).
