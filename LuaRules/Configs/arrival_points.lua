-- Where newcomers come into the map, per map: { x, z } in elmos, normally on a road at the map
-- edge. The key is the map's name in lower case with everything but letters and digits left
-- out ("1944 Moro River V1" and "1944_Moro_River_V1" are both "1944mororiverv1").
--
-- A map that is not listed here gets the point on the edge of the map nearest the team's start
-- position, see settlement_arrivals.lua.
return {
	-- the road that leaves the map's east edge (terrain type 255 in the map's type map, at
	-- x 10144 to 10240, z 3168 to 3344)
	["1944mororiverv1"] = { 10180, 3256 },
}
