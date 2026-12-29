---
name: kicad-symbol-cleanup
description: >-
  Clean up imported KiCad symbols (especially EasyEDA/LCSC imports) to match
  George's schematic symbol conventions, verify visually via kicad-cli PNG
  rendering, and check for ngspice-compatible SPICE models. Use when asked to
  clean up, redraw, polish, or review a newly imported KiCad symbol or
  footprint, or check SPICE models for parts in gs-kicad-lib.
---

# KiCad Symbol Cleanup & SPICE Check

Clean up raw EasyEDA/LCSC or stock symbols in `gs-kicad-lib` into readable,
KiCad-idiomatic symbols that pass `make validate` and look clean on schematics.

## 1. Functional Pin Layout

- **Start from the datasheet's "Simplified Schematic" / "Typical Application"**:
  use the datasheet's application diagram as the primary reference for which
  side and vertical order each pin belongs on so external passives wire straight
  in with minimal crossings (e.g. on a buck converter: `VIN`, `EN`, `SS/TR`,
  `RT/CLK`, `COMP` on the left; `PWRGD`, `BOOT` *above* `PH`/`SW`, and
  `VSENSE`/`FB` below `PH`/`SW` on the right).
- **Power flow left → right**: place primary power input (`IN`, `VIN`, `VS`) at
  top-left and primary power output (`OUT`, `VOUT`, `PH`/`SW`, `SRC`) on the
  right so power rails flow cleanly left-to-right.
