---
name: d2-system-diagrams
description: >-
  Create clean, minimal system-level architecture diagrams in D2 using George's
  d2-gridlayout simulated-annealing placer and orthogonal SVG router. Use whenever
  creating or updating system block diagrams, hardware/firmware architecture
  diagrams, or power/signal flow diagrams for projects, notes, or the portfolio.
---

# D2 System Diagrams (George's Style)

## Core Principles

1. **Less is more:** Capture the whole system mental model cleanly without diving into implementation weeds. Keep box labels short (1–3 lines max) and avoid cluttering boxes with long parenthetical lists.
2. **Orthogonal / PCB-trace routing:** Never use curved splines. Use 90° orthogonal lines with clean rounded corners via `d2-gridlayout` + D2's TALA layout engine.
3. **Label placement:** Edge labels must sit centered on the **straight horizontal leg** they belong to (not on the overall path centroid near a bend). `d2-gridlayout route` handles this automatically for every edge listed in `[routes]`.
4. **Directional flow & semantics:** Power flows down (`pwr = "down"`), signals/data flow left-to-right (`sig = "right"`), and feedback/verification loops are `free`. Use bidirectional arrows (`<->`) for two-way buses/paths (I²C, USB data, regen power), and dashed borders (`style.stroke-dash: 5`) for optional blocks (e.g., optional sensors/encoders).
5. **Even port spacing & clean exits:** `d2-gridlayout route` gives two blocks that face each other a straight line, then spaces the other ports on a shared block side evenly between the straight ones (ordered by the opposite block's position so lines don't cross) and moves D2 label-mask cutouts for all font sizes. Use `center = true` on L-routes when you explicitly want an edge to exit dead-center, and `offset` / `split` for manual tuning.
6. **Always visually inspect rendered SVGs:** After running `d2-gridlayout route`, rasterize the SVG to PNG (e.g. `magick -density 150 <name>.svg /tmp/preview.png`) and inspect it before finishing—check for box-title overflows, lines crossing box headers, and tight spacing. (`d2-gridlayout route` supports `offset` and `split` on Z-routes, and left-aligns vertical-only edge labels to the right of the line.)
7. **Keep the user in the loop:** Open or refresh the rendered SVG on screen (e.g., via `xdg-open` or a live dev server) so the user can review layout, density, and label placement interactively.

## Tooling & Build Pipeline

George's `d2-gridlayout` tool lives at `/home/george-sleen/Documents/projects/d2-gridlayout/.venv/bin/d2-gridlayout`.

For every diagram `<name>.d2`, pair it with a `<name>.rules.toml` and run the 3-step pipeline:

```sh
D2_GRID=/home/george-sleen/Documents/projects/d2-gridlayout/.venv/bin/d2-gridlayout

$D2_GRID layout <name>.d2 --rules <name>.rules.toml
d2 <name>.d2 <name>.svg
$D2_GRID route <name>.svg --rules <name>.rules.toml
```

### Rules File (`<name>.rules.toml`) Tips

- **`[grid]`**: Set `rows`, `cols`, `col_px` (typically `300`–`420`), and `row_px` (typically `130`–`160`).
- **`[directions]`**: Map edge classes (`pwr = "down"`, `sig = "right"`, `ana = "right"`, `free = "free"`, `default = "free"`).
- **`[pins]`**: Pin the key structural anchor blocks (`node = [row, col]`) so the layout reads naturally left-to-right / top-to-bottom.
- **`[boxes]`**: Use top-level background boxes (declared *first* in `.d2` so they draw underneath) instead of nested D2 containers, because TALA routes lines cleanly across flat nodes + background boxes.
- **`[routes]`**: List edges to hand-route with `{exit = "right", enter = "left"}` (or `top`/`bottom`, optional `gap`, `offset`, `center = true`). Every edge in `[routes]` gets clean orthogonal rounded-corner routing AND its label centered on the longest horizontal leg.

## Standard Visual Palette (`.d2` classes)

Use George's consistent color language across all diagrams:

```d2
vars: {
  d2-config: {layout-engine: tala}
}

classes: {
  power:   {label.near: center-center; width: 220; height: 64; style: {fill: "#f8d7d3"; stroke: "#c0392b"; stroke-width: 2; border-radius: 6; font-size: 18; font-color: "#111"}}
  control: {label.near: center-center; width: 220; height: 64; style: {fill: "#d6e4fa"; stroke: "#2c5aa0"; stroke-width: 2; border-radius: 6; font-size: 18; font-color: "#111"}}
  sense:   {label.near: center-center; width: 220; height: 64; style: {fill: "#d7efd4"; stroke: "#2e7d32"; stroke-width: 2; border-radius: 6; font-size: 18; font-color: "#111"}}
  verify:  {label.near: center-center; width: 220; height: 64; style: {fill: "#fdf6dc"; stroke: "#b8860b"; stroke-width: 2; border-radius: 6; font-size: 18; font-color: "#111"}}
  neutral: {label.near: center-center; width: 220; height: 64; style: {fill: "#ffffff"; stroke: "#555555"; stroke-width: 2; border-radius: 6; font-size: 18; font-color: "#111"}}

  board:   {label.near: top-left; style: {fill: "#f6f6f6"; stroke: "#888888"; stroke-width: 2; border-radius: 10; font-size: 18; bold: true; font-color: "#333"}}
  region:  {label.near: top-left; style: {fill: "#fdf6dc"; stroke: "#b8860b"; stroke-width: 2; stroke-dash: 6; border-radius: 10; font-size: 18; bold: true; font-color: "#7a5a05"}}

  free: {}
  pwr:  {style: {stroke: "#b03a2e"; stroke-width: 2; font-size: 15; font-color: "#7b241c"}}
  sig:  {style: {stroke: "#2c5aa0"; stroke-width: 2; font-size: 15; font-color: "#1f3f73"}}
  ana:  {style: {stroke: "#2e7d32"; stroke-width: 2; font-size: 15; font-color: "#1b5e20"}}
  dash: {style: {stroke: "#b8860b"; stroke-width: 2; stroke-dash: 4; font-size: 15; font-color: "#7a5a05"}}
}
```
