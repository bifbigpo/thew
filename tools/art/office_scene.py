"""Draws the office hub (640x360) by code. Writes office_hub.png (with the
control strip mock-up) and office_bg.png (the room only, used by the game as
assets/office/office_bg.png). Run: python3 tools/art/office_scene.py"""
import random
from PIL import Image
W,H=640,360
STRIP=72
img=Image.new("RGB",(W,H))
px=img.load()
R=random.Random(7)
def hx(s): return tuple(int(s[i:i+2],16) for i in (1,3,5))
P={k:hx(v) for k,v in dict(
 sky0="#05061c",sky1="#0d0f3a",sky2="#1d1a5e",sky3="#3a2178",haze="#7a2a7e",
 b0="#0c1238",b1="#121e52",b2="#0f3050",bp="#231a4a",
 win="#7fe8ff",winw="#ffd166",winb="#2f7bff",winp="#ff7ad9",
 wall0="#14283a",wall1="#1c3a4e",wall2="#25506a",wall3="#2f6680",
 trim="#3a7a96",trim2="#5aa6c0",
 floor0="#1e1a2e",floor1="#2a2440",floor2="#3a3256",
 metal0="#28304a",metal1="#3c4a6e",metal2="#5c6f9a",metal3="#8ea6d2",
 wood0="#3a1e1c",wood1="#5e3222",wood2="#86502e",
 cork0="#7a4a26",cork1="#a8693a",cork2="#cc8a4e",
 paper="#f0ead6",paper2="#b8b09a",red="#ff3b4e",red2="#9e1430",
 amber="#ffb03a",amber2="#d0701a",glow="#fff0b0",
 scr0="#06343a",scr1="#16a08a",scr2="#6cffc8",
 skin0="#7a4a3a",skin1="#b47a5c",
 ui0="#07091c",ui1="#10163a",ui2="#1c2860",ui3="#2e3f8a",uil="#9ec2ff",uit="#e0ecff",uiacc="#3ff0ff",
 black="#04040c",light="#f4f8ff",lightdim="#a6b8e8",green="#3fe07a",
 neonp="#ff3fb4",neonp2="#ffb0e6",neonc="#3ff0ff",neonc2="#c8ffff",smoke="#8a94b4",ember="#ff5a1e",
).items()}
def rect(x0,y0,x1,y1,c):
    for y in range(max(0,y0),min(H,y1)):
        for x in range(max(0,x0),min(W,x1)): px[x,y]=c
def pt(x,y,c):
    if 0<=x<W and 0<=y<H: px[x,y]=c
def hline(x0,x1,y,c): rect(x0,y,x1,y+1,c)
def vline(x,y0,y1,c): rect(x,y0,x+1,y1,c)
def frame(x0,y0,x1,y1,c): hline(x0,x1,y0,c);hline(x0,x1,y1-1,c);vline(x0,y0,y1,c);vline(x1-1,y0,y1,c)
def dith(x0,y0,x1,y1,c,phase=0):
    for y in range(y0,y1):
        for x in range(x0,x1):
            if (x+y+phase)%2==0: pt(x,y,c)
def blend(a,b,t): return tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3))

