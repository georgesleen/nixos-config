---
name: kicad-symbol-cleanup
description: >-
  Clean up imported KiCad symbols (especially EasyEDA/LCSC imports) to match
  George's schematic symbol conventions, verify visually via kicad-cli PNG
  rendering, and check for ngspice-compatible SPICE models. Use when asked to
  clean up, redraw, polish, or review a newly imported KiCad symbol or check
  SPICE models for parts in gs-kicad-lib.
---

# KiCad Symbol Cleanup & SPICE Check

Clean up raw EasyEDA/LCSC or stock symbols in `gs-kicad-lib` into readable,
KiCad-idiomatic symbols that pass `make validate` and look clean on schematics.

## 1. Functional Pin Layout

- **Power flow left → right across the top**: place primary power input (`IN`,
  `VIN`, `VS`) at top-left and primary power output (`OUT`, `VOUT`, `SRC`)
  directly across at top-right so power rails run straight horizontally.
- **Ground at the bottom**: place `GND` centered on the bottom edge pointing up
  (`angle 90`), so a single ground symbol drops cleanly beneath it.
- **Functional grouping with breathing room** (strict 2.54 mm grid, 2.54 mm pin
  length):
  - **Left side**: input power, enable/UVLO/OVLO threshold dividers (right below
    `IN`/`VS`), current-limit/timer passives near bottom-left, `NC` pins tucked
    at bottom-left.
  - **Right side**: output power, open-drain status flags (`PG`, `~{FLT}`),
    gate-drive/charge-pump pins (`GATE`, `VCAP`), output slew-rate (`DVDT`).
  - Leave at least 2.54–5.08 mm gaps between functional groups.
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

## 5. Visual & Field Verification

1. Run `make validate` in `gs-kicad-lib` and confirm 0 errors (and 0 warnings
   on the cleaned-up symbol).
2. Render the symbol to PNG via `partsmith.preview.render_symbol_png`
   (`kicad-cli sym export svg` + `magick`) and **visually inspect the PNG** to
   verify there are no text/pin overlaps or alignment issues.
3. Remind the user to reload the library (or restart KiCad if a new library was
   created, or **Update Symbol…** on already-placed instances).
