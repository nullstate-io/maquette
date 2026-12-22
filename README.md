# Maquette

A native Mac viewer for 3D models, with a library. Swift, SwiftUI and its own Metal renderer; no web view.

- **Library**: a grid of rendered pictures with search, sort, tags and watched folders (`~/Models` to start with). Files stay where they are and are only ever read. The index lives in Application Support under the bundle id.
- **Formats**: GLB and glTF 2.0 (own loader: skins, shapes, clips, textures), OBJ, STL, PLY and USDZ.
- **Viewer**: lighting and camera presets, part list, isolate, hide, exploded view, screenshots up to 3840 pixels with or without background, turntable and suit-up videos.
- **Setpiece models** also bring clips by group, random idling, an injured switch, things in hand, a removable helmet, a rig with live IK, damage by plate, and the suit-up. A model without one of these simply doesn't show its controls.

## Build

    scripts/make-app.sh [folder]     # Release, ad hoc signed, into ~/work/scratch/maquette by default
    swift test -c release

Needs Xcode 27 or later command line tools. Shaders are compiled at launch, so the separate Metal toolchain is not needed.

## In the picture

Drag to turn, right-drag or Shift-drag to move, scroll or pinch to zoom, click to pick, double-click to look closer.
Space plays, arrows step a frame, F focuses, I isolates, H hides, A shows everything, Esc clears, 1 to 7 are the camera presets, Command-1 to 5 the panels.

## Suit files

The viewer reads `extras.setpiece` on the root node (version 2). `rifle.glb` and `sledge.glb` beside a suit that names them in `props` are put in its hand.
