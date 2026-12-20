#!/usr/bin/env python3
"""Text -> SVG path outline in Nunito ExtraBold, with kerning. Usage: make_wordmark.py <font.ttf> <text> [--size N]"""
import sys, io
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen
import uharfbuzz as hb

font_path, text = sys.argv[1], sys.argv[2]
size = float(sys.argv[sys.argv.index("--size") + 1]) if "--size" in sys.argv else 136.0
PAD = 16.0
font = instantiateVariableFont(TTFont(font_path), {"wght": 800})
buf_io = io.BytesIO(); font.save(buf_io)
face = hb.Face(buf_io.getvalue()); hbfont = hb.Font(face)
buf = hb.Buffer(); buf.add_str(text); buf.guess_segment_properties()
hb.shape(hbfont, buf, {"kern": True, "liga": False})
scale = size / font["head"].unitsPerEm
glyphs = font.getGlyphSet(); order = font.getGlyphOrder()
fmt = lambda v: ("%.2f" % v).rstrip("0").rstrip(".") if "." in ("%.2f" % v) else "%.2f" % v
pen = SVGPathPen(glyphs, ntos=lambda v: fmt(v + 0.0))
bounds = BoundsPen(glyphs)
x = 0.0
for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
    name = order[info.codepoint]
    t = (scale, 0, 0, -scale, (x + pos.x_offset) * scale, -pos.y_offset * scale)
    glyphs[name].draw(TransformPen(pen, t)); glyphs[name].draw(TransformPen(bounds, t))
    x += pos.x_advance
advance = x * scale
print("PATH", pen.getCommands())
print("ADVANCE %.2f" % advance)
print("BOUNDS", " ".join("%.2f" % v for v in bounds.bounds))
print("VIEWBOX x=%.2f y=%.2f w=%.2f h=%.2f" % (-PAD, -128, advance + 2 * PAD, 160))
