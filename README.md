# GPSChanger

Sets the GPS location of your own iPhone from the iPhone itself: teleport, move along streets, or steer with a joystick. English and Vietnamese.

- **App** (`App/`): SwiftUI. `Core` is the tested math, `Device` talks to the iPhone, `Session` holds the state and movement, `Views` the screens. It connects to the iPhone's own developer service through a loopback VPN (Clash Mi or LocalDevVPN) using [idevice](https://github.com/jkcoxson/idevice).
- **Tester kit** (`Kit/`): numbered files that check, install, pair and refresh, in a `Windows` and a `Mac` folder. Testers start with `Kit/START-HERE.html`.
- **Build** (`.github/workflows/build.yml`): each push to `main` builds an unsigned `.ipa` and publishes `GPSChanger-Kit.zip` under Releases > Latest build.

Needs iOS 26.4 or later with Developer Mode on. Never commit a pairing file: it holds a private key to an iPhone.
