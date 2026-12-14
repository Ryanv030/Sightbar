# Contributing to Sightbar

A widget can start as a small [JSON design](WIDGETS.md). Try an example in Studio before adding native code. For bugs, share reproducible steps, your macOS and Sightbar versions, the expected result and the result you saw. Use synthetic data. Follow [Security](SECURITY.md) for sensitive reports.

## Local checks

Use macOS 27 or newer with the macOS 27 SDK. The project compiles directly with `xcrun swiftc`. Run these from the project directory.

```sh
./build.sh test
./build.sh smoke
./build.sh
open "Sightbar Dev.app"
```

Tests cover widget validation, shortcuts and selection, pin order, integration permissions, Focus, Bluetooth parsing, fan formats and presets, local cache readers, T3 counts and isolated fixtures for the earlier provider experiment. Smoke tests the clipboard handoff with an isolated pasteboard, synthetic replies and temporary settings. Neither test requires a provider login. The GitHub workflow also builds the bundle on a hosted Mac. Compiling on an earlier SDK does not establish runtime support for an earlier macOS version.

Ordinary builds produce `Sightbar Dev.app` with a separate bundle identifier, preferences and Accessibility identity. To build into a separate directory, use `APP_OUTPUT=".build/stage/Sightbar Dev.app" ./build.sh`. Quit an older copy before launching another one. Save any in-memory drafts before quitting. macOS may ask you to reapprove Accessibility for a changed build.

### Optional provider checks

The distributed app compiles only `Sources/*.swift`. The earlier sign-in and generation experiments live under `Experiments/` and are excluded from the app. The optional commands below are for testing those experiments.

- `./build.sh smoke --local` starts Ollama and asks the first installed local model for two sample designs. Check the output as well as validation.
- `./build.sh smoke --codex` initializes the signed standalone Codex CLI with a temporary home and a dummy credential. It does not submit a turn.

## Pull requests

Keep each change focused. Explain the user-visible behavior and the checks you ran. Include fixture coverage for changed parsers and permission states. Review both the badge and the panel, including Tab, Shift–Tab, Return and Escape. For actions affecting other apps or devices, test with explicit consent and provide a clear failure state.

New sources of private data should default to off. Follow the [integration pattern](WIDGETS.md#adding-a-data-source) and update the [privacy inventory](PRIVACY.md). Use fabricated examples and review screenshots for identifying details. Never commit credentials, device dumps, personal databases, compiled apps or signing material.

Contributions are provided under the project’s [MIT license](LICENSE). Preserve notices for third-party code and explain any new dependencies.

## Signed releases

Use the release Mac with an Apple silicon CPU, the Developer ID Application signing identity and a validated Keychain profile for `notarytool`. Keep the bundle identifier and signing team consistent across releases so macOS can recognize updates. Use the same release checkout for both commands.

1. Bump both versions in `Info.plist`, update the download links and run the local checks. Set `SIGN_IDENTITY` to the certificate name or fingerprint and `NOTARY_PROFILE` to the Keychain profile name (default `Sightbar`).
2. Run `./release.sh submit` once. The script creates an optimized arm64 app, signs it with the hardened runtime and a secure timestamp, and submits a ZIP to Apple. It saves the submission ID under `.build/release-<version>/`. Set `RELEASE_DIR` to use a different staging directory for both commands.
3. Run `./release.sh finish`. Exit code 2 means the submission is still processing. Run **finish** again later. After approval, the script staples the ticket and checks the signature, ticket, Gatekeeper and distribution policy on a fresh extraction.
4. Publish only the verified `Sightbar-<version>-macOS-arm64.zip` and its `.sha256` file from that folder. Target the tested commit with a matching `v<version>` tag. Download the release and verify its checksum.
