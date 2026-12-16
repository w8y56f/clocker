# Clocker updates

GitHub builds read the signed appcast at
`https://raw.githubusercontent.com/w8y56f/clocker/master/appcast.xml`.
The empty feed is intentional until a signed release is ready.

## Publishing a release

1. Increment `CLOCKER_BUILD_VERSION` and set `CLOCKER_MARKETING_VERSION`. Build
   the Release app using the distribution signing configuration. Sign the app
   and its embedded components with Developer ID and notarize and staple the
   app. Verify the result with `codesign --verify --deep --strict` and
   `spctl --assess --type execute`.
2. Archive the verified app with `ditto -c -k --keepParent` and upload the ZIP
   to this fork's GitHub Releases. Keep published assets immutable. Download the
   uploaded ZIP and compare it byte for byte to the local archive.
3. Use Sparkle 2.10.1's tools. The release key is stored in Keychain under
   `clocker-release`. Back it up securely and keep it out of Git. Use the
   Info.plist from the app inside that ZIP and UTF-8 plain-text release notes.

```sh
python3 scripts/make-appcast.py \
  --info /path/to/Clocker.app/Contents/Info.plist \
  --archive /path/to/downloaded-Clocker.zip \
  --url https://github.com/w8y56f/clocker/releases/download/vX.Y.Z/Clocker.zip \
  --release-url https://github.com/w8y56f/clocker/releases/tag/vX.Y.Z \
  --notes /path/to/notes.txt --previous appcast.xml --output appcast.xml \
  --account clocker-release --sign-update "$SPARKLE_BIN/sign_update"
```

4. Publish the appcast change on `master` after checking the generated enclosure.
   Download the public feed and verify it with `sign_update --account
   clocker-release --verify`. On a Mac with an older GitHub build installed,
   check from About and confirm the new version installs and launches.

## Local checks

Debug uses `http://127.0.0.1:8765/appcast.xml`. Serve a temporary directory with
`python3 -m http.server 8765 --bind 127.0.0.1 --directory /path/to/test-feed`.
Generate a signed feed for a higher build using the same command above and
loopback URLs. Test with an installed copy of the older build in a writable
folder. Keep backups of any test preferences and use a disposable copy of the
app. Exercise Later, Skip This Version, manual re-check, and installation.
For a bad-signature check, serve a modified copy of the ZIP after signing.
