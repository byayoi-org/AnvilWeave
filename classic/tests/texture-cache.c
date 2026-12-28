/* Standalone Windows x64, SDL2 dummy video only. No game or Lua VM.
 * Build from the source kit root with Zig 0.13.0 and the release flags.
 * In PowerShell, set $out to a separate temporary build folder. Pass the
 * absolute path of a local SDL2.dll to the resulting console executable.
 *
 * $mh=(Get-Item ./vendor/minhook).FullName
 * $test=(Get-Item ./tests/texture-cache.c).FullName
 * Push-Location $out
 * zig cc -target x86_64-windows-gnu -std=c11 -O2 -municode -I "$mh/include" `
 *    $test "$mh/src/buffer.c" "$mh/src/hook.c" "$mh/src/trampoline.c" `
 *    "$mh/src/hde/hde64.c" -lkernel32 -o cache-tests.exe
 * ./cache-tests.exe $sdlPath
 * Pop-Location
 */
#include "../native/map.c"
#define assert(expression) do { if(!(expression)){fprintf(stderr,"failed %d: %s\n",__LINE__,#expression);exit(1);} } while(0)

static int (*read_rgb)(void *,const Rect *,uint32_t,void *,int);
static int (*clear_frame)(void *);
static int (*push)(void *);
static void (*show)(void *);
static void (*hide)(void *);
static void (*original_present)(void *);
static void (*flip)(void *);
static void (*dispose)(void *);
static Surface *(*create_surface)(uint32_t,int,int,int,uint32_t);
static int (*fill)(void *,const Rect *,uint32_t);
static uint32_t first,readback[64*48];
static int check_pixels;
static int (*key_pixel)(Surface *,int,uint32_t);
static int (*user_clip)(void *,const Rect *);
enum { RGBA32=0x16762004 };

static void sample(void *r){
    Rect one={0,0,1,1};
    assert(!read_rgb(r,&one,RGBA32,&first,4));
    if(check_pixels)assert(!read_rgb(r,NULL,RGBA32,readback,64*4));
    original_present(r);
}
static void frame(void *r,const char *expect){
    assert(!clear_frame(r));
    flip(r);
    if(strcmp(reason,expect)){
        fprintf(stderr,"expected %s, got %s\n",expect,reason);
        exit(1);
    }
}
static void tiles(int n,int start){
    width=64;height=48;count=n;
    for(int i=0;i<n;i++)commands[i]=(Tile){(uint16_t)(i*4),0,4,4,0,(uint8_t)start,255};
}
static void put(int id,int size,uint32_t color){
    Surface *img=create_surface(0,size,size,32,RGBA32);
    assert(img && !sheet[id].image);
    assert(!fill(img,NULL,color));
    sheet[id]=(Sheet){img,1,1,size,size};
    loaded+=size*size;
    assert(loaded<=MAX_PIXELS);
}
static void event(uint32_t type){
    uint64_t ev[7]={type};
    assert(push(ev)==1 && reset_pending==1);
}
static int64_t remove_slot(LState *L,int i){return i==1?0:1;}
static const char *empty(LState *L,int i,size_t *n){*n=0;return "";}
static const char *display(LState *L,const char *str){puts(str);return str;}

static void fragments(void){
    assert(extent(32768)==32768 && !extent(0x8008) && !extent(0xc008));
    int n=0;
    for(int side=1;side<=1023;++side)for(int d=1;d<16;++d){
        int a=0x8000 | ((16+d)<<10) | side;
        int b=0x8000 | (d<<10) | side;
        assert(extent(a)==side && extent(b)==side);
        Tile t={10,10,(uint16_t)a,(uint16_t)b,0,0,255};
        assert(inside(t,((Rect){10,10,side,side})));
        assert(!inside(t,((Rect){10,10,side-1,side})));
        for(int source=1;source<=2048;source*=2){
            int x=0,w=0,y=side,h=0,p=51,u=source,q=51,v=source;
            int left=crop_axis(a,&p,&u,&x,&w);
            int right=crop_axis(b,&q,&v,&y,&h);
            assert(left || right);
            if(left)assert(x+w==side && p==51 && u>=1 && u<=source);
            if(right)assert(y==side && q+v==51+source && v>=1 && v<=source);
            assert((left?w:0)+(right?h:0)==side);
            if(left && right && source==side)assert(u==w && v==h && q==p+u);
            ++n;
        }
    }
    printf("PASS %d translated split pairs with clipping\n",n);
}
/* RGB and alpha readback through SDL's dummy software renderer. No live
 * game, SDL_image decoder or Lua state is needed. Check destination centres
 * in absolute map coordinates, independently of the per-cell split. */
