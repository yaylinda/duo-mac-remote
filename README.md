# Duo Mac Remote

A design proposal for controlling multiple Macs from an iPhone Duo. **Pre-development** · This repository contains mockups and research. There is no installable app yet.

[![Tabletop concept with the Mac display above the fold and a trackpad below](docs/tabletop.png)](docs/design-review.pdf)

## Review the proposal

- [Five-page design review](docs/design-review.pdf) covers the Mac picker, media remote, full desktop, keyboard options and Mac companion.
- [Research and interactions](docs/research.md) compares existing apps and outlines the gesture and recovery behavior.
- [Connection and testing plan](docs/connection.md) covers pairing, iCloud, Tailscale, permissions, revocation and device testing.

The first open question is how to switch between pointing and typing when the Duo is half open. Page 4 compares a dedicated trackpad with a keyboard that doubles as a pointing surface. The proposed starting point is separate Pad and Keys controls, so a typing gesture cannot move the pointer.

## Proposed first test

Pair an awake Mac nearby. Open its desktop, select a word, replace it and disconnect. Repeat on cellular, then verify that remote-only playback controls work with screen capture off. Add a second Mac and check that changing the target ends the previous session.

All device names and screen contents in the mockups are illustrative.
