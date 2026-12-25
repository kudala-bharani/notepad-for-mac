#!/bin/bash
set -euo pipefail

fail() {
    printf '\n%s\n' "$1" >&2
    exit 1
}

if [[ "$(/usr/bin/uname -s)" != Darwin ]]; then
    fail 'Build Notepad on macOS 13 Ventura or newer.'
fi

macos_version="$(/usr/bin/sw_vers -productVersion)"
if (( ${macos_version%%.*} < 13 )); then
    fail 'Notepad requires macOS 13 Ventura or newer.'
fi

if ! /usr/bin/xcode-select -p >/dev/null 2>&1 ||
   ! /usr/bin/xcrun --find clang >/dev/null 2>&1; then
    fail 'Install Apple Command Line Tools with xcode-select --install, then run this build again.'
fi

architectures=("$(/usr/bin/uname -m)")
compiler_flags=(-fobjc-arc -fblocks -O2 -Wall -mmacosx-version-min=13.0)
development=false
app_name=Notepad
bundle_identifier='com.kudala.notepad'
sign_identity="${NOTEPAD_SIGN_IDENTITY:--}"
if [[ "${1:-}" == --dev ]]; then
    development=true
    app_name='Notepad Dev'
    bundle_identifier='com.kudala.notepad.dev'
    sign_identity=-
    shift
elif [[ "${1:-}" == --universal ]]; then
    architectures=(arm64 x86_64)
    compiler_flags+=(-arch arm64 -arch x86_64)
    shift
