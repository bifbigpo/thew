# seated officer sprites, back/3-4 view, drawn on a layer then outlined
def hx(s): return tuple(int(s[i:i+2],16) for i in (1,3,5))
OUT=hx("#0b0a18")
def shade3(base):
    b=hx(base)
    lt=tuple(min(255,int(c*1.25+18)) for c in b); dk=tuple(int(c*0.62) for c in b)
    return lt,b,dk
def make_person(kind):
    L={}  # (x,y)->col, sprite coords, origin at seat centre (0,0), y up negative
    def put(x,y,c): L[(x,y)]=c
    def ell(cx,cy,rx,ry,cols,lightdir=(-1,-1)):
        lt,md,dk=cols
        for y in range(int(cy-ry)-1,int(cy+ry)+2):
            for x in range(int(cx-rx)-1,int(cx+rx)+2):
                nx=(x-cx)/rx; ny=(y-cy)/ry; d=nx*nx+ny*ny
                if d<=1.0:
                    l=-(nx*lightdir[0]+ny*lightdir[1])
                    put(x,y, lt if l>0.55 else (dk if l<-0.35 else md))
    if kind=="wire":
        shirt=shade3("#4f8ad8"); hair=shade3("#3a2418"); skin=shade3("#8a5a44"); pants=shade3("#3a62a0")
    else:
        shirt=shade3("#e6e2d4"); hair=shade3("#6e6a72"); skin=shade3("#c89070"); pants=shade3("#7a6248")
    chairc=shade3("#2c3048")
    shoe=shade3("#1e1a1a")
    # legs (lower legs below the seat, drawn first so the chair sits in front)
    def leg(x0,top,bot,lean=0):
        for y in range(top,bot):
            o=int(lean*(y-top)/max(1,bot-top))
            for x in range(x0+o,x0+o+4):
                c=pants[1]
                if x==x0+o: c=pants[0]
                if x==x0+o+3: c=pants[2]
                put(x,y,c)
        o=lean
        for x in range(x0+o-1,x0+o+5):
            put(x,bot,shoe[1]); put(x,bot+1,shoe[2])
        put(x0+o,bot,shoe[0])
    if kind=="wire":
        leg(-9,2,21,-1); leg(5,2,21,1)
    else:
        leg(-9,2,21,-2); leg(4,2,15,-3)   # right leg tucked back under the chair
    # thighs/hips spreading over the seat edge
    for x in range(-11,12):
        put(x,-1,pants[1] if x<6 else pants[2]); put(x,0,pants[2])
    # chair base
    for x in range(-8,9): put(x,22,chairc[2])
    for x in (-8,-7,7,8,-1,0): put(x,23,OUT)
    for y in range(4,22): put(0,y,chairc[1]); put(-1,y,chairc[2])
    for x in range(-9,10): put(x,1,chairc[1]); put(x,2,chairc[1]); put(x,3,chairc[2])
    for x in range(-8,9): put(x,0,chairc[0])
    # legs/thighs (seated, going away from us -> just a band) and torso
    for y in range(-30,0):
        t=(y+30)/30
        half=10-3*t if kind=="wire" else 10.5-2.5*t
        if kind=="wire": half-= 1 if y>-14 else 0  # hunch narrower waist
        for x in range(int(-half),int(half)+1):
            c=shirt[1]
            if x<-half+3: c=shirt[0]
            if x>half-3: c=shirt[2]
            if y<-27 and abs(x)<half-2: c=shirt[0]
            put(x,y,c)
    # back folds
    for y in range(-22,-6,3): put(2,y,shirt[2]); put(3,y+1,shirt[2])
    put(-2,-18,shirt[2]);put(-2,-17,shirt[2])
    # arms (upper arms down the sides)
    for y in range(-28,-14):
        put(-11,y,shirt[0]); put(-10,y,shirt[1])
        put(10,y,shirt[2]); put(11,y,shirt[2])
    if kind=="desk":
        # suspenders
        for y in range(-29,-1):
            o=int((y+29)/9)
            put(-5+o,y,hx("#7a2a30")); put(5-o,y,hx("#5a1a22"))
        # raised arm holding phone to ear (right side)
        for i in range(8): put(11+i//3,-28-i,shirt[2]); put(12+i//3,-28-i,shirt[1])
        for i in range(6): put(13-i//2,-36-i,shirt[1]); put(14-i//2,-36-i,shirt[2])
        put(11,-42,skin[1]);put(12,-42,skin[1]);put(11,-43,skin[0]);put(12,-41,skin[2])
        for y in range(-46,-39): put(10,y,hx("#14141c"))
    # neck
    for y in range(-34,-29):
        for x in range(-2,3): put(x,y,skin[2] if x>0 else skin[1])
    # head
    hy=-41
    ell(0,hy,5.5,6.5,skin)
    # ears
    put(-6,hy,skin[1]);put(-6,hy+1,skin[2]);put(6,hy,skin[2]);put(6,hy+1,skin[2])
    if kind=="wire":
        # hair covers back of head
        for (x,y),c in list(L.items()):
            if hy-7<=y<=hy+5 and abs(x)<=5:
                if c in skin: L[(x,y)]= hair[0] if (x<-1 and y<hy-2) else (hair[2] if x>2 else hair[1])
        # headphones band + cups
        for x in range(-6,7):
            yy=hy-6-int(1.2*(1-(x/6.5)**2)*2)
            put(x,yy,hx("#1a1c28")); put(x,yy+1,hx("#3a3e58") if x<0 else hx("#262a3c"))
        for cx in (-7,7):
            for y in range(hy-2,hy+3):
                put(cx,y,hx("#1a1c28")); put(cx+(1 if cx>0 else -1),y,hx("#2a2e44"))
            put(cx,hy-1,hx("#5a6088"))
        # cable down
        for y in range(hy+3,hy+12): put(8+(y-hy-3)//4,y,hx("#1a1c28"))
    else:
        # close-cropped grey hair, stippled
        for (x,y),c in list(L.items()):
            if hy-7<=y<=hy+5 and abs(x)<=5 and c in skin:
                base=hair[0] if (x<-1 and y<hy-2) else (hair[2] if x>2 else hair[1])
                if (x+y)%2==0 and base==hair[1]: base=skin[2]
                L[(x,y)]=base
    # chair backrest in front of lower torso
    for y in range(-15,0):
        for x in range(-7,8):
            c=chairc[1]
            if y==-15 or x==-7: c=chairc[0]
            if x==7 or y==-1: c=chairc[2]
            if (x+y)%2==0 and -6<x<6 and -14<y<-2: c=chairc[2] if c==chairc[1] else c  # mesh
            put(x,y,c)
    for y in range(-1,1): put(0,y,chairc[2])
    # outline
    for (x,y) in list(L.keys()):
        for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
            if (x+dx,y+dy) not in L: L[(x+dx,y+dy)]=OUT
    return L
def stamp(px,L,ox,oy,W,H):
    # outline written to dict last could overwrite; ensure body pixels kept
    for (x,y),c in L.items():
        X,Y=ox+x,oy+y
        if 0<=X<W and 0<=Y<H: px[X,Y]=c
