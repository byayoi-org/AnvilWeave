/* Format 10. A previously invalid width in 0x8001..0x83ff selects an
 * affine cell, the height word indexes a slot-local table. No pointers
 * are passed by the caller. All retained data is protected by gate. */
#include <math.h>
typedef struct {
    uint8_t w,h;
    uint16_t px,py;
    int16_t x,y,angle;
    uint16_t scale,cell_h;
} Warp;
_Static_assert(sizeof(Warp)==16,"warp packet ABI");
enum { WARP_RGBA=0x16762004, WARP_SIDE=2048, WARP_BUCKETS=65536 };
static Surface *(*to_rgba)(Surface *,uint32_t,uint32_t);
static void *(*make_texture)(void *,uint32_t,int,int,int);
static int (*update_texture)(void *,const Rect *,const void *,int);
typedef struct {
    Warp *rows;
    size_t length;
    Surface *rgba;
    uint64_t last_use;
} WarpBank;
static WarpBank banks[SLOTS];
typedef struct {
    Warp pose;
    uint16_t index,width,slot,x,y;
} WarpCell;
static struct {
    void *gpu;
    uint32_t *pixels;
    int side,allocated,opacity,retired;
    int used,x,y,row_h;
    uint64_t slots,last_use;
    uint16_t lookup[WARP_BUCKETS];
    WarpCell cells[LIMIT];
} plane;
static uint16_t warp_ids[LIMIT];
static uint64_t warp_hits,warp_samples,warp_updates,warp_evictions;
static int is_warp(Tile t){return t.w>32768 && t.w<33792;}
static int valid_warp(Warp p){
    return p.w && p.w<=8 && p.h && p.h<=8 && p.px<=p.w*16 && p.py<=p.h*16 &&
        p.angle>=-180 && p.angle<=180 && p.scale>=25 && p.scale<=200 &&
        p.cell_h && p.cell_h<=1023;
}
static const Warp *warp_spec(Tile t){
    if(t.slot>=SLOTS || !t.h || t.h>banks[t.slot].length)return NULL;
    const Warp *p=&banks[t.slot].rows[t.h-1];
    Sheet s=sheet[t.slot];
    if(!s.image || t.index%s.cols+p->w>s.cols || t.index/s.cols+p->h>s.rows)return NULL;
    return p;
}
static void reset_plane(void){
    plane.used=plane.x=plane.y=plane.row_h=0;
    plane.slots=0;
    memset(plane.lookup,0,sizeof plane.lookup);
}
static void discard_plane(int live){
    if(plane.gpu){
        if(live)destroy(plane.gpu);
        ++warp_evictions;
    }
    free(plane.pixels);
    plane.gpu=NULL;plane.pixels=NULL;
    plane.side=plane.allocated=plane.retired=0;
    if(plane.used)reset_plane();
}
static void forget_warps(int slot){
    WarpBank *b=&banks[slot];
    free(b->rows);
    if(b->rgba)release(b->rgba);
    *b=(WarpBank){0};
    if(plane.slots&(UINT64_C(1)<<slot))plane.retired=1;
}
static void maintain_warps(int idle){
    if(plane.retired || (plane.gpu && frames-plane.last_use>(uint64_t)idle))discard_plane(1);
    for(int i=0;i<SLOTS;i++){
        WarpBank *b=&banks[i];
        if(b->rgba && frames-b->last_use>(uint64_t)idle){
            release(b->rgba);b->rgba=NULL;
        }
    }
}
static const char *replace_warps(int slot,const char *data,size_t n){
    WarpBank *b=&banks[slot];
    if(n%sizeof(Warp) || n>sizeof(Warp)*LIMIT || (n && (!data || !sheet[slot].image)))return "warp_table";
    if(n==b->length*sizeof(Warp) && (!n || !memcmp(data,b->rows,n)))return NULL;
    Warp *next=NULL;
    if(n){
        next=malloc(n);
        if(!next)return "warp_capacity";
        memcpy(next,data,n);
        for(size_t i=0;i<n/sizeof(Warp);i++)
            if(!valid_warp(next[i])){free(next);return "warp_table";}
    }
    /* Cached pixels use descriptor values, not indices. Reordering a
     * table invalidates a queued packet but never evicts valid pixels. */
    count=0;
    free(b->rows);b->rows=next;b->length=n/sizeof(Warp);
    return NULL;
}
static int warps(LState *L){
    int64_t slot=integer(L,1);
    if(slot<0 || slot>=SLOTS || (value_type && value_type(L,2)!=4)){
        text(L,"warp_table");return 1;
    }
    size_t n=0;
    const char *data=bytes(L,2,&n);
    AcquireSRWLockExclusive(&gate);
    const char *err=replace_warps((int)slot,data,n);
    ReleaseSRWLockExclusive(&gate);
    if(err){text(L,err);return 1;}
    return 0;
}
static int warp_stats(LState *L){
    char out[224];
    AcquireSRWLockShared(&gate);
    size_t rows=0,source=0;
    for(int i=0;i<SLOTS;i++){
        rows+=banks[i].length;
        Surface *s=banks[i].rgba;
        if(s)source+=(size_t)s->w*s->h;
    }
    snprintf(out,sizeof out,"%d %d %llu %llu %llu %llu %zu %zu %d",
        plane.used,plane.allocated*plane.allocated,(unsigned long long)warp_hits,
        (unsigned long long)warp_samples,(unsigned long long)warp_updates,
        (unsigned long long)warp_evictions,rows,source,WARP_SIDE*WARP_SIDE);
    ReleaseSRWLockShared(&gate);
    text(L,out);
    return 1;
}

/* Pixel centres are in map cells. Invert the whole sprite transform
 * before testing atlas bounds. Pixel aspect ratio is applied at the end,
 * keeping adjacent cells seamless even for an 8x12 font. */
