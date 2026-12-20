# CleanOrbit

[Español](./README.md)

CleanOrbit is a free, open source storage cleaner for macOS. It shows what is taking up space on your disk, explains what each item is for and helps you delete what you don't need. It is aimed mainly at Macs with 256 or 512 GB. It has no subscription or telemetry and leaves nothing running in the background.

Its only internet connection is to let you know about new versions: when it opens, it checks the list of releases on GitHub. It sends none of your data, although GitHub sees your IP address, as any website you visit does. It doesn't download or install anything, and you can turn the check off in CleanOrbit's Settings (⌘,).

## Download

Version 0.1.0 is an alpha. It works, but few people have tested it and it may have bugs. Back up your Mac before using it, and check the list before you clean.

1. Download `CleanOrbit-0.1.0.dmg` from [Releases](https://github.com/MainLake/CleanOrbit/releases).
2. Open it and drag CleanOrbit to Applications.
3. Open the app and follow the welcome to turn on Full Disk Access. Without it, macOS hides some folders.

It needs macOS 14 (Sonoma) or later and runs on Apple Silicon and Intel Macs. The app is signed and notarized by Apple.

If something goes wrong, [report it here](https://github.com/MainLake/CleanOrbit/issues/new/choose).

## What it does

- Quick clean looks for files that apps create again: caches, old logs and crash reports. It also shows what is in the Trash.
- Deep clean adds browsers (you stay signed in), installers and files forgotten in Downloads, and caches and projects from developer tools.
- Free up space uses the same scan and asks about one group of files at a time, largest first. At the end it compares your free space before and after.
- Disk map shows how much space each folder takes up and lets you move items to the Trash, one at a time.
- Applications uninstalls apps along with their data, removes terminal programs with their commands and startup items, and finds leftovers from apps you already deleted.
- History keeps a record of each cleanup on your Mac and can put files back as long as they are still in the Trash.

The first time you open it, a three-page welcome explains how it works and how to turn on Full Disk Access. You can see it again from the Help menu.

## What happens to your files

Anything you clean goes to the Trash. Deleting it for good needs a separate confirmation. Photos, videos and documents are never selected for you, and simulation mode works out the result without moving any files.

`SystemPathGuard` blocks macOS, passwords and internal app data before anything is deleted. Your documents can only be removed one at a time, with confirmation. CleanOrbit also skips the data of any app that is open and iCloud files that haven't been downloaded. Sizes are based on the blocks each file takes up in APFS.

## Languages

The app is available in Spanish, English, Brazilian Portuguese, French, German and Italian. It follows your Mac's language. To choose a different one, open CleanOrbit's Settings (⌘,).

If a translation sounds wrong, [`CONTRIBUTING.md`](./CONTRIBUTING.md) (in Spanish) explains how to fix it.

## Building

You need macOS 14 (Sonoma) or later and Xcode 16 or later, with Swift 6.

```bash
# Run the tests
swift test

# Open the project in Xcode
open Package.swift

# Create ./build/CleanOrbit.app
./Scripts/build-app.sh
```

If you run the project from Xcode, the app always appears in Spanish, because the script adds the translations when it creates `CleanOrbit.app`. Without a signing certificate, every build loses Full Disk Access and you have to turn it on again.

## Code

It is written in Swift 6 with strict concurrency and SwiftUI, with no external dependencies. There are four modules: `OrbitDomain` (business rules), `OrbitInfrastructure` (disk and system), `OrbitUI` (interface) and `CleanOrbitApp`, which connects the other three.

The architecture and safety rules are in [`CONTRACT.md`](./CONTRACT.md), and [`CONTRIBUTING.md`](./CONTRIBUTING.md) explains how to add a cleaning rule. Both are in Spanish.

## License

[MIT](./LICENSE)
