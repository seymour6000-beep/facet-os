import numpy as np, sys
from PIL import Image
W,H=3440,1440
yy,xx=np.mgrid[0:H,0:W].astype('f4')
rng=np.random.default_rng(4)
def rgb(h): return np.array([int(h[i:i+2],16)/255 for i in (1,3,5)],'f4')
def brush(u,v,seed,fu=1/1.7,fv=1/900):
    r=np.random.default_rng(seed).random((1024,64)).astype('f4'); x,y=u*fu,v*fv; i,j=np.floor(x).astype(int),np.floor(y).astype(int); s,t=x-i,y-j; s=s*s*(3-2*s); t=t*t*(3-2*t)
    g=lambda a,b:r[(i+a)%1024,(j+b)%64]
    return (g(0,0)*(1-s)+g(1,0)*s)*(1-t)+(g(0,1)*(1-s)+g(1,1)*s)*t-.5
def sheet(im,d,near,far,reach,light,lip,sh,br,v,lipcol=(1,1,1),lw=1.5):
    """d>0 is on the sheet, in pixels from its edge"""
    near,far=rgb(near),rgb(far); t=1-np.exp(-np.clip(d,0,None)/reach); s=near+(far-near)*t[...,None]
    s=s*light[...,None]+(brush(d,v,int(reach))*br)[...,None]
    o=np.clip(-d,0,None); im=im*(1-sh*(np.exp(-o/18)*.45+np.exp(-o/120)*.55))[...,None]
    l=(np.exp(-((d-2.4)/lw)**2)*lip)[...,None]; s=s+(np.array(lipcol,'f4')-s)*l
    a=np.clip(d+.5,0,1)[...,None]; return im*(1-a)+s*a
def save(im,n): Image.fromarray(np.clip(im*255+rng.random(im.shape)*1.2,0,255).astype('u1')).save('/tmp/p/%s.jpg'%n,quality=94,subsampling=0)
def one():   # rings of dark titanium around a point off the corner, one ring of copper
    cx,cy=2650,1900; r=np.hypot(xx-cx,yy-cy); th=np.arctan2(yy-cy,xx-cx)
    im=np.ones((H,W,3),'f4')*rgb('#1b1c1f')
    an=lambda k: .62+.62*np.exp(-((th+2.25+.13*k)/.42)**2)+.30*np.exp(-((th+1.05-.05*k)/.3)**2)   # light round a turned disc
    im=im*an(0)[...,None]
    for k,(R,n,f,lp) in enumerate([(2650,'#3a3c41','#1f2124',.35),(2260,'#4a4c52','#232529',.5),(1900,'#2d2f33','#17181b',.4),(1560,'#e39a6c','#7a3a1c',.75),(1455,'#55585f','#26282c',.6),(1120,'#33353a','#141518',.45)]):
        im=sheet(im,R-r,n,f,300,an(k+1),lp,.75,.03,th*R,(1,.93,.87) if k==3 else (1,1,1))
    save(im,'one')
def two():   # upright plates of pale ceramic with rounded tops, standing one in front of another
    im=(rgb('#f1ece4')*(1-yy/H*.14)[...,None]).astype('f4')
    def d(x0,x1,top,r):
        cx,hw=(x0+x1)/2,(x1-x0)/2; qx=np.abs(xx-cx)-(hw-r); qy=(top+r)-yy
        return r-(np.hypot(np.clip(qx,0,None),np.clip(qy,0,None))+np.minimum(np.maximum(qx,qy),0))
    for x0,x1,top,n,f,lp in [(-400,700,330,'#f6f2ec','#e3ddd3',.9),(1900,3060,120,'#efe9df','#d9d1c4',.9),(500,1330,620,'#d98e62','#b9683e',.5),(2860,3900,470,'#fbf9f5','#e9e4db',1),(1120,2140,420,'#fcfaf7','#e8e3da',1),(2000,2540,760,'#3f5f62','#27474b',.35),(-200,420,830,'#fdfcfa','#ebe6de',1)]:
        D=d(x0,x1,top,min(330,(x1-x0)/2*.72)); li=1.02-.10*np.clip((yy-top)/1100,0,1)+.03*np.clip((xx-x0)/(x1-x0),0,1)*-1
        im=sheet(im,D,n,f,520,li,lp,.22,.006,yy,lw=2.2)
    save(im,'two')
def three():  # long waves of petrol metal, lit from the left, with one line of copper
    im=np.ones((H,W,3),'f4')*rgb('#9fd0d6')*(1.05-.35*yy/H)[...,None]
    li=1.06-.26*(xx/W)
    L=[(300,150,.00085,.3,'#d7ecee','#6fb4bf'),(480,190,.0010,1.5,'#57aab6','#1d6f7e'),(700,170,.0012,2.9,'#e5a07a','#a4532d'),(735,170,.0012,2.9,'#2b8c9b','#0c4954'),(930,150,.0011,4.4,'#1a6b79','#073741'),(1130,130,.0013,5.6,'#115562','#04252c')]
    for k,(y0,a,f,p,n,fa) in enumerate(L):
        c=y0+a*np.sin(xx*f+p)+a*.3*np.sin(xx*f*2.1+p*1.7); g=a*f*np.cos(xx*f+p)+a*.63*f*np.cos(xx*f*2.1+p*1.7)
        im=sheet(im,(yy-c)/np.sqrt(1+g*g),n,fa,230,li*(1-.25*g),.6,.5,.018,xx)
    save(im,'three')
for a in sys.argv[1:]: globals()[a]()
