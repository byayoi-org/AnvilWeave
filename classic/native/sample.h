/* Test binary only. No arbitrary file or window handles from Lua. */
#define COBJMACROS
#include <d3d11.h>
static ID3D11Device *(*qa_device)(void *);
static int (*qa_flush)(void *);
static int (*readpixels)(void *,const Rect *,uint32_t,void *,int);
static const char *(*qa_error)(void);
static void (*resize)(void *,int,int);
static int (*set_clip)(void *,const Rect *);
static Rect pending_clip;
static volatile LONG shot,request;
static int capture_id;
static int qa_clip(LState *L){
    int64_t x=integer(L,1),y=integer(L,2),w=integer(L,3),h=integer(L,4);
    if(x<0||y<0||x>32768||y>32768||w<1||h<1||w>32768||h>32768){
        text(L,"clip");return 1;
    }
    AcquireSRWLockExclusive(&gate);
    pending_clip=(Rect){(int)x,(int)y,(int)w,(int)h};
    ReleaseSRWLockExclusive(&gate);
    return 0;
}
/* Restrict an existing clip, never enlarge it. Called under gate. */
static int qa_apply_clip(void *r,Rect *clip,int enabled){
    if(!pending_clip.w)return 0;
    Rect test=pending_clip;
    pending_clip=(Rect){0};
    if(enabled){
        int64_t right=(int64_t)clip->x+clip->w,bottom=(int64_t)clip->y+clip->h;
        int x2=test.x+test.w,y2=test.y+test.h;
        if(clip->x>test.x)test.x=clip->x;
        if(clip->y>test.y)test.y=clip->y;
        if(right< x2)x2=right>0?(int)right:0;
        if(bottom< y2)y2=bottom>0?(int)bottom:0;
        test.w=x2>test.x?x2-test.x:0;
        test.h=y2>test.y?y2-test.y:0;
    }
    if(set_clip(r,&test)!=0)return -1;
    *clip=(Rect){0};
    if(clipped(r))clip_rect(r,clip);
    return 1;
}
static int qa_capture(LState *L){
    int64_t id=integer(L,1);
    if(id>0&&id<10000) InterlockedExchange(&shot,(LONG)id);
    return 0;
}
static int qa_resize(LState *L){
    int64_t w=integer(L,1),h=integer(L,2);
    if(w>=800&&w<=2560&&h>=600&&h<=1440)InterlockedExchange(&request,(LONG)(w*65536+h));
    return 0;
}
/* SDL 2.26.2's D3D11_RenderReadPixels obtains a render-target view without
 * releasing it, preventing the next ResizeBuffers. Read the bound target via
 * SDL's device accessor and release every acquired reference in this frame.
 * Do not change the target, renderer state, window or texture ownership. */
static int qa_read_d3d11(void *renderer,int w,int h,uint8_t *dst){
    static const GUID texture2d={0x6f15aaf2,0xd208,0x4e89,{0x9a,0xb4,0x48,0x95,0x35,0xd3,0x4f,0x9c}};
    if(qa_flush(renderer))return -1;
    ID3D11Device *dev=qa_device(renderer);
    ID3D11DeviceContext *ctx=NULL;
    ID3D11RenderTargetView *view=NULL;
    ID3D11Resource *src=NULL;
    ID3D11Texture2D *tex=NULL,*copy=NULL;
    D3D11_TEXTURE2D_DESC d={0};
    D3D11_MAPPED_SUBRESOURCE map={0};
    int result=-1;
    if(!dev)return -1;
    ID3D11Device_GetImmediateContext(dev,&ctx);
    if(!ctx)goto done;
    ID3D11DeviceContext_OMGetRenderTargets(ctx,1,&view,NULL);
    if(!view)goto done;
    ID3D11RenderTargetView_GetResource(view,&src);
    if(!src || FAILED(ID3D11Resource_QueryInterface(src,&texture2d,(void**)&tex)))goto done;
    ID3D11Texture2D_GetDesc(tex,&d);
    if(d.Width!=(UINT)w || d.Height!=(UINT)h || d.SampleDesc.Count!=1 ||
       d.MipLevels!=1 || d.ArraySize!=1 ||
       (d.Format!=DXGI_FORMAT_B8G8R8A8_UNORM && d.Format!=DXGI_FORMAT_R8G8B8A8_UNORM))goto done;
    d.Usage=D3D11_USAGE_STAGING;
    d.CPUAccessFlags=D3D11_CPU_ACCESS_READ;
    d.BindFlags=d.MiscFlags=0;
    if(FAILED(ID3D11Device_CreateTexture2D(dev,&d,NULL,&copy)))goto done;
    ID3D11DeviceContext_CopyResource(ctx,(ID3D11Resource*)copy,src);
    if(FAILED(ID3D11DeviceContext_Map(ctx,(ID3D11Resource*)copy,0,D3D11_MAP_READ,0,&map)))goto done;
    for(int y=0;y<h;y++){
        const uint8_t *from=(const uint8_t*)map.pData+(size_t)y*map.RowPitch;
        uint8_t *to=dst+(size_t)y*w*4;
        if(d.Format==DXGI_FORMAT_R8G8B8A8_UNORM)memcpy(to,from,w*4);
        else for(int x=0;x<4*w;x+=4){
            to[x]=from[x+2];to[x+1]=from[x+1];to[x+2]=from[x];to[x+3]=from[x+3];
        }
    }
    ID3D11DeviceContext_Unmap(ctx,(ID3D11Resource*)copy,0);
    result=0;
done:
    if(copy)ID3D11Texture2D_Release(copy);
    if(tex)ID3D11Texture2D_Release(tex);
    if(src)ID3D11Resource_Release(src);
    if(view)ID3D11RenderTargetView_Release(view);
    if(ctx)ID3D11DeviceContext_Release(ctx);
    ID3D11Device_Release(dev);
    return result;
}
static void snap(void *r,int w,int h,const char *part){
    if(w<1||w>4096||h<1||h>2160)return;
    size_t n=4*(size_t)w*h;
    uint8_t *buf=calloc(1,n);
    if(!buf)return;
    int d3d=strcmp(backend,"direct3d11")==0;
    if(!(d3d?qa_read_d3d11(r,w,h,buf):readpixels(r,NULL,0x16762004,buf,w*4))){
        char name[96];snprintf(name,sizeof name,"../frames/%d-%s.rgba",capture_id,part);
        FILE *f=fopen(name,"wb");
        if(f){fwrite(&w,4,1,f);fwrite(&h,4,1,f);fwrite(buf,n,1,f);fclose(f);}
    }else{
        const char *why=d3d?"D3D11 target not readable":qa_error();
        FILE *f=fopen("../frames/capture-errors.log","a");
        if(f){fprintf(f,"%d %s %.256s\n",capture_id,part,why?why:"unknown");fclose(f);}
    }
    free(buf);
}
static void qa_begin(void *r,int w,int h){
    capture_id=InterlockedExchange(&shot,0);
    if(capture_id)snap(r,w,h,"before");
}
static LONG qa_end(void *r,int w,int h,int n,const char *msg){
    if(capture_id){
        snap(r,w,h,"after");
        FILE *f=fopen("../frames/shots.log","a");
        if(f){fprintf(f,"%d %d %d %d %s\n",capture_id,w,h,n,msg);fclose(f);}
    }
    return InterlockedExchange(&request,0);
}
