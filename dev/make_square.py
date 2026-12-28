#!/usr/bin/env python3
"""Writes dead_ground/data/scenes/square_try.json, the test square with people and cars. Change it here, not in the .json.

    python3 dev/make_square.py
"""
import os
import json,math
P=round(math.pi,3);H=round(math.pi/2,3)
B=[("bakery","Bread",[9,-48,18,12]),("chemist","Chemist",[29,-48,16,12]),("no_1","No. 1",[48,-34,14,34]),
("no_3","No. 3",[-33,-28,26,12]),("no_5","No. 5",[-33,-12,26,14]),("no_7","No. 7",[-34,20,26,16]),("no_9","No. 9",[10,20,30,16]),
("no_2","No. 2",[-36,-60,28,16]),("no_11","No. 11",[-34,46,26,16]),("no_13","No. 13",[10,46,30,16]),("no_15","No. 15",[-64,-30,16,30]),("no_17","No. 17",[-64,20,20,16]),("no_19","No. 19",[46,20,18,16])]
walls=[]
for i,n,(x,z,w,d) in B:
    c=[[x,z],[x+w,z],[x+w,z+d],[x,z+d]]
    walls+=[{"from":c[k],"to":c[(k+1)%4],"height":6.5,"kind":"house","hides":True,"stops":True} for k in range(4)]
