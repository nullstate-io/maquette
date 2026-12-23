# Maquette

**A native Mac app for looking at 3D models properly: a library for the ones you have, and a viewer that can take them apart, pose them, play their animations and beat them up.**

![A suit of power armor in Maquette: five poses, five steps of taking it apart, and five states of damage](docs/images/armor.jpg)

*One model in Maquette: posed by its animations, taken apart, and damaged. The armor is Ian Miles Cheong's fan tribute to Fallout's Power Armor. Thank you to Bethesda for keeping Fallout alive.*

Quick Look shows a model from the outside. A full 3D suite shows everything, once you have imported the file, set up lights and found the right panel. Maquette sits between the two: open a file and it is lit, sorted into parts and ready to inspect. Your files are only ever read, never changed.

![Posing the test figure with inverse kinematics](docs/images/rig.jpg)

## What it's for

- **Checking a model before it goes into a game or a mod.** Play every clip, watch the skeleton move, count the triangles, and find the plate that pokes through at the knee.
- **Keeping track of a folder full of models.** Watched folders become a grid of rendered pictures that you can search, sort and tag.
- **Showing work to other people.** Save screenshots with or without a background, turntable videos, and a video of the model assembling itself.
- **Studying how something is built.** Isolate a part, see through the rest, or pull the whole thing apart with one slider.

## What it does

| | |
|---|---|
| ![The library](docs/images/library.jpg) | ![Exploded view](docs/images/apart.jpg) |
| **Library.** Rendered thumbnails, search, sort, tags and watched folders. | **Take apart.** An exploded view, isolate, hide, and a see-through mode. |
| ![Playing a clip](docs/images/animate.jpg) | ![Damage by plate](docs/images/damage.jpg) |
| **Animate.** Clips by group, looping, crossfades, random idling, and things held in the hand. | **Damage.** Intact, worn, dented, wrecked or gone, for each plate, each area or the whole model. |

The blocky figure is the test model that comes with the app. The others in the library picture are [Khronos sample models](https://github.com/KhronosGroup/glTF-Sample-Assets) in the public domain (CC0).

**Rig.** Drag a hand, a foot, the hips or the gaze, and the joints follow within their limits. It works on top of a playing clip, and feet can be locked to the floor.

**Formats.** GLB and glTF 2.0 with skins, shapes, clips and textures, plus OBJ, STL, PLY and USDZ.

**Which controls you get depends on the file.** Any model gets the library, the viewer and exports. A skeleton adds posing, and animations add the player. Damage, the removable helmet, the assembly sequence and things in hand need a little extra data in the file: see [Model data](docs/MODEL-DATA.md).

## Get it

You need a Mac with Apple silicon and macOS 15 or later.

**Download:** take `Maquette-0.2.7.zip` from the [latest release](https://github.com/nullstate-io/maquette/releases/latest), unzip it and move Maquette to Applications. The app is notarized by Apple, so it opens like any other download: macOS asks once whether you want to open it.

**Or build it yourself**, with Xcode 27 or later:

```sh
git clone https://github.com/nullstate-io/maquette.git
cd maquette
scripts/make-app.sh          # makes build/Maquette.app
open build/Maquette.app
```

## Try it in a minute

No model at hand? Maquette can write one that uses every feature, the blocky figure in the pictures above:

```sh
mkdir -p ~/Models
/Applications/Maquette.app/Contents/MacOS/Maquette --write-test-figure ~/Models/figure.glb
```

If you built the app yourself, start the command with `build/Maquette.app` instead.

1. Open Maquette. It watches `~/Models` from the start, so the figure is already there. To add your own, drop files or folders on the window or press **Add models or folders**.
2. Double-click the figure to open it.
3. Go through the tabs on the right: **View**, **Take apart**, **Animate**, **Rig** and **Damage**.
4. In **Rig**, drag one of the ringed handles in the picture.

## Controls

| In the picture | |
|---|---|
| Drag | Turn |
| Right-drag or Shift-drag | Move |
| Scroll or pinch | Zoom |
| Click / double-click | Pick a part / look closer |

| Key | |
|---|---|
| Space | Play or pause |
| ← → | Step one frame |
| F / I / H | Focus on / isolate / hide the picked part |
| A | Show everything |
| Esc | Clear the selection |
| 1 to 7 | Camera presets |
| ⌘1 to ⌘5 | The tabs |
| ⌘S / ⇧⌘S | Screenshot / screenshot without a background |

Turntable and assembly videos are in the File menu.

## Good to know

- **Speed.** On a MacBook Pro with an M5 Max and a 120 Hz display, a textured character of 832,000 triangles averaged 111 to 120 frames a second in the real window. Older Macs haven't been measured. When the graphics chip is busy, moving pictures are drawn smaller; at rest they are always full size.
- **It's a viewer, not an editor.** Poses and damage last while the model is open. You can export pictures and videos, not changed models.
- **Private.** Nothing leaves your Mac. The library index lives in `~/Library/Application Support/com.nullstate.maquette`.

## For developers

Swift, SwiftUI and a Metal renderer of its own, with no web view and no third-party packages.

| Folder | |
|---|---|
| `Sources/ModelCore` | Loaders, rig and IK, animation, damage, library. No drawing, no UI. |
| `Sources/ModelRender` | The Metal renderer. Shaders are compiled at launch. |
| `Sources/ViewerApp` | The app. |
| `Sources/Fixtures` | Writes the test figure. |

`swift test` runs everything without putting a window on the screen. `scripts/audit.py model.glb` checks frame times against 60 fps. See the [changelog](CHANGELOG.md) for what's new.

## License

Maquette was created by Ian Miles Cheong.

MIT, Copyright (c) 2026 Ian Miles Cheong. See [`LICENSE`](LICENSE). The armor in the pictures, a fan tribute to Fallout's Power Armor, isn't part of this repository, and the license doesn't cover it.
