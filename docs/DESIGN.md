# Siesta design

**Status:** approved 1 January 2027. The watch and iPhone screens are in the test app. The Apple features marked version 1.0 are built and tested in the simulator only.

## The idea: the break bar

One bar shows the whole break, left to right:

- **Thin line:** awake
- **Thick block:** asleep
- **White line:** the latest the alarm can ring
- **Faint line after it:** time to get back to work

The same bar appears before, during and after a nap, on the watch face and in the history. When the alarm rings, the block fills the screen.

Sleep apps often use a night sky, a moon or purple. Siesta is for daytime breaks, so it uses the pink you see when you close your eyes in daylight.

## Colors

| Name | Hex | Used for |
|---|---|---|
| Black | `#000000` | Watch background |
| Eyelid | `#FF9DB0` | Sleep block, main button, alarm screen |
| Ink | `#2A0B14` | Text on pink, Stop button |
| Wine | `#9A2148` | iPhone buttons and icons in light mode |
| Cell | `#231C1F` | Watch fields |
| Amber | `#FFC24B` | Warnings only |

Meaning never depends on color alone: the bar also changes thickness, and warnings have an icon and words.

## App icon

A pink sun with its eyes closed: a nap in the daytime. The source is [icon.svg](icon.svg).

- The watch cuts the icon into a circle, so the sun's rays stay well inside it.
- The eyes are dark and thick enough to see at 29 pixels, the smallest size checked.
- Two closed eyes, because one curve on a sun looks like a smile.

It was picked from [three ideas](design/siesta-logo-ideas.png) when the app became Siesta. The first icon was a zero with a sleeping eye, from [five earlier ideas](design/logo-ideas.png).

## Rules

- "Alarm by 12:55" is on screen before, during and on the watch face. It is the main promise.
- One main action per screen, full width, at least 44 pt tall.
- The watch home screen fits without scrolling, down to 40 mm.
- Pink fills the screen only when the alarm rings. The resting screen stays black.
- When the screen dims, the layout stays the same and only the colors drop.
- System fonts and Dynamic Type. At large sizes the two fields stack and the bar is hidden.
- Alarm tests live under More, away from Start nap.

## Apple features

| Feature | Plan | Limit |
|---|---|---|
| Watch face button | Version 1.0. Shows "Alarm by" during a nap | Tapping opens the app. It doesn't start a nap, because faces get tapped by accident |
| Siri | Version 1.0. "Start a nap with Siesta" uses the times on the first screen and says when the alarm is | Must open the app to start a nap |
| Control Center and Action button | Version 1.0, one control for both | Must open the app. The Action button is on Ultra models only |
| Double tap on Start nap | In the test app, needs a real watch to check. Never on Stop, so it can't be stopped by accident | Series 9, Ultra 2, SE 3 and later |
| Smart Stack | After version 1.0, near your usual break | watchOS decides when to show it |
| iPhone Lock Screen countdown | Test first | AlarmKit needs a widget extension for countdowns. Without one, alarms may fail |
| Apple Health | Reads sleep hours for nap advice, only after the user switches it on. Saving naps to Health: ask users first | The app can't tell if the user refused, so the screen explains where to check |

**Why everything opens the app:** an alarm session can only be scheduled while the app is active ([Apple](https://developer.apple.com/documentation/watchkit/using-extended-runtime-sessions)). A button that seems to start a nap without opening Siesta would leave the user with no main alarm.

**Why the watch face matters:** the app usually stays on screen for about two minutes after the wrist drops, then the watch face returns ([Apple](https://developer.apple.com/documentation/watchos-apps/designing-your-app-for-the-always-on-state)).

## The iPhone app

- **Naps:** whether the backup alarm works, then the last 7 naps. Everything about waking up is free.
- **Nap advice (Pro):** one sentence on the first screen after a short sleep, such as "Try a 20 min nap". Its screen shows the hours behind it, the break it has to fit and where the 7 hours come from. On the watch it is one line under the bar, and it makes way when the text is large.
- **Trends (Pro):** one chart for sleep and one for the time to fall asleep. Holding a bar shows its numbers. Each chart has one color and one scale.
- **Best nap length (Pro):** compares how you felt after each length, and only after 3 rated naps at two or more lengths. If lengths are close, it names them all.
- **My breaks (Pro):** saved pairs of break and sleep length. Tapping one on the watch sets both fields, and the user still taps Start.
- Pro rows are visible but locked, with one page that explains them. No pop-ups and no reminders to buy.

## What we can't design

If Siesta isn't open when the alarm fires, watchOS shows its own alarm screen with Open and Stop. Our pink screen appears only when the app is open.

## Checked

Text contrast is at least 4.5:1, text is at least 12 pt on the watch, and main buttons are at least 44 pt. The corner button is drawn at 29 pt, above Apple's 28 pt minimum.

In the simulator, the screens were viewed on 40, 44 and 49 mm watches, with large text, dimmed, and on the iPhone in light and dark mode. On 40 mm with large text, some screens scroll to reach the button.

Not checked yet: real watches, VoiceOver by ear, every text size, and people who have never seen the bar.
