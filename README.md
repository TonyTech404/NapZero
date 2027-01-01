<img src="docs/icon.svg" width="96" alt="Siesta app icon: a pink sun with its eyes closed">

# Siesta

[![CI](https://github.com/TonyTech404/Siesta/actions/workflows/ci.yml/badge.svg)](https://github.com/TonyTech404/Siesta/actions/workflows/ci.yml)

An Apple Watch nap alarm for people on a break. Your minutes count from when you fall asleep, and there is always a latest wake time that the alarm is not allowed to pass.

![Six Siesta screens: setting a nap, resting, the alarm and the result on Apple Watch, then the welcome and history screens on iPhone](docs/design/screens.png)

> **Status: working prototype.** It runs on a real Apple Watch and iPhone, and both alarms rang in a first short test. On recordings from a sleep lab, its alarm was typically 2.5 minutes off at bedtime. No real nap has been tested yet, so sleep detection is unproven. [What is left to test](docs/TESTING.md)

## The problem

A 20-minute timer measures time lying down, not time asleep. Healthy adults take [about 12 minutes](docs/RESEARCH.md#3-nap-science) on average to fall asleep in daytime sleep tests, which can leave only 8 minutes of sleep. On a break you can't just set a longer timer, because you have to be back.

## The hard part

Apple gives a smart alarm app [30 minutes of background time](https://developer.apple.com/documentation/watchkit/using-extended-runtime-sessions) at most. Watching from the moment you lie down leaves about 10 minutes to fall asleep before a 20-minute nap no longer fits.

Siesta starts watching **later** instead. The watch records motion by itself from the start, and the 30 minutes begin just before the alarm could first be due. The app then reads the recording and works out when you fell asleep.

| 20-minute nap | Watch from the start | Start watching later |
|---|---|---|
| Time allowed to fall asleep | About 10 min | About 27 min |
| Live sensors | Throughout | 30 min at most |

This depends on the recording being there when the app asks for it, which is the first thing to test on a real watch. [Full design and fallbacks](docs/ARCHITECTURE.md)

## Three alarms

A nap app that fails to wake you is worse than none, so reliability comes before accuracy.

| Alarm | Rings | Covers |
|---|---|---|
| Watch smart alarm | When your nap is done | Normal use |
| Watch notification | 1 minute after the latest wake time | The app crashing |
| iPhone alarm (AlarmKit) | 2 minutes after the latest wake time | The watch dying or coming off |

- Both backups are set when you tap Start. Only you can cancel them, never a crash.
- The app says a backup is on only after the system confirms it.
- If it can't tell whether you slept, it says so and rings at the latest wake time.

## Built with

Swift, SwiftUI and Swift concurrency with strict checking. WatchKit extended runtime sessions, Core Motion, AlarmKit, WidgetKit, App Intents, Swift Charts, StoreKit 2 and WatchConnectivity. No third-party code, no backend, no accounts and no tracking. [Privacy policy](docs/PRIVACY.md)

```
Packages/NapCore/   Alarm rules, sleep detection and nap logs. No UI, sensors or clock
WatchApp/           Watch screens, motion, main alarm and watch backup
WatchWidgets/       Watch face button and Control Center button
WatchShared/        Code the watch app and its widgets share
PhoneApp/           iPhone backup alarm, nap history, nap advice, trends and saved breaks
Shared/             Colors and the break bar, used by both apps
WatchTests/         Runs the real nap code against stand-in alarms
StoreTests/         Purchase tests that run on the Mac
project.yml         Generates the Xcode project
```

Detection is a plain function: motion in, estimate out. Time and data are always passed in, so a recorded nap can be replayed as a test on the Mac.

## Run it

You need a Mac with Xcode 26 or later (Xcode 27 for a watch on watchOS 27) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen
open Siesta.xcodeproj
```

Choose the **Siesta** scheme and an iPhone simulator paired with an Apple Watch. To use your own devices, follow [trying it on real devices](docs/FIRST-NAP.md).

Run the tests:

```bash
swift test --package-path Packages/NapCore
```

If that can't find Xcode, run `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` first.

Check the code style:

```bash
xcrun swift-format lint --strict --recursive PhoneApp WatchApp WatchShared WatchWidgets Shared StoreTests Packages
```

## Documents

| Read this | For |
|---|---|
| [Architecture](docs/ARCHITECTURE.md) | How it works within the 30-minute limit |
| [Design](docs/DESIGN.md) | The break bar, colors and which Apple features fit |
| [Research](docs/RESEARCH.md) | Apple's limits and nap science, with sources |
| [Testing](docs/TESTING.md) | Results so far and the experiments that need a real watch |
| [Roadmap](docs/ROADMAP.md) | Phases and the decision at the end of each |

## Good to know

Siesta estimates sleep from wrist movement. It is not a medical device, and lying still while awake can look like sleep.

© 2027 Mark Anthony Hernandez. All rights reserved. You are welcome to read the code, but it has no open-source license.
