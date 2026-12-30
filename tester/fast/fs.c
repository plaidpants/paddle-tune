// fast simulator for one player: fs rom sym frames seed mode V REACT AIM START CODE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
typedef unsigned char u8; typedef unsigned short u16; typedef long long ll;
u8 rom[32768],ram[128],sc[128]; int bank=0,wsync=0,vs=0,btn=0; ll cyc=0,CY=0,last=0,rel=0,timc=0; int timv=0; double pad=90; int nl=0,oddl=0,av1=0,av0=0,fl=0,pf=0,fr=0,vm[2][2]; double vs1[2][2],vs0[2][2],vn[2][2];
u8 rd(u16 a){
 if(a&0x1000){a&=0xfff; if(a>=0xff4&&a<=0xffb)bank=a-0xff4; if(a<0x80)return 0; if(a<0x100)return sc[a-0x80]; return rom[bank*4096+a];}
 if(a&0x80){ if(a&0x200){ if(a==0x284){ll e=cyc-1-timc; if(e<1)return timv; if(e<=timv*64)return timv-1-(e-1)/64; return (255-(e-timv*64-1))&255;}
   if(a==0x280)return btn?0x7f:0xff; if(a==0x282)return 0x3f; return 0xff;} return ram[a&0x7f];}
 if((a&15)==9)return (cyc/76-rel)>=176-60?0x80:0; if((a&15)==8)return (double)(cyc/76-rel)>=pad?0x80:0; return 0;}
extern FILE*tr; extern int show; void wr(u16 a,u8 v){
 if(a&0x1000){a&=0xfff; if(a>=0xff4&&a<=0xffb)bank=a-0xff4; if(a<0x80)sc[a]=v; return;}
 if(a&0x80){ if(a&0x200){if(a==0x296){timv=v;timc=cyc;} return;} ram[a&0x7f]=v; return;}
 if(tr&&show&&a>=0x15&&a<=0x1a)fprintf(tr,"%lld W %d %d\n",cyc,a,v); if(a==0x19)av0=v&15; if(a==0x1a)av1=v&15;
 if(a==2)wsync=1; else if(a==0){ if((v&2)&&!vs){int n=cyc/76-last; if(nl>2&&n!=262)oddl++; nl++; last=cyc/76;} vs=v&2;} else if(a==1&&!(v&128))rel=cyc/76;}
FILE*tr=0; int show=0,jumped=0; ll lF=0; u16 pc; u8 A,X,Y,SP=255,P=0x30; 
#define NZ(v) (P=(P&~0x82)|((v)&0x80)|((v)?0:2))
#define C_ (P&1)
void push(u8 v){wr(0x100+SP--,v);} u8 pop(){return rd(0x100+ ++SP);}
void adc(u8 m){ if(P&8){int l=(A&15)+(m&15)+C_,h=(A>>4)+(m>>4); if(l>9){l+=6;h++;} int bin=A+m+C_; P&=~0xC3; if(!(bin&255))P|=2; if(h&8)P|=0x80; if(~(A^m)&(A^(h<<4))&0x80)P|=0x40; if(h>9)h+=6; if(h>15)P|=1; A=(h<<4)|(l&15);}
 else {int t=A+m+C_; P&=~0x41; if(~(A^m)&(A^t)&0x80)P|=0x40; if(t>255)P|=1; A=t; NZ(A);} }
