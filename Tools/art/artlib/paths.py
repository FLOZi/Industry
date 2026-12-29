"""Where things are. Scripts write to out/, laid out as the game is, and never over the game's own files:
look at the result (preview.py), then copy it over with  cp -r Tools/art/out/* .  from the top of the repo."""
import os
ART_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + '/'
GAME_DIR = os.path.dirname(os.path.dirname(os.path.dirname(ART_DIR))) + '/'
GAME_TEX, GAME_OBJ = GAME_DIR + 'UnitTextures/', GAME_DIR + 'Objects3d/Building/'
ART_OUT = os.environ.get('ART_OUT', ART_DIR + 'out').rstrip('/') + '/'
ART_TEX, ART_OBJ = ART_OUT + 'UnitTextures/', ART_OUT + 'Objects3d/Building/'
ART_SOURCE = ART_DIR + 'source/' # the Rhino files, which are not in the repo
for _d in (ART_TEX, ART_OBJ, ART_OUT + 'UnitPics/', ART_OUT + 'LuaRules/Configs/'): os.makedirs(_d, exist_ok=True)
