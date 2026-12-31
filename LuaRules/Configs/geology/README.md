# What is in the ground, map by map

One file for each map, named as in `arrival_points.lua`: the map's name in lower case with everything but letters and
digits left out (`1944mororiverv1.lua`). A map with no file has its deposits made up from its name and its ground, the
same every time.

    return {
    	{ kind = "clay", richness = 1.25, 1200, 1300,  1500, 1280,  1620, 1500,  1300, 1610 },
    }

`kind` is clay, coal or stone. `richness` is how fast it can be dug, 1 being ordinary. The rest is the x and z of each
corner in turn (elmos), and the edges may not cross. Deposits of different kinds can overlap.

To make one without typing any of that (in the game, with `/cheat`):

1. `/luarules ind_ground clear` if you don't want to begin from what is there
2. `/luarules ind_ground draw clay` (or `draw clay 1.5`, for its richness), then click round it. A right click ends it
3. `/luarules ind_ground undo` takes the last one away
4. `/luarules ind_ground list` prints the file, to the chat and `infolog.txt`

`/luarules ind_ground` alone shows and hides them all. Nothing drawn is kept until it is in a file here.
