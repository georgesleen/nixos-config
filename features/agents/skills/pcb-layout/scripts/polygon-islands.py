"""Print the pieces of each filled zone: area in mm2 and joined vias and holes."""

import sys

import pcbnew

EDGE = pcbnew.FromMM(0.3)


def main(path: str) -> None:
    board = pcbnew.LoadBoard(path)
    pads = [p for f in board.GetFootprints() for p in f.Pads() if p.HasHole()]
    vias = [t for t in board.GetTracks() if t.Type() == pcbnew.PCB_VIA_T]
    for zone in board.Zones():
        if zone.GetIsRuleArea():
            continue
        points = [i.GetPosition() for i in pads + vias if i.GetNetCode() == zone.GetNetCode()]
        for layer in zone.GetLayerSet().CuStack():
            fill = zone.GetFilledPolysList(layer)
            pieces = sorted(
                (
                    (round(fill.Outline(i).Area() / 1e12, 2), sum(fill.Contains(p, i, EDGE) for p in points))
                    for i in range(fill.OutlineCount())
                ),
                reverse=True,
            )
            joined = [p for p in pieces if p[1]]
            print(
                f"{zone.GetNetname()} {board.GetLayerName(layer)}: {len(joined)} pieces with a via, {len(pieces)} in all; (area, vias) {joined[:12]}"
            )


if __name__ == "__main__":
    main(sys.argv[1])
