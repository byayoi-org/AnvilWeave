-- Synthetic UI data only. Never submit these IDs or revisions to the game.
local function equipment(item)
    return {assigned={item}, requirements={{category=0, assigned={item}}},
        missing={}, worn={item}, carried={}, unfilled=0, unknown=false}
end

local function sample(squad)
    local cap = {roster=true, planning=true, observe=false, depart=false, recall=false,
        reasons={observe='not_verified', depart='native_departure_unverified',
            recall='native_recall_unverified'}}
    local roster = {squads={}, assigned=0, present=0, eligible=0, skipped=0}
    local plans = {}
    if squad then
        roster.squads[1] = squad
        roster.assigned, roster.present, roster.eligible = squad.assigned, squad.present, squad.eligible
        plans[squad.id] = {squad_id=squad.id, revision=squad.revision, assigned=squad.assigned,
            present=squad.present, eligible=squad.eligible, skipped=0, ok=#squad.reasons == 0,
            reasons={table.unpack(squad.reasons)}}
    end
    return {capabilities=cap, roster=roster, plans=plans}
end

return {
    empty=sample(),
    vacant=sample{
        id=4, name='Sample Reserve', revision='mock-vacant', members={}, reasons={'empty_squad'},
        assigned=0, present=0, eligible=0, skipped=0,
    },
    normal=sample{
        id=0, name='Sample Watch', revision='mock-normal', reasons={},
        assigned=2, present=2, eligible=2, skipped=0,
        members={
            {slot=0, hf_id=11, unit_id=101, status='present', eligible=true,
                equipment=equipment(501), reasons={}},
            {slot=2, hf_id=12, unit_id=102, status='present', eligible=true,
                equipment=equipment(502), reasons={}},
        },
    },
    blocked=sample{
        id=2, name='Sample Guard', revision='mock-blocked',
        assigned=3, present=1, eligible=0, skipped=0,
        reasons={'members_ineligible','occupied','with_army','identity_unknown'},
        members={
            {slot=0, hf_id=13, unit_id=103, status='present', eligible=false,
                occupied=true, equipment=equipment(503), reasons={'occupied'}},
            {slot=1, hf_id=14, army_id=20, status='expedition', eligible=false, reasons={'with_army'}},
            {slot=3, hf_id=15, status='unknown', eligible=false, reasons={'identity_unknown'}},
        },
    },
}
