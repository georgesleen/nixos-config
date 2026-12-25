---
name: jlcpcb-part-selection
description: >-
  Select electronic components, verify LCSC/JLCPCB stock and Basic-part status,
  size passives from datasheets with worst-case tolerance math, and add parts to
  George's gs-kicad-lib via partsmith. Use whenever choosing parts, reviewing a
  BOM, sizing resistor dividers/capacitors, or adding symbols to gs-kicad-lib.
---

# JLCPCB / LCSC Part Selection & Library Workflow (George's Style)

## Core Principles

1. **Requirements first, part numbers second:** Before locking in any IC or passive (even one in a draft BOM), derive the real system requirements—voltage/current/thermal margins, fault/reverse-current paths, and worst-case min/max tolerances. Run all sizing math in Python/sympy and present formulas in LaTeX.
2. **JLCPCB Basic parts first ($0 feeder fee):**
   - For **passives** (resistors, capacitors, common diodes, LEDs), always prefer **JLCPCB Basic parts** (e.g., UNI-ROYAL `0603WAF...T5E` 1% resistors, Basic X7R/X5R/C0G MLCCs) to avoid the $3.00/unique-part Extended feeder fee.
   - Never add an Extended passive when a Basic E24 value meets the worst-case tolerance window.
   - **Consolidate across the board:** Reuse identical MOSFETs, capacitors, and Basic resistors across subsystems on the same board whenever practical (don't worry about reusing Extended parts just because they already exist in `gs-kicad-lib`).
3. **Always verify stock & classification before adding:** Confirm both **LCSC in-stock availability** and **JLCPCB Basic vs. Extended** status before recommending a part or importing it into `gs-kicad-lib`.
4. **Use a persistent `research` subagent for datasheets:** When working through an IC datasheet (e.g., `VCAP`, `OV`/`UVLO`, `dV/dt`, compensation, layout), delegate the datasheet reading to a `research` subagent so raw search/PDF text doesn't pollute the main conversation context. **Keep that subagent alive** for follow-up questions on the same IC while designing that block.
5. **Log design reasoning:** Record selected parts, LCSC C-numbers, worst-case calculations, and fault-path guardrails in the project's `reasoning.md` scratchpad so they can be cleaned up into the top-level doc later.

## Adding Parts to `gs-kicad-lib` with `partsmith`

George's KiCad library lives at `/home/george-sleen/Documents/projects/gs-kicad-lib`.

```sh
cd /home/george-sleen/Documents/projects/gs-kicad-lib

# Add verified in-stock Basic passives (use --overwrite to upgrade an Extended passive to Basic)
.venv/bin/partsmith passive --non-interactive <LCSC_ID> [<LCSC_ID> ...]

# Always regenerate the index and validate after any change
.venv/bin/partsmith libraries-md
.venv/bin/partsmith validate
```

- **Ask before committing or pushing** changes in `gs-kicad-lib`.
- For ICs imported from EasyEDA/LCSC, follow the `kicad-symbol-cleanup` skill after importing.

## Quick Reference — Common JLCPCB Basic 0603 1% Resistors (UNI-ROYAL)

| Value | MPN | LCSC ID |
|---|---|---|
| `1k` | `0603WAF1001T5E` | `C21190` |
| `5.1k` | `0603WAF5101T5E` | `C23186` |
| `10k` | `0603WAF1002T5E` | `C25804` |
| `47k` | `0603WAF4702T5E` | `C25819` |
| `51k` | `0603WAF5102T5E` | `C23196` |
| `100k` | `0603WAF1003T5E` | `C25803` |
| `1M` | `0603WAF1004T5E` | `C22935` |
