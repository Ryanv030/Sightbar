# Contributing to Sightbar

A widget can start as a small [JSON design](WIDGETS.md). Try an example in Studio before adding native code. For bugs, share reproducible steps, your macOS and Sightbar versions, the expected result and the result you saw. Use synthetic data. Follow [Security](SECURITY.md) for sensitive reports.

## Local checks

Use macOS 27 or newer with the macOS 27 SDK. The project compiles directly with `xcrun swiftc`. Run these from the project directory.

```sh
./build.sh test
./build.sh smoke
./build.sh
open Sightbar.app
```

Tests cover widget validation, shortcuts and selection, pin order, integration permissions, Focus, Bluetooth parsing, fan formats and presets, local cache readers, T3 counts, OAuth and sign-out. Smoke uses a loopback callback with dummy data. Neither test requires a provider login. The GitHub workflow also builds the bundle on a hosted Mac. Compiling on an earlier SDK does not establish runtime support for an earlier macOS version.

To build into a separate directory, use `APP_OUTPUT=.build/stage/Sightbar.app ./build.sh`. Quit an older copy before launching another one. Save any in-memory drafts before quitting. macOS may ask you to reapprove Accessibility for a changed build.

### Optional provider checks

- `./build.sh smoke --local` starts Ollama and asks the first installed local model for two sample designs. Check the output as well as validation.
- `./build.sh smoke --codex` initializes the signed standalone Codex CLI with a temporary home and a dummy credential. It does not submit a turn.

## Pull requests

Keep each change focused. Explain the user-visible behavior and the checks you ran. Include fixture coverage for changed parsers and permission states. Review both the badge and the panel, including Tab, Shift–Tab, Return and Escape. For actions affecting other apps or devices, test with explicit consent and provide a clear failure state.

New sources of private data should default to off. Follow the [integration pattern](WIDGETS.md#adding-a-data-source) and update the [privacy inventory](PRIVACY.md). Use fabricated examples and review screenshots for identifying details. Never commit credentials, device dumps, personal databases, compiled apps or signing material.

Contributions are provided under the project’s [MIT license](LICENSE). Preserve notices for third-party code and explain any new dependencies.
