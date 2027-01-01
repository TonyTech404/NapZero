# NapZero research

Checked on 1 January 2027.

**How to read this.** "Documented" means it is on Apple's site. "Reported" means a developer forum post or a search extract that could not be fully verified.

## 1. Apple platform

### Documented

| Fact | What it means for us |
|---|---|
| A smart alarm session runs in the background for **30 minutes at most** ([source][ext]) | We can't watch someone from lying down to waking for a 20-minute nap |
| It can be **scheduled to start later**, up to 36 hours ahead, but only while the app is open ([source][ext]) | We can place the 30 minutes where they are needed |
| Only one session can be scheduled at a time ([source][ext]) | We can't chain sessions while the user sleeps |
| The app must fire the alarm during the session. If it doesn't, watchOS warns the user and offers to disable future sessions ([source][ext]) | Every session must end in an alarm, even when no sleep is found |
| The alarm haptic repeats until stopped, and shows a system alarm screen if the app isn't open ([source][notify]) | This is a real alarm, not a single buzz |
| `CMSensorRecorder` records motion at 50 Hz for up to 12 hours, **even if the app is suspended or terminated** ([source][rec]) | We can look back at motion from before the session started |
| Recorded motion can take **up to 3 minutes** to become readable ([source][recget]) | The newest few minutes must come from live sensors |
| AlarmKit is on iOS 26 and later, with **no watchOS version** ([source][ak]) | It is our iPhone backup, not the watch alarm |
| AlarmKit alarms override Focus and silent mode ([source][aksched]) | Strong enough for a backup |
| `play(_:)` haptics don't work in the background except during a workout ([source][play]), yet the session guide says sessions can play haptics with the screen off ([source][ext]) | Apple's pages conflict. The tap check needs a device test |
| Apps may not store personal health information in iCloud, or write inaccurate data to HealthKit ([5.1.3][rules]) | No iCloud sync. Save to Health only after the user confirms |
| Background services are for their intended purpose only ([2.5.4][rules]) | No workout session as a workaround |

### Reported, needs testing

- **Recorded motion may go missing during sleep.** One developer queried 35 minutes inside a sleep period and got zero samples. An hour later the same query returned about 10,000. At 50 Hz it should hold about 105,000. I found no Apple reply. ([thread][f1])
- **Workout sessions in non-workout apps risk rejection**, according to Apple staff on the forum. ([threads][f2])
- **No live sleep-onset API.** Apple staff said there is no nap-specific API and that the system tracks sleep periods of an hour or more. ([thread][f3])
- **Background heart rate is unpredictable without a workout.** Developers report long gaps, so we can't depend on it. ([thread][f4])
- **Scheduling AlarmKit alarms while the iPhone app is in the background** is unclear, and one thread reports late or missed alarms on locked phones when many are scheduled close together. ([thread][f5])

## 2. Detecting sleep from the wrist

- **Apple's own sleep algorithm uses only the accelerometer**, including the small movements of breathing, in 30-second blocks. It correctly labels 97.9% of sleep but only 75.0% of wakefulness (medians). ([Apple, 2025][stages])
- **Standard wrist tracking is worse at spotting wakefulness:** often 50% or less, per the same paper.
- **Naps are harder than nights.** One study of 57 people found 40 to 67% for spotting wakefulness during naps. ([Monash][monash], search extract)
- **Overnight, Apple Watch estimated time to fall asleep at 17 minutes, against 15 in the lab.** The difference was not significant. It also underestimated deep sleep by 43 minutes. ([29 people][bwh])
- **The tap check works in research.** The THIM ring's average error was 0.07 minutes on the first night and 0.57 on the second. About 24% of trials could not be used. ([THIM][thim], search extract)

**What this means:** motion alone is a sound starting point. The main error will be calling someone asleep who is lying still and awake, which would wake them too early.

## 3. Nap science

- **Time to fall asleep:** 11.7 minutes on average in daytime sleep tests, across 4,058 healthy adults. ([meta-analysis][mslt])
- **Nap length:** in a small lab study, 10 minutes of sleep was the most effective length tested. A 30-minute nap caused temporary grogginess first, then benefits. ([Brooks & Lack, 2006][brooks], abstract)
- **Demand:** 34% of US adults nap on a typical day ([Pew, 2009][pew]; old). Another survey found 30.5% nap more than once a week ([Sleep Foundation][sf]).

I found no good data on how many shift workers nap.

[ext]: https://developer.apple.com/documentation/watchkit/using-extended-runtime-sessions
[notify]: https://developer.apple.com/documentation/watchkit/wkextendedruntimesession/notifyuser(haptictype:repeathandler:)
[rec]: https://developer.apple.com/documentation/coremotion/cmsensorrecorder/recordaccelerometer(forduration:)
[recget]: https://developer.apple.com/documentation/coremotion/cmsensorrecorder/accelerometerdata(from:to:)
[ak]: https://developer.apple.com/documentation/alarmkit
[aksched]: https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit
[play]: https://developer.apple.com/documentation/watchkit/wkinterfacedevice/play(_:)
[rules]: https://developer.apple.com/app-store/review/guidelines/
[f1]: https://developer.apple.com/forums/thread/827920
[f2]: https://developer.apple.com/forums/thread/816544
[f3]: https://developer.apple.com/forums/thread/762318
[f4]: https://developer.apple.com/forums/thread/779101
[f5]: https://developer.apple.com/forums/thread/825427
[stages]: https://www.apple.com/health/pdf/Estimating_Sleep_Stages_from_Apple_Watch_Oct_2025.pdf
[monash]: https://research.monash.edu/en/publications/actigraphic-assessment-of-a-polysomnographic-recorded-nap-a-valid/
[bwh]: https://pmc.ncbi.nlm.nih.gov/articles/PMC11511193/
[thim]: https://pubmed.ncbi.nlm.nih.gov/33438575/
[mslt]: https://pubmed.ncbi.nlm.nih.gov/37442016/
[brooks]: https://pubmed.ncbi.nlm.nih.gov/16796222/
[pew]: https://www.pewresearch.org/social-trends/2009/07/29/nap-time/
[sf]: https://www.sleepfoundation.org/sleep-news/who-is-napping-and-how-long-are-naps
