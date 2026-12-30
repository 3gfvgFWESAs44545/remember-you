#!/usr/bin/env python3
"""Draws the festive cards and writes lib/app/festive_drawings.dart.

Every occasion has a painted icon (on a 52 by 52 tile) and a decoration (on a
card 358 wide, behind the words). Pictures, such as a wrapped present, stand by
themselves. They're drawn here as small SVG snippets, then flattened into plain
paths that lib/app/festive_art.dart can paint. After changing a drawing, run

    pip install svgelements
    python3 tool/festive_drawings.py
    dart format lib/app/festive_drawings.dart
    flutter test tool/notification_icons_test.dart

A group's class says how it moves: tw (twinkles), bob, sway, drop, fall, rise,
flick or ear. d1 to d3 start it a little later than its neighbours. top keeps
a piece on the card's top edge when the rest moves down to clear a long title.
"""
import math
import pathlib
import random
import re
import xml.etree.ElementTree as ET

from svgelements import Matrix, Path

_n = [0]


def uid(p='g'):
    _n[0] += 1
    return f'{p}{_n[0]}'


f=lambda v:f'{v:.1f}'.rstrip('0').rstrip('.')
def bez(p0,p1,p2,t): return tuple((1-t)**2*a+2*(1-t)*t*b+t*t*c for a,b,c in zip(p0,p1,p2))
def heart(cx,cy,s,fill,rot=0,op=1,cls=''):
    k=s/24
    g=f'<g transform="translate({f(cx)} {f(cy)}) rotate({rot}) scale({k:.3f})"><path d="M0 9.5C-7.5 4.2-10.5.5-10.5-3.6A5.4 5.4 0 0 1 0-5.4 5.4 5.4 0 0 1 10.5-3.6C10.5.5 7.5 4.2 0 9.5z" fill="{fill}" opacity="{op}"></path></g>'
    return f'<g class="{cls}">{g}</g>' if cls else g
def star(cx,cy,r,fill,cls='',op=1,n=5,inner=.45):
    pts=' '.join(f'{f(cx+(r if i%2==0 else r*inner)*math.sin(math.pi*i/n))},{f(cy-(r if i%2==0 else r*inner)*math.cos(math.pi*i/n))}' for i in range(2*n))
    return f'<polygon points="{pts}" fill="{fill}" stroke="{fill}" stroke-width="{f(r*.16)}" stroke-linejoin="round" opacity="{op}"{f" class={chr(34)}{cls}{chr(34)}" if cls else ""}></polygon>'
def spark(cx,cy,r,fill,cls='tw'):
    return f'<path class="{cls}" d="M{f(cx)} {f(cy-r)}Q{f(cx+r*.14)} {f(cy-r*.14)} {f(cx+r)} {f(cy)}Q{f(cx+r*.14)} {f(cy+r*.14)} {f(cx)} {f(cy+r)}Q{f(cx-r*.14)} {f(cy+r*.14)} {f(cx-r)} {f(cy)}Q{f(cx-r*.14)} {f(cy-r*.14)} {f(cx)} {f(cy-r)}z" fill="{fill}"></path>'
def burst(cx,cy,r,n,cols,cls='tw',w=1.8):
    o=f'<g class="{cls}" stroke-linecap="round" stroke-width="{w}">'
    for i in range(n):
        a=2*math.pi*i/n+.2; c=cols[i%len(cols)]; q=r if i%2==0 else r*.78
        o+=f'<line x1="{f(cx+math.cos(a)*r*.32)}" y1="{f(cy+math.sin(a)*r*.32)}" x2="{f(cx+math.cos(a)*q*.8)}" y2="{f(cy+math.sin(a)*q*.8)}" stroke="{c}"></line><circle cx="{f(cx+math.cos(a)*q)}" cy="{f(cy+math.sin(a)*q)}" r="{f(w*.75)}" fill="{c}"></circle>'
    return o+'</g>'
def flower(cx,cy,r,pet,mid,n=6,rot=0,cls=''):
    o=''.join(f'<ellipse cx="0" cy="{f(-r*.58)}" rx="{f(r*.32)}" ry="{f(r*.44)}" fill="{pet}" transform="rotate({f(rot+360*i/n)})"></ellipse>' for i in range(n))
    return f'<g transform="translate({f(cx)} {f(cy)})"><g class="{cls}">{o}<circle r="{f(r*.27)}" fill="{mid}"></circle></g></g>'
def leaf(cx,cy,s,rot,fill,vein,cls=''):
    g=f'<g transform="translate({cx} {cy}) rotate({rot}) scale({s/20:.2f})"><path d="M0 10C-8 5-8-4 0-11 8-4 8 5 0 10z" fill="{fill}"></path><path d="M0 13V-6M0 4l-3.6-3.4M0 4l3.6-3.4M0-1l-2.8-2.8M0-1l2.8-2.8" stroke="{vein}" stroke-width="1.1" stroke-linecap="round" fill="none"></path></g>'
    return f'<g class="{cls}">{g}</g>'
def shamrock(cx,cy,s,fill,stem,rot=0):
    o=''.join(f'<g transform="rotate({a}) translate(0 -6.2) scale(.62)"><path d="M0 9.5C-7.5 4.2-10.5.5-10.5-3.6A5.4 5.4 0 0 1 0-5.4 5.4 5.4 0 0 1 10.5-3.6C10.5.5 7.5 4.2 0 9.5z" fill="{fill}"></path></g>' for a in(0,-112,112))
    return f'<g transform="translate({cx} {cy}) rotate({rot}) scale({s/26:.2f})"><path d="M0 0C.4 5 1.8 9 4.6 12.5" stroke="{stem}" stroke-width="2.4" stroke-linecap="round" fill="none"></path>{o}</g>'
def bat(cx,cy,s,fill,cls='bob'):
    return f'<g transform="translate({cx} {cy}) scale({s/24:.2f})"><g class="{cls}"><path d="M0-3l1.6-2 .8 2.6C5-5 9-6 12-4.6 9.6-3 9 0 9.4 2 7 .6 5 1 3.8 3.4 2.6 2 1.2 2.4 0 5-1.2 2.4-2.6 2-3.8 3.4-5 1-7 .6-9.4 2-9 0-9.6-3-12-4.6-9-6-5-5-2.4-2.4L-1.6-5z" fill="{fill}"></path></g></g>'
def balloon(cx,cy,r,fill,to,cls='bob'):
    return f'<g class="{cls}"><path d="M{cx} {f(cy+r*1.25)}Q{f(cx+(to[0]-cx)*.1-3)} {f((cy+to[1])/2+4)} {to[0]} {to[1]}" stroke="#a9afbf" stroke-opacity=".55" stroke-width="1" fill="none"></path><path d="M{f(cx-2.4)} {f(cy+r*1.36)}L{cx} {f(cy+r*1.12)}L{f(cx+2.4)} {f(cy+r*1.36)}z" fill="{fill}"></path><ellipse cx="{cx}" cy="{cy}" rx="{r}" ry="{f(r*1.18)}" fill="{fill}"></ellipse><path d="M{f(cx-r*.5)} {f(cy-r*.2)}Q{f(cx-r*.48)} {f(cy-r*.68)} {f(cx-r*.1)} {f(cy-r*.78)}" stroke="#fff" stroke-opacity=".6" stroke-width="1.8" stroke-linecap="round" fill="none"></path></g>'
