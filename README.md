<p align="center">
  <img src="Resources/BrandLogo.png" alt="Papurus Mail sun mark" width="160">
</p>

<h1 align="center">Papurus Mail</h1>

<p align="center">
  A native macOS mail client for people who want fast, direct IMAP and SMTP without a sync service in the middle.
</p>

<p align="center">
  <strong>Platform:</strong> macOS 26+ · <strong>UI:</strong> SwiftUI · <strong>Protocols:</strong> IMAP + SMTP over TLS · <strong>License:</strong> MIT<br>
  <strong>Website:</strong> <a href="https://neonstudio28.github.io/papyrus/">neonstudio28.github.io/papyrus</a>
</p>

---

<p align="center">
  <a href="#what-papurus-mail-is">Overview</a> ·
  <a href="#current-feature-set">Features</a> ·
  <a href="#privacy-model">Privacy</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="#development-guide">Development</a> ·
  <a href="#roadmap-ideas">Roadmap</a>
</p>

---

## What Papurus Mail is

The public project website is available at [neonstudio28.github.io/papyrus](https://neonstudio28.github.io/papyrus/).

Papurus Mail is a desktop mail client built as a small, inspectable Swift codebase. It connects directly from your Mac to the mail servers you configure. There is no Papurus account, relay server, analytics backend, or cloud mailbox copy operated by this project.

The app is designed around a few firm principles:

- **Direct access:** your Mac speaks to your IMAP and SMTP hosts over TLS.
- **Local control:** account metadata stays in Application Support and secrets stay in the macOS Keychain.
- **No required account system:** Papurus Mail does not ask you to create a Papurus login.
- **Native feel:** SwiftUI, macOS Keychain integration, Dock unread badge, keyboard shortcuts, pull-to-refresh, and configurable appearance.
- **Optional AI:** message summaries are disabled until you configure your own OpenAI-compatible endpoint and key.
- **Readable implementation:** the IMAP, SMTP, MIME, account, and settings logic are ordinary Swift files that can be audited without reverse engineering a large framework.

## Current feature set

### Mail accounts

- Multiple IMAP accounts
- Unified Inbox and Starred views, plus quick access to account Drafts folders
- Per-account Inbox, Archive, Drafts, Sent, Spam, Trash, and custom folder listing
- Provider presets for Gmail, iCloud, Fastmail, Outlook, Yahoo, Zoho, and custom domains
- IMAP normally uses port `993`; SMTP normally uses implicit TLS on port `465`
- Account enable/disable support
- App-password oriented sign-in flow
- Account configuration migration from the app's earlier internal bundle names

### Reading and organizing

- Message list with unread and flagged states
- Search across the locally fetched message list
- Plain-text rendering of plain-text and HTML mail, with clickable links preserved
- Reply, Reply All, Forward, and new-message composition
- Incoming attachment listing and save-as support
- Archive, spam, move-to-folder, and delete actions
- Permanent deletion uses single-message UID expunge where available and avoids a bare mailbox-wide expunge fallback
- Automatic refresh interval configuration
- Manual pull-to-refresh
- Unread count in the Dock icon
- Local notifications for newly arriving unread inbox mail

### Composition and sending

- SMTP sending over implicit TLS
- Plain LOGIN and AUTH PLAIN authentication support
- To, Cc, Bcc, subject, and body fields
- Attachment sending with multipart MIME encoding
- HTML email generation from the composed text
- Reply, Reply All, and Forward prefill from the selected message
- Forwarded messages carry already-loaded attachments

### AI summaries

- Optional per-message summaries
- Supports OpenAI-compatible chat-completions endpoints
- Built-in endpoint presets for OpenAI, OpenRouter, Groq, and a local Ollama server
- Summary styles include concise/bullet-oriented output selected in Settings
- API keys are stored in the macOS Keychain, not in plain account files
- No summarization traffic occurs until the user configures and saves an endpoint and key

### Appearance and interaction

- System, light, and dark appearance modes
- Compact or comfortable message list density
- Adjustable reader text size
- Adjustable glass/translucency treatment
- Animated ASCII-gradient backdrop with several shapes and palettes
- Backdrop brightness/intensity controls
- Native settings window and keyboard shortcut reference

## Important limitations

Papurus Mail is useful, but it is not yet a full replacement for mature clients such as Apple Mail or Thunderbird.

Current limitations include:

- No rich HTML rendering; HTML mail is converted to readable text
- No conversation threading model
- No OAuth sign-in flow; some providers may require app passwords or may not permit password-based IMAP
- No local full-text index or offline-first mail database
- No IMAP IDLE push implementation; refresh is manual or timer-based
- No notarized release artifact in this repository
- macOS 26 or newer is required

These are deliberate transparency notes, not hidden caveats. Contributions that address them should preserve the project's local-first and auditable design.

## Privacy model

| Data | Where it goes |
| --- | --- |
| IMAP/SMTP hostnames, ports, usernames, display names, signatures | Stored locally in `~/Library/Application Support/Papurus Mail/accounts.json` |
| IMAP/SMTP passwords | Stored in the macOS Keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` |
| AI endpoint URL and model choice | Stored locally in user defaults |
| AI API key | Stored in the macOS Keychain |
| Mail contents | Fetched directly from the configured IMAP server and held for the app's runtime use; no project-operated server receives them |
| Summary input | Sent only to the AI endpoint explicitly configured by the user, only when summarization is invoked/tested |
| Telemetry/analytics | None implemented |

### Network traffic

Papurus Mail can make these kinds of network connections:

1. **IMAP over TLS** to the host and port configured for each account.
2. **SMTP over implicit TLS** to the host and port configured for sending.
3. **AI chat-completions requests** to an endpoint explicitly configured in Settings.

The app does not include a project analytics endpoint, crash-reporting endpoint, update service, account server, or mail relay.

## Security notes

- Passwords and AI keys are Keychain items rather than plain-text preferences.
- Keychain entries are marked non-synchronizable and accessible only when the device is unlocked.
- IMAP and SMTP connections are created through `NWConnection` with TLS.
- The account JSON file deliberately does not contain passwords.
- Deleting an account also attempts to remove its stored Keychain secret.
- The bundled web backdrop uses local resources and a non-persistent `WKWebView` data store.
- The build script performs an ad-hoc code signature for local execution. This is not the same as Apple Developer ID signing or notarization.

### Reporting a vulnerability

Please do not open a public issue for a vulnerability that could expose user mail, credentials, or private server details. Use GitHub's private vulnerability reporting/security advisory flow for this repository when available, or contact the maintainer through the profile associated with the repository.

## Requirements

- macOS 26.0 or newer
- Apple silicon or Intel Mac supported by that macOS release
- Xcode Command Line Tools with a macOS 26 SDK
- Swift compiler available through `xcrun`/`swiftc`
- An IMAP/SMTP mailbox. Depending on the provider, you may need an app-specific password.

The build script first looks for:

```text
/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
```

If that SDK is not present, it falls back to the active macOS SDK reported by `xcrun`.

## Build from source

Clone the repository:

```sh
git clone https://github.com/Neonstudio28/papyrus.git
cd papyrus
```

Build the app bundle:

```sh
./scripts/build-app.sh
```

The script creates:

```text
build/Papurus Mail.app
```

Run it directly:

```sh
open "build/Papurus Mail.app"
```

Or run the executable with demo data enabled:

```sh
PAPURUS_DEMO=1 "build/Papurus Mail.app/Contents/MacOS/Papurus"
```

Demo mode uses fictional example data and is intended for design review and screenshots. It does not connect to a real mailbox.

### Debug build

```sh
./scripts/build-app.sh debug
```

### Custom SDK override

```sh
CORVID_SDK="$(xcrun --sdk macosx --show-sdk-path)" ./scripts/build-app.sh
```

The environment variable still uses the legacy `CORVID_SDK` name; this is an internal compatibility detail rather than a separate product dependency.

## Repository layout

```text
Sources/Corvid/
  App/                 Application entry point and menu commands
  Core/                Mail model, account storage, preferences, Keychain, demo data
  Net/                 IMAP, SMTP, TLS connection, MIME parsing, summarization
  UI/                  SwiftUI windows, panes, settings, composer, theme, icons
  Vendor/AlertToast/   Vendored toast UI dependency and license

Resources/
  fonts/               Bundled font files and their OFL licenses
  icons/               Lucide source icons and license
  web/                 Local animated backdrop resources
  BrandLogo.png        Papurus sun brand artwork
  Papurus.icns         macOS application icon
  Info.plist           Bundle metadata

scripts/
  build-app.sh         Direct swiftc app-bundle build script
  svg-to-swift.py      Regenerates Swift icon path data from bundled SVGs
```

A note on naming: some internal module, folder, keychain-migration, and dispatch identifiers still contain the historical `Corvid` or `Palm` names. They are compatibility artifacts in the current codebase, not additional products or external services.

## Development guide

### Architecture overview

- `PalmApp` creates the shared `MailModel` and `Preferences` objects.
- `MailModel` coordinates accounts, folders, message state, refresh, deletion, movement, composition, and summaries.
- `MailService` is the boundary between app state and protocol clients.
- `IMAPClient` implements the needed subset of IMAP directly over a TLS connection.
- `SMTPClient` implements authentication, message construction, and sending.
- `MIME` handles multipart parsing, decoding, and HTML-to-text conversion.
- `AccountStore` persists non-secret account metadata as JSON.
- `Keychain` wraps macOS Keychain reads, writes, deletes, and legacy service migration.
- `Preferences` stores non-secret user preferences and AI endpoint configuration.
- `GradientASCIIView` hosts the local decorative backdrop web resources.

### Design expectations for contributions

- Prefer small, inspectable Swift types over hidden abstraction layers.
- Keep credentials out of logs, files, and errors.
- Do not add analytics or remote telemetry.
- Do not add a required backend service.
- Preserve direct IMAP/SMTP operation.
- Preserve safe deletion behavior; never fall back to an operation that can expunge unrelated messages.
- Keep third-party dependencies minimal and include their licenses.
- Treat HTML rendering, OAuth, attachments, and offline indexing as security-sensitive features requiring careful design.

### Regenerating icon path data

```sh
python3 scripts/svg-to-swift.py
```

The generated output is `Sources/Corvid/UI/LucidePaths.swift`.

## Roadmap ideas

The following are natural next steps, but they are not promised delivery commitments:

- OAuth2 browser-based authorization where providers require it
- Rich HTML message display with strict content isolation
- Conversation threading
- Offline message database and local full-text search
- IMAP IDLE or another efficient server-update mechanism
- Developer ID signing and notarization for release builds
- Expanded test coverage for protocol parsing and MIME edge cases

## FAQ

### Does Papurus Mail run a server?

No. The repository contains a client app only. There is no Papurus-operated mail backend.

### Does it work with Gmail or Outlook?

It can connect to providers that permit IMAP/SMTP password or app-password authentication. Provider policy changes matter here: some accounts may require OAuth, which is not implemented yet.

### Is my password in `accounts.json`?

No. Passwords are stored in the macOS Keychain. The JSON file stores non-secret account configuration.

### Does the AI feature send my whole inbox anywhere?

No. Summaries are optional and message-specific. Content is sent only to the endpoint you configure when you request or test summarization. Using a local Ollama endpoint keeps that traffic on your machine/network.

### Is the app signed and notarized?

Source builds are ad-hoc signed so they can run locally. They are not automatically Developer ID signed or notarized.

### Why does the repository name differ from some internal identifiers?

The public repository is named `papyrus`; the shipped app presentation uses the Papurus Mail brand. Older internal names remain in a few compatibility identifiers and are documented above for transparency.

## License

Papurus Mail is released under the [MIT License](LICENSE).

Third-party components and artwork notices are listed in [NOTICE](NOTICE). Bundled licenses are included beside the relevant resources where applicable.

## Project status

This is an early open-source release of a working native client. Expect sharp edges, especially around provider-specific authentication, attachments, HTML rendering, and offline behavior. The protocol and privacy-sensitive parts are intentionally small enough to audit.
