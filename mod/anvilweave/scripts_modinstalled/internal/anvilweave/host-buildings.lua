--@ module=true
-- All returned native objects and vectors are for synchronous use only.
function find(id) return df.building.find(id) end
function is_building(value) return df.building:is_instance(value) end
function is_actual(value) return df.building_actual:is_instance(value) end
function selected() return dfhack.gui.getSelectedBuilding(true) end
function at(x,y,z) return dfhack.buildings.findAtTile(x,y,z) end
function contains(b,x,y) return dfhack.buildings.containsTile(b,x,y) end
function zones_at(p) return dfhack.buildings.findCivzonesAt(p) end
function contents(b) return dfhack.buildings.getStockpileContents(b) end
function name(b) return dfhack.buildings.getName(b) end
function kind(b) return b:getType() end
function subtype(b) return b:getSubtype() end
function custom(b) return b:getCustomType() end
function complete(b) return b:getBuildStage()==b:getMaxBuildStage() end
function stages(b) return b:getBuildStage(),b:getMaxBuildStage() end
function all() return df.global.world.buildings.all end
function farms() return df.global.world.buildings.other.FARM_PLOT end

function visit_workshops(visit)
    local lists=df.global.world.buildings
    if lists.other and lists.other.WORKSHOP_ANY and lists.other.FURNACE_ANY then
        for _,b in ipairs(lists.other.WORKSHOP_ANY) do visit(b) end
        for _,b in ipairs(lists.other.FURNACE_ANY) do visit(b) end
    else
        for _,b in ipairs(lists.all) do
            local t=kind(b)
            if t==df.building_type.Workshop or t==df.building_type.Furnace then visit(b) end
        end
    end
end

function activity_zones() return df.global.world.buildings.other.ACTIVITY_ZONE end
function stockpiles()
    local groups=df.global.world.buildings.other
    return groups and groups.STOCKPILE
end