def scatter(seed,n,x0,x1,y0,y1,cols):
    r=random.Random(seed); o=''
    for i in range(n):
        x=x0+(x1-x0)*(i+r.random())/n; y=r.uniform(y0,y1); c=cols[i%len(cols)]; a=r.randrange(0,180)
        if i%3==0: o+=f'<circle cx="{f(x)}" cy="{f(y)}" r="1.7" fill="{c}"></circle>'
        else: o+=f'<rect x="{f(x-2.6)}" y="{f(y-1.2)}" width="5.2" height="2.4" rx=".8" fill="{c}" transform="rotate({a} {f(x)} {f(y)})"></rect>'
    return o
def confetti(*args): return f'<g class="top">{scatter(*args)}</g>'
PARTY=['#ff8db6','#ffcf5a','#6fd3c0','#9db0ff','#ff9e87']

# ---------- decorations: 358 x 125, drawn behind the words ----------
# Small swags along the top, then a deep one in the corner. The first two only
# show on cards wider than a phone's.
SW=[((-254,2),(-190,12),(-130,1)),((-130,1),(-70,11),(-6,1)),((-6,1),(50,11),(112,2)),((112,2),(176,12),(236,1)),((236,1),(300,42),(364,3))]
def lights(dk):
    o='<path d="'+''.join(f'M{a[0]} {a[1]}Q{b[0]} {b[1]} {c[0]} {c[1]}' for a,b,c in SW)+f'" fill="none" stroke="{"#4b6a5c" if dk else "#3f6b57"}" stroke-width="1.6"></path>'
    cols=['#ff6b5e','#ffcf5a','#4fc98a','#5fb2ff','#ff8db6']; k=0
    for si,(a,b,c) in enumerate(SW):
        ts=(.16,.38,.6,.82) if si<4 else (.12,.3,.48,.66,.84)
        s=.78 if si<4 else 1.12
        for t in ts:
            x,y=bez(a,b,c,t); co=cols[k%5]
            o+=f'<g class="tw d{k%4}"><circle cx="{f(x)}" cy="{f(y+7*s)}" r="{f(10*s)}" fill="{co}" opacity="{.16 if dk else .2}"></circle><path d="M{f(x)} {f(y+2.4*s)}c{f(3.6*s)} {f(2*s)} {f(4*s)} {f(9*s)} 0 {f(10.5*s)}c{f(-4*s)} {f(-1.5*s)} {f(-3.6*s)} {f(-8.5*s)} 0 {f(-10.5*s)}z" fill="{co}"></path></g><rect x="{f(x-1.7*s)}" y="{f(y)}" width="{f(3.4*s)}" height="{f(3.2*s)}" rx="1" fill="{"#7f978b" if dk else "#3f6b57"}"></rect>'
            k+=1
    return o
def d_boxing(dk):
    r1,r2=('#e4574f','#b93c3a')
    return f'<rect x="-300" y="0" width="660" height="6" fill="{r1}"></rect><rect x="-300" y="2.4" width="660" height="1.2" fill="#ffcf5a"></rect><g class="sway" style="transform-origin:290px 4px"><path d="M288 8L272 44l8-3 4 7L292 10z" fill="{r2}"></path><path d="M292 8l15 35-8-2.6-4 7L288 10z" fill="{r2}"></path><path d="M290 8C276-8 256-4 258 9s20 12 32-1z" fill="{r1}"></path><path d="M290 8c14-16 34-12 32 1s-20 12-32-1z" fill="{r1}"></path><path d="M286 7.5c-8-6-20-6-20 1M294 7.5c8-6 20-6 20 1" stroke="{r2}" stroke-width="1.6" fill="none" stroke-linecap="round"></path><rect x="284" y="1" width="12" height="13" rx="4" fill="#ffcf5a"></rect></g>'
def d_newyear(dk):
    g=['#ffd772','#ffb648'] if dk else ['#d99a17','#eebb3d']; v=['#b9b0ff','#ff9ec4'] if dk else ['#7a6be0','#e0669a']
    s=lambda x,c,d:f'<path class="{d}" d="M{x} -2c5 4-5 8 0 12s-5 8 0 12" stroke="{c}" stroke-width="2.2" stroke-linecap="round" fill="none"></path>'
    return burst(288,28,24,14,g,'tw')+burst(342,14,13,10,v,'tw d2',1.5)+burst(312,66,9,8,v,'tw d1',1.3)+s(246,v[0],'')+spark(272,64,4,g[0],'tw d3')+spark(340,68,4.5,g[0],'tw d1')+confetti(4,9,90,240,3,12,g+v)
def d_val(dk):
    a,b,c=('#ff6f91','#ffa3b8','#d94a72') if dk else ('#e8517a','#f7a8bd','#c23e6c')
    return heart(286,34,30,a,-10,1,'bob')+heart(312,14,17,b,14,1,'bob d1')+heart(262,14,13,c,-18,1,'bob d2')+heart(346,18,12,a,12,.85,'bob d3')+heart(308,64,11,c,-8,.9,'bob d1')+heart(274,66,8,b,16,.8,'bob d3')+heart(344,68,9,b,-14,.8,'bob d2')+heart(232,8,7,b,10,.6)
def d_paddy(dk):
    g,m,s=('#4fc98a','#3aa971','#2f8f5f') if dk else ('#2f9c5c','#4bb878','#1f7a44')
    c='#ffd75e' if dk else '#e2a52c'
    w=lambda x,y,z,co,r,d,o=1:f'<g class="fall {d}" opacity="{o}">{shamrock(x,y,z,co,s,r)}</g>'
    return w(288,30,34,g,-12,'')+w(320,14,18,m,20,'d1')+w(259,14,14,m,-24,'d2')+w(347,22,14,g,-14,'d3')+w(311,64,17,m,14,'d2')+w(277,68,11,g,-20,'d1',.85)+w(344,66,14,g,24,'d3',.9)+w(228,8,9,m,16,'d1',.7)+spark(306,42,4.6,c,'tw d1')+spark(262,40,3.6,c,'tw d2')+spark(334,8,3,c,'tw')