fi
if (( $# > 1 )); then
    fail 'Usage: scripts/build.sh [--dev | --universal] [output/Notepad.app]'
fi

project_directory="$(cd -- "$(/usr/bin/dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
output_app="${1:-${project_directory}/build/${app_name}.app}"
if [[ "$output_app" != /* ]]; then
    output_app="${PWD}/${output_app}"
fi
if [[ "$output_app" != *.app || "$output_app" == */../* ]]; then
    fail 'Choose an output path ending in .app.'
fi
output_parent="$(/usr/bin/dirname -- "$output_app")"
output_name="$(/usr/bin/basename -- "$output_app")"

check_output() {
    local existing_identifier
    if [[ ! -e "$output_app" && ! -L "$output_app" ]]; then
        return
    fi
    if [[ -L "$output_app" || ! -d "$output_app" ]]; then
        fail "Move the existing item at ${output_app} before building."
    fi
    existing_identifier="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' \
        "${output_app}/Contents/Info.plist" 2>/dev/null || true)"
    if [[ "$existing_identifier" != "$bundle_identifier" ]]; then
        fail "A different app already occupies ${output_app}. Choose another output path."
    fi
}

check_output
/bin/mkdir -p "$output_parent"
staging_directory="$(/usr/bin/mktemp -d "${output_parent}/.notepad-build.XXXXXXXX")"
staged_app="${staging_directory}/${output_name}"
previous_app="${staging_directory}/previous.app"
build_complete=false

cleanup() {
    if [[ -d "$previous_app" && "$build_complete" == false ]]; then
        if [[ -e "$output_app" || -L "$output_app" ]] ||
           ! /bin/mv "$previous_app" "$output_app"; then
            printf 'Your previous build is at %s\n' "$previous_app" >&2
            return
        fi
    fi
    /bin/rm -rf "$staging_directory"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'Building %s…\n' "$app_name"
sparkle_archive="$("${project_directory}/scripts/fetch-sparkle.sh")"
frameworks="${staged_app}/Contents/Frameworks"
sparkle_framework="${frameworks}/Sparkle.framework"
/bin/mkdir -p "${staged_app}/Contents/MacOS" "${staged_app}/Contents/Resources" "$frameworks"
/usr/bin/tar -xf "$sparkle_archive" -C "$frameworks" ./Sparkle.framework
/usr/bin/tar -xOf "$sparkle_archive" ./LICENSE > "${staged_app}/Contents/Resources/Sparkle-LICENSE.txt"
/bin/cp "${project_directory}/Resources/Search-LICENSE.txt" "${staged_app}/Contents/Resources/"
plist="${staged_app}/Contents/Info.plist"
/bin/cp "${project_directory}/Resources/Info.plist" "$plist"
if [[ "$development" == true ]]; then
    /usr/bin/plutil -replace CFBundleIdentifier -string "$bundle_identifier" "$plist"
    for key in CFBundleName CFBundleDisplayName CFBundleExecutable; do
        /usr/bin/plutil -replace "$key" -string "$app_name" "$plist"
    done
    # Keep test builds out of Open With and off the public update feed.
    for key in CFBundleDocumentTypes UTImportedTypeDeclarations SUFeedURL SUPublicEDKey; do
        /usr/bin/plutil -remove "$key" "$plist"
    done
    /usr/bin/plutil -replace SUEnableAutomaticChecks -bool false "$plist"
fi
/bin/cp "${project_directory}/Resources/Assets.car" "${project_directory}/Resources/Notepad.icns" \
    "${staged_app}/Contents/Resources/"

bundle_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "${staged_app}/Contents/Info.plist")"
if [[ "$bundle_version" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
    release_notes="${project_directory}/Resources/ReleaseNotes/${bundle_version}.md"
    if [[ -f "$release_notes" ]]; then
        /bin/cp "$release_notes" "${staged_app}/Contents/Resources/ReleaseNotes.md"
    fi
fi

chrome_build="${staging_directory}/chrome"
swift_libraries="$(/usr/bin/dirname -- "$(/usr/bin/xcrun --sdk macosx --find swiftc)")/../lib/swift/macosx"
/bin/bash "${project_directory}/scripts/build-chrome.sh" "$chrome_build" "${architectures[@]}"

/usr/bin/xcrun --sdk macosx clang \
    "${compiler_flags[@]}" -I "$chrome_build" \
    "${project_directory}/Sources/main.m" "${project_directory}/Sources/SessionStore.m" \
    "${project_directory}/Sources/NotepadSettings.m" "${project_directory}/Sources/NotepadShortcuts.m" \
    "${project_directory}/Sources/SettingsSearchField.m" \
    "${project_directory}/Sources/LiveEditor.m" "${project_directory}/Sources/LiveFormatting.m" \
    "${project_directory}/Sources/LiveMarkdown.m" "${project_directory}/Sources/EditorTypography.m" \
    "${project_directory}/Sources/LineNumberView.m" \
    "${project_directory}/Sources/TaskListEditing.m" "${project_directory}/Sources/TabStrip.m" \
    "${project_directory}/Sources/KanbanBoard.m" "${project_directory}/Sources/KanbanView.m" \
    "${project_directory}/Sources/NoteSearch.m" "${project_directory}/Sources/NoteSearchResults.m" \
    "${project_directory}/Sources/NoteSearchPopup.m" \
    "${project_directory}/Sources/WindowCursor.m" \
    "${project_directory}/Sources/SuggestedFilename.m" \
    "${project_directory}/Sources/NoteExport.m" \
    "${project_directory}/Sources/TextCount.m" \
    "${project_directory}/Sources/FeatureOverview.m" \
    "${project_directory}/Sources/ReleaseNotes.m" \
    "$chrome_build/NotepadChrome.o" -L /usr/lib/swift -L "$swift_libraries" \
    -F "$frameworks" -framework AppKit -framework Foundation -framework QuartzCore -framework Sparkle -framework SwiftUI \
    -Wl,-rpath,/usr/lib/swift \
    -Wl,-rpath,@executable_path/../Frameworks \
    -o "${staged_app}/Contents/MacOS/${app_name}"

sign_flags=(--force --sign "$sign_identity")
if [[ "$sign_identity" != - ]]; then
    sign_flags+=(--options runtime --timestamp)
    sparkle_version_directory="${sparkle_framework}/Versions/Current"
    /usr/bin/codesign "${sign_flags[@]}" "${sparkle_version_directory}/XPCServices/Installer.xpc"
    /usr/bin/codesign "${sign_flags[@]}" --preserve-metadata=entitlements \
        "${sparkle_version_directory}/XPCServices/Downloader.xpc"
    /usr/bin/codesign "${sign_flags[@]}" "${sparkle_version_directory}/Autoupdate"
    /usr/bin/codesign "${sign_flags[@]}" "${sparkle_version_directory}/Updater.app"
    /usr/bin/codesign "${sign_flags[@]}" "$sparkle_framework"
fi
/usr/bin/codesign "${sign_flags[@]}" "$staged_app"
/usr/bin/codesign --verify --deep --strict --all-architectures "$staged_app"
check_output
if [[ -d "$output_app" ]]; then
    /bin/mv "$output_app" "$previous_app"
fi
/bin/mv "$staged_app" "$output_app"
build_complete=true
printf 'Built %s\n' "$output_app"
