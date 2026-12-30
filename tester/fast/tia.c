// tia trace out.raw : TIA sound from a trace of register writes, 31440 samples/s, 16 bit
#include <stdio.h>
#include <stdlib.h>
typedef unsigned char u8; int C[2],F[2],V[2],cn[2],mx[2],p4[2],p5[2],p9[2],o[2]; u8 b4[15]={1,1,0,1,1,1,0,0,0,0,1,0,1,0,0},b5[31]={0,0,1,0,1,1,0,0,1,1,1,1,1,0,0,0,1,1,0,1,1,1,0,1,0,1,0,0,0,0,1},d31[31]={0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,1}; u8 b9[511];
void upd(int i){int c=C[i]; int n; if(c==0||c==11){n=0;o[i]=1;} else {n=F[i]+1; if((c&12)==12&&c!=15)n*=3; if(c==15)n*=3;} if(n!=mx[i]){mx[i]=n; if(cn[i]==0||n==0)cn[i]=n; }}
int tick(int i){ if(cn[i]>1)cn[i]--; else if(cn[i]==1){ cn[i]=mx[i]; int c=C[i]; p5[i]=(p5[i]+1)%31;
  if(!(c&2)||(!(c&1)&&d31[p5[i]])||((c&1)&&b5[p5[i]])){ if(c&4)o[i]=!o[i]; else if(c&8){ if(c==8){p9[i]=(p9[i]+1)%511;o[i]=b9[p9[i]];} else o[i]=b5[p5[i]]; } else {p4[i]=(p4[i]+1)%15;o[i]=b4[p4[i]];} } } return o[i]*V[i];}
int main(int n,char**v){int r=0x1ff;for(int i=0;i<511;i++){b9[i]=r&1;int f=(r^(r>>4))&1;r=(r>>1)|(f<<8);} FILE*f=fopen(v[1],"r"),*g=fopen(v[2],"wb"); char b[99]; double t=0; long long c0=-1; while(fgets(b,99,f)){long long c;char k;int a,x;sscanf(b,"%lld %c %d %d",&c,&k,&a,&x); if(c0<0){c0=c;t=c;} while(t+38<=c){short s=(tick(0)+tick(1))*1000-6000; fwrite(&s,2,1,g); t+=38;} if(k=='W'){ if(a==0x15||a==0x16){C[a-0x15]=x&15;upd(a-0x15);} else if(a==0x17||a==0x18){F[a-0x17]=x&31;upd(a-0x17);} else V[a-0x19]=x&15; }} }
