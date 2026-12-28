/* AnvilWeave Classic ASCII map compositor. Windows x64, SDL2, DFHack Lua 5.3.
 * All SDL rendering is confined to the host's presentation thread. Lua never
 * passes pointers or filenames. Only the test build has readback and resize.
 */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <MinHook.h>

typedef struct lua_State LState;
typedef int (*Method)(LState *);
static int64_t (*integer)(LState *,int);
static int64_t (*to_integer)(LState *,int,int *);
static const char *(*bytes)(LState *,int,size_t *);
static const char *(*text)(LState *,const char *);
static const char *(*binary)(LState *,const char *,size_t);
static void (*push_nil)(LState *);
static void *(*scratch_space)(LState *,size_t);
static int (*value_type)(LState *,int);
static void (*closure)(LState *,Method,int);
static void (*table)(LState *,int,int);
static void (*field)(LState *,int,const char *);

typedef struct {int x,y,w,h;} Rect;
typedef struct {uint32_t flags; void *format; int w,h,pitch; void *pixels;} Surface;
/* SDL2 SDL_RendererInfo. Keep the backend name in our own storage. */
typedef struct {
    const char *name;
    uint32_t flags,num_texture_formats,texture_formats[16];
    int max_texture_width,max_texture_height;
} RendererInfo;
enum { WINDOW_HIDDEN=0x08, WINDOW_MINIMIZED=0x40 };
static void (*present)(void *);
static void *(*window_for)(void *);
static const char *(*window_title)(void *);
static uint32_t (*window_id)(void *);
static uint32_t (*window_flags)(void *);
static void *(*window_by_id)(uint32_t);
static void *(*renderer_for)(void *);
static int (*renderer_info)(void *,RendererInfo *);
static int (*size_of)(void *,int *,int *);
static void *(*target)(void *);
static void (*viewport)(void *,Rect *);
static void (*scale)(void *,float *,float *);
static int (*clipped)(void *);
static void (*clip_rect)(void *,Rect *);
static void *(*rw)(const void *,int);
static void (*free_rw)(void *);
static Surface *(*decode)(void *);
static void (*release)(Surface *);
static void *(*upload)(void *,Surface *);
static void (*destroy)(void *);
static int (*nearest)(void *,int);
static int (*blend)(void *,int);
static int (*alpha)(void *,uint8_t);
static int (*draw)(void *,void *,const Rect *,const Rect *);
static SRWLOCK gate=SRWLOCK_INIT;
static char backend[64]="unknown";
#ifdef AW_PIXEL_QA
#include "sample.h"
#endif
enum { LIMIT=32768, SLOTS=64, MAX_BYTES=8388608, MAX_SIDE=2048, MAX_PIXELS=16777216 };
typedef struct {Surface *image; int cols,rows,w,h;} Sheet;
#include "projection.h"
#include "water.h"
static uint8_t lens[SLOTS];
static Sheet sheet[SLOTS];
/* Only editor-owned, uncompressed atlases accept row patches. PNG atlases
 * share capacity accounting but never expose a mutable backing buffer. */
static Surface *(*create_rgba)(uint32_t,int,int,int,uint32_t);
static struct { int enabled,top,end; } dynamic_rows[SLOTS];
static Tile commands[LIMIT];
static int count,width,height,last_w,last_h,installed,loaded;
static uint64_t frames,submitted,painted,spent,peak,active;
static int drawn;
static const char *reason="waiting";
static LARGE_INTEGER freq;
static uint32_t driver_flags,owner_id,owner_flags;
/* Identity only. Never dereference a renderer retained from another frame. */
static uintptr_t owner_renderer;
static uint64_t generation;
static int clipped_count;
#include "warp.h"
#include "texture-cache.h"
/* Same monotonic timer as the renderer. Split whole seconds to avoid
 * multiplying the system uptime by a million before dividing. */
static int clock_us(LState *L){
    LARGE_INTEGER now;
    if(!QueryPerformanceCounter(&now) || freq.QuadPart<=0)return 0;
    const uint64_t n=(uint64_t)now.QuadPart,f=(uint64_t)freq.QuadPart;
    char out[32];
    snprintf(out,sizeof out,"%llu",(n/f)*1000000+(n%f)*1000000/f);
    text(L,out);
    return 1;
}
static int info(LState *L){
    char out[192];
    AcquireSRWLockShared(&gate);
    snprintf(out,sizeof out,"%s %u %u %llu %u %d",backend,driver_flags,owner_id,
        (unsigned long long)generation,owner_flags,clipped_count);
    ReleaseSRWLockShared(&gate);
    text(L,out);return 1;
}
/* A normal extent is 1..32768. Larger words describe a fragment clipped
 * to ONE destination cell. Bits 10..14 hold a signed sixteenth plus 16.
 * The same rounding on either side keeps adjacent pieces exactly abutted. */
