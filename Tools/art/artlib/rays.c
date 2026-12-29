// occlusion: for n samples (pos,dir) returns the fraction of cosine-ish hemisphere rays that get away
#include <math.h>
#include <stdlib.h>
static int hit(const float*T,int nt,const float*o,const float*d){for(int i=0;i<nt;i++){const float*a=T+9*i;float e1[3],e2[3],s[3],h[3],q[3];for(int k=0;k<3;k++){e1[k]=a[3+k]-a[k];e2[k]=a[6+k]-a[k];s[k]=o[k]-a[k];}
h[0]=d[1]*e2[2]-d[2]*e2[1];h[1]=d[2]*e2[0]-d[0]*e2[2];h[2]=d[0]*e2[1]-d[1]*e2[0];float det=e1[0]*h[0]+e1[1]*h[1]+e1[2]*h[2];if(fabsf(det)<1e-9f)continue;float f=1/det,u=f*(s[0]*h[0]+s[1]*h[1]+s[2]*h[2]);if(u<0||u>1)continue;
q[0]=s[1]*e1[2]-s[2]*e1[1];q[1]=s[2]*e1[0]-s[0]*e1[2];q[2]=s[0]*e1[1]-s[1]*e1[0];float v=f*(d[0]*q[0]+d[1]*q[1]+d[2]*q[2]);if(v<0||u+v>1)continue;float t=f*(e2[0]*q[0]+e2[1]*q[1]+e2[2]*q[2]);if(t>1e-4f)return 1;}return 0;}
void occl(const float*T,int nt,const float*P,const float*N,int n,int rays,int ground,float*out){for(int i=0;i<n;i++){const float*nn=N+3*i;float o[3];for(int k=0;k<3;k++)o[k]=P[3*i+k]+nn[k]*0.004f;double g=0,w=0;for(int r=0;r<rays;r++){float z=1-2*(r+.5f)/rays,ph=2.399963f*r+i*.7f,s=sqrtf(1-z*z);float d[3]={s*cosf(ph),s*sinf(ph),z};float c=d[0]*nn[0]+d[1]*nn[1]+d[2]*nn[2];if(c<=0.02f)continue;w+=c;if(ground&&d[2]<0){g+=c*.35;continue;}if(!hit(T,nt,o,d))g+=c;}out[i]=w>0?g/w:0;}}
