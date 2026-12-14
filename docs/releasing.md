# Releasing PR Visualizer

The [macOS workflow](../.github/workflows/macos.yml) runs the build, offline tests and disk image checks. Publishing a release is a separate maintainer action. The current distribution is an ad-hoc signed Apple silicon app without Apple notarization.

## Prepare a version

1. Update `CFBundleShortVersionString` and increment `CFBundleVersion` in [Info.plist](../Resources/Info.plist). Update the [changelog](../CHANGELOG.md) and any affected [guide](guide.md) or [gallery](gallery.md) sections.
2. Review new screenshots and clips for private content. Use the bundled samples. Check both appearances, the minimum window size, playback, keyboard navigation and the ability to return from Help without losing a review.
3. Merge the release PR and wait for the macOS check on that exact commit. Use a clean checkout of the tested commit on an Apple silicon Mac.

## Build and verify

```sh
swift build
Scripts/test
Scripts/package-dmg
(cd dist && shasum -a 256 -c SHA256SUMS)
```

The packager builds a release app in a fresh staging directory. `Scripts/verify-dmg` also runs independently against `dist`. It checks the digest, verifies the image, mounts it read-only and checks the signature, architecture, property list, fonts, licenses, icon and Applications link. The check detaches the volume on exit.

An ad-hoc signature does not establish publisher identity. Release notes must state the actual signing and notarization status. Setting `SIGNING_IDENTITY` changes the identity passed to `codesign`. It does not perform notarization. Keep certificates and credentials outside Git.

## Publish and check the download

Use a new tag of the form `v<version>` on the exact tested SHA. Keep **PR-Visualizer-arm64.dmg** and **SHA256SUMS** as the asset names so the README’s latest links work. A draft lets you check the assets and notes first.

```sh
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
tag="v$version"
gh release create "$tag" dist/PR-Visualizer-arm64.dmg dist/SHA256SUMS \
  --target "$(git rev-parse HEAD)" --draft --title "PR Visualizer $version" \
  --notes-file "$NOTES_FILE"
```

Set `NOTES_FILE` to a reviewed Markdown file before running the command. Include the minimum macOS version, architecture, SHA-256 value, signing status, changes, known limits and versioned guide links. Attach any new clips referenced in the notes. Keep older versioned assets available.

Review the draft and its target, publish it as latest, then verify the download from outside the build directory.

```sh
download="$(mktemp -d)"
gh release download "$tag" --dir "$download" -p PR-Visualizer-arm64.dmg -p SHA256SUMS
(cd "$download" && shasum -a 256 -c SHA256SUMS)
cmp "$download/PR-Visualizer-arm64.dmg" dist/PR-Visualizer-arm64.dmg
```

Check the latest release and README links with an account that has repository access. If a published build needs a fix, increment the version and issue a new release.
