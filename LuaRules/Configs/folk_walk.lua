-- Made by Tools/art/folk/walk.py: change it there. How folk walk: the poses of one cycle (two steps).
-- cycle: elmos covered in it. Each pose: drop, how far the hips are from standing height, and turns in degrees.
return {
	folk_male = {
		cycle = 11.6,
		poses = {
			{ drop = -0.57, x = { lthigh = -34.8, lleg = 5.7, lfoot = 13.0, luparm = 26.0, lloarm = -5.5, rthigh = 23.3, rleg = 5.7, rfoot = -6.0, ruparm = -22.0, rloarm = -38.5 }, y = { pelvis = -4.0, torso = 7.6, head = -3.6 } },
			{ drop = -0.38, x = { lthigh = -26.8, lleg = 28.8, lfoot = -2.0, luparm = 14.0, lloarm = -13.7, rthigh = -0.4, rleg = 50.0, rfoot = -45.6, ruparm = -10.0, rloarm = -30.3 }, y = { pelvis = -2.0, torso = 3.8, head = -1.8 } },
			{ drop = -0.31, x = { lthigh = -7.1, lleg = 28.2, lfoot = -21.1, luparm = -10.0, lloarm = -30.2, rthigh = -46.8, rleg = 53.8, rfoot = -6.9, ruparm = 14.0, rloarm = -13.8 }, y = { pelvis = 2.0, torso = -3.8, head = 1.8 } },
			{ drop = -0.57, x = { lthigh = 23.3, lleg = 5.7, lfoot = -6.0, luparm = -22.0, lloarm = -38.5, rthigh = -34.8, rleg = 5.7, rfoot = 13.0, ruparm = 26.0, rloarm = -5.5 }, y = { pelvis = 4.0, torso = -7.6, head = 3.6 } },
			{ drop = -0.38, x = { lthigh = -0.4, lleg = 50.0, lfoot = -45.6, luparm = -10.0, lloarm = -30.3, rthigh = -26.8, rleg = 28.8, rfoot = -2.0, ruparm = 14.0, rloarm = -13.7 }, y = { pelvis = 2.0, torso = -3.8, head = 1.8 } },
			{ drop = -0.31, x = { lthigh = -46.8, lleg = 53.8, lfoot = -6.9, luparm = 14.0, lloarm = -13.7, rthigh = -7.1, rleg = 28.2, rfoot = -21.1, ruparm = -10.0, rloarm = -30.3 }, y = { pelvis = -2.0, torso = 3.8, head = -1.8 } },
		},
		hold = { -- how the arms are when carrying: these stay as they are
			hod = { ruparm = 37, rloarm = -103 },
			shoulder = { ruparm = -30, rloarm = -108 },
			sack = { ruparm = -29, rloarm = -117 },
			arms = { luparm = 13, lloarm = -80, ruparm = 13, rloarm = -80 },
		},
		work = { -- poses one after another, each taking so many frames; what is not named stays put
			hammer = {
				{ frames = 12, x = { ruparm = -58, rloarm = -112, luparm = -28, lloarm = -62 }, y = { torso = -8, head = 4 } },
				{ frames = 4, x = { ruparm = -44, rloarm = -46 }, y = { torso = 5 } },
				{ frames = 3, x = {  }, y = {  } },
				{ frames = 5, x = { ruparm = -48, rloarm = -66 }, y = {  } },
			},
			scythe = {
				{ frames = 20, x = { luparm = 4, lloarm = -72, ruparm = -33, rloarm = 0 }, y = { torso = -34, head = 20 } },
				{ frames = 13, x = {  }, y = { torso = 36, head = -14 } },
				{ frames = 3, x = {  }, y = {  } },
			},
			sow = {
				{ frames = 13, x = { luparm = 10, lloarm = -70, ruparm = 10, rloarm = -81 }, y = { torso = 6, head = 0 } },
				{ frames = 3, x = {  }, y = {  } },
				{ frames = 8, x = { ruparm = -58, rloarm = -22 }, y = { torso = -20, head = 10 } },
				{ frames = 3, x = {  }, y = {  } },
			},
			axe = {
				{ frames = 18, x = { luparm = 4, lloarm = -73, ruparm = -31, rloarm = -1 }, y = { torso = -22, head = 24 } },
				{ frames = 4, x = {  }, y = {  } },
				{ frames = 6, x = {  }, y = { torso = 62, head = -34 } },
				{ frames = 7, x = {  }, y = {  } },
			},
			saw = {
				cycle = 48, -- all in step
				{ frames = 6, x = { luparm = -40, lloarm = -79, ruparm = -40, rloarm = -79, torso = -3, head = 1 }, y = {  } },
				{ frames = 6, x = { luparm = -54, lloarm = -70, ruparm = -54, rloarm = -70, torso = -5, head = 2 }, y = {  } },
				{ frames = 6, x = { luparm = -40, lloarm = -79, ruparm = -40, rloarm = -79, torso = -3, head = 1 }, y = {  } },
				{ frames = 6, x = { luparm = -17, lloarm = -81, ruparm = -17, rloarm = -81, torso = 4, head = -2 }, y = {  } },
				{ frames = 6, x = { luparm = -13, lloarm = -59, ruparm = -13, rloarm = -59, torso = 11, head = -4 }, y = {  } },
				{ frames = 6, x = { luparm = -18, lloarm = -43, ruparm = -18, rloarm = -43, torso = 13, head = -5 }, y = {  } },
				{ frames = 6, x = { luparm = -13, lloarm = -59, ruparm = -13, rloarm = -59, torso = 11, head = -4 }, y = {  } },
				{ frames = 6, x = { luparm = -17, lloarm = -81, ruparm = -17, rloarm = -81, torso = 4, head = -2 }, y = {  } },
			},
			pit = {
				cycle = 48, -- all in step
				{ frames = 6, x = { luparm = -70, lloarm = -67, ruparm = -70, rloarm = -67, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -86, lloarm = -55, ruparm = -86, rloarm = -55, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -70, lloarm = -67, ruparm = -70, rloarm = -67, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -38, lloarm = -78, ruparm = -38, rloarm = -78, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -22, lloarm = -63, ruparm = -22, rloarm = -63, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -21, lloarm = -51, ruparm = -21, rloarm = -51, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -22, lloarm = -63, ruparm = -22, rloarm = -63, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -38, lloarm = -78, ruparm = -38, rloarm = -78, torso = 0, head = -22 }, y = {  } },
			},
			plant = {
				{ frames = 16, x = { torso = 34, head = -6, luparm = -46, lloarm = -30, ruparm = -40, rloarm = -42 }, y = {  } },
				{ frames = 8, x = { ruparm = -62, rloarm = -14, torso = 40 }, y = {  } },
				{ frames = 8, x = { ruparm = -40, rloarm = -42 }, y = {  } },
				{ frames = 8, x = { luparm = -60, lloarm = -14 }, y = {  } },
			},
		},
		push = { -- walking bent to a load: as the walk itself, with the hands on it
			push_west = {
				cycle = 8.6,
				{ drop = -1.12, x = { lthigh = -44.4, lleg = 61.9, lfoot = -33.5, rthigh = 21.8, rleg = 21.3, rfoot = -26.8, luparm = -86.0, lloarm = -68.0, ruparm = -70.0, rloarm = -67.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -0.93, x = { lthigh = -26.3, lleg = 58.6, lfoot = -32.3, rthigh = 38.8, rleg = 5.7, rfoot = -28.2, luparm = -82.0, lloarm = -69.0, ruparm = -68.0, rloarm = -65.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -0.86, x = { lthigh = -4.0, lleg = 44.4, lfoot = -40.4, rthigh = -30.0, rleg = 74.2, rfoot = -44.3, luparm = -81.0, lloarm = -69.0, ruparm = -67.0, rloarm = -65.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -1.12, x = { lthigh = 21.8, lleg = 21.3, lfoot = -26.8, rthigh = -44.4, rleg = 61.9, rfoot = -33.5, luparm = -86.0, lloarm = -68.0, ruparm = -70.0, rloarm = -67.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -0.93, x = { lthigh = 38.8, lleg = 5.7, lfoot = -28.2, rthigh = -26.3, rleg = 58.6, rfoot = -32.3, luparm = -82.0, lloarm = -69.0, ruparm = -68.0, rloarm = -65.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -0.86, x = { lthigh = -30.0, lleg = 74.2, lfoot = -44.3, rthigh = -4.0, rleg = 44.4, rfoot = -40.4, luparm = -81.0, lloarm = -69.0, ruparm = -67.0, rloarm = -65.0, torso = 33.0, head = -19.8 }, y = {} },
			},
			push_east = {
				cycle = 8.6,
				{ drop = -1.12, x = { lthigh = -44.4, lleg = 61.9, lfoot = -33.5, rthigh = 21.8, rleg = 21.3, rfoot = -26.8, luparm = -70.0, lloarm = -67.0, ruparm = -86.0, rloarm = -68.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -0.93, x = { lthigh = -26.3, lleg = 58.6, lfoot = -32.3, rthigh = 38.8, rleg = 5.7, rfoot = -28.2, luparm = -68.0, lloarm = -65.0, ruparm = -82.0, rloarm = -69.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -0.86, x = { lthigh = -4.0, lleg = 44.4, lfoot = -40.4, rthigh = -30.0, rleg = 74.2, rfoot = -44.3, luparm = -67.0, lloarm = -65.0, ruparm = -81.0, rloarm = -69.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -1.12, x = { lthigh = 21.8, lleg = 21.3, lfoot = -26.8, rthigh = -44.4, rleg = 61.9, rfoot = -33.5, luparm = -70.0, lloarm = -67.0, ruparm = -86.0, rloarm = -68.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -0.93, x = { lthigh = 38.8, lleg = 5.7, lfoot = -28.2, rthigh = -26.3, rleg = 58.6, rfoot = -32.3, luparm = -68.0, lloarm = -65.0, ruparm = -82.0, rloarm = -69.0, torso = 33.0, head = -19.8 }, y = {} },
				{ drop = -0.86, x = { lthigh = -30.0, lleg = 74.2, lfoot = -44.3, rthigh = -4.0, rleg = 44.4, rfoot = -40.4, luparm = -67.0, lloarm = -65.0, ruparm = -81.0, rloarm = -69.0, torso = 33.0, head = -19.8 }, y = {} },
			},
		},
	},
	folk_female = {
		cycle = 8.8,
		poses = {
			{ drop = -0.42, x = { lthigh = -28.5, lleg = 5.5, lfoot = 6.9, luparm = 17.0, lloarm = -3.5, rthigh = 13.2, rleg = 12.2, rfoot = -4.8, ruparm = -13.0, rloarm = -24.5 }, y = { pelvis = -5.0, torso = 9.5, head = -4.5, skirt = -5.3 } },
			{ drop = -0.27, x = { lthigh = -22.5, lleg = 23.8, lfoot = -1.3, luparm = 9.5, lloarm = -8.7, rthigh = 1.7, rleg = 39.1, rfoot = -33.2, ruparm = -5.5, rloarm = -19.3 }, y = { pelvis = -2.5, torso = 4.8, head = -2.3, skirt = -5.1 } },
			{ drop = -0.22, x = { lthigh = -7.7, lleg = 24.3, lfoot = -16.6, luparm = -5.5, lloarm = -19.2, rthigh = -37.9, rleg = 47.9, rfoot = -9.9, ruparm = 9.5, rloarm = -8.8 }, y = { pelvis = 2.5, torso = -4.7, head = 2.2, skirt = 0.1 } },
			{ drop = -0.42, x = { lthigh = 13.2, lleg = 12.2, lfoot = -4.8, luparm = -13.0, lloarm = -24.5, rthigh = -28.5, rleg = 5.5, rfoot = 6.9, ruparm = 17.0, rloarm = -3.5 }, y = { pelvis = 5.0, torso = -9.5, head = 4.5, skirt = 5.3 } },
			{ drop = -0.27, x = { lthigh = 1.7, lleg = 39.1, lfoot = -33.2, luparm = -5.5, lloarm = -19.3, rthigh = -22.5, rleg = 23.8, rfoot = -1.3, ruparm = 9.5, rloarm = -8.7 }, y = { pelvis = 2.5, torso = -4.8, head = 2.3, skirt = 5.1 } },
			{ drop = -0.22, x = { lthigh = -37.9, lleg = 47.9, lfoot = -9.9, luparm = 9.5, lloarm = -8.7, rthigh = -7.7, rleg = 24.3, rfoot = -16.6, ruparm = -5.5, rloarm = -19.3 }, y = { pelvis = -2.5, torso = 4.8, head = -2.3, skirt = -0.1 } },
		},
		hold = { -- how the arms are when carrying: these stay as they are
			hod = { ruparm = 30, rloarm = -85 },
			shoulder = { ruparm = -35, rloarm = -92 },
			sack = { ruparm = -33, rloarm = -103 },
			arms = { luparm = 5, lloarm = -63, ruparm = 5, rloarm = -63 },
		},
		work = { -- poses one after another, each taking so many frames; what is not named stays put
			hammer = {
				{ frames = 12, x = { ruparm = -58, rloarm = -112, luparm = -28, lloarm = -62 }, y = { torso = -8, head = 4 } },
				{ frames = 4, x = { ruparm = -44, rloarm = -46 }, y = { torso = 5 } },
				{ frames = 3, x = {  }, y = {  } },
				{ frames = 5, x = { ruparm = -48, rloarm = -66 }, y = {  } },
			},
			scythe = {
				{ frames = 20, x = { luparm = -5, lloarm = -53, ruparm = -30, rloarm = 0 }, y = { torso = -34, head = 20 } },
				{ frames = 13, x = {  }, y = { torso = 36, head = -14 } },
				{ frames = 3, x = {  }, y = {  } },
			},
			sow = {
				{ frames = 13, x = { luparm = 1, lloarm = -51, ruparm = 1, rloarm = -63 }, y = { torso = 6, head = 0 } },
				{ frames = 3, x = {  }, y = {  } },
				{ frames = 8, x = { ruparm = -58, rloarm = -22 }, y = { torso = -20, head = 10 } },
				{ frames = 3, x = {  }, y = {  } },
			},
			axe = {
				{ frames = 18, x = { luparm = -5, lloarm = -54, ruparm = -28, rloarm = 0 }, y = { torso = -22, head = 24 } },
				{ frames = 4, x = {  }, y = {  } },
				{ frames = 6, x = {  }, y = { torso = 62, head = -34 } },
				{ frames = 7, x = {  }, y = {  } },
			},
			saw = {
				cycle = 48, -- all in step
				{ frames = 6, x = { luparm = -64, lloarm = -53, ruparm = -64, rloarm = -53, torso = -3, head = 1 }, y = {  } },
				{ frames = 6, x = { luparm = -80, lloarm = -36, ruparm = -80, rloarm = -36, torso = -5, head = 2 }, y = {  } },
				{ frames = 6, x = { luparm = -64, lloarm = -53, ruparm = -64, rloarm = -53, torso = -3, head = 1 }, y = {  } },
				{ frames = 6, x = { luparm = -34, lloarm = -67, ruparm = -34, rloarm = -67, torso = 4, head = -2 }, y = {  } },
				{ frames = 6, x = { luparm = -23, lloarm = -51, ruparm = -23, rloarm = -51, torso = 11, head = -4 }, y = {  } },
				{ frames = 6, x = { luparm = -26, lloarm = -35, ruparm = -26, rloarm = -35, torso = 13, head = -5 }, y = {  } },
				{ frames = 6, x = { luparm = -23, lloarm = -51, ruparm = -23, rloarm = -51, torso = 11, head = -4 }, y = {  } },
				{ frames = 6, x = { luparm = -34, lloarm = -67, ruparm = -34, rloarm = -67, torso = 4, head = -2 }, y = {  } },
			},
			pit = {
				cycle = 48, -- all in step
				{ frames = 6, x = { luparm = -101, lloarm = -22, ruparm = -101, rloarm = -22, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -120, lloarm = 0, ruparm = -120, rloarm = 0, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -101, lloarm = -22, ruparm = -101, rloarm = -22, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -61, lloarm = -53, ruparm = -61, rloarm = -53, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -37, lloarm = -49, ruparm = -37, rloarm = -49, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -33, lloarm = -39, ruparm = -33, rloarm = -39, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -37, lloarm = -49, ruparm = -37, rloarm = -49, torso = 0, head = -22 }, y = {  } },
				{ frames = 6, x = { luparm = -61, lloarm = -53, ruparm = -61, rloarm = -53, torso = 0, head = -22 }, y = {  } },
			},
			plant = {
				{ frames = 16, x = { torso = 34, head = -6, luparm = -46, lloarm = -30, ruparm = -40, rloarm = -42 }, y = {  } },
				{ frames = 8, x = { ruparm = -62, rloarm = -14, torso = 40 }, y = {  } },
				{ frames = 8, x = { ruparm = -40, rloarm = -42 }, y = {  } },
				{ frames = 8, x = { luparm = -60, lloarm = -14 }, y = {  } },
			},
		},
		push = { -- walking bent to a load: as the walk itself, with the hands on it
			push_west = {
				cycle = 7.6,
				{ drop = -0.92, x = { lthigh = -39.8, lleg = 56.0, lfoot = -32.2, rthigh = 18.3, rleg = 21.8, rfoot = -23.8, luparm = -112.0, lloarm = -13.0, ruparm = -98.0, rloarm = -18.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.77, x = { lthigh = -24.1, lleg = 53.7, lfoot = -29.6, rthigh = 34.2, rleg = 5.5, rfoot = -23.4, luparm = -109.0, lloarm = -15.0, ruparm = -96.0, rloarm = -18.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.72, x = { lthigh = -4.4, lleg = 41.6, lfoot = -37.2, rthigh = -27.9, rleg = 68.8, rfoot = -40.9, luparm = -107.0, lloarm = -17.0, ruparm = -96.0, rloarm = -17.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.92, x = { lthigh = 18.3, lleg = 21.8, lfoot = -23.8, rthigh = -39.8, rleg = 56.0, rfoot = -32.2, luparm = -112.0, lloarm = -13.0, ruparm = -98.0, rloarm = -18.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.77, x = { lthigh = 34.2, lleg = 5.5, lfoot = -23.4, rthigh = -24.1, rleg = 53.7, rfoot = -29.6, luparm = -109.0, lloarm = -15.0, ruparm = -96.0, rloarm = -18.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.72, x = { lthigh = -27.9, lleg = 68.8, lfoot = -40.9, rthigh = -4.4, rleg = 41.6, rfoot = -37.2, luparm = -107.0, lloarm = -17.0, ruparm = -96.0, rloarm = -17.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
			},
			push_east = {
				cycle = 7.6,
				{ drop = -0.92, x = { lthigh = -39.8, lleg = 56.0, lfoot = -32.2, rthigh = 18.3, rleg = 21.8, rfoot = -23.8, luparm = -98.0, lloarm = -18.0, ruparm = -112.0, rloarm = -13.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.77, x = { lthigh = -24.1, lleg = 53.7, lfoot = -29.6, rthigh = 34.2, rleg = 5.5, rfoot = -23.4, luparm = -96.0, lloarm = -18.0, ruparm = -109.0, rloarm = -15.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.72, x = { lthigh = -4.4, lleg = 41.6, lfoot = -37.2, rthigh = -27.9, rleg = 68.8, rfoot = -40.9, luparm = -96.0, lloarm = -17.0, ruparm = -107.0, rloarm = -17.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.92, x = { lthigh = 18.3, lleg = 21.8, lfoot = -23.8, rthigh = -39.8, rleg = 56.0, rfoot = -32.2, luparm = -98.0, lloarm = -18.0, ruparm = -112.0, rloarm = -13.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.77, x = { lthigh = 34.2, lleg = 5.5, lfoot = -23.4, rthigh = -24.1, rleg = 53.7, rfoot = -29.6, luparm = -96.0, lloarm = -18.0, ruparm = -109.0, rloarm = -15.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
				{ drop = -0.72, x = { lthigh = -27.9, lleg = 68.8, lfoot = -40.9, rthigh = -4.4, rleg = 41.6, rfoot = -37.2, luparm = -96.0, lloarm = -17.0, ruparm = -107.0, rloarm = -17.0, torso = 30.0, head = -18.0, skirt = 9.0 }, y = {} },
			},
		},
	},
}
