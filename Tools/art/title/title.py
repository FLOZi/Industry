"""The title picture: INDUSTRY over the three masters of Coal, Corn and Cloth. All drawn here: no pictures, and only the tagline comes from a font.
    python3 title/title.py                  writes out/title_*.svg and .png: wide (16:9), square, logo (clear behind), loading (room for the bar), loading_shown (with a bar)
    python3 title/title.py wide logo        only those. --bright: the first title, clean and round-cornered (title_*_bright). --game: puts the loading picture in the game
Needs Chrome, by way of playwright, to make the .png files, and the TeX Gyre Schola font."""
import math, os, random, sys
from fontTools.ttLib import TTFont                                          # (only for the tagline's letters, which are turned into shapes)
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, '..', 'out') + '/'
rnd = random.Random(1851)
NIGHT, COAT, COAT2, LINE, CREAM, GOLD, GOLD2, BRASS = '#0b111c', '#10161f', '#1c2634', '#33415a', '#f4e8cc', '#e0a23a', '#a86a1c', '#c98a2c'
P = lambda d, fill='none', **k: '<path d="%s" fill="%s"%s/>' % (d, fill, A(k))
A = lambda k: ''.join(' %s="%s"' % (a.replace('_', '-'), v) for a, v in k.items())
C = lambda x, y, r, fill, **k: '<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s"%s/>' % (x, y, r, fill, A(k))
E = lambda x, y, a, b, fill, **k: '<ellipse cx="%.1f" cy="%.1f" rx="%.1f" ry="%.1f" fill="%s"%s/>' % (x, y, a, b, fill, A(k))
B = lambda x, y, w, h, fill, rx=0, **k: '<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="%.1f" fill="%s"%s/>' % (x, y, w, h, rx, fill, A(k))
def G(body, x=0, y=0, s=1, r=0, sx=None, **k): return '<g transform="translate(%.1f %.1f) rotate(%.1f) scale(%.3f %.3f)"%s>%s</g>' % (x, y, r, sx if sx is not None else s, s, A(k), body)
def S(d, w, col, **k): return P(d, 'none', stroke=col, stroke_width=w, stroke_linecap=k.pop('cap', 'round'), stroke_linejoin='round', **k)

# ------------------------------------------------------------------ smoke
def smoke(x, y, dx, dy, n, r0, r1, col, hi, seed, wob=.35):
    """puffs that grow as they drift off"""
    g = random.Random(seed); a, b = [], []
    for i in range(n):
        t = i / (n - 1); px = x + dx * t ** 1.15 + g.uniform(-1, 1) * r1 * wob * t; py = y + dy * (t ** .7) + g.uniform(-1, 1) * r1 * wob * t; r = r0 + (r1 - r0) * t ** .8; r *= g.uniform(.8, 1.15)
        a.append(C(px, py, r, col)); b.append(C(px - r * .16, py - r * .24, r * .7, hi))
    return ''.join(a) + ''.join(b)

# ------------------------------------------------------------------ the land behind, for the arch: 0, 0 is the middle of its foot
def chimney(x, y, h, w, col, band): return P('M%.1f,%.1f L%.1f,%.1f L%.1f,%.1f L%.1f,%.1fZ' % (x - w / 2, y, x - w * .32, y - h, x + w * .32, y - h, x + w / 2, y), col) + B(x - w * .43, y - h - 3, w * .86, 7, col) + B(x - w * .40, y - h + 12, w * .8, 4, band)
def mill(x, y, w, floors, bays, col, lit, seed, roof=True, fh=22):
    g = random.Random(seed); h = floors * fh + 8; o = B(x, y - h, w, h + 4, col) + (P('M%.1f,%.1f l%.1f,-22 h%.1f l%.1f,22z' % (x - 4, y - h, 16, w - 24, 16), col) if roof else B(x - 3, y - h - 5, w + 6, 7, col)); bw = w / bays
    for f in range(floors):
        for b in range(bays): o += P('M%.1f,%.1f v-9 q%.1f,-5 %.1f,0 v9z' % (x + b * bw + bw * .27, y - f * fh - 7, bw * .23, bw * .46), lit if g.random() < .72 else '#2b1c22')
    return o
def pithead(x, y, s, col):
    """the winding gear over a shaft"""
    o = S('M-26,0 L-9,-118 M26,0 L9,-118 M-9,-118 H9 M-21,-34 H21 M-16,-68 H16 M-21,-34 L16,-68 M21,-34 L-16,-68', 6, col, cap='butt') + S('M9,-108 L74,0', 7, col, cap='butt') + S('M-14,-122 H14', 6, col)
    o += '<circle cx="0" cy="-134" r="19" fill="none" stroke="%s" stroke-width="5"/>' % col + S(' '.join('M0,-134 L%.1f,%.1f' % (19 * math.cos(a), -134 + 19 * math.sin(a)) for a in [i * math.pi / 4 for i in range(8)]), 2.2, col) + S('M18,-128 L98,-26', 2, col); return G(o + B(70, -44, 62, 48, col) + P('M64,-44 l37,-20 l37,20z', col), x, y, s)
def windmill(x, y, s, col, pale='#f3c795', dim='#b5654c'):
    """a tower mill, after Holgate's at York: tarred brick, an ogee cap, a fantail and five patent sails"""
    o = P('M-31,0 L-19,-104 H19 L31,0Z', col) + P('M8,0 L6,-104 H19 L31,0Z', '#000', opacity=.22) + ''.join(P('M%d,%d v-9 q3.5,-4 7,0 v9z' % (a, b), '#ffc25a') for a, b in ((11, -76), (-22, -40))) + P('M-6,0 v-17 q6,-6 12,0 v17z', '#1c1119')
    o += S('M16,-112 L31,-128 M22,-108 L31,-128', 2.4, dim) + G(''.join(G(P('M-1,-3 L-3.6,-15 H3.6 L1,-3Z', dim), 0, 0, 1, a) for a in range(0, 360, 45)), 31, -130, 1, 10, sx=.62)                    # the fantail, behind
    o += P('M-23,-102 C-25,-118 -14,-124 -7,-131 C-3,-135 -1,-139 0,-144 C1,-139 3,-135 7,-131 C14,-124 25,-118 23,-102Z', pale) + P('M6,-102 C9,-118 5,-128 0,-144 C1,-139 3,-135 7,-131 C14,-124 25,-118 23,-102Z', dim, opacity=.6) + C(0, -146, 2.8, pale) + B(-24, -104, 48, 4, dim)
    for a in range(36, 396, 72):
        o += G(S('M0,0 V-92', 3.2, pale) + P('M-7,-90 H13 V-20 H-7Z', dim, opacity=.55) + P('M-7,-90 H13 V-20 H-7Z', 'none', stroke=pale, stroke_width=1.8) + S(' '.join('M-7,%d H13' % q for q in range(-83, -20, 7)), 1.7, pale, cap='butt'), 0, -108, 1, a)
    return G(o + C(0, -108, 5, pale, stroke=dim, stroke_width=1.5), x, y, s)