# ---------- font 3x5 / 5x7 ----------
F5={ # 5x7
'A':["01110","10001","10001","11111","10001","10001","10001"],
'B':["11110","10001","10001","11110","10001","10001","11110"],
'C':["01111","10000","10000","10000","10000","10000","01111"],
'D':["11110","10001","10001","10001","10001","10001","11110"],
'E':["11111","10000","10000","11110","10000","10000","11111"],
'F':["11111","10000","10000","11110","10000","10000","10000"],
'G':["01111","10000","10000","10011","10001","10001","01111"],
'H':["10001","10001","10001","11111","10001","10001","10001"],
'I':["11111","00100","00100","00100","00100","00100","11111"],
'K':["10001","10010","10100","11000","10100","10010","10001"],
'L':["10000","10000","10000","10000","10000","10000","11111"],
'M':["10001","11011","10101","10101","10001","10001","10001"],
'N':["10001","11001","10101","10011","10001","10001","10001"],
'O':["01110","10001","10001","10001","10001","10001","01110"],
'P':["11110","10001","10001","11110","10000","10000","10000"],
'R':["11110","10001","10001","11110","10100","10010","10001"],
'S':["01111","10000","10000","01110","00001","00001","11110"],
'T':["11111","00100","00100","00100","00100","00100","00100"],
'U':["10001","10001","10001","10001","10001","10001","01110"],
'V':["10001","10001","10001","10001","10001","01010","00100"],
'W':["10001","10001","10001","10101","10101","10101","01010"],
'Y':["10001","10001","01010","00100","00100","00100","00100"],
'J':["00111","00010","00010","00010","00010","10010","01100"],
'Q':["01110","10001","10001","10001","10101","10010","01101"],
'X':["10001","10001","01010","00100","01010","10001","10001"],
'Z':["11111","00001","00010","00100","01000","10000","11111"],
'0':["01110","10011","10101","10101","10101","11001","01110"],
'1':["00100","01100","00100","00100","00100","00100","01110"],
'2':["01110","10001","00001","00110","01000","10000","11111"],
'3':["11110","00001","00001","01110","00001","00001","11110"],
'4':["00010","00110","01010","10010","11111","00010","00010"],
'5':["11111","10000","11110","00001","00001","10001","01110"],
'6':["01110","10000","10000","11110","10001","10001","01110"],
'7':["11111","00001","00010","00100","01000","01000","01000"],
'8':["01110","10001","10001","01110","10001","10001","01110"],
'9':["01110","10001","10001","01111","00001","00001","01110"],
'$':["00100","01111","10100","01110","00101","11110","00100"],
',':["00000","00000","00000","00000","00000","00100","01000"],
'.':["00000","00000","00000","00000","00000","00000","00100"],
':':["00000","00100","00000","00000","00000","00100","00000"],
'/':["00001","00010","00010","00100","01000","01000","10000"],
'-':["00000","00000","00000","01110","00000","00000","00000"],
' ':["00000"]*7,
}
def text(x,y,s,c,shadow=None):
    for ch in s:
        g=F5.get(ch.upper(),F5[' '])
        for j,row in enumerate(g):
            for i,b in enumerate(row):
                if b=='1':
                    if shadow: pt(x+i+1,y+j+1,shadow)
                    pt(x+i,y+j,c)
        x+=6
    return x
def tw(s): return len(s)*6-1

TOP=H-STRIP  # 288
# ---------- city behind windows (full background first) ----------
for y in range(TOP):
    t=y/TOP
    c=blend(P['sky0'],P['sky2'],min(1,t*1.3)**1.2)
    if t>0.45: c=blend(c,P['sky3'],min(1,(t-0.45)*2.2))
    if t>0.62: c=blend(c,P['haze'],min(0.8,(t-0.62)*2.5))
    for x in range(W): px[x,y]=c
# moon haze
for y in range(0,90):
    for x in range(430,560):
        d=((x-500)**2+(y-40)**2)**.5
        if d<14: pt(x,y,P['lightdim'] if d<12 else P['sky3'])
        elif d<40 and (x+y)%2==0 and R.random()<0.5*(1-d/40): pt(x,y,P['sky3'])
