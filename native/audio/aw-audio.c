// AW short sound backend for Windows x64. The public Lua layer supplies
// validated PCM. No filenames, DF objects, callbacks or pointers cross this API.
#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <objbase.h>
#include <xaudio2.h>
#include <stdint.h>
#include <string.h>

typedef struct lua_State lua_State;
typedef int (*LuaFunction)(lua_State *);
typedef HRESULT (WINAPI *CreateEngine)(IXAudio2 **, UINT32, XAUDIO2_PROCESSOR);

// DFHack 53.17 r1/r2 export the public Lua 5.3 API with MSVC C++ names.
// Resolve exact signatures only. Do not load a second Lua runtime.
static void *(*newuserdata)(lua_State *,size_t);
static int (*newmetatable)(lua_State *,const char *);
static int (*setmetatable)(lua_State *,int);
static void *(*checkudata)(lua_State *,int,const char *);
static int64_t (*checkinteger)(lua_State *,int);
static double (*checknumber)(lua_State *,int);
static const char *(*checkstring)(lua_State *,int,size_t *);
static void (*pushvalue)(lua_State *,int);
static void (*pushboolean)(lua_State *,int);
static const char *(*pushstring)(lua_State *,const char *);
static void (*pushclosure)(lua_State *,LuaFunction,int);
static void (*createtable)(lua_State *,int,int);
static void (*setfield)(lua_State *,int,const char *);

#define CONTEXT "anvilweave.audio.v1"
#define UPVALUE_1 (-1001001)
#define MAX_VOICES 8
typedef struct {
    IXAudio2SourceVoice *voice;
    BYTE *data;
} Slot;

typedef struct {
    HMODULE library;
    IXAudio2 *engine;
    IXAudio2MasteringVoice *master;
    Slot slots[MAX_VOICES];
} Mixer;

static void release_slot(Slot *s) {
    // DestroyVoice waits for the engine to finish reading the submitted bytes.
    if (s->voice) IXAudio2SourceVoice_DestroyVoice(s->voice);
    if (s->data) HeapFree(GetProcessHeap(),0,s->data);
    s->voice=NULL;
    s->data=NULL;
}

static void close_mixer(Mixer *m) {
    for (int i=0;i<MAX_VOICES;i++) release_slot(&m->slots[i]);
    if (m->master) IXAudio2MasteringVoice_DestroyVoice(m->master);
    if (m->engine) IXAudio2_Release(m->engine);
    if (m->library) FreeLibrary(m->library);
    ZeroMemory(m,sizeof(*m));
}

static const char *open_mixer(Mixer *m) {
    if (m->master) return NULL;
    m->library=LoadLibraryExW(L"XAudio2_9.dll",NULL,LOAD_LIBRARY_SEARCH_SYSTEM32);
    CreateEngine create=m->library ? (CreateEngine)GetProcAddress(m->library,"XAudio2Create") : NULL;
    if (!create) { close_mixer(m); return "unsupported"; }
    // Balance COM on the calling thread, including when a Lua console and
    // the simulation run on different threads. An existing STA is usable.
    HRESULT co=CoInitializeEx(NULL,COINIT_MULTITHREADED);
    if (FAILED(co) && co!=RPC_E_CHANGED_MODE) { close_mixer(m); return "no_device"; }
    HRESULT hr=create(&m->engine,0,XAUDIO2_DEFAULT_PROCESSOR);
    if (SUCCEEDED(hr)) {
        hr=IXAudio2_CreateMasteringVoice(m->engine,&m->master,0,0,0,NULL,NULL,AudioCategory_GameEffects);
    }
    if (FAILED(hr)) close_mixer(m);
    if (SUCCEEDED(co)) CoUninitialize();
    return FAILED(hr) ? "no_device" : NULL;
}

static Slot *slot(lua_State *L,Mixer *m) {
    int64_t n=checkinteger(L,1);
    return n>=1 && n<=MAX_VOICES ? &m->slots[n-1] : NULL;
}
static int failure(lua_State *L,const char *reason) {
    pushboolean(L,0);
    pushstring(L,reason);
    return 2;
}

