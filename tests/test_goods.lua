-- texlua tests/test_goods.lua
local Goods = dofile("LuaRules/Includes/goods.lua")
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

check(Goods.Valid("bricks") and Goods.Valid("timber") and Goods.Valid("wheat") and Goods.Valid("flour") and Goods.Valid("bread"), "known goods are valid")
check(not Goods.Valid("brciks"), "a typo is not")
check(not Goods.Valid(nil) and not Goods.Valid(5) and not Goods.Valid(""), "non-strings and empty are not")
check(Goods.Name("bricks") == "Bricks" and Goods.Name("nope") == "nope", "display name, with a fallback")
local list = Goods.List()
check(#list == 10 and list[1] == "bread" and list[2] == "bricks" and list[10] == "wheat", "list is sorted")

print(failed == 0 and "goods: ok" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
