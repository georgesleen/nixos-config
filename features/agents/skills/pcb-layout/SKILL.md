---
name: pcb-layout
description: >-
  Place, route and check a KiCad PCB from scripts, in George's layout style.
  Covers placement cells, stackup and fab limits, the KiCadRoutingTools
  autorouter, a repeating pattern for a dense block, straightening, supply
  polygons, and the checks before a board is shown. Use when asked to place,
  route, autoroute, tidy or review a board layout.
---

# PCB layout

## Rules of the work

- George places or approves the placement first. Route only after that.
- George edits boards by hand, so the file is the source of truth. Before a
  write, make sure that KiCad is closed (`pgrep -x kicad`, `pgrep -x pcbnew`,
  no `~*.lck` file that you did not make) and that the file is unchanged since
  you last read it.
- Work on a copy in the scratchpad. Copy `.kicad_pro` and `.kicad_dru` with the
  board, because the net classes and rules are in them. Write the real file
  only after George sees the result.
- Say which parts you moved from an approved placement, and how far.
- Show a picture at each stage. A count of open nets does not show an ugly
  board.

## Placement style

- Each IC is a cell: its passives sit at the pins that they serve, courtyards
  edge to edge, and the cell is a KiCad group.
- Repeated channels are exact copies in a straight row or column.
- The MCU is in the middle. Each connector is on the edge beside its block.
- Angles are multiples of 90 degrees.
- Keep switching converters away from USB and analog lines.
- Leave the space for vias. A dense block needs a via for almost every pin, so
  a capacitor in the gap between two ICs can block the whole pattern. Turn it
  flat between the rows instead.

## Stackup and fab limits

- Four layers are signal, GND, power, signal. The power layer holds the main
  rail, with polygons for the other rails where their loads sit together.
- USB and analog lines run on the front, above GND. Where one must use the
  back, no polygon gap crosses it, and a capacitor from the rail to GND is near
  its via.