def church(x, y, s, col): return G(B(-13, -66, 26, 70, col) + P('M-15,-66 L0,-150 L15,-66z', col) + B(10, -34, 56, 38, col) + P('M8,-34 l8,-20 h44 l10,20z', col) + S('M0,-150 v-12 M-5,-157 h10', 2.5, col), x, y, s)
def terraces(x0, x1, y, col, lit, seed):
    g = random.Random(seed); o = ''; x = x0
    while x < x1:
        w = g.uniform(30, 40); h = g.uniform(20, 27); o += B(x, y - h, w + 1, h + 6, col) + P('M%.1f,%.1f l3,-13 h%.1f l3,13z' % (x - 1, y - h, w - 4), col) + B(x + w - 9, y - h - 21, 7, 14, col)
        if g.random() < .6: o += B(x + g.uniform(6, 18), y - h + 7, 6, 8, lit)
        x += w
    return o
def landscape(W, H):
    """W: half the width of the arch, H: its height"""
    far, mid, near, lit = '#b8433a', '#6e2a34', '#33202c', '#ffc25a'
    o = B(-W - 20, -H - 20, 2 * W + 40, H + 260, 'url(#sky)') + C(0, -H * .36, H * .30, 'url(#sun)')
    for x, y, w, h in ((-.74, .56, 170, 12), (-.40, .74, 210, 14), (.34, .80, 190, 13), (.70, .58, 210, 13), (-.56, .40, 130, 9), (.52, .43, 130, 9)):       # clouds: flat below, heaped above
        X, Y = x * W, -y * H; o += '<g fill="#ffe3b4" opacity=".9">' + ''.join(E(X + q * w, Y - r * .55, r * 1.5, r, '#ffe3b4') for q, r in ((-.26, h), (-.05, h * 1.7), (.17, h * 1.25), (.34, h * .8))) + B(X - w * .5, Y - h * .45, w, h * .75, '#ffe3b4', h * .37) + '</g>'
    o += P('M%d,-96 C%d,-190 %d,-178 %d,-120 S%d,-60 0,-92 S%d,-170 %d,-168 S%d,-150 %d,-130 V60 H%dZ' % (-W - 20, -W * .85, -W * .62, -W * .45, -W * .2, W * .3, W * .55, W * .85, W + 20, -W - 20), far)                # the moors
    for x, h, w, sd in ((-.90, 170, 20, 3), (-.14, 200, 20, 5), (.26, 230, 22, 7), (.66, 186, 20, 9), (.93, 150, 18, 11)): o += smoke(x * W, -84 - h, 130, -46, 11, 7, 27, '#7d2f36', '#94403f', sd) + chimney(x * W, -80, h, w, mid, '#8d3a3c')
    o += church(W * .47, -78, 1.0, mid) + terraces(-W, W, -76, mid, '#f59a45', 21) + B(-W - 20, -80, 2 * W + 40, 160, mid)
    o += smoke(-W * .43, -330, 150, -60, 13, 11, 40, '#241a26', '#33222e', 2) + smoke(W * .335, -372, 190, -58, 14, 12, 46, '#241a26', '#33222e', 6) + smoke(W * .80, -270, 120, -70, 12, 9, 34, '#241a26', '#33222e', 8)
    o += chimney(-W * .43, -40, 290, 34, near, '#6e2a34') + chimney(W * .335, -40, 332, 38, near, '#6e2a34') + chimney(W * .80, -40, 230, 28, near, '#6e2a34')
    o += pithead(-W * .875, -62, .92, near) + P('M%.1f,-40 Q%.1f,-250 %.1f,-40Z' % (-W * .52, -W * .30, -W * .08), mid) + windmill(-W * .30, -H * .345 + 14, 1.12, near) + mill(W * .73, -34, W * .30, 6, 9, near, lit, 4) + mill(W * .16, -34, W * .16, 4, 5, near, lit, 5, False) + mill(-W * .52, -34, W * .14, 3, 5, near, lit, 6)
    return o + B(-W - 20, -40, 2 * W + 40, 340, near)

# ------------------------------------------------------------------ wheat
def ear(L=74, stem=90, bend=0., col=GOLD, dark=GOLD2, awn=True):
    """an ear of wheat, growing up from 0, 0"""
    o = S('M0,0 Q%.1f,%.1f %.1f,%.1f' % (bend * .15, -stem * .6, bend, -stem), 4, dark); g = ''; n = 7; ang = math.degrees(math.atan2(bend, stem)) * .9
    for i in range(n):
        y = -i * L / n; s = 1.12 - .5 * abs(i / n - .3)
        for q in (-1, 1):
            if awn: g += S('M%.1f,%.1f L%.1f,%.1f' % (q * 7, y - 9, q * 21, y - 44), 1.3, dark)
            g += G(P('M0,2 C9,-2 10,-15 1,-23 C-7,-15 -8,-3 0,2Z', col, stroke=dark, stroke_width=1.8), q * 3.2, y, s, q * 27)
    g += P('M0,2 C8,-3 7,-16 0,-24 C-7,-16 -8,-3 0,2Z', col, stroke=dark, stroke_width=1.8, transform='translate(0 %.1f)' % (-L + 3)); return o + G(g, bend, -stem, 1, ang)
def leaf(L, bend, col): return P('M0,0 Q%.1f,%.1f %.1f,%.1f Q%.1f,%.1f 7,0Z' % (bend * .1 - 6, -L * .6, bend, -L, bend * .1 + 9, -L * .5), col)
def sheaf(n=9, spread=62, L=66, stem=130):
    o = ''; order = sorted(range(n), key=lambda i: -abs(i - (n - 1) / 2))
    for i in order: t = (i - (n - 1) / 2) / ((n - 1) / 2); o += G(ear(L, stem * (1.06 - .22 * t * t), t * 26), t * 10, 0, 1, t * spread * .72)
    o += ''.join(G(P('M-3,0 L-1.6,70 H1.6 L3,0Z', c), t * 9, -6, 1, -t * 17) for t, c in [((i - 5) / 5, (GOLD, GOLD2, BRASS)[i % 3]) for i in range(11)]); return o + P('M-19,-13 q19,9 38,0 v15 q-19,9 -38,0z', '#8c2f2b', stroke=COAT, stroke_width=2.5) + S('M-17,-5 q17,8 34,0', 2, '#c65a48')

