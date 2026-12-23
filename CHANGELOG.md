# Changelog

## 0.2.7 (2026-12-23)
- The license file no longer mentions third-party code. Maquette has none.

## 0.2.6 (2026-12-23)
- The download is signed with a Developer ID and notarized by Apple, so macOS no longer blocks it.
- `scripts/notarize.sh` signs and notarizes a build.

## 0.2.5 (2026-12-23)
- Maquette now has the MIT license. The About window credits its creator, Ian Miles Cheong.

## 0.2.4 (2026-12-23)
- First public version, with a guide, a description of the model data and a download.
- A model's own data is now called `extras.maquette`. The older name, `extras.setpiece`, still works.
- The library no longer suggests folders of another app.
- `scripts/make-app.sh` builds into `build/` unless told otherwise.

## 0.2.3 (2026-12-23)
- Fixed: turning or moving a resting model with the mouse froze the picture until the hand stopped. It now follows on the next frame; so do changes of look.
- `scripts/tour.py` times the real window: it plays seven scenes on the screen and measures when each picture reached the display.

## 0.2.2 (2026-12-23)
- New app icon: a jointed figure on a turntable, clear in light, dark, tinted and clear styles. Its source is in `Resources/icon-src`.
- Moving pictures stay at full size while frames fit a 60 Hz beat. A lightly loaded GPU slows its clock, and the old limit mistook that for falling behind; it also never tried full size again.
- `scripts/audit.py` checks ten scenes against 60 fps. `VIEWER_SHOWN_LOG=file` records when each picture reached the display.

## 0.2.1 (2026-12-23)
- The helmet lamp goes when the plate it is bolted to is gone, instead of floating with its beam on.
- The Damage all slider follows damage set by area, by plate or at random.

## 0.2.0 (2026-12-23)
- Posing: the second hand stays on the rifle or sledgehammer while you move the other one; hold on, let go, or as the clip says. Props fade in and out where a clip picks them up or puts them down.
- Damage follows the model's own table of states: worn plates have their own look, and merged game-engine files take damage too. Files without a table work as before.
- USDZ files keep their colors, metal, roughness, normals and textures.
- Library: files with the same name show their folder, scratch files stay out (a switch in the sort menu shows them), files that vanish unopened leave the list, dark models get visible thumbnails, and counts match the viewer.
- Smoothness: the window never waits for the graphics chip. When it is busy, moving pictures are drawn smaller; at rest they are always full size.
- Large models open much faster: the 252 MB suit takes about 1.4 seconds.
- Helmet off hides the whole helmet in merged files. Finger joints have plain names.
- Fixed: folder watching could crash when a library closed. An unknown command-line option now prints help instead of opening a window.

## 0.1.0 (2026-12-22)
First version: library, GLB/glTF, OBJ, STL, PLY and USDZ loading, Metal renderer, part list, exploded view, suit-up, clips, rig with IK, damage, helmet, screenshots and videos.
