# FlashBack

<img src="icon.png" width="120" alt="FlashBack app icon">

An iPhone app that turns the phone into an early-2000s digital camera.

- The whole screen is the back of the camera: a low-res LCD and metal buttons.
- The digicam look is applied live in the viewfinder, and the saved photo matches it.
- Hold the phone sideways with the power button on top and the volume buttons underneath, under your left thumb. Volume-up is a two-stage shutter: press to lock focus, release to shoot. Volume-down switches look (CCD, WARM, COOL, MONO).
- Photos stay inside the camera until you press EXPORT, tick the ones you want, and press EXPORT again to add them to your camera roll.

## Running it

Open `DigiCam.xcodeproj` in Xcode, choose your own team under Signing & Capabilities, and run on an iPhone with iOS 17.2 or later. The Simulator has no camera, so it shows a moving test picture instead.

## Code

| File | What it does |
| --- | --- |
| `DigiCam/DigiFilter.swift` | The picture recipe and the four looks |
| `DigiCam/CameraModel.swift` | Camera, shutter, playback, export |
| `DigiCam/ContentView.swift` | The camera body and buttons |
| `DigiCam/OSD.swift` | The pixel readouts drawn on the LCD |
| `DigiCam/Hardware.swift` | LCD rendering and the volume buttons |
| `DigiCam/Sound.swift` | Beeps |
| `Tools/make_icon.swift` | Draws the app icon |
