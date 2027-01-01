-- Made by Tools/art/carried/build.py, from carts.py: change them there. What folk push, and where its parts are, in elmos, for
-- someone who stands at 0, 0, 0 and faces z. body, wheel: shapes in carried_models.lua (the wheel about its own middle). hands: where
-- theirs are. rest: how many degrees it is let down about its axle, to stand on its legs.
return {
	handcart = { body = "handcart", wheel = "handcartwheel", axle = { y = 4.1, z = 13.2 }, radius = 4.1, hands = { y = 6.2, z = 2 }, rest = 10.2 },
	barrow = { body = "barrow", wheel = "barrowwheel", axle = { y = 1.9, z = 13.4 }, radius = 1.9, hands = { y = 6.2, z = 2 }, rest = 7.6 },
}
