#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
build_dir=${CLOCKER_BUILD_DIR:-"$root/build"}
configuration=Release
adhoc=false
if [[ "${1:-}" == --ad-hoc ]]; then
    adhoc=true
    shift
    set -- "$@" CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
fi
if [[ "${1:-}" == --debug ]]; then
    configuration=Debug
    shift
fi

mkdir -p "$build_dir"
build_dir=$(cd "$build_dir" && pwd)
work_dir=$(mktemp -d "$build_dir/package.XXXXXXXX")
mount_dir="$work_dir/mount"
mounted=false
cleanup() {
    if $mounted; then
        hdiutil detach -quiet "$mount_dir" || return
    fi
    rm -rf "$work_dir"
}
trap cleanup EXIT

xcodebuild -quiet -project "$root/Clocker/Clocker.xcodeproj" \
    -scheme Clocker -configuration "$configuration" \
    -destination 'generic/platform=macOS' -derivedDataPath "$build_dir" \
    "$@" ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO build

app="$build_dir/Build/Products/$configuration/Clocker.app"
info="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw "$info")
build=$(plutil -extract CFBundleVersion raw "$info")
[[ "$version" =~ ^[0-9]+(\.[0-9]+){1,2}$ && "$build" =~ ^[0-9]+$ ]] || {
    printf 'Invalid application version or build: %s (%s)\n' "$version" "$build" >&2
    exit 1
}

verify_app() {
    local bundle=$1 binary
    codesign --verify --deep --strict "$bundle"
    if $adhoc; then
        local component entitlements
        for component in "$bundle" "$bundle/Contents/PlugIns/ClockerWidget.appex"; do
            codesign -dv "$component" 2>&1 | grep -Fx 'Signature=adhoc' >/dev/null || {
                echo "Expected ad hoc signature on $component" >&2
                return 1
            }
            entitlements=$(codesign -d --entitlements - "$component" 2>/dev/null)
            [[ "$entitlements" == *com.apple.security.app-sandbox* &&
               "$entitlements" != *com.apple.security.get-task-allow* ]] || {
                echo "Unexpected sandbox or debug entitlements on $component" >&2
                return 1
            }
        done
    fi
    while IFS= read -r -d '' binary; do
        if [[ "$(file -b "$binary")" == *Mach-O* ]]; then
            xcrun lipo "$binary" -verify_arch arm64 x86_64 || {
                printf 'Missing required architecture in %s\n' "$binary" >&2
                return 1
            }
        fi
    done < <(find "$bundle" -type f -print0)
}
verify_app "$app"

name="Clocker-$version-universal.dmg"
volume=Clocker
if [[ "$configuration" == Debug ]]; then
    name="Clocker-debug-$version-$build-universal.dmg"
    volume="Clocker Dev"
fi
mkdir "$work_dir/payload" "$mount_dir"
ditto "$app" "$work_dir/payload/Clocker.app"
ln -s /Applications "$work_dir/payload/Applications"
hdiutil create -quiet -fs APFS -volname "$volume" -srcfolder "$work_dir/payload" \
    -format UDZO "$work_dir/$name"
hdiutil verify -quiet "$work_dir/$name"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount_dir" "$work_dir/$name"
mounted=true
verify_app "$mount_dir/Clocker.app"
cmp "$info" "$mount_dir/Clocker.app/Contents/Info.plist"
hdiutil detach -quiet "$mount_dir"
mounted=false
mv -f "$work_dir/$name" "$build_dir/$name"
printf '%s\n' "$build_dir/$name"