# ------------------------------------------------------------------ the masters. 0, 0: the foot of the neck
BODY = 'M-46,-10 C-84,12 -152,20 -182,58 C-208,94 -218,190 -226,300 L-232,520 H232 L226,300 C218,190 208,94 182,58 C152,20 84,12 46,-10Z'
HEAD = 'M-46,-160 C-53,-112 -49,-64 -30,-36 C-16,-18 16,-18 30,-36 C49,-64 53,-112 46,-160Z'
NECK = 'M-33,-62 H33 V12 H-33Z'
def hat(h, flare=5): return 'M-98,-152 C-88,-128 -44,-121 0,-121 C44,-121 88,-128 98,-152 C90,-147 70,-143 57,-143 L%d,%d C38,%d -38,%d %d,%d L-57,-143 C-70,-143 -90,-147 -98,-152Z' % (57 + flare, -143 - h, -152 - h, -152 - h, -57 - flare, -143 - h)
def glove(knuckles=3): return P('M-29,-20 C-31,-34 26,-36 31,-22 C36,-6 34,18 24,27 C10,34 -14,34 -25,26 C-34,14 -33,-6 -29,-20Z', CREAM, stroke=COAT, stroke_width=4) + S('M-12,-29 V2 M2,-31 V3 M16,-29 V2', 3, '#8d8672') + P('M-31,6 C-22,-6 4,-2 12,6 C16,14 4,20 -8,17 C-18,15 -26,20 -31,6Z', CREAM, stroke=COAT, stroke_width=3.4)
def arm(d, w=82): return '<clipPath id="coat"><path d="%s"/></clipPath><g clip-path="url(#coat)">' % BODY + S(d, w + 9, '#05080d', cap='butt') + S(d, w, COAT, cap='butt') + S(d, w - 60, COAT2, cap='butt', opacity=.55) + '</g>'
def cuff(x, y, r, link=GOLD): return G(B(-15, -33, 25, 66, CREAM, 5, stroke=COAT, stroke_width=4) + C(-3, 14, 5, link), x, y, 1, r)
def man(hh, waist, tie, extra='', whisk='', front='', velvet=COAT2, back=''):
    outline = ''.join(P(d, CREAM, stroke=CREAM, stroke_width=13, stroke_linejoin='round') for d in (BODY, HEAD, NECK, hat(hh)))
    o = back + outline + P(BODY, COAT) + P('M-182,58 C-208,94 -218,190 -226,300 L-232,520 H-150 C-160,380 -168,220 -140,120Z M182,58 C208,94 218,190 226,300 L232,520 H150 C160,380 168,220 140,120Z', COAT2, opacity=.5)
    o += P('M-40,-14 L-66,40 L-6,250 L-46,520 H46 L6,250 L66,40 L40,-14Z', waist) + S('M0,150 V520', 2.5, '#00000066') + ''.join(C(0, y, 5.5, GOLD, stroke=COAT, stroke_width=1.5) for y in range(166, 520, 34))
    o += P(NECK, '#070a11') + P(HEAD, '#070a11')
    o += P('M-34,-20 L0,152 L34,-20Z', '#fbf4e2') + S('M-13,40 L-2,110 M13,40 L2,110', 2, '#cfc4a8') + P('M-36,-34 L-41,10 L-3,34 L0,16 L3,34 L41,10 L36,-34 C22,-14 -22,-14 -36,-34Z', '#fffaf0', stroke=COAT, stroke_width=3) + tie
    for q in (1, -1): o += G(P('M-44,-14 C-60,0 -78,14 -92,34 L-66,68 L-82,86 L-7,262 C-14,190 -34,90 -44,-14Z', velvet, stroke='#05080d', stroke_width=4) + S('M-88,38 L-64,68 L-79,85', 2.4, LINE) + S('M-76,98 L-16,238', 1.8, LINE), 0, 0, 1, 0, sx=q)
    o += S('M-150,132 C-160,230 -156,330 -160,520 M150,132 C160,230 156,330 160,520', 4, '#05080d') + S('M-7,262 C-20,340 -44,420 -58,520 M7,262 C20,340 44,420 58,520', 3, LINE)
    o += whisk + P(hat(hh), '#0d121b') + P('M-59,-144 L-60,-172 C-30,-164 30,-164 60,-172 L59,-144 C30,-137 -30,-137 -59,-144Z', '#27334a') + P('M-46,%d L-41,-178 L-30,-176 L-33,%dZ' % (-136 - hh, -139 - hh), '#2c3950') + S('M-92,-147 C-70,-131 -30,-125 0,-125 C30,-125 70,-131 92,-147', 2.6, '#3d4c68')
    o += S('M%d,%d C60,-200 57,-160 58,-146' % (60, -138 - hh), 3.4, '#ff9a4a', opacity=.75) + S('M52,3 C92,18 154,26 179,60 C200,92 211,170 219,268', 4, '#ff9a4a', opacity=.6)                                    # the sunset, on one side
    return o + extra + front
# neckwear and whiskers
def cravat(c, d): return P('M-26,4 C-12,-6 12,-6 26,4 L18,22 C30,60 22,108 0,132 C-22,108 -30,60 -18,22Z', c, stroke=COAT, stroke_width=3) + P('M-19,0 h38 l-6,25 h-26z', d, stroke=COAT, stroke_width=3) + S('M-8,36 Q-12,74 -2,112 M9,36 Q13,70 5,102', 2, d) + C(0, 58, 5.5, CREAM, stroke=GOLD, stroke_width=3)
def bow(c, d): return P('M0,14 C-18,-6 -44,-8 -46,2 L-44,32 C-40,40 -16,34 0,20 C16,34 40,40 44,32 L46,2 C44,-8 18,-6 0,14Z', c, stroke=COAT, stroke_width=3) + B(-9, 5, 18, 22, d, 5, stroke=COAT, stroke_width=3)
BEARD = P('M-47,-104 C-52,-60 -46,-10 -22,30 C-10,50 10,50 22,30 C46,-10 52,-60 47,-104 C40,-70 22,-66 0,-66 C-22,-66 -40,-70 -47,-104Z', '#a9adb5', stroke=COAT, stroke_width=3) + S('M-32,-58 Q-26,-10 -10,24 M-14,-52 Q-10,0 0,34 M14,-52 Q10,0 6,30 M32,-58 Q26,-10 13,22', 2.4, '#7a7f8a') + P('M0,-72 C-14,-84 -34,-78 -44,-60 C-30,-54 -12,-54 0,-64 C12,-54 30,-54 44,-60 C34,-78 14,-84 0,-72Z', '#d2d5da', stroke=COAT, stroke_width=2.5)
CHOPS = ''.join(G(P('M-47,-122 C-55,-84 -50,-50 -34,-30 C-24,-26 -16,-34 -20,-44 C-32,-58 -36,-90 -38,-122Z', '#8a4f28', stroke=COAT, stroke_width=2.5) + S('M-43,-104 Q-44,-70 -28,-42', 2, '#b5703c'), 0, 0, 1, 0, sx=q) for q in (1, -1))
TASH = P('M0,-68 C-10,-80 -24,-74 -30,-66 C-38,-58 -46,-62 -48,-72 C-52,-52 -36,-46 -24,-50 C-12,-52 -4,-58 0,-62 C4,-58 12,-52 24,-50 C36,-46 52,-52 48,-72 C46,-62 38,-58 30,-66 C24,-74 10,-80 0,-68Z', '#3a2b26', stroke='#8a6a55', stroke_width=1.6)
MONOCLE = '<circle cx="19" cy="-98" r="14" fill="#ffd98a" fill-opacity=".22" stroke="%s" stroke-width="4"/>' % GOLD + S('M12,-106 l8,-3', 3, '#fff5da') + S('M31,-90 C52,-50 40,10 58,60', 2, GOLD)
CHAIN = S('M0,268 C-20,306 -56,300 -66,276', 4.5, GOLD, stroke_dasharray='1 6.5') + S('M0,268 C20,306 56,300 66,276', 4.5, GOLD, stroke_dasharray='1 6.5') + S('M0,270 v24', 3, GOLD) + C(0, 303, 10, GOLD, stroke=GOLD2, stroke_width=3)
def lamp():
    """a miner's safety lamp, hung from its ring"""
    o = C(0, 104, 118, 'url(#glow)') + '<circle cx="0" cy="8" r="15" fill="none" stroke="%s" stroke-width="5.5"/>' % GOLD + P('M-20,34 Q0,12 20,34 L26,46 H-26Z', GOLD, stroke=COAT, stroke_width=3) + B(-19, 46, 38, 48, '#4a3a24', 4, stroke=COAT, stroke_width=3)
    o += S(' '.join('M%d,48 V92' % x for x in range(-14, 16, 5)) + ' ' + ' '.join('M-18,%d H18' % y for y in range(52, 92, 6)), 1.2, BRASS) + B(-28, 92, 56, 9, GOLD, 3, stroke=COAT, stroke_width=2.5) + B(-21, 101, 42, 44, '#ffe9a6', 4, stroke=COAT, stroke_width=3)
    o += P('M0,138 C-13,132 -9,118 0,106 C9,118 13,132 0,138Z', '#ff8a24') + P('M0,137 C-6,133 -4,125 0,119 C4,125 6,133 0,137Z', '#fff6d2') + S('M-25,46 V146 M25,46 V146', 5, GOLD) + S('M-25,46 V146 M25,46 V146', 1.6, GOLD2)
    return o + P('M-30,145 H30 L33,178 Q0,186 -33,178Z', GOLD, stroke=COAT, stroke_width=3) + S('M-30,156 H30', 2.5, GOLD2) + B(-10, 162, 20, 9, GOLD2, 3)
