// fast copy of simcr2.py: fs rom sym frames seed mode V REACT AIM START CODE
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
// st rom sym tune(1..4) slots framesPerSlot  [trace]; poke: env P="lev,hi,lo,sty"
int main(int n,char**v){ FILE*f=fopen(v[1],"rb");fread(rom,1,32768,f);fclose(f); syms=calloc(1,1<<20);syms[0]='\n';f=fopen(v[2],"r");fread(syms+1,1,(1<<20)-2,f);fclose(f);
 int tune=atoi(v[3]),slots=atoi(v[4]),F=atoi(v[5]); if(n>6)tr=fopen(v[6],"w"); memset(sc,0x5a,128); show=1;
 int Main=S("MainLoop"),Hit=S("Hit"),Miss=S("Miss"),Pl=S("Playing"),BB=S("BBar"),BS=S("BStep"),PR=S("PendRow"),SL=S("StartLv"),B2=S("Batch2"),Of=S("ScOfs"),Sy=S("Style"),SD=S("SongSd"),SN=S("SongNo"),Start=S("Start"),SE=S("Sects"),TE=S("Tempo"),DG=S("Digs"),PE=S("Pend");
 if(getenv("P")){int a,b,c,d;sscanf(getenv("P"),"%d,%d,%d,%d",&a,&b,&c,&d); int o=6*4096; rom[o+(S("TuLev")&4095)+tune-1]=a;rom[o+(S("TuHi")&4095)+tune-1]=b;rom[o+(S("TuLo")&4095)+tune-1]=c;rom[o+(S("TuSty")&4095)+tune-1]=d;}
 pc=Start; int cur=-1,f0=0,pst=-1,bt=0,slot=0,miss=0; if(tune>0)sc[B2]=0x5a; pad=20;
 while(slot<=slots&&nl<200000){
  if(bank==1&&pc==Hit)printf("H %d %d.%d r%d k%d se%d f%d\n",slot,(signed char)Z(BB),Z(BS),Z(PR),Z(PE)&15,(signed char)Z(SE),nl-f0); else if(bank==1&&pc==Miss)miss++;
  else if(bank==0&&pc==Start&&nl>5){printf("RESTART %d\n",nl);return 1;}
  else if(bank==0&&pc==Main){ int p=Z(Pl);
   if(p!=pst){ if(p==1){ if(pst!=1)f0=nl; printf("S f%d slot%d st%02x tune%02x sc%d sty%d code %d %02X%02X tempo%d\n",nl,slot,sc[SL],sc[B2],sc[Of]/11,sc[Sy],Z(SN),sc[SD],sc[SD+1],Z(TE)); if(tr)fprintf(tr,"%lld S %d 0\n",cyc,slot);} else printf("P %d f%d\n",p,nl-f0); pst=p;}
   if(nl==10){btn=1;bt=nl;}
   if(tune>1){ if(nl==20){sc[B2]=tune-1;sc[SL]=19;Z(S("Score")+4)=0xC0;} if(nl==40||nl==300){btn=1;bt=nl;} if(nl<320){f0=nl;} if(nl==290){printf("RESULTS digits %d%d%d%d pl %d\n",sc[DG],sc[DG+1],sc[DG+2],sc[DG+3],p);} }
   static int last=-1; int key=Z(BB)==0&&Z(BS)==0&&p==1&&nl>320*(tune>1); if(key&&last!=slot&&!(sc[SL]&0x40)){last=slot;printf("N slot%d st%02x tune%02x sc%d sty%d code %d %02X%02X\n",slot,sc[SL],sc[B2],sc[Of]/11,sc[Sy],Z(SN),sc[SD],sc[SD+1]);}
   if(p==1&&nl-f0>F&&!btn){btn=1;bt=nl;slot++;f0=nl;pst=-2; printf("digits %d%d\n",sc[DG+2],sc[DG+3]); pad=20+(slot%3)*65;}
   if(btn&&nl>=bt+4)btn=0;
  }
  cyc=CY; CY+=step(); cyc=CY; if(wsync){ll q=CY%76;if(q)CY+=76-q;wsync=0;}
 }
 printf("END frames %d odd %d miss %d rates",nl,oddl,miss); for(int i=0;i<20;i++)printf("%d",(Z(S("Score")+i/4)>>(2*(i%4)))&3); printf(" pl %d\n",Z(Pl));}
