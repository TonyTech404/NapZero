# Siesta research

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

### Testing our detection on sleep lab data

On 1 January 2027 we ran Siesta's detection on [31 people who wore an Apple Watch in a sleep lab][lab]. Each time someone lay awake and then fell asleep became a pretend 20-minute nap, and our alarm was compared with the lab's.

**At bedtime, the closest match to a nap** (31 people, asleep after 10.5 minutes, median):

| Method | Average miss | Median miss | Within 5 min | Over 5 min early | Over 5 min late |
|---|---|---|---|---|---|
| Count from 5 minutes into the stillness (now) | 4.3 min | 2.5 min | 77% | 19% | 3% |
| Count from the first still moment (before) | 6.6 min | 5.5 min | 48% | 48% | 3% |
| Assume everyone sleeps after 10 minutes | 5.2 min | 4.0 min | 65% | 26% | 10% |

**After waking in the night** (58 times, asleep after 2.75 minutes, median):

| Method | Average miss | Median miss | Within 5 min | Over 5 min early | Over 5 min late |
|---|---|---|---|---|---|
| Count from 5 minutes into the stillness (now) | 4.3 min | 3.5 min | 81% | 3% | 16% |
| Count from the first still moment (before) | 3.1 min | 2.0 min | 86% | 9% | 5% |
| Assume everyone sleeps after 10 minutes | 6.9 min | 7.5 min | 26% | 7% | 67% |

- **The first version was worse than a fixed guess at bedtime.** People lay still for several minutes before they slept, and it counted that as sleep.
- **The change is a real improvement at bedtime:** 2.4 minutes closer on average (95% range 1.2 to 3.5, resampling people).
- **It costs quick sleepers a little.** Someone who drops off within 2 or 3 minutes gets a slightly later alarm than before. It never passes the latest wake time.
- **Beating the fixed guess at bedtime is likely, not proven.** It was better in 82% of resamples. The guess also knew the lab's average in advance, and it does badly for quick sleepers.
- **How 5 minutes was chosen:** each person was scored with the wait that worked best for everyone else, using times awake of at least 5 minutes. That picked 5 minutes for 28 of 31 people. Anything from 4 to 7 works about as well.
- **More tuning made it worse.** Searching thousands of settings fitted these people better, but did worse on people it hadn't seen (5.8 minutes). So the other settings stayed as they were.
- **Limits:** these are nights in a lab, not naps on a break. Some motion is missing, and the worst miss was 20 minutes early, for someone who lay still and awake.

Contains information from [Motion and heart rate from a wrist-worn wearable and labeled sleep from polysomnography][lab] (Walch, 2019), which is made available under the [ODC Attribution License][odc]. Original study: [Walch et al., 2019][walch].

## 3. Nap science

- **Time to fall asleep:** 11.7 minutes on average in daytime sleep tests, across 4,058 healthy adults. ([meta-analysis][mslt])
- **Nap length:** there is no single best length. See the table below.
- **Demand:** 34% of US adults nap on a typical day ([Pew, 2009][pew]; old). Another survey found 30.5% nap more than once a week ([Sleep Foundation][sf]).

I found no good data on how many shift workers nap.

### How long to nap

The watch shows a short hint for each length. These are the sources behind them.

| Study | Who | Finding |
|---|---|---|
| [Brooks & Lack, 2006][brooks] (abstract) | 24 adults, 3 PM, minutes of actual sleep | 10 minutes helped at once and worked best overall. 20 minutes helped from 35 minutes after waking. 30 minutes caused grogginess first |
| [Leong et al., 2023][leong] (abstract) | 32 adults, mid-afternoon | 10, 30 and 60 minutes all improved mood and sleepiness. Only 30 helped memory. Grogginess after 30 and 60 cleared within 30 minutes. No clear winner |
| [Hilditch et al., 2016][hilditch] (abstract) | 31 adults, 4 AM, simulated night shift | 30 minutes caused grogginess, 10 minutes very little |
| [Dutheil et al., 2021][dutheil] (abstract) | Review of 11 studies, 381 people | Naps improved alertness. Length made no measurable difference |
| [NIOSH nurse training][niosh] | Guidance, not a study | Waking after about an hour can be the groggiest. About 20 or 90 minutes may be easier |

- **What the app does:** it starts at 20 minutes and leaves the choice to the user.
- **Less certain:** the hints for 15, 25 and 45 minutes sit between tested lengths, so they are estimates.
- **Limits:** these are small lab studies, mostly of young adults. Real breaks may differ.

### A nap after a short sleep

Nap advice rests on these:

- **When:** adults are advised to sleep 7 hours or more a day ([CDC][cdc]). Using that as the point to suggest a nap is our choice, not a tested rule.
- **It helps after a short night.** The people in [Brooks & Lack][brooks] had slept about 5 hours. In [Leong et al.][leong], they usually slept too little.
- **30 minutes needs time afterwards.** Grogginess cleared within 30 minutes in Leong et al., so the app only suggests 30 when the break leaves room for it. [Mesas et al., 2023][mesas] (abstract, 22 trials of active men) saw the best results more than an hour after waking.
- **No formula.** I found no study that turns hours slept into exact nap minutes, so the app doesn't pretend to have one.
- **The hours are estimates.** [One study][watchsleep] of 35 people found Apple Watch's total sleep time close to a sleep lab. [Another][wearables] found most wearables clearly off. So hours are rounded to the half and say "about".

[lab]: https://physionet.org/content/sleep-accel/1.0.0/
[odc]: https://opendatacommons.org/licenses/by/1-0/
[walch]: https://doi.org/10.1093/sleep/zsz180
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
[leong]: https://pubmed.ncbi.nlm.nih.gov/36775965/
[hilditch]: https://pubmed.ncbi.nlm.nih.gov/26715234/
[dutheil]: https://pubmed.ncbi.nlm.nih.gov/34639511/
[niosh]: https://archive.cdc.gov/www_cdc_gov/niosh/work-hour-training-for-nurses/longhours/mod7/05.html
[mesas]: https://pubmed.ncbi.nlm.nih.gov/36690376/
[cdc]: https://www.cdc.gov/sleep/about/index.html
[watchsleep]: https://pubmed.ncbi.nlm.nih.gov/39460013/
[wearables]: https://pubmed.ncbi.nlm.nih.gov/40303381/
[pew]: https://www.pewresearch.org/social-trends/2009/07/29/nap-time/
[sf]: https://www.sleepfoundation.org/sleep-news/who-is-napping-and-how-long-are-naps