void sbc(u8 m){ if(P&8){int c=C_; int t=A-m-(1-c); int l=(A&15)-(m&15)-(1-c),h=(A>>4)-(m>>4); if(l<0){l-=6;h--;} if(h<0)h-=6; P&=~0xC3; if(!(t&255))P|=2; if(t&0x80)P|=0x80; if((A^m)&(A^t)&0x80)P|=0x40; if(t>=0)P|=1; A=(h<<4)|(l&15);} else adc(m^255);}
void cmp(u8 r,u8 m){int t=r-m; P=(P&~1)|(t>=0); NZ((u8)t);}
int step(){ u8 op=rd(pc++); u16 ea=0; int c=0,x=0; u8 t;
 #define IMM ea=pc++;
 #define ZP ea=rd(pc++);
 #define ZX ea=(u8)(rd(pc++)+X);
 #define ZY ea=(u8)(rd(pc++)+Y);
 #define AB ea=rd(pc)|rd(pc+1)<<8;pc+=2;
 #define AX AB {u16 b=ea;ea+=X;x=(b^ea)>>8?1:0;}
 #define AY AB {u16 b=ea;ea+=Y;x=(b^ea)>>8?1:0;}
 #define IX {u8 z=rd(pc++)+X;ea=rd(z)|rd((u8)(z+1))<<8;}
 #define IY {u8 z=rd(pc++);u16 b=rd(z)|rd((u8)(z+1))<<8;ea=b+Y;x=(b^ea)>>8?1:0;}
 #define R8(base,F) case base+9:IMM F return 2; case base+5:ZP F return 3; case base+0x15:ZX F return 4; case base+0xd:AB F return 4; case base+0x1d:AX F return 4+x; case base+0x19:AY F return 4+x; case base+1:IX F return 6; case base+0x11:IY F return 5+x;
 #define RMW(base,F) case base+6:ZP t=rd(ea); F wr(ea,t); return 5; case base+0x16:ZX t=rd(ea); F wr(ea,t); return 6; case base+0xe:AB t=rd(ea); F wr(ea,t); return 6; case base+0x1e:AX t=rd(ea); F wr(ea,t); return 7;
 #define BR(op,cond) case op:{signed char o=rd(pc++); if(cond){u16 n=pc+o;c=3+((n^pc)>>8?1:0);pc=n;return c;} return 2;}
 #define ASLt {P=(P&~1)|(t>>7);t<<=1;NZ(t);}
 #define LSRt {P=(P&~1)|(t&1);t>>=1;NZ(t);}
 #define ROLt {int o=C_;P=(P&~1)|(t>>7);t=t<<1|o;NZ(t);}
 #define RORt {int o=C_;P=(P&~1)|(t&1);t=t>>1|o<<7;NZ(t);}
 switch(op){
 R8(0x00,{A|=rd(ea);NZ(A);}) R8(0x20,{A&=rd(ea);NZ(A);}) R8(0x40,{A^=rd(ea);NZ(A);}) R8(0x60,adc(rd(ea));) R8(0xA0,{A=rd(ea);NZ(A);}) R8(0xC0,cmp(A,rd(ea));) R8(0xE0,sbc(rd(ea));)
 case 0x85:ZP wr(ea,A);return 3; case 0x95:ZX wr(ea,A);return 4; case 0x8d:AB wr(ea,A);return 4; case 0x9d:AX wr(ea,A);return 5; case 0x99:AY wr(ea,A);return 5; case 0x81:IX wr(ea,A);return 6; case 0x91:IY wr(ea,A);return 6;
 case 0x86:ZP wr(ea,X);return 3; case 0x96:ZY wr(ea,X);return 4; case 0x8e:AB wr(ea,X);return 4;
 case 0x84:ZP wr(ea,Y);return 3; case 0x94:ZX wr(ea,Y);return 4; case 0x8c:AB wr(ea,Y);return 4;
 #define LDXM {X=rd(ea);NZ(X);}
 #define LDYM {Y=rd(ea);NZ(Y);}
 case 0xa2:IMM LDXM return 2; case 0xa6:ZP LDXM return 3; case 0xb6:ZY LDXM return 4; case 0xae:AB LDXM return 4; case 0xbe:AY LDXM return 4+x;
 case 0xa0:IMM LDYM return 2; case 0xa4:ZP LDYM return 3; case 0xb4:ZX LDYM return 4; case 0xac:AB LDYM return 4; case 0xbc:AX LDYM return 4+x;
 RMW(0x00,ASLt) RMW(0x20,ROLt) RMW(0x40,LSRt) RMW(0x60,RORt) RMW(0xC0,{t--;NZ(t);}) RMW(0xE0,{t++;NZ(t);})
 case 0x0a:t=A;ASLt A=t;return 2; case 0x2a:t=A;ROLt A=t;return 2; case 0x4a:t=A;LSRt A=t;return 2; case 0x6a:t=A;RORt A=t;return 2;
 case 0xe0:IMM cmp(X,rd(ea));return 2; case 0xe4:ZP cmp(X,rd(ea));return 3; case 0xec:AB cmp(X,rd(ea));return 4;
 case 0xc0:IMM cmp(Y,rd(ea));return 2; case 0xc4:ZP cmp(Y,rd(ea));return 3; case 0xcc:AB cmp(Y,rd(ea));return 4;
 case 0x24:ZP t=rd(ea);P=(P&~0xC2)|(t&0xC0)|((A&t)?0:2);return 3; case 0x2c:AB t=rd(ea);P=(P&~0xC2)|(t&0xC0)|((A&t)?0:2);return 4;
 BR(0x10,!(P&0x80)) BR(0x30,P&0x80) BR(0x50,!(P&0x40)) BR(0x70,P&0x40) BR(0x90,!C_) BR(0xb0,C_) BR(0xd0,!(P&2)) BR(0xf0,P&2)
 case 0x4c:AB pc=ea;return 3; case 0x6c:AB pc=rd(ea)|rd((ea&0xff00)|((ea+1)&255))<<8;return 5;
 case 0x20:AB pc--;push(pc>>8);push(pc&255);pc=ea;return 6; case 0x60:pc=pop();pc|=pop()<<8;pc++;return 6;
 case 0x48:push(A);return 3; case 0x68:A=pop();NZ(A);return 4; case 0x08:push(P|0x30);return 3; case 0x28:P=pop()|0x30;return 4;
 case 0xaa:X=A;NZ(X);return 2; case 0x8a:A=X;NZ(A);return 2; case 0xa8:Y=A;NZ(Y);return 2; case 0x98:A=Y;NZ(A);return 2; case 0xba:X=SP;NZ(X);return 2; case 0x9a:SP=X;return 2;
 case 0xe8:X++;NZ(X);return 2; case 0xca:X--;NZ(X);return 2; case 0xc8:Y++;NZ(Y);return 2; case 0x88:Y--;NZ(Y);return 2;
 case 0x18:P&=~1;return 2; case 0x38:P|=1;return 2; case 0xd8:P&=~8;return 2; case 0xf8:P|=8;return 2; case 0x58:P&=~4;return 2; case 0x78:P|=4;return 2; case 0xb8:P&=~0x40;return 2; case 0xea:return 2; case 0xab:A=X=rd(pc++);NZ(A);return 2;
 } printf("BADOP %02x at %04x bank %d frame %d\n",op,pc-1,bank,nl); exit(1);}
