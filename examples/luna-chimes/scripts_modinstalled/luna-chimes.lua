--@ module=true
local ID = 'luna_chimes'
local ok,aw=pcall(reqscript,'anvilweave')
if not ok or type(aw)~='table' or aw.RESOURCE_API~=1 then
    if dfhack_flags.module then return end
    qerror('Luna Chimes requires AnvilWeave 1.40.0 or later in 1.x.')
end

aw.register(ID, {
    version='0.1.0',
    requires={anvilweave='^1.40.0',anvilweave_demo='^1.40.0'},
    resource_packs={
        anvilweave_demo={
            sounds={notice='sounds/luna.wav'},
            animations={wave={duration=3600,fade_in=600,fade_out=600}},
            translations={es={target='Objetivo de existencias'}},
        },
    },
})
