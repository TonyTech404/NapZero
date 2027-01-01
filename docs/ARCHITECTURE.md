# NapZero architecture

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
| 12:48 | The session starts. NapZero reads the recorded motion, then watches live |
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
- Stopping the watch alarm cancels both. If the cancel message can't reach the iPhone, the iPhone rings. An extra alarm is better than a missed one.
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
- **No heart rate in version 1.** That also removes the Health permission prompt from first launch.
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
NapZero/
  Packages/NapCore/     Detection, alarm rules, nap model. No UI, no sensors.
  WatchApp/             Screens, motion, smart alarm, watch notification
  PhoneApp/             Backup alarm, received logs
  project.yml           Generates NapZero.xcodeproj
  docs/
```

- **NapCore** has no Apple hardware dependencies, so its tests run on the Mac in seconds. Time is passed in, never read from the system clock.
- **Storage:** one JSON file per nap, sent to the iPhone through WatchConnectivity. The nap in progress is saved at every event, so a relaunch can pick it up. SwiftData can wait until there is a history screen.
- **No third-party code.**

## Minimum versions

**watchOS 26 and iOS 26.** AlarmKit needs iOS 26, and the iPhone backup is part of the promise. Supporting older versions would mean a weaker alarm for some users.

## Privacy

- Motion data stays on the watch and is deleted after the nap is scored, except in the test app, which keeps it so naps can be replayed.
- Only nap summaries are kept.
- No network requests of our own.
- No iCloud sync, because Apple bans storing personal health information there.
