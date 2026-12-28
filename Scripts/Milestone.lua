-- The mile marker. Its painted names are placeholders, on pieces of their own: they are hidden
-- once it has been given real ones, which settlement_milestones.lua draws in their place.
include "Building.lua"

local road, left, right = piece("names_road", "names_left", "names_right")

function HidePlaceholders()
	Hide(road)
	Hide(left)
	Hide(right)
end
