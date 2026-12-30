#!/usr/bin/env python3
"""Draws the everyday painted icons and writes lib/app/painted_drawings.dart.

These are the icons for lists, aisles, Life Admin, gifts and milestones, each
on a 52 by 52 tile. The ones for birthdays and occasions are in
festive_drawings.py, because the Festive cards switch turns those off. After
changing an icon, run

    pip install svgelements
    python3 tool/painted_drawings.py
    dart format lib/app/painted_drawings.dart

A drawing takes whether it's for a dark theme.
"""
import pathlib

from aisle_drawings import AISLE_ICONS
from festive_drawings import drawing, flower, heart, ic, present, spark, star

# The tile behind an icon: light, then dark.
TILES = {
    'pink': ('fadde8', '3e1f2d'),
    'green': ('d8efe9', '173731'),
    'blue': ('e1e9fc', '1d2a4c'),
    'amber': ('fbeccd', '382a18'),
    'purple': ('ebe4fa', '2e2648'),
    'coral': ('fbe4dc', '3e2621'),
    'sky': ('dbeefa', '17324a'),
    'lime': ('e8f3d4', '28361c'),
    'red': ('fcdedd', '43201f'),
    'grey': ('e8ebf1', '2c3240'),
}


def path(d,fill='none',st='',sw=2): return f'<path d="{d}" fill="{fill}"'+(f' stroke="{st}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round"' if st else '')+'></path>'
def rect(x,y,w,h,r,fill,ex=''): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" {ex}></rect>'
def circle(x,y,r,fill): return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}"></circle>'
def face(x,y,s,body,skin,hair,hs): return f'<g transform="translate({x} {y}) scale({s})">'+path('M-23 50c0-19 9-29 23-29s23 10 23 29z',body)+circle(0,2,17,skin)+path(hs,hair)+circle(-5.5,4,2,'#2a2430')+circle(5.5,4,2,'#2a2430')+path('M-5 9.500q5 4.500 10 0','none','#2a2430',2)+'</g>'
H1='M-18 0C-18-14-9-21 1-21S19-13 18 0C12-3 9-7 7-11 1-5-9-4-18 0z'; H2='M-19 14C-24-10-13-21 0-21S24-10 19 14C17 2 14-5 6-8-4-5-14-4-15 0-17 4-18 9-19 14z'
def bubbles():
    return path('M9 13h22a5 5 0 0 1 5 5v9a5 5 0 0 1-5 5H19l-7 6v-6H9a5 5 0 0 1-5-5v-9a5 5 0 0 1 5-5z','#35a08e')+path('M24 22h16a5 5 0 0 1 5 5v8a5 5 0 0 1-5 5v5l-6-5H24a5 5 0 0 1-5-5v-8a5 5 0 0 1 5-5z','#8ee3d3')+circle(26.5,31,1.9,'#1d6b5e')+circle(32,31,1.9,'#1d6b5e')+circle(37.5,31,1.9,'#1d6b5e')

def padlock(d):
    return path('M18 24v-6a8 8 0 0 1 16 0v6','none','#c3cbdc' if d else '#8c97b0',4)+rect(11,22,30,22,6,'#e8a92e')+rect(11,22,30,18.5,6,'#ffcf5a')+heart(26,31.5,11,'#a5620f')
def no_spoilers(d):
    gift = present('#d8453f', '#f0625a', '#fff3ee' if d else '#ffd34d')
    return (f'<g transform="translate(2 34) scale(.86) rotate(-8 26 26)">{gift}</g>'
            f'<g transform="translate(29 12) scale(1.18)">{padlock(d)}</g>'
            + spark(17, 18, 5, '#ffcf5a' if d else '#e8a92e', 'tw') + spark(85, 13, 3.5, '#ff8db6', 'tw d2'))


