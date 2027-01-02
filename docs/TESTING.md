# Siesta testing

## Experiments that need a real Apple Watch

The simulator has no real motion data, haptics or sleep. Run these in order. **E1 and E2 decide whether and how we continue.**

| | Question | How | Pass |
|---|---|---|---|
| **E1** | Is recorded motion there when the session starts, even if you fell asleep? | 10 real naps. Count samples received against 50 per second | At least 95% of expected samples in 9 of 10 naps, ignoring the newest 3 minutes |
| **E2** | Does the watch alarm always fire? | 20 scheduled alarms: screen off, app closed, silent mode, each Focus, Low Power Mode, theater mode | 20 of 20 |
| **E3** | How close is the sleep estimate? | 20 naps compared with the tap check (if E4 works) or your own notes, plus 10 rests where you stay awake | Within 5 minutes in 80% of naps; no more than 3 of 10 rests called sleep |
| **E4** | Can the watch play a faint tap in the background? | Try during a smart alarm session with the screen off | You feel it, and no alarm screen appears |
| **E5** | Does the iPhone backup work? | Ring and cancel with the phone locked, app closed, on silent, and out of range | Rings every time it should. Cancels whenever the phone is in range |
| **E6** | How much battery does a nap use? | 5 naps on one watch, from a noted starting level | 3% or less per nap |

The pass marks are starting targets, not published standards. They can change after the first week of data.

**How long this takes:** at one or two naps a day, E1 and E3 take roughly two to three weeks. E1 alone takes one to two weeks, and the same naps can count towards E3.

### E1 in detail

This matters most, because one developer reported missing samples during sleep. For every nap, log:

- the session's planned and actual start time
- samples received for each minute since Start
- the same query repeated every minute, to see whether late data arrives
- whether the watch had marked you as asleep
- watch model and watchOS version

**Do the first naps with a normal alarm set as well.**

## What real devices have shown

First alarm test on 1 January 2027, on an Apple Watch SE 3 (watchOS 27.2) and an iPhone 16 (iOS 27.2.1). One short test with the user awake, so it proves the parts work, not that they always will.

| Checked | Result |
|---|---|
| Watch alarm with the wrist down | Rang 0.07 seconds after its planned time, with the app no longer active |
| iPhone alarm | Rang |
| Setting both backups at the start | Both confirmed within half a second |
| Faint taps (E4) | All three were felt: two with the app active and one with it inactive. Not tried yet with the app fully in the background, or on someone asleep |
| Recorded motion while awake (E1) | 2,987 of 3,000 samples for the first minute, readable a minute after starting |
| Sending the log to the iPhone | Arrived. The simulator could not show this |

First full-length nap on 2 January 2027, same watch, 30-minute goal. The user stayed awake and walked around for the whole 57 minutes.

| Checked | Result |
|---|---|
| Was walking taken for sleep? | No. The estimate was "awake" from start to end. Even the calmest half minute had 15 seconds of movement, and a still one can have 2 |
| Session that starts later (E2) | Started 1.4 seconds after its planned time |
| Alarm at the latest time, app in the background (E2) | Rang 0.2 seconds after its planned time |
| Recorded motion (E1) | 99 to 100% of the expected samples in all 30 reads |
| Battery (E6) | 5% in 57 minutes, over the 3% target. One nap, and with the wearer moving all the time |

Still unknown: everything about real sleep, including whether the recording is there after falling asleep and how close the estimate is.

## What the simulator has shown

Tested 1 January 2027 on paired Apple Watch SE 3 and iPhone 17 simulators, version 26.5. This proves the logic, not the experience: a simulator has no vibration, no motion recorder and no wrist.

