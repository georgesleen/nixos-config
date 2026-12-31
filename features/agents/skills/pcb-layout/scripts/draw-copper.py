"""Draw the copper of each layer side by side: draw-copper.py BOARD PNG X0 Y0 X1 Y1 (mm)."""

import sys

import pcbnew
from PIL import Image, ImageDraw

PIXELS_PER_MM = 40
GAP = 20
COLORS = ["#e05050", "#e0b040", "#50c080", "#c070e0", "#40c0d0", "#5090ff"]
PAD, VIA, BACKGROUND = "#66707a", "#c8c8c8", "#0b0e11"


def main(path: str, png: str, x0: float, y0: float, x1: float, y1: float) -> None:
    board = pcbnew.LoadBoard(path)
    layers = list(board.GetEnabledLayers().CuStack())
    width, height = int((x1 - x0) * PIXELS_PER_MM), int((y1 - y0) * PIXELS_PER_MM)
    sheet = Image.new("RGB", (len(layers) * (width + GAP) - GAP, height), "#404850")

    def size(value: int) -> int:
        return max(2, int(pcbnew.ToMM(value) * PIXELS_PER_MM))

    def place(point: pcbnew.VECTOR2I) -> tuple[float, float]:
        return (pcbnew.ToMM(point.x) - x0) * PIXELS_PER_MM, (pcbnew.ToMM(point.y) - y0) * PIXELS_PER_MM

    for index, layer in enumerate(layers):
        panel = Image.new("RGB", (width, height), BACKGROUND)
        draw = ImageDraw.Draw(panel)
        for footprint in board.GetFootprints():
            for pad in footprint.Pads():
                if pad.IsOnLayer(layer):
                    box = pad.GetBoundingBox()
                    draw.rectangle([*place(box.GetOrigin()), *place(box.GetEnd())], fill=PAD)
        for track in board.GetTracks():
            if track.Type() == pcbnew.PCB_VIA_T:
                x, y = place(track.GetPosition())
                radius = size(track.GetWidth(layer)) / 2
                draw.ellipse([x - radius, y - radius, x + radius, y + radius], fill=VIA)
            elif track.GetLayer() == layer:
                draw.line(
                    [*place(track.GetStart()), *place(track.GetEnd())],
                    fill=COLORS[index % len(COLORS)],
                    width=size(track.GetWidth()),
                )
        sheet.paste(panel, (index * (width + GAP), 0))
    sheet.save(png)
    print("layers:", ", ".join(board.GetLayerName(layer) for layer in layers))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], *map(float, sys.argv[3:7]))