def d_mum(dk):
    lf='#5da97a' if dk else '#58a374'
    lv=lambda x,y,r,s=1:f'<path transform="translate({x} {y}) rotate({r}) scale({s})" d="M0 0C8-9 20-9 28 0 20 7 8 7 0 0z" fill="{lf}"></path>'
    pt=lambda x,y,r,c,d:f'<g class="bob {d}"><ellipse cx="{x}" cy="{y}" rx="3" ry="5.4" fill="{c}" transform="rotate({r} {x} {y})"></ellipse></g>'
    return lv(300,4,155)+lv(312,14,118,.8)+lv(352,52,78,.9)+lv(340,20,150,.7)+flower(326,4,20,'#ff9ec4' if dk else '#f48bb2','#ffd772',7,10)+flower(354,22,19,'#ffb59f' if dk else '#ff9a80','#fff1c9',7,0)+flower(300,2,12,'#c9b8ff' if dk else '#a995f0','#ffd772',6)+flower(356,56,12,'#ff8db6' if dk else '#e8669a','#ffe9a8',6,20)+pt(272,22,40,'#ff9ec4','')+pt(294,40,-30,'#ffb59f','d1')+pt(258,8,70,'#c9b8ff','d2')+pt(306,66,20,'#ff9ec4','d3')
def bunny(x,y,hill):
    """Peeks over the hill: ears and head behind it, paws in front."""
    f1,f2,cr,pk,e='#e9c8a4','#d9b18a','#fff6ea','#f7a8b8','#3a2a26'
    ear=lambda: f'<path d="M-5 0C-8.500-9-8-24-1-29 6-25 7.500-10 5 0z" fill="{f1}"></path><path d="M-2.600-3C-5-10-4.600-20-.8-24.500 3-20.500 4-10 2.600-3z" fill="{pk}"></path>'
    eye=lambda ex:f'<ellipse cx="{ex}" cy="-1" rx="2.300" ry="2.900" fill="{e}"></ellipse><circle cx="{ex+.8}" cy="-2.200" r=".95" fill="#fff"></circle>'
    paw=lambda px:f'<ellipse cx="{px}" cy="17.500" rx="4.600" ry="3.700" fill="{cr}"></ellipse><path d="M{px-1.400} 18.200v2M{px+1.400} 18.200v2" stroke="{f2}" stroke-width=".9" stroke-linecap="round"></path>'
    return f'<g transform="translate({x} {y})"><g transform="translate(-7 -11) rotate(-10)">{ear()}</g><g transform="translate(7.500 -11) rotate(15)"><g class="ear" style="transform-origin:0px 0px">{ear()}</g></g><path d="M0-15.500C11-15.500 17.500-8 17.500 1.500 17.500 11 10 17 0 17S-17.500 11-17.500 1.500C-17.500-8-11-15.500 0-15.500z" fill="{f1}"></path><path d="M0-15.500c2.600 3 3 7 1.500 11h-3c-1.500-4-1.100-8 1.500-11z" fill="{cr}"></path><ellipse cx="0" cy="8" rx="9.500" ry="7" fill="{cr}"></ellipse>{eye(-7.600)}{eye(7.600)}<ellipse cx="-12" cy="5.500" rx="2.900" ry="1.900" fill="{pk}" opacity=".75"></ellipse><ellipse cx="12" cy="5.500" rx="2.900" ry="1.900" fill="{pk}" opacity=".75"></ellipse><path d="M-2.300 3.600Q0 2.600 2.300 3.600 1.800 6 0 6.600-1.800 6-2.300 3.600z" fill="#ec7f95"></path><path d="M0 6.600v1.800M-3.800 8.400Q-1.900 11 0 8.400 1.900 11 3.800 8.400" stroke="{e}" stroke-width="1.100" stroke-linecap="round" stroke-linejoin="round" fill="none"></path></g>{hill}<g transform="translate({x} {y})">{paw(-10.500)}{paw(10.500)}</g>'
def egg(x,y,s,c1,c2,rot=0):
    i=uid('e')
    return f'<g transform="translate({x} {y}) rotate({rot}) scale({s})"><defs><clipPath id="{i}"><path d="M0-9C5-9 8-2 8 2.4a8 8 0 0 1-16 0C-8-2-5-9 0-9z"></path></clipPath></defs><path d="M0-9C5-9 8-2 8 2.4a8 8 0 0 1-16 0C-8-2-5-9 0-9z" fill="{c1}"></path><g clip-path="url(#{i})"><path d="M-9 0l3-2.6L-3 0l3-2.6L3 0l3-2.6L9 0v3.6L6 1 3 3.6 0 1l-3 2.6L-6 1l-3 2.6z" fill="{c2}"></path></g></g>'
def d_easter(dk):
    h1,h2=('#22382f','#27443a') if dk else ('#dff0df','#cbe6cf')
    tuft=lambda x,y:f'<path d="M{x} {y}q-1-5-4-7M{x} {y}v-8M{x} {y}q1-5 4-7" stroke="#5da97a" stroke-width="1.6" stroke-linecap="round" fill="none"></path>'
    hill=f'<path d="M20 383C60 240 108 177 150 140C200 96 236 76 288 73c30-1 52 4 74 10v300z" fill="{h1}"></path><path d="M190 383C196 230 210 159 230 140c34-32 72-44 132-42v285z" fill="{h2}" opacity=".55"></path>'
    return bunny(287,57,hill)+tuft(316,74)+egg(259,72,.95,'#ffcf5a','#ff8db6',-12)+egg(329,72,.95,'#9db0ff','#fff1c9',10)+egg(346,75,.8,'#ff9e87','#6fd3c0',-6)+spark(258,18,3.4,'#ffcf5a','tw d1')+spark(330,14,3,'#ff9db9' if dk else '#ff8db6','tw d2')
def d_dad(dk):
    return f'<g class="sway" style="transform-origin:288px -4px"><path d="M274-2h10l6 30h-8z" fill="#4f7fd6"></path><path d="M302-2h-10l-6 30h8z" fill="#3565bd"></path><path d="M277-2h3.4l5.8 29h-2.4z" fill="#ffcf5a"></path><path d="M299-2h-3.4l-5.8 29h2.4z" fill="#ffcf5a"></path><circle cx="288" cy="44" r="19" fill="#e2a52c"></circle><circle cx="288" cy="44" r="15.4" fill="#ffd566"></circle>{star(288,44.4,9.4,"#c98512" if dk else "#bd7a0c")}<path d="M277 38q3-6 9-7" stroke="#fff" stroke-opacity=".75" stroke-width="2" stroke-linecap="round" fill="none"></path></g>'+star(254,16,5,'#8fb4ff' if dk else '#4f7fd6','tw d1')+star(318,16,6,'#ffd566' if dk else '#e2a52c','tw d2')+star(346,66,4.4,'#8fb4ff' if dk else '#4f7fd6','tw d3')+star(254,60,3.6,'#ffd566' if dk else '#e2a52c','tw')+star(346,14,3.4,'#8fb4ff' if dk else '#4f7fd6','tw')
