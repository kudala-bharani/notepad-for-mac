<p align="center">
  <img src="Resources/Notepad.png" width="84" alt="">
</p>

<h1 align="center">Notepad for Mac</h1>

<p align="center">
  A lightweight, open-source Windows Notepad alternative for macOS.<br>
  Open a tab, jot something down, and quit. Your drafts come back when you do.
</p>

<p align="center">
  <a href="https://github.com/kudala-bharani/notepad-for-mac/releases/download/v1.8.8-preview/Notepad-1.8.8.dmg"><strong>Download for Mac</strong></a>
  · <a href="https://kudala-bharani.github.io/notepad/">Website</a>
  · <a href="docs/guide.md">User guide</a>
  · <a href="#make-your-first-contribution">Contribute</a>
</p>

<p align="center">
  <a href="https://github.com/kudala-bharani/notepad-for-mac/actions/workflows/macos.yml"><img src="https://github.com/kudala-bharani/notepad-for-mac/actions/workflows/macos.yml/badge.svg?branch=main" alt="macOS build and tests"></a>
  <a href="#install"><img src="https://img.shields.io/badge/macOS-13%2B-343434" alt="macOS 13 or later"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-343434" alt="MIT license"></a>
</p>

<p align="center">
  <img src="docs/notepad-dark.png" width="760" alt="Notepad in dark mode with four tabs open and a note about accidentally opening 47 tabs.">
</p>

I missed Windows Notepad when I switched to a Mac. I wanted somewhere to put a thought without having to name a file or decide where to save it. So I built Notepad.

Start with plain text. When you want more, press **⌘,** and choose what to turn on.

- **Organize notes** with a [sidebar, pinned tabs, and search across notes](docs/guide.md#tabs--drafts).
- **Write and plan** with [live Markdown](docs/guide.md#writing-and-formatting), [checklists](docs/guide.md#editing), or a [Kanban board](docs/guide.md#kanban-board).
- **Make it yours** with [fonts, themes, transparency](docs/guide.md#appearance), and [custom keyboard shortcuts](docs/guide.md#keyboard-shortcuts).

## Install

[Download the 1.8.8 preview](https://github.com/kudala-bharani/notepad-for-mac/releases/tag/v1.8.8-preview) for macOS 13 Ventura or later. The same signed and notarized disk image works on Apple silicon and Intel Macs.

Open the `.dmg` and drag **Notepad** into **Applications**. For future versions, choose **Notepad → Check for Updates…**.

[Installation help](INSTALL.txt) · [Install from the source ZIP](docs/guide.md#install-from-the-source-zip) · [Update an existing copy](docs/guide.md#updates)

## Make your first contribution

Try this in the [downloaded app](#install). Write two sample notes in separate tabs, quit with **⌘Q**, and reopen Notepad. With the default settings, both drafts should return. If one is missing, [report what happened](https://github.com/kudala-bharani/notepad-for-mac/issues/new?template=bug_report.yml) with your macOS version and steps. Keep personal notes out of screenshots.

Want to work on the code? Look for a [good first issue](https://github.com/kudala-bharani/notepad-for-mac/issues?q=is%3Aissue%20is%3Aopen%20label%3A%22good%20first%20issue%22) or [browse all open issues](https://github.com/kudala-bharani/notepad-for-mac/issues). If nothing fits, a documentation fix or a [feature proposal](https://github.com/kudala-bharani/notepad-for-mac/issues/new?template=feature_request.yml) is welcome too.

### Build and contribute

From a checkout on your Mac, run one command to build and open **Notepad Dev** with sample notes.

```bash
./scripts/dev.sh
```

The developer app keeps separate drafts, Kanban cards, and settings. It runs from the checkout without a paid Apple developer account. Use sample files when testing Save.

[Set up your fork](CONTRIBUTING.md#set-up) · [Find the relevant source files](CONTRIBUTING.md#project-structure) · [Run the tests](CONTRIBUTING.md#test-a-change) · [Send a pull request](CONTRIBUTING.md#send-a-pull-request)

## Drafts and files

Press **⌘S** to save a standalone file. Notepad keeps open tabs locally in `~/Library/Application Support/com.kudala.notepad/session.json` and the board in `kanban.json`. [Learn how to restore drafts and closed tabs](docs/guide.md#drafts-and-files).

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

OpenAI’s coding assistant helped build [Notepad Dev](https://github.com/kudala-bharani/notepad-for-mac/pull/145) and write regression tests for draft storage.

[All contributors](https://github.com/kudala-bharani/notepad-for-mac/graphs/contributors)

## License

[MIT](LICENSE). Created by Kudala Bharani Kumar Reddy. The tab bar and sidebar include [MIT-licensed components from Search](Resources/Search-LICENSE.txt).
