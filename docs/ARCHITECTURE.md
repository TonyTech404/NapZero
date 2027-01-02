# Siesta architecture

Status: built as a test app. It works in the simulator, but the main design still depends on experiment E1 in [TESTING.md](TESTING.md).

## The problem that shapes everything

Apple gives a smart alarm app 30 minutes of background time. If we spend it from the moment you lie down, a 20-minute nap leaves only 10 minutes to fall asleep. The average is about 12.

## The idea: start watching later

We don't need to know that you fell asleep at the moment it happens. We only need to know before the alarm is due, and the alarm can't be due before the nap length has passed.

So the watch records motion by itself from the start, and our 30 minutes begin just before the earliest possible alarm.

**Example: a 20-minute nap, started at 12:30**

| Time | What happens |
|---|---|
| 12:30 | You tap Start. Motion recording begins. All alarms are set. The app goes to sleep |
| 12:42 | You fall asleep. Nothing needs to notice yet |
| 12:48 | The session starts. Siesta reads the recorded motion, then watches live |
| About 12:50 | It has enough evidence to place sleep onset near 12:42 |
| 1:02 | The alarm fires, 20 minutes after onset |
| 1:17 | If no sleep was found, the latest possible alarm fires here |

| | Watch from the start | Start watching later |
|---|---|---|
| Time allowed to fall asleep, 20-minute nap | About 10 min | About 27 min |
| Longest nap possible | Under 30 min | No practical limit |
| Battery | Live sensors throughout | Live sensors for 30 min at most |
| Depends on | Live motion only | Recorded motion being there when we ask |

### Alarm rules

With start time `T`, nap length `N`, detected onset `O` and wake deadline `D`:

- Session start: `S = T + N − 2 min`
- Alarm: the earliest of `O + N`, `D` and `S + 29 min`
- If `D` comes before `T + N`, skip detection and wake at `D`. Move the session start to 2 minutes before `D`, or to now if that is sooner.
- The latest wake time is known at the start and always shown.

`D` is the Back by time minus the time to get up (5 minutes by default).

## If E1 fails

In order of preference:

1. **Shift the window part-way.** Start the session about 5 minutes in, using live motion only. A 20-minute nap then allows about 14 minutes to fall asleep. If you were asleep before it started, onset could be wrong by up to 5 minutes.
2. **Watch from the start and default to 10-minute naps.** This allows about 20 minutes to fall asleep and suits the nap research.
3. **Use a workout session**, as some nap apps do. It removes the limit, but it can affect Activity rings, risks App Store rejection and records a workout that never happened. Last resort only.

## Three alarms that don't depend on each other

| Layer | Fires at | Protects against |
|---|---|---|
| 1. Watch smart alarm | The calculated wake time | Normal use |
| 2. Watch notification | 1 minute after the latest wake time | Our app crashing |
| 3. iPhone AlarmKit alarm | 2 minutes after the latest wake time | The watch dying or coming off |

- Layers 2 and 3 are set when you tap Start, never later.
- Only the user can cancel them, by stopping the alarm or tapping I'm awake. If the app crashes, or the alarm rings until Apple's time limit, both stay on.
- Opening the app again doesn't count as being awake. If an alarm should have rung by then, the app asks "Are you up?" and leaves the backups alone until the user answers.
- Stopping the watch alarm cancels both. The watch keeps the cancel message until the iPhone app answers, and sends it again when the iPhone is back. A queued message that only arrived doesn't count, because the iPhone app may not read it until it is opened. If it can't arrive in time, the iPhone rings. An extra alarm is better than a missed one.
- If a layer can't be set, the start screen says so: "iPhone backup off".
- The 5-minute get-up buffer covers these delays, so even layer 3 fires before the Back by time.

## Detection

A plain function: motion in, estimate out.

1. Split motion into 30-second blocks.
2. Score each block on movement, change of wrist position and steady breathing-like motion.
3. Find the first long run of sleep-like blocks, starting with 5 minutes and allowing one brief movement.
4. Onset is **5 minutes after** that run began, because people lie still for a while before they fall asleep.
5. Return the onset, a confidence level and the evidence.

