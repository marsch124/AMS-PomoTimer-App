# AMS PomoTimer

A Pomodoro timer for iPhone, iPad and Mac: templates made of phases (Start-up, Preparation, Pomodoro, Pause,
Long break, Cool-down), one tap to start, a chime and a spoken phase name at every change, a live countdown on
the Lock Screen and in the Mac's menu bar, and a history with goal, streak and charts.

- One Xcode target for all three devices (`project.yml`, XcodeGen), rules in the Swift package `Core` (`PomoCore`).
- Data: one file `pomo.json` in the app's iCloud Drive folder; every device merges record by record.
- Rule tests: `swift test --package-path Core`. Screen tests: scheme `AMSPomoTimer`, on invented data (`-demo`).
- Release: `Tools/release.sh <build> both`. Details: `Docs/SPEC.md`.

This repository holds code and invented sample data only.
