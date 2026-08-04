#!/bin/sh

set -eu

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 /path/to/KeyboardExtension.appex" >&2
    exit 2
fi

extension_bundle="$1"
extension_info_plist="$extension_bundle/Info.plist"

if ! bundle_executable="$(plutil -extract CFBundleExecutable raw "$extension_info_plist" 2>/dev/null)"; then
    echo "Keyboard extension Info.plist is missing CFBundleExecutable" >&2
    exit 1
fi

if [ ! -x "$extension_bundle/$bundle_executable" ]; then
    echo "Keyboard extension executable is missing or not executable: $bundle_executable" >&2
    exit 1
fi

if ! bundle_display_name="$(plutil -extract CFBundleDisplayName raw "$extension_info_plist" 2>/dev/null)"; then
    echo "Keyboard extension Info.plist is missing CFBundleDisplayName" >&2
    exit 1
fi

if [ -z "$bundle_display_name" ]; then
    echo "Keyboard extension CFBundleDisplayName is empty" >&2
    exit 1
fi

echo "Keyboard extension bundle is valid: $bundle_display_name ($bundle_executable)"
