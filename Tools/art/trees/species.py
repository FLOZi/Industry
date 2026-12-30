"""The trees: those of the woods and cloughs of West Yorkshire in the 1850s. Lengths in elmos (8 to a metre; a man is 13.6).
As the game shows them they are about two thirds of life size, as the map's own are, or they would hide the town.

height, girth (radius of the trunk at the ground), crown (its radius), base (how far up it begins, of the height),
limbs, rise (degrees above level at which they leave the trunk; low ones, high ones), forks: how far up the trunk goes as one, lobes:
clumps of leaves (radius; how many cards to one), leaf: the size of a spray, shape: crown's radius at 0 to 1 of its height,
bend: how crooked. stems: of a coppice stool (number, height, spread), or None if it does not grow again when cut"""
S = dict
SPECIES = dict(
    # sessile oak: the tree of the valley sides, and most of the coppice (its bark went to the tanners)
    oak=S(height=92, girth=4.3, crown=37, base=.24, limbs=12, rise=(16, 52), forks=.62, lobe=14.5, cards=6, spray=25, shape=(.62, .95, 1., .84, .42), bend=.30, stems=(9, 50, 23)),
    # silver birch: slender, and comes up by itself wherever wood is cleared
    birch=S(height=88, girth=2.3, crown=21, base=.26, limbs=15, rise=(24, 62), forks=1., lobe=9.5, cards=5, spray=20, shape=(.58, .94, .96, .68, .25), bend=.12, stems=(8, 48, 16)),
    # ash: tall and open, with rising limbs. For handles, wheels and carts
    ash=S(height=102, girth=3.5, crown=30, base=.32, limbs=11, rise=(34, 66), forks=.7, lobe=13, cards=6, spray=25, shape=(.6, .92, 1., .8, .38), bend=.16, stems=(9, 58, 19)),
    # alder: by the becks. Clog soles, and charcoal for gunpowder
    alder=S(height=74, girth=2.7, crown=20, base=.18, limbs=14, rise=(8, 48), forks=1., lobe=10, cards=6, spray=19, shape=(.66, .96, .96, .72, .3), bend=.10, stems=(9, 44, 17)),
    # rowan: small, on the moor's edge
    rowan=S(height=52, girth=1.7, crown=18, base=.26, limbs=9, rise=(32, 66), forks=.6, lobe=9, cards=6, spray=17, shape=(.6, .95, 1., .8, .4), bend=.18, stems=(8, 36, 15)),
    # hazel: hardly ever a tree, always a coppice: hurdles, hedge stakes and bobbins
    hazel=S(height=40, girth=1.6, crown=20, base=.12, limbs=9, rise=(36, 70), forks=.35, lobe=9.5, cards=6, spray=17, shape=(.7, 1., 1., .82, .45), bend=.22, stems=(13, 40, 21)),
    # Scots pine: in the plantations of the estates. It does not grow again from a stump
    pine=S(height=108, girth=3.4, crown=23, base=.52, limbs=11, rise=(4, 44), forks=1., lobe=11, cards=6, spray=20, shape=(.72, 1., .96, .78, .42), bend=.12, stems=None),
)
NAMES = list(SPECIES)
A = 2048; CELL = 404                                                       # the picture, and a spray of leaves on it
def leaf_cell(name, inner): i = NAMES.index(name) * 2 + inner; return i % 5 * 409 + 2, i // 5 * 409 + 2, CELL, CELL
def bark_cell(name): return NAMES.index(name) * 210 + 2, 1232, 204, 812
CUT, MOSS = (1476, 1232, 200, 200), (1476, 1442, 200, 200)                      # sawn across; an old stool
