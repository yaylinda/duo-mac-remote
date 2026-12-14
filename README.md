# Duo Mac Remote

A native SwiftUI prototype for controlling your own Macs from iPhone Duo. **Desktop** starts with a live view of the main display. **Remote** provides a trackpad, keyboard and media keys without streaming the screen.

<p align="center">
  <img src="docs/duo-library.png" width="29%" alt="Pair a Mac or try the practice session">
  <img src="docs/duo-tabletop.png" width="30%" alt="Practice desktop above the fold with the trackpad below">
  <img src="docs/duo-media.png" width="29%" alt="Practice media remote and volume controls">
</p>

These are screenshots from the Duo simulator in practice mode. This is an early personal prototype. Real screen capture, Mac input, camera pairing, cellular performance and device signing still need hardware testing.

## Try it without a Mac connection

Open **DuoRemote.xcodeproj** in Xcode 27.2. Select the **DuoRemote** scheme and the **iPhone Duo** simulator, then Run. Use the Duo-specific iOS 27.2 runtime if the simulator is missing. See [runtime notes](docs/connection.md#simulator-setup-note).

1. On the **Practice Mac** card choose **Desktop**. Tap a picture or move the pointer on Pad and click. Use Keys to edit the selected picture’s name.
2. Set the simulated Duo to partially open in Device Hub and rotate it. The screen and controls stay on opposite sides of the fold. Tap the magnifier to zoom or pinch and pan the screen.
3. Choose **Media** to test the practice player. End the session, then try **Remote** to see the controls alone.

Practice mode runs entirely inside the app. It doesn’t connect to a computer, access the camera or send real input.

## Pair your own Mac

You need an awake, unlocked Mac running macOS 15.2 or newer, and an iPhone on iOS 27.1 or newer. For a physical phone, open Xcode → Settings → Apple Accounts and sign in. Connect the unlocked iPhone by USB, trust this Mac, then enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) on the phone. Restart and confirm when prompted.

**Local signing**. Xcode manages provisioning automatically. To keep your team private and survive project regeneration, create `Local.xcconfig` in the repository root, alongside `project.yml`. This file is ignored by Git. Replace the placeholder with your team ID. Uncomment and customize the second setting only if the default bundle ID is unavailable.

```xcconfig
DEVELOPMENT_TEAM = YOUR_TEAM_ID
// DUO_PHONE_BUNDLE_ID = com.example.yourname.duoremote
```

Select the physical phone as the **DuoRemote** run destination. Check the selected team in Signing & Capabilities and run. A [Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account) profile expires after seven days. Run again from Xcode to refresh it. The simulator works without a team.

1. Build and launch the **DuoHost** scheme on the Mac. Leave the app running. Sharing starts off. Name the Mac and choose its private IPv4 address. Use the same Wi-Fi for the first test, or the Mac’s [Tailscale address](https://tailscale.com/docs/how-to/connect-to-devices) with both devices on the same private network. The loopback option is for simulator pairing only.
2. Click **Pair a Duo**. On the phone, tap **Pair a Mac** and scan the QR code within two minutes. Keep the code private. Approve on the Mac only if the numbers match. The separate copy option is for testing with Simulator.
3. On the Mac, allow Screen Recording for Desktop. Grant Accessibility and turn on **Allow control while sharing** for pointer, keyboard or media input. macOS may ask you to relaunch Duo Host after a permission change. Click **Start sharing** after restarting.
4. On the phone, choose Desktop or Remote and authenticate. The first Desktop connection is view-only. Choose **Control** to interact. Use the session menu to turn video off. Tap **End** to disconnect the phone. Use **Stop sharing** on the Mac to close the listener and disable control. **Forget Duo** also removes the saved authorization.
5. Pair each additional Mac separately. The phone stores multiple Mac records locally. Each Mac permits one paired controller. If you change addresses, choose the same address on the Mac and in the phone’s Edit Mac sheet. If pairing is interrupted during approval, forget the incomplete pairing on both devices and start again.

The Mac shares what is visible on its main display, including notifications. Someone near the Mac can see the session. Only use the helper with your own devices on a trusted private network. Leave public port forwarding off. Test with a scratch document before interacting with important work.

## Controls

| Action | Gesture |
| --- | --- |
| Point or click | Slide on Pad, then tap. Tap a desktop target directly when control is on. |
| Secondary click | Tap with two fingers or choose Right click. |
| Drag | Press briefly, move, then lift to release. |
| Scroll | Slide two fingers on Pad. |
| Read small text | Pinch the desktop to zoom, drag to pan, then tap Fit. |
| Type shortcuts | Choose a modifier, then a key. Modifiers clear after one keystroke. |
| Playback and volume | Open Media. Playback support varies by Mac app and audio device. |

## Implementation and limits

- **Phone/** contains the Mac library, camera pairing, device authentication, fold-aware session, practice desktop and controls.
- **Mac/** contains the visible host window, menu bar controls, ScreenCaptureKit pipeline and input delivery. The main display streams JPEG frames up to 1,440 pixels wide and 12 fps. This can consume significant cellular data. Audio, remote wake, secondary displays, file transfer and clipboard sync are outside this version.
- **Shared/** contains the pairing state machine, Keychain storage and Network.framework transport. A short-lived random key protects enrollment. After Mac approval the connection switches to a new saved key by reconnecting. TLS 1.2 uses ECDHE-PSK with ChaCha20-Poly1305. Resumption is disabled. TCP port 58426 binds only to the selected private address. The host releases any held drag when a session ends.
- The app uses a small English keyboard. Modified letter shortcuts assume a US Mac layout. Rebuilding an ad hoc signed Mac app may require reapproving macOS permissions. A stable signing identity is preferable for ongoing use.
- iCloud directory sync, automatic discovery, online status and TestFlight are future work. No Apple account inventory or cloud service is required for practice mode. This version has not been independently security reviewed.

## Development

The generated Xcode project and shared schemes are checked in. After adding source files or changing targets, update **project.yml** and run **xcodegen generate** with XcodeGen 2.49.1. No external packages are needed at runtime.

```sh
swift test
xcodebuild -project DuoRemote.xcodeproj -scheme DuoHost -destination 'platform=macOS,arch=arm64' test
xcodebuild -project DuoRemote.xcodeproj -scheme DuoRemote -destination 'platform=iOS Simulator,name=iPhone Duo,OS=27.2' -parallel-testing-enabled NO test
```

The Swift package tests exercise packet bounds, permissions, drag cleanup and encrypted loopback connections with matching and mismatched keys. DuoHostTests pairs over loopback using ephemeral storage, checks the handoff to a new key and verifies control denial and revocation. DuoRemoteUITests exercises the local practice session.

[Original design review](docs/design-review.pdf) · [Research and interaction goals](docs/research.md) · [Connection plan and hardware checks](docs/connection.md)