char *syms; int S(const char*n){char b[64];sprintf(b,"\n%s ",n);char*p=strstr(syms,b);if(!p){printf("no sym %s\n",n);exit(1);}return strtol(p+strlen(b),0,16);}
double un(){return (rand()+1.0)/(RAND_MAX+2.0);} double gauss(double s){return s*sqrt(-2*log(un()))*cos(2*M_PI*un());}
#define Z(v) ram[(v)-128]
int main(int n,char**v){ FILE*f=fopen(v[1],"rb");fread(rom,1,32768,f);fclose(f); syms=calloc(1,1<<20);syms[0]='\n';f=fopen(v[2],"r");fread(syms+1,1,(1<<20)-2,f);fclose(f);
 int N=atoi(v[3]),seed=atoi(v[4]),human=v[5][0]=='h';double V=atof(v[6]);int REACT=atoi(v[7]);double AIM=atof(v[8]);int START=atoi(v[9]);int CODE=strtol(v[10],0,16);int quiet=n>11;srand(seed);memset(sc,0x5a,128);
 int Main=S("MainLoop"),Hit=S("Hit"),Miss=S("Miss"),ShowPic=S("ShowPic"),ShBar=S("ShBar"),Kind=S("Kind"),Dist=S("Dist"),Pl=S("Playing"),SN=S("SongNo"),DiagD=S("DiagD"),DiagRow=S("DiagRow"),DiagS=S("DiagS"),Arc=S("ArcMode"),Met=S("Meter"),Sc=S("Score"),Tim=S("Timer"),Sd=S("SongSd"),Start=S("Start");
 int hl=getenv("HL")!=0,BB=S("BBar"),BS=S("BStep"),PR=S("PendRow"),MA=S("MisAt"),vl=getenv("VL")!=0; if(getenv("TR"))tr=fopen(getenv("TR"),"w"); pc=Start; int done=0,hits=0,mis=0,since=0,has=0,h0=0,m0=0,minm=99,pst=-1; double aim=0,vel=0; int tgt=-1; ll lc=0;int ln=0; int f0=0;
 while(nl<N){
  if(bank==1&&pc==Hit){hits++; if(hl)printf("H %d.%d r%d\n",(signed char)Z(BB),Z(BS),Z(PR));} else if(bank==1&&pc==Miss)mis++;
  else if(bank==4&&pc==ShowPic&&!tr&&Z(ShBar)<111)Z(ShBar)=111; else if(bank==4&&pc==ShowPic&&tr){show=1; if(Z(ShBar)>112)return 0; if(cyc-lF>100)fprintf(tr,"%lld F %d %d %d\n",cyc,(signed char)Z(ShBar),(signed char)Z(ShBar+1),Z(ShBar+2)); lF=cyc; if(getenv("FROM")&&!jumped){jumped=1;Z(ShBar)=atoi(getenv("FROM"));sc[S("Rand")]=0x11;sc[S("Rand")+1]=0x22;} if(getenv("TO")&&(signed char)Z(ShBar)>=atoi(getenv("TO"))&&(signed char)Z(ShBar)<112)return 0;}
  else if(bank==0&&pc==Start&&nl>5){printf("RESTART frame %d\n",nl);return 1;}
  else if(bank==0&&pc==Main){
   btn=10+seed%50<=nl&&nl<14+seed%50; int p=Z(Pl);
   if(p==1&&!done){done=1;Z(SN)=START-1;Z(Pl)=3;Z(Tim)=0;sc[Sd]=CODE>>8;sc[Sd+1]=CODE&255;}
   if(p==1){int e=Z(Met); if(e<minm)minm=e;}
   if(p!=pst){ if(pst==1&&nl>40){ if(!quiet||p==4)printf("L%d code %02X%02X %s hit %d miss %d low %d frames %d",Z(SN)+1,sc[Sd],sc[Sd+1],p==4?"LOST":"ok",hits-h0,mis-m0,minm,nl-f0); if(p==4)printf(" score %02X%02X%02X odd %d total %d\n",Z(Sc+2),Z(Sc+1),Z(Sc),oddl,nl); else if(!quiet)printf(" score %02X%02X%02X\n",Z(Sc+2),Z(Sc+1),Z(Sc)); fflush(stdout); if(vl)for(int d=0;d<2;d++)for(int g=0;g<2;g++)if(vn[d][g])printf("V drum%d miss%d frames %.0f back %.2f max %d own %.2f flips %d\n",d,g,vn[d][g],vs1[d][g]/vn[d][g],vm[d][g],vs0[d][g]/vn[d][g],fl); if(p==4||getenv("ONE"))return 0;} if(p==1){h0=hits;m0=mis;minm=99;f0=nl;} pst=p;}
   if(vl&&p==1&&(signed char)Z(BB)>=0){int f=sc[MA]>>7,d=sc[S("DrumL")]>>6&1; vs1[d][f]+=av1; vn[d][f]++; vs0[d][f]+=av0; if(av1>vm[d][f])vm[d][f]=av1; if(f!=pf)fl++;pf=f; fr++;}
   int bd=9999,by=0;
   #define K15(i) (Z(Kind+i)&15)
   #define NXB(i) ((i)>=0&&(i)<11&&K15(i)==5&&Z(Dist+i)<=1)
   for(int i=0;i<11;i++){int raw=Z(Kind+i);int held=(raw&0x8f)==0x88&&!NXB(i-1)&&!NXB(i+1);int k=held?5:raw&15;int d=held?0:(signed char)Z(Dist+i); if(k&&k!=8&&k!=12&&d+(k<5?k:1)>0&&d<bd){bd=d;by=5+16*(10-i);}}
   {int d=(signed char)Z(DiagD); if(Z(DiagD)==128||Z(Arc)==3)d=200; else {int q=Z(Arc)==0?sc[DiagS]&3:0; while(d<0&&q){d++;q--;} if(d<0)d=200;} if(d<128&&d<bd){int i=Z(DiagRow)&15;bd=d;by=5+16*(10-i);}}
   if(!human){ if(bd<9999){double t=by+5-pad; if(t>V)t=V;if(t<-V)t=-V;pad+=t;} }
   else { int key=bd<9999?by:-1; if(key!=tgt){tgt=key;since=0;} since++; if(since==REACT&&key>=0){aim=by+5+gauss(AIM);has=1;}
    if(has){double w=(aim-pad)*.3; if(w>V)w=V;if(w<-V)w=-V; double q=w-vel; if(q>2.5)q=2.5;if(q<-2.5)q=-2.5; vel+=q; pad+=vel;} }
  }
  cyc=CY; CY+=step(); cyc=CY; if(nl!=ln){ln=nl;lc=CY;} if(CY-lc>76*3000){printf("HANG pc %04x bank %d frame %d\n",pc,bank,nl);return 1;}
  if(wsync){ll q=CY%76;if(q)CY+=76-q;wsync=0;}
 }
 printf("END L%d score %02X%02X%02X odd %d frames %d hit %d miss %d\n",Z(SN)+1,Z(Sc+2),Z(Sc+1),Z(Sc),oddl,nl,hits,mis);}
