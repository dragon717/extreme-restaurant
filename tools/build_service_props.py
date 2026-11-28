"""Build the restaurant's service stations, eight decorations and doorway display."""
from pathlib import Path
from math import pi,sin,cos
import sys,bpy
root=Path(__file__).resolve().parents[1]
out=root/'assets/tavern/service'
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sys.path.insert(0,str(root/'tools'))
from prop_workshop import *
wood=material('Inn oak',(.53,.31,.14),.04,.62)
stone=material('Dressed stone',(.55,.59,.55),.06,.76)
paper=material('Parchment',(.86,.74,.51),.02,.67)
leaf=material('Herb foliage',(.18,.41,.18),.05,.66)
amber=material('Lantern amber',(.96,.48,.12),.28,.23)
amber.node_tree.nodes.get('Principled BSDF').inputs['Emission Color'].default_value=(.9,.35,.06,1)
amber.node_tree.nodes.get('Principled BSDF').inputs['Emission Strength'].default_value=.65

def pot(x,y,z,r,mat=enamel):
    shape=lathe([(.52*r,0),(.8*r,.12*r),(r,.85*r),(.9*r,1.15*r),(.72*r,1.18*r),(.67*r,.98*r)],mat,20)
    shape.location=(x,y,z)
    ring((x,y,z+1.16*r),.81*r,.055*r,gold)

def shelf(w=.86,d=.66,h=.68):
    block((0,0,h), (w,d,.09),wood)
    block((0,0,.14),(w*.95,d*.9,.075),wood)
    for x in [-1,1]:
        for y in [-1,1]:
            block((x*(w/2-.055),y*(d/2-.06),h*.5),(.07,.075,h),dark)
            block((x*(w/2-.055),y*(d/2-.06),.13),(.084,.09,.055),gold)
    block((0,-d*.48,h-.095),(w,.05,.12),enamel)
    block((0,-d*.52,h-.115),(w,.012,.018),gold)

def sprig(x,y,z,h):
    rod((x,y,z),(x+.01,y,z+h),.011,leaf)
    for i in range(5):
        sign=(-1)**i
        obj=orb((x+sign*.039,y,z+h*(i+1)/6),(.035,.024,.068),leaf)
        obj.rotation_euler.y=sign*.68

def lamp(x,y,z):
    pot(x,y,z,.085,dark)
    orb((x,y,z+.17),(.083,.082,.11),amber)
    for side in [-1,1]:rod((x+side*.076,y,z+.08),(x+side*.076,y,z+.25),.009,gold)
    obj=lathe([(.105,0),(.11,.02),(.045,.072),(.015,.09)],gold,16);obj.location=(x,y,z+.25)
    ring((x,y,z+.36),.033,.009,dark,True)

def awning(h):
    for x in [-.40,.40]:rod((x,.23,.42),(x,.23,h),.032,dark)
    for i in range(5):
        x=-.42+.17*i
        strip=block((x,-.02,h),(.178,.71,.044),enamel if i%2==0 else wood)
        strip.rotation_euler.x=.23
        block((x,-.36,h-.10),(.17,.026,.10),gold if i%2==0 else enamel)

