# Contributing to Notepad for Mac

Thanks for helping improve the app. Bug reports, small fixes, documentation, and feature ideas are welcome. The aim is to keep quick notes easy to write and easy to return to.

## Find something to work on

Start with [good first issues](https://github.com/kudala-bharani/notepad-for-mac/issues?q=is%3Aissue%20is%3Aopen%20label%3A%22good%20first%20issue%22) or browse [open issues](https://github.com/kudala-bharani/notepad-for-mac/issues) and read the discussion before starting. Check whether the issue is assigned or already has a pull request. If it is available, leave a short comment with what you plan to work on so contributors can coordinate.

For a new feature or a larger change, [open an issue](https://github.com/kudala-bharani/notepad-for-mac/issues/new?template=feature_request.yml) with an example of the problem and discuss the approach before building it. Small bug fixes and documentation corrections are welcome as focused pull requests.

## Set up

You need a Mac running macOS 13 Ventura or later, Git, and Apple’s Command Line Tools or Xcode with Swift and the macOS 13.3 SDK or later. Install the Command Line Tools with `xcode-select --install` if needed.

[Fork Notepad](https://github.com/kudala-bharani/notepad-for-mac/fork), then replace `YOUR-USERNAME` with your GitHub username in the first command.

```bash
git clone https://github.com/YOUR-USERNAME/notepad-for-mac.git
cd notepad-for-mac
git remote add upstream https://github.com/kudala-bharani/notepad-for-mac.git
git switch -c fix/short-description
./scripts/dev.sh
```

Already have a checkout? Run `./scripts/dev.sh` from its root. The first build downloads and verifies the pinned Sparkle framework in `build/dependencies/`. The script signs the app locally and opens `build/Notepad Dev.app`. You don’t need an Apple developer account or signing certificate.

### Try your first change

1. Open **First draft** and edit the sample text. Switch to **Weekend plans** and back.
2. Quit **Notepad Dev** with **⌘Q**. Run `./scripts/dev.sh` again. Your edit should be there.
3. Make a change in the [source files](#project-structure). Quit the developer app and rerun the command to load your change.

Notepad Dev uses its own preferences and stores `session.json` and `kanban.json` in `~/Library/Application Support/com.kudala.notepad.dev/`. Development checkouts on the same Mac share this profile. It skips the welcome screen and public update checks. Files you explicitly open and save still write to their original locations, so use sample files.

| Command | Purpose |
| --- | --- |
| `./scripts/dev.sh` | Build and launch Notepad Dev. |
| `./scripts/build.sh --dev` | Build the developer app without launching it. |
| `./scripts/test.sh` | Run the native regression suite. |
| `./scripts/build.sh` | Build the standard app. Launching it uses your regular Notepad drafts and settings. |

**Install Notepad.command** installs the standard app in `~/Applications`. You can skip it for development.

## Report a bug

Use the [bug report form](https://github.com/kudala-bharani/notepad-for-mac/issues/new?template=bug_report.yml) and include these details.

- Your macOS version, Mac architecture, and Notepad version.
- The steps that reproduce the problem, including the exact keystrokes for editing bugs.
- What you expected and what happened.
- A small sample of text that reproduces it, and a screenshot or recording if that helps.

Use sample text when reporting a problem with drafts. The session file contains your note text, so include only the relevant example you want to share.

## Keep optional features in Settings

Keep the editor simple for someone writing a first note. Put new optional features under **Notepad → Settings…** and leave them off by default. Keep core editing and standard commands available, and apply bug fixes and accessibility improvements directly.

Use a setting label that describes the behavior. If one option depends on another, make that relationship clear in Settings and keep the dependent behavior inactive while its prerequisite is off. Apply each setting consistently to the relevant menus, shortcuts, and editor behavior. Preserve existing note contents and saved data when a feature is turned off.

Document where to find the setting and what changes when it is enabled.

## Project structure

| Path | Purpose |
| --- | --- |
| `Sources/main.m` | App lifecycle, window, tabs, menus, and file operations |
| `Sources/NotepadSettings.*`, `Sources/NotepadShortcuts.*` | Settings, preference defaults, and keyboard shortcuts |
| `Sources/TabStrip.*`, `Sources/Search*.swift` | Tab layout, SwiftUI tab bar, and sidebar |
| `Sources/NoteSearch*` | Finding, grouping, and displaying note matches |
| `Sources/KanbanBoard.*`, `Sources/KanbanView.*` | Board storage, card editing, and drag and drop |
| `Sources/LiveEditor.*` | Native editor, typing shortcuts, formatting, list layout, and undo integration |
| `Sources/LineNumberView.*` | Line numbers beside the editor |
| `Sources/LiveFormatting.*` | Semantic formatting attributes and draft snapshots |
| `Sources/LiveMarkdown.*` | Supported Markdown import, export, and inline matching |
| `Sources/TaskListEditing.*` | Checkbox list toggling, sorting, and selection mapping |
| `Sources/TextCount.*` | Word and character counts |
| `Sources/EditorTypography.*` | Font choices, style variants, and text-size limits |
| `Sources/SuggestedFilename.*` | Filename suggestions for new drafts |
| `Sources/NoteExport.*` | Copying open notes to a folder |
| `Sources/SessionStore.*` | Tab models, saved drafts, and session persistence |
| `Tests/NotepadTests.m` | Native regression tests |
| `Resources/` | App metadata, icons, and release notes |
| `scripts/` | Build, test, and disk-image packaging commands |

## Test a change

Run the native checks from the repository folder.

```bash
./scripts/test.sh
```

For editor changes, also try the behavior in the app. Check typing, caret placement, selection, undo and redo, tab switching, and quitting and reopening. If a change affects Markdown, check both typing it and opening or saving an `.md` file.

For a setting, check the fresh-install default and both switch positions. Verify that changes apply to open notes and persist across a relaunch. If the setting depends on another feature, test it with the prerequisite off as well. For changes that affect saved notes, reopen a draft from an earlier version and check that switching the feature off and back on preserves its contents.

For changes to session storage, test an older sample session as well as newly created drafts in Notepad Dev. Keep your personal session file out of test fixtures and pull requests.

Use a focused regression test when fixing a reproducible bug. Keep source changes readable and limit unrelated formatting changes so a reviewer can follow the fix.

## Send a pull request

After committing your changes, push the branch to your fork.

```bash
git push -u origin HEAD
```

[Open a pull request](https://github.com/kudala-bharani/notepad-for-mac/compare) from your branch into `kudala-bharani/notepad-for-mac:main`. Describe the resulting behavior, link the related issue, and list the checks you ran and their results. For settings changes, include the default and menu location. For visible changes, a screenshot or recording with sample text can help reviewers. Mention any checks you could not run.

Contributions are made under the project’s [MIT license](LICENSE).

Maintainers can find disk image packaging, signing, notarization, and in-app update steps in the [release guide](docs/releases.md).
