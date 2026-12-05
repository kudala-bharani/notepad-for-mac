# Contributing to Notepad for Mac

Thanks for helping improve the app. Bug reports, small fixes, documentation, and feature ideas are welcome. The aim is to keep quick notes easy to write and easy to return to.

## Find something to work on

Browse [open issues](https://github.com/kudala-bharani/notepad-for-mac/issues) and read the discussion before starting. Check whether the issue is assigned or already has a pull request. If it is available, leave a short comment with what you plan to work on so contributors can coordinate.

For a new feature or a larger change, open an issue with an example of the problem and discuss the approach before building it. Small bug fixes and documentation corrections are welcome as focused pull requests.

## Set up

You need a Mac running macOS 13 Ventura or later, Git, and Apple’s Command Line Tools or Xcode with Swift and the macOS 13.3 SDK or later. Install the Command Line Tools with `xcode-select --install` if needed.

Clone the repository, create a branch, and build from the repository folder.

```bash
git clone https://github.com/kudala-bharani/notepad-for-mac.git
cd notepad-for-mac
git switch -c fix/short-description
./scripts/build.sh
```

The app builds with Apple’s AppKit and Foundation frameworks. The first build downloads and verifies the pinned Sparkle framework. The build script creates a local app bundle, and **Install Notepad.command** installs a copy in `~/Applications`.

## Report a bug

Use the bug-report issue template and include these details.

- Your macOS version, Mac architecture, and Notepad version.
- The steps that reproduce the problem, including the exact keystrokes for editing bugs.
- What you expected and what happened.
- A small sample of text that reproduces it, and a screenshot or recording if that helps.

Use sample text when reporting a problem with drafts. The session file contains your note text, so include only the relevant example you want to share.

## Keep optional features in Settings

A fresh install should open as a plain-text notepad. Put new optional features under **Notepad → Settings…** and leave them off by default. Keep core editing and standard commands available, and apply bug fixes and accessibility improvements directly.

Use a setting label that describes the behavior. If one option depends on another, make that relationship clear in Settings and keep the dependent behavior inactive while its prerequisite is off. Apply each setting consistently to the relevant menus, shortcuts, and editor behavior. Preserve existing note contents and saved data when a feature is turned off.

Document where to find the setting and what changes when it is enabled.

## Project structure

| Path | Purpose |
| --- | --- |
| `Sources/main.m` | App lifecycle, window, tabs, menus, and file operations |
| `Sources/NotepadSettings.*` | Settings tab, categories, and preference defaults |
| `Sources/LiveEditor.*` | Native editor, typing shortcuts, formatting, list layout, and undo integration |
| `Sources/LiveFormatting.*` | Semantic formatting attributes and draft snapshots |
| `Sources/LiveMarkdown.*` | Supported Markdown import, export, and inline matching |
| `Sources/TaskListEditing.*` | Checkbox list toggling, sorting, and selection mapping |
| `Sources/EditorTypography.*` | Font choices, style variants, and text-size limits |
| `Sources/SessionStore.*` | Tab models, saved drafts, and session persistence |
| `Resources/` | App metadata and icon |
| `scripts/` | Build, test, and disk-image packaging commands |

## Test a change

Run the native checks from the repository folder.

```bash
./scripts/test.sh
```

For editor changes, also try the behavior in the app. Check typing, caret placement, selection, undo and redo, tab switching, and quitting and reopening. If a change affects Markdown, check both typing it and opening or saving an `.md` file.

For a setting, check the fresh-install default and both switch positions. Verify that changes apply to open notes and persist across a relaunch. If the setting depends on another feature, test it with the prerequisite off as well. For changes that affect saved notes, reopen a draft from an earlier version and check that switching the feature off and back on preserves its contents.

Drafts live at `~/Library/Application Support/com.kudala.notepad/session.json`. Keep a copy of any important drafts before testing changes to session storage. Check older session data as well as newly created notes when changing the saved format.

Use a focused regression test when fixing a reproducible bug. Keep source changes readable and limit unrelated formatting changes so a reviewer can follow the fix.

## Package a disk image

To build a universal preview for Apple silicon and Intel Macs, run the following from the repository folder.

```bash
./scripts/package-dmg.sh
```

The script writes `build/Notepad-<version>-preview.dmg`, using the version in `Resources/Info.plist`. Open it in Finder to check the drag-to-Applications install. The GitHub Actions build also produces a preview for review.

Packaging uses Python 3 with pip to fetch the pinned layout tools into a temporary directory. Edit `Resources/InstallerBackground.png` for the installer artwork and `scripts/installer-layout.py` for the Finder window and icon positions.

### Publish an in-app update

Notepad reads the HTTPS feed in [updates/appcast.xml](updates/appcast.xml). Sparkle verifies the DMG against the Ed25519 public key in `Resources/Info.plist` before opening the download. This works with the ad-hoc preview DMG. Keep the matching private key in the release Mac's Keychain under the Sparkle account `com.kudala.notepad`, with a secure backup kept outside the repository.

1. Increase `CFBundleVersion` and give the release a new `CFBundleShortVersionString` so its DMG has a unique filename. Write the release notes in `Resources/ReleaseNotes/<CFBundleVersion>.md` before building. Settings → What's New reads the notes bundled with the installed build.
   - Use an optional short opening summary and group the highlights under `### Added`, `### Changed`, and `### Fixed` as appropriate.
   - Format each highlight as `- **Title.** Detail.` When it refers to a setting, use the setting's exact name in bold so What's New can link to the control.
2. Build and verify the disk image. Upload that exact file to a new GitHub release tagged at the build commit, passing the same Markdown file to `gh release create --notes-file` for the description.
3. Generate the appcast from the verified disk image and GitHub release. Set the tag and disk image path to the values used in step 2. The example below stages an appcast for `v1.7.3-preview`.

    ```bash
    release_tag='v1.7.3-preview'
    release_image='build/Notepad-1.7.3.dmg'
    sparkle_archive="$(./scripts/fetch-sparkle.sh)"
    mkdir -p build/sparkle-tools
    tar -xf "$sparkle_archive" -C build/sparkle-tools ./bin
    appcast_directory="$(mktemp -d "$PWD/build/appcast.XXXXXXXX")"
    staged_image="$appcast_directory/${release_image##*/}"
    cp "$release_image" "$staged_image"
    ./scripts/stage-release-notes.sh "$release_tag" "$staged_image" &&
    build/sparkle-tools/bin/generate_appcast \
        --account com.kudala.notepad --maximum-deltas 0 --embed-release-notes \
        --download-url-prefix "https://github.com/kudala-bharani/notepad-for-mac/releases/download/$release_tag/" \
        "$appcast_directory"
    ```

    The helper uses the authenticated GitHub CLI. Sparkle embeds the matching Markdown file directly in the appcast. An empty GitHub release description produces an ordinary update offer. Check that the new entry has the expected version, installer URL, signature, and release notes.

4. Before updating the live feed, test installation and relaunch using a previous updater-enabled build and sample notes. Check that the update dialog displays the release notes and the new build can restore the same drafts. Once the linked download is available, copy the staged appcast to `updates/appcast.xml` and commit it. Give any replacement build its own version and signed DMG.

### Prepare a public download

On the release Mac, install your **Developer ID Application** certificate with its private key in Keychain. Set up a local notarization profile with `xcrun notarytool store-credentials "notepad-notary"`. The command prompts for the account details. Then use your certificate’s actual name and the saved profile name.

```bash
export NOTEPAD_SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)'
export NOTEPAD_NOTARY_PROFILE='notepad-notary'
./scripts/package-dmg.sh --release
```

The release output is `build/Notepad-<version>.dmg`. Test the downloaded image on a second Mac or a fresh user account. Drag the app into Applications, launch it, type a draft, quit, and reopen to check that **File → Restore Saved Tabs** recovers the draft. Attach the verified release DMG to the GitHub release. Apple describes certificate setup and notarization in [Signing your apps for Gatekeeper](https://developer.apple.com/developer-id/).

## Send a pull request

Open a focused pull request against `main`. Describe the resulting behavior, link the related issue, and list the checks you ran and their results. For settings changes, include the default and the menu location. For visible changes, a short screenshot or recording with sample text can help reviewers. Mention any checks you could not run.

Contributions are made under the project’s [MIT license](LICENSE).