def cloth_():
    """a length of worsted over the arm: it hangs to 260 below"""
    d = 'M-118,-40 C-70,-58 60,-58 104,-36 C112,40 104,120 112,300 H-126 C-116,150 -124,50 -118,-40Z'; o = '<clipPath id="len"><path d="%s"/></clipPath>' % d + P(d, '#1f5a5c', stroke=COAT, stroke_width=5) + '<g clip-path="url(#len)">'
    for i, x in enumerate(range(-130, 130, 34)): o += S('M%d,-70 C%d,40 %d,130 %d,320' % (x, x + 7, x - 5, x + 3), 9 if i % 2 else 3, '#e3c27a' if i % 2 == 0 else '#15403f', cap='butt', opacity=.9)
    for i, y in enumerate(range(-30, 320, 34)): o += S('M-140,%d Q0,%d 130,%d' % (y, y - 16, y), 9 if i % 2 else 3, '#e3c27a' if i % 2 == 0 else '#15403f', cap='butt', opacity=.75)
    for x, w in ((-74, 26), (-4, 20), (62, 30)): o += P('M%d,-60 C%d,60 %d,160 %d,320 h%d C%d,160 %d,60 %d,-60Z' % (x, x + 8, x - 8, x, w, x + w - 6, x + w * .4, x + 5), '#0a1f22', opacity=.42)
    return o + S('M-118,-40 C-70,-58 60,-58 104,-36', 5, '#6fb0a6', opacity=.7) + '</g>'
def bolt(r, L, c, c2): return B(0, -r, L, 2 * r, c, 5, stroke=COAT, stroke_width=4) + S('M8,%.1f H%.1f M8,%.1f H%.1f' % (-r * .45, L - 6, r * .4, L - 6), 2.5, c2) + E(0, 0, r * .62, r, c2, stroke=COAT, stroke_width=4) + S('M%.1f,0 a%.1f,%.1f 0 1 1 %.1f,%.1f a%.1f,%.1f 0 1 1 %.1f,%.1f' % (r * .4, r * .4, r * .66, -r * .4, -r * .6, r * .28, r * .44, r * .1, r * .85), 2.6, c)
def coal_master(): return man(104, '#5a2024', cravat('#8c2f2b', '#5a1c1c'), velvet='#241d22', whisk=BEARD, front=arm('M-158,20 C-184,220 -204,352 -76,262') + cuff(-76, 262, -35) + G(lamp(), -34, 246, 1.12) + G(glove(), -36, 238, 1.12, -12))
def corn_master():
    held = ''.join(G(ear(60, 74 - 9 * abs(t), t * 8), 0, 0, 1, t * 17) for t in (-2, 2, -1, 1, 0)) + S('M-3,0 L-9,64 M3,0 L8,66 M0,0 V68', 4, BRASS)
    return man(128, '#b98a34', bow('#151b28', '#27334a'), whisk=CHOPS, front=CHAIN + arm('M158,20 C186,230 212,382 84,318') + cuff(88, 320, 28) + G(held, 44, 286, 1.15, 6) + G(glove(), 46, 304, 1.15, 14, sx=-1.15))
def cloth_master(): return man(96, '#33424f', cravat('#274f63', '#173544'), whisk=TASH + MONOCLE, front=arm('M158,20 C186,230 206,320 60,300 L-40,292', 84) + G(cloth_(), 14, 288, 1.0) + cuff(-104, 284, 184) + G(glove(), -138, 282, 1.12, 8, sx=-1.12))

# ------------------------------------------------------------------ the title. Letters 150 high, standing on y = 0; w is how thick they are
SOOT = '--bright' not in sys.argv                                                                # the grimy title, in place of the bright one
def slab(x0, x1, y, h=33): return ('r', x0, y, x1 - x0, h, 9)
def cog(cx, cy, R, w, n=30, a0=-118, a1=118):
    """the D: part of a cog wheel, whose upright spoke is the stem. Angles from the right"""
    pt = lambda r, a: (cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))); arc = lambda r, a, b: 'M%.1f,%.1f A%.1f,%.1f 0 %d 1 %.1f,%.1f' % (*pt(r, a), r, r, int(b - a > 180), *pt(r, b)); out = [('s', arc(R - w * .5, a0, a1), w * .86)]
    k = 12
    for i in range(k): a = a0 + 5 + i * (a1 - a0 - 10) / (k - 1); out.append(('p', 'M' + ' L'.join('%.1f,%.1f' % pt(q, a + e) for q, e in ((R - 4, -5.2), (R + 15, -3.4), (R + 15, 3.4), (R - 4, 5.2))) + 'Z'))
    for a in (-90, 90, -33, 33): out.append(('s', 'M%.1f,%.1f L%.1f,%.1f' % (cx, cy, *pt(R - w * .5, a)), w * (1.0 if abs(a) == 90 else .62)))
    return out + [('c', cx, cy, w * .98)]
