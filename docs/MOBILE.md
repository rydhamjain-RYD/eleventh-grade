# Eleventh Grade on phones

The phone/browser build is a **demo**: the tutorial and the first story fight (Bunty and Chintu), looping. The full
game is about 1.15 GB of art and does not fit a phone download yet.

## Play in the browser (Android and iPhone)
Open https://eleventh-grade-demo.vercel.app in a phone browser, held sideways. The first load is about 100 MB.

**Install it like an app:** Android Chrome: menu, then "Install app". iPhone Safari: Share, then "Add to Home Screen".
It then opens full-screen. (iPhone support depends on the Safari version; it may not start on older iPhones.)

## Android APK
`build/android/EleventhGrade.apk` (about 122 MB, debug-signed, arm64). To install: copy it to the phone, open it, and
allow "install unknown apps" for your file manager. It is debug-signed, so it cannot be published on Google Play.

## iOS app
An iOS app (.ipa) can only be built on a Mac with Xcode and an Apple Developer account. Use the home-screen web app above.

## Rebuild
```
powershell -File tools/build_web_demo.ps1 -Godot <Godot_v4.8-stable_win64_console.exe> -Assets tools/web_demo_assets.txt -Target web
powershell -File tools/build_web_demo.ps1 -Godot <...console.exe> -Assets tools/web_demo_assets.txt -Target android
```
Needs the Godot 4.8 export templates. Android also needs JDK 17, the Android SDK (platform-tools, build-tools 36.1.0,
platform android-36) and a debug keystore, set in Godot's Editor Settings under Export > Android.

## Touch controls
Shown only on touch devices. Left: movement stick. Right: J/K/L attacks, Tag, Assist, Super, plus a pause button.
Control art: CC0 "Simple Mobile Joystick Pack" by Romain Melas (see `assets/ui/touch/CREDITS.txt`).
