<img src="docs/images/icon.png" width="96" alt="">

# CancelOrAllow

**Open blocked Mac apps with one click, not a trip to Privacy & Security.**

When macOS refuses to open an app that Apple hasn't checked, it normally sends you to System Settings › Privacy & Security to find an "Open Anyway" button. CancelOrAllow asks you right away instead, in a prompt that looks like the ones built into macOS. You choose **Cancel** or **Allow**, or **Learn More** to find out how to judge the app first.

The name comes from Apple's 2007 "Get a Mac" ad about Windows Vista's security prompts.

[Website](https://cancelorallow.noahwilliams.cc) · [Download](https://github.com/Dalexen/CancelOrAllow/releases/latest) · [How it works](docs/ARCHITECTURE.md) · [Security and privacy](SECURITY.md)

<img src="docs/images/prompt.png" width="260" alt="The CancelOrAllow prompt: Allow “Sketchy Tool” to open? Apple hasn't checked this app for malware, so macOS blocks it. Buttons: Allow, Learn More, Cancel.">

## What it does

- **Asks only when needed.** Apps that macOS would open anyway never trigger a prompt.
- **Shows the facts.** The prompt says who made the app, if macOS can prove it, and where it was downloaded from.
- **Explains the risk.** Learn More covers good signs, warning signs, what to do if you opened something bad, and where to get help.
- **Refuses the worst cases.** Damaged apps and apps with a revoked certificate can't be allowed, just as in macOS itself.
- **Can be undone.** Settings lists your past answers, and one click makes macOS treat an app as blocked again.
- **Stays out of the way.** It waits for events from macOS and does nothing in between.
- **Looks at home.** Prompts and windows use Liquid Glass on macOS 26 and later.

## Install

You need macOS 14 or later.

1. Download the version for your Mac from the [latest release](https://github.com/Dalexen/CancelOrAllow/releases/latest). Choose Apple menu › About This Mac to see which you have.
   - **Apple-Silicon** if it says "Chip: Apple M…"
   - **Intel** if it says "Processor: Intel"
2. Open the zip and drag CancelOrAllow to your Applications folder.
3. Open it. **macOS will block it the first time**, because these builds are not notarized by Apple. Go to System Settings › Privacy & Security, scroll down, and click **Open Anyway**. With luck, that's the last time you'll need that button.
4. Follow the prompt to turn on Full Disk Access.

If you'd rather not run a downloaded build, [build it yourself](docs/BUILDING.md). It takes one command and has no dependencies.

### Why it needs Full Disk Access

Allowing an app means removing one marker that macOS put on it. macOS protects the Applications, Downloads and Desktop folders, so changing that marker needs permission. macOS won't let any app turn this on by itself, so you have to flip the switch.

Because each release without a Developer ID looks like a new app to macOS, you'll need to turn Full Disk Access on again after updating.

### Uninstall

Turn off "Open at login" in Settings, quit CancelOrAllow, and move it to the Trash. Its only data is `~/Library/Application Support/CancelOrAllow` and its preferences file, `~/Library/Preferences/dev.pages.cancelorallow.plist`.

## What it doesn't do

- It isn't antivirus software. It tells you what macOS knows about an app, not whether the app is safe.
- It doesn't turn off Gatekeeper, XProtect or System Integrity Protection.
- It doesn't handle installer packages (`.pkg`) or command-line tools.
- It can't act on apps inside a disk image. Copy them to Applications first, and it will ask then.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). To report a security problem, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE). You can use, change and share the code as long as you keep the copyright notice.

---

CancelOrAllow is an independent project. It is not affiliated with or endorsed by Apple or Microsoft.