def skyline(base,hmin,hmax,col,litcol,dens,seed):
    r=random.Random(seed);x=0
    while x<W:
        w=r.randint(14,40);h=r.randint(hmin,hmax)
        rect(x,base-h,x+w,base,col)
        if r.random()<0.3: rect(x+w//2-1,base-h-r.randint(6,16),x+w//2+1,base-h,col)
        if r.random()<0.25: pt(x+w//2,base-h-17,P['red'])
        for wy in range(base-h+4,base-2,4):
            for wx in range(x+3,x+w-3,4):
                if r.random()<dens: rect(wx,wy,wx+2,wy+2,litcol if r.random()<0.85 else P['winw'])
        x+=w+r.randint(0,4)
skyline(200,40,140,P['bp'],P['winp'],0.12,1)
skyline(200,30,110,P['b1'],P['winb'],0.22,2)
skyline(200,20,80,P['b2'],P['win'],0.28,3)
# neon sign on a building seen through window 2 (vertical HOTEL sign) + horizontal BAR sign
def glowbox(x0,y0,x1,y1,c,r):
    for y in range(y0-r,y1+r):
        for x in range(x0-r,x1+r):
            dx=max(x0-x,0,x-x1+1);dy=max(y0-y,0,y-y1+1);d=(dx*dx+dy*dy)**.5
            if 0<d<=r and 0<=x<W and 0<=y<H: pt(x,y,blend(px[x,y],c,0.45*(1-d/r)))
# closer building (right pane of window 2) with rooftop neon sign
BX0,BX1,BT=446,532,150
rect(BX0,BT,BX1,200,P['b0']); hline(BX0,BX1,BT,P['b1'])
for wy in range(BT+5,198,5):
    for wx in range(BX0+4,BX1-4,6):
        if R.random()<0.3: rect(wx,wy,wx+3,wy+2,P['winw'] if R.random()<0.5 else P['winp'])
SX0,SY0=447,126; s_txt="ABIGOLD BEER"; SW=tw(s_txt)+8
# struts
for x in range(SX0+4,SX0+SW-2,10):
    vline(x,SY0+13,BT,P['metal1']); 
    for k in range(0,BT-SY0-13,2): pt(x+1,SY0+13+k,P['metal2'])
hline(SX0,SX0+SW,SY0+12,P['metal1'])
rect(SX0,SY0,SX0+SW,SY0+12,P['black'])
glowbox(SX0,SY0,SX0+SW,SY0+12,P['neonp'],12)
text(SX0+4,SY0+3,s_txt,P['neonp2'])
# soft outer pixel ring on letters
for y in range(SY0+2,SY0+11):
    for x in range(SX0+3,SX0+SW-3):
        if px[x,y]==P['black'] and any(px[x+dx,y+dy]==P['neonp2'] for dx,dy in((1,0),(-1,0),(0,1),(0,-1))): pt(x,y,P['neonp'])
# reflection on wet roof
for x in range(SX0,SX0+SW):
    if x%2==0: pt(x,BT+1,blend(px[x,BT+1],P['neonp'],0.5))
# rain
for i in range(500):
    x=R.randint(0,W);y=R.randint(0,TOP)
    for k in range(4): pt(x-k//2,y+k,blend(px[min(W-1,max(0,x-k//2)),min(H-1,y+k)],P['win'],0.35))

# ---------- room: wall with windows ----------
CEIL=22; FLOOR=246
WINS=[(150,60,330,170),(350,60,530,170)]
def inwin(x,y): return any(a<=x<b and c<=y<d for a,c,b,d in WINS)
for y in range(0,TOP):
    for x in range(W):
        if y<CEIL or y>=FLOOR or not inwin(x,y):
            if y<CEIL: c=P['wall0'] if y<CEIL-3 else P['trim']
            elif y>=FLOOR:
                yy=y-FLOOR
                c=P['floor1'] if (x//32+ (yy//10))%2==0 else P['floor0']
                if yy%10==0: c=P['floor2']
            else:
                c=P['wall1']
                if y>200: c=P['wall0']
                if y in (200,): c=P['trim']
                if y==201: c=P['wall2']
            px[x,y]=c
# subtle wall dither gradient near ceiling (light falloff)
dith(0,CEIL,W,CEIL+20,P['wall2'],0)
# window frames + blinds
for a,c,b,d in WINS:
    frame(a-3,c-3,b+3,d+3,P['metal1']);frame(a-2,c-2,b+2,d+2,P['metal2']);frame(a-1,c-1,b+1,d+1,P['metal0'])
    vline((a+b)//2,c,d,P['metal1']); vline((a+b)//2+1,c,d,P['metal0'])
    hline(a-6,b+6,d+3,P['trim2']); hline(a-6,b+6,d+4,P['metal1'])  # sill
    for y in range(c,c+34,3):  # half-raised blinds
        hline(a,b,y,P['metal2']); hline(a,b,y+1,P['metal1'])
    hline(a,b,c+34,P['metal3'])
    # glass glint
    for k in range(18): pt(a+8+k,c+60-k,blend(px[a+8+k,c+60-k],P['light'],0.25))
# ceiling lights: fluorescent pools
FL=hx("#d6fff0"); FL2=hx("#9ff0dc")
BAY=[[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]]
LIGHTS=(60,240,420,580)
for y in range(CEIL,TOP):
    for x in range(W):
        if CEIL<=y<FLOOR and inwin(x,y): continue
        best=0
        for lx in LIGHTS:
            d=y-CEIL; sp=30+d*0.55
            dx=abs(x-lx)/sp
            if dx>=1: continue
            v=(1-dx*dx)
            if y<FLOOR: v*=max(0,1-d/190)**1.2*0.6
            else: v*=0.30*(1-(y-FLOOR)/60)
            best=max(best,v)
        if best<=0: continue
        q=best*4+BAY[y%4][x%4]/16-0.5
        lvl=max(0,min(4,int(q+0.5)))
        if lvl: px[x,y]=blend(px[x,y],FL2,lvl*0.1)
for lx in LIGHTS:
    rect(lx-26,CEIL-1,lx+26,CEIL+4,P['metal1']); rect(lx-24,CEIL+1,lx+24,CEIL+4,FL)
    hline(lx-24,lx+24,CEIL+4,P['light']); hline(lx-20,lx+20,CEIL+5,blend(P['light'],P['wall1'],0.5))
    for k,a in ((1,0.5),(2,0.3),(3,0.15)):
        hline(lx-26-k,lx+26+k,CEIL-1-k,blend(px[lx,CEIL-1-k],FL,a))
    for xx in (lx-27,lx+26):
        for yy in range(CEIL,CEIL+5): pt(xx,yy,blend(px[xx,yy],FL,0.4))
# baseboard
rect(0,FLOOR-3,W,FLOOR,P['wall0']); hline(0,W,FLOOR-3,P['trim'])

for a,c,b,d in WINS:
    for y in range(FLOOR+6,TOP-4):
        off=(y-FLOOR)*1
        for x in range(a+off,b+off-20):
            if 0<=x<W and (x+y)%2==0: pt(x,y,blend(px[x,y],P['winb'],0.18))
for y in range(FLOOR+6,TOP-4):
    for x in range(440,520):
        if (x+y)%2==0: pt(x+(y-FLOOR),y,blend(px[min(W-1,x+(y-FLOOR)),y],P['neonp'],0.12))
# ---------- cork board (left wall) ----------
cx0,cy0,cx1,cy1=14,50,132,138
rect(cx0-3,cy0-3,cx1+3,cy1+3,P['wood1']); frame(cx0-3,cy0-3,cx1+3,cy1+3,P['wood0']); hline(cx0-3,cx1+3,cy0-3,P['wood2'])
for y in range(cy0,cy1):
    for x in range(cx0,cx1):
        n=R.random()
        px[x,y]=P['cork1'] if n<0.6 else (P['cork0'] if n<0.8 else P['cork2'])
cards=[(22,58,'p'),(58,56,'p'),(96,60,'p'),(30,96,'n'),(70,92,'p'),(104,100,'n'),(48,118,'n')]
centers=[]
for x,y,k in cards:
    w,h=(16,20) if k=='p' else (20,13)
    rect(x+1,y+1,x+w+1,y+h+1,P['cork0'])
    rect(x,y,x+w,y+h,P['paper'])
    if k=='p':
        rect(x+2,y+2,x+w-2,y+h-5,P['metal1']); rect(x+5,y+5,x+11,y+11,P['skin0']); rect(x+4,y+11,x+12,y+h-5,P['metal0'])
        hline(x+3,x+w-3,y+h-3,P['paper2'])
    else:
        for ly in range(y+3,y+h-2,3): hline(x+2,x+w-2-R.randint(0,6),ly,P['paper2'])
    pt(x+w//2,y+1,P['red']); centers.append((x+w//2,y+1))
def line(a,b,c):
    (x0,y0),(x1,y1)=a,b;n=max(abs(x1-x0),abs(y1-y0))
    for i in range(n+1): pt(round(x0+(x1-x0)*i/n),round(y0+(y1-y0)*i/n)+ (1 if 0<i<n and abs(i-n/2)<n/3 else 0),c)
for a,b in [(0,1),(1,2),(1,4),(0,3),(4,5),(3,6),(4,6)]: line(centers[a],centers[b],P['red'])
text(cx0+18,cy0-14,"CASE 01",P['lightdim'],P['black'])

# ---------- filing cabinets ----------
def cabinet(x,y,w,h,drawers):
    rect(x,y,x+w,y+h,P['metal1']); frame(x,y,x+w,y+h,P['metal0']); vline(x+1,y+1,y+h-1,P['metal2'])
    dh=(h-4)//drawers
    for i in range(drawers):
        dy=y+2+i*dh; frame(x+2,dy,x+w-2,dy+dh-1,P['metal0']); hline(x+3,x+w-3,dy+1,P['metal2'])
        rect(x+w//2-4,dy+4,x+w//2+4,dy+6,P['metal3']); rect(x+w//2-3,dy+dh//2+1,x+w//2+3,dy+dh//2+3,P['paper2'])
cabinet(560,168,34,78,4); cabinet(596,168,34,78,4)
# box + papers on cabinet
rect(566,152,590,168,P['wood2']); frame(566,152,590,168,P['wood0']); hline(566,590,156,P['wood1']); text(569,159,"EV",P['wood0'])
rect(600,164,622,168,P['paper']); rect(602,162,620,164,P['paper2'])

# ---------- boss door (right) ----------
# placed between window 2 and cabinets is too tight; put door at far left? use x 540? -> put on far right wall area above? skip; door left of cork
# ---------- desks ----------
def chair(x,y,flip=False):
    rect(x,y,x+14,y+4,P['metal0']); rect(x+(0 if not flip else 10),y-22,x+(4 if not flip else 14),y,P['metal0'])
    rect(x+(1 if not flip else 11),y-20,x+(3 if not flip else 13),y-2,P['metal1'])
    vline(x+7,y+4,y+14,P['metal1']); hline(x+1,x+14,y+14,P['metal0']); pt(x+1,y+15,P['black']); pt(x+13,y+15,P['black'])
def monitor(x,y,lit=True):
    rect(x,y,x+30,y+20,P['metal0']); rect(x+2,y+2,x+28,y+18,P['scr0'] if lit else P['black'])
    if lit:
        for ly in range(y+4,y+17,3): hline(x+4,x+4+R.randint(8,22),ly,P['scr1'])
        hline(x+4,x+12,y+4,P['scr2'])
        # glow on wall
    rect(x+13,y+20,x+17,y+24,P['metal1']); rect(x+9,y+24,x+21,y+26,P['metal1'])
def lamp(x,y):
    rect(x,y+18,x+10,y+20,P['metal0']); vline(x+3,y+6,y+18,P['metal1']); rect(x,y,x+12,y+6,P['amber2']); hline(x+1,x+11,y+5,P['glow'])
    for yy in range(y+6,y+22):
        sp=(yy-y)//2
        for xx in range(x+6-sp,x+6+sp):
            pt(xx,yy,blend(px[xx,yy],P['amber'],0.18))
def desk(x,w,y=206):
    rect(x,y,x+w,y+5,P['wood2']); hline(x,x+w,y,P['cork2']); rect(x,y+5,x+w,y+7,P['wood0'])
    rect(x+2,y+7,x+6,FLOOR+4,P['wood1']); rect(x+w-24,y+7,x+w-2,FLOOR+2,P['wood1']); frame(x+w-24,y+7,x+w-2,FLOOR+2,P['wood0'])
    hline(x+w-20,x+w-6,y+16,P['wood2']); hline(x+w-20,x+w-6,y+28,P['wood2'])
    rect(x,FLOOR+2,x+w,FLOOR+5,P['floor0'])  # shadow
# desk 1: wire station
desk(150,120); monitor(160,182); monitor(194,182)
# headphones + reel recorder
rect(232,196,262,206,P['metal1']); frame(232,196,262,206,P['metal0'])
for cx in (240,254):
    for a in range(-3,4):
        for b in range(-3,4):
            if a*a+b*b<=9: pt(cx+a,200+b,P['metal3'] if a*a+b*b>4 else P['black'])
rect(236,203,258,205,P['green']); pt(237,198,P['red'])
for i in range(8): pt(170+i,175-int((i-4)**2/3),P['metal2'])
# desk 2: detective desk with lamp, paper stacks, mug
desk(350,130); monitor(420,182,lit=False); lamp(362,186)
# badge screensaver
rect(422,184,448,200,hx("#0a1a4a")); dith(422,184,448,200,hx("#10246a"),0)
GOLD=hx("#ffcf4a"); GOLD2=hx("#c48a1a"); GOLDH=hx("#fff2a8")
badge=["...ooooooo...","..oGGGGGGGo..","oGGGGGGGGGGGo","oGGGGGsGGGGGo",".oGGGGsssGGo.",".oGGsssssssGo","..oGGGsssGGo.","..oGGssGssGo.","...oGsGGGsGo.","...oGGGGGGo..","....oGGGGo...",".....oGGo....","......oo....."]
bx0,by0=429,185
for j,row in enumerate(badge):
    for i,c in enumerate(row):
        if c=='o': pt(bx0+i,by0+j,GOLD2)
        elif c=='G': pt(bx0+i,by0+j,GOLD)
        elif c=='s': pt(bx0+i,by0+j,hx("#3a5ad0"))
pt(bx0+4,by0+2,GOLDH);pt(bx0+3,by0+3,GOLDH);pt(bx0+5,by0+2,GOLDH)
# screen glow on wall
for y in range(172,206):
    for x in range(410,460):
        d=((x-435)**2+((y-192)*1.4)**2)**.5
        if d<26 and not (420<=x<450 and 182<=y<208) and y<206: pt(x,y,blend(px[x,y],hx("#3a5ad0"),0.32*(1-d/26)))
rect(388,200,410,206,P['paper']); rect(390,198,408,200,P['paper2']); rect(389,196,407,198,P['paper'])
rect(458,198,465,206,P['paper2']); frame(458,198,465,206,P['metal1']); pt(466,201,P['paper2']); pt(466,202,P['paper2'])
rect(468,203,480,206,P['metal2']); hline(469,479,203,P['metal3']); hline(468,480,205,P['metal1'])
hline(472,484,202,P['paper']); pt(484,202,P['ember']); pt(485,202,P['amber']); pt(483,202,P['smoke'])
sm=[(485,200),(486,198),(486,196),(485,194),(484,192),(484,190),(485,188),(486,186),(487,184),(487,182),(486,180),(485,177),(486,174)]
for i,(x,y) in enumerate(sm):
    pt(x,y,blend(px[x,y],P['smoke'],0.95-i*0.04))
    if i%3==1: pt(x+1,y,blend(px[x+1,y],P['smoke'],0.4))
# phone on desk 1
rect(152,200,164,206,P['black']); rect(153,198,163,200,P['metal0'])

# ---------- coffee + water cooler near left ----------
rect(20,190,48,246,P['metal0']); frame(20,190,48,246,P['black']); rect(22,192,46,200,P['metal1'])
rect(25,172,43,190,P['winb']); frame(25,172,43,190,P['metal1']); dith(26,173,42,182,P['win'],0); rect(31,168,37,172,P['metal2'])
rect(54,198,84,206,P['wood2']); rect(56,206,82,246,P['wood1']); frame(56,206,82,246,P['wood0'])
rect(60,186,74,198,P['metal0']); rect(62,190,72,198,P['red2']); rect(76,192,81,198,P['paper'])
# door to boss office
dx=96
rect(dx,150,dx+40,FLOOR,P['wood1']); frame(dx-2,148,dx+42,FLOOR,P['trim']); frame(dx,150,dx+40,FLOOR,P['wood0'])
rect(dx+6,156,dx+34,184,P['winb']); dith(dx+6,156,dx+34,184,P['sky2'],1); frame(dx+6,156,dx+34,184,P['wood0'])
text(dx+8,166,"LT",P['paper'],P['wood0'])
rect(dx+33,204,dx+37,207,P['metal3'])
# move cork board so door doesn't overlap: cork is y56..150 at x 14..132 -> door top at 148 under it; fine

# ---------- people ----------
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from people import make_person, stamp
stamp(px,make_person('wire'),212,224,W,H)
stamp(px,make_person('desk'),400,224,W,H)

# monitor glow on faces / wall
for (gx,gy) in [(175,192),(209,192)]:
    for y in range(gy-14,gy+14):
        for x in range(gx-22,gx+22):
            if (x+y)%3==0 and R.random()<0.25 and not inwin(x,y) and px[x,y] in (P['wall1'],P['wall0']): pt(x,y,P['scr0'])

# ---------- UI strip ----------
rect(0,TOP,W,H,P['ui0']); hline(0,W,TOP,P['uiacc']); hline(0,W,TOP+1,P['ui3']); hline(0,W,TOP+2,P['ui1'])
# left status block
rect(6,TOP+8,128,H-6,P['ui1']); frame(6,TOP+8,128,H-6,P['ui3'])
text(12,TOP+14,"WEEK 3",P['uit'],P['black']); text(12,TOP+26,"$41,200",P['green'],P['black']); text(12,TOP+38,"HEAT 12",P['amber'],P['black']); 
buttons=["OFFICE","BOARD","WIRE","STAFF","FILES","BOSS"]
bx=136; bw=64
for i,b in enumerate(buttons):
    x0=bx+i*(bw+4); sel=(i==0)
    rect(x0,TOP+8,x0+bw,H-6,P['ui2'] if sel else P['ui1'])
    frame(x0,TOP+8,x0+bw,H-6,P['uiacc'] if sel else P['ui3'])
    if sel: hline(x0+1,x0+bw-1,TOP+9,P['uil'])
    # icon
    ix=x0+bw//2-8; iy=TOP+16
    if b=="OFFICE":
        rect(ix,iy+4,ix+16,iy+12,P['wall2']); rect(ix+2,iy+5,ix+8,iy+9,P['winb']); rect(ix+10,iy+5,ix+14,iy+9,P['winb']); rect(ix,iy+10,ix+16,iy+11,P['wood2']); rect(ix+3,iy,ix+13,iy+4,P['wall3']); pt(ix+8,iy+2,P['neonp'])
    elif b=="BOARD":
        rect(ix,iy,ix+16,iy+12,P['cork1']); frame(ix,iy,ix+16,iy+12,P['wood0']); rect(ix+2,iy+2,ix+6,iy+6,P['paper']); rect(ix+10,iy+5,ix+14,iy+9,P['paper']); line((ix+4,iy+2),(ix+12,iy+5),P['red'])
    elif b=="WIRE":
        for a in range(-6,7):
            yy=iy+6-int((36-a*a)**.5)
            pt(ix+8+a,yy,P['metal3'])
        rect(ix+1,iy+5,ix+5,iy+12,P['metal3']); rect(ix+11,iy+5,ix+15,iy+12,P['metal3'])
    elif b=="STAFF":
        for k,o in enumerate((0,8)):
            rect(ix+o+1,iy,ix+o+7,iy+5,P['skin1']); rect(ix+o,iy+6,ix+o+8,iy+12,P['metal3'] if k else P['uil'])
    elif b=="FILES":
        rect(ix+1,iy+2,ix+15,iy+12,P['amber2']); rect(ix+1,iy,ix+7,iy+2,P['amber2']); rect(ix+2,iy+4,ix+14,iy+12,P['amber']); hline(ix+4,ix+12,iy+7,P['amber2'])
    elif b=="BOSS":
        rect(ix+2,iy,ix+14,iy+12,P['wood1']); frame(ix+2,iy,ix+14,iy+12,P['wood0']); rect(ix+4,iy+2,ix+12,iy+6,P['winb']); pt(ix+12,iy+8,P['metal3'])
    text(x0+(bw-tw(b))//2,TOP+38,b,P['uit'] if sel else P['lightdim'],P['black'])
    text(x0+(bw-tw(str(i+1)))//2,TOP+52,str(i+1),P['ui3'])
# end week button
ex0=bx+len(buttons)*(bw+4); ex1=W-6
rect(ex0,TOP+8,ex1,H-6,P['red2']); frame(ex0,TOP+8,ex1,H-6,P['red']); hline(ex0+1,ex1-1,TOP+9,P['red'])
s="END";text(ex0+(ex1-ex0-tw(s))//2,TOP+22,s,P['light'],P['black']); s="WEEK";text(ex0+(ex1-ex0-tw(s))//2,TOP+34,s,P['light'],P['black'])
img.save("office_hub.png")
img.crop((0,0,W,TOP)).save("office_bg.png")  # assets/office/office_bg.png
print(ex0, ex1-ex0)
