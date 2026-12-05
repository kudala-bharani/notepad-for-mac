#!/bin/bash
set -euo pipefail

project_directory="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
output="$1"
shift
mkdir -p "$output"
output="$(cd -- "$output" && pwd -P)"

if ! /usr/bin/xcrun --sdk macosx --find swiftc >/dev/null 2>&1 ||
   ! sdk_version="$(/usr/bin/xcrun --sdk macosx --show-sdk-version)"; then
    printf '%s\n' 'Building Notepad requires Swift and the macOS 13.3 SDK or later.' >&2
    exit 1
fi
IFS=. read -r sdk_major sdk_minor _ <<< "$sdk_version"
if (( sdk_major < 13 || (sdk_major == 13 && sdk_minor < 3) )); then
    printf '%s\n' 'Install Command Line Tools or Xcode with the macOS 13.3 SDK or later.' >&2
    exit 1
fi
sdk="$(/usr/bin/xcrun --sdk macosx --show-sdk-path)"
objects=()
for architecture in "$@"; do
    object="$output/NotepadChrome-$architecture.o"
    objects+=("$object")
    /usr/bin/xcrun --sdk macosx swiftc -swift-version 5 -sdk "$sdk" \
        -target "$architecture-apple-macosx13.0" -module-name NotepadChrome \
        -parse-as-library -whole-module-optimization -O -emit-object \
        -module-cache-path "$output/module-cache" \
        -emit-objc-header -emit-objc-header-path "$output/NotepadChrome-Swift.h" \
        "$project_directory"/Sources/Search*.swift -o "$object"
done

if (( ${#objects[@]} == 1 )); then
    cp "${objects[0]}" "$output/NotepadChrome.o"
else
    /usr/bin/xcrun lipo -create "${objects[@]}" -output "$output/NotepadChrome.o"
fi