- **Ground at the bottom**: place `GND` centered on the bottom edge pointing up
  (`angle 90`), so a single ground symbol drops cleanly beneath it (even when a
  datasheet's simplified schematic draws `GND` on a side edge). Stack thermal
  exposed pads (`EP`) hidden at the same coordinate as `GND` when internally or
  always tied to `GND`.
- **Space passive-bridged pin pairs to exact passive symbol height (`7.62 mm`)**:
  resistors (`GS_Resistor_*`) and capacitors (`GS_Capacitor_*`) in
  `gs-kicad-lib` have a pin-to-pin span of **`7.62 mm`** (`+3.81` to `-3.81`,
  i.e. `3 × 2.54 mm`). Size vertical spacing between pins bridged by a resistor
  divider or cap to **exact `7.62 mm`** so the divider fits straight on-grid
  with zero wire jogs:
  - `VOUT` / `PH` (`SW`) → `FB` / `VSENSE` / `ADJ`: **`7.62 mm`** (fits `R_top`
    of the feedback divider directly between the output rail and `FB`).
  - `VIN` → `EN` (when `EN` takes a UVLO divider from `VIN`): **`7.62 mm`**.
  - `BOOT` / `BST` → `PH` / `SW`: **`7.62 mm`** (`BOOT` above `PH`, fitting
    either a vertical or horizontal bootstrap capacitor cleanly).
- **Functional grouping with breathing room** (strict 2.54 mm grid, 2.54 mm pin
  length):
  - **Left side**: input power, enable/UVLO/OVLO threshold dividers (right below
    `IN`/`VS`), configuration/compensation/timer passives clustered near
    bottom-left (`SS/TR`, `RT/CLK`, `COMP` in order so the widest RC network sits
    lowest with clear space to `GND`), `NC` pins tucked at bottom-left.
  - **Right side**: status flags (`PWRGD`/`PG`, `~{FLT}`), bootstrap/gate-drive
    pins (`BOOT` above `PH`, `GATE`, `VCAP`), output power, feedback (`FB` /
    `VSENSE`).
  - Leave at least 2.54–5.08 mm gaps between unrelated functional groups (and
    `≥ 7.62 mm` below an `EN` UVLO divider before lower passives).
- **Electrical pin types**: replace EasyEDA's `unspecified` on every pin with
  proper KiCad types (`power_in`, `power_out`, `input`, `output`,
  `open_collector`, `bidirectional`, `passive`, `no_connect`). Rename `N.C` to
  `NC` with type `no_connect`.
- **Copy existing custom shapes when matching a family**: for connectors or
  variants of an existing custom symbol (e.g. `XT60_M` → `XT60_M_Horizontal`),
  preserve the custom outline and pin polarity; check footprint pad numbers
  before moving or adding shield/mounting pins (`SH`, stacked with second pin
  hidden if multiple tabs share a net).

## 2. Graphics & In-Symbol Clarity

- **Remove EasyEDA's pin-1 dot circle** inside the rectangle.
- **Body style**: 0.254 mm outline stroke (`(stroke (width 0.254) (type default))`)
  and `(fill (type background))`, sized wide enough that left and right pin
  labels never crowd each other.
- **Reference & Value**: center both cleanly above the top edge so they never
  collide with a bottom `GND` pin.
- **In-symbol functional label**: add a concise centered `(text ...)` label in
  the open upper/middle body so anyone reading the schematic immediately knows
  what the part does without looking up the MPN (e.g. `eFuse\n2.7-23V 5.5A`,
  `Reverse Polarity\nController\n3.2-65V`, `Ideal Diode\nController`).
- **Simple functional glyph** where helpful (e.g. an IEC fuse box along the
  `IN → OUT` path for an eFuse).

## 3. Metadata & Searchability

- **Symbol name**: keep the MPN for ICs (per `CLAUDE.md`, `/` → `_`), and
  `<Type>_<Package>_<Value>` for passives.
- **Datasheet**: strip tracking/redirect query strings (e.g. Baidu/LCSC
  referrers) so the URL is clean.
- **Description & keywords**: replace vague LCSC descriptions with a clear,
  searchable summary including function, voltage/current rating, key features,
  and package. Populate `ki_keywords` (synonyms users search for in KiCad's
  chooser) and `ki_fp_filters`.
- **Hidden procurement fields**: keep `Manufacturer`, `MPN`, `LCSC ID`,
  `Package`, `Datasheet`, `Description`, `Footprint`, and override fields
  `(hide yes)`.

## 4. SPICE Model Check

- Check the manufacturer's product page for an **unencrypted** SPICE model
  compatible with KiCad's `ngspice`.
- **If an unencrypted model exists**: download into `spice-models/` and wire
  `Sim.Library` (`${GS_SPICE_MODEL_DIR}/...`), `Sim.Name`, `Sim.Device`, and
  `Sim.Pins`.
- **If only a PSpice-encrypted model exists** (common for TI power ICs): set
  `SPICE Warning Override` to
  `"TI PSpice model is encrypted (incompatible with ngspice)"` (or vendor
  equivalent) and mention that a custom behavioral `.SUBCKT` is an option if
  simulation is needed.
- **Connectors / mechanical parts**: set `SPICE Warning Override` to
  `"Connector"` (or appropriate reason).

## 5. Footprint Conventions

Apply these to every footprint George's library adds or edits, including
EasyEDA imports and stock copies. gs-kicad-lib sets them in `partsmith.toml`
`[tool.partsmith.footprint]`: run `partsmith fp fix <file>` on a new footprint,
then `partsmith fp check` (0 problems) and `partsmith fp render <file> -o
<png>`, and inspect the PNG.

- **Text size:** Reference (`F.SilkS`) and Value (`F.Fab`) are
  `0.6 x 0.6 mm` with `0.15 mm` thickness, not KiCad's default `1 x 1 mm`.
  The `${REFERENCE}` user text on `F.Fab` is also `0.6 mm` unless it does not
  fit inside the body outline; then it takes the largest size that fits, with
  thickness a quarter of the size. Hidden fields (Datasheet, Description,
  LCSC) keep their default size.
- **Pin 1 marker:** every footprint with three or more pins gets a small
  filled silkscreen arrow pointing at pin 1, never a dot or circle. Draw it
  as an `fp_poly` triangle on `F.SilkS` with `(fill yes)` and a `0.1` to
  `0.12 mm` stroke, about `0.5 mm` wide and `0.25` to `0.33 mm` long, outside
  pad 1 with `0.2 mm` clearance to copper and its tip toward pad 1 (the KiCad
  stock SOT-23 arrow is the reference shape). Two-terminal parts (R, C, L,
  ferrite, diode, LED) get no arrow; diodes and LEDs keep the cathode bar. A
  silkscreen dot that marks pin 1 or winding polarity on any footprint
  becomes an arrow. Remove EasyEDA's pin-1 dots and circles on silkscreen.
  A stock hollow triangle that points at pad 1 is an arrow too; keep it.
- **Format:** save new footprints in the current KiCad format (run
  `kicad-cli fp upgrade` on EasyEDA `(module ...)` output).
- **Verify:** in the PNG, the arrow is visible, clears the pads, and points
  at pin 1.
- **Courtyard:** it encloses every pad and the body, with 0.25 mm of clearance
  (0.15 mm is the least, for 0201 and 0402 parts). EasyEDA draws the body
  outline on `F.CrtYd`, which leaves the pads outside. `partsmith fp fix` moves
  that outline to `F.Fab` and draws a real courtyard. Without this, DRC lets
  another part sit on the pads. Compare the `F.Fab` outline with the package
  size in the datasheet.
- **No stock footprint links:** a symbol's Footprint field names a `GS_`
  footprint, because `fp check` covers only this library. Copy a KiCad stock
  footprint into the library, run `fp fix` on it, and link to the copy. This
  also applies to test points, jumpers, and mounting holes on a board.
  `partsmith validate` reports links to other libraries and to footprints that
  do not exist.
- **EasyEDA cleanup:** check that silkscreen never crosses copper and that
  `${REFERENCE}` sits at the body center. When KiCad ships a footprint for the
  same part, start from the stock footprint instead.
- **Placed parts:** a library fix reaches a board only through **Update
  Footprints from Library**. Tell George which boards need it.

## 6. Visual & Field Verification

1. Run `make validate` in `gs-kicad-lib` and confirm 0 errors (and 0 warnings
   on the cleaned-up symbol).
2. Render the symbol to PNG via `partsmith.preview.render_symbol_png`
   (`kicad-cli sym export svg` + `magick`) and **visually inspect the PNG** to
   verify there are no text/pin overlaps or alignment issues.
3. Remind the user to reload the library (or restart KiCad if a new library was
   created, or **Update Symbol…** on already-placed instances).