| Checked | Result |
|---|---|
| Pretend nap: sleep at minute 6, 20-minute goal | Rang exactly 20 minutes after sleep began |
| Session that starts later, app in the background (the main design) | Started 0.3 seconds from plan, rang on the second |
| Same, with the app fully closed first | watchOS reopened it by itself. Started 1.2 seconds from plan, rang on the second |
| Alarm with the app in the background | watchOS showed its alarm screen. Its Stop button ended the nap and saved the log |
| Setting and cancelling the iPhone alarm with the iPhone app closed | Both worked |
| iPhone alarm on a locked iPhone | Rang full screen |
| Main alarm crashes (a real bug, now fixed) | Watch backup at exactly 1 minute, iPhone at 2 minutes |
| App closes while ringing, then reopens | Rings again by itself. Backups stay on |
| Ending a nap early during the session | No system warning |
| New screens (1 January): pretend nap, ending early, both questions, warnings, iPhone alarm on a locked iPhone | All worked. The alarm also rang while a watchOS permission question was still open |
| Control Center button, tapped with the app closed | Opened the app and started a nap with the times on the first screen and both backups. A second tap during the nap changed nothing |
| Starting by voice with Siri | **Not testable.** Siri doesn't open on the simulated watch. It runs the same code as the Control Center button |
| Watch restarted in the middle of a nap | The nap, its alarm time and both backups were still there |
| Watch face button | Shows "Alarm by" during a nap, and "Set up a nap" as soon as it ends |
| No link to the iPhone | The watch showed "iPhone backup is off". The main alarm and the watch backup still rang |
| Sending logs to the iPhone | **Not testable.** The simulator [doesn't support file transfers](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferfile(_:metadata:)) |
| Ending a nap while the iPhone is out of reach | **Not testable.** The cancel message waits in a queue that the simulator [doesn't support](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferuserinfo(_:)). Until it arrives, the iPhone keeps its alarm |

### Nap advice

| Checked | Result |
|---|---|
| Health permission | Asks to read Sleep only |
| 5 hours of sleep added in the Health app | "Try a 20 min nap" on the iPhone, and the same on the watch |
| A second record overlapping the first | Counted once: 6 hours, not 11 |
| Typing 8 hours over Health's 6 | "No nap needed", and the line on the watch disappeared. Forgetting it brought the advice back |
| 85-minute break | Changed to 30 minutes on both. One tap on the watch filled it in |
| Reminder | Came on the minute, without sleep hours |
| Without Pro | Locked on the iPhone and gone from the watch. Naps and alarms unchanged |
| Health waking the closed app | **Not testable.** The simulator refuses this for every app |
| The second look before the break | **Not testable.** The simulator never runs background tasks |

Only a real iPhone and watch can show:

- When last night's sleep reaches the app, and if that is before the break. The app keeps the times of its last 30 looks in the background, without sleep hours.
- Whether Apple Watch records daytime sleep after a night shift.

### Found along the way

- **Opening the watch app could silence a ringing iPhone (fixed).** If the app restarted after the iPhone's backup time, it treated the nap as over and cancelled the alarm, although nobody had stopped it. Found by reading the alarm code again, never seen on a watch.
- **Ending a nap early could look like a broken alarm (fixed).** If watchOS answered at once, the app would have warned "Siesta stopped early". Found the same way.
- **The watch app crashed the first time it was opened on watchOS 27.3 (fixed).** The welcome page opened on top of the first screen while that screen was taking over the Digital Crown. Every first opening crashed in the 27.3 simulator and none did in 26.5. The welcome page now comes before the first screen instead of on top of it. New versions should always be tried from a fresh install on the newest watchOS.
- **The iPhone could ring after the user was already up (fixed).** Just after a watch restart, watchOS can say the iPhone app is missing and throw away every message, even queued ones. A nap ended in that moment left the iPhone alarm on. The watch now keeps the message until the iPhone confirms it. Seen and fixed in the 26.5 simulator, where the message went out when the watch app was opened again. How soon a real watch recovers isn't known.
- **A queued cancel can arrive and still do nothing (partly fixed).** On a real iPhone, the cancel from the 2 January nap arrived about 5 minutes after the alarm was stopped, but sat unread because the iPhone app wasn't open. The watch counted it as done. Now only an answer from the iPhone app counts, and the watch tries every 5 seconds for 5 minutes while its app is running. In the 26.5 simulator, with the iPhone turned off and on again, the cancel went through 20 seconds later.
- **The iPhone still rings after Stop on the watchOS alarm screen (open).** That Stop button ends the nap without opening the app, and watchOS pauses the app before the cancel gets out. Seen in the 26.5 simulator with both devices linked: the iPhone rang at its planned time, almost 2 minutes after Stop. Stopping from inside the app works.
- **An alarm after no sleep looked like a mistake (fixed).** The user stayed awake, and the alarm screen didn't say why it rang. It now says "It's your latest time".
- **After a refused alarm permission, Allow alarms did nothing (fixed).** iOS asks only once, so the button now opens Settings.
- **The iOS 27.3 simulator refuses alarms without asking.** Its alarm service isn't allowed to show the question, so the answer is always no. Test alarms on an iOS 26.5 simulator or a real iPhone.
- **Siri couldn't understand the app's first name, NapZero.** On a real watch it heard "Napsira", "Nazira" and "Napaster", even after the app gave it other spellings and how they sound. So the app became Siesta, which Siri understood on the same watch. "Nap Time" is the spare name.
- **Siri has not started a nap on a real watch yet.** It understood the name, but the watch had no nap log afterwards, and even a nap ended after a few seconds leaves one. The app now notes the last time Siri or the button asked for a nap and what it answered, so the next try should show why.
- **Installing a new version during a nap stops the main alarm** and brings up the watchOS warning below. Seen when a test build was installed mid-nap. Whether the App Store can update an app during a nap is unknown, so this needs an answer before release.
- **A session that ends without a vibration triggers a watchOS warning** that offers to switch off the app's background sessions. Accepting would disable the main alarm. So ending a nap early plays one short vibration.
- **The iPhone link can take several seconds after launch.** The watch keeps trying for about 35 seconds, and shows "off" until the iPhone confirms.
- **The watch face list can be out of date after an install.** Siesta appeared in it only after the simulated watch restarted.
- **watchOS accepts notifications it will never show.** The app checks permission before it says "Watch backup on".
- **watchOS hides an app's notifications while it is open**, so the backup asks to be shown anyway. In that case the banner took up to 15 seconds to appear.

## Automated tests

| Tests | Covers | Command |
|---|---|---|
| 70 in NapCore | Alarm rules, detection, nap advice, statistics | `swift test --package-path Packages/NapCore` |
| 16 in WatchTests | The real nap code, from Start to Stop, with stand-in alarms | See below |
| 6 in StoreTests | Purchases | Under Purchases |

GitHub runs the first two after every push. WatchTests needs a watch simulator. Pick one from the list and use its ID, because names can appear twice:

```bash
xcrun simctl list devices available | grep "Apple Watch"
xcodebuild test -project Siesta.xcodeproj -scheme SiestaWatch -destination "id=SIMULATOR_ID"
```

What they check:

- A backup is only called "on" after the system confirmed it
- Stopping the alarm or waking up early cancels both backups, even if the iPhone answers late
- A broken session, an alarm nobody stops, and a relaunch never cancel a backup
- A session handed over late rings at once, and an alarm cut off by a relaunch rings again
- Ending a nap early always gives one vibration and never a false "stopped early" warning

The two fixed bugs under "Found along the way" were put back on purpose, and the tests failed as they should.

Still not automated: real recorded naps, and someone changing the clock by hand during a nap. The list below is the full target.

**Alarm rules**
- Alarm is the earliest of nap end, deadline and session limit
- Deadline shorter than the nap
- Sleep detected late, never, or before the session started
- Back by on the nights the clock changes

**Detection**
- Recorded naps replayed from files, including rests with no sleep
- Gaps, no data at all, and data arriving late
- Watch taken off mid-nap (perfectly still, no breathing motion)
- Waking briefly and falling asleep again

**Purchases**

Six tests cover finding the product, buying, reopening the app, refunds, a parent approving later and a failed purchase. They use Apple's local test store and a made-up price, so nothing is charged. They run on the Mac:

```bash
xcodebuild test -project Siesta.xcodeproj -scheme StoreTests -destination "platform=macOS" \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
```

**Sleep lab data**

`napbench` scores detection on 31 nights recorded with an Apple Watch in a sleep lab. It isn't part of the automated tests, because the data is a 550 MB download from [PhysioNet](https://physionet.org/content/sleep-accel/1.0.0/). Run it after any change to detection:

```bash
swift run -c release --package-path Packages/NapCore napbench <unzipped folder>
```

[The results so far](RESEARCH.md#testing-our-detection-on-sleep-lab-data)

**Session**
- Every path ends in an alarm or a cancel by the user
- App relaunched by the system mid-nap
- Session ended early by the system
- Motion permission denied
- Starting a second nap while one is running

## Before release

- 100 naps across at least 10 people and 3 watch models
- No missed alarms. Any miss stops the release until it is explained
- Results published, including the failures