def home(i,at,f,**k): return dict(id=i,at=at,facing=f,**k)
homes=[home("bakery",[23,-35.2],H,room=5,shop=True),home("chemist",[37,-35.2],H,room=5,shop=True),
home("no_1a",[47.2,-26],P,room=5),home("no_1b",[47.2,-8],P,room=4),home("no_3a",[-6.2,-22],0,room=4),home("no_3b",[-20,-28.8],-H,room=5),
home("no_5a",[-6.2,-6],0,room=4),home("no_5b",[-20,2.8],H,room=5),home("no_7a",[-7.2,28],0,room=5),home("no_7b",[-21,19.2],-H,room=4),
home("no_9a",[9.2,28],P,room=5),home("no_9b",[25,19.2],-H,room=4)]
benches=[([18,-24],0),([33,-24],0),([18,-4.5],0),([33,-4.5],0),([40,-14],H)]
props=[dict(id="fountain",kind="fountain",at=[25.5,-14],size=[6,6],height=0.8,turn=0,blocks="walk"),
dict(id="kiosk",kind="kiosk",at=[12,-1.5],size=[3,2.4],height=2.6,turn=0,blocks="both"),
dict(id="shelter",kind="bus_shelter",at=[-6.05,-17.4],size=[0.8,2.4],height=2.4,turn=0,blocks="walk")]
for n,(a,t) in enumerate(benches): props.append(dict(id=f"bench_{n+1}",kind="bench",at=a,size=[1.8,0.5],height=0.5,turn=t,blocks="none"))
for n,a in enumerate([[10,-30],[44,-31],[44,-1],[10,-8],[17,-19],[34,-9.5]]): props.append(dict(id=f"tree_{n+1}",kind="tree",at=a,size=[0.5,0.5],height=7,turn=0,blocks="walk"))
S=dict(id="square_try",name="The square, a try",size=[-70,-70,70,70],light=dict(hour=11.0,dark=0.0),start=[[12,-20,0],[12,-22,0],[14,-20,0],[14,-22,0]],
ground=[dict(kind="grass",rect=[-70,-70,140,140]),dict(kind="pavement",rect=[-6.5,-70,13,140]),dict(kind="pavement",rect=[-70,3.5,140,13]),
dict(kind="pavement",rect=[-46.5,-41.5,46.5,13]),dict(kind="pavement",rect=[-46.5,-41.5,13,48]),dict(kind="pavement",rect=[6.5,-36,41.5,39.5]),
dict(kind="road",rect=[-3.5,-70,7,140]),dict(kind="road",rect=[-70,6.5,140,7]),dict(kind="road",rect=[-43.5,-38.5,40,7]),dict(kind="road",rect=[-43.5,-38.5,7,45]),
dict(kind="yard",rect=[3.5,-31,2.4,29]),dict(kind="yard",rect=[16,13.5,30,2.4])],
walls=walls,windows=[],buildings=[dict(id=i,name=n,rect=r,enter=False,height=6.5,rooms=[]) for i,n,r in B],doors=[],props=props,spots=[],
infected=[dict(id="first",kind="stander",at=[6,-66],facing=H,lying=False,players=1)],
roads=dict(points=dict(north=[0,-70],top=[0,-35],cross=[0,10],south=[0,70],west=[-70,10],left=[-40,10],east=[70,10],corner=[-40,-35]),
 ways=[dict(zip(("from","to"),w),speed=s) for *w,s in [("north","top",11),("top","cross",11),("cross","south",11),("west","left",10),("left","cross",10),("cross","east",11),("top","corner",8),("corner","left",8)]],
 **{"in":["north","east","west","south"],"out":["north","east","west","south"]},flee="south",gate=dict(point="south",every=[1.8,3.0]),moving=12,follow=14,every=[0.8,2.4],
 stops=[dict(id="square_stop",at=[-1.6,-16])],
 parking=[dict(id=f"west_{n+1}",at=[4.7,z],facing=-H) for n,z in enumerate([-9,-20.5])]+[dict(id=f"south_{n+1}",at=[x,14.7],facing=0) for n,x in enumerate([20,31,42])],
 lines=[dict(id="4",car="bus",**{"in":"north"},out="south",stops=["square_stop"],first=8,every=60,driver="anatoly",riders=5)]),
town=dict(tension=0,keep=30,places=dict(square=[[12,-13],[13.1,-13],[31,-20],[32.1,-20.2],[20,-30],[21.1,-30.2],[37,-7],[37.6,-8],[14,-26],[15,-26.4],[30,-1],[31,-0.6]],
 bench=[[a[0]+(k if t==0 else 0),a[1]+(0 if t==0 else k)] for a,t in benches for k in (-0.45,0.45)],
 corners=[[-5,-3],[5.2,4.6],[-20,5],[22,5],[5,17.5],[30,17.8],[-5,18],[-5,-27],[42,5],[8,-34],[5,42],[-5,44],[-30,5],[-55,5],[50,15.5],[-34.8,-30],[-26,15],[7.6,34]],square_stop=[-5,-15],yard=[42.5,-29],goods=[33.5,-34.6]),
 homes=homes,queues=[dict(id="bread",at=[13,-35.2],along=[-0.35,1],gap=1.0,serve=[7,13])],away=[[5,-69],[-5,-69],[5,69],[-5,69],[69,5],[69,15],[-69,5],[-69,15]]),
people=[dict(count=6,at=[13,-32],day="shopper"),dict(count=9,day="talker"),dict(count=6,day="stroller"),dict(count=3,at=[-5,-15],day="traveller"),
 dict(id="ivan",name="Ivan",keep=True,at=[42.5,-29],day="worker",look=dict(model="man_a",coat="#8d9095",legs="#8d9095",hat="#1f2022")),
 dict(id="semyon",name="Semyon",keep=True,at=[32.5,-24],facing=0,family="oleg",look=dict(model="man_b",coat="#7a5233",hat="#5b4632"),day=[dict(do="sit",at=[32.5,-24],seconds=[60,120])],lines=[["Твой ход.","Your turn."],["Не торопи.","Don't rush me."]]),
 dict(id="oleg",name="Oleg",keep=True,at=[33.5,-24],facing=P,family="semyon",look=dict(model="man_b",coat="#6d4a48",hat="#4a4a44"),day=[dict(do="sit",at=[33.5,-24],seconds=[60,120])],lines=[["Ты сдавал?","Did you deal these?"]]),
 dict(id="wife",at=[31,-20],day="talker",family="husband",home="no_1a"),dict(id="husband",at=[32.1,-20.2],day="talker",family="wife",home="no_1a")],
cars=[dict(id="beige_car",kind="small_car",at=[4.7,-20.5],facing=-H,look=dict(paint="#c8b88f"),players=True),
 dict(id="post_van",kind="post_van",at=[40,-31.5],facing=0,owner="ivan",players=True),
 dict(id="old_estate",kind="estate",at=[31,14.7],facing=0,state="damaged",players=True,alarm=True),
 dict(id="wreck",kind="small_car",at=[-46,-20],facing=1.2,state="burnt")],
places=dict(square=dict(rect=[6.5,-36,41.5,39.5],name="The square"),crossing=dict(rect=[-7,3,14,14],name="The crossing")),tide=dict(budget=0),course=[])
def dump(o,ind=0):
    pad=" "*(ind+1)
    if isinstance(o,dict) and ind<2:
        return "{\n"+",\n".join(pad+json.dumps(k)+": "+dump(v,ind+1) for k,v in o.items())+"\n"+" "*ind+"}"
    if isinstance(o,list) and o and isinstance(o[0],dict): return "[\n"+",\n".join(pad+json.dumps(v,ensure_ascii=False) for v in o)+"\n"+" "*ind+"]"
    return json.dumps(o,ensure_ascii=False)
s=dump(S); json.loads(s); open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","dead_ground","data","scenes","square_try.json"),"w",encoding="utf-8").write(s+"\n")
