# v2: cleaner, fewer strokes. Usage: python3 make_logos_v2.py <out_dir>
import math, sys, os, importlib.util
spec = importlib.util.spec_from_file_location("v1", os.path.join(os.path.dirname(__file__), "make_logos.py"))
src = open(spec.origin).read().split("os.makedirs(OUT")[0].replace("OUT = sys.argv[1]", "")
ns = {}; exec(src, ns); Sketch = ns["Sketch"]
W = 3.0  # one confident line weight
class Clean(Sketch):
    # steadier hand: a light wobble, not a shaky one
    def stroke(self, pts, closed=False, width=2.2, double=False):
        self.paths.append((ns["catmull"](self.j(pts, 0.18), closed), width, 1))

def arc(cx, cy, r, a0, a1, n):
    return [(cx + r*math.cos(a0 + (a1-a0)*i/n), cy + r*math.sin(a0 + (a1-a0)*i/n)) for i in range(n+1)]

def dense(poly, step=4, closed=False):
    pts = poly + ([poly[0]] if closed else [])
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(1, int(math.hypot(x1-x0, y1-y0) / step))
        out += [(x0 + (x1-x0)*k/n, y0 + (y1-y0)*k/n) for k in range(n)]
    return out + ([] if closed else [pts[-1]])

def rrect(x0, y0, x1, y1, r):
    pts = []
    for cx, cy, a in [(x1-r, y0+r, -0.5), (x1-r, y1-r, 0), (x0+r, y1-r, 0.5), (x0+r, y0+r, 1.0)]:
        pts += arc(cx, cy, r, a*math.pi, (a+0.5)*math.pi, 4)
    return dense(pts, closed=True)

def ring_lock():
    # a padlock whose shackle is a ring with one small stone
    s = Sketch(21)
    s.stroke(dense([(41, 64), (41, 52)]) + arc(60, 52, 19, math.pi, 2*math.pi, 20)[1:] + dense([(79, 52), (79, 64)])[1:], width=W, double=False)
    s.stroke([(55, 28), (60, 22), (65, 28), (60, 34), (55, 28)], width=2.4, double=False)
    s.stroke(rrect(32, 64, 88, 98, 6), closed=True, width=W, double=False)
    return s

def keyhole_ring():
    # a keyhole whose round head is a ring, crowned by one stone
    s = Sketch(22)
    head = arc(60, 52, 16, math.pi*0.68, math.pi*2.32, 28)
    s.stroke(head + dense([head[-1], (69, 94), (51, 94), head[0]])[1:-1], closed=True, width=W, double=False)
    s.stroke([(55, 30), (60, 24), (65, 30), (60, 36), (55, 30)], width=2.4, double=False)
    return s

def drop_ring():
    # a sindoor drop held inside a bangle
    s = Sketch(23)
    s.ellipse(60, 60, 34, 34, n=30, width=W, double=False)
    drop = [(60, 40)] + arc(60, 63, 10, -0.20*math.pi, 1.20*math.pi, 16) + [(60, 40)]
    s.stroke(drop, width=W, double=False)
    return s

OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
for name, fn in [("ring-lock", ring_lock), ("keyhole-ring", keyhole_ring), ("drop-ring", drop_ring)]:
    sk = fn()
    open(f"{OUT}/{name}.svg", "w").write(sk.svg())
    open(f"{OUT}/{name}-icon-red.svg", "w").write(sk.svg(color="#FBFAF8", bg="#C8102E", size=1024))
    open(f"{OUT}/{name}-icon-paper.svg", "w").write(sk.svg(color="#C8102E", bg="#FBFAF8", size=1024))
print("ok")

# ---- Ring keyhole, clean variants ----
def stone(s, cy=26):
    # cut stone: table on top, point at the bottom; dense points keep corners crisp
    s.stroke(dense([(53, cy), (57, cy-6), (63, cy-6), (67, cy), (60, cy+9), (53, cy)], step=1.2), width=2.4)
    s.stroke(dense([(53, cy), (67, cy)], step=1.2), width=1.6)

def rk_a():
    # ring + stone + keyhole outline inside
    s = Clean(31)
    s.stroke(arc(60, 66, 30, -0.40*math.pi, 1.40*math.pi, 34), width=W, double=False)
    stone(s, 30)
    head = arc(60, 61, 6.5, math.pi*0.70, math.pi*2.30, 20)
    s.stroke(head + dense([head[-1], (64, 81), (56, 81), head[0]], step=1.5)[1:-1], closed=True, width=2.6)
    return s

def rk_b():
    # ring + stone + the simplest keyhole: a dot and a short line
    s = Clean(32)
    s.stroke(arc(60, 66, 30, -0.40*math.pi, 1.40*math.pi, 34), width=W, double=False)
    stone(s, 30)
    s.ellipse(60, 62, 4.2, 4.2, n=12, width=3.0, double=False)
    s.line((60, 67), (60, 78), width=W, double=False, n=3)
    return s

def rk_c():
    # the ring IS the keyhole head
    s = Clean(33)
    head = arc(60, 58, 22, math.pi*0.62, math.pi*2.38, 40)
    s.stroke(head + dense([head[-1], (68, 98), (52, 98), head[0]], step=1.5)[1:-1], closed=True, width=W)
    s.stroke(arc(60, 58, 15, math.pi*1.15, math.pi*1.85, 10), width=1.8)
    stone(s, 26)
    return s

OUT3 = sys.argv[1] + "/rk"; os.makedirs(OUT3, exist_ok=True)
for name, fn in [("ring-keyhole-a", rk_a), ("ring-keyhole-b", rk_b), ("ring-keyhole-c", rk_c)]:
    sk = fn()
    open(f"{OUT3}/{name}.svg", "w").write(sk.svg())
    open(f"{OUT3}/{name}-icon-red.svg", "w").write(sk.svg(color="#FBFAF8", bg="#C8102E", size=1024))
    open(f"{OUT3}/{name}-icon-paper.svg", "w").write(sk.svg(color="#C8102E", bg="#FBFAF8", size=1024))
