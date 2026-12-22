# 🌱 Focus Garden — grow a plant, grow your focus

A study timer with a simple deal: **your plant grows while you focus,
and wilts when you wander off.** One Flutter codebase for **Android
and iPhone**.

1. Pick a session — 15, 25, 45 or 60 minutes
2. Plant the seed and start studying
3. Put your phone **face-down** for *deep focus* mode 🌙
4. Finish the session and the plant joins your garden forever 🌻

Leave the app mid-session and your plant wilts a little, with a
distraction counter to keep you honest. No account, no internet,
no ads — your garden lives entirely on your phone.

## Features

- 🌿 **A plant that actually grows** — seed → sprout → leaves → flower,
  drawn live as your session progresses
- 🌙 **Deep focus detection** — face-down phone time tracked separately
  using the accelerometer
- 🥀 **Honest wilting** — leaving the app mid-session counts as a
  distraction and the plant visibly droops
- 🔥 **Streaks & stats** — day streak, total focus minutes, deep-focus
  minutes, and a garden row of every plant you've grown
- 📳 **Completion buzz** when you finish a session
- 🔒 **Private by design** — no network requests; stats stay on-device

## Run it

```sh
# One-time after cloning: restores the binary Gradle wrapper and
# launcher icons (kept out of this repo), without touching app code.
flutter create --platforms=android,ios --org com.pinkumeher .
flutter pub get
flutter run            # Android or iPhone connected / emulator
```

Build release versions:

```sh
flutter build apk      # Android
flutter build ios      # iPhone (needs a Mac with Xcode - Apple's rule)
```

## How it works

- The timer is timestamp-based, so it stays accurate even if the UI
  pauses.
- Face-down detection reads the accelerometer's Z axis: when gravity
  pulls along −Z, the screen is facing the table.
- The plant is drawn with Flutter `CustomPaint` — stem, leaves and
  petals all scale with session progress.
- Stats and streaks persist with `shared_preferences`.

## What I learned building this

- App lifecycle: detecting "user left the app" on both platforms
- Using sensors for behaviour, not just numbers
- Persisting streaks correctly across days
- Procedural drawing: one plant, infinite growth stages

## What's new in v1.1

- ⏱ Custom session length (5–120 min slider) + task name
- 🌻 Unlockable plant species as your garden grows
- ☕ 5-minute break timer after a session
- 📊 Last-7-days focus chart
- 💬 Daily motivation quote and % grown while focusing

## Roadmap

- [ ] Different seeds unlock as your streak grows
- [ ] Weekly garden report
- [ ] Gentle reminder at your usual study time

## License

MIT — see [LICENSE](LICENSE).
