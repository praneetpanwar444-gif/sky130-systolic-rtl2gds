"""Save pictures of the finished layout, metal layers only (KLayout, no window needed)."""
import sys
import pya, klayout.lay as lay

gds, out = sys.argv[1:3]
COLORS = [(68, 0x3b7dd8), (69, 0xd9822b), (70, 0x3aa76d), (71, 0xb5495b), (72, 0x8a6fc9)]   # met1 to met5
v = lay.LayoutView()
v.set_config('background-color', '#ffffff'); v.set_config('grid-visible', 'false')
v.set_config('text-visible', 'false'); v.set_config('cell-box-visible', 'false')
v.load_layout(gds, False)
v.clear_layers()
for num, col in COLORS:
    p = lay.LayerPropertiesNode()
    p.source = f'{num}/20@1'
    p.fill_color = p.frame_color = col
    p.dither_pattern = 0 if num < 71 else 2
    p.width = 1
    v.insert_layer(v.end_layers(), p)
v.max_hier()
cv = v.cellview(0); box = cv.cell.bbox(); u = cv.layout().dbu; c = box.center()
v.zoom_fit(); v.save_image(out + '_full.png', 1600, 1600)
r = 20.0; x, y = c.x * u, c.y * u - 40
v.zoom_box(pya.DBox(x - r, y - r, x + r, y + r)); v.save_image(out + '_zoom.png', 1400, 1400)