def d_hall(dk):
    w='#cfc6ea' if dk else '#6a5a94'; o=f'<g stroke="{w}" stroke-width="1.1" fill="none" opacity="{.42 if dk else .5}">'
    an=[90,112,135,158,180]; P=lambda a,r:(358+r*math.cos(math.radians(a)),r*math.sin(math.radians(a)))
    for a in an: x,y=P(a,86); o+=f'<line x1="358" y1="0" x2="{f(x)}" y2="{f(y)}"></line>'
    for r in(22,40,59,78):
        for a,b in zip(an,an[1:]):
            p,q,m=P(a,r),P(b,r),P((a+b)/2,r*.8); o+=f'<path d="M{f(p[0])} {f(p[1])}Q{f(m[0])} {f(m[1])} {f(q[0])} {f(q[1])}"></path>'
    o+='</g>'; b='#8f78d6' if dk else '#5a4694'; s='#0c0d12' if dk else '#2b2340'; sp='#4a3f73' if dk else s
    o+=f'<g transform="translate(-9 0)"><g class="drop"><line x1="292" y1="-20" x2="292" y2="44" stroke="{w}" stroke-width="1.1" opacity=".8"></line><g stroke="{sp}" stroke-width="1.7" stroke-linecap="round" fill="none"><path d="M286 48q-6-6-8 0M286 51q-8-2-9 4M287 54q-6 1-6 7M298 48q6-6 8 0M298 51q8-2 9 4M297 54q6 1 6 7"></path></g><circle cx="292" cy="51" r="7" fill="{sp}"></circle><circle cx="289.6" cy="50" r="1.9" fill="#fff"></circle><circle cx="294.6" cy="50" r="1.9" fill="#fff"></circle><circle cx="289.9" cy="50.5" r=".9" fill="#14171f"></circle><circle cx="294.3" cy="50.5" r=".9" fill="#14171f"></circle></g></g>'
    return o+bat(250,16,22,b)+bat(254,64,15,b,'bob d2')
def d_bonfire(dk):
    a=['#ff8a4c','#ffcf5a']; b=['#ff6fa3','#ffb3d0'] if dk else ['#d63f7c','#f07fab']; c=['#5fb2ff','#9ee0ff'] if dk else ['#2f7fd6','#5fb2ff']
    emb=''.join(f'<circle class="rise d{i%4}" cx="{x}" cy="{y}" r="{r}" fill="{a[i%2]}"></circle>' for i,(x,y,r) in enumerate([(84,9,1.4),(112,6,1.1),(140,11,1.5),(168,7,1.2),(196,10,1.4),(222,6,1.1)]))
    return f'<path d="M236 76C258 72 272 56 281 38" stroke="{a[1]}" stroke-width="2" stroke-dasharray="1 5" stroke-linecap="round" fill="none"></path><path d="M352 78C350 70 346 66 342 64" stroke="{c[0]}" stroke-width="1.6" stroke-dasharray="1 4" stroke-linecap="round" fill="none"></path>'+burst(286,28,25,16,a,'tw')+burst(286,28,12,8,b,'tw',1.6)+burst(338,16,15,12,c,'tw d2',1.5)+burst(320,68,8,8,b,'tw d1',1.3)+f'<g class="top">{emb}</g>'
def d_thanks(dk):
    v='#7a3413' if dk else '#8a3d16'
    return leaf(284,26,30,-28,'#e2703a',v,'fall')+leaf(316,14,20,34,'#f2b134','#9a6410','fall d1')+leaf(256,14,16,50,'#b5382a','#6b1c12','fall d2')+leaf(348,20,16,-50,'#e2703a',v,'fall d3')+leaf(308,60,19,70,'#b5382a','#6b1c12','fall d2')+leaf(262,58,14,-64,'#f2b134','#9a6410','fall d1')+leaf(346,68,13,20,'#a6793a','#5e401a','fall')+leaf(222,8,10,30,'#e2703a',v)
def d_bday(dk,knot=80):
    return confetti(3,17,84,352,4,13,PARTY)+balloon(264,30,11.5,'#ffcf5a',(288,knot),'bob d1')+balloon(310,28,11.5,'#6fd3c0' if dk else '#3bb39d',(288,knot),'bob d2')+balloon(287,22,14,'#ff6fa3',(288,knot),'bob')
def d_anniv(dk):
    g='#ffd772' if dk else '#d99a17'; gl='#dfe6f5' if dk else '#8c97b0'
    def flute(x,rot): return f'<g transform="translate({x} 46) rotate({rot})"><path d="M-6.4-18h12.8l-1.4 17a5 5 0 0 1-10 0z" fill="{gl}" fill-opacity=".18" stroke="{gl}" stroke-width="1.5" stroke-linejoin="round"></path><path d="M-5.8-10H5.8L5-1A5 5 0 0 1-5-1z" fill="{g}"></path><path d="M0 4v15M-5.5 19.4h11" stroke="{gl}" stroke-width="1.6" stroke-linecap="round"></path></g>'
    bub=''.join(f'<circle class="rise d{i%4}" cx="{x}" cy="{y}" r="{r}" fill="none" stroke="{g}" stroke-width="1.3"></circle>' for i,(x,y,r) in enumerate([(270,20,2.4),(280,10,1.8),(302,14,2.4),(312,22,1.8),(258,34,1.6),(326,12,1.4),(246,12,2)]))
    return flute(277,14)+flute(304,-14)+bub+spark(290.5,13,7,g,'tw')+heart(344,18,12,'#ff8db6' if dk else '#d94a72',12,1,'bob')+heart(262,72,8,'#ff8db6' if dk else '#d94a72',-14,.9,'bob d2')+spark(342,68,4,g,'tw d2')
def d_any(dk):
    cols=['#ff9e87','#ffcf5a','#6fd3c0','#9db0ff','#ff8db6'] if dk else ['#e2705a','#f0b429','#3bb39d','#6d84ea','#e8669a']
    st='#5a6276' if dk else '#8a90a0'; o='<path d="'+''.join(f'M{a[0]} {a[1]}Q{b[0]} {b[1]} {c[0]} {c[1]}' for a,b,c in SW)+f'" fill="none" stroke="{st}" stroke-width="1.4"></path>'; k=0
    for si,(a,b,c) in enumerate(SW):
        s=.62 if si<4 else 1.15; m=6 if si<4 else 6
        for j in range(m):
            t=(j+.5)/m; w=.42/m; p=bez(a,b,c,t-w); q=bez(a,b,c,t+w); mid=((p[0]+q[0])/2,(p[1]+q[1])/2)
            o+=f'<path d="M{f(p[0])} {f(p[1])}L{f(q[0])} {f(q[1])}L{f(mid[0])} {f(mid[1]+(15*s))}z" fill="{cols[k%5]}" stroke="{cols[k%5]}" stroke-width="1" stroke-linejoin="round"></path>'; k+=1
    return o

