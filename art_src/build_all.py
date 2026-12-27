"""Rebuilds every GLB in ../models with Blender (pip install bpy==5.0 on Python 3.11):  python build_all.py
Optional: the game does not need this folder to run."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
os.environ.setdefault("DT_OUT", os.path.join(here, "..", "models"))
from lib import reset, clear_scene, export_glb
import props_nature, props_nature2, props_race, props_scenic, cockpits, props_track, trucks, internals, garage_env, hook
reset(); props_nature.build_nature()
props_nature2.build_nature2()      # replaces rocks and conifers, adds broadleaf trees and plants
props_race.build_race()
props_scenic.build_scenic()
cockpits.build_all()
props_track.build_track()
trucks.build_all()
internals.build_all()
garage_env.build_garage()
clear_scene(); export_glb([hook.build_hook()], "hook")
unused = os.path.join(os.environ["DT_OUT"], "bushes.glb")   # superseded by the plants_* sets
if os.path.exists(unused):
    os.remove(unused)