def letters():
    w = 37; L = {}
    L['N'] = (146, [('r', 18, -150, w, 150, 4), ('r', 96, -150, w, 150, 4), slab(0, 62, -150), slab(82, 150, -150), slab(0, 70, -33), ('p', 'M20,-150 H62 L131,0 H90Z')])
    L['D'] = (158, cog(52, -75, 80, 21))
    L['U'] = (146, [slab(0, 66, -150), slab(82, 148, -150), ('s', 'M33,-134 V-62 A41,43.5 0 0 0 115,-62 V-134', w)])
    L['S'] = (122, [('s', 'M97,-104 C96,-126 80,-133 60,-133 C36,-133 21,-123 21,-106 C21,-86 38,-82 61,-76 C86,-69 101,-63 101,-43 C101,-25 84,-17 60,-17 C36,-17 21,-26 19,-48', w - 3), ('r', 86, -147, 29, 52, 8), ('r', 3, -55, 29, 52, 8)])
    L['T'] = (140, [slab(0, 140, -150), ('r', 0, -150, 31, 58, 8), ('r', 109, -150, 31, 58, 8), ('r', 51.5, -146, w, 142, 4), slab(32, 108, -33)])
    L['R'] = (150, [slab(0, 70, -150), ('r', 18, -146, w, 142, 4), slab(0, 72, -33), ('s', 'M34,-133.5 H80 C104,-133.5 112,-120 112,-106 C112,-90 102,-77 80,-77 H34', 33), ('p', 'M62,-88 H98 L133,-6 H94Z'), slab(88, 150, -33)])
    L['Y'] = (150, [slab(0, 66, -150), slab(84, 150, -150), ('p', 'M14,-146 H56 L94,-68 V-4 H57 V-62Z'), ('p', 'M136,-146 H96 L58,-72 L92,-58Z'), slab(37, 113, -33)])
    return L
def draw(prims, paint, grow=0., dx=0, dy=0):
    o = ''
    for p in prims:
        if SOOT and p[0] == 'r': p = (p[0], p[1], p[2] + (7 if p[2] == -33 else 0), p[3], 26 if p[4] == 33 else p[4], 1.2)      # square corners, thinner serifs
        if p[0] == 'r': o += B(*p[1:5], paint, p[5], **(dict(stroke=paint, stroke_width=2 * grow, stroke_linejoin='round') if grow else {}))
        elif p[0] == 's': o += S(p[1], p[2] + 2 * grow, paint, cap='butt')
        elif p[0] == 'c': o += C(p[1], p[2], p[3] + grow, paint)
        else: o += P(p[1], paint, **(dict(stroke=paint, stroke_width=2 * grow, stroke_linejoin='round') if grow else dict(stroke=paint, stroke_width=4, stroke_linejoin='round')))
    return '<g transform="translate(%.1f %.1f)">%s</g>' % (dx, dy, o)
def stack():
    """the I: a mill chimney, with the end of its boiler house"""
    H = 228; w0, w1 = 29, 17; o = ''; X = lambda y: w0 + (w1 - w0) * (-y / H)
    house = P('M-96,0 V-70 L-60,-98 L-22,-70 V0Z', '#4a2521', stroke=CREAM, stroke_width=9, stroke_linejoin='round') + P('M-96,0 V-70 L-60,-98 L-22,-70 V0Z', '#5c2d26') + P('M-104,-66 L-60,-101 L-16,-66 L-22,-59 L-60,-89 L-98,-59Z', '#2a2430')
    house += ''.join(P('M%d,-14 v-28 q8,-9 16,0 v28z' % x, '#ffc25a', stroke='#2a1614', stroke_width=3) for x in (-84, -57)) + S('M-68,-62 h16', 5, '#2a1614')
    shaft = 'M%.1f,0 L%.1f,%d H%.1f L%.1f,0Z' % (-w0, -w1, -H, w1, w0); cap_ = 'M%d,%d h%d l5,13 h%d z' % (-w1 - 6, -H - 8, 2 * w1 + 12, -2 * w1 - 22); base = 'M-41,0 V-34 L-35,-42 H35 L41,-34 V0Z'
    o += house + ''.join(P(d, CREAM, stroke=CREAM, stroke_width=12, stroke_linejoin='round') for d in (shaft, cap_, base)) + P(shaft, 'url(#brick)') + '<clipPath id="sh"><path d="%s"/></clipPath><g clip-path="url(#sh)">' % shaft
    for i, y in enumerate(range(0, H, 9)): o += S('M-40,%d H40' % -y, 1.5, '#54241d', cap='butt') + S(' '.join('M%d,%d v-9' % (x + (i % 2) * 8, -y) for x in range(-40, 40, 16)), 1.4, '#54241d', cap='butt')
    o += P('M6,0 L4,-240 H40 V0Z', '#1a0e14', opacity=.34) + '</g>' + B(-w1 - 3.5, -H + 22, 2 * w1 + 7, 8, '#caa06a', 2, stroke='#2a1614', stroke_width=2) + P(cap_, '#caa06a', stroke='#2a1614', stroke_width=2.5) + B(-w1 - 2, -H - 14, 2 * w1 + 4, 8, '#2a1614', 2)
    return o + P(base, '#7a3a2c', stroke='#2a1614', stroke_width=2.5) + B(-39, -44, 78, 7, '#caa06a', 2, stroke='#2a1614', stroke_width=2)
def plume(x, y, L, up, seed):
    """what drifts from the stack, over and behind the letters: in heaps, and thinning out"""
    g = random.Random(seed); a, b, c = [], [], []; t = 0.
    while t < 1:
        r = (9 + 40 * t ** .75) * g.uniform(.75, 1.2); px = x + L * t; py = y - up * t ** .6 + math.sin(t * 15) * 9 * t + g.uniform(-9, 9) * t ** .5
        for q in range(3): e = g.uniform(0, 6.3); a.append(C(px + r * .6 * math.cos(e), py + r * .5 * math.sin(e), r * g.uniform(.6, .95), '#2a3a57'))
        b.append(C(px - r * .1, py - r * .3, r * .74, '#3b4d70')); c.append(C(px + r * .2, py - r * .55, r * .42 * g.uniform(.5, 1.2), '#465a7e')); t += .012 + .034 * t ** .4
    return '<g mask="url(#thin)">' + ''.join(a) + ''.join(b) + ''.join(c) + '</g>'
def title(up=16):
    """wide: from about -100 to 1010, with the feet of the letters at y = 0"""
    L = letters(); x = 56; back = mid = face = ''
    for c in 'NDUSTRY':
        w, p = L[c]; back += draw(p, '#05080d', 11, x + 5, 7) + ''.join(draw(p, '#6b3d14', 4, x + k, k) for k in (6, 4, 2)); mid += draw(p, '#fff3d2', 4, x, 0); face += draw(p, 'FACE%d' % int(x), 0, x, 0); x += w + 12
    import re
    if SOOT: return sooty(L, up)
    face = re.sub(r'FACE\d+', 'url(#brass)', face); worn = '<g mask="url(#worn)" opacity=".5">' + re.sub(r'url\(#brass\)', '#5b3310', face) + '</g>'
    return plume(3, -240, 900, up, 12) + back + mid + face + worn + stack(), x
