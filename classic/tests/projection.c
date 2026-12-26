/* Standalone projection test. No game, renderer, Lua VM or MinHook needed.
 * zig cc -O2 -std=c11 tests/projection.c -o projection-test.exe
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
enum { LIMIT=32768, SLOTS=64 };
#include "../native/projection.h"
#define assert(expr) do { if(!(expr)){fprintf(stderr,"FAIL %d: %s\n",__LINE__,#expr);exit(1);} } while(0)

static Projection v={12,33,0,4,8,12,20,40,131,89,70,65};
static WorldTile input[MAX_INPUT];
static CellMask rects[MAX_RECTS];
static Tile output[LIMIT];
static int16_t grid[MAX_MASK_CELLS];
static size_t visible,hidden;

static const char *run(size_t count,size_t masks){
    ProjectPlan p;
    const char *error=projection_plan(&p,count*sizeof(WorldTile),(const char*)&v,
                                      sizeof v,masks*sizeof(CellMask));
    if(error)return error;
    return project_tiles(&p,(const char*)input,(const char*)rects,output,grid,&visible,&hidden);
}

/* A deliberately independent per-tile, per-rectangle reference. */
static void compare(size_t count,size_t masks){
    assert(!run(count,masks));
    size_t written=0,skipped=0;
    for(size_t i=0;i<count;i++){
        WorldTile t=input[i];
        if(!t.opacity || t.x<v.x1 || t.x>v.x2 || t.y<v.y1 || t.y>v.y2 ||
           (t.x==(uint32_t)v.mouse_x && t.y==(uint32_t)v.mouse_y))continue;
        int64_t sx=(int64_t)t.x-v.left,sy=(int64_t)t.y-v.top;
        int blocked=0;
        for(size_t j=0;j<masks;j++){
            CellMask r=rects[j];
            if(sx>=r.x && sx<r.x+r.w && sy>=r.y && sy<r.y+r.h){blocked=1;break;}
        }
        if(blocked){skipped++;continue;}
        assert(written<visible);
        Tile tile=output[written++];
        assert(tile.x==v.ox+sx*v.cw && tile.y==v.oy+sy*v.ch);
        assert(tile.w==v.cw && tile.h==v.ch);
        assert(tile.index==t.index && tile.slot==t.slot && tile.opacity==t.opacity);
    }
    assert(written==visible && skipped==hidden);
}

static uint32_t seed=711;
static uint32_t rng(void){
    seed=seed*1664525u+1013904223u;
    return seed;
}

int main(void){
    {
        const uint16_t lut[]={65535,0,1234};
        Tile *src=malloc(sizeof output);
        assert(src);
        for(int i=0;i<LIMIT;i++)src[i]=(Tile){i,12,16,16,i%3,5,123};
        assert(remap_tiles(output,(const char*)src,sizeof output,(const char*)lut,sizeof lut));
        for(int i=0;i<LIMIT;i++){
            Tile expected=src[i];
            assert(expected.index==i%3);
            expected.index=lut[expected.index];
            assert(!memcmp(&output[i],&expected,sizeof(Tile)));
        }
        assert(!remap_tiles(output,(const char*)src,sizeof output-1,(const char*)lut,sizeof lut));
        assert(!remap_tiles(output,(const char*)src,sizeof output,(const char*)lut,5));
        assert(!remap_tiles(output,(const char*)src,sizeof output,(const char*)lut,4));
        assert(!remap_tiles(output,(const char*)src,sizeof output+12,(const char*)lut,sizeof lut));
        free(src);
        puts("PASS animated palette remap: 32768 commands, input isolation, invalid sizes and indices");
    }
    Projection initial=v;
    compare(0,0);
    for(int i=0;i<5600;i++)
        input[i]=(WorldTile){20+i%112,40+i/112,i,i%64,255};
    rects[0]=(CellMask){0,55,33,4};
    rects[1]=(CellMask){33,56,28,10};
    compare(5600,2);
    assert(visible==5521 && hidden==78);
    for(int step=0;step<256;step++){
        v.left=(int)(rng()%57)-8;
        v.top=(int)(rng()%72)-6;
        v.x1=v.left+8;v.x2=v.x1+111;
        v.y1=v.top+7;v.y2=v.y1+49;
        v.cw=8+step%3;v.ch=12+step%5;
        v.ox=rng()%8;v.oy=rng()%12;
        v.mouse_x=v.left+step%150;v.mouse_y=v.top+step%66;
        size_t masks=step%40;
        for(size_t j=0;j<masks;j++)
            rects[j]=(CellMask){rng()%150,rng()%66,1+rng()%64,1+rng()%26};
        for(int j=0;j<64;j++)input[rng()%5600].opacity=(uint8_t)rng();
        compare(5600,masks);
    }
    v=initial;
    for(size_t j=0;j<MAX_RECTS;j++)rects[j]=(CellMask){0,0,32768,32768};
    for(size_t i=0;i<MAX_INPUT;i++)input[i]=(WorldTile){20,40,65535,63,128};
    assert(!run(MAX_INPUT,MAX_RECTS) && hidden==MAX_INPUT && !visible);
    assert(!run(LIMIT,0) && visible==LIMIT && !hidden);
    assert(!strcmp(run(LIMIT+1,0),"capacity"));
    assert(!strcmp(run(MAX_INPUT+1,0),"capacity"));
    assert(!strcmp(run(1,MAX_RECTS+1),"capacity"));
    for(size_t i=LIMIT;i<MAX_INPUT;i++)input[i].opacity=0;
    compare(MAX_INPUT,0);
    input[0].x=UINT32_MAX;
    assert(!strcmp(run(1,0),"projection"));
    input[0].x=v.x1;input[0].slot=64;
    assert(!strcmp(run(1,0),"projection"));
    input[0].slot=0;
    rects[0].x=UINT32_MAX;
    assert(!strcmp(run(1,1),"projection"));
    v.x2=INT32_MAX;v.left=INT32_MIN;
    assert(!strcmp(run(1,0),"projection"));
    v=initial;v.cw=0;
    assert(!strcmp(run(1,0),"projection"));
    v=initial;v.oy=UINT32_MAX;
    assert(!strcmp(run(1,0),"projection"));
    v=(Projection){INT32_MAX-1,-1,0,0,1,1,INT32_MAX-1,0,INT32_MAX,1,-1,-1};
    input[0]=(WorldTile){INT32_MAX,0,1,0,255};
    compare(1,0);
    v=(Projection){0,0,0,0,1,1,0,0,32767,32767,-1,-1};
    assert(!strcmp(run(1,1),"capacity"));
    ProjectPlan plan;
    assert(!strcmp(projection_plan(&plan,13,"",48,0),"projection"));
    assert(!strcmp(projection_plan(&plan,12,"",47,0),"projection"));
    assert(!strcmp(projection_plan(&plan,12,"",48,1),"projection"));
    puts("PASS projection: 256 camera/mask comparisons, 65536 inputs, 32768 outputs, overlap and invalid bounds");
    return 0;
}
