"""Build the nineteen display-piece silhouettes used by the restaurant gallery (Blender)."""
from pathlib import Path
from math import pi, sin, cos
import bpy
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
output = root / "assets/tavern/trophies"
output.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

import sys
sys.path.insert(0,str(root/"tools"))
from prop_workshop import block, gold, dark, enamel, lathe, orb, rod, ring, pieces, export_prop

families="clock cup gem spoon crown bell hourglass boot feather fan book pen tray cart pot shelf coin lantern ribbon".split()
for name in families:
    pieces.clear()
    lathe([(.01,0),(.25,0),(.26,.033),(.21,.06),(.18,.069)],dark)
    ring((0,0,.047),.22,.012,gold)
    if name=="cup":
        lathe([(.14,.07),(.09,.11),(.045,.19),(.058,.26),(.15,.30),(.23,.45),(.225,.51),(.202,.51),(.17,.43),(.04,.33)],gold)
        for x in [-.215,.215]:ring((x,0,.41),.083,.021,gold,True)
    elif name=="gem":
        lathe([(.02,.08),(.23,.32),(.20,.40),(.12,.50),(.01,.50)],enamel,7)
    elif name=="crown":
        lathe([(.19,.09),(.23,.13),(.245,.27),(.224,.27),(.20,.13)],gold)
        for i in range(7):
            a=i*2*pi/7;x=.227*cos(a);y=.227*sin(a)
            rod((x*.92,y*.92,.17),(x*1.08,y*1.08,.39),.026,gold);orb((x*1.08,y*1.08,.39),(.032,)*3,enamel)
    elif name=="bell":
        lathe([(.22,.12),(.23,.15),(.18,.19),(.14,.33),(.07,.39),(.018,.40)],gold)
        ring((0,0,.43),.057,.015,dark,True)
    elif name=="hourglass":
        for z in [.09,.48]:lathe([(.01,z),(.18,z),(.18,z+.025),(.01,z+.025)],gold)
        lathe([(.125,.12),(.11,.20),(.022,.29),(.12,.40),(.13,.47)],enamel)
        for x in [-.14,.14]:rod((x,0,.11),(x,0,.48),.014,gold)
    elif name in ["clock","coin"]:
        disk=orb((0,0,.31),(.235,.063,.24),enamel if name=="clock" else gold)
        ring((0,-.049,.31),.214,.017,gold,True)
        if name=="clock":
            for i in range(12):
                a=i*pi/6;orb((.171*sin(a),-.063,.31+.174*cos(a)),(.01,.009,.014),gold)
            for end in [(.10,-.081,.34),(-.055,-.081,.43)]:rod((0,-.081,.31),end,.009,dark)
        else:orb((0,-.064,.31),(.082,.02,.101),enamel)
    elif name in ["spoon","pen","feather"]:
        rod((-.13,0,.07),(.13,0,.46),.018,gold)
        if name=="spoon": orb((.14,0,.47),(.092,.044,.125),gold)
        if name=="pen":orb((-.035,0,.21),(.043,.043,.135),enamel).rotation_euler.y=.55
        if name=="feather":
            for i in range(6):
                for sign in [-1,1]:
                    x=-.06+i*.031;z=.20+i*.056
                    orb((x+sign*.043,0,z),(.045,.017,.087),enamel).rotation_euler.y=.46+sign*.47
    elif name=="boot":
        orb((0,-.073,.15),(.13,.23,.088),dark)
        block((0,.057,.28),(.21,.20,.29),enamel)
        block((0,.057,.43),(.23,.22,.054),gold)
    elif name=="fan":
        for i in range(-4,5):
            a=i*.24
            end=(sin(a)*.38,0,.1+cos(a)*.38)
            rod((0,0,.09),end,.013,gold)
            orb((end[0]*.72,0,.09+(end[2]-.09)*.72),(.054,.022,.14),enamel).rotation_euler.y=a
    elif name=="book":
        for sign in [-1,1]:
            block((sign*.103,0,.25),(.213,.09,.36),enamel).rotation_euler.z=sign*.19
            block((sign*.103,-.056,.25),(.19,.019,.327),gold).rotation_euler.z=sign*.19
    elif name=="tray":
        lathe([(.01,.09),(.25,.09),(.28,.12),(.23,.135),(.015,.135)],gold)
        lathe([(.22,.14),(.23,.16),(.205,.23),(.14,.29),(.01,.32)],enamel)
        orb((0,0,.345),(.035,.035,.035),gold)
    elif name=="cart":
        block((0,0,.24),(.39,.29,.16),enamel)
        for x in [-.15,.15]:
            for y in [-.15,.15]:ring((x,y,.14),.074,.019,gold,True)
        rod((.15,0,.23),(.28,0,.39),.019,gold)
    elif name=="pot":
        lathe([(.11,.08),(.22,.15),(.22,.31),(.18,.36),(.17,.35),(.17,.31)],enamel)
        ring((0,0,.35),.18,.015,gold)
        for x in [-.22,.22]:ring((x,0,.27),.055,.015,gold,True)
    elif name=="shelf":
        for x in [-.18,.18]:block((x,0,.28),(.035,.20,.40),dark)
        for z in [.13,.28,.46]:block((0,0,z),(.40,.20,.032),gold)
        for x in [-.12,0,.10]:orb((x,0,.34),(.035,.043,.05),enamel)
    elif name=="lantern":
        lathe([(.14,.09),(.19,.13),(.15,.17),(.14,.37),(.17,.405),(.06,.45)],enamel,6)
        ring((0,0,.48),.058,.012,gold,True)
        for i in range(6):
            a=i*pi/3;rod((.148*cos(a),.148*sin(a),.14),(.148*cos(a),.148*sin(a),.40),.012,gold)
    else:
        for sign in [-1,1]:block((sign*.072,0,.22),(.088,.025,.28),enamel).rotation_euler.y=sign*.31
        orb((0,0,.385),(.15,.04,.15),gold)
        ring((0,-.041,.385),.115,.013,enamel,True)
    # Inset medallion, two turned rings and a chased plinth distinguish
    # these gallery pieces at eye level and catch the moving sun.
    ring((0,0,.067),.175,.009,gold)
    orb((0,-.185,.056),(.039,.012,.027),enamel)
    for x in [-.12,.12]: orb((x,-.151,.06),(.010,.009,.010),gold)
    export_prop(output,name)
