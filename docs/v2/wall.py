# Vertex 2 "Ridgeline" wallpaper: dark navy sky, faceted blue-violet ridges, soft glow.
import cairocffi as cairo, random, math, sys, cv2, numpy as np
W,H = int(sys.argv[1]), int(sys.argv[2]); out=sys.argv[3]
random.seed(7)
s = cairo.ImageSurface(cairo.FORMAT_RGB24, W, H); c = cairo.Context(s)
g = cairo.LinearGradient(0,0,0,H); g.add_color_stop_rgb(0,0.02,0.03,0.08); g.add_color_stop_rgb(0.6,0.05,0.06,0.17); g.add_color_stop_rgb(1,0.03,0.03,0.09)
c.set_source(g); c.paint()
def glow(x,y,r,col,a):
    rg=cairo.RadialGradient(x,y,0,x,y,r); rg.add_color_stop_rgba(0,*col,a); rg.add_color_stop_rgba(1,*col,0)
    c.set_source(rg); c.paint()
glow(W*0.30,H*0.55,H*0.9,(0.36,0.55,1.0),0.28)
glow(W*0.72,H*0.40,H*0.9,(0.55,0.36,0.96),0.30)
blue=np.array([0.36,0.55,1.0]); vio=np.array([0.55,0.36,0.96])
layers=[(0.50,0.13,0.55,0.9),(0.62,0.10,0.40,0.75),(0.76,0.08,0.26,0.6),(0.90,0.06,0.14,0.45)]
for li,(base,amp,light,step) in enumerate(layers):
    n=int(10+li*4); xs=[W*i/n for i in range(n+1)]
    ys=[]
    for i,x in enumerate(xs):
        peak = math.exp(-((x/W-0.5)**2)/0.03)  # big chevron in the middle
        ys.append(H*(base - amp*peak*1.6 - (amp*0.5)*random.random()) if i%2==0 else H*(base+amp*0.15*random.random()- amp*peak*0.9))
    for i in range(n):
        x0,x1=xs[i],xs[i+1]; y0,y1=ys[i],ys[i+1]
        apex=(x0,y0) if y0<y1 else (x1,y1)
        for k,(pa,pb) in enumerate([((x0,y0),(x1,y1))]):
            t=(x0+x1)/2/W; col=blue*(1-t)+vio*t
            # left-lit / right-shadow facets
            c.move_to(x0,y0); c.line_to(x1,y1); c.line_to(x1,H); c.line_to(x0,H); c.close_path()
            lg=cairo.LinearGradient(0,min(y0,y1),0,H)
            shade = light*(1.0 if y1>y0 else 0.7)
            lg.add_color_stop_rgb(0,*(col*shade+0.02)); lg.add_color_stop_rgb(1,0.03,0.035,0.09)
            c.set_source(lg); c.fill()
            mx=(x0+x1)/2; c.move_to(apex[0],apex[1]); c.line_to(mx,H*(base+0.2)); c.set_source_rgba(*col,0.10*step); c.set_line_width(2); c.stroke()
        c.move_to(x0,y0); c.line_to(x1,y1); c.set_source_rgba(*(col*0.6+0.4),0.35*step); c.set_line_width(2); c.stroke()
# faint stars
for _ in range(int(W*H/9000)):
    x,y=random.random()*W,random.random()*H*0.45; c.arc(x,y,random.random()*1.2+0.3,0,6.3); c.set_source_rgba(0.8,0.85,1,random.random()*0.35); c.fill()
s.write_to_png('/tmp/_w.png')
im=cv2.imread('/tmp/_w.png'); noise=(np.random.default_rng(1).normal(0,3,im.shape)).astype(np.int16)
im=np.clip(im.astype(np.int16)+noise,0,255).astype(np.uint8); cv2.imwrite(out,im)
