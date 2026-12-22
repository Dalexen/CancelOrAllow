# How CancelOrAllow works

This guide explains the design for anyone reading, reviewing or changing the code. Every source file also has comments that explain its own decisions.

## Background: what macOS does

1. A browser that downloads a file adds an extended attribute named `com.apple.quarantine`. Unzipping passes it on to the app inside.
2. When a quarantined app is first opened, **Gatekeeper** checks its signature and whether Apple **notarized** it, meaning Apple scanned it for malware.
3. If the check fails, macOS shows "Not Opened". The way past it is System Settings › Privacy & Security › Open Anyway.
4. An app without the attribute skips this check. **XProtect**, the malware scanner in macOS, is separate and does not depend on it.

Choosing Allow in CancelOrAllow removes that attribute from that one app. Nothing else on the Mac changes.

## The path of a prompt

```
 app appears in a folder          macOS blocks an app
          │                               │
   DownloadMonitor               BlockedLaunchMonitor
          └───────────────┬───────────────┘
                          ▼
                  PromptCoordinator ──► AppInspector ──► AppReport + Verdict
                          │
                 opens normally? ── yes ──► nothing happens
                          │ no
                          ▼
                  PermissionPrompt ◄──► SafetyGuideView (Learn More)
                          │
             Allow ───────┴─────── Cancel
               │                      │
        inspect again             remember it
        remove quarantine
        open the app
```

## Two sources of events, no polling

**`DownloadMonitor`** uses FSEvents to watch Downloads, Desktop, `/Applications` and `~/Applications`. It waits until an app has stopped changing for 1.5 seconds, so an app is not examined halfway through a copy. This catches most apps before you ever see the macOS warning.

**`BlockedLaunchMonitor`** catches everything else. When Gatekeeper blocks an app, macOS holds its process, shows the warning, and ends the process when the warning is dismissed. That end is announced through `NSWorkspace.didTerminateApplicationNotification`. An app that has just ended, is still quarantined and would be refused was blocked. The one exception is an app that was running when you clicked Block Again, so `AppModel` remembers those processes.

Quarantined apps often run from a randomized path, which Apple calls *app translocation*. `AppPaths.resolvingTranslocation` turns that into the real path. It uses a function in Apple's Security framework that has no public header, so it is looked up at run time and its absence is handled.

### Alternatives that were rejected

| Alternative | Why not |
| --- | --- |
| Endpoint Security extension | Could truly intercept launches, but needs an entitlement that Apple grants case by case. |
| Reading the system log | Needs a process running all the time, and the message format isn't stable. |
| Polling folders or processes | Uses power for nothing nearly all the time. |
| Turning off Gatekeeper | Removes protection for every app, not just the one you chose. |

## Verdicts

`AppInspector` combines the Security framework with Gatekeeper's own answer from `/usr/sbin/spctl`.

| Verdict | Meaning | Prompt |
| --- | --- | --- |
| `opensNormally` | Gatekeeper accepts it, or it isn't quarantined | None |
| `unverified` | Unsigned, or not notarized | Allow, Cancel, Learn More |
| `damaged` | Contents don't match the signature | Move to Trash, Cancel, Learn More |
| `revoked` | Apple or the developer withdrew the certificate | Move to Trash, Cancel, Learn More |

macOS doesn't offer Open Anyway for the last two, so CancelOrAllow doesn't offer Allow. The rule lives in `Verdict.canBeAllowed`. It is enforced both in the interface and in `PromptCoordinator.allow`.

## Protections in the prompt

- **Allow has no keyboard shortcut** and stays disabled for 0.8 seconds, so stray typing or clicking can't approve an app.
- **App names are untrusted.** Control and text-direction characters are removed and long names are shortened, so a name can't rewrite the question.
- **Developer names are shown only if the certificate leads to Apple.** Anyone can make a certificate that says "Adobe".
- **The app is inspected again after you click Allow.** If it was swapped in the meantime, nothing happens.
- **Symbolic links are never followed**, so an app can't direct changes to files outside itself.
- **The bundle's own marker is removed last.** If anything fails before that, the app stays blocked.

## Keeping it light

- AppKit starts the app. SwiftUI windows are created when opened and released when closed.
- The menu is built when you click it.
- An app is fully inspected only if a single attribute read shows it could be blocked.
- Permission status is read when a window becomes active, not on a timer.

Measured on an Apple silicon Mac with macOS 27.0, idle, with the Settings window open: 0% CPU and 28 MB of memory. Inspecting an app took between 0.15 and 0.25 seconds.

## Files

| Path | Purpose |
| --- | --- |
| `Sources/GatekeeperKit/` | Security logic. No interface, covered by unit tests. |
| `  Quarantine.swift` | Reads, writes and removes the quarantine attribute |
| `  AppInspector.swift` | Signature, notarization, Gatekeeper and the verdict |
| `  AppReport.swift` | The result types |
| `  AppPaths.swift` | Finding the real app for a path |
| `  DecisionHistory.swift` | Past answers, stored as JSON |
| `Sources/CancelOrAllow/` | The menu bar app |
| `  PromptCoordinator.swift` | Decides when to ask, then acts on the answer |
| `  PermissionPrompt.swift` | The prompt and its wording |
| `  Views/` | Settings and the safety guide |
| `scripts/build.sh` | Builds and packages one architecture |
| `website/` | The website |
