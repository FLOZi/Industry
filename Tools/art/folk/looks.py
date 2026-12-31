"""Which pieces go together, for the pictures. The game has its own: LuaRules/Configs/folk_looks.lua."""
SIDES = lambda *names: [d + n for d in 'lr' for n in names]
def man(hair=1, beard=False, hat=None, top='waistcoat1', legs='trousers1'):
    p = ['head_man', ('sides_%d' if (hat or '').startswith('flat') else 'hair_%d') % hair, 'torso_' + top, 'pelvis_' + legs] + SIDES('uparm_' + top, 'loarm_' + top, 'thigh_' + legs, 'leg_' + legs, 'foot_boot')
    return p + (['beard_%d' % hair] if beard else []) + (['hat_' + hat] if hat else [])
def woman(hair=1, hat=None, top='bodice1', skirt=1, apron=None, shawl=None):
    p = ['head_woman', 'hair_%d' % hair, 'torso_' + top, 'skirt_%d' % skirt] + SIDES('uparm_' + top, 'loarm_' + top, 'leg_stocking', 'foot_boot')
    return p + (['hat_' + hat] if hat else []) + (['apron_%d' % apron] if apron else []) + (['shawl_%d' % shawl] if shawl else [])