static int extent(uint16_t word){
    if(word<=32768)return word;
    int code=(word>>10)&31;
    return code && code!=16 ? word&1023 : 0;
}
static int crop_axis(uint16_t word,int *src,int *len,int *dst,int *size){
    int cell=extent(word);
    if(!cell)return 0;
    *size=cell;
    if(word<=32768)return 1;
    int shift=((((word>>10)&31)*cell+8)/16)-cell;
    int span=cell-abs(shift);
    if(span<=0)return 0;
    if(shift<0){
        int cut=(-shift * *len +cell/2)/cell;
        if(cut>=*len)cut=*len-1;
        *src+=cut;
        *len-=cut;
    }else{
        *dst+=shift;
        int take=(span * *len +cell/2)/cell;
        *len=take?take:1;
    }
    *size=span;
    return 1;
}
static int tile_size(Tile t,int *w,int *h){
    if(is_warp(t)){
        const Warp *p=warp_spec(t);
        if(!p)return 0;
        *w=t.w&1023;*h=p->cell_h;
    }else{*w=extent(t.w);*h=extent(t.h);}
    return *w && *h;
}
static int inside(Tile t,Rect r){
    int w,h;
    return tile_size(t,&w,&h) && r.w>0 && r.h>0 && t.x>=r.x && t.y>=r.y &&
        t.x+w<=(int64_t)r.x+r.w && t.y+h<=(int64_t)r.y+r.h;
}
static void composite(void *renderer) {
    /* SDL can present other windows in the same process. Leave our one-shot
     * batch, captures, resize requests and statistics for the game window. */
    void *window=window_for(renderer);
    const char *title=window?window_title(window):NULL;
    uint32_t id=window?window_id(window):0;
#ifdef AW_PIXEL_QA
    LONG requested_resize=0;
#endif
    AcquireSRWLockExclusive(&gate);
    int named=title && !strncmp(title,"Dwarf Fortress",sizeof("Dwarf Fortress")-1);
    if(!named && (!owner_id || (id!=owner_id && owner_renderer!=(uintptr_t)renderer)))goto finish;
    /* An auxiliary window with a similar title cannot claim a live owner. */
    if(owner_id && id!=owner_id && owner_renderer!=(uintptr_t)renderer){
        void *old=window_by_id(owner_id);
        if(old && renderer_for(old))goto finish;
    }
    int n=count;
    count=0; /* one presentation only, including when a menu stops Lua */
    drawn=clipped_count=0; ++frames;
    int w=0,h=0;
    owner_flags=window?window_flags(window):0;
    if(!named || !id || window_by_id(id)!=window || renderer_for(window)!=renderer ||
       (owner_flags&(WINDOW_HIDDEN|WINDOW_MINIMIZED))){
        if(owner_renderer) invalidate_cache(owner_renderer==(uintptr_t)renderer && owner_id==id);
        owner_renderer=0;
        reason="window";goto finish;
    }
    if(id!=owner_id || owner_renderer!=(uintptr_t)renderer){
        RendererInfo ri={0};
        if(renderer_info(renderer,&ri)!=0){reason="renderer";goto finish;}
        snprintf(backend,sizeof backend,"%s",ri.name && *ri.name?ri.name:"unknown");
        for(char *p=backend;*p;p++)if((unsigned char)*p<=' ')*p='_';
        if(owner_renderer) invalidate_cache(0);
        driver_flags=ri.flags;
        owner_id=id; owner_renderer=(uintptr_t)renderer;
        /* A resize can preserve both dimensions across a new window. Bind the
         * replacement now, but require a fresh batch for its first draw. */
        if(++generation>1){reason="rebind";goto finish;}
    }
    if(InterlockedExchange(&reset_pending,0)){
        invalidate_cache(1);
        ++generation;
        reason="reset";goto finish;
    }
    cache_maintenance();
    if(size_of(renderer,&w,&h)!=0 || w<1 || h<1 || target(renderer)) {
        reason="target"; goto finish;
    }
    last_w=w;last_h=h;
    Rect vp={0},clip={0}; float sx=0,sy=0;
    viewport(renderer,&vp); scale(renderer,&sx,&sy);
    if(vp.x||vp.y||vp.w!=w||vp.h!=h||sx!=1||sy!=1){
        reason="viewport";goto finish;
    }
    int has_clip=clipped(renderer);
    if(has_clip)clip_rect(renderer,&clip);
#ifdef AW_PIXEL_QA
    /* SDL_RenderReadPixels(NULL) reads only the viewport, even on success. */
    Rect saved_clip=clip;
    int saved_enabled=has_clip;
    int injected=qa_apply_clip(renderer,&clip,has_clip);
    if(injected<0){reason="qa_clip";goto finish;}
    if(injected)has_clip=1;
    qa_begin(renderer,w,h);
#endif
    if(!n){reason="idle";goto done;}
    if(w!=width || h!=height){reason="resize";goto done;}
    LARGE_INTEGER t0,t1;
    QueryPerformanceCounter(&t0);
    /* Compact the consumed batch in place. Preserve layer order and reject
     * partly covered cells without changing the host's clipping state. */
    if(has_clip){
        int keep=0;
        for(int i=0;i<n;i++)if(inside(commands[i],clip))commands[keep++]=commands[i];
        clipped_count=n-keep; n=keep;
    }
    int warped=0;
    uint64_t needed=0;
    CachedTexture *textures[SLOTS]={0},scratch[SLOTS]={0};
    reason="ok";
    for(int i=0;i<n;i++) {
        const Tile c=commands[i];
        Sheet a=sheet[c.slot];
        if(!a.image || c.index>=a.cols*a.rows){reason="atlas";break;}
        if(is_warp(c))++warped;
        else needed |= UINT64_C(1)<<c.slot;
    }
    if(warped && !strcmp(reason,"ok")){
        const char *error=prepare_warps(renderer,n,warped);
        if(error)reason=error;
    }
    if(!strcmp(reason,"ok"))for(int i=0;i<SLOTS;i++){
        if(!(needed&(UINT64_C(1)<<i)))continue;
        textures[i]=acquire_texture(renderer,i,needed,&scratch[i]);
        if(!textures[i]){reason="texture";break;}
    }
    if(!strcmp(reason,"ok")) for(int i=0;i<n;i++){
        const Tile c=commands[i];
        if(is_warp(c)){
            const WarpCell *cell=&plane.cells[warp_ids[i]];
            Rect src={cell->x,cell->y,cell->width,cell->pose.cell_h};
            Rect dst={c.x,c.y,src.w,src.h};
            if(plane.opacity!=c.opacity){
                if(alpha(plane.gpu,c.opacity)){plane.retired=1;reason="warp_copy";break;}
                plane.opacity=c.opacity;++alpha_changes;
            }
            if(draw(renderer,plane.gpu,&src,&dst)){plane.retired=1;reason="warp_copy";break;}
            ++drawn;continue;
        }
        Sheet a=sheet[c.slot];
        Rect src={c.index%a.cols*a.w,c.index/a.cols*a.h,a.w,a.h};
        Rect dst={c.x,c.y,c.w,c.h};
        if(c.w>32768 || c.h>32768){
            if(!crop_axis(c.w,&src.x,&src.w,&dst.x,&dst.w) ||
               !crop_axis(c.h,&src.y,&src.h,&dst.y,&dst.h))continue;
        }
        CachedTexture *t=textures[c.slot];
        if(t->opacity!=c.opacity){
            if(alpha(t->gpu,c.opacity)){t->retired=1;reason="copy";break;}
            t->opacity=c.opacity;
            ++alpha_changes;
        }
        if(lens[c.slot]){
            WaterSlice parts[8];
            int k=water_slices(src,dst,lens[c.slot],parts);
            for(int p=0;p<k;p++)if(draw(renderer,t->gpu,&parts[p].src,&parts[p].dst)){
                t->retired=1; reason="water_copy"; break;
            }
            if(t->retired)break;
            if(k){++drawn;continue;}
        }
        if(draw(renderer,t->gpu,&src,&dst)){t->retired=1;reason="copy";break;}
        ++drawn;
    }
    /* A frame may need more than the retention budget. Such textures live
     * only for this frame and never evict another layer that is in use. */
    for(int i=0;i<SLOTS;i++)if(scratch[i].gpu)destroy(scratch[i].gpu);
    QueryPerformanceCounter(&t1);
    uint64_t us=(uint64_t)(t1.QuadPart-t0.QuadPart)*1000000/freq.QuadPart;
    spent+=us;if(us>peak)peak=us;
    ++active;painted+=drawn;
done:
#ifdef AW_PIXEL_QA
    requested_resize=qa_end(renderer,w,h,drawn,reason);
    if(injected && set_clip(renderer,saved_enabled?&saved_clip:NULL))reason="qa_restore";
#endif
finish:
    ReleaseSRWLockExclusive(&gate);
    present(renderer);
#ifdef AW_PIXEL_QA
    /* Finish the current frame before requesting a new swapchain size. */
    if(requested_resize)resize(window,requested_resize>>16,requested_resize&65535);
#endif
}
static int status(LState *L){
    char out[384];
    AcquireSRWLockShared(&gate);
    snprintf(out,sizeof out,"%s %d %d %d %llu %llu %llu %llu %llu %llu %d",reason,last_w,last_h,drawn,
        (unsigned long long)frames,(unsigned long long)submitted,(unsigned long long)active,
        (unsigned long long)painted,(unsigned long long)spent,(unsigned long long)peak,loaded);
    ReleaseSRWLockShared(&gate);
    text(L,out);return 1;
}
static int project(LState *L){
    enum { STRING=4 }; /* LUA_TSTRING in the supported Lua 5.3 ABI */
    if(value_type(L,1)!=STRING || value_type(L,2)!=STRING || value_type(L,3)!=STRING){
        text(L,"projection");return 1;
    }
    size_t size=0,m=0,r=0;
    const char *world=bytes(L,1,&size);
    const char *meta=bytes(L,2,&m);
    const char *masks=bytes(L,3,&r);
    ProjectPlan plan;
    const char *err=projection_plan(&plan,size,meta,m,r);
    if(err){text(L,err);return 1;}
    /* Scratch is owned by this Lua call, including if pushlstring raises an
     * allocation error. Neither the SDL thread nor another client can see it. */
    size_t cap=plan.records>LIMIT?LIMIT:plan.records;
    Tile *out=scratch_space(L,cap*sizeof(Tile)+plan.mask_cells*sizeof(int16_t));
    if(!out){text(L,"capacity");return 1;}
    size_t visible=0,occluded=0;
    err=project_tiles(&plan,world,masks,out,(int16_t*)(out+cap),&visible,&occluded);
    if(err){text(L,err);return 1;}
    char num[24];
    snprintf(num,sizeof num,"%zu",occluded);
    binary(L,(const char*)out,visible*sizeof(Tile));
    text(L,num);
    return 2;
}
static int remap(LState *L){
    if(value_type(L,1)!=4 || value_type(L,2)!=4)return 0;
    size_t len=0,size=0;
    const char *src=bytes(L,1,&len),*lut=bytes(L,2,&size);
    if(!src || !lut || len>LIMIT*sizeof(Tile))return 0;
    Tile *out=scratch_space(L,len?len:1);
    if(!out || !remap_tiles(out,src,len,lut,size))return 0;
    binary(L,(const char*)out,len);
    return 1;
}
static int submit(LState *L){
    size_t len=0;
    const char *data=bytes(L,1,&len);
    int64_t w=integer(L,2),h=integer(L,3);
    size_t size=0;
    const char *optics=value_type && value_type(L,4)==4 ? bytes(L,4,&size):NULL;
    const char *err=NULL;
    AcquireSRWLockExclusive(&gate);
    count=0;
    memset(lens,0,sizeof lens);
    if(optics && size==sizeof lens)memcpy(lens,optics,sizeof lens);
    if(len%sizeof(Tile)||len>sizeof(commands)||w<0||w>32768||h<0||h>32768) err="batch";
    else if(len){
        memcpy(commands,data,len);
        for(size_t i=0;i<len/sizeof(Tile);i++) {
            Tile t=commands[i];
            int cw,ch;
            if(t.slot>=SLOTS||!tile_size(t,&cw,&ch)||!t.opacity||t.x+cw>w||t.y+ch>h||
                !sheet[t.slot].image||t.index>=sheet[t.slot].rows*sheet[t.slot].cols){
                err="tile";break;
            }
        }
        if(!err){width=(int)w;height=(int)h;count=(int)(len/sizeof(Tile));++submitted;}
    }
    ReleaseSRWLockExclusive(&gate);
    if(err){text(L,err);return 1;}return 0;
}
static uint32_t be32(const uint8_t *b){
    return ((uint32_t)b[0]<<24)|((uint32_t)b[1]<<16)|((uint32_t)b[2]<<8)|b[3];
}
/* Studio imports never occupy an atlas slot. Validate framing and all CRCs,
 * then retain only the chunks needed for static RGBA. In particular, do not
 * ask the decoder to expand embedded profiles or compressed text. */
