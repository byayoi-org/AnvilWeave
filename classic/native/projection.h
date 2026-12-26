/* Pure projection, shared by the Lua entry point and the standalone test.
 * All coordinates up to the final pixel conversion are whole map cells.
 * The caller supplies scratch space for one invocation only. */
typedef struct {uint16_t x,y,w,h,index; uint8_t slot,opacity;} Tile;
typedef struct {uint32_t x,y; uint16_t index; uint8_t slot,opacity;} WorldTile;
typedef struct {uint32_t x,y,w,h;} CellMask;
typedef struct {
    int32_t left,top;
    uint32_t ox,oy,cw,ch,x1,y1,x2,y2;
    int32_t mouse_x,mouse_y;
} Projection;
_Static_assert(sizeof(Tile)==12 && sizeof(WorldTile)==12 &&
    sizeof(Projection)==48 && sizeof(CellMask)==16,"projection packet ABI");

/* Palette lookup on a private copy of the last projected geometry.
 * The SDL command queue and retained projection remain immutable here. */
static int remap_tiles(Tile *dest,const char *src,size_t len,const char *map,size_t bytes){
    if(!bytes || (bytes&1) || bytes>131072 || len%sizeof(Tile) || len>LIMIT*sizeof(Tile))return 0;
    for(size_t i=0;i<len/sizeof(Tile);i++){
        Tile t;
        memcpy(&t,src+i*sizeof(Tile),sizeof t);
        size_t off=(size_t)t.index*2;
        if(off>=bytes)return 0;
        memcpy(&t.index,map+off,2);
        dest[i]=t;
    }
    return 1;
}

enum { MAX_INPUT=65536, MAX_RECTS=2048, MAX_MASK_CELLS=1048576, MAX_SCREEN=32768 };
typedef struct {
    Projection v;
    uint32_t stride,rows;
    size_t records,rects,mask_cells;
} ProjectPlan;

static const char *projection_plan(ProjectPlan *plan,size_t size,const char *meta,size_t meta_size,size_t mask_size){
    if(meta_size!=sizeof(Projection) || size%sizeof(WorldTile) || mask_size%sizeof(CellMask))
        return "projection";
    if(size/sizeof(WorldTile)>MAX_INPUT || mask_size/sizeof(CellMask)>MAX_RECTS)
        return "capacity";
    Projection v;
    memcpy(&v,meta,sizeof v);
    /* Validate the entire safe area, even if this batch misses it. Signed
     * camera offsets allow letterboxing at the western/northern map edges. */
    if(!v.cw || !v.ch || v.cw>MAX_SCREEN || v.ch>MAX_SCREEN ||
       v.x2>INT32_MAX || v.y2>INT32_MAX || v.x1>v.x2 || v.y1>v.y2 ||
       (int64_t)v.x1<v.left || (int64_t)v.y1<v.top ||
       v.ox+((int64_t)v.x2-v.left+1)*v.cw>MAX_SCREEN ||
       v.oy+((int64_t)v.y2-v.top+1)*v.ch>MAX_SCREEN)
        return "projection";
    uint32_t stride=v.x2-v.x1+1,rows=v.y2-v.y1+1;
    size_t cells=mask_size?(size_t)stride*rows:0;
    if(cells>MAX_MASK_CELLS)return "capacity";
    *plan=(ProjectPlan){v,stride,rows,size/sizeof(WorldTile),mask_size/sizeof(CellMask),cells};
    return NULL;
}

/* Use a difference grid for arbitrarily overlapping panels. At most four
 * writes per clipped rectangle plus one pass over the displayable cells.
 * Every intermediate difference is bounded by MAX_RECTS, fitting int16_t. */
static int projection_mask(const ProjectPlan *plan,const char *masks,int16_t *grid){
    const Projection *v=&plan->v;
    uint32_t left=(uint32_t)((int64_t)v->x1-v->left),top=(uint32_t)((int64_t)v->y1-v->top);
    uint32_t stride=plan->stride,rows=plan->rows;
    memset(grid,0,plan->mask_cells*sizeof(*grid));
    for(size_t i=0;i<plan->rects;i++){
        CellMask r;
        memcpy(&r,masks+i*sizeof r,sizeof r);
        if(!r.w || !r.h || (uint64_t)r.x+r.w>MAX_SCREEN || (uint64_t)r.y+r.h>MAX_SCREEN)return 0;
        if(r.x>=left+stride || r.y>=top+rows || r.x+r.w<=left || r.y+r.h<=top)continue;
        uint32_t x1=r.x>left?r.x-left:0,y1=r.y>top?r.y-top:0;
        uint32_t x2=r.x+r.w-left,y2=r.y+r.h-top;
        grid[y1*stride+x1]++;
        if(x2<stride)grid[y1*stride+x2]--;
        if(y2<rows){
            grid[y2*stride+x1]--;
            if(x2<stride)grid[y2*stride+x2]++;
        }
    }
    for(uint32_t y=0;y<rows;y++){
        int row=0;
        for(uint32_t i=y*stride,end=i+stride;i<end;i++){
            row+=grid[i];
            grid[i]=(int16_t)(row+(y?grid[i-stride]:0));
        }
    }
    return 1;
}

static const char *project_tiles(const ProjectPlan *plan,const char *world,const char *masks,
        Tile *out,int16_t *grid,size_t *visible,size_t *occluded){
    if(plan->rects && !projection_mask(plan,masks,grid))return "projection";
    const Projection v=plan->v;
    size_t n=0,hidden=0;
    for(size_t i=0;i<plan->records;i++){
        WorldTile t;
        memcpy(&t,world+i*sizeof t,sizeof t);
        if(t.x>INT32_MAX || t.y>INT32_MAX || t.slot>=SLOTS)return "projection";
        if(!t.opacity || t.x<v.x1 || t.y<v.y1 || t.x>v.x2 || t.y>v.y2 ||
           ((int32_t)t.x==v.mouse_x && (int32_t)t.y==v.mouse_y))continue;
        if(plan->rects && grid[(t.y-v.y1)*plan->stride+(t.x-v.x1)]){
            hidden++;
            continue;
        }
        if(n==LIMIT)return "capacity";
        uint16_t x=(uint16_t)(v.ox+((int64_t)t.x-v.left)*v.cw);
        uint16_t y=(uint16_t)(v.oy+((int64_t)t.y-v.top)*v.ch);
        out[n++]=(Tile){x,y,(uint16_t)v.cw,(uint16_t)v.ch,t.index,t.slot,t.opacity};
    }
    *visible=n; *occluded=hidden;
    return NULL;
}