ICONS = {  # key: (tile, drawing). The keys match lib/app/ry_icons.dart where it has one.
    'section-gifts': ('pink', lambda d: present('#d8453f', '#f0625a', '#fff3ee' if d else '#ffd34d')),
    'present-green': ('green', lambda d: present('#35a06b', '#4cbb84', '#ffd34d')),
    'present-blue': ('blue', lambda d: present('#3d8fc9', '#58abe3', '#ffd34d')),
    'interests': ('green', lambda d: rect(8,11,27,30,3,'#35a08e')+rect(8,11,27,30,3,'#fff','fill-opacity=".12"')+circle(31,26,14.5,'#2a2f3d' if not d else '#0f1117')+f'<circle cx="31" cy="26" r="11.3" fill="none" stroke="#596074" stroke-width="1"></circle><circle cx="31" cy="26" r="8.600" fill="none" stroke="#596074" stroke-width="1"></circle>'+circle(31,26,6,'#ffcf5a')+heart(31,26.4,6.4,'#e23d6b')+path('M13 17h9M13 22h5','none','#c9f1e8',2.2)),
    'wish': ('purple', lambda d: path('M7 40Q14 33 20 29','none','#ff8db6',3.4)+path('M15 44Q20 38 25 34','none','#6fd3c0',3.4)+path('M7 30Q12 26 16 24','none','#9db0ff',3.4)+star(32,21,14.5,'#e8a92e',inner=.5)+star(32,21,11.6,'#ffd566',inner=.52)+spark(42,40,3.4,'#ffcf5a','')+spark(12,14,2.8,'#ff8db6','')),
    'milestone': ('coral', lambda d: path('M5 44C10 33 19 28 27 30s14 7 20 14z','#35a06b')+path('M5 44C13 38 22 38 32 44z','#4cbb84')+path('M24 34V9','none','#e8d5b5' if d else '#8a6a48',2.8)+path('M25.500 9.500c5-3 8 3 16-.5l-3.500 6.500 3.500 6.500c-8 3.500-11-2.500-16 .5z','#ff6b5e')+star(32.5,15.6,3.6,'#ffe3a1')),
    'section-shopping': ('green', lambda d: path('M31 24l3-14q.5-2 2.500-1.600l2.500.6q2 .5 1.600 2.500L38 24z','#e8b468')+path('M12.500 14h9v11h-9z','#eef3fa')+path('M12.500 14l1.800-4h5.400l1.800 4z','#a9c3e0')+circle(27,20,5.4,'#ff6b5e')+path('M27 15q0-2 1.800-3.200','none','#7a4a2d' if not d else '#c98a5e',1.6)+path('M8 25h36l-3.600 16a4 4 0 0 1-4 3H15.600a4 4 0 0 1-4-3z','#35a08e')+rect(5.500,22.5,41,6,3,'#6fd3c0')+path('M18 33l1 7M26 33v7M34 33l-1 7','none','#23796b',2.4)),
    'tasks': ('blue', lambda d: rect(11,11,30,34,4.5,'#7c93f5')+rect(14,15,24,27,2.5,'#fff')+rect(19,7.500,14,7,3,'#ffcf5a')+path('M17.500 23l2 2 3.500-4M17.500 33l2 2 3.500-4','none','#35a06b',2.2)+path('M27 23.500h7.500M27 33.500h7.500','none','#b9c3dd',2.4)),
    'section-life-admin': ('amber', lambda d: path('M7 15a3 3 0 0 1 3-3h10l4 4.500h18a3 3 0 0 1 3 3V41a3 3 0 0 1-3 3H10a3 3 0 0 1-3-3z','#d98f26')+f'<g transform="rotate(-4 26 22)">'+rect(13,11,26,24,2,'#fff')+path('M17.500 17h12M17.500 21.500h8','none','#9db0ff',2.2)+'</g>'+path('M7 25a3 3 0 0 1 3-3h32a3 3 0 0 1 3 3v16a3 3 0 0 1-3 3H10a3 3 0 0 1-3-3z','#ffcf5a')+circle(26,33,6.4,'#fff6df')+path('M23 33.200l2.200 2.200 4-4.300','none','#35a06b',2.2)),
    'section-recommendations': ('sky', lambda d: ''.join(circle(x,y,r,'#fff1c9') for x,y,r in[(17,17,5),(25,13,5.6),(34,16.5,5.2),(21,20,4.6),(30,20,5)])+circle(23,12,1.6,'#ffcf5a')+circle(32.5,18,1.6,'#ffcf5a')+circle(17,18.500,1.4,'#ffcf5a')+path('M12 21h28l-3.600 23H15.600z','#fff3ee')+path('M12 21h5.600l1.600 23h-3.600zM23.200 21h5.600l-.8 23h-4zM34.400 21H40l-3.600 23h-3.600z','#ef5148')),
    'person': ('pink', lambda d: face(26,21,.62,'#ff8db6','#f6cfae','#8a4b2d',H2)),
    'section-people': ('pink', lambda d: face(35,28,.5,'#6fd3c0','#c98a5e','#3f2a33',H2)+face(19,26,.55,'#ff9e87','#f6cfae','#e2a13a',H1)),
    'section-occasions': ('coral', lambda d: ic('any',d)),
    'keep-in-touch': ('green', lambda d: bubbles()),
    'section-household': ('green', lambda d: rect(33,11,5,9,1,'#c4553c')+path('M11 24h30v18a2 2 0 0 1-2 2H13a2 2 0 0 1-2-2z','#fff1d6')+path('M26 8L6.500 25.500h39z','#ff6b5e')+rect(22,31,9,13,1.5,'#35a08e')+circle(28.800,38,1,'#fff')+rect(14.500,29,5,5.500,1,'#8ed0f5')+rect(33.500,29,5,5.500,1,'#8ed0f5')+heart(26,21.5,6,'#fff')),
    'gift-idea': ('amber', lambda d: path('M26 7a13 13 0 0 0-7.500 23.600c1.500 1.200 2 2.400 2 4.400h11c0-2 .5-3.200 2-4.400A13 13 0 0 0 26 7z','#ffcf5a')+path('M20 18a7 7 0 0 1 5-5','none','#fff6df',2.6)+path('M23 35l-1.500-11 4.500 3 4.500-3L29 35','none','#d98f26',1.8)+rect(20.500,35.500,11,3.6,1.8,'#8c97b0')+rect(21.500,40,9,3.4,1.7,'#6b7690')),
    'gift-to-buy': ('blue', lambda d: path('M19 19v-4a7 7 0 0 1 14 0v4','none','#c7d2ff' if d else '#4a5fc4',2.6)+path('M11 18h30l2.500 23a3 3 0 0 1-3 3h-29a3 3 0 0 1-3-3z','#7c93f5')+path('M11 18h30l.6 5H10.400z','#5f78e6')+heart(26,33,11,'#fff')),
    'car-insurance': ('amber', lambda d: path('M13 25l4-10a4 4 0 0 1 3.700-2.500h10.600A4 4 0 0 1 35 15l4 10z','#ff6b5e')+path('M17 24l3-7.500h5V24zM27.500 24v-7.500h4.800L35.500 24z','#cfeafc')+rect(7,23,38,14,5,'#ff6b5e')+rect(7,31,38,6,3,'#d8453f')+circle(16,37.500,5.4,'#2a2f3d')+circle(36,37.500,5.4,'#2a2f3d')+circle(16,37.500,2.2,'#c3cbdc')+circle(36,37.500,2.2,'#c3cbdc')+circle(11.500,28,2,'#ffe08a')+circle(40.500,28,2,'#ffe08a')),
    'boiler': ('amber', lambda d: rect(12,7,28,33,4,'#e9eef7' if d else '#c9d3e4')+rect(12,7,28,9,4,'#a9b6cc')+circle(18,11.500,1.8,'#ff6b5e')+circle(23.500,11.500,1.8,'#35a06b')+circle(26,27,8.6,'#2a2f3d')+path('M26 20c4 4 5.500 6 5.500 9a5.500 5.500 0 0 1-11 0c0-2 1-3 2-4 .5 1 1 1.500 1.700 1.700C24 24 24.500 22 26 20z','#ff8a4c')+path('M26 26.500c1.800 2 2.500 3 2.500 4.500a2.500 2.500 0 0 1-5 0c0-1.500.7-2.500 2.500-4.500z','#ffd566')+path('M20 40v5M32 40v5','none','#e8a92e',2.8)),
    'pet-insurance': ('amber', lambda d: path('M12 15c-5 1-6 9-4 15 1 3 5 2 6-1zM40 15c5 1 6 9 4 15-1 3-5 2-6-1z','#8a4b2d')+path('M26 9c10 0 15 6 15 15 0 11-6 19-15 19s-15-8-15-19c0-9 5-15 15-15z','#e8b07a')+path('M26 9c3 5 3 11 0 17-3-6-3-12 0-17z','#fff1e0')+f'<ellipse cx="26" cy="34" rx="8.500" ry="6.800" fill="#fff1e0"></ellipse>'+circle(19,24,2.3,'#2a2430')+circle(33,24,2.3,'#2a2430')+f'<ellipse cx="26" cy="30.500" rx="3.200" ry="2.300" fill="#2a2430"></ellipse>'+path('M22.500 36q3.500 3 7 0','none','#2a2430',1.7)),
    'broadband': ('amber', lambda d: rect(9,29,34,13,5,'#7c93f5')+rect(9,36,34,6,3,'#5f78e6')+circle(16,33.500,1.7,'#8ef0c0')+circle(21.500,33.500,1.7,'#ffd566')+path('M36 29v-6','none','#7c93f5',2.6)+path('M16 17a14 14 0 0 1 20 0M20.500 21.500a7.500 7.500 0 0 1 11 0','none','#6fd3c0' if d else '#35a08e',2.8)+circle(36,22,2.2,'#ff8db6')),
    'fresh': ('green', lambda d: path('M26 16c-9-5-17 1-16 11 1 9 7 17 12 16 2-.4 2.500-1 4-1s2 .6 4 1c5 1 11-7 12-16 1-10-7-16-16-11z','#ff6b5e')+path('M16 21c-2 2-2.500 5-2 8','none','#ffb3a8',2.6)+path('M26 16c0-4 1-6 3-8','none','#8a4b2d' if not d else '#c98a5e',2.6)+path('M28 13c3-6 9-6 12-4-2 5-8 7-12 4z','#4cbb84')),
    'meat': ('sky', lambda d: path('M35 26l10-8c-1 5-1 11 0 16z','#3d8fc9')+path('M6 26c6-10 18-13 31 0-13 13-25 10-31 0z','#58abe3')+path('M18 17.500q5 8.500 0 17','none','#2f78ad',2)+circle(13,24,2.2,'#fff')+circle(13,24,1.2,'#1e2433')+path('M24 22q3 4 0 8M29.500 23q2 3 0 6','none','#a9dafa',1.8)),
    'dairy': ('sky', lambda d: path('M16 18l4-8h12l4 8z','#a9c3e0')+rect(19,6.500,14,5,1.5,'#58abe3')+rect(16,18,20,27,2.5,'#f4f8fd' if d else '#fff')+rect(16,25,20,11,0,'#58abe3')+path('M26 27c2.500 3 3.200 4 3.200 5.300a3.200 3.200 0 0 1-6.400 0C22.800 31 23.500 30 26 27z','#fff')),
    'world-food': ('coral', lambda d: path('M30 20L42 6M34 21L46 9','none','#c98a4b',2.4)+path('M13 24q2-8 7-4 4-7 8 0 6-4 9 4z','#ffe3a1')+circle(20,21,2.4,'#4cbb84')+circle(31,21.500,2.4,'#ff6b5e')+path('M7 24h38c0 10-6 17-13 18H20C13 41 7 34 7 24z','#ff6b5e')+path('M9 29.500h34','none','#ffd0c9',2.2)+rect(18,41,16,3.500,1.7,'#d8453f')),
    'cupboard': ('amber', lambda d: rect(13,10,26,34,4,'#c3cbdc')+f'<ellipse cx="26" cy="11.500" rx="13" ry="4" fill="#e9eef7"></ellipse>'+f'<ellipse cx="26" cy="11.500" rx="9" ry="2.300" fill="#a9b6cc"></ellipse>'+rect(13,19,26,18,0,'#ff8a4c')+''.join(circle(x,y,2.6,'#ffe3a1') for x,y in[(20,26),(26,29),(32,26),(22,32),(30,32)])),
    'bakery': ('amber', lambda d: path('M10 24c-5-3-3-13 7-13h18c10 0 12 10 7 13v15a3 3 0 0 1-3 3H13a3 3 0 0 1-3-3z','#c97a33')+path('M14 23c-4-2-3-8.500 4-8.500h16c7 0 8 6.500 4 8.500v13.500a2 2 0 0 1-2 2H16a2 2 0 0 1-2-2z','#ffdca6')+path('M21 21v5M31 21v5M26 28v5','none','#e8b468',2.4)),
    'frozen': ('sky', lambda d: rect(23.500,34,5,12,2.500,'#e8c48f')+path('M15 18a11 11 0 0 1 22 0v18a2 2 0 0 1-2 2H17a2 2 0 0 1-2-2z','#ff8db6')+path('M15 18a11 11 0 0 1 22 0v3H15z','#ffcf5a')+rect(15,21,22,7,0,'#ff9e87')+path('M20.500 15v16','none','#fff',2.4).replace('stroke=','stroke-opacity=".6" stroke=')),
    'graduation': ('coral', lambda d: path('M14 25v9c0 7 24 7 24 0v-9z','#5a4694' if not d else '#7a63bd')+path('M26 12L4.500 22.500 26 33l21.500-10.500z','#7a63bd' if not d else '#9a83dd')+path('M26 22.500l14 4.500v9','none','#ffcf5a',2.4)+circle(40,37.500,3,'#ffcf5a')),
    'new-job': ('coral', lambda d: path('M20 16v-3a3 3 0 0 1 3-3h6a3 3 0 0 1 3 3v3','none','#c98a4b',3)+rect(7,16,38,27,5,'#b8713a')+path('M7 27V21a5 5 0 0 1 5-5h28a5 5 0 0 1 5 5v6q-19 8-38 0z','#d98d4e')+rect(22.500,26,7,7,2,'#ffcf5a')),
    'met-up': ('coral', lambda d: path('M20 8q-3 3 0 6M28 8q-3 3 0 6','none','#c3cbdc' if d else '#8c97b0',2.3)+path('M38 23h3a5 5 0 0 1 0 11h-4','none','#ff8db6',3.4)+path('M10 19h29v13a9 9 0 0 1-9 9H19a9 9 0 0 1-9-9z','#ff8db6')+heart(24.500,30,10,'#fff')+rect(8,42.500,33,3,1.5,'#e0629a')),
    'mot': ('amber', lambda d: ''.join(f'<g transform="rotate({a} 22 28)">' + rect(19,10,6,8,1.5,'#a9b6cc') + '</g>' for a in range(0,360,45)) + circle(22,28,13,'#c3cbdc' if d else '#a9b6cc') + circle(22,28,5.5,'#6b7690') + '<g transform="rotate(45 32 26)">' + rect(29,16,6.5,30,3,'#ff8a4c') + path('M25 9a9 9 0 0 1 4.500-4.500v7h5.500v-7A9 9 0 0 1 32.250 21 9 9 0 0 1 25 9z','#ff8a4c') + '</g>'),
    'vehicle-tax': ('amber', lambda d: path('M13 7h26v37l-4.300-3-4.300 3-4.400-3-4.400 3-4.300-3-4.300 3z','#fff' if not d else '#eef3fa') + rect(13,7,26,9,0,'#35a08e') + path('M31 23.500c-1-3-7.500-3.200-7.500 1.500 0 2.500 1 4 .5 6.500-.3 1.500-1 2.300-2 3h9.500M20.500 29h7.500','none','#23796b',2.8)),
    'home-insurance': ('amber', lambda d: path('M26 5.500c5 3.500 10.500 5 17 5 0 17-3.500 28-17 35.500C12.500 38.500 9 27.500 9 10.500c6.500 0 12-1.500 17-5z','#5f78e6') + path('M26 9.500c4 2.500 8.500 4 13.500 4.200-.5 13.300-3.700 22-13.500 28z','#7c93f5') + path('M26 9.500c-4 2.500-8.500 4-13.500 4.200.5 13.300 3.700 22 13.500 28z','#6d86ee') + rect(18.500,22,15,12.500,1.500,'#fff1d6') + path('M26 13L14.500 24h23z','#ff6b5e') + rect(23.700,27,4.600,7.500,1,'#35a08e')),
    'mobile': ('amber', lambda d: rect(10,6,20,40,5,'#4a5568' if d else '#2a2f3d') + rect(12.500,11,15,28,1.5,'#8ed0f5') + rect(17,41.500,6,1.8,.9,'#a9b6cc') + path('M23 17h17a4 4 0 0 1 4 4v8a4 4 0 0 1-4 4H31l-5.500 5v-5H23a4 4 0 0 1-4-4v-8a4 4 0 0 1 4-4z','#ff8db6') + heart(31.500,25.300,10,'#fff')),
    'passport': ('amber', lambda d: '<g transform="rotate(10 32 24)">' + rect(20,8,22,32,2,'#fff') + rect(23,12,16,3,1,'#58abe3') + '</g>' + rect(10,9,26,36,4,'#3f56b5') + rect(10,9,5,36,2,'#32469a') + '<circle cx="25" cy="25" r="7" fill="none" stroke="#ffcf5a" stroke-width="2"></circle>' + path('M18 25h14M25 18c-4 4-4 10 0 14M25 18c4 4 4 10 0 14','none','#ffcf5a',1.6) + path('M19.500 38h11','none','#ffcf5a',2.4)),
    'snacks': ('coral', lambda d: path('M31 8.500a17.500 17.500 0 1 0 12.500 17 5.500 5.500 0 0 1-6.500-5 6 6 0 0 1-6-12z','#d99a55') + path('M31 8.500c-9-2-19 3.500-21 13 3-5.500 10-10 20-9.500z','#e8b478') + circle(20,19,2.700,'#6e3f22') + circle(29,24,2.900,'#6e3f22') + circle(17.500,29,2.600,'#6e3f22') + circle(25,36,2.700,'#6e3f22') + circle(34,33,2.300,'#6e3f22') + circle(39.500,11,1.900,'#d99a55') + circle(43.500,16,1.300,'#d99a55')),
    'drinks': ('purple', lambda d: path('M27 14l4-9 6-1.500','none','#ff6b5e',2.8) + path('M13 13h24l-2.800 30a2.500 2.500 0 0 1-2.500 2.200H18.300a2.500 2.500 0 0 1-2.500-2.200z','#cfeafc','','').replace('></path>',' fill-opacity=".85"></path>') + path('M14 21h22l-1.900 20.500a2 2 0 0 1-2 1.800H17.900a2 2 0 0 1-2-1.800z','#ffa53d') + rect(18.500,26,6.500,6.500,1.500,'#ffd08a') + rect(25,33,6.500,6.500,1.500,'#ffd08a') + circle(38,16,7.500,'#ff8a2b') + circle(38,16,5.800,'#ffe0a6') + path('M38 11v10M33.700 13.500l8.600 5M33.700 18.500l8.600-5','none','#ff8a2b',1.4)),
    'alcohol': ('pink', lambda d: path('M13 6h6v9c0 3 4 4.500 4 9v18a3 3 0 0 1-3 3h-8a3 3 0 0 1-3-3V24c0-4.500 4-6 4-9z','#3f8f63') + rect(12.500,5,7,5,1.200,'#d8453f') + rect(9,27,14,10,0,'#fff1d6') + heart(16,32.300,6,'#d8453f') + path('M27 14h16c1 9-1.500 16-8 16s-9-7-8-16z','#dfe8f4' if d else '#c3d2e6') + path('M27.200 19h15.600c-.3 6.500-2.800 9.500-7.800 9.500s-7.500-3-7.800-9.500z','#c93a63') + path('M35 30v13M29.500 44h11','none','#dfe8f4' if d else '#a9bcd6',2.6)),
    'household': ('green', lambda d: path('M20 7h15a3 3 0 0 1 3 3v3h-7v5H20z','#ff6b5e') + rect(38,8.500,3.500,4,1,'#d8453f') + path('M30 14c0 4 1.500 5.500 4 7','none','#d8453f',2.8) + path('M19 18h11c0 5 6 6 6 13v11a3 3 0 0 1-3 3H16a3 3 0 0 1-3-3V31c0-7 6-8 6-13z','#58abe3') + rect(13,30,23,9,0,'#fff') + spark(24.500,34.500,4,'#ffbf3d','') + circle(45,7,1.500,'#9fdcf5') + circle(46,12,1.200,'#9fdcf5')),
    'beauty': ('pink', lambda d: path('M22 13V8h9','none','#a9b6cc',3) + rect(18.500,12,9,5,1.500,'#c3cbdc' if d else '#a9b6cc') + rect(12,17,22,28,5,'#b48cf0') + rect(12,25,22,12,0,'#fff') + flower(23,31,4.500,'#ff8db6','#ffcf5a',5) + circle(40,33,4,'#9fdcf5') + circle(42,23,2.600,'#9fdcf5') + circle(38.500,41.500,2.200,'#9fdcf5') + circle(38.800,31.800,1.200,'#fff')),
    'baby': ('sky', lambda d: path('M20 27c-3-3-4-6-4-9a9.500 9.500 0 0 1 19 0c0 3-1 5-2 7 5 1 8-1 12-5 2 13-4 21-17 21-11 0-18-4-18-10 0-4 5-5.500 10-4z','#ffcf5a') + path('M24 32c4 3 10 2 13-3-1 7-9 10-13 3z','#e8a92e') + path('M16.500 17c-4-.5-7 .5-8 3 2.500 2.500 6.500 3 9.500 1.500z','#ff8a4c') + circle(22,15.500,1.900,'#2a2430') + path('M6 44q4-3 8 0t8 0 8 0 8 0 8 0','none','#58abe3',2.8)),
    'pets': ('green', lambda d: '<g transform="rotate(-16 26 17)">' + rect(16,14,20,6.500,2,'#fff1d6' if d else '#dcc193') + ''.join(circle(x,y,4,'#fff1d6' if d else '#dcc193') for x,y in ((15,13.500),(15,21),(37,13.500),(37,21))) + '</g>' + path('M11 26h30l4.500 15a3 3 0 0 1-3 4h-33a3 3 0 0 1-3-4z','#ff6b5e') + rect(9,23.500,34,5,2.500,'#d8453f') + '<ellipse cx="26" cy="38.500" rx="4.200" ry="3.400" fill="#fff"></ellipse>' + circle(20.500,35.500,1.800,'#fff') + circle(24,32.500,1.800,'#fff') + circle(28,32.500,1.800,'#fff') + circle(31.500,35.500,1.800,'#fff')),
    'aisle-other': ('green', lambda d: path('M27 8h14a3 3 0 0 1 3 3v14a3 3 0 0 1-.9 2.100L27.500 42.700a3 3 0 0 1-4.200 0L9.300 28.700a3 3 0 0 1 0-4.200L24.900 8.900A3 3 0 0 1 27 8z','#35a08e') + path('M28 12h12v12L25.400 38.600 13.400 26.600z','#6fd3c0') + circle(36,16,3,'#fff') + path('M21 27l5 5M25 23l5 5','none','#23796b',2.600)),
    'friends': ('coral', lambda d: face(35.500,30,.46,'#9db0ff','#f6cfae','#8a4b2d',H2) + face(16.500,30,.46,'#6fd3c0','#c98a5e','#3f2a33',H1) + heart(26,11,12,'#ff6b5e')),
    'moved-in': ('coral', lambda d: '<g transform="rotate(40 26 26)">' + rect(23,24,6,23,2,'#ffcf5a') + rect(28,36,6,4,1,'#ffcf5a') + rect(28,42,5,4,1,'#ffcf5a') + circle(26,16,10.500,'#e8a92e') + circle(26,16,8.800,'#ffcf5a') + circle(26,12.500,3,'#a5620f') + '</g>' + rect(8,30,14,11,1.500,'#fff1d6') + path('M15 21L5.500 31.500h19z','#ff6b5e') + rect(12.800,34,4.400,7,.8,'#35a08e')),
    'called': ('green', lambda d: path('M15 8l5.500 1.500 2.500 9-4.500 3.500c2 5 5.500 8.500 10.500 10.500l3.500-4.500 9 2.500L43 36c0 4.500-3.500 8-8 7.500C20 42 10 32 8.500 17 8 12 11 8 15 8z','#35a08e','#35a08e',2) + path('M29 9c7 .5 13 6.500 13.500 13.500M29 16c3.500.5 6 3 6.500 6.500','none','#ffcf5a',3)),
    'messaged': ('green', lambda d: path('M12 10h28a6 6 0 0 1 6 6v14a6 6 0 0 1-6 6H25l-9 8v-8h-4a6 6 0 0 1-6-6V16a6 6 0 0 1 6-6z','#6fd3c0') + path('M14 19h24M14 26.500h15','none','#1d6b5e',3)),
    'video': ('green', lambda d: rect(6,14,28,25,6,'#35a08e') + path('M36 23l8-5.500a1.500 1.500 0 0 1 2.300 1.200v15.600A1.500 1.500 0 0 1 44 35.500L36 30z','#6fd3c0') + circle(20,26.500,7.500,'#fff') + heart(20,27,8,'#ff6b5e') + circle(11.500,19,1.700,'#ff6b5e')),
    # The rows of a list's menu.
    'menu-show': ('green', lambda d: path('M9 9h34a2.500 2.500 0 0 1 1.900 4.100L31.500 28.500V41a2 2 0 0 1-1 1.700l-6 3.500a1.300 1.300 0 0 1-2-1.100V28.500L7.100 13.100A2.500 2.500 0 0 1 9 9z','#35a08e') + path('M9 9h34a2.500 2.500 0 0 1 1.900 4.100L42.300 16H9.700L7.100 13.100A2.500 2.500 0 0 1 9 9z','#6fd3c0')),
    'menu-sort': ('blue', lambda d: rect(8,12,25,7,3.5,'#ff8d78') + rect(8,23,19,7,3.5,'#ffcf5a') + rect(8,34,13,7,3.5,'#6fd3c0') + path('M39 12v27M32.500 33l6.500 7 6.500-7','none','#9db0ff' if d else '#5f78e6',4)),
    'menu-usuals': ('amber', lambda d: path('M10 22h32l-3.500 20a3 3 0 0 1-3 2.500h-19a3 3 0 0 1-3-2.500z','#e8a92e') + rect(7,18,38,7,3.5,'#ffcf5a') + path('M16 18l6-10M36 18l-6-10','none','#c98a1f',3) + heart(26,35,13,'#ff6b5e')),
    'menu-send': ('sky', lambda d: path('M6 25L45 8 34 44 24 32z','#58abe3') + path('M6 25L45 8 20 29z','#a9d8f7' if d else '#8ecbf2') + path('M20 29l25-21-21 24-3 10z','#2f78ad')),
    'menu-print': ('purple', lambda d: rect(15,7,22,16,2,'#fff') + rect(6,18,40,20,5,'#8a7be0') + rect(6,18,40,9,4.5,'#a99cf5') + rect(14,29,24,16,2,'#fff') + path('M18.500 34.500h15M18.500 39.500h9','none','#b9c3dd',2.4) + circle(39.5,22.8,1.8,'#ffcf5a')),
    'menu-home-screen': ('coral', lambda d: rect(13,5,26,42,5.5,'#ff8d78') + rect(16,10,20,30,2.5,'#fff3ee') + rect(18.5,13,6.500,6.500,2,'#9db0ff') + rect(27,13,6.500,6.500,2,'#ffcf5a') + rect(18.5,22,15,15,4,'#35a08e') + heart(26,30,9.5,'#fff') + circle(26,43.6,1.4,'#fff3ee')),
    'menu-bottom-bar': ('purple', lambda d: rect(13,5,26,42,5.5,'#8a7be0') + rect(16,9,20,34,2.5,'#fff') + rect(19,13,14,3,1.5,'#c9c0fa') + rect(19,18.5,10,3,1.5,'#c9c0fa') + rect(16,33,20,10,2.5,'#ffcf5a') + circle(20.5,38,1.9,'#fff') + rect(23.3,35.3,5.4,5.4,1.8,'#ff6b5e') + circle(31.5,38,1.9,'#fff')),
    'menu-settings': ('grey', lambda d: ''.join(f'<g transform="rotate({a} 26 26)">' + rect(21.500,5,9,12,2.500,'#8c97b0') + '</g>' for a in range(0,360,45)) + circle(26,26,15,'#c3cbdc' if d else '#a9b6cc') + circle(26,26,6.500,'#ff6b5e')),
}
# The same drawing under a second key.
ICONS['admin-other'] = ICONS['section-life-admin']
ICONS['present-red'] = ICONS['section-gifts']
# Seasonal ones for aisles. Unlike the occasions' own, they're always painted.
for key, tile, name in (('seasonal-christmas', 'green', 'christmas'), ('seasonal-easter', 'purple', 'easter'), ('seasonal-halloween', 'purple', 'halloween'), ('flowers', 'pink', 'mothers-day'), ('cakes', 'pink', 'birthday')):
    ICONS[key] = (tile, lambda d, name=name: ic(name, d))
ICONS.update(AISLE_ICONS)


def main():
    out = """// Generated by tool/painted_drawings.py. Change the drawings there.
// ignore_for_file: lines_longer_than_80_chars

import 'dart:ui' show Color, Offset, Size;

import 'festive_art.dart';

/// Painted icons on a 52 by 52 tile, with the tile's light and dark colour.
const paintedIcons = <String, PaintedIcon>{
"""
    for key, (tile, draw) in ICONS.items():
        light, dark = TILES[tile]
        out += f"'{key}': PaintedIcon({drawing(draw)}, '{tile}', Color(0xff{light}), Color(0xff{dark})),\n"
    out += '};\n\n/// The padlock without its tile, and the present it keeps safe.\n'
    out += f'const padlockDrawing = {drawing(padlock, (52, 52))};\n'
    out += f'const noSpoilersDrawing = {drawing(no_spoilers, (92, 78))};\n'
    target = pathlib.Path(__file__).parent.parent / 'lib/app/painted_drawings.dart'
    target.write_text(out)


if __name__ == '__main__':
    main()