static size_t brush_png(const uint8_t *src,size_t len,uint8_t *dst){
    uint32_t lut[256];
    for(unsigned i=0;i<256;++i){
        uint32_t c=i;
        for(unsigned j=0;j<8;++j)c=(c>>1)^((c&1)?0xedb88320u:0);
        lut[i]=c;
    }
    memcpy(dst,src,8);
    size_t out=8,pos=8;
    unsigned palette=0,trans=0,data=0,ended=0,chunks=0;
    const unsigned depth=src[24],kind=src[25];
    if(kind!=0&&kind!=2&&kind!=3&&kind!=4&&kind!=6)return 0;
    if(depth!=8 && !(depth==16 && kind!=3) &&
       !((kind==0||kind==3) && (depth==1||depth==2||depth==4)))return 0;
    if(src[26]||src[27]||src[28]>1)return 0;
    while(len-pos>=12){
        size_t n=be32(src+pos);
        if(n>len-pos-12 || ++chunks>8192)return 0;
        const uint8_t *tag=src+pos+4;
        for(int i=0;i<4;++i){
            unsigned c=tag[i]|32u;
            if(c<'a'||c>'z')return 0;
        }
        uint32_t crc=0xffffffffu;
        for(size_t i=0;i<n+4;++i)crc=(crc>>8)^lut[(crc^tag[i])&255];
        if((~crc)!=be32(tag+n+4))return 0;
        int keep=1,done=0;
        if(!memcmp(tag,"IHDR",4)){
            if(pos!=8 || n!=13)return 0;
        }else if(!memcmp(tag,"PLTE",4)){
            if(palette||data||trans||!n||n%3||n>768||kind==0||kind==4)return 0;
            palette=(unsigned)n/3;
            if(kind==3 && palette>(1u<<depth))return 0;
        }else if(!memcmp(tag,"tRNS",4)){
            if(trans||data||kind>=4||!n||(kind==3?n>palette:n!=(kind==0?2:6)))return 0;
            trans=1;
        }else if(!memcmp(tag,"IDAT",4)){
            if(ended || (kind==3&&!palette))return 0;
            data=1;
        }else if(!memcmp(tag,"IEND",4)){
            if(!data||n||pos+12!=len)return 0;
            done=1;
        }else{
            if(!(tag[0]&32) || (tag[2]&32) || !memcmp(tag,"acTL",4) ||
               !memcmp(tag,"fcTL",4) || !memcmp(tag,"fdAT",4))return 0;
            if(data)ended=1;
            keep=0;
        }
        if(keep){memcpy(dst+out,src+pos,n+12);out+=n+12;}
        if(done)return out;
        pos+=n+12;
    }
    return 0;
}
enum { BRUSH_W=8, BRUSH_H=12, BRUSH_BYTES=BRUSH_W*BRUSH_H*4, BRUSH_BATCH=64 };
static const char *brush_pixels(const uint8_t *src,size_t len,uint8_t *scratch,uint8_t *tile,
                                unsigned cols,unsigned rows,unsigned first,unsigned num,unsigned span){
    const uint32_t w=be32(src+16),h=be32(src+20);
    if(!w||!h||w>MAX_SIDE||h>MAX_SIDE)return "png_limit";
    if(w%cols || h%rows)return "invalid_grid";
    size_t clean=brush_png(src,len,scratch);
    if(!clean)return "invalid_png";
    void *stream=rw(scratch,(int)clean);
    if(!stream)return "png_decode";
    Surface *im=decode(stream);
    free_rw(stream);
    if(!im)return "png_decode";
    Surface *rgba=im->w==(int)w&&im->h==(int)h?to_rgba(im,WARP_RGBA,0):NULL;
    release(im);
    if(!rgba)return "png_decode";
    if(!rgba->pixels || rgba->w!=(int)w || rgba->h!=(int)h ||
       rgba->pitch<(int)w*4 || (rgba->flags&2)){
        release(rgba);
        return "png_decode";
    }
    /* Decode once for an entire page. Sample each cell at pixel centres
     * independent of the atlas origin and never blend neighbouring cells. */
    unsigned cw=w/cols,ch=h/rows;
    for(unsigned k=0;k<num;++k,tile+=BRUSH_BYTES){
        unsigned i=first+(span?(k/span)*cols+k%span:k);
        unsigned left=(i%cols)*cw,top=(i/cols)*ch;
        for(unsigned y=0;y<BRUSH_H;++y){
            size_t sy=top+(2*y+1)*ch/(2*BRUSH_H);
            const uint8_t *row=(const uint8_t*)rgba->pixels+sy*rgba->pitch;
            for(unsigned x=0;x<BRUSH_W;++x){
                unsigned sx=left+(2*x+1)*cw/(2*BRUSH_W);
                memcpy(tile+(y*BRUSH_W+x)*4,row+sx*4,4);
            }
        }
    }
    release(rgba);
    return NULL;
}
static int sample_brush(LState *L,unsigned cols,unsigned rows,unsigned first,unsigned num,unsigned span){
    const char *err="invalid_png";
    size_t len=0;
    const uint8_t *src=value_type(L,1)==4?(const uint8_t*)bytes(L,1,&len):NULL;
    if(len>MAX_BYTES)err="png_limit";
    else if(src && len>=57 && !memcmp(src,"\x89PNG\r\n\x1a\n\0\0\0\rIHDR",16)){
        size_t size=num*BRUSH_BYTES;
        uint8_t *scratch=scratch_space(L,len+size);
        err=scratch?brush_pixels(src,len,scratch,scratch+len,cols,rows,first,num,span):"png_decode";
        if(!err){binary(L,(const char*)scratch+len,size);return 1;}
    }
    push_nil(L);
    text(L,err);
    return 2;
}
static int rgba(LState *L){return sample_brush(L,1,1,0,1,0);}
static int grid(LState *L){
    unsigned v[5]={0};
    int args=value_type(L,6)>0?5:4;
    for(int i=0;i<args;++i){
        if(value_type(L,i+2)!=3)goto bad;
        int ok=0;
        int64_t x=to_integer(L,i+2,&ok);
        if(!ok || x<0 || x>65535)goto bad;
        v[i]=(unsigned)x;
    }
    unsigned cols=v[0],rows=v[1],first=v[2],num=v[3],span=v[4];
    if(!cols || cols>MAX_SIDE || !rows || rows>MAX_SIDE || cols*rows>65536 ||
       !num || num>BRUSH_BATCH || first+num>cols*rows)goto bad;
    if(args==5 && (!span || num%span || first%cols+span>cols || first/cols+num/span>rows))goto bad;
    return sample_brush(L,cols,rows,first,num,span);
bad:
    push_nil(L);text(L,"invalid_grid");return 2;
}
static int atlas(LState *L){
    int64_t id=integer(L,1),tw=integer(L,3),th=integer(L,4);
    size_t len=0;const uint8_t *png=(const uint8_t*)bytes(L,2,&len);
    if(id<0||id>=SLOTS||tw<1||th<1||tw>MAX_SIDE||th>MAX_SIDE){text(L,"argument");return 1;}
    Surface *im=NULL;
    if(len) {
        if(len<33||len>MAX_BYTES||memcmp(png,"\x89PNG\r\n\x1a\n\0\0\0\rIHDR",16)){
            text(L,"png");return 1;
        }
        uint32_t w=be32(png+16),h=be32(png+20);
        if(!w||!h||w>MAX_SIDE||h>MAX_SIDE||w%tw||h%th||(w/tw)*(h/th)>65536){
            text(L,"dimensions");return 1;
        }
        void *stream=rw(png,(int)len);
        if(stream){im=decode(stream);free_rw(stream);}
        if(!im||im->w!=(int)w||im->h!=(int)h){if(im)release(im);text(L,"decode");return 1;}
    }
    const char *err=NULL;
    AcquireSRWLockExclusive(&gate);
    Sheet *s=&sheet[id]; Surface *old=s->image;
    int total=loaded-(old?old->w*old->h:0)+(im?im->w*im->h:0);
    if(total>MAX_PIXELS){err="capacity";if(im)release(im);}
    else {
        count=0;
        cache_slots[id].retired=1;dynamic_rows[id].enabled=0;
        forget_warps((int)id);
        if(old)release(old);
        *s=(Sheet){im,im?im->w/(int)tw:0,im?im->h/(int)th:0,(int)tw,(int)th};
        loaded=total;
    }
    ReleaseSRWLockExclusive(&gate);
    if(err){text(L,err);return 1;}return 0;
}
/* slot, tightly packed RGBA rows, first pixel row, cell width.
 * Fixed layouts keep row and capacity arithmetic bounded. No pointer
 * to a Lua string survives this call. GPU uploads happen only on present. */
