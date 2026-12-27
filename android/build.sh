#!/usr/bin/env bash
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
#
# Fetches Chromium, turns it into Helium for Android, and builds the APK.
# See android/README.md.
#
# usage: android/build.sh [all|fetch|prepare|configure|compile]
#        android/build.sh compile [extra autoninja arguments]
#
# environment:
#   BUILD_DIR   where the source and the output go (default: <repo>/build)
#   TARGET_CPU  arm64 (default), arm or x64
#   JOBS        parallel jobs (default: decided by autoninja)
#   LIGHT=1     skip the optimizations that need the most memory and time

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT/build}"
TARGET_CPU="${TARGET_CPU:-arm64}"
SRC="$BUILD_DIR/src"
OUT="out/Android-$TARGET_CPU"
CACHE="$BUILD_DIR/download_cache"
STAMP="$BUILD_DIR/.helium-prepared"
TARGET="${TARGET:-chrome_public_apk}"

export PATH="$BUILD_DIR/depot_tools:$PATH"
export DEPOT_TOOLS_UPDATE=0
export PYTHONDONTWRITEBYTECODE=1
# Keeps a protobuf installed on the system from overriding Chromium's copy.
export PROTOCOL_BUFFERS_PYTHON_IMPLEMENTATION=python
# Java announces these on stderr, which Chromium's build scripts take for an error
unset JAVA_TOOL_OPTIONS _JAVA_OPTIONS

fetch() {
    mkdir -p "$BUILD_DIR" "$CACHE"
    if [ ! -f "$SRC/chrome/VERSION" ]; then
        python3 "$ROOT/utils/clone.py" -p android -o "$SRC"
    fi
    # gn and autoninja refuse to start before depot_tools has its own Python
    if [ ! -f "$BUILD_DIR/depot_tools/python3_bin_reldir.txt" ]; then
        "$BUILD_DIR/depot_tools/ensure_bootstrap"
    fi
    python3 "$ROOT/utils/downloads.py" retrieve -i "$ROOT/deps.ini" -c "$CACHE"
}

# Applies everything that makes the tree Helium. This can only run once per
# checkout, so a stamp keeps a second run from patching a patched tree.
prepare() {
    if [ -f "$STAMP" ]; then
        echo "$SRC is already prepared, delete it to start over"
        return
    fi

    python3 "$ROOT/utils/downloads.py" unpack \
        -i "$ROOT/deps.ini" -c "$CACHE" "$SRC"
    python3 "$ROOT/utils/patches.py" apply --no-fuzz \
        "$SRC" "$ROOT/patches" "$ROOT/android/patches"

    python3 "$ROOT/utils/name_substitution.py" --sub -t "$SRC"
    python3 "$ROOT/utils/helium_version.py" \
        --tree "$ROOT" --platform-tree "$ROOT/android" --chromium-tree "$SRC"
    python3 "$ROOT/utils/generate_resources.py" \
        "$ROOT/resources/generate_resources.txt" "$ROOT/resources"
    python3 "$ROOT/utils/replace_resources.py" \
        "$ROOT/resources/helium_resources.txt" "$ROOT/resources" "$SRC"
    python3 "$ROOT/utils/generate_resources.py" \
        "$ROOT/android/generate_resources.txt" "$ROOT/resources"
    python3 "$ROOT/utils/replace_resources.py" \
        "$ROOT/android/helium_resources.txt" "$ROOT/resources" "$SRC"

    touch "$STAMP"
}

configure() {
    mkdir -p "$SRC/$OUT"
    {
        cat "$ROOT/flags.gn"
        # Later assignments win over the shared ones
        cat "$ROOT/android/flags.gn"
        echo "target_cpu=\"$TARGET_CPU\""
        if [ "${LIGHT:-0}" = 1 ]; then
            echo "use_thin_lto=false"
            # Generating the second snapshot means building Blink twice
            echo "include_both_v8_snapshots=false"
        fi
    } | awk -F= '{ line[$1] = $0 } END { for (k in line) print line[k] }' \
        | sort > "$SRC/$OUT/args.gn"
    (cd "$SRC" && gn gen "$OUT" --fail-on-unused-args)
}

compile() {
    (cd "$SRC" && autoninja ${JOBS:+-j "$JOBS"} -C "$OUT" "$@" "$TARGET")
    ls -la "$SRC/$OUT/apks/"*.apk
}

case "${1:-all}" in
    all) fetch; prepare; configure; compile ;;
    fetch|prepare|configure|compile) "$@" ;;
    *) sed -n '9,18s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 1 ;;
esac
