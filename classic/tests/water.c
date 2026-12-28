/* Standalone CPU verification of the renderer's water tile subdivision. */
#include <assert.h>
#include <stdio.h>
#include <stdint.h>
typedef struct {int x,y,w,h;} Rect;
#include "../native/water.h"

static void check(Rect r, Rect cell){
    assert(r.x>=cell.x && r.y>=cell.y && r.w>0 && r.h>0);
    assert(r.x+r.w<=cell.x+cell.w && r.y+r.h<=cell.y+cell.h);
}
static int overlap(Rect a,Rect b){
    return a.x<b.x+b.w && b.x<a.x+a.w && a.y<b.y+b.h && b.y<a.y+a.h;
}
int main(void){
    WaterSlice parts[8];
    int sizes[]={1,2,3,4,5,7,8,9,12,15,16,31,64,101,1024,2048};
    unsigned checks=0;
    for(int i=0;i<16;i++)for(int j=0;j<16;j++)
    for(int k=0;k<16;k++)for(int m=0;m<16;m++)
    for(unsigned phase=0;phase<10;phase++){
        Rect src={13,35,sizes[i],sizes[j]},dst={200,777,sizes[k],sizes[m]};
        int n=water_slices(src,dst,phase,parts);
        ++checks;
        if(src.w<2||dst.w<2||src.h<4||dst.h<4||phase==0||phase>8){
            assert(!n);
            continue;
        }
        assert(n==6 || n==8);
        int input=0,output=0;
        for(int a=0;a<n;a++){
            check(parts[a].src,src); check(parts[a].dst,dst);
            input+=parts[a].src.w*parts[a].src.h;
            output+=parts[a].dst.w*parts[a].dst.h;
            for(int b=0;b<a;b++){
                assert(!overlap(parts[a].src,parts[b].src));
                assert(!overlap(parts[a].dst,parts[b].dst));
            }
        }
        assert(input==src.w*src.h && output==dst.w*dst.h);
    }
    printf("PASS %u water slices: source, destination, phase, scaling and no overlaps\n",checks);
    return 0;
}
