#!/bin/sh
set -eu

source_root="$(dirname "$SRCROOT")"
revision=''
if [ -e "$source_root/.git" ] &&
   commit="$(git -C "$source_root" rev-parse --short=7 HEAD 2>/dev/null)" &&
   changes="$(git --no-optional-locks -C "$source_root" status --porcelain --untracked-files=normal)"; then
    revision="$commit"
    if [ -n "$changes" ]; then
        revision="$revision - dirty"
    fi
fi

output="$SCRIPT_OUTPUT_FILE_0"
mkdir -p "$(dirname "$output")"
if [ ! -f "$output" ] || [ "$(cat "$output")" != "$revision" ]; then
    printf '%s\n' "$revision" > "$output"
fi