static int play(lua_State *L) {
    Mixer *m=checkudata(L,UPVALUE_1,CONTEXT);
    Slot *s=slot(L,m);
    size_t size=0;
    const char *pcm=checkstring(L,2,&size);
    int64_t rate=checkinteger(L,3),channels=checkinteger(L,4);
    double gain=checknumber(L,5);
    if (!s || rate<8000 || rate>48000 || channels<1 || channels>2 ||
        !size || size>1048576 || size%(2*channels) || size>(size_t)(rate*channels*10) ||
        !(gain>=0 && gain<=1)) return failure(L,"invalid_pcm");
    if (s->voice) return failure(L,"busy");
    const char *why=open_mixer(m);
    if (why) return failure(L,why);
    WAVEFORMATEX fmt={WAVE_FORMAT_PCM,(WORD)channels,(DWORD)rate,(DWORD)(rate*channels*2),
        (WORD)(channels*2),16,0};
    s->data=HeapAlloc(GetProcessHeap(),0,size);
    if (!s->data) return failure(L,"memory");
    memcpy(s->data,pcm,size);
    XAUDIO2_BUFFER buffer={0};
    buffer.Flags=XAUDIO2_END_OF_STREAM;
    buffer.AudioBytes=(UINT32)size;
    buffer.pAudioData=s->data;
    HRESULT hr=IXAudio2_CreateSourceVoice(m->engine,&s->voice,&fmt,0,1.0f,NULL,NULL,NULL);
    if (SUCCEEDED(hr)) hr=IXAudio2SourceVoice_SetVolume(s->voice,(float)gain,0);
    if (SUCCEEDED(hr)) hr=IXAudio2SourceVoice_SubmitSourceBuffer(s->voice,&buffer,NULL);
    if (SUCCEEDED(hr)) hr=IXAudio2SourceVoice_Start(s->voice,0,0);
    if (FAILED(hr)) { release_slot(s); return failure(L,"play_failed"); }
    pushboolean(L,1);
    return 1;
}

static int active(lua_State *L) {
    Slot *s=slot(L,checkudata(L,UPVALUE_1,CONTEXT));
    XAUDIO2_VOICE_STATE state={0};
    if (s && s->voice) IXAudio2SourceVoice_GetState(s->voice,&state,XAUDIO2_VOICE_NOSAMPLESPLAYED);
    pushboolean(L,state.BuffersQueued>0);
    return 1;
}

static int volume(lua_State *L) {
    Slot *s=slot(L,checkudata(L,UPVALUE_1,CONTEXT));
    double gain=checknumber(L,2);
    pushboolean(L,s && s->voice && gain>=0 && gain<=1 &&
        SUCCEEDED(IXAudio2SourceVoice_SetVolume(s->voice,(float)gain,0)));
    return 1;
}

static int stop(lua_State *L) {
    Slot *s=slot(L,checkudata(L,UPVALUE_1,CONTEXT));
    if (s) release_slot(s);
    pushboolean(L,s!=NULL);
    return 1;
}
static int close_audio(lua_State *L) {
    close_mixer(checkudata(L,UPVALUE_1,CONTEXT));
    return 0;
}
static int finalize(lua_State *L) {
    close_mixer(checkudata(L,1,CONTEXT));
    return 0;
}

__declspec(dllexport) int luaopen_anvilweave_audio(lua_State *L) {
    HMODULE lua=GetModuleHandleW(L"lua53.dll");
    if (!lua) return 0;
#define BIND(field,symbol) do { \
    field=(__typeof__(field))GetProcAddress(lua,symbol); \
    if (!field) return 0; \
} while (0)
    BIND(newuserdata,"?lua_newuserdata@@YAPEAXPEAUlua_State@@_K@Z");
    BIND(newmetatable,"?luaL_newmetatable@@YAHPEAUlua_State@@PEBD@Z");
    BIND(setmetatable,"?lua_setmetatable@@YAHPEAUlua_State@@H@Z");
    BIND(checkudata,"?luaL_checkudata@@YAPEAXPEAUlua_State@@HPEBD@Z");
    BIND(checkinteger,"?luaL_checkinteger@@YA_JPEAUlua_State@@H@Z");
    BIND(checknumber,"?luaL_checknumber@@YANPEAUlua_State@@H@Z");
    BIND(checkstring,"?luaL_checklstring@@YAPEBDPEAUlua_State@@HPEA_K@Z");
    BIND(pushvalue,"?lua_pushvalue@@YAXPEAUlua_State@@H@Z");
    BIND(pushboolean,"?lua_pushboolean@@YAXPEAUlua_State@@H@Z");
    BIND(pushstring,"?lua_pushstring@@YAPEBDPEAUlua_State@@PEBD@Z");
    BIND(pushclosure,"?lua_pushcclosure@@YAXPEAUlua_State@@P6AH0@ZH@Z");
    BIND(createtable,"?lua_createtable@@YAXPEAUlua_State@@HH@Z");
    BIND(setfield,"?lua_setfield@@YAXPEAUlua_State@@HPEBD@Z");
#undef BIND
    Mixer *m=newuserdata(L,sizeof(*m));
    ZeroMemory(m,sizeof(*m));
    newmetatable(L,CONTEXT);
    pushclosure(L,finalize,0);
    setfield(L,-2,"__gc");
    setmetatable(L,-2);
    createtable(L,0,5);
#define METHOD(name,fn) do { pushvalue(L,-2); pushclosure(L,fn,1); setfield(L,-2,name); } while (0)
    METHOD("play",play);
    METHOD("active",active);
    METHOD("volume",volume);
    METHOD("stop",stop);
    METHOD("close",close_audio);
#undef METHOD
    return 1;
}
