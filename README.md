# ios-gocryptfs-vault

iOS app that creates and opens gocryptfs vaults, with the keys kept on the device.

## Features

- **Three places**: inside the app, any Files provider folder (iCloud Drive, On My iPhone, ...), or a WebDAV server.
- **Make or add**: create a new vault, or add an existing folder made with `gocryptfs -init`.
- **Browse**: open, share / save, rename, delete; import files or up to 50 photos and videos at once.
- **Lock**: one tap drops the keys. Server passwords live in the Keychain.

## Vault format

- gocryptfs config version 2, scrypt key derivation
- AES-GCM file content, EME encrypted names, per-directory IV
- supported flags: HKDF, GCMIV128, DirIV, EMENames, LongNames, Raw64
- not supported: PlaintextNames, AESSIV, FIDO2, XChaCha20Poly1305

Vaults made here open with desktop `gocryptfs` and the other way round.

## Build

GitHub Actions builds an unsigned `ios-gocryptfs-vault.ipa` on every push (`Kit/build.sh`, no Xcode project). After a successful build on `main`, the older `.ipa` files are deleted. It uses the newest Xcode on the `macos-26-intel` runner; the app runs on iOS 16 and later.

    gh workflow run build.yml -f runner=xcode-27
    gh run watch
    gh run download -n ios-gocryptfs-vault-ipa

Locally on macOS with Xcode, output in `build/`:

    git clone --recurse-submodules https://github.com/x8hq/ios-gocryptfs-vault
    cd ios-gocryptfs-vault
    sh Kit/build.sh

## Install

Sideload with iloader (Import IPA) or SideStore. Free Apple ID: 3 apps, 7 day signing.

## Test

    swift test

Tests the vault code on Linux or macOS, also against a vault made by `gocryptfs` itself. GitHub Actions runs it on every pull request.

## Layout

    Sources/app/        app start, model, saved vaults, Keychain
    Sources/views/      screens
    Sources/vault/      gocryptfs format, and the stores: app, files, WebDAV
    Tests/              tests of Sources/vault
    Package.swift       only for `swift test`
    Kit/                shared theme, UI parts, fonts, build script and workflow (submodule, x8hq/ios-app-kit)
    Assets.xcassets/    app icon (light, dark, tinted)
    Info.plist          app manifest
    .github/workflows/  build and test

## Credits

- Vault format: gocryptfs (Jakob Unterwurzacher, MIT).
- Fonts: Space Mono (SIL OFL 1.1), Font Awesome 6 Free Solid (SIL OFL 1.1).

## License

MIT, see [LICENSE](LICENSE). Bundled fonts keep their own license (SIL OFL 1.1, see [OFL.txt](https://github.com/x8hq/ios-app-kit/blob/main/Fonts/OFL.txt)).