# ---------- painted icons: 52 x 52 ----------
def ic(k,dk):
    if k=='christmas': return '<rect x="23.5" y="37" width="5" height="6" rx="1" fill="#9a6238"></rect><path d="M26 11l8 10h-4l7 8.5h-4L41 38H11l8-8.5h-4l7-8.5h-4z" fill="#35a06b" stroke="#35a06b" stroke-width="2" stroke-linejoin="round"></path><path d="M17.5 30.5q8 4.5 17-1M20 21.6q6 3 12-.4" stroke="#ffe08a" stroke-width="1.5" fill="none" stroke-linecap="round"></path><circle class="tw" cx="21" cy="35" r="2.1" fill="#ff6b5e"></circle><circle class="tw d1" cx="30.5" cy="35.4" r="2.1" fill="#5fb2ff"></circle><circle class="tw d2" cx="26" cy="27" r="2" fill="#ffcf5a"></circle><circle class="tw d3" cx="25" cy="18.6" r="1.6" fill="#ff8db6"></circle>'+star(26,9.6,4.4,'#ffd34d')
    if k=='boxing-day': return '<rect x="12" y="23" width="28" height="18" rx="2.5" fill="#3d8fc9"></rect><rect x="10" y="17" width="32" height="8" rx="2.5" fill="#58abe3"></rect><rect x="23" y="17" width="6" height="24" fill="#ff6b5e"></rect><path d="M26 17c-3-8-12-8.6-11.4-3.6C15 17 21 17.6 26 17zM26 17c3-8 12-8.6 11.4-3.6C37 17 31 17.6 26 17z" fill="#ff6b5e"></path><circle cx="26" cy="16" r="2.8" fill="#d8453f"></circle>'
    if k=='new-year': return '<circle cx="26" cy="27" r="15" fill="#e8b23c"></circle><circle cx="26" cy="27" r="12" fill="#fff8e6"></circle><g stroke="#b9a46b" stroke-width="1.6" stroke-linecap="round"><path d="M26 17.4v1.4M26 35.2v1.4M16.4 27h1.4M34.2 27h1.4"></path></g><path d="M26 27V19.4M26 27l-2-6.4" stroke="#3b3560" stroke-width="2.3" stroke-linecap="round"></path><circle cx="26" cy="27" r="2" fill="#e4574f"></circle>'+spark(40,12,5,'#ffd772')+spark(12,13,3.6,'#b9b0ff','tw d2')
    if k=='valentines': return '<rect x="10" y="15" width="32" height="23" rx="3.5" fill="#fff6f8"></rect><path d="M11 36.4L22 26M41 36.4L30 26" stroke="#ec8fa9" stroke-width="1.8" stroke-linecap="round"></path><path d="M11 17.4L24 28.6a3 3 0 0 0 4 0L41 17.4A3.4 3.4 0 0 0 38.5 15h-25A3.4 3.4 0 0 0 11 17.4z" fill="#ff9db8"></path>'+heart(26,27.6,17,'#e23d6b')
    if k=='st-patricks': return shamrock(26,27,36,'#3fb573','#2b8a55')+shamrock(26,27,20,'#63d093','#2b8a55')
    if k=='mothers-day': return '<path d="M26 26v17" stroke="#4d9e6b" stroke-width="2.8" stroke-linecap="round"></path><path d="M26 42c-8 0-12-5-12.6-11C20 31 25 35 26 42zM26 42c8 0 12-5 12.6-11C32 31 27 35 26 42z" fill="#5fb882"></path><path d="M16 11.5c3 .6 4.6 2.4 5.6 4.2C22.600 12.800 24 10.600 26 9c2 1.600 3.400 3.800 4.400 6.700 1-1.800 2.600-3.600 5.600-4.200 1 9.500-2.500 17-10 17s-11-7.500-10-17z" fill="#ff7fae"></path><path d="M26 9c3.400 2.800 5 7 5 11 0 4.600-2 8.500-5 8.500s-5-3.900-5-8.500c0-4 1.600-8.200 5-11z" fill="#ffa9c9"></path>'
    if k=='easter':
        i=uid('c'); p='M26 9.500c7 0 12 11.500 12 19a12 12 0 0 1-24 0c0-7.500 5-19 12-19z'
        return f'<defs><clipPath id="{i}"><path d="{p}"></path></clipPath></defs><path d="{p}" fill="#b9a7ff"></path><g clip-path="url(#{i})"><path d="M12 22l3.500-3 3.500 3 3.500-3 3.500 3 3.500-3 3.500 3 3.500-3 3.500 3v5l-3.500-3-3.500 3-3.500-3-3.500 3-3.500-3-3.500 3-3.500-3-3.500 3z" fill="#ffd45e"></path><rect x="12" y="31" width="28" height="5" fill="#ff9db9"></rect><circle cx="19" cy="33.500" r="1.300" fill="#fff"></circle><circle cx="26" cy="33.500" r="1.300" fill="#fff"></circle><circle cx="33" cy="33.500" r="1.300" fill="#fff"></circle></g><path d="M19.500 17q1.200-3 3-4.200" stroke="#fff" stroke-opacity=".7" stroke-width="1.800" stroke-linecap="round" fill="none"></path>'
    if k=='fathers-day':
        i=uid('c'); p='M23.4 16.500L18.500 35 26 43l7.500-8-4.900-18.500z'
        return f'<defs><clipPath id="{i}"><path d="{p}"></path></clipPath></defs><path d="{p}" fill="#4f7fd6" stroke="#4f7fd6" stroke-width="1.600" stroke-linejoin="round"></path><g clip-path="url(#{i})" stroke-width="3"><path d="M14 26l24-9M14 41l24-9" stroke="#ffcf5a"></path><path d="M14 33.500l24-9" stroke="#fff"></path></g><path d="M20.500 9h11l-2.600 8h-5.800z" fill="#3565bd" stroke="#3565bd" stroke-width="1.600" stroke-linejoin="round"></path>'
    if k=='halloween': return '<path d="M26 17c-.5-4 1-7 4.500-7.500" stroke="#5fa05a" stroke-width="3" stroke-linecap="round" fill="none"></path><ellipse cx="17.500" cy="28.500" rx="8" ry="11" fill="#e8742c"></ellipse><ellipse cx="34.500" cy="28.500" rx="8" ry="11" fill="#e8742c"></ellipse><ellipse cx="26" cy="28.500" rx="9.500" ry="12" fill="#ff8f3f"></ellipse><g class="tw" fill="#ffe27a"><path d="M16.500 26l4-4.500 3 5zM35.500 26l-4-4.500-3 5zM26 27l1.700 3h-3.400z"></path><path d="M15.500 31c2.500 1.500 5 2 6.500 2v-1.600h2.500V33.300h3.500V31.500H30V33c1.500 0 4-.5 6.500-2-1.500 5-5.500 7.500-10.500 7.500S17 36 15.500 31z"></path></g>'
    if k=='bonfire-night': return '<g stroke-linecap="round" stroke-width="5"><path d="M14 41l22-6" stroke="#8a5632"></path><path d="M38 41l-22-6" stroke="#a86c40"></path></g><g class="flick" style="transform-origin:26px 37px"><path d="M26 9c1 6 9.500 9.500 9.500 18.500 0 6-4 9.500-9.500 9.500s-9.500-3.500-9.500-9c0-4 2-6 3.500-8.500.5 2 1.500 3 2.500 3.500C22.500 18 23 13 26 9z" fill="#ff6f3c"></path><path d="M26.500 18c.5 4 5 6 5 11 0 4-2.500 7-5.500 7s-5.500-2.500-5.500-6c0-3 1.500-4 2.500-6 .5 1 1 1.500 1.500 1.700.2-2.700.6-5.400 2-7.700z" fill="#ffb13d"></path><path d="M26 26.500c1.500 2 2.700 3.500 2.700 5.500S27.500 35.500 26 35.500 23.300 34 23.300 32s1.200-3.500 2.700-5.500z" fill="#fff0a8"></path></g>'
    if k=='thanksgiving':
        cs=['#c94f3a','#e2703a','#f2b134','#e2703a','#c94f3a','#f2b134','#e2703a']
        o=''.join(f'<ellipse cx="26" cy="17" rx="4.600" ry="10" fill="{c}" transform="rotate({a} 26 32)"></ellipse>' for a,c in zip((-78,78,-52,52,-26,26,0),cs))
        return o+'<ellipse cx="26" cy="33.500" rx="9" ry="9" fill="#8a5632"></ellipse><circle cx="26" cy="25" r="5.600" fill="#a86c40"></circle><circle cx="24" cy="24.200" r="1.100" fill="#20242e"></circle><circle cx="28" cy="24.200" r="1.100" fill="#20242e"></circle><path d="M24.400 26h3.200L26 28.600z" fill="#ffcf5a"></path><path d="M27.600 27c1.800 1 1.600 3.600.2 4-1-.6-1.400-2.400-.2-4z" fill="#e4453a"></path>'
    if k=='birthday': return '<g class="flick" style="transform-origin:26px 15px"><path d="M26 7c2.600 3 3 4.300 3 5.500a3 3 0 0 1-6 0C23 11.300 23.400 10 26 7z" fill="#ffc23d"></path></g><rect x="24.400" y="15" width="3.200" height="7" rx="1" fill="#9db0ff"></rect><path d="M13 30h26v9a3 3 0 0 1-3 3H16a3 3 0 0 1-3-3z" fill="#ff9dc0"></path><path d="M13 27a5.500 5.500 0 0 1 5.500-5.500h15A5.500 5.500 0 0 1 39 27v4.500c0 3-4.300 3-4.300 0 0 4.500-4.400 4.500-4.400 1 0 2.600-4.300 2.600-4.300 0 0 4.500-4.400 4.500-4.400 0 0 2.500-4.300 2.500-4.300-1 0 3-4.300 3-4.300 0z" fill="#fff4e6"></path><circle cx="18" cy="26" r="1.300" fill="#ff6fa3"></circle><circle cx="23.500" cy="25" r="1.300" fill="#6fd3c0"></circle><circle cx="29" cy="26.300" r="1.300" fill="#ffc23d"></circle><circle cx="34" cy="25.300" r="1.300" fill="#9db0ff"></circle><rect x="10" y="41" width="32" height="2.600" rx="1.300" fill="#c9cede"></rect>'
    if k=='anniversary': return '<circle cx="20" cy="30" r="9" fill="none" stroke="#e8b23c" stroke-width="3.400"></circle><circle cx="32" cy="30" r="9" fill="none" stroke="#ffd772" stroke-width="3.400"></circle><path d="M27.300 22.300A9 9 0 0 1 28.400 27" stroke="#e8b23c" stroke-width="3.400" fill="none"></path><path d="M28 13.500l2-3.500h5l2 3.500-4.500 6z" fill="#9fdcf5"></path><path d="M28 13.500h9l-4.500 6z" fill="#cdeefb"></path>'+spark(41,17,3.400,'#fff' if dk else '#e8b23c')
    if k=='any': return '<rect x="12" y="13" width="28" height="27" rx="5" fill="#ffe0d0"></rect><path d="M12 18a5 5 0 0 1 5-5h18a5 5 0 0 1 5 5v3.500H12z" fill="#ff7f66"></path><path d="M19 10.500v5M33 10.500v5" stroke="#d3553d" stroke-width="2.800" stroke-linecap="round"></path>'+star(26,30.600,7,'#ffbf3d')
