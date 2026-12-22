# Contributing

Bug reports, corrections to the safety advice, and pull requests are welcome.

1. Read [How it works](docs/ARCHITECTURE.md) and [Building](docs/BUILDING.md).
2. Keep security logic in `GatekeeperKit`, and add a test for it.
3. Run `swift test`, and build both architectures.

Some rules keep the app trustworthy:

- **Never widen what can be allowed.** If macOS has no Open Anyway for something, neither do we.
- **No third-party dependencies**, and no networking code.
- **No polling.** React to events from macOS.
- **Comments explain why**, not what the next line does.
- **Links in the safety guide** must lead to official or long-established services.
