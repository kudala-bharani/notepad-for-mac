#!/bin/bash
set -euo pipefail

if [[ "$(/usr/bin/uname -s)" != Darwin ]]; then
    printf 'The native Notepad tests require macOS 13 or later.\n' >&2
    exit 1
fi

repository_directory="$(cd -- "$(/usr/bin/dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
test_build_directory="${repository_directory}/build/tests"
/bin/mkdir -p "$test_build_directory"

chrome_build="${test_build_directory}/chrome"
swift_libraries="$(/usr/bin/dirname -- "$(/usr/bin/xcrun --sdk macosx --find swiftc)")/../lib/swift/macosx"
/bin/bash "${repository_directory}/scripts/build-chrome.sh" "$chrome_build" "$(uname -m)"

/usr/bin/xcrun --sdk macosx clang \
    -fobjc-arc -fblocks -O0 -g -Wall -mmacosx-version-min=13.0 \
    -I "${repository_directory}/Sources" -I "$chrome_build" \
    "${repository_directory}/Tests/NotepadTests.m" \
    "${repository_directory}/Sources/LiveEditor.m" \
    "${repository_directory}/Sources/EditorTypography.m" \
    "${repository_directory}/Sources/LineNumberView.m" \
    "${repository_directory}/Sources/LiveFormatting.m" \
    "${repository_directory}/Sources/LiveMarkdown.m" \
    "${repository_directory}/Sources/NotepadSettings.m" \
    "${repository_directory}/Sources/NotepadShortcuts.m" \
    "${repository_directory}/Sources/SettingsSearchField.m" \
    "${repository_directory}/Sources/TabStrip.m" \
    "${repository_directory}/Sources/TaskListEditing.m" \
    "${repository_directory}/Sources/SessionStore.m" \
    "${repository_directory}/Sources/KanbanBoard.m" \
    "${repository_directory}/Sources/KanbanView.m" \
    "${repository_directory}/Sources/NoteSearch.m" \
    "${repository_directory}/Sources/NoteSearchResults.m" \
    "${repository_directory}/Sources/NoteSearchPopup.m" \
    "${repository_directory}/Sources/WindowCursor.m" \
    "${repository_directory}/Sources/SuggestedFilename.m" \
    "${repository_directory}/Sources/NoteExport.m" \
    "${repository_directory}/Sources/TextCount.m" \
    "${repository_directory}/Sources/FeatureOverview.m" \
    "${repository_directory}/Sources/ReleaseNotes.m" \
    "$chrome_build/NotepadChrome.o" -L /usr/lib/swift -L "$swift_libraries" \
    -framework AppKit -framework Foundation -framework QuartzCore -framework SwiftUI \
    -Wl,-rpath,/usr/lib/swift \
    -o "${test_build_directory}/NotepadTests"

"${test_build_directory}/NotepadTests"