def d_big(dk,strings=True):
    st=''.join(f'<path d="M{x} 52Q{x+(283-x)*.2} 66 283 80" stroke="#a9afbf" stroke-opacity=".55" fill="none"></path>' for x in(268,298))
    return confetti(8,17,84,352,4,12,PARTY)+(st if strings else '')+spark(318,64,5,'#ffd772','tw d1')+spark(246,22,4,'#ffd772','tw d2')

# ---------- pictures that stand by themselves ----------
def tick(cx,cy,r):
    k=r/18.5
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="#e8a92e"></circle><circle cx="{cx}" cy="{cy}" r="{f(15.5*k)}" fill="#ffcf5a"></circle><path d="M{f(cx-8*k)} {f(cy+.5*k)}l{f(5.5*k)} {f(5.5*k)} {f(10.5*k)} {f(-11*k)}" stroke="#5a3d00" stroke-width="{f(4*k)}" stroke-linecap="round" stroke-linejoin="round" fill="none"></path>'
def d_finished(dk):
    # Three handfuls of confetti, falling at their own pace, clear of the tick.
    bits=[scatter(seed,5,x0,x1,y0,y1,PARTY[seed%5:]+PARTY[:seed%5]) for seed,x0,x1,y0,y1 in((11,3,32,3,43),(12,78,107,3,43),(13,30,80,1,4),(15,30,80,43,45))]
    return ''.join(f'<g class="fall d{i}">{b}</g>' for i,b in enumerate(bits))+tick(55,23.5,17)
def present(c1,c2,rib):
    return f'<rect x="8" y="22" width="36" height="22" rx="3" fill="{c1}"></rect><rect x="5.5" y="15" width="41" height="10" rx="3" fill="{c2}"></rect><rect x="22.5" y="15" width="7" height="29" fill="{rib}"></rect><path d="M26 15c-3.5-9.5-14-10-13.4-4.2C13 15 20 15.7 26 15zM26 15c3.5-9.5 14-10 13.4-4.2C39 15 32 15.7 26 15z" fill="{rib}"></path><circle cx="26" cy="14" r="3.2" fill="#fff" fill-opacity=".45"></circle>'
def party_hat(dk):
    return '<path d="M22 6L36 40Q22 46 8 40z" fill="#6fd3c0"></path><path d="M17.5 17.5l11 5.5-1.8-5.2-6-6.8zM13.5 27l19.5 9.500-2.4-6.4-14.6-8.6zM10 36l9 6.300q4 .5 8-.3L12 30.500z" fill="#ffcf5a"></path><circle cx="22" cy="6.500" r="5" fill="#ff6fa3"></circle>'
