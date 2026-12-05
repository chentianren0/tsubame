# Tsubame

A network speed test app for iPhone, iPad and Mac.

Tsubame measures download and upload speed, latency and responsiveness, against Apple's test servers or a server you add, and shows every reading behind each number. It runs on iOS 27, iPadOS 27 and macOS 27. It has not been released yet; the first release is nearly finished. What it does is set out in [docs/SPEC.md](docs/SPEC.md).

## Building and testing

Open `Tsubame.xcodeproj` in Xcode 27.3 or later and run the Tsubame scheme. To run it on a device or on the Mac, choose your own team in the target's Signing & Capabilities.

The engine is a Swift package, `TsubameEngine`, with its own tests:

```
swift test --package-path TsubameEngine
```

The app's unit tests run on the Mac:

```
xcodebuild test -project Tsubame.xcodeproj -scheme Tsubame -destination 'platform=macOS' -only-testing:TsubameTests
```

## Privacy

Tsubame collects no data. Its privacy policy is [docs/privacy/PRIVACY.md](docs/privacy/PRIVACY.md), the same text the app shows.

## Reporting a problem

Open an issue at [github.com/chentianren0/tsubame/issues](https://github.com/chentianren0/tsubame/issues), with your device, its system version and what happened.

## Licence

Tsubame is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. See [LICENSE](LICENSE).
