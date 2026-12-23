# Model data

Maquette reads plain glTF. A file can also describe itself in a block called `maquette`, in the `extras` of its root node (or of the scene, the asset or the file). That block switches on damage, the removable helmet, the assembly sequence, clip titles and things in hand. Every field is optional, and a missing one only hides its control.

The quickest way to learn the format is to look at a file that uses it:

```sh
Maquette.app/Contents/MacOS/Maquette --write-test-figure figure.glb
```

```json
{
  "extras": { "maquette": {
    "version": 2,
    "title": "Test figure",
    "helmet": "helmet",
    "areas":  { "torso": "Torso", "boot": "Boots" },
    "zones":  { "chest": ["torso_chest_plate"], "boot_l": ["boot_shell_left"] },
    "damage": { "torso_chest_plate": { "morph": "dented", "wrecked": "torso_chest_plate__wrecked" } },
    "clips":  { "aim": { "title": "Take aim", "group": "Rifle", "loop": false, "next": "aim_hold", "prop": "rifle" } }
  } }
}
```

**Axes.** Vectors inside the block are z up, with the front at -y and the wearer's left at +x, in meters and degrees. The glTF geometry around it stays y up as usual: a point (x, y, z) here is (x, z, -y) there.

| Field | What it holds |
|---|---|
| `title` | The name shown in the library and the window. |
| `helmet` | The node that comes off as one object, with everything below it. |
| `areas` | The first word of a part's name, and the heading it is listed under. |
| `zones` | An area name and the parts in it, for damage by area. End a name in `_l` or `_r` for the sides. |
| `damage` | For each part, the shape that dents it (`morph`, a morph target's name) and the node to show when it is wrecked (`wrecked`). |
| `states` | What each damage state does, as a list of `{ "state": 0-3, "material": suffix, "dent": weight, "wrecked": true or false }`. The suffix picks a twin material, such as `plate_damaged` for `plate`. Without this table, 1 uses `_worn`, 2 `_damaged` with the dent, and 3 `_damaged` with the wrecked node. |
| `clips` | For each animation, `title`, `group`, `loop`, `next` (the clip that follows), `prop`, and `events` as a list of `{ "f": frame at 30 fps, "e": name }`. A clip called `injured_<name>` becomes the injured version of `<name>`. |
| `assembly` | The steps of the assembly sequence: `t` title, `m` a pattern for part names, `d` the direction it arrives from, `dist` how far in centimeters, `side` 1 for left and right together, `split` `x` or `y` for halves. |
| `explode` | An offset for each part, to replace the calculated exploded view. |
| `rig` | `joints` (name, limit, and degrees of freedom with `axis`, `min` and `max`), `ik` (the arm, leg and look chains) and `helpers` (plates that ride along with a joint). Without it, any skinned model gets a free rig built from its joints. |
| `props` | Things that can be held: which `hand`, where it sits (`in_socket`), and the `grips`. The model can live in the same file as nodes called `prop_<name>…`, or beside it as `<name>.glb`. |

Models made before 0.2.4 call the block `setpiece`. That name still works.
