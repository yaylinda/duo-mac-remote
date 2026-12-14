# Pairing, access and first-device tests

This document records the design goals and testing plan. For the current implementation and setup, read the [project guide](../README.md). The first prototype uses local Keychain records and a manually selected private address. CloudKit sync remains planned.

## Three jobs with separate boundaries

| Job | Initial proposal | Boundary |
| --- | --- | --- |
| Remember Macs | Pair locally first. With iCloud configured, use a private [CloudKit database](https://developer.apple.com/documentation/CloudKit/CKDatabase) for records created by the app, such as the chosen Mac alias and public device identifier. | The design does not assume access to Apple’s full device inventory. A synced entry alone never grants control. Keep credentials, keyboard input, clipboard data and screen frames out of the directory. |
| Reach a Mac | Use [Tailscale](https://tailscale.com/docs/how-to/connect-to-devices) on the phone and each participating Mac for the first Wi-Fi and cellular tests. Limit network access to the paired devices and service. | The Mac must be awake, online and running the companion. No public port forwarding. A private route alone never authorizes a session. |
| Authorize a session | A visible Mac menu bar companion shows a one-time pairing code. Scan it nearby, confirm the device on the Mac and bind the approved keys. Store private keys locally in Keychain. Authenticate both endpoints on every encrypted connection. | Require Touch ID or device authentication on the phone before access. Keep an active-session indicator, Stop and Forget Device on the Mac. Revocation must work without waiting for iCloud sync. |

## Why a Mac companion?

A small, visible companion can separate input from capture, show who is connected, and stop a session locally. The tradeoff is installing and approving the helper on each Mac. A client for existing macOS Screen Sharing would reduce custom streaming work. Before choosing that route, verify that it can offer a genuinely input-only remote, session revocation and the desired image quality over cellular.

For a native prototype, investigate [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-in-macos) for screen capture and [Apple’s secure peer networking example](https://developer.apple.com/documentation/network/building-a-custom-peer-to-peer-protocol) for connection design. Use established authenticated protocols. Keep the first video test to one display and measure the effects of resolution and frame rate on text clarity, delay and cellular usage.

Request screen recording permission when Desktop is first used and [Accessibility access](https://support.apple.com/guide/mac-help/allow-accessibility-apps-to-access-your-mac-mh43185/mac) when control is enabled. Explain each on the Mac. Permission denial should leave independent features usable. A person in front of the Mac may see the session. Avoid storing unlock passwords, bypassing the lock screen, or promising wake from sleep. Review [Mac sleep behavior](https://support.apple.com/en-gb/guide/mac-help/-mchle41a6ccd/mac) before leaving a laptop unattended.

## Prototype milestones

1. **In person.** Pair one awake Mac. Show a live view, switch to control, click a target, type a short phrase and end from either device. Confirm that the Mac visibly reports each session.
2. **Across the room.** Start Remote without capture. Test pointing, drag, scrolling, volume and play/pause in supported apps. Verify that no screen frames are sent.
3. **On cellular.** Turn off the phone’s Wi-Fi and repeat over the private network. Interrupt the route during a drag, restore it and check that the drag ended, no keystrokes replayed and control stays paused.
4. **With two Macs.** Give both similar names, change the active Mac and confirm that only the selected one receives input. Revoke a phone on the first Mac. Confirm that a stale directory record cannot restore access.
5. **With iCloud.** After [configuring iCloud services](https://developer.apple.com/documentation/xcode/configuring-icloud-services), verify private-directory sync and account changes. An unavailable account should not strand a locally paired user. Signing out must hide the previous account’s records.

## Testing and installation

Use [Device Hub](https://developer.apple.com/documentation/xcode/interacting-with-your-app-in-device-hub) to check closed, fully open, book and tabletop layouts. For Xcode 27.2 the Duo and standard iOS 27.2 runtimes are distinct. Select the runtime whose supported device types include iPhone Duo. Apple’s [27.2 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_2-release-notes) flag a simulator modifier-key issue when switching displays. Verify actual keyboard behavior on hardware.

For early device testing, sign in to Xcode, choose the development team, pair the Duo, enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) and run the app directly. A [Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account) requires re-provisioning after seven days and has limited capabilities. Start with local pairing if the team cannot use CloudKit.

For longer tests, use an enrolled Apple Developer Program team and an App Store Connect app record. An [internal TestFlight build](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/) can be tested for up to 90 days without a public App Store release. The Mac companion still needs a separate installation on each Mac.

### Simulator setup note

The iOS 27.2 Duo runtime tested here is build `24B91016s` with identifier `com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4`. Build `24B8117` covers standard devices. On Xcode 27.2 these show the same OS version. Check `xcrun simctl list runtimes -j` for the supported device types.

On two fresh simulated Duos, `simctl bootstatus` reported a data migration failure. The simulator logged a migration progress window incident, and all 35 individual migration plug-ins reported success. A temporary SwiftUI check launched and rendered. Device Hub reported a division region only when partially open, as expected. This verified the environment, not remote access or the proposed app.
