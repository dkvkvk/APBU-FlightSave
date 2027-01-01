// Local TJMultiplayerSave UI adapter. Read on the game thread, never cache widget
// pointers across calls. Only the page and placement of the save button leave it.
// ALL PASSENGERS BUCKLE UP Demo 1.0.0-69052845, UE4SS 4.0, Win64.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>

typedef const unsigned char *View;
typedef int64_t I;
typedef struct {
    void *(*init)(void *,void *);
    void (*finish)(void *);
    int (*count)(void *);
    I (*take)(void *,int);
    void (*push)(void *,I);
} LuaAPI;

static LuaAPI api;
static View game;
static int prepared;
static int match_image(HMODULE module,DWORD stamp,DWORD image_size) {
    if (!module) return 0;
    const IMAGE_DOS_HEADER *dos=(const IMAGE_DOS_HEADER*)module;
    if (dos->e_magic!=IMAGE_DOS_SIGNATURE) return 0;
    const IMAGE_NT_HEADERS64 *pe=(const IMAGE_NT_HEADERS64*)((View)module+dos->e_lfanew);
    return pe->Signature==IMAGE_NT_SIGNATURE &&
           pe->FileHeader.Machine==IMAGE_FILE_MACHINE_AMD64 &&
           pe->FileHeader.TimeDateStamp==stamp &&
           pe->OptionalHeader.SizeOfImage==image_size;
}
static int prepare(void) {
    if (prepared) return prepared>0;
    prepared=-1;
    HMODULE ue=GetModuleHandleW(L"UE4SS.dll");
    HMODULE exe=GetModuleHandleW(NULL);
    if (!match_image(ue,0x6af51acf,0x13d4000) ||
        !match_image(exe,0xd8dca62a,0xa6e2000)) return 0;
    // Exported RC::LuaMadeSimple API. Use the interpreter supplied by UE4SS.
    api.init=(void *)GetProcAddress(ue,"??0Lua@LuaMadeSimple@RC@@QEAA@PEAUlua_State@@@Z");
    api.finish=(void *)GetProcAddress(ue,"??1Lua@LuaMadeSimple@RC@@QEAA@XZ");
    api.count=(void *)GetProcAddress(ue,"?get_stack_size@Lua@LuaMadeSimple@RC@@QEBAHXZ");
    api.take=(void *)GetProcAddress(ue,"?get_integer@Lua@LuaMadeSimple@RC@@QEBA_JH@Z");
    api.push=(void *)GetProcAddress(ue,"?set_integer@Lua@LuaMadeSimple@RC@@QEBAX_J@Z");
    if (!api.init || !api.finish || !api.count || !api.take || !api.push) return 0;
    game=(View)exe;
    prepared=1;
    return 1;
}
static int accessible(View p, size_t size) {
    MEMORY_BASIC_INFORMATION m;
    if ((uintptr_t)p<65536 || ((uintptr_t)p & 7) ||
        !VirtualQuery(p,&m,sizeof m) || m.State!=MEM_COMMIT ||
        (m.Protect&(PAGE_NOACCESS|PAGE_GUARD)) || m.RegionSize<size) return 0;
    return (uintptr_t)p-(uintptr_t)m.BaseAddress <= m.RegionSize-size;
}
static View ptr(View p,unsigned offset) {return *(View const *)(p+offset);}
static int idx(View p,unsigned offset) {return *(const int *)(p+offset);}
static float number(View p,unsigned offset) {return *(const float *)(p+offset);}
static int expected(View object, size_t bytes, unsigned kind) {
    return accessible(object,bytes) && ptr(object,0)==game+kind;
}
enum { HIDDEN, HOME, SETTINGS, REJOIN };
static int page(View hud,View instance,View game_mode, View *anchor) {
    if (!expected(hud,0x6c0,0x862a980) || !expected(instance,0xe28,0x8601760)) return HIDDEN;
    if (hud[0x6bd]==1) {
        // The cinematic can cover a completely laid out menu with a live
        // mouse cursor. Its own clock goes negative on completion or skip.
        if (!expected(game_mode,0x348,0x862b168) || !(number(game_mode,0x340)<0)) return HIDDEN;
        View main=ptr(hud,0x590);
        if (!expected(main,0x308,0x8630520)) return HIDDEN;
        View pages=ptr(main,0x2a0);
        // Boot overlay, settings overlay, flight browser and connection state.
        if (!expected(pages,0x1dc,0x79bd7b0) || idx(pages,0x1d8)!=0 ||
            idx(main,0x300)!=0 || instance[0xdb1]!=0) return HIDDEN;
        View solo=ptr(main,0x2c0);
        if (!expected(solo,0xc4,0x79b5308)) return HIDDEN;
        *anchor=solo;
        return instance[0xe21] ? REJOIN : HOME;
    }
    if (hud[0x6bc]!=1 || game_mode!=NULL) return HIDDEN;
    View pause=ptr(hud,0x580);
    if (!expected(pause,0x2f8,0x862f538)) return HIDDEN;
    View box=ptr(pause,0x2c8),settings=ptr(pause,0x2e8);
    // The settings widget also exists on the pause list. Only accept it
    // when it actually occupies the content slot of the pause menu's SBox.
    if (!expected(box,0x208,0x79b5d38) || ptr(box,0x200)!=settings ||
        !expected(settings,0xc4,0x862d750)) return HIDDEN;
    *anchor=settings;
    return SETTINGS;
}

// Return the last painted, viewport-relative geometry in 1/64 pixel units.
// No desktop window coordinates, widget references or addresses are returned.
static int geometry(View w,I *out) {
    float x=number(w,0xbc),y=number(w,0xc0);
    float width=number(w,0x90)*number(w,0xac);
    float height=number(w,0x94)*number(w,0xb8);
    float vw=number(w,0x70),vh=number(w,0x74);
    if (!(vw>=200 && vw<=32768 && vh>=140 && vh<=32768 &&
        x>=-1 && y>=-1 && width>32 && height>8 &&
        x+width<=vw+1 && y+height<=vh+1)) return 0;
    float rect[]={x,y,width,height,vw,vh};
    for(int n=0;n<6;n++) out[n]=(I)(rect[n]*64.0f+0.5f);
    return 1;
}

__declspec(dllexport) int ReadFlightMenu(void *state) {
    if (!prepare()) return 0;
    // Opaque temporary storage for the non-owning Lua wrapper, Win64 ABI.
    _Alignas(16) unsigned char lua[1024]={0};
    api.init(lua,state);
    if (api.count(lua)!=3) {api.finish(lua);return 0;}
    View hud=(View)(uintptr_t)api.take(lua,1);
    View instance=(View)(uintptr_t)api.take(lua,1);
    View game_mode=(View)(uintptr_t)api.take(lua,1);
    View anchor=NULL;
    I rect[6];
    int mode=page(hud,instance,game_mode,&anchor);
    if (mode && !geometry(anchor,rect)) mode=HIDDEN;
    api.push(lua,mode);
    if(mode) for(int n=0;n<6;n++) api.push(lua,rect[n]);
    api.finish(lua);
    return mode?7:1;
}
