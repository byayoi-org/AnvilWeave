/* Four horizontal bands per art cell. Wrap within this source tile, never
 * sample the backbuffer or a neighbouring sprite. A mask of zero disables
 * the effect. Tiny or unusually scaled sprites retain the static path. */
typedef struct { Rect src,dst; } WaterSlice;
static int water_slices(Rect src,Rect dst,unsigned phase,WaterSlice parts[8]){
    if(!phase || phase>8 || src.w<2 || src.h<4 || dst.w<2 || dst.h<4)return 0;
    int sx=(src.w+4)/8,dx=(dst.w+4)/8;
    if(!sx)sx=1;
    if(!dx)dx=1;
    unsigned wave=(phase-1+dst.x/dst.w+2*(dst.y/dst.h))&7;
    int n=0;
    for(int i=0;i<4;i++){
        int y=i*src.h/4,v=i*dst.h/4;
        Rect a={src.x,src.y+y,src.w,(i+1)*src.h/4-y};
        Rect b={dst.x,dst.y+v,dst.w,(i+1)*dst.h/4-v};
        unsigned p=(wave+2*i)&7;
        if(p!=0 && p!=4){
            Rect c=a,d=b;
            a.w-=sx; b.w-=dx; c.w=sx; d.w=dx;
            if(p<4){ c.x+=a.w; b.x+=dx; }
            else { a.x+=sx; d.x+=b.w; }
            parts[n++]=(WaterSlice){c,d};
        }
        parts[n++]=(WaterSlice){a,b};
    }
    return n;
}