static struct {
    int slot;
    size_t len;
    const void *data;
    const char *error;
} packet;
static int64_t fake_integer(LState *L,int i){return i==1?packet.slot:i==2?64:48;}
static const char *fake_bytes(LState *L,int i,size_t *n){*n=packet.len;return packet.data;}
static const char *fake_text(LState *L,const char *str){packet.error=str;return str;}
static int band_y,band_tw;
static int64_t band_integer(LState *L,int i){return i==1?2:i==3?band_y:band_tw;}
static void wide_sheet(void *r){
    static uint32_t rgba[256*1800];
    integer=band_integer;bytes=fake_bytes;text=fake_text;
    create_rgba=create_surface;
    packet.data=rgba;packet.len=256*12*4;
    band_tw=16;
    assert(editor_rows_wide(NULL)==1 && !strcmp(packet.error,"argument"));
    band_tw=8;
    assert(!editor_rows_wide(NULL) && loaded==256*768);
    band_y=1788;
    assert(editor_rows_wide(NULL)==1 && !strcmp(packet.error,"uninitialized"));
    assert(loaded==256*768);
    band_y=0;packet.len=sizeof(rgba);
    for(int i=0;i<256*1800;i++)rgba[i]=0xff0000ff;
    assert(!editor_rows_wide(NULL) && loaded==256*1800);
    tiles(1,2);commands[0]=(Tile){0,0,8,12,4799,2,255};
    frame(r,"ok");
    assert((first&0xffffff)==255 && drawn==1 && retained_pixels==256*1800);
    uint64_t before=uploads;
    band_y=1788;packet.len=256*12*4;
    for(int i=0;i<256*12;i++)rgba[i]=0xff00ff00;
    assert(!editor_rows_wide(NULL));
    band_y=1800;
    assert(editor_rows_wide(NULL)==1 && !strcmp(packet.error,"dimensions"));
    band_y=1788;packet.len++;
    assert(editor_rows_wide(NULL)==1 && !strcmp(packet.error,"dimensions"));
    assert(dynamic_rows[2].top==1788 && dynamic_rows[2].end==1800);
    count=1;frame(r,"ok");
    assert((first&0xffffff)==0xff00 && drawn==1 && uploads==before);
    count=1;commands[0].index=0;frame(r,"ok");assert((first&0xffffff)==255);
    clear(NULL);frame(r,"idle");assert(!resident && !loaded && !retained_pixels);
    puts("PASS dynamic 4608 patches + 192 base, first and last pixel, row retry, bounds, upload reuse");
}
static int bind_pose(int slot,const void *data,size_t size){
    packet.slot=slot;packet.data=data;packet.len=size;packet.error=NULL;
    return warps(NULL);
}
static int send_tiles(const Tile *batch,size_t n){
    packet.data=batch;packet.len=n*sizeof(Tile);packet.error=NULL;
    return submit(NULL);
}
static uint32_t swatch(int x,int y){
    return ((x+y)%5?0xff000000u:0) | (uint32_t)(0x10000+x+64*y);
}
static void affine(void *r){
    integer=fake_integer;bytes=fake_bytes;text=fake_text;
    Surface *a=create_surface(0,28,27,32,RGBA32);
    assert(a && !sheet[0].image && !plane.used);
    for(int y=0;y<a->h;y++)for(int x=0;x<a->w;x++){
        uint32_t v=swatch(x,y);
        memcpy((uint8_t*)a->pixels+y*a->pitch+x*4,&v,4);
    }
    sheet[0]=(Sheet){a,4,3,7,9};
    loaded=a->w*a->h;
    Warp pose={3,2,7,11,8,8,90,100,12};
    assert(!bind_pose(0,&pose,sizeof pose));
    assert(bind_pose(-1,&pose,sizeof pose) && bind_pose(64,&pose,sizeof pose));
    assert(bind_pose(63,&pose,sizeof pose) && bind_pose(0,&pose,14));
    assert(bind_pose(0,&pose,(LIMIT+1)*sizeof(Warp)));
    Warp invalid[]={pose,pose};
    assert(!bind_pose(0,invalid,sizeof invalid));
    Warp defaults=invalid[1];
#define BAD(f,v) do{invalid[1]=defaults;invalid[1].f=(v);assert(bind_pose(0,invalid,sizeof invalid));}while(0)
    BAD(w,0);BAD(w,9);BAD(h,0);BAD(h,9);BAD(px,49);BAD(py,33);BAD(angle,-181);BAD(angle,181);
    BAD(scale,24);BAD(scale,201);BAD(cell_h,0);BAD(cell_h,1024);
#undef BAD
    assert(banks[0].length==2 && !memcmp(&banks[0].rows[1],&defaults,sizeof defaults));
    Tile base={56,36,0x8008,1,5,0,255},bad;
#define BAD(f,v) do{bad=base;bad.f=(v);assert(send_tiles(&bad,1) && !count);}while(0)
    BAD(w,0x8000);BAD(w,0xc008);BAD(h,0);BAD(h,3);BAD(h,65535);
    BAD(slot,63);BAD(slot,64);BAD(slot,255);BAD(index,6);BAD(index,9);BAD(x,57);BAD(y,37);
#undef BAD
    assert(!send_tiles(&base,1) && count==1 && inside(base,((Rect){56,36,8,12})));
    assert(!inside(base,((Rect){56,36,8,11})));
    assert(!bind_pose(0,&pose,sizeof pose) && !count);
    assert(!send_tiles(&base,1) && !bind_pose(0,&pose,sizeof pose) && count==1);
    assert(!bind_pose(0,"",0) && !count && send_tiles(&base,1));
    Warp list[32];Tile batch[32];
    int tested=0;
    check_pixels=1;
    for(int angle=-180;angle<=180;angle++){
        int zoom=angle%45==0?100:25+(angle+180)%176;
        for(int i=0;i<32;i++){
            int col=i%8,row=i/8;
            list[i]=(Warp){3,2,7,11,51-col*16,25-row*16,angle,zoom,12};
            batch[i]=(Tile){col*8,row*12,0x8008,i+1,5,0,255};
        }
        assert(!bind_pose(0,list,sizeof list) && !send_tiles(batch,32));
        frame(r,"ok");
        assert(drawn==32 && plane.gpu && !resident && !count);
        const double rad=angle*acos(-1.0)/180.0;
        for(int y=0;y<48;y++)for(int x=0;x<64;x++){
            double ax=((x+0.5)/8.0-51.0/16)*100/zoom,ay=((y+0.5)/12.0-25.0/16)*100/zoom;
            int sx=(int)floor(7*(ax*cos(rad)+ay*sin(rad)+7.0/16)+1e-9);
            int sy=(int)floor(9*(-ax*sin(rad)+ay*cos(rad)+11.0/16)+1e-9);
            uint32_t expected=sx>=0 && sx<21 && sy>=0 && sy<18?swatch(7+sx,9+sy):0;
            if(!(expected>>24))expected=0;
            assert(!((expected^readback[y*64+x])&0x00ffffffu));
            ++tested;
        }
        uint64_t prev=warp_updates,samples=warp_samples;
        assert(!send_tiles(batch,32));frame(r,"ok");
        assert(warp_updates==prev && warp_samples==samples);
    }
    Rect clip={8,12,23,13};
    assert(!user_clip(r,&clip) && !send_tiles(batch,32));
    frame(r,"ok");
    Rect copy;clip_rect(r,&copy);
    assert(drawn==2 && clipped_count==30 && clipped(r) && !memcmp(&copy,&clip,sizeof(Rect)));
    assert(!user_clip(r,NULL));
    /* Interleaved layers preserve source alpha, tint opacity and solids.
     * A transparent keyed corner must not borrow the next atlas entry. */
    put(63,4,0xff0000ff);
    const Rect corner={0,0,1,1};
    assert(!fill(sheet[63].image,&corner,0xffff0000));
    assert(!key_pixel(sheet[63].image,1,0xffff0000));
    put(62,4,0xff00ff00);
    Warp edge={1,1,8,8,8,8,90,100,4};
    assert(!bind_pose(63,&edge,sizeof edge));
    Tile mix[3]={{0,0,4,4,0,62,255},{0,0,0x8004,1,0,63,128},{4,0,0x8004,1,0,63,255}};
    assert(!send_tiles(mix,3));frame(r,"ok");
    assert(drawn==3 && (first&255)==128 && ((first>>8)&255)==127);
    assert((readback[3]&0xffffff)==0xff00 && (readback[4]&0xffffff)==255 && !(readback[7]&0xffffff));
    assert(!bind_pose(63,"",0) && !banks[63].length && banks[0].length==32);
    assert(send_tiles(mix,3) && !count);
    check_pixels=0;
    /* Many cells using the same descriptor share one physical sample. */
    Warp *maximum=calloc(LIMIT,sizeof(Warp));
    assert(maximum);
    for(int i=0;i<LIMIT;i++)maximum[i]=pose;
    assert(!bind_pose(0,maximum,LIMIT*sizeof(Warp)));
    free(maximum);
    base.h=LIMIT;
    assert(!send_tiles(&base,1));
    frame(r,"ok");
    uint64_t prev=warp_updates;
    for(int i=0;i<LIMIT;i++)commands[i]=base;
    assert(!prepare_warps(r,LIMIT,LIMIT) && prev==warp_updates);
    for(int i=0;i<5;i++){
        list[i]=(Warp){1,1,8,8,i,5,45,75,1023};
        commands[i]=(Tile){0,0,0x83ff,i+1,0,0,255};
    }
    assert(!bind_pose(0,list,sizeof list));
    assert(!strcmp(prepare_warps(r,5,5),"warp_capacity") && !plane.used);
    event(0x2000);
    frame(r,"reset");
    assert(!plane.gpu && !plane.used);
    assert(!bind_pose(0,&pose,sizeof pose) && !send_tiles(&base,0));
    base.h=1;
    assert(!send_tiles(&base,1));frame(r,"ok");
    assert(banks[0].rgba && plane.used==1);
    for(int i=0;i<=CACHE_IDLE;i++)frame(r,"idle");
    assert(!plane.gpu && !banks[0].rgba && banks[0].length==1);
    assert(!send_tiles(&base,1));frame(r,"ok");
    integer=remove_slot;bytes=empty;text=display;
    assert(!atlas(NULL) && !banks[0].length && !banks[0].rgba && plane.retired);
    frame(r,"idle");
    assert(!plane.gpu && !plane.used && loaded==32);
    clear(NULL);frame(r,"idle");assert(!loaded && !resident);
    warp_stats(NULL);
    printf("PASS %d inverse samples, 361 angles, transparent multigrid clipping, warp limits, reuse and reset\n",tested);
}
int wmain(int argc,wchar_t **argv){
    fragments();
    assert(argc==2);
    HMODULE sdl=LoadLibraryExW(argv[1],NULL,LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR|LOAD_LIBRARY_SEARCH_SYSTEM32);
    assert(sdl);
    int (*init)(uint32_t);
    int (*set_env)(const char *,const char *,int);
    const char *(*error)(void);
    const char *(*video)(void);
    void *(*new_window)(const char *,int,int,int,int,uint32_t);
    void *(*new_renderer)(void *,int,uint32_t);
    void (*dispose_window)(void *);
    void (*unwatch)(int(*)(void *,void *),void *);
    void (*quit)(void);
#define SYM(var,sym) do {var=(__typeof__(var))GetProcAddress(sdl,"SDL_" #sym);assert(var);}while(0)
    SYM(init,Init);SYM(video,GetCurrentVideoDriver);SYM(quit,Quit);
    SYM(set_env,setenv);SYM(error,GetError);
    SYM(new_window,CreateWindow);SYM(new_renderer,CreateRenderer);
    SYM(dispose_window,DestroyWindow);SYM(dispose,DestroyRenderer);SYM(flip,RenderPresent);
    SYM(window_for,RenderGetWindow);SYM(window_title,GetWindowTitle);
    SYM(window_id,GetWindowID);SYM(window_flags,GetWindowFlags);
    SYM(window_by_id,GetWindowFromID);SYM(renderer_for,GetRenderer);
    SYM(renderer_info,GetRendererInfo);SYM(size_of,GetRendererOutputSize);
    SYM(target,GetRenderTarget);SYM(viewport,RenderGetViewport);SYM(scale,RenderGetScale);
    SYM(clipped,RenderIsClipEnabled);SYM(clip_rect,RenderGetClipRect);
    SYM(upload,CreateTextureFromSurface);SYM(destroy,DestroyTexture);
    SYM(nearest,SetTextureScaleMode);SYM(blend,SetTextureBlendMode);SYM(alpha,SetTextureAlphaMod);
    SYM(draw,RenderCopy);SYM(watch,AddEventWatch);SYM(unwatch,DelEventWatch);
    SYM(clear_frame,RenderClear);SYM(read_rgb,RenderReadPixels);SYM(push,PushEvent);
    SYM(create_surface,CreateRGBSurfaceWithFormat);SYM(release,FreeSurface);SYM(fill,FillRect);
    SYM(key_pixel,SetColorKey);
    SYM(make_texture,CreateTexture);SYM(update_texture,UpdateTexture);
    SYM(to_rgba,ConvertSurfaceFormat);SYM(user_clip,RenderSetClipRect);
    SYM(show,ShowWindow);SYM(hide,HideWindow);
#undef SYM
    integer=remove_slot;bytes=empty;text=display;
    assert(set_env("SDL_VIDEODRIVER","dummy",1)==0);
    if(init(0x20)){fprintf(stderr,"SDL_Init failed: %s\n",error());return 2;}
    assert(video() && !strcmp(video(),"dummy"));
    assert(QueryPerformanceFrequency(&freq));
    void *w=new_window("Dwarf Fortress test",0,0,64,48,0);
    assert(w);
    void *r=new_renderer(w,-1,1);
    assert(r);
    assert(MH_Initialize()==MH_OK);
    assert(MH_CreateHook((void *)flip,composite,(void**)&original_present)==MH_OK);
    assert(MH_CreateHook((void *)dispose,release_renderer,(void**)&destroy_renderer)==MH_OK);
    present=sample;
    assert(MH_EnableHook((void *)dispose)==MH_OK && MH_EnableHook((void *)flip)==MH_OK);
    watch(on_reset,NULL);

    put(0,16,0xff0000ff);
    tiles(5,0);frame(r,"ok");
    assert(drawn==5 && resident==1 && retained_pixels==256 && uploads==1 && hits==0 &&
           alpha_changes==1 && (first&0xffffff)==255);
    tiles(5,0);frame(r,"ok");
    assert(uploads==1 && hits==1 && alpha_changes==1);
    tiles(5,0);commands[0].opacity=commands[1].opacity=128;frame(r,"ok");
    assert(alpha_changes==3 && (first&255)==128);

    /* Retiring via the CPU API invalidates even if an allocator reuses a
     * surface address. No GPU calls on the submission path. */
    tiles(1,0);assert(!atlas(NULL) && count==0 && resident==1 && loaded==0);
    put(0,16,0xff00ff00);
    tiles(1,0);frame(r,"ok");
    assert(uploads==2 && evictions==1 && (first&0xffffff)==0xff00);
    for(int i=0;i<CACHE_IDLE;i++)frame(r,"idle");
    assert(resident==1);
    frame(r,"idle");assert(!resident && !retained_pixels);

    tiles(1,0);frame(r,"ok");
    for(uint32_t kind=0x2000;kind<=0x2001;kind++){
        uint64_t prev=generation;
        tiles(1,0);event(kind);frame(r,"reset");
        assert(!reset_pending && !drawn && !resident && generation==prev+1);
        tiles(1,0);frame(r,"ok");assert((first&0xffffff)==0xff00);
    }
    hide(w);tiles(1,0);frame(r,"window");assert(!resident && !drawn);
    show(w);tiles(1,0);frame(r,"rebind");assert(!resident && !drawn);
    tiles(1,0);frame(r,"ok");assert(resident==1);
    tiles(1,0);dispose(r);
    assert(!resident && !owner_renderer && !count && !strcmp(reason,"renderer_closed"));
    r=new_renderer(w,-1,1);assert(r);
    tiles(1,0);frame(r,"rebind");assert(!resident && !drawn);
    tiles(1,0);frame(r,"ok");assert((first&0xffffff)==0xff00);
    clear(NULL);assert(resident==1 && !loaded);
    frame(r,"idle");assert(!resident);

    /* The third 2048-square atlas cannot be retained with both prior ones.
     * Pin all live layers, then force LRU replacement on the next pass. */
    put(0,2048,0xff0000ff);put(1,2048,0xff00ff00);put(63,2048,0xffff0000);
    tiles(1,0);frame(r,"ok");
    tiles(1,1);frame(r,"ok");
    assert(resident==2 && retained_pixels==CACHE_PIXELS);
    uint64_t old_evictions=evictions;
    tiles(3,0);commands[0].slot=63;commands[1].slot=1;frame(r,"ok");
    assert(drawn==3 && !cache_slots[63].gpu && evictions==old_evictions &&
          (first&0xffffff)==0xff0000 && retained_pixels==CACHE_PIXELS);
    tiles(1,1);frame(r,"ok");
    tiles(1,63);frame(r,"ok");
    assert(evictions==old_evictions+1 && !cache_slots[0].gpu &&
           cache_slots[1].gpu && cache_slots[63].gpu && retained_pixels==CACHE_PIXELS);
    clear(NULL);frame(r,"idle");assert(!resident && !retained_pixels);
    cache(NULL);status(NULL);
    wide_sheet(r);
    affine(r);
    dispose(r);dispose_window(w);unwatch(on_reset,NULL);
    assert(MH_Uninitialize()==MH_OK);
    quit();FreeLibrary(sdl);
    puts("PASS dummy SDL2 texture lifetime, reset, renderer recreation, alpha, LRU and pinned overflow");
    return 0;
}
