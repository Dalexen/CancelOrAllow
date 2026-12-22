# Building CancelOrAllow

You need a Mac with Xcode 26 or later. There is nothing else to install.

```bash
scripts/build.sh arm64    # Apple silicon
scripts/build.sh x86_64   # Intel
```

Each command creates a zip in `dist/` that contains a native app for that processor only. Either kind of Mac can build both.

## Developing

Open `Package.swift` in Xcode, or use Terminal:

```bash
swift test
```

To see what CancelOrAllow thinks of an app without changing anything:

```bash
dist/CancelOrAllow.app/Contents/MacOS/CancelOrAllow --inspect "/Applications/Some App.app"
```

(Unzip a build in `dist/` first.)

### Trying the prompt safely

Mark an app that you built yourself as if it had been downloaded, then open it:

```bash
xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" MyApp.app
```

## Signing and notarizing

By default the build is signed ad hoc. macOS then blocks it on first open, and forgets its Full Disk Access after each update. A paid Apple Developer Program membership fixes both:

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" scripts/build.sh arm64
xcrun notarytool submit dist/CancelOrAllow-*-Apple-Silicon.zip --keychain-profile YOUR_PROFILE --wait
```

Then unzip the app, run `xcrun stapler staple CancelOrAllow.app`, and zip it again.

## Releasing

1. Change `VERSION`.
2. Run `swift test` and both builds.
3. Create a GitHub release named `v` plus the version, and attach both zips and their SHA-256 checksums.

## The website

`website/` holds plain HTML and CSS with no build step. Cloudflare Pages publishes it at [cancelorallow.noahwilliams.cc](https://cancelorallow.noahwilliams.cc) and [cancelorallow.pages.dev](https://cancelorallow.pages.dev) whenever `main` changes. The first is the main address: canonical links tell search engines to list that one. When you release a new version, update the download links and version number in `website/index.html`.

The text file with a long random name lets the site tell search engines about updates through [IndexNow](https://www.indexnow.org). It is meant to be public.
