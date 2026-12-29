-- For a building with a date stone: include this after Building.lua and call BlankYear() first
-- thing in script.Create, then ShowDefaultYear() when Building.lua's own is done.
--
-- The stone on the model is blank. Its figures are pieces, one for each that can stand in each
-- place: year1_1; year2_8 and year2_9; year3_0 to year3_9; year4_0 to year4_9. So 1800 to 1999.
--
-- manager_workers.lua calls SetYear when the building is finished, and again after a load, with
-- the year it was built if there is a calendar to say (GG.Year, see Docs/ROADMAP.md).

local DEFAULT_YEAR = 1837 -- those that were there before the game began, or if nobody knows

local figures = {} -- figures[place][figure] = piece
for place = 1, 4 do
	figures[place] = {}
	for figure = 0, 9 do
		figures[place][figure] = piece("year" .. place .. "_" .. figure)
	end
end

local shown

local function HideAll()
	for place = 1, 4 do
		for _, p in pairs(figures[place]) do Hide(p) end
	end
end

function BlankYear()
	if not shown then HideAll() end -- (a loaded one may have been told its year already)
end

function SetYear(year)
	year = math.floor(year or DEFAULT_YEAR)
	if year < 1800 or year > 1999 then year = DEFAULT_YEAR end
	if year == shown then return end
	HideAll()
	for place = 1, 4 do
		Show(figures[place][math.floor(year / 10 ^ (4 - place)) % 10])
	end
	shown = year
end

-- For one that stands there finished and has not been told a year
function ShowDefaultYear()
	if not shown and select(5, Spring.GetUnitHealth(unitID)) >= 1 then SetYear() end
end