def sooty(L, up):
    """cast metal that has hung over a mill yard for thirty years: tarnished, streaked by the rain, blackest at the top"""
    x = 56; back = edge = face = ''; one = lambda c: ''
    for c in 'NDUSTRY':
        w, p = L[c]; back += draw(p, '#020306', 7, x + 5, 8) + ''.join(draw(p, k_, 1.5, x + k, k * 1.1) for k, k_ in ((7, '#0d0a09'), (5, '#1d1410'), (3, '#2b1d14'))); edge += draw(p, '#f0dcae', 5, x, 0) + draw(p, '#1a100a', 1.6, x, 0); face += draw(p, 'PAINT', 0, x, 0); x += w + 12
    over = lambda mask, col, op: '<g mask="url(#%s)" opacity="%.2f">%s</g>' % (mask, op, face.replace('PAINT', col))
    t = '<g filter="url(#haze)">' + plume(3, -240, 900, up, 12) + '</g>' + back + edge + '<g filter="url(#cast)">' + face.replace('PAINT', 'url(#tarnish)') + '</g>' + over('rust', '#5e2a14', .5) + over('streaks', '#0b0807', .42) + over('grime', '#0a0908', .86)
    dirty = stack().replace(CREAM, 'none') + P('M-22,-242 H22 V-228 H18 L24,-120 H-24 L-18,-228 H-22Z', 'url(#topsoot)')                 # (its outline stays clean, to stand out from the night)
    return t + stack().replace(CREAM, '#f0dcae') + '<g filter="url(#sooted)">' + dirty + '</g>', x

# ------------------------------------------------------------------ the frame and the ribbon
def arch(W, H): return 'M%.1f,150 V0 A%.1f,%.1f 0 0 1 %.1f,0 V150Z' % (-W, W, H, W)
def scroll(s=1): return S('M0,0 C-4,-26 22,-40 34,-22 C42,-8 26,4 18,-6 M0,0 C-6,24 -34,22 -34,4 C-34,-8 -20,-10 -18,0', 8, GOLD) + S('M0,0 C-4,-26 22,-40 34,-22 M0,0 C-6,24 -34,22 -34,4', 2, '#ffe3a0') + C(0, 0, 7, GOLD, stroke=GOLD2, stroke_width=2)
def cogwheel(r, n, col, hole): return ''.join(G(B(-r * .13, -r * 1.24, r * .26, r * .4, col, 1.5), 0, 0, 1, i * 360 / n) for i in range(n)) + '<circle r="%.1f" fill="none" stroke="%s" stroke-width="%.1f"/>' % (r * .84, col, r * .3) + S(' '.join('M0,0 L%.1f,%.1f' % (r * .8 * math.cos(a), r * .8 * math.sin(a)) for a in [i * math.pi / 3 for i in range(6)]), r * .15, col) + C(0, 0, r * .27, col) + C(0, 0, r * .11, hole)
def frame(W, H):
    a = 'M%.1f,150 V0 A%.1f,%.1f 0 0 1 %.1f,0 V150'; o = ''
    for g, w, c in ((13, 34, '#05080d'), (13, 26, '#2b394f'), (25, 6, GOLD), (2, 6, GOLD), (25, 1.8, '#ffe3a0')): o += S(a % (-W - g, W + g, H + g, W + g), w, c, cap='butt')
    k = 0
    for i in range(1, 24):                                                    # rivets
        t = math.pi * i / 24; o += C(-(W + 13) * math.cos(t), -(H + 13) * math.sin(t), 3.6, '#8fa0ba')
    for q in (-1, 1): t = math.radians(33); o += G(scroll(), q * (W + 16) * math.cos(t), -(H + 16) * math.sin(t), 1.0, 0, sx=q)
    return o + G(C(0, 0, 47, '#05080d') + C(0, 0, 42, '#2b394f', stroke=GOLD, stroke_width=5) + cogwheel(25, 12, GOLD, '#2b394f'), 0, -H - 13)
def ribbon(W, sag, h):
    """curved, with folded ends: its middle is lowest. The words follow it. y = 0: the top edge at the sides"""
    y = lambda x: sag * (1 - (x / W) ** 2); top = 'M%.1f,0 Q0,%.1f %.1f,0' % (-W, 2 * sag, W); o = ''
    for q in (-1, 1):
        o += G(P('M%.1f,34 L%.1f,-6 C%.1f,-22 %.1f,-34 %.1f,-52 L%.1f,8 L%.1f,%.1f C%.1f,70 %.1f,86 %.1f,%.1fZ' % (W - 74, W + 40, W + 80, W + 120, W + 176, W + 128, W + 186, h - 62, W + 130, W + 88, W - 74, h + 46), '#d9c9a4', stroke=COAT, stroke_width=5, stroke_linejoin='round') + S('M%.1f,30 C%.1f,8 %.1f,-8 %.1f,-34' % (W + 6, W + 60, W + 100, W + 146), 3, GOLD2, opacity=.6) + P('M%.1f,%.1f L%.1f,%.1f L%.1f,%.1fZ' % (W - 1, h - 1, W - 74, h + 46, W - 74, h + 10), '#7c5a34', stroke=COAT, stroke_width=4), 0, 0, 1, 0, sx=q)
    d = 'M%.1f,0 Q0,%.1f %.1f,0 V%.1f Q0,%.1f %.1f,%.1fZ' % (-W, 2 * sag, W, h, 2 * sag + h, -W, h); o += P(d, '#05080d', transform='translate(0 9)', opacity=.55) + P(d, 'url(#paper)', stroke=COAT, stroke_width=6, stroke_linejoin='round')
    for e in (11, h - 11): o += S('M%.1f,%.1f Q0,%.1f %.1f,%.1f' % (-W + 12, e + 1, 2 * sag + e - 1, W - 12, e + 1), 3, GOLD2, cap='butt')
    return o, y
def words(text, y, cap, mid, track, col=COAT):
    """the tagline, its letters bent to the ribbon"""
    f = TTFont(FONT); gs, cm, hm = f.getGlyphSet(), f.getBestCmap(), f['hmtx']; ch = f['OS/2'].sCapHeight or 700; s = cap / ch
    from fontTools.pens.svgPathPen import SVGPathPen
    wd = [hm[cm[ord(c)]][0] * s + track for c in text]; x = -(sum(wd) - track) / 2; o = ''; where = []
    for c, w in zip(text, wd):
        m = x + (w - track) / 2; p = SVGPathPen(gs); gs[cm[ord(c)]].draw(p); slope = (y(m + 1) - y(m - 1)) / 2
        o += '<path transform="translate(%.2f %.2f) rotate(%.2f) scale(%.4f %.4f) translate(%.1f 0)" d="%s" fill="%s"/>' % (m, y(m) + mid + cap / 2, math.degrees(math.atan(slope)), s, -s, -hm[cm[ord(c)]][0] / 2, p.getCommands(), col); x += w
    return o