static int editor_transfer(LState *L,int wide){
    int64_t id=integer(L,1),start=integer(L,3),size=integer(L,4);
    size_t len=0;const char *raw=bytes(L,2,&len);
    if(id<0 || id>=SLOTS || (size!=8 && (size!=16 || wide)) || start<0 || start>=MAX_SIDE){
        text(L,"argument");return 1;
    }
    int tw=(int)size, th=tw==8?12:16, w=wide?256:tw==8?128:512, h=wide?1800:tw==8?2040:1536;
    size_t stride=(size_t)w*4;
    if(start>=h || start%th || !len || len%stride || len/stride>(size_t)(h-start) || (len/stride)%th){
        text(L,"dimensions");return 1;
    }
    int top=(int)start,end=top+(int)(len/stride);
    const char *err=NULL;
    AcquireSRWLockExclusive(&gate);
    Sheet *s=&sheet[id];
    Surface *im=s->image;
    /* Keep the small surface until the first large viewport. If an
     * incremental patch crosses the boundary, the existing retry contract
     * asks for the whole sheet. Never shrink a live editor's surface. */
    if(tw==8 && end<=768 && !(dynamic_rows[id].enabled &&
         im && im->w==w && im->h==h))h=768;
    if(!dynamic_rows[id].enabled || !im || im->w!=w || im->h!=h){
        int total=loaded-(im?im->w*im->h:0)+w*h;
        if(top){err="uninitialized";goto done;}
        if(total>MAX_PIXELS){err="capacity";goto done;}
        Surface *fresh=create_rgba(0,w,h,32,WARP_RGBA);
        if(!fresh || !fresh->pixels || fresh->pitch!=w*4 || (fresh->flags&2)){
            if(fresh)release(fresh);
            err="surface";goto done;
        }
        memset(fresh->pixels,0,(size_t)h*stride);
        if(im)release(im);
        loaded=total;im=fresh;
        *s=(Sheet){im,w/tw,h/th,tw,th};
        cache_slots[id].retired=1;
        dynamic_rows[id].enabled=1;
        dynamic_rows[id].end=0;
    }
    count=0;
    forget_warps((int)id);
    memcpy((uint8_t*)im->pixels+top*stride,raw,len);
    if(!dynamic_rows[id].end || top<dynamic_rows[id].top)dynamic_rows[id].top=top;
    if(end>dynamic_rows[id].end)dynamic_rows[id].end=end;
done:
    ReleaseSRWLockExclusive(&gate);
    if(err){text(L,err);return 1;}return 0;
}
static int editor_rows(LState *L){return editor_transfer(L,0);}
static int editor_rows_wide(LState *L){return editor_transfer(L,1);}
static int clear(LState *L){
    AcquireSRWLockExclusive(&gate);
    count=loaded=0;memset(dynamic_rows,0,sizeof dynamic_rows);
    for(int i=0;i<SLOTS;i++)if(sheet[i].image){
        cache_slots[i].retired=1;
        forget_warps(i);
        release(sheet[i].image);sheet[i]=(Sheet){0};
    }
    ReleaseSRWLockExclusive(&gate);
    return 0;
}
static int startup_error(LState *L,const char *msg){
    if(!text)return 0; /* No lua_pushstring ABI to report through. */
    text(L,msg);
    return 1;
}
static int install_error(LState *L,const char *stage,MH_STATUS code){
    char msg[128];
    snprintf(msg,sizeof msg,"present_%s_%s",stage,MH_StatusToString(code));
    return startup_error(L,msg);
}
__declspec(dllexport) int luaopen_aw_ascii_map(LState *L){
    HMODULE lua=GetModuleHandleW(L"lua53.dll");
    HMODULE sdl=GetModuleHandleW(L"SDL2.dll");
    HMODULE img=GetModuleHandleW(L"SDL2_image.dll");
    if(!lua)return 0;
#define BIND(lib,var,symbol) do { var=(__typeof__(var))GetProcAddress(lib,symbol); if(!var)return startup_error(L,"missing_" symbol); } while(0)
    BIND(lua,text,"?lua_pushstring@@YAPEBDPEAUlua_State@@PEBD@Z");
    if(!sdl)return startup_error(L,"missing_SDL2.dll");
    if(!img)return startup_error(L,"missing_SDL2_image.dll");
    BIND(lua,integer,"?luaL_checkinteger@@YA_JPEAUlua_State@@H@Z");
    to_integer=(__typeof__(to_integer))GetProcAddress(lua,"?lua_tointegerx@@YA_JPEAUlua_State@@HPEAH@Z");
    BIND(lua,bytes,"?luaL_checklstring@@YAPEBDPEAUlua_State@@HPEA_K@Z");
    BIND(lua,closure,"?lua_pushcclosure@@YAXPEAUlua_State@@P6AH0@ZH@Z");
    BIND(lua,table,"?lua_createtable@@YAXPEAUlua_State@@HH@Z");
    BIND(lua,field,"?lua_setfield@@YAXPEAUlua_State@@HPEBD@Z");
    binary=(__typeof__(binary))GetProcAddress(lua,"?lua_pushlstring@@YAPEBDPEAUlua_State@@PEBD_K@Z");
    push_nil=(__typeof__(push_nil))GetProcAddress(lua,"?lua_pushnil@@YAXPEAUlua_State@@@Z");
    scratch_space=(__typeof__(scratch_space))GetProcAddress(lua,"?lua_newuserdata@@YAPEAXPEAUlua_State@@_K@Z");
    value_type=(__typeof__(value_type))GetProcAddress(lua,"?lua_type@@YAHPEAUlua_State@@H@Z");
    if(!installed){
        BIND(sdl,window_for,"SDL_RenderGetWindow");
        BIND(sdl,window_title,"SDL_GetWindowTitle");
        BIND(sdl,window_id,"SDL_GetWindowID");
        BIND(sdl,window_flags,"SDL_GetWindowFlags");
        BIND(sdl,window_by_id,"SDL_GetWindowFromID");
        BIND(sdl,renderer_for,"SDL_GetRenderer");
        BIND(sdl,renderer_info,"SDL_GetRendererInfo");
        BIND(sdl,size_of,"SDL_GetRendererOutputSize");
        BIND(sdl,target,"SDL_GetRenderTarget");
        BIND(sdl,viewport,"SDL_RenderGetViewport");
        BIND(sdl,scale,"SDL_RenderGetScale");
        BIND(sdl,clipped,"SDL_RenderIsClipEnabled");
        BIND(sdl,clip_rect,"SDL_RenderGetClipRect");
        BIND(sdl,rw,"SDL_RWFromConstMem");
        BIND(sdl,free_rw,"SDL_FreeRW");
        BIND(img,decode,"IMG_LoadPNG_RW");
        BIND(sdl,release,"SDL_FreeSurface");
        create_rgba=(__typeof__(create_rgba))GetProcAddress(sdl,"SDL_CreateRGBSurfaceWithFormat");
        BIND(sdl,upload,"SDL_CreateTextureFromSurface");
        BIND(sdl,destroy,"SDL_DestroyTexture");
        BIND(sdl,nearest,"SDL_SetTextureScaleMode");
        BIND(sdl,blend,"SDL_SetTextureBlendMode");
        BIND(sdl,alpha,"SDL_SetTextureAlphaMod");
        BIND(sdl,draw,"SDL_RenderCopy");
        BIND(sdl,make_texture,"SDL_CreateTexture");
        BIND(sdl,to_rgba,"SDL_ConvertSurfaceFormat");
        BIND(sdl,update_texture,"SDL_UpdateTexture");
        BIND(sdl,watch,"SDL_AddEventWatch");
#ifdef AW_PIXEL_QA
        BIND(sdl,readpixels,"SDL_RenderReadPixels");
        BIND(sdl,qa_error,"SDL_GetError");
        BIND(sdl,qa_device,"SDL_RenderGetD3D11Device");
        BIND(sdl,qa_flush,"SDL_RenderFlush");
        BIND(sdl,resize,"SDL_SetWindowSize");
        BIND(sdl,set_clip,"SDL_RenderSetClipRect");
#endif
        void *entry=(void*)GetProcAddress(sdl,"SDL_RenderPresent");
        if(!entry)return startup_error(L,"missing_SDL_RenderPresent");
        void *teardown=(void*)GetProcAddress(sdl,"SDL_DestroyRenderer");
        if(!teardown)return startup_error(L,"missing_SDL_DestroyRenderer");
        if(!QueryPerformanceFrequency(&freq)||freq.QuadPart<=0)return startup_error(L,"clock_unavailable");
        MH_STATUS code=MH_Initialize();
        if(code!=MH_OK)return install_error(L,"init",code);
        code=MH_CreateHook(entry,composite,(void**)&present);
        if(code==MH_OK)code=MH_CreateHook(teardown,release_renderer,(void**)&destroy_renderer);
        if(code!=MH_OK){
            MH_Uninitialize();
            return install_error(L,"create",code);
        }
        /* Keep an independent module reference while SDL can still call us,
         * even across Lua reloads. Unlike PIN this can roll back on failure. */
        HMODULE retained;
        if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,
              (LPCWSTR)(uintptr_t)&composite,&retained)){
            MH_Uninitialize();
            present=NULL;
            return startup_error(L,"module_unavailable");
        }
        code=MH_EnableHook(teardown);
        if(code==MH_OK)code=MH_EnableHook(entry);
        if(code!=MH_OK){
            MH_Uninitialize();
            present=NULL;
            FreeLibrary(retained);
            return install_error(L,"enable",code);
        }
        watch(on_reset,NULL);
        installed=1;
    }
    table(L,0,8);
#define METHOD(name,fn) do {closure(L,fn,0);field(L,-2,name);} while(0)
    if(create_rgba){METHOD("editor_rows",editor_rows);METHOD("editor_rows_wide",editor_rows_wide);}
    METHOD("submit",submit);METHOD("atlas",atlas);METHOD("clear",clear);METHOD("status",status);
    METHOD("info",info);
    METHOD("cache",cache);
    METHOD("clock_us",clock_us);
    METHOD("warps",warps);METHOD("warp_stats",warp_stats);
    if(binary && scratch_space && value_type){METHOD("project",project);METHOD("remap",remap);}
    if(binary && scratch_space && value_type && push_nil){
        METHOD("rgba",rgba);
        if(to_integer){METHOD("grid",grid);}
    }
#ifdef AW_PIXEL_QA
    METHOD("capture",qa_capture);
    METHOD("resize",qa_resize);
    METHOD("clip",qa_clip);
#endif
    return 1;
}
