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
static uint32_t first;
enum { RGBA32=0x16762004 };

static void sample(void *r){
    Rect one={0,0,1,1};
    assert(!read_rgb(r,&one,RGBA32,&first,4));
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
    dispose(r);dispose_window(w);unwatch(on_reset,NULL);
    assert(MH_Uninitialize()==MH_OK);
    quit();FreeLibrary(sdl);
    puts("PASS dummy SDL2 texture lifetime, reset, renderer recreation, alpha, LRU and pinned overflow");
    return 0;
}
