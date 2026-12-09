# Contributing

Thanks for taking a look. TodoBar is a small SwiftUI menu bar app; the core
parser and writer live in `TodoBarCore` and are covered by tests.

## Requirements

- macOS 14 or later
- Xcode 16 or later (Swift 6). Accept the license once with
  `sudo xcodebuild -license accept` if the toolchain asks for it.

## Build and test

```sh
swift build
swift test
bash Scripts/build-app.sh
open dist/TodoBar.app
```

`swift test` covers parsing, surgical writes, workspace discovery, concurrent
edits and scaffold generation. `Scripts/build-app.sh` builds a universal
(arm64 + x86_64) app and ad-hoc signs it.

## Demo data and screenshots

`Examples/DemoVault/Tasks` is a fictional vault used for documentation. A
DEBUG build can render the popover into a PNG without opening the menu bar:

```sh
swift build
.build/out/Products/Debug/TodoBar --snapshot \
  Examples/DemoVault/Tasks docs/images/hero.png
```

## Pull requests

- Keep the markdown contract intact; see `docs/FORMAT.md` and
  `docs/WORKSPACE.md`.
- Add or update tests for parser/writer changes.
- Describe the user-visible change and how you verified it (macOS version,
  light/dark mode, English/Turkish UI).
