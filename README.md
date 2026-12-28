# NovaEmulator Studio (macOS)

Native macOS (SwiftUI) desktop companion for managing **Google Play Store** `arm64-v8a` Android emulators on Apple Silicon, with **MacBook webcam**, **Mac microphone**, **MacBook keyboard -> phone input**, **NovaOS** installation, and QA simulation.

## Features
- **Multi-Instance Manager:** Create, start, stop, and delete Play Store `arm64-v8a` AVDs + save/load snapshots.
- **MacBook Webcam & Microphone:** Boots with `-camera-back webcam0 -camera-front webcam0` and `hw.audioInput=yes` (with `NSCameraUsageDescription` & `NSMicrophoneUsageDescription` in `Info.plist`).
- **Laptop Keyboard -> Phone Input:**
  - Automatically sets `hw.keyboard=yes` in AVD `config.ini` so typing directly into the emulator window uses your MacBook keyboard.
  - Built-in **Laptop Keyboard -> Phone Input** bar forwards text and `Enter / Backspace / Back / Home / Recents` key events over `adb`.
- **Play Store & NovaOS Integration:** One-click **Install & Launch NovaOS**, **Open Play Store**, **Open Camera**, **Fetch Android ID**, and drag-and-drop `.apk` installer.
- **QA Simulation Sidebar:** SMS OTP simulator, Voice Call (RIL), GPS coordinates & presets, Network throttling, Battery/AC charging, Biometric pass/fail, and Live Logcat.

## Build on macOS
```bash
cd NovaEmulatorStudio
./build_app.sh
open "NovaEmulator Studio.app"
```
