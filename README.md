# Fluid Auto Mic

Turn your microphone's physical mute button into a dictation switch for [FluidVoice](https://github.com/altic-dev/FluidVoice). Unmute to dictate, mute to finish. Independent companion app, not an official FluidVoice release.

**[Download the universal Mac preview](https://github.com/barak007/fluid-auto-mic/releases)** · Apple Silicon and Intel · macOS 13+

This preview is ad-hoc signed and **not Apple-notarized**. Gatekeeper may block it. If blocked, build from source or wait for a notarized release. Do not disable macOS security protections.

macOS 13+ helper for FluidVoice. The graphical app tests the system input, including multichannel mics, without requiring a particular brand. The original command-line monitor remains BOYA BY-GM18CU specific.

## Mac app

Unzip the release and drag **Fluid Auto Mic.app** to Applications. Quit any older helper or command-line monitor before opening it. Double-click the app to open Settings and add a microphone icon to the menu bar. No Terminal needed. Allow **Microphone** for the compatibility test and **Accessibility** for sending F13 under System Settings → Privacy & Security.

1. Choose the same input in Sound settings and FluidVoice. Click **1. Test muted** with the physical button off. All samples across all channels must be exactly zero for two seconds.
2. Unmute, stay quiet, and click **2. Test quiet**. The app checks for enough signal to start without any continuous digital silence long enough to stop. No shortcuts are sent during tests. Only the last successful device ID is remembered. Retest after changing audio processing or gain.
3. Select Hold or Toggle in FluidVoice. If F13 is missing, open FluidVoice's shortcut settings, click **Send F13 in 10s** in the helper, then activate **Add shortcut** in FluidVoice before the countdown ends. Allow Accessibility when requested. The helper checks the shortcut format used by FluidVoice 1.6.15.
4. Stop any existing dictation, mute and click **Start monitoring**. Wait for Armed, then unmute to start and mute to stop. Toggle can fall out of sync (see below). A successful test cannot rule out later noise gating or dropouts.
5. Close Settings. Monitoring continues in the menu bar. Click the mic icon for status, **Pause Monitoring**, **Start Monitoring**, **Settings** or **Quit**. Double-clicking the app again reopens Settings.

### Startup

Both options are initially checked for new setups. Uncheck either before starting if unwanted. Previous users should check their existing settings after updating.

- **Launch at Mac login** registers the helper after the first successful monitoring start, not when the app is downloaded. Approve it in System Settings → General → Login Items if prompted. It does not launch FluidVoice.
- **Start monitoring when FluidVoice opens** works while the helper is running, including when FluidVoice is already open at login. Monitoring requires a tested microphone, a supported shortcut and permissions. Pause lasts until the next FluidVoice launch; turn off this option to keep it paused. Input changes and quitting FluidVoice stop monitoring.

## Build from source

Install Apple's Command Line Tools (Swift 5.9+), then:

```sh
git clone https://github.com/barak007/fluid-auto-mic.git
cd fluid-auto-mic
sh build-app.sh
open .build/universal
```

Copy the app to Applications. To uninstall, disable launch at login, quit, remove the app, and remove the F13 shortcut if you added it.

## Command-line setup

1. Select BY-GM18CU as the macOS input and in FluidVoice. Disable any noise gate or voice isolation. Run these commands from this folder.
2. Run `swift run fluid-auto-mic probe`. Allow microphone access. Turn the LED off, on, then off, waiting a second each time. Expect `ARMED`, `START`, `STOP`. Probe sends no keystrokes. Quit with Ctrl-C. If a quiet room triggers STOP, do not use run mode.
3. Choose **Hold** or **Toggle**, not Automatic. The helper reads the mode at startup; restart it after changing modes. Reserve F13 exclusively for dictation. FluidVoice 1.6.15 can show F13 as a globe and `?` (key code 105 with the macOS function flag). If already set, skip to step 4. Otherwise choose one method:
   - **Direct:** Quit FluidVoice, run `swift run fluid-auto-mic configure`, then reopen FluidVoice. This appends F13 to the existing `PrimaryDictationShortcuts` preference without sending keys. It requires an existing shortcut list. Remove the added row in FluidVoice to undo. This preference format is app-specific and may change.
   - **Shortcut recorder:** Open the shortcut settings before switching to Terminal. Run `swift run fluid-auto-mic bind`, then switch back to FluidVoice within 30 seconds. Click the dictation shortcut recorder within five seconds of switching and keep FluidVoice in front until F13 appears. Allow Accessibility for the terminal if prompted and retry. This sends one global F13 tap with FluidVoice in front.
4. With FluidVoice open and the BOYA muted, run `swift run fluid-auto-mic run`. Wait for `ARMED`. Focus an empty text document, unmute, wait for the FluidVoice recording indicator, speak, then mute. Verify it stops and inserts text. START/STOP logs indicate detection, not confirmation from FluidVoice.
5. Ctrl-C quits and sends the stop shortcut if active. After an unexpected exit, check FluidVoice and stop any active recording manually.

**Toggle:** Start with dictation stopped. The helper taps F13 once on unmute and again on mute instead of holding the key. It cannot check recording state. Manual shortcuts, cancellation or missed taps can reverse the behavior, including starting recording on mute or exit. If out of sync, quit the helper, stop dictation manually, mute and restart.

## Detection and privacy

The Mac reported input mute = 0 even with the LED off. In one 48 kHz test, 57,600/57,600 muted samples were exactly zero versus 1/100,800 unmuted. The helper waits for 250 ms of all-zero buffers before arming or releasing F13. It presses F13 after 50 ms of consecutive buffers containing nonzero audio. Buffering and FluidVoice startup add latency; no audio is replayed.

Probe and run keep the microphone open. Only counts and peaks leave the audio callback; the helper neither stores nor transmits audio. FluidVoice uses its own settings. This detects digital silence, not the button itself: software mute, noise gating or audio interruptions can mimic a press. Restoring audio can start dictation. Quit before changing devices.

Run `swift run DetectorTests` to check startup, debounce and repeated transitions without a microphone or Xcode.

## Release checklist

Run the detector checks and `sh package-release.sh preview`. Verify both calibration outcomes, device removal, Hold/Toggle, permission denial, quit and login on a clean Mac before promoting a build. Confirm the app stops sending shortcuts after FluidVoice closes. Test each architecture on hardware.

For distribution, install a Developer ID Application identity and configure a `notarytool` Keychain profile locally. Set `DEVELOPER_ID` to the identity name and `NOTARY_PROFILE` to the profile name. Run `sh package-release.sh production` to sign with hardened runtime and microphone entitlement, submit for notarization, staple and verify. Publish the resulting ZIP and SHA-256 file from `dist/` only after Gatekeeper assessment passes. Never commit signing credentials.
