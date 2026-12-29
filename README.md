# DocPickerRoot

Force iOS document pickers and the Files app to open at the **"On My iPhone" (`我的 iPhone`)** root directory instead of restoring the last visited folder.

Built for **RootHide** (iOS 15.0 – 16.x, `arm64` / `arm64e` New ABI with PAC-authenticated `__cfstring`).

## Features

- Redirects `DOCConfiguration`, `DOCUserInterfaceState`, and `DOCUserInterfaceStateStore` to `com.apple.FileProvider.LocalStorage` ("On My iPhone" root) when opening document pickers or the Files app.
- Scoped via `DocPickerRoot.plist` to:
  - `com.apple.DocumentsApp` (Files)
  - `com.apple.DocumentManagerUICore.Service`
  - `com.apple.DocumentManager.Service`
- Compiled on macOS with Apple Xcode `arm64e` New ABI (`0x80000000`) and verified PAC-bound `__cfstring` `isa` pointers.

## Requirements

- Jailbroken iOS 15.0 – 16.x device running **RootHide**
- `mobilesubstrate` (`>= 0.9.5000`)

## Installation

1. Download the `.deb` package from [Releases](https://github.com/unfly93/DocPickerRoot/releases).
2. Install it via Sileo / Zebra / Filza (or `dpkg -i` over SSH) in your RootHide environment.
3. Respring or relaunch the Files app.

## Building from Source

Requires macOS with Xcode and [roothide/theos](https://github.com/roothide/theos):

```bash
export THEOS=~/theos
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
```

CI builds run automatically on `macos-15` via [build.yml](.github/workflows/build.yml) and verify the `arm64e` New ABI Mach-O header and `__cfstring` PAC authentication.