- Look up the limits before you choose rules, because they and the prices
  change: [capabilities](https://jlcpcb.com/capabilities/pcb-capabilities) and
  [impedance stackups](https://jlcpcb.com/impedance).
- Check the board thickness against the layer count before you propose more
  layers. JLCPCB lists 0.8 mm controlled impedance for four layers, and starts
  six layers at 1.2 mm. An M.2 style edge needs 0.8 mm.
- Try the default rules first, then finer ones. A via of 0.45 mm with a 0.2 mm
  hole and a track of 0.1 to 0.127 mm fit where 0.6/0.3 mm and 0.2 mm do not.
- Compute the width of each impedance line from the real stackup.

## Order of routing

1. Decide the direction of each layer, for example nodes vertical on the back
   and selects horizontal on the power layer.
2. Route the critical lines: USB pairs, 50 ohm lines, converter loops.
3. Route each dense repeated block as a pattern (next section) and lock it.
4. Run the autorouter for the rest.
5. Straighten, pour GND, check.

If the autorouter leaves many nets open, list them by block before you change
options. When most of them meet in one block, more time or another router does
not help: that block needs a pattern, more room, or other pin assignments. A
swap of equal channels is a schematic change, so ask George.

Before step 2, decide what the autorouter cannot add later:

- Plan the self-test, test points and fiducials as part of the placement.
- Route the fan of a card edge or connector first, and the lines in narrow
  pockets.
- Put protection chips in line with the pair. Swap their channels, and those of
  muxes, when that removes crossings.
- Tell the router about the board edge, part bodies and non-plated holes.

Add one connection at a time to a full board, and undo the step if another net
opens. Keep each result, and continue from the one with the fewest open nets.

## Return paths

KiCad cannot judge a return path: the net stays connected, and all checks pass.

- A fast line that changes its reference plane needs a ground via close to its
  own via, with ground on both planes around it. Lock the ground via, and write
  a test that reads the board file and fails without it.
- No track runs in the ground layer under a controlled line.
- Keep pours clear of a controlled line by more than its height above the plane,
  or its impedance changes.
- Fill the inner layers under gold fingers, so the card has an even thickness.
- Join lost pieces of a ground pour with vias.
- Equal tracks do not give an equal result. Simulate the real copper again after
  each layout change, also when the critical tracks did not move.

## A pattern for a repeated block

Solve one cell that tiles, then stamp it on each copy.

- Make the cell as large as one row and column pitch, on a 0.05 mm grid, and
  let its edges wrap. Route all nets of the cell by negotiated congestion
  (rip up, raise the cost of shared places, route again), from many random
  starts in parallel.
- A line that leaves one edge must enter the other edge at the same place and
  on the same layer. This is also true for a family of lines that shifts by one
  position per column.
- The same line in the next row or column is often another net, so it needs
  clearance to itself. A line that crosses the edge as one wire is not a
  conflict.
- Outer copies differ: the board edge, the neighbours of the block, the lines
  that end there. Give those parts to the solver as obstacles, or leave that
  piece out of the outer copy.
- Lock the tracks and put them in one group.

## Straightening

Do this for every pattern and every autorouted board. George dislikes kinks.

- Route each line again with the others fixed. Cost: length, plus a high price
  for each bend and each via. Forbid turns above 90 degrees.
- Move the lanes and vias too, and rip two or three lines at once. A line alone
  often cannot improve.
- A line crosses a cell edge straight, with no bend there.
- Stop when several random starts find nothing better.
- Clean the cell, not the copies, so the copies stay equal.

## Supply polygons

Signal tracks on a power layer can cut a polygon into pieces, and each piece
can still hold a via. KiCad stops its list at 499 open connections, so a cut
polygon can stay hidden on a board that is not finished. Count the pieces:

    scripts/kicad-python scripts/polygon-islands.py board.kicad_pcb

A passage needs two clearances plus the minimum width of the zone. While you
straighten, treat the passage as a line of its own, so that it stays open.

## Autorouter

[KiCadRoutingTools](https://github.com/drandyhaas/KiCadRoutingTools) reads the
board and its rules directly. Use the prebuilt `rust_router/grid_router.so`;
do not build it. It needs Python with numpy, scipy, shapely and pillow.

    python py_router/autoroute.py in.kicad_pcb out.kicad_pcb \
      --board-rules --keep-placement --dry-run

- Read the plan of `--dry-run` first: layers, planes, pairs and widths.
- `--plane-layer-cost 3` lets signals use the inner layers at a higher cost. By
  default they stay out of the planes.
- It keeps locked tracks.
- A large board needs up to an hour. Run it in the background with `nice` and a
  time limit, two variants at a time. Each finished step is a board in
  `out.kicad_pcb.autoroute/`, so a stopped run still gives a result.
- Judge the result with KiCad, not with the summary of the router.

## Checks before you show a board

- `scripts/drc-summary board.kicad_pcb` prints the KiCad errors by type and
  place. Shorts, clearance, hole and courtyard errors must be zero.
- For the real number of open connections use
  `GetConnectivity().GetUnconnectedCount(False)`, not the list of `kicad-cli`.
- `scripts/kicad-python scripts/draw-copper.py board.kicad_pcb out.png X0 Y0 X1 Y1`
  draws the copper of each layer side by side. Look at it.
- Check the saved file as it is, and again with refilled zones.
- A router that reports zero open nets is not proof. KiCad decides.
- Loose track ends and vias are removed one at a time, with a count of the open
  nets after each.
- Measure the track length on the ground layer, and the width of each
  controlled line.
- Each USB pair is coupled along its length, has the right width, and has no
  long stub.
- Then simulate where it matters: DC drop with padne, impedance and crosstalk
  with openEMS, heat with Elmer.

## Traps in the KiCad API

- `LoadBoard` takes the rules from the `.kicad_pro` with the same name. A zone
  fill uses those rules, so a copy without its project file fills wrongly.
- `GetConnectedItems` returns the whole net, not only the items that touch.
- Tracks that overlap without a shared end point can lose contact in KiCad. Let
  the ends meet exactly.
- Without the library path variables, the rule check reports false errors.
- `BuildConnectivity` can give a track the net of the pad that it touches. A
  short can then look like an open net. Check that each net joins its own pads.
- `kicad-cli` leaves a `~*.lck` file. Remove only the one that your run made.
- To change a text, delete its `render_cache` block too.