static void sample_cell(const WarpCell *cell,Sheet s,const Surface *rgba,
                        uint32_t *dst,int stride){
    const Warp p=cell->pose;
    const double radians=p.angle*(3.14159265358979323846/180.0);
    const double co=cos(radians)*100.0/p.scale,si=sin(radians)*100.0/p.scale;
    const int w=cell->width,h=p.cell_h;
    const int ox=(cell->index%s.cols)*s.w,oy=(cell->index/s.cols)*s.h;
    const int sw=p.w*s.w,sh=p.h*s.h;
    const uint8_t *base=(const uint8_t *)rgba->pixels+oy*rgba->pitch+ox*4;
    for(int j=0;j<h;j++){
        const double uy=(j+0.5)/h-p.y/16.0;
        for(int i=0;i<w;i++){
            const double ux=(i+0.5)/w-p.x/16.0;
            /* Pin exact boundaries to the sample on the right or below. */
            const double x=((ux*co+uy*si)+p.px/16.0)*s.w+1e-9;
            const double y=((uy*co-ux*si)+p.py/16.0)*s.h+1e-9;
            uint32_t pixel=0;
            if(x>=0 && x<sw && y>=0 && y<sh)
                memcpy(&pixel,base+(int)y*rgba->pitch+(int)x*4,4);
            dst[j*stride+i]=pixel;
        }
    }
}

/* Bounded hash probing. Even with hostile collisions the cost is linear
 * in the visible commands. A collision may use an uncached entry. */
static int plan_warps(int n){
    for(int i=0;i<n;i++){
        const Tile t=commands[i];
        if(!is_warp(t))continue;
        const Warp *p=warp_spec(t);
        if(!p)return -1;
        const int w=t.w&1023,h=p->cell_h;
        uint32_t hash=((uint32_t)t.slot*65536u+t.index)*65537u+w;
        for(size_t k=0;k<sizeof(*p);k++)hash=(hash^((const uint8_t*)p)[k])*16777619u;
        int slot=-1,id=-1;
        uint32_t pos=(hash^(hash>>16))&(WARP_BUCKETS-1);
        for(int probe=0;probe<16;probe++,pos=(pos+1)&(WARP_BUCKETS-1)){
            int hit=plane.lookup[pos]-1;
            if(hit<0){slot=(int)pos;break;}
            const WarpCell *c=&plane.cells[hit];
            if(c->slot==t.slot && c->index==t.index && c->width==w && !memcmp(&c->pose,p,sizeof *p)){
                id=hit;break;
            }
        }
        if(id<0){
            if(w>plane.side || plane.used==LIMIT)return 0;
            if(plane.x+w>plane.side){plane.x=0;plane.y+=plane.row_h;plane.row_h=0;}
            if(plane.y+h>plane.side)return 0;
            id=plane.used++;
            plane.cells[id]=(WarpCell){*p,t.index,(uint16_t)w,t.slot,(uint16_t)plane.x,(uint16_t)plane.y};
            plane.x+=w;
            if(h>plane.row_h)plane.row_h=h;
            plane.slots|=UINT64_C(1)<<t.slot;
            if(slot>=0)plane.lookup[slot]=(uint16_t)(id+1);
        }
        warp_ids[i]=(uint16_t)id;
    }
    return 1;
}
static const char *prepare_warps(void *renderer,int n,int total){
    if(!total)return NULL;
    if(!plane.side)plane.side=128;
    int start=plane.used;
    for(;;){
        int ok=plan_warps(n);
        if(ok>0)break;
        reset_plane();
        if(ok<0)return "warp_table";
        if(!start){
            if(plane.side==WARP_SIDE)return "warp_capacity";
            plane.side*=2;
        }
        start=0;
    }
    plane.last_use=frames;
    if(plane.allocated!=plane.side){
        if(plane.gpu){destroy(plane.gpu);++warp_evictions;}
        free(plane.pixels);
        plane.allocated=plane.side;
        plane.pixels=calloc((size_t)plane.side*plane.side,4);
        plane.gpu=make_texture(renderer,WARP_RGBA,0,plane.side,plane.side);
        plane.opacity=-1;
        if(!plane.pixels || !plane.gpu || nearest(plane.gpu,0) || blend(plane.gpu,1)){
            discard_plane(1);return "warp_texture";
        }
    }
    warp_hits+=total-(plane.used-start);
    if(start==plane.used)return NULL;
    int lo=plane.side,hi=0,left=plane.side,right=0;
    for(int i=start;i<plane.used;i++){
        const WarpCell *c=&plane.cells[i];
        if(c->y<lo)lo=c->y;
        if(c->y+c->pose.cell_h>hi)hi=c->y+c->pose.cell_h;
        if(c->x<left)left=c->x;
        if(c->x+c->width>right)right=c->x+c->width;
        WarpBank *b=&banks[c->slot];
        Sheet s=sheet[c->slot];
        b->last_use=frames;
        if(!b->rgba){
            Surface *a=to_rgba(s.image,WARP_RGBA,0);
            if(!a || a->w!=s.image->w || a->h!=s.image->h ||
               !a->pixels || a->pitch<a->w*4 || (a->flags&2)){
                if(a)release(a);
                discard_plane(1);return "warp_image";
            }
            b->rgba=a;
        }
        sample_cell(c,s,b->rgba,plane.pixels+c->y*plane.side+c->x,plane.side);
        ++warp_samples;
    }
    Rect update={left,lo,right-left,hi-lo};
    if(update_texture(plane.gpu,&update,plane.pixels+lo*plane.side+left,plane.side*4)){
        discard_plane(1);return "warp_upload";
    }
    ++warp_updates;
    return NULL;
}