import subprocess
FONT = subprocess.run(['fc-match', '-f', '%{file}', 'TeX Gyre Schola:bold'], capture_output=True, text=True).stdout
DEFS = '''<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#b92f35"/><stop offset=".3" stop-color="#e2503a"/><stop offset=".52" stop-color="#f58b3c"/><stop offset=".68" stop-color="#ffc561"/><stop offset="1" stop-color="#ffc561"/></linearGradient>
<radialGradient id="sun"><stop offset="0" stop-color="#fff4c8"/><stop offset=".45" stop-color="#ffe08a" stop-opacity=".9"/><stop offset="1" stop-color="#ffc561" stop-opacity="0"/></radialGradient><radialGradient id="glow"><stop offset="0" stop-color="#ffd67a" stop-opacity=".85"/><stop offset=".5" stop-color="#ff9d3a" stop-opacity=".28"/><stop offset="1" stop-color="#ff9d3a" stop-opacity="0"/></radialGradient>
<radialGradient id="bg" cx=".5" cy=".52" r=".75"><stop offset="0" stop-color="#1e2c44"/><stop offset=".6" stop-color="#101929"/><stop offset="1" stop-color="#080d16"/></radialGradient>
<linearGradient id="brass" gradientUnits="userSpaceOnUse" x1="0" y1="-155" x2="0" y2="5"><stop offset="0" stop-color="#ffd98a"/><stop offset=".45" stop-color="#e3a23c"/><stop offset=".52" stop-color="#c47f28"/><stop offset="1" stop-color="#93541a"/></linearGradient>
<linearGradient id="brick" x1="0" x2="1"><stop offset="0" stop-color="#b85a42"/><stop offset=".45" stop-color="#9c4534"/><stop offset="1" stop-color="#6e2e27"/></linearGradient><linearGradient id="paper" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fdf5df"/><stop offset="1" stop-color="#eadbb6"/></linearGradient>
<linearGradient id="thinner" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="960" y2="0"><stop offset="0" stop-color="#fff"/><stop offset=".45" stop-color="#ddd"/><stop offset="1" stop-color="#000"/></linearGradient><mask id="thin" maskUnits="userSpaceOnUse" x="-120" y="-480" width="1300" height="520"><rect x="-120" y="-480" width="1300" height="520" fill="url(#thinner)"/></mask>
<filter id="spots" x="0" y="0" width="1" height="1" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".11 .16" numOctaves="5" seed="8"/><feColorMatrix values="7 0 0 0 -4.1  7 0 0 0 -4.1  7 0 0 0 -4.1  0 0 0 0 1"/></filter><mask id="worn" maskUnits="userSpaceOnUse" x="-120" y="-280" width="1200" height="320"><rect x="-120" y="-280" width="1200" height="320" filter="url(#spots)"/></mask>
<linearGradient id="tarnish" gradientUnits="userSpaceOnUse" x1="0" y1="-155" x2="0" y2="5"><stop offset="0" stop-color="#85724f"/><stop offset=".4" stop-color="#b08a4c"/><stop offset=".75" stop-color="#a9793a"/><stop offset="1" stop-color="#7d5226"/></linearGradient>
<linearGradient id="topsoot" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#060505" stop-opacity=".5"/><stop offset="1" stop-color="#060505" stop-opacity="0"/></linearGradient>
<filter id="cast" filterUnits="userSpaceOnUse" x="0" y="-190" width="1130" height="230" color-interpolation-filters="sRGB"><feGaussianBlur in="SourceAlpha" stdDeviation="2.1" result="b"/><feTurbulence type="fractalNoise" baseFrequency=".16 .22" numOctaves="4" seed="4"/><feColorMatrix values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  1.5 0 0 0 -.25" result="n"/><feComposite in="b" in2="n" operator="arithmetic" k2="1" k3=".13" result="h"/><feDiffuseLighting in="h" surfaceScale="6" diffuseConstant="1.3" lighting-color="#fff2dc" result="d"><feDistantLight azimuth="240" elevation="48"/></feDiffuseLighting><feSpecularLighting in="h" surfaceScale="6" specularConstant=".55" specularExponent="22" lighting-color="#ffcf8a" result="s"><feDistantLight azimuth="240" elevation="42"/></feSpecularLighting><feComposite in="SourceGraphic" in2="d" operator="arithmetic" k1="1.15" result="l"/><feComposite in="l" in2="s" operator="arithmetic" k2="1" k3=".7"/><feComposite in2="SourceAlpha" operator="in"/></filter>
<filter id="nR" x="0" y="0" width="1" height="1" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".035 .05" numOctaves="5" seed="21"/><feColorMatrix values="6 0 0 0 -3.1  6 0 0 0 -3.1  6 0 0 0 -3.1  0 0 0 0 1"/></filter><mask id="rust" maskUnits="userSpaceOnUse" x="0" y="-190" width="1130" height="230"><rect y="-190" width="1130" height="230" filter="url(#nR)"/></mask>
<filter id="nS" x="0" y="0" width="1" height="1" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".075 .006" numOctaves="4" seed="13"/><feColorMatrix values="5 0 0 0 -2.4  5 0 0 0 -2.4  5 0 0 0 -2.4  0 0 0 0 1"/></filter><mask id="streaks" maskUnits="userSpaceOnUse" x="0" y="-190" width="1130" height="230"><rect y="-190" width="1130" height="230" filter="url(#nS)"/></mask>
<filter id="nG" x="0" y="0" width="1" height="1" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".018 .03" numOctaves="6" seed="5" result="t"/><feComposite in="SourceGraphic" in2="t" operator="arithmetic" k2="1.15" k3="2.6" k4="-1.36"/><feColorMatrix values="1 0 0 0 0  1 0 0 0 0  1 0 0 0 0  0 0 0 0 1"/></filter><linearGradient id="fall" x1="0" y1="0" x2="0" y2="1"><stop offset=".12" stop-color="#fff"/><stop offset=".45" stop-color="#999"/><stop offset=".8" stop-color="#4a4a4a"/><stop offset="1" stop-color="#6a6a6a"/></linearGradient><mask id="grime" maskUnits="userSpaceOnUse" x="0" y="-190" width="1130" height="230"><rect y="-190" width="1130" height="230" fill="url(#fall)" filter="url(#nG)"/></mask>
<filter id="haze" filterUnits="userSpaceOnUse" x="-120" y="-480" width="1300" height="520" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".02" numOctaves="5" seed="7"/><feDisplacementMap in="SourceGraphic" scale="46" xChannelSelector="R" yChannelSelector="G"/><feGaussianBlur stdDeviation="2.4"/></filter>
<filter id="sooted" filterUnits="userSpaceOnUse" x="-120" y="-270" width="190" height="290" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".05 .03" numOctaves="5" seed="17"/><feColorMatrix values="2.6 0 0 0 -.62  2.6 0 0 0 -.66  2.6 0 0 0 -.68  0 0 0 0 1" result="t"/><feComposite in="SourceGraphic" in2="t" operator="arithmetic" k1=".95" k2=".12"/><feComposite in2="SourceAlpha" operator="in"/></filter>
<filter id="grain" x="0" y="0" width="1" height="1" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".8" numOctaves="2" seed="3"/><feColorMatrix values="0 0 0 0 .5  0 0 0 0 .5  0 0 0 0 .5  1.6 0 0 0 -.72"/></filter></defs>'''
def picture(w, h, W, H, foot, tx, ty, ts, men, rib, clear=False, up=16, bar=None):
    """W, H: the arch. foot: y of its foot. men: (where, scale, which, y). rib: half width, sag, height, y, size of the letters, space between them"""
    cx = w / 2; t, _ = title(up); o = '' if clear else B(0, 0, w, h, 'url(#bg)') + ''.join(G(P('M0,0 L-9,-%d H9Z' % 1500, '#ffffff', opacity=.018), cx, foot, 1, a) for a in range(-84, 90, 12))
    T = G(t, tx, ty, ts); smoke_first = T; f = G(landscape(W, H), cx, foot); clip = '<clipPath id="win"><path transform="translate(%.1f %.1f)" d="%s"/></clipPath>' % (cx, foot, arch(W, H)); o += '<g clip-path="url(#win)">%s</g>' % f + clip + G(frame(W, H), cx, foot)
    rw, sag, rh, ry, cap, track = rib; low = foot + ry
    for q in (-1, 1):                                                       # wheat up both sides, outside the frame
        for i in range(5): o += G(ear(64, 84, 16 + 4 * i), cx + q * (W + 34 + 7 * i), low - 6 - 57 * i + 30, 1.0 - .05 * i, 0, sx=q * (1.0 - .05 * i)) + (G(leaf(92, 46, '#56708a'), cx + q * (W + 30), low - 50 * i + 22, 1, 0, sx=q) if i < 4 else '')
    clipm = '<clipPath id="men"><rect x="0" y="-50" width="%d" height="%.1f"/></clipPath>' % (w, low + sag + rh * .6 + 50); o += clipm + '<g clip-path="url(#men)">'
    for x, s, who, y in men: o += G(who(), cx + x, foot + y, s)
    g = random.Random(9); 
    for i in range(15): x = min(m[0] for m in men) - 200 + i * 22 + g.uniform(-9, 9); r = g.uniform(24, 40); yy = low + sag * (1 - (x / rw) ** 2) + g.uniform(-14, 12); k = [(r * g.uniform(.75, 1.1) * math.cos(a), r * g.uniform(.7, 1.) * math.sin(a)) for a in [j * math.pi / 3 + g.uniform(-.2, .2) for j in range(6)]]; c = (g.uniform(-6, 6), g.uniform(-9, 2)); pts = lambda q: ' L'.join('%.1f,%.1f' % p for p in q); o += G(P('M' + pts(k) + 'Z', '#0a0d13', stroke='#5a6a85', stroke_width=2.6, stroke_linejoin='round') + P('M%s Z' % pts([k[3], k[4], c]), '#3a475d') + P('M%s Z' % pts([k[4], k[5], c]), '#6b7c98') + P('M%s Z' % pts([k[5], k[0], c]), '#27324a'), cx + x, yy)
    mx = max(m[0] for m in men); yb = low + sag * (1 - ((mx + 20) / rw) ** 2)
    for dx, dy, r, L, c, c2, a in ((-6, -10, 30, 190, '#8c2f2b', '#c65a48', 5), (36, -58, 26, 150, '#c9a45a', '#8a6428', -3)): o += G(bolt(r, L, c, c2), cx + mx + dx, yb + dy, 1, a)
    o += G(sheaf(11, 74, 52, 70), cx, low + sag + 24, .92) + '</g>'
    r_, y = ribbon(rw, sag, rh); o += G(r_ + words('COAL, CORN & CLOTH', y, cap, rh / 2, track), cx, low); yb = low + sag + rh
    if not bar:
     for q in (-1, 1): o += ''.join(G(ear(56, 70, 10, awn=False), cx + q * (52 + 62 * i), yb + 38 - 7 * i, .62, q * 84) for i in (2, 1, 0))
     o += P('M%.1f,%.1f l34,34 l-34,34 l-34,-34z' % (cx, yb - 2 + 12), '#101929', stroke=GOLD, stroke_width=5) + G(cogwheel(12, 10, GOLD, '#101929'), cx, yb + 44)
    o = o.replace('<g clip-path="url(#win)">', smoke_first + '<g clip-path="url(#win)">', 1)
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">%s%s%s</svg>' % (w, h, w, h, DEFS, o, '' if clear else B(0, 0, w, h, '#fff', filter='url(#grain)', opacity=.10))
def png(name, w, h, scale=1, clear=False):
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        b = p.chromium.launch(); g = b.new_page(viewport=dict(width=w, height=h), device_scale_factor=scale); g.set_content('<body style="margin:0;background:transparent">' + open(OUT + name + '.svg').read()); g.screenshot(path=OUT + name + '.png', omit_background=clear); b.close()
WIDE = lambda: picture(1920, 1080, 700, 416, 750, 468, 256, .95, ((-418, .77, coal_master, -258), (418, .77, cloth_master, -258), (0, .82, corn_master, -246)), (690, 46, 104, 92, 52, 9), up=-6)
SQUARE = lambda: picture(1600, 1600, 600, 680, 1180, 198, 392, 1.155, ((-365, .92, coal_master, -300), (365, .92, cloth_master, -300), (0, 1.06, corn_master, -345)), (620, 50, 118, 118, 54, 6), up=44)
LOAD = lambda: picture(1920, 1080, 690, 400, 716, 503, 226, .88, ((-410, .75, coal_master, -252), (410, .75, cloth_master, -252), (0, .80, corn_master, -240)), (680, 44, 100, 88, 50, 9), up=-6, bar=True)      # the loading screen: clear below the ribbon, where the bar goes
def with_bar(svg, done=.17, says='Loading Map Tiles'):
    """what the game would draw over it (only to look at)"""
    x, y, w, h = 480, 988, 960, 34; f = ' font-family="TeX Gyre Schola" font-weight="bold" text-anchor="middle"'
    o = B(x - 6, y - 6, w + 12, h + 12, '#05080d', 5) + B(x - 3, y - 3, w + 6, h + 6, GOLD, 4) + B(x, y, w, h, '#131c2b', 2) + B(x, y, w * done, h, 'url(#brassbar)', 2) + ''.join(C(q, y + h / 2, 5, GOLD2) for q in (x - 18, x + w + 18))
    o += '<text x="960" y="%d" font-size="24" fill="#f4e8cc"%s stroke="#0b111c" stroke-width="5" paint-order="stroke">%d%%</text><text x="960" y="%d" font-size="21" fill="#c9b78c"%s>%s</text>' % (y + 26, f, round(done * 100), y + 68, f, says)
    return svg.replace('</svg>', '<linearGradient id="brassbar" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#e9b45a"/><stop offset="1" stop-color="#93541a"/></linearGradient>' + o + '</svg>')
def LOGO(): return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-120 -340 1290 380" width="1290" height="380">' + DEFS + title()[0] + '</svg>'
if __name__ == '__main__':
    todo = [a for a in sys.argv[1:] if a[0] != '-'] or ['wide', 'square', 'loading', 'loading_shown', 'logo']
    if '--game' in sys.argv: todo = ['loading']
    for name, make, w, h, k in (('wide', WIDE, 1920, 1080, 2), ('square', SQUARE, 1600, 1600, 1), ('loading', LOAD, 1920, 1080, 2), ('loading_shown', lambda: with_bar(LOAD()), 1920, 1080, 1), ('logo', LOGO, 1290, 380, 2)):
        if name in todo: n = 'title_' + name + ('' if SOOT else '_bright'); open(OUT + n + '.svg', 'w').write(make()); png(n, w, h, k, name == 'logo')
    if '--game' in sys.argv:                                                # LuaIntro/Addons/main.lua draws it, and the bar
        from PIL import Image
        Image.open(OUT + n + '.png').convert('RGB').resize((2560, 1440), Image.LANCZOS).save(os.path.join(HERE, '..', '..', '..', 'LuaIntro', 'Images', 'title.jpg'), quality=92, subsampling=0)