def floor(rx,dk): return f'<ellipse cx="160" cy="122" rx="{rx}" ry="6" fill="{"#2a3140" if dk else "#efe9dc"}"></ellipse>'
def d_calendar(dk):
    y=lambda x:12+15*(1-((x-160)/140)**2)
    flags=''.join(f'<path class="sway d{i%4}" style="transform-origin:{x}px {f(y(x))}px" d="M{x-9} {f(y(x)-.5)}L{x+9} {f(y(x)+.5)}L{x} {f(y(x)+18)}z" fill="{PARTY[i%5]}"></path>' for i,x in enumerate(range(20,301,20)))
    return f'<path d="M10 9Q160 45 310 9" stroke="#8b93a7" stroke-width="1.8" fill="none"></path>{flags}{floor(62,dk)}<g transform="translate(108 30) scale(2)">{ic("any",dk)}</g>'+spark(92,78,6,'#ffd772' if dk else '#eebb3d','tw d1')+spark(232,64,7,'#9db0ff','tw d2')+spark(222,100,4,'#ff8db6','tw')
def basket(food,dk):
    inside='<path d="M176 66l7-46q1-5 6-4l8 2q5 1 4 6l-8 44z" fill="#e8b468"></path><path d="M181 32l12 3M179 45l12 3" stroke="#c78a3c" stroke-width="2.5" stroke-linecap="round" fill="none"></path><path d="M118 40h26v34h-26z" fill="#dfe8f4"></path><path d="M118 40l5-11h16l5 11z" fill="#c3d2e6"></path><rect x="118" y="50" width="26" height="12" fill="#58abe3"></rect><circle cx="160" cy="56" r="13" fill="#ff6b5e"></circle><path d="M160 45q0-6 5-8" stroke="#7a4a2d" stroke-width="2.6" stroke-linecap="round" fill="none"></path><path d="M162 40q7-7 13-3-4 7-13 3z" fill="#5fb882"></path>' if food else '<path d="M118 62Q160-6 202 62" stroke="#23796b" stroke-width="6" stroke-linecap="round" fill="none"></path>'
    return floor(74,dk)+inside+'<path d="M104 64h112l-10 48a8 8 0 0 1-8 6h-76a8 8 0 0 1-8-6z" fill="#35a08e"></path><rect x="98" y="60" width="124" height="12" rx="6" fill="#6fd3c0"></rect><path d="M130 82l4 26M150 82l1.5 26M170 82l-1.5 26M190 82l-4 26" stroke="#23796b" stroke-width="4" stroke-linecap="round" fill="none"></path>'+(tick(216,102,18) if food else '')+spark(84,46,6,'#ffd772' if dk else '#eebb3d','tw')+spark(240,58,6,'#ff8db6','tw d2')+spark(78,92,4,'#9db0ff','tw d1')
def d_people(dk):
    def one(x,y,s,body,skin,hair,hs):
        return f'<g transform="translate({x} {y}) scale({s})"><path d="M-23 50c0-19 9-29 23-29s23 10 23 29z" fill="{body}"></path><circle cx="0" cy="2" r="17" fill="{skin}"></circle><path d="{hs}" fill="{hair}"></path><circle cx="-5.5" cy="4" r="1.9" fill="#2a2430"></circle><circle cx="5.5" cy="4" r="1.9" fill="#2a2430"></circle><path d="M-5 9.500q5 4.500 10 0" stroke="#2a2430" stroke-width="1.9" stroke-linecap="round" fill="none"></path></g>'
    return balloon(238,28,13,'#ff6fa3',(222,92),'bob')+balloon(262,38,11,'#ffcf5a',(222,92),'bob d2')+floor(92,dk)+one(112,72,1,'#9db0ff','#e9b48f','#5b3a29','M-18 3C-20-14-10-21 0-21S20-14 18 3C14-6 8-9-2-9-10-9-15-5-18 3z')+one(208,72,1,'#6fd3c0','#c98a5e','#7a4a5e','M-19 14C-24-10-13-21 0-21S24-10 19 14C17 2 14-5 6-8-4-5-14-4-15 0-17 4-18 9-19 14z')+one(160,66,1.12,'#ff9e87','#f6cfae','#e2a13a','M-18 0C-18-14-9-21 1-21S19-13 18 0C12-3 9-7 7-11 1-5-9-4-18 0z')

PICTURES = {  # key: (size, drawing)
    'finished': ((110, 47), d_finished),
    'tick': ((40, 40), lambda dk: tick(20, 20, 18)),
    'present-green': ((52, 52), lambda dk: present('#35a06b', '#4cbb84', '#ffd34d')),
    'present-red': ((52, 52), lambda dk: present('#d8453f', '#f0625a', '#fff3ee' if dk else '#ffe08a')),
    'present-blue': ((52, 52), lambda dk: present('#3d8fc9', '#58abe3', '#ffd34d')),
    'party-hat': ((44, 46), party_hat),
    'nothing-coming-up': ((320, 132), d_calendar),
    'shopping-done': ((320, 132), lambda dk: basket(True, dk)),
    'shopping-empty': ((320, 132), lambda dk: basket(False, dk)),
    'people': ((320, 132), d_people),
}
DRAWINGS = {  # key: (painted icon or None, decoration)
    'christmas': ('christmas', lights),
    'boxing-day': ('boxing-day', d_boxing),
    'new-year': ('new-year', d_newyear),
    'valentines': ('valentines', d_val),
    'st-patricks': ('st-patricks', d_paddy),
    'mothers-day': ('mothers-day', d_mum),
    'easter': ('easter', d_easter),
    'fathers-day': ('fathers-day', d_dad),
    'halloween': ('halloween', d_hall),
    'bonfire-night': ('bonfire-night', d_bonfire),
    'thanksgiving': ('thanksgiving', d_thanks),
    'birthday': ('birthday', d_bday),
    # The number itself is painted by the app, so any age works.
    'big-birthday': ('birthday', d_big),
    # Without the long strings, for words that run underneath.
    'birthday-short': ('birthday', lambda dk: d_bday(dk, 58)),
    'big-birthday-short': ('birthday', lambda dk: d_big(dk, False)),
    'anniversary': ('anniversary', d_anniv),
    'occasion-other': ('any', d_any),
}
MOTION = {'tw': 'twinkle', 'bob': 'bob', 'sway': 'sway', 'drop': 'drop', 'fall': 'fall', 'rise': 'rise', 'flick': 'flicker', 'ear': 'sway'}


def num(value):
    text = f'{value:.2f}'.rstrip('0').rstrip('.')
    return '0' if text in ('-0', '') else text


def path_data(path):
    """Absolute M, L, C and Z only, which is all the app needs to read."""
    out = []
    point = lambda p: f'{num(p.x)} {num(p.y)}'
    path = Path(path)
    path.approximate_arcs_with_cubics()
    for seg in path:
        kind = type(seg).__name__
        if kind == 'Move':
            out.append('M' + point(seg.end))
        elif kind == 'Line':
            out.append('L' + point(seg.end))
        elif kind == 'Close':
            out.append('Z')
        elif kind == 'CubicBezier':
            out.append(f'C{point(seg.control1)} {point(seg.control2)} {point(seg.end)}')
        elif kind == 'QuadraticBezier':
            out.append(f'Q{point(seg.control)} {point(seg.end)}')
        else:
            raise ValueError(kind)
    return ''.join(out)


