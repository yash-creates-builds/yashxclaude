import math, random, os, sys
OUT = sys.argv[1]
def catmull(points, closed=False):
    pts = points[:]
    pts = ([pts[-1]] + pts + [pts[0], pts[1]]) if closed else ([pts[0]] + pts + [pts[-1]])
    d = f"M{pts[1][0]:.2f} {pts[1][1]:.2f}"
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i-1], pts[i], pts[i+1], pts[i+2]
        c1 = (p1[0] + (p2[0]-p0[0])/6, p1[1] + (p2[1]-p0[1])/6)
        c2 = (p2[0] - (p3[0]-p1[0])/6, p2[1] - (p3[1]-p1[1])/6)
        d += f" C{c1[0]:.2f} {c1[1]:.2f} {c2[0]:.2f} {c2[1]:.2f} {p2[0]:.2f} {p2[1]:.2f}"
    return d + (" Z" if closed else "")
class Sketch:
    def __init__(self, seed): self.r = random.Random(seed); self.paths = []
    def j(self, pts, a): return [(x+self.r.uniform(-a,a), y+self.r.uniform(-a,a)) for x,y in pts]
    def stroke(self, pts, closed=False, width=2.2, double=True):
        self.paths.append((catmull(self.j(pts,0.5),closed), width, 1))
        if double: self.paths.append((catmull(self.j(pts,1.1),closed), width*0.5, 0.5))
    def line(self, a, b, width=2.2, double=True, n=4):
        self.stroke([(a[0]+(b[0]-a[0])*t/n, a[1]+(b[1]-a[1])*t/n) for t in range(n+1)], width=width, double=double)
    def ellipse(self, cx, cy, rx, ry, a0=0, a1=2*math.pi, n=28, width=2.2, double=True):
        closed = abs(a1-a0-2*math.pi) < 1e-6
        pts = [(cx+rx*math.cos(a0+(a1-a0)*i/n), cy+ry*math.sin(a0+(a1-a0)*i/n)) for i in range(n if closed else n+1)]
        self.stroke(pts, closed=closed, width=width, double=double)
    def svg(self, color="#C8102E", bg=None, size=120):
        rect = f'  <rect width="120" height="120" fill="{bg}"/>\n' if bg else ""
        g0, g1 = ('  <g transform="translate(60 60) scale(0.74) translate(-60 -60)">\n', '\n  </g>') if bg else ("", "")
        body = "\n".join(f'  <path d="{d}" fill="none" stroke="{color}" stroke-width="{w:.2f}" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="{o}"/>' for d,w,o in self.paths)
        return f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 120 120">\n{rect}{g0}{body}{g1}\n</svg>\n'

def ring_keyhole():
    s = Sketch(11)
    # ring band: outer + inner circle, open at the top where the setting sits
    s.ellipse(60, 68, 34, 34, -0.40*math.pi, 1.40*math.pi, n=30, width=2.4)
    s.ellipse(60, 68, 27, 27, -0.36*math.pi, 1.36*math.pi, n=26, width=1.4, double=False)
    # setting: a small cut stone sitting on the band
    s.stroke([(51, 26), (55, 20), (65, 20), (69, 26), (60, 37), (51, 26)], width=2.0)
    s.line((51, 26), (69, 26), width=1.1, double=False, n=3)
    s.stroke([(55, 20), (57, 26), (60, 37)], width=0.9, double=False)
    s.stroke([(65, 20), (63, 26), (60, 37)], width=0.9, double=False)
    # keyhole in the ring's opening
    s.ellipse(60, 62, 7, 7, 0.32*math.pi, 2.68*math.pi, n=16, width=2.2)
    s.stroke([(56.3, 67.5), (54.6, 76), (53.5, 84), (60, 84.6), (66.5, 84), (65.4, 76), (63.7, 67.5)], width=2.2, double=False)
    # tiny sparkle
    s.line((84, 22), (84, 30), width=1.2, double=False, n=2); s.line((80, 26), (88, 26), width=1.2, double=False, n=2)
    return s

def bangle_crown():
    s = Sketch(12)
    for cx, cy in [(40, 74), (80, 74)]:
        s.ellipse(cx, cy, 24, 24, n=30, width=2.2)
        s.ellipse(cx, cy, 19, 19, 1.1*math.pi, 1.5*math.pi, n=8, width=1.1, double=False)
    s.ellipse(60, 62, 24, 24, n=30, width=2.4)
    s.ellipse(60, 62, 19, 19, 1.1*math.pi, 1.5*math.pi, n=8, width=1.1, double=False)
    # pearls on the three peaks = crown tips
    for x, y, r in [(40, 46, 3.2), (60, 33, 3.8), (80, 46, 3.2)]:
        s.ellipse(x, y, r, r, n=12, width=1.8, double=False)
    s.line((60, 22), (60, 27), width=1.2, double=False, n=2)
    return s

def sindoor_vault():
    s = Sketch(13)
    # rounded-square safe door
    pts = []
    x0, y0, x1, y1, rr = 22, 22, 98, 98, 14
    for (cx, cy, a) in [(x1-rr, y0+rr, -0.5), (x1-rr, y1-rr, 0), (x0+rr, y1-rr, 0.5), (x0+rr, y0+rr, 1.0)]:
        for k in range(5):
            t = (a + k*0.5/4) * math.pi
            pts.append((cx + rr*math.cos(t), cy + rr*math.sin(t)))
    s.stroke(pts, closed=True, width=2.4)
    # hinges
    for y in (38, 82): s.line((18, y-5), (18, y+5), width=2.0, double=False, n=2)
    # dial ring
    s.ellipse(60, 60, 24, 24, n=30, width=1.6)
    for k in range(12):
        t = k*math.pi/6
        s.line((60+24*math.cos(t), 60+24*math.sin(t)), (60+20.5*math.cos(t), 60+20.5*math.sin(t)), width=1.0, double=False, n=1)
    # sindoor drop (point up) in the centre
    drop = [(60, 45)]
    for k in range(15):
        t = -0.18*math.pi + k*(1.36*math.pi/14)
        drop.append((60 + 8.5*math.cos(t), 63 + 8.5*math.sin(t)))
    drop.append((60, 45))
    s.stroke(drop, width=2.4)
    s.ellipse(57, 64, 2.6, 2.6, 1.0*math.pi, 1.5*math.pi, n=4, width=1.0, double=False)
    return s

os.makedirs(OUT, exist_ok=True)
for name, fn in [("ring-keyhole", ring_keyhole), ("bangle-crown", bangle_crown), ("sindoor-vault", sindoor_vault)]:
    sk = fn()
    open(f"{OUT}/{name}.svg", "w").write(sk.svg())
    open(f"{OUT}/{name}-icon-red.svg", "w").write(sk.svg(color="#FBFAF8", bg="#C8102E", size=1024))
    open(f"{OUT}/{name}-icon-paper.svg", "w").write(sk.svg(color="#C8102E", bg="#FBFAF8", size=1024))
print("ok")
