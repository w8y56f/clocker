---
name: clocker-release
description: Package Clocker as a universal macOS DMG or publish it to GitHub Releases with bilingual notes and a signed Sparkle appcast. Use for Clocker packaging and release requests, including 打包, 发布, and 打包发布.
---

# Package and release Clocker

Run from the repository root. A packaging-only request produces a local DMG. Every GitHub release requires both the verified release assets and a verified update to the live Sparkle appcast. A request to publish a release authorizes updating the appcast for that version.

## Preflight

1. Read the effective Release `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` for the Clocker target with `xcodebuild -project Clocker/Clocker.xcodeproj -scheme Clocker -configuration Release -showBuildSettings`. Use the marketing version for the tag `v<version>` and filename `Clocker-<version>-universal.dmg`. Confirm both values against the built application's Info.plist before publishing.
2. Check `git status --short`, `git rev-parse HEAD`, and `git ls-remote origin refs/heads/master`. Confirm origin is `w8y56f/clocker`. If there are uncommitted or untracked files, or HEAD differs from GitHub master, report the differences and stop to ask. A stale tracking ref is insufficient evidence. Resume only after the release source is agreed upon and confirmed on GitHub.
3. Inspect the root `appcast.xml` and the live feed at `https://raw.githubusercontent.com/w8y56f/clocker/master/appcast.xml`. Compare Sparkle build and display versions to the target and verify the existing feed signature. If the target item is missing or out of date, prepare the updated entry after verifying the actual archive and publish the feed last. A missing item is expected before a new release, so proceed without asking for separate approval. Treat fetch and parse failures as blockers. For packaging-only requests, inspect the feed without publishing changes.
4. Check the exact tag on GitHub with `git ls-remote --tags origin "refs/tags/v<version>"` and inspect the matching release and asset list, including drafts, with authenticated `gh`. A matching tag or release is a conflict even if the DMG is absent. Show the known assets and ask whether the user wants replacement, a new version, or to stop. Wait for explicit approval before replacing anything. If the live appcast references an existing asset, preserve that URL and its bytes. Use a higher build number and a distinct asset URL for a replacement update, updating the feed only after verification. Distinguish an absent release from authentication and network errors.

## Build and verify

- Follow [the release guide](../../../docs/updates.md) for Developer ID signing, notarization, Sparkle tooling, and the `clocker-release` Keychain key. Report missing prerequisites and pause.
- Build the verified source with the Release configuration, `ARCHS="arm64 x86_64"`, and `ONLY_ACTIVE_ARCH=NO`. Inspect the main executable and all embedded Mach-O executables and libraries, including helpers, Widget, and frameworks, with `lipo -verify_arch arm64 x86_64`. Report the specific binaries and missing slices if any fail. Only use the universal name after all checks pass.
- Create the DMG from a staging directory containing the signed, notarized Clocker.app and an Applications symlink. Use `hdiutil create -format UDZO`, sign and notarize the DMG for distribution, then staple and verify the ticket. Mount the final DMG read-only and verify the bundled app's version, signature, and architectures. Detach after verifying.
- For GitHub releases, retain the existing signed ZIP for Sparkle. Build the ZIP from the same verified app as the DMG. Keep the signing key out of Git and tool output.

## Publish

Publish every GitHub release as a standard Release. Omit `--prerelease` and `--draft` when creating the release. If the task is to change an existing release from Pre-release to Release, edit it in place with `gh release edit <tag> --prerelease=false` and preserve its tag and assets. Verify that `isPrerelease` and `isDraft` are both false before reporting completion.

Write release notes from changes since the previous release. Use separate `## English` and `## 简体中文` sections with equivalent user-visible changes. Pass the notes to GitHub using a file.

Upload the verified DMG and Sparkle ZIP to the agreed GitHub Release. Download the public assets and verify their bytes and filenames against the local files. Generate the updated signed appcast using the verified ZIP and `scripts/make-appcast.py` as described in the release guide. Publish it to master only after the ZIP is publicly accessible. Fetch the live feed again and verify its signature, version, build, and enclosure URL before reporting the release. For local packaging, report the DMG path and verified architectures.

Uploading a DMG alone does not complete a GitHub release. If the Sparkle archive, feed signing, or live verification fails, report the release as incomplete and identify the blocker. Apply this rule to first releases and replacements as well.
