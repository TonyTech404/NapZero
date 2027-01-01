# Siesta roadmap

Each phase ends with a decision. The next one doesn't start until it is made.

## Phase 0: Research and plan (done)

Platform limits, sleep research and the design to test. See [RESEARCH.md](RESEARCH.md).

## Phase 1: Prove it on a watch (now)

One test app. Steps 1 to 5 are built; the experiments in steps 4 to 6 need real naps. See [trying it on real devices](FIRST-NAP.md).

1. NapCore: alarm rules and first detection version, with tests
2. Watch app: start a nap, record motion, run the scheduled session, fire the alarm
3. Logging and export, so each nap can be replayed on the Mac
4. Tap check trial (E4)
5. iPhone backup alarm trial (E5)
6. Real naps: E1, E2, E3 and E6

**Decision:**

| Result | Next step |
|---|---|
| E1 and E2 pass | Build Phase 2 as designed |
| E1 fails, E2 passes | Use the part-way window. Shorten the default nap if needed |
| E2 fails | Stop. An alarm app that can miss an alarm should not ship |
| E3 misses badly | Keep the Back by alarm and describe sleep time as a rough guide, or stop |

## Phase 2: Version 1.0

1. Nap setup screen with Sleep and Back by (in the test app)
2. All three alarm layers (in the test app)
3. After-nap result and rating (in the test app)
4. Start from Siri, Control Center and the Action button, and a watch face button that opens the app (built)
5. iPhone app: backup alarm, last 7 naps, setup check (built)
6. Siesta Pro, a one-time purchase: every nap, trends, best nap length, saved breaks, nap advice after a short sleep and export (built, not on sale)
7. TestFlight with 20 to 30 people
8. [Privacy policy](PRIVACY.md) (written, also in the iPhone app), App Store page, published test results

Before the App Store build:

- Remove the `TEST_VERSION` setting from `project.yml`. It lets testers try Pro without buying it
- Create the Pro purchase in App Store Connect and test it on a real iPhone
- Read the privacy policy again and update it. It describes the test version, which keeps wrist movement
- Stop keeping wrist movement after a nap, or ask the user first
- Check that nobody has a trademark on Siesta for something similar
- Choose the final app ID. The test version still uses `com.napzero.prototype`, from its first name, so updates keep their settings and nap logs
- Check that the spare Siri name "Nap Time" fits [Apple's rules](https://developer.apple.com/documentation/sirikit/specifying-synonyms-for-your-app-name)

**Decision:** release only if there were no missed alarms in 100 test naps.

## Phase 3: Only what users ask for

Candidates, in order of preference:

1. Detection tuned to you. It changes when the alarm rings, so it needs many real naps first
2. Saving confirmed naps to Apple Health
3. Heart rate as extra evidence
4. Wear OS

Nothing that affects waking up will ever be part of Pro.

Not planned: AI features, calendar integration, soundscapes, sleep stages.