def shape_path(el):
    g = lambda name, default=0.0: float(el.get(name, default))
    tag = el.tag
    if tag == 'path':
        return Path(el.get('d'))
    if tag == 'line':
        return Path(f"M{g('x1')} {g('y1')}L{g('x2')} {g('y2')}")
    if tag == 'polygon':
        return Path('M' + 'L'.join(p.replace(',', ' ') for p in el.get('points').split()) + 'Z')
    if tag in ('circle', 'ellipse'):
        cx, cy = g('cx'), g('cy')
        rx, ry = (g('r'), g('r')) if tag == 'circle' else (g('rx'), g('ry'))
        return Path(f'M{cx - rx} {cy}A{rx} {ry} 0 0 1 {cx + rx} {cy}A{rx} {ry} 0 0 1 {cx - rx} {cy}Z')
    if tag == 'rect':
        x, y, w, h = g('x'), g('y'), g('width'), g('height')
        r = min(g('rx'), w / 2, h / 2)
        if not r:
            return Path(f'M{x} {y}H{x + w}V{y + h}H{x}Z')
        return Path(f'M{x + r} {y}H{x + w - r}A{r} {r} 0 0 1 {x + w} {y + r}V{y + h - r}A{r} {r} 0 0 1 {x + w - r} {y + h}H{x + r}A{r} {r} 0 0 1 {x} {y + h - r}V{y + r}A{r} {r} 0 0 1 {x + r} {y}Z')
    raise ValueError(tag)


def colour(text, opacity):
    text = text.lstrip('#')
    if len(text) == 3:
        text = ''.join(c * 2 for c in text)
    return f'0x{round(255 * opacity):02x}{text.lower()}'


INHERIT = ('fill', 'stroke', 'stroke-width')


def pieces(svg):
    """Splits a drawing into pieces that move together, in painting order."""
    root = ET.fromstring(f'<g>{svg}</g>')
    clips = {c.get('id'): c for c in root.iter('clipPath')}
    result = []

    def walk(el, matrix, style, opacity, clip, piece, top=False):
        if el.tag in ('defs', 'clipPath'):
            return
        if el.get('transform'):
            matrix = Matrix(el.get('transform')) * matrix
        style = {**style, **{k: el.get(k) for k in INHERIT if el.get(k)}}
        opacity *= float(el.get('opacity', 1))
        if el.get('clip-path'):
            inner = clips[el.get('clip-path')[5:-1]][0]
            shape = shape_path(inner) * matrix
            shape.reify()
            clip = path_data(shape)
        names = (el.get('class') or '').split()
        move = next((MOTION[n] for n in names if n in MOTION), None)
        top = top or 'top' in names
        if move:
            delay = next((int(n[1]) for n in names if re.fullmatch(r'd[1-3]', n)), 0)
            origin = re.search(r'transform-origin:([-\d.]+)px ([-\d.]+)px', el.get('style') or '')
            at = matrix.point_in_matrix_space((float(origin[1]), float(origin[2]))) if origin else None
            piece = dict(move=move, delay=delay, at=at, top=top, shapes=[])
            result.append(piece)
        if el.tag != 'g':
            if not piece:
                # Still things between two moving ones keep their place.
                if not result or result[-1]['move'] or result[-1]['top'] != top:
                    result.append(dict(move=None, delay=0, at=None, top=top, shapes=[]))
                piece = result[-1]
            path = shape_path(el) * matrix
            path.reify()
            scale = math.sqrt(abs(matrix.determinant))
            fill, stroke = style.get('fill', '#000'), style.get('stroke', 'none')
            if el.tag == 'line' or fill == 'none':
                fill = None
            width = float(style.get('stroke-width', 1)) * scale
            line = colour(stroke, opacity * float(el.get('stroke-opacity', 1))) if stroke != 'none' else None
            if el.get('stroke-dasharray'):
                # A dotted trail becomes a row of dots.
                gap = sum(map(float, el.get('stroke-dasharray').split())) * scale
                count = max(1, round(path.length() / gap))
                dots = [path.point(i / count) for i in range(count + 1)]
                r = width / 2
                data = ''.join(path_data(Path(f'M{p.x - r} {p.y}A{r} {r} 0 0 1 {p.x + r} {p.y}A{r} {r} 0 0 1 {p.x - r} {p.y}Z')) for p in dots)
                piece['shapes'].append((data, line, None, 0, clip))
            else:
                piece['shapes'].append((path_data(path), colour(fill, opacity * float(el.get('fill-opacity', 1))) if fill else None, line, width, clip))
        for child in el:
            walk(child, matrix, style, opacity, clip, piece, top)

    walk(root, Matrix(), {}, 1.0, None, None)
    return [p for p in result if p['shapes']]


def dart(svg):
    out = '['
    for p in pieces(svg):
        out += 'FestivePiece(['
        for data, fill, stroke, width, clip in p['shapes']:
            out += f"FestiveShape('{data}'"
            if fill:
                out += f', fill: {fill}'
            if stroke:
                out += f', stroke: {stroke}, width: {num(width)}'
            if clip:
                out += f", clip: '{clip}'"
            out += '),'
        out += ']'
        if p['move']:
            out += f", move: FestiveMove.{p['move']}"
        if p['delay']:
            out += f", delay: {p['delay']}"
        if p['at']:
            out += f", at: Offset({num(p['at'].x)}, {num(p['at'].y)})"
        if p['top']:
            out += ', top: true'
        out += '),'
    return out + ']'


def drawing(draw, size=None):
    """The light version is left out when it's the same as the dark one."""
    dark, light = dart(draw(True)), dart(draw(False))
    box = f', size: Size({size[0]}, {size[1]})' if size else ''
    return f'FestiveDrawing(dark: {dark}' + (f', light: {light}' if light != dark else '') + f'{box})'


def main():
    out = """// Generated by tool/festive_drawings.py. Change the drawings there.
// ignore_for_file: lines_longer_than_80_chars

import 'dart:ui' show Offset, Size;

import 'festive_art.dart';

/// Painted icons on a 52 by 52 tile, by occasion.
const festiveIcons = <String, FestiveDrawing>{
"""
    for key in dict.fromkeys(icon for icon, _ in DRAWINGS.values()):
        name = {'any': 'occasion-other'}.get(key, key)
        out += f"'{name}': {drawing(lambda dark: ic(key, dark))},\n"
    out += """};

/// Decorations on a card 358 wide, by occasion.
const festiveDecorations = <String, FestiveDrawing>{
"""
    for key, (_, draw) in DRAWINGS.items():
        out += f"'{key}': {drawing(draw)},\n"
    out += """};

/// Pictures that stand by themselves, each with its own size.
const festivePictures = <String, FestiveDrawing>{
"""
    for key, (size, draw) in PICTURES.items():
        out += f"'{key}': {drawing(draw, size)},\n"
    out += '};\n'
    target = pathlib.Path(__file__).parent.parent / 'lib/app/festive_drawings.dart'
    target.write_text(out)


if __name__ == '__main__':
    main()
