# Maquette

- The name and bundle id live only in `Sources/ModelCore/AppInfo.swift`; `scripts/make-app.sh` reads them from there. Never write the name anywhere else in code.
- `ModelCore` has no drawing and no UI, `ModelRender` no UI. Keep it so: the tests depend on it.
- Shaders are text, joined in filename order and compiled at launch. The structs in `Shaders/1-Types.metal` and `GPUTypes.swift` must stay the same.
- Rig math works on turns from rest in model axes; `Tests/ModelCoreTests/Data/{rig,ik_vectors,solver_vectors}.json` were made together: replace them as a set.
- The model's own data is `extras.maquette` (docs/MODEL-DATA.md); the older key `extras.setpiece` must keep working. It is z up, x = wearer's left, -y front; glTF is (x, z, -y). Convert with `fromPythonAxes`.
- One `@State` or `@Observable` variable per line: the macros in Swift 6.4 refuse lists.
- Look without a window: `CAPTURE_OFFSCREEN=1 CAPTURE_RENDER=out.png VIEWER_SHOW=library|view|apart|animate|rig|damage|bench|pace VIEWER_FILE=x.glb VIEWER_APPEARANCE=dark VIEWER_DO="clip=aim t=0.4"` (all words in `Services/Capture.swift`). Set `VIEWER_SUPPORT_DIR` and `VIEWER_EXPORT_DIR` so tests never touch the real library.
- `<app binary> --write-test-figure out.glb` writes a model with every feature. The pictures in `docs/images` are made from it and must not show anyone's private models.
- Build output goes to `build/` (ignored by git) or a folder given to `make-app.sh`, never into /Applications.
- Tests: `swift test`; in Release add `-Xswiftc -enable-testing`, or nothing builds and nothing runs. `VIEWER_SUIT=/path/suit.glb` also runs the tests that need a large armored model.
- `ViewerAppTests` runs the whole window without ordering it in. `AppDelegate.show()` is the only place that puts it on the screen; keep it so. Never start the binary by hand without `CAPTURE_OFFSCREEN=1`.
- Damage looks come from the `states` table (material ending, dent, wrecked); `StateLook.usual` is for files without it.
- The GPU timing tests fail when other jobs use the GPU. Check its load before believing them, and don't raise the limit.
- `scripts/tour.py model.glb [app]` opens a real window for 45 seconds. Ask whoever is at the Mac first. Offscreen tests can't show that a picture reached the display: this can.
- This repo is public: no keys, personal paths, machine names or private models in files, pictures or commit messages.
