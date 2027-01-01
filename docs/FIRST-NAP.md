# Trying it on real devices

About 15 minutes to set up, then one nap. This is a test version, so **always set a normal alarm too.**

You need an iPhone on iOS 26 or later, an Apple Watch on watchOS 26 or later, and a Mac with Xcode.

## 1. Install it

1. Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and put in your own Apple team ID.
2. In `project.yml`, change `com.napzero.prototype` to an ID of your own. It appears three times.
3. Run `xcodegen`, then open `NapZero.xcodeproj`.
4. Connect the iPhone with a cable. Unlock it and the watch.
5. Choose **NapZero** and your iPhone, then press Run.
6. Choose **NapZeroWatch** and your Apple Watch, then press Run. The first time can take several minutes.
7. Press **Stop** in Xcode, then open the app again by hand on each device. While Xcode is attached, the watch never puts the app to sleep, so a test wouldn't count.

**With a free Apple developer account, the app stops opening after 7 days.** Run it from Xcode again to renew it.

**If the iPhone says the developer isn't trusted:** go to Settings > General > VPN & Device Management, tap your Apple account, then **Trust**.

### Known problem: watchOS 27 with Xcode 26

Installing on an Apple Watch SE 3 with watchOS 27.2 has not worked yet (1 January 2027):

- **macOS 26.4, Xcode 26.6:** the Mac found the watch through the iPhone but didn't connect to it. Installing from the iPhone's Watch app ended in "Unable to install".
- **macOS 26.7.5, Xcode 26.6:** the Mac connects to the watch, but the watch refuses Xcode's developer files: "The developer disk image could not be mounted on this device" (error 12040). `xcodebuild -runFirstLaunch -checkForNewerComponents` found nothing newer.

Next to try is Xcode 27, which needs macOS 26.6 or later ([Apple](https://developer.apple.com/xcode/system-requirements/)). Installing on an iPhone with iOS 27.2.1 works with Xcode 26.6.

## 2. Check the alarms (5 minutes)

1. **iPhone:** tap **Set up alarms**, then **Try the iPhone alarm**. Lock it and switch on silent mode. It should still ring.
2. **Watch:** tap **Set up alarms**, then allow notifications and motion. Every line should say **Ready**. If one doesn't, tap **Check again**.
3. **Watch:** open **More** (top left), tap **Try the alarm** and lower your wrist. You may feel up to three faint taps before the real alarm. Stop it, then say how many taps you felt.

Don't nap with it until all three work.

## 3. Nap

1. Set a normal alarm on your iPhone.
2. On the watch, choose your sleep time. Set **Back by** if you have to be somewhere.
3. Tap **Start nap**. Check that it says **Both backups are on**.
4. When it wakes you, tap **Stop**, then answer the two questions.

Don't install a new version during a nap. That stops the main alarm, and only the backups would ring.

If you wake up early, tap **I'm awake**. That turns off every NapZero alarm.

If the watch ever asks to **disable the app's ability to run background tasks**, tap **Cancel**. It means the main alarm broke, and disabling would stop it working next time.

## 4. Look at the result

1. Wait at least 10 minutes, then open NapZero on the watch once. It checks the motion recording again.
2. Open NapZero on the iPhone and share the newest log to your Mac.
3. Replay it:

```bash
swift run --package-path Packages/NapCore napreplay my-nap.json
```

If the log isn't on the iPhone, go to **More > Check alarms** on the watch and tap **Send naps again**.

Logs hold your wrist movement during the nap, your answers and the battery level. They only leave your devices when you share them, and `.gitignore` keeps them out of this repository.