- **The 5 minutes come from a sleep lab.** Counting from the first still moment made half the alarms more than 5 minutes early. See [the lab test](RESEARCH.md#testing-our-detection-on-sleep-lab-data).
- **No gyroscope.** The recorder only stores accelerometer data, and Apple's algorithm doesn't need more.
- **No heart rate in version 1.** So first launch has no Health permission prompt. Only nap advice asks for Health, when the user switches it on.
- **Missing data is an answer.** With too little data, the result is "unknown" and the latest wake time applies.
- **Replaceable.** A Core ML model could later implement the same function.

All thresholds are experimental, and the app always says "about".

### Two separate states

One big state machine would mix up two different questions, so they are kept apart:

- **Session state:** idle, armed, watching, alarming, finished, interrupted.
- **Sleep estimate:** recalculated from the data each time, never stored as a state.

This way a detection bug can't block an alarm, and any real nap can be replayed as a test.

## Code layout

```
Siesta/
  Packages/NapCore/     Detection, alarm rules, nap model. No UI, no sensors.
  WatchApp/             Screens, motion, smart alarm, watch notification
  WatchWidgets/         Watch face button and Control Center button
  WatchShared/          What the watch app and its widgets both need
  PhoneApp/             Backup alarm, nap history, nap advice, Pro
  Shared/               Colors and the break bar
  WatchTests/           Nap and alarm tests, run in a watch simulator
  StoreTests/           Purchase tests, run on the Mac
  project.yml           Generates Siesta.xcodeproj
  docs/
```

- **NapCore** has no Apple hardware dependencies, so its tests run on the Mac in seconds. Time is passed in, never read from the system clock.
- **Storage:** one JSON file per nap, sent to the iPhone through WatchConnectivity. The nap in progress is saved at every event, so a relaunch can pick it up. The history screens read these files directly, without a database.
- **Everything a nap asks of the system goes through `NapSystem`:** the alarm session, both backups, its log files and the watch face. Tests replace it, so they run the real nap code without real alarms and can't reach a real nap.
- **No third-party code.**

## Watch face, Siri and the Action button

- **Starting a nap always opens the app**, because watchOS only accepts an alarm session from an app on screen. If the app doesn't get there within 5 seconds, no nap starts and the user is told so.
- **A running nap is never replaced.** The app loads any saved nap before it accepts a start from Siri or a button, and then answers with that nap's alarm time.
- **The watch face only displays.** The app writes one small value, the alarm time, to a shared App Group. The face reads it and goes back to "Set up a nap" by itself once the time has passed. No alarm depends on it.

## Saved breaks

The iPhone sends the list with `updateApplicationContext`, which always delivers the latest version. Alarms never travel this way. An empty or missing list changes nothing about a nap.

## Nap advice

Part of Pro. After a short sleep, the iPhone suggests a nap that fits the user's break. It never starts a nap and never changes an alarm.

**The rule:** sleep decides whether to suggest a nap, and the break decides how long. The reasons are in [RESEARCH.md](RESEARCH.md#a-nap-after-a-short-sleep).

| Sleep in the past 24 hours | Break | Suggestion |
|---|---|---|
| 7 hours or more | Any | None |
| Less | 75 min or more | 30 min |
| Less | 40 to 70 min | 20 min |
| Less | 20 to 35 min | 10 min |
| Less | Shorter | None, too short to fall asleep |

- **All sleep counts, not just the night,** so it also works after a night shift. Sleep recorded twice by two apps counts once.
- **It goes quiet** after a nap, and 17 hours after waking. Later than that, a full night starts to slip out of the 24 hours and would look short.
- **Health is optional.** The user can type the hours in, and the newest answer wins.
- **The iPhone does the thinking.** The watch only gets the hours, the nap length and when the advice runs out, with `updateApplicationContext`. It shows one line and one button that fills in the length.
- **One reminder at most,** 5 minutes before the break. It never shows sleep hours, because others can read a lock screen.

How the app learns about new sleep:

1. Health wakes it, through an observer query with background delivery. Apple doesn't promise how soon.
2. Health is encrypted while the iPhone is locked, so that first look can fail. The app then asks iOS for another look 30 minutes later, and always for one an hour before the break.
3. Opening the app always checks.

If the user switches off Background App Refresh, the screen says so. None of this can be tested in the simulator. See [TESTING.md](TESTING.md#nap-advice).

## Purchases

StoreKit 2 with one non-consumable product and no server. Pro lives only on the iPhone. The watch doesn't know about it, so a purchase problem can't affect an alarm.

Two things we found while testing:

- **Right after buying, Apple's list of purchases can be about 0.4 seconds behind.** Checking only the list left Pro locked. The app now goes by the purchase itself.
- **Refunds and late approvals only arrive when the app asks.** So it asks each time it opens. A failed check never locks Pro.

The purchase tests run on the Mac, because the StoreKit test store doesn't work from the command line on iOS 26.5 and 27.3 simulators ([reports](https://developer.apple.com/forums/thread/826971)).

## Minimum versions

**watchOS 26 and iOS 26.** AlarmKit needs iOS 26, and the iPhone backup is part of the promise. Supporting older versions would mean a weaker alarm for some users.

## Privacy

What users are told is in [PRIVACY.md](PRIVACY.md). The iPhone app shows that same file.

- The test app keeps each nap's motion data on both devices, so naps can be replayed. Version 1.0 should delete it once the nap is scored and keep only the summary.
- **Naps stay out of backups.** Logs, and the folders where Apple's WatchConnectivity keeps its messages, are marked with `isExcludedFromBackup`. Apple calls this [guidance, not a guarantee](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup), and saving a file can clear the mark, so it is set after every save. The price: a new iPhone starts without old naps.
- Each app and the watch face extension has a privacy manifest. Apple refuses uploads without one. They say that nothing is collected, and why the app uses settings storage, file dates and the uptime clock.
- Sleep hours from Health stay in the iPhone's memory and are never written to the app's files. Hours typed in go to the caches folder, which iCloud doesn't back up. The watch gets the rounded hours and doesn't save them, but Apple's own WatchConnectivity keeps its latest message on both devices.
- No network requests of our own.
- No iCloud sync, because Apple bans storing personal health information there.
