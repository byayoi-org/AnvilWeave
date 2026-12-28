/* Included by map.c. Except for the asynchronous SDL reset flag, all cache
 * state is protected by gate. Only the presenting thread creates, uses or
 * destroys SDL textures. CPU atlas changes merely retire the slot. */
enum { CACHE_PIXELS=8388608, CACHE_IDLE=180 };
typedef struct {
    void *gpu;
    uint64_t last_use;
    int pixels,opacity,retired,rgba;
} CachedTexture;
static CachedTexture cache_slots[SLOTS];
static int resident,retained_pixels;
static uint64_t uploads,hits,evictions,invalidations,alpha_changes;
static void (*destroy_renderer)(void *);
static void (*watch)(int (*)(void *,void *),void *);
static volatile LONG reset_pending;

static int on_reset(void *unused,void *event){
    (void)unused;
    uint32_t type;
    memcpy(&type,event,sizeof type);
    /* SDL_RENDER_TARGETS_RESET and SDL_RENDER_DEVICE_RESET. This callback
     * may run inside SDL on a different thread or under gate. */
    if(type==0x2000 || type==0x2001)InterlockedExchange(&reset_pending,1);
    return 1;
}

static void forget_texture(CachedTexture *t,int live){
    if(!t->gpu)return;
    if(live)destroy(t->gpu);
    retained_pixels-=t->pixels;
    --resident;
    ++evictions;
    *t=(CachedTexture){0};
}

static void invalidate_cache(int live){
    discard_plane(live);
    for(int i=0;i<SLOTS;i++)forget_texture(&cache_slots[i],live);
    ++invalidations;
}

static void release_renderer(void *renderer){
    AcquireSRWLockExclusive(&gate);
    if(renderer && (uintptr_t)renderer==owner_renderer){
        /* SDL will free all renderer-owned textures itself. Clear references
         * before any future renderer can reuse this address or window ID. */
        invalidate_cache(0);
        owner_renderer=0;
        owner_id=0;
        count=drawn=clipped_count=0;
        reason="renderer_closed";
    }
    ReleaseSRWLockExclusive(&gate);
    destroy_renderer(renderer);
}

static void cache_maintenance(void){
    maintain_warps(CACHE_IDLE);
    if(!resident)return;
    for(int i=0;i<SLOTS;i++){
        CachedTexture *t=&cache_slots[i];
        if(t->gpu && (t->retired || frames-t->last_use>CACHE_IDLE))forget_texture(t,1);
    }
}

static CachedTexture *acquire_texture(void *renderer,int i,uint64_t needed,CachedTexture *scratch){
    CachedTexture *slot=&cache_slots[i];
    if(slot->gpu && dynamic_rows[i].enabled && dynamic_rows[i].end){
        Surface *im=sheet[i].image;
        int first=dynamic_rows[i].top;
        Rect area={0,first,im->w,dynamic_rows[i].end-first};
        if(!slot->rgba || update_texture(slot->gpu,&area,
              (uint8_t*)im->pixels+first*im->pitch,im->pitch)){
            forget_texture(slot,1); /* Fall back to a full upload. */
        }else dynamic_rows[i].end=0;
    }
    if(slot->gpu){
        slot->last_use=frames;
        ++hits;
        return slot;
    }
    Surface *image=sheet[i].image;
    int pixels=image->w*image->h;
    /* Evict the coldest unreferenced atlas first. Every texture needed by
     * this frame, even one later in layer order, is pinned until present. */
    while(retained_pixels+pixels>CACHE_PIXELS){
        CachedTexture *oldest=NULL;
        for(int j=0;j<SLOTS;j++){
            CachedTexture *candidate=&cache_slots[j];
            if(!candidate->gpu || (needed&(UINT64_C(1)<<j)))continue;
            if(!oldest || candidate->last_use<oldest->last_use)oldest=candidate;
        }
        if(!oldest)break;
        forget_texture(oldest,1);
    }
    void *gpu=NULL;
    int rgba=0;
    if(dynamic_rows[i].enabled){
        gpu=make_texture(renderer,WARP_RGBA,0,image->w,image->h);
        if(gpu && update_texture(gpu,NULL,image->pixels,image->pitch)){
            destroy(gpu);gpu=NULL;
        }
        rgba=gpu!=NULL;
    }
    if(!gpu)gpu=upload(renderer,image);
    if(gpu)dynamic_rows[i].end=0;
    if(!gpu)return NULL;
    if(nearest(gpu,0) || blend(gpu,1)){destroy(gpu);return NULL;}
    ++uploads;
    CachedTexture *t=scratch;
    if(retained_pixels+pixels<=CACHE_PIXELS){
        t=slot;
        retained_pixels+=pixels;
        ++resident;
    }
    *t=(CachedTexture){gpu,frames,pixels,-1,0,rgba};
    return t;
}

static int cache(LState *L){
    char out[192];
    AcquireSRWLockShared(&gate);
    snprintf(out,sizeof out,"%d %d %d %llu %llu %llu %llu %llu %d",
        resident,retained_pixels,CACHE_PIXELS,(unsigned long long)uploads,
        (unsigned long long)hits,(unsigned long long)evictions,
        (unsigned long long)invalidations,(unsigned long long)alpha_changes,CACHE_IDLE);
    ReleaseSRWLockShared(&gate);
    text(L,out);return 1;
}
