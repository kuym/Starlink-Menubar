# Starlink-Menubar

**See how your Starlink is doing from the Mac menu bar, and click for a live 3D view of your dish and the
satellites above it.**

https://github.com/user-attachments/assets/9f8427b1-8c61-474e-82c2-2cdadca635c2

## TL;DR

* A small native macOS app: signal strength in the menu bar, with warnings for obstructions, misalignment and faults.
* Click it to see what's blocking the sky, which way to turn the dish, your latency and speeds, and every Starlink
  satellite in orbit.
* No account and no third-party dependencies. It talks straight to the dish on your own network, and otherwise only
  downloads public satellite orbits from CelesTrak, once a week.

To build and run it (macOS 14 or later, with Xcode 16 or later):

```sh
./build-app.sh
open build/StarlinkMenuBar.app       # allow the one-time "Local Network" prompt
```

## Tour

### At a glance

The menu bar icon is a little dish with 0–4 signal bars on its face. It's struck through when there's no Starlink
dish on your network, and changes when something needs attention: an orange tree when the dish is obstructed, a yellow
crosshair when it's misaligned, and a red symbol for faults or disabled service.

### The sky above your dish

Click the icon and the camera slowly circles your dish, pointing just as it really is. Drag to look around, and pinch
to zoom in.

* **The dome of dots** is the dish's obstruction map: white is clear sky, red is blocked. Click it to hide or show it.
* **The bright beam** points to the closest satellite in view. Beams to the others can be turned on in Settings.
* **Along the bottom** are the last few minutes of latency, with packet loss marked in orange and red, and your
  current upload and download rates.

### Line it up

| Click the antenna | Click it from the side | Click a compass letter |
|:---:|:---:|:---:|
| <img src="docs/tour-face-on.jpg" width="250" alt="Face-on view of the antenna inside a red outline, labelled with the turn needed"> | <img src="docs/tour-side-on.jpg" width="250" alt="Side-on view of the antenna and its outline, labelled with the tilt needed"> | <img src="docs/tour-overhead.jpg" width="250" alt="The dish and its obstruction map from straight above, north up"> |
| Turn the dish to match the outline | Get the tilt right | See obstructions from above, north up |

The outline shows where the dish should point, and the label says how far to go: `Align: 7.2° CW`. It turns from red
to orange when one direction is within 5°, and glows white when both are. Click again, or drag, to go back.

### The whole constellation

<img src="docs/tour-earth.jpg" width="300" alt="The globe surrounded by thousands of satellites, with the dish's location lit up">

Double-click the view, or click the satellite at the top left, to pull back to the Earth with every Starlink satellite
around it, where they are right now. Drag to spin the globe, and double-click to dive back down to your dish.

### Make it yours

Click the gear for Settings: open at login, choose what the 3D view shows, or open the dish's own web page. Click the
coordinates to use your Mac's location for the satellites; the default is Cupertino, CA.

## More

[Technical details](docs/Technical.md): everything the app does in full, debugging tools, how it talks to the dish, and
the orbital math.
