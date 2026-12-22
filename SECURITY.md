# Security and privacy

## Reporting a problem

Please don't open a public issue for a security problem. Use [Report a vulnerability](https://github.com/Dalexen/CancelOrAllow/security/advisories/new) instead.

## What CancelOrAllow can access

It asks for Full Disk Access, which is a powerful permission. This is everything it does with it:

- Reads the signature and quarantine marker of apps in Downloads, Desktop and the Applications folders, and of apps that macOS blocked.
- Removes the quarantine marker from an app after you click Allow, or restores it if you click Block Again.
- Moves an app to the Trash if you click Move to Trash.
- Checks whether Full Disk Access is on by opening, and not reading, a file that needs it.

## Network and data

- CancelOrAllow has no analytics, accounts, ads or update checks, and contains no networking code of its own.
- For apps with a developer certificate, it asks macOS whether the certificate was revoked. macOS may contact Apple to find out, as it does when you open an app.
- Past answers are stored only on your Mac, in `~/Library/Application Support/CancelOrAllow/history.json`. You can clear them in Settings.

## Limits you should know about

- **Allowing an app skips Gatekeeper's check for it.** That is the purpose of the tool, and the same result as Open Anyway. Only allow apps you trust.
- By default, Allow doesn't ask for a password, while macOS does for Open Anyway. If you share your Mac, turn on "Require Touch ID or password to allow" in Settings.
- Any software already running on your Mac with enough permission can remove quarantine markers by itself. CancelOrAllow doesn't prevent that.
- Release builds are not notarized. Compare the SHA-256 checksum on the release page, or build from source.
