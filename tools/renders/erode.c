// Heightmap: ridged/warped fractal noise, then droplet erosion and thermal smoothing. gcc -O3
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>
static unsigned int hs(int x,int y,int s){unsigned h=x*374761393u+y*668265263u+s*2246822519u;h=(h^(h>>13))*1274126177u;return h^(h>>16);}
static float g(int x,int y,int s,float fx,float fy){float a=(hs(x,y,s)&0xffff)/65536.f*6.2831853f;return cosf(a)*fx+sinf(a)*fy;}
static float pn(float x,float y,int s){int X=floorf(x),Y=floorf(y);x-=X;y-=Y;float u=x*x*x*(x*(x*6-15)+10),v=y*y*y*(y*(y*6-15)+10);
 float a=g(X,Y,s,x,y),b=g(X+1,Y,s,x-1,y),c=g(X,Y+1,s,x,y-1),d=g(X+1,Y+1,s,x-1,y-1);return (a+(b-a)*u+(c-a)*v+(a-b-c+d)*u*v)*1.5f;}
static float fbm(float x,float y,int s,int o){float r=0,a=.5f;for(int i=0;i<o;i++){r+=a*pn(x,y,s+i);x=x*2.03f+17;y=y*2.03f-9;a*=.5f;}return r;}
static float ridged(float x,float y,int s,int o){float r=0,a=.5f,w=1;for(int i=0;i<o;i++){float n=1-fabsf(pn(x,y,s+i));n*=n;n*=w;w=n*2;if(w>1)w=1;r+=a*n;x=x*2.02f+31;y=y*2.02f+7;a*=.5f;}return r;}
int main(int c,char**v){int n=atoi(v[1]),seed=atoi(v[2]);int drops=atoi(v[3]);float freq=atof(v[4]);const char*out=v[5];
 float*h=malloc(4L*n*n);
 for(int y=0;y<n;y++)for(int x=0;x<n;x++){float X=x*freq/n,Y=y*freq/n;float wx=fbm(X*.7f,Y*.7f,seed+50,4),wy=fbm(X*.7f+9,Y*.7f+3,seed+60,4);
  float r=ridged(X+wx*.9f,Y+wy*.9f,seed,9);float m=.5f+.8f*fbm(X*.45f+4,Y*.45f,seed+80,3);if(m<.12f)m=.12f;h[y*n+x]=(r*.85f*m+.12f*fbm(X*3,Y*3,seed+90,5));}
 // brush
 int R=3;float bw[49];float sum=0;for(int j=-R;j<=R;j++)for(int i=-R;i<=R;i++){float d=R-sqrtf(i*i+j*j);if(d<0)d=0;bw[(j+R)*7+i+R]=d;sum+=d;}for(int i=0;i<49;i++)bw[i]/=sum;
 float S=n/8.f;for(long i=0;i<(long)n*n;i++)h[i]*=S;   // slopes in cells
 srand(seed);
 for(int d=0;d<drops;d++){float px=(rand()/(float)RAND_MAX)*(n-12)+5,py=(rand()/(float)RAND_MAX)*(n-12)+5,dx=0,dy=0,sp=1,w=1,sed=0;
  for(int l=0;l<90;l++){int X=px,Y=py;float u=px-X,t=py-Y;float*p=h+Y*n+X;float a=p[0],b=p[1],e=p[n],f=p[n+1];
   float gx=(b-a)*(1-t)+(f-e)*t,gy=(e-a)*(1-u)+(f-b)*u,H=a*(1-u)*(1-t)+b*u*(1-t)+e*(1-u)*t+f*u*t;
   dx=dx*.08f-gx*.92f;dy=dy*.08f-gy*.92f;float L=sqrtf(dx*dx+dy*dy);if(L<1e-6f)break;dx/=L;dy/=L;px+=dx;py+=dy;
   if(px<5||py<5||px>n-6||py>n-6)break;int X2=px,Y2=py;float u2=px-X2,t2=py-Y2;float*q=h+Y2*n+X2;
   float H2=q[0]*(1-u2)*(1-t2)+q[1]*u2*(1-t2)+q[n]*(1-u2)*t2+q[n+1]*u2*t2,dh=H2-H;
   float cap=fmaxf(-dh,.01f)*sp*w*5.f;
   if(sed>cap||dh>0){float dep=dh>0?fminf(dh,sed):(sed-cap)*.3f;sed-=dep;p[0]+=dep*(1-u)*(1-t);p[1]+=dep*u*(1-t);p[n]+=dep*(1-u)*t;p[n+1]+=dep*u*t;}
   else{float er=fminf((cap-sed)*.3f,-dh);for(int j=0;j<7;j++)for(int i=0;i<7;i++)h[(Y+j-R)*n+X+i-R]-=er*bw[j*7+i];sed+=er;}
   sp=sqrtf(fmaxf(0,sp*sp-dh*4.f));w*=.985f;}}
 for(long i=0;i<(long)n*n;i++)h[i]/=S;
 FILE*f=fopen(out,"wb");fwrite(h,4,(long)n*n,f);fclose(f);return 0;}