for key in ['order','pass','cashier','slot','decor_shop','breeze_fan','meal_bell','lotus_pond','wish_screen','gold_lantern','peach_pavilion','herb_rack','ceramic_station','menu_case','menu_sign','brush']:
    if key in ['order','pass','cashier','slot','decor_shop','menu_case']:
        shelf()
        if key=='order':
            block((0,0,.75),(.55,.39,.042),paper).rotation_euler.z=.12
            for i in range(3):block((-.25+i*.17,.21,.91),(.14,.035,.28),paper)
            rod((-.36,.21,1.09),(.36,.21,1.09),.023,gold)
            rod((.24,-.08,.75),(.38,.12,1.0),.014,dark)
        if key=='cashier':
            block((.08,.035,.81),(.50,.37,.20),dark)
            block((.08,-.154,.81),(.44,.025,.15),gold)
            orb((.08,-.18,.81),(.045,.025,.023),dark)
            block((.05,.045,.944),(.39,.28,.055),paper).rotation_euler.z=-.11
            for i in range(4):rod((-.29,-.13,.73+i*.018),(-.29,-.13,.75+i*.018),.058,gold)
        if key=='pass':
            for x in [-.26,.0,.26]:
                for z in [.746,.767,.787]:orb((x,-.03,z),(.115,.12,.019),paper)
            for x in [-.38,.38]:rod((x,.21,.72),(x,.21,1.15),.023,gold)
            block((0,.16,1.16),(.87,.29,.065),dark)
            for x in [-.24,.24]:orb((x,.15,1.11),(.078,.064,.035),amber)
        if key in ['slot','decor_shop']:
            awning(1.35)
            if key=='slot':
                for i in range(5):pot(-.27+.14*i,-.11,.72,.064,wood if i%2 else enamel)
                block((0,.12,.77),(.57,.23,.085),paper)
            else:lamp(-.20,-.04,.73);pot(.21,-.10,.73,.11);sprig(.21,-.10,.83,.17)
        if key=='menu_case':
            for x in [-.39,.39]:
                for y in [-.25,.25]:rod((x,y,.73),(x,y,1.13),.017,gold)
            block((0,0,1.15),(.88,.64,.038),wood)
            for x in [-.24,0,.24]:orb((x,-.05,.753),(.113,.12,.024),paper)
    elif key=='breeze_fan':
        block((0,0,.07),(.44,.38,.11),wood);rod((0,0,.10),(0,0,.62),.046,gold)
        ring((0,0,.67),.30,.025,dark,True)
        for i in range(7):
            a=2*pi*i/7
            orb((.145*sin(a),-.022,.67+.145*cos(a)),(.066,.020,.14),enamel).rotation_euler.y=a+.36
        orb((0,-.06,.67),(.068,.036,.068),gold)
    elif key in ['meal_bell','gold_lantern']:
        block((0,0,.06),(.48,.42,.10),stone)
        rod((-.14,.06,.1),(-.14,.06,.8),.042,dark);rod((-.17,.06,.8),(.16,.06,.8),.03,gold)
        if key=='gold_lantern':lamp(.07,.05,.38)
        else:
            bell=lathe([(.17,0),(.156,.04),(.12,.15),(.06,.21),(.015,.23)],gold);bell.location=(.05,.06,.52)
            orb((.05,.06,.52),(.033,.032,.04),dark)
    elif key=='lotus_pond':
        lathe([(.34,.015),(.47,.08),(.45,.23),(.38,.24),(.35,.19)],stone)
        orb((0,0,.18),(.37,.37,.031),enamel)
        for i in range(5):
            a=i*2*pi/5;orb((.20*cos(a),.20*sin(a),.218),(.09,.07,.012),leaf)
        for i in range(7):
            a=i*2*pi/7;orb((.045*cos(a),.045*sin(a),.248),(.039,.028,.047),paper)
    elif key=='wish_screen':
        for i in range(3):
            x=(i-1)*.26;y=.05*abs(i-1)
            block((x,y,.42),(.25,.05,.67),enamel)
            for edge in [-.12,.12]:rod((x+edge,y,.04),(x+edge,y,.86),.019,gold)
            rod((x-.10,y-.035,.22),(x+.11,y-.035,.61),.012,gold)
            block((x,y,.06),(.18,.25,.055),wood)
    elif key=='peach_pavilion':
        for x in [-.36,.36]:
            for y in [-.30,.30]:rod((x,y,.02),(x,y,.97),.046,wood)
        for i in range(5):block((-.39+.19*i,0,.97),(.065,.80,.07),wood)
        for i in range(13):
            x=.36*cos(i*2.4);y=.31*sin(i*2.4);orb((x,y,.88+.07*sin(i)),(.12,.10,.07),leaf);orb((x,y,.94),(.043,.041,.05),paper)
    elif key in ['herb_rack','ceramic_station']:
        shelf(.81,.49,.6)
        for i in range(4):
            x=-.27+i*.18;pot(x,0,.65,.078,enamel if i%2 else paper)
            if key=='herb_rack':sprig(x,0,.73,.22+i*.03)
            else:orb((x,0,.76),(.055,.055,.024),gold)
    elif key=='menu_sign':
        for x in [-.26,.26]:
            rod((x,-.15,.01),(x,.02,1.03),.035,wood);rod((x,.26,.01),(x,.03,.85),.028,wood)
        block((0,0,.61),(.59,.055,.78),gold)
        block((0,-.036,.61),(.543,.022,.726),enamel)
    else:
        for i in range(26):
            a=i*2.40;r=.40*((i%7)/7)**.5;x=r*cos(a);y=r*sin(a);h=.35+.22*(.5+.5*sin(i*5))
            obj=orb((x,y,h*.52),(.048,.024,h*.53),leaf);obj.rotation_euler.y=.22*cos(a);obj.rotation_euler.x=.29*sin(a)
    export_prop(out,key)
