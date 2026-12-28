--@ module=true
-- Short-lived presentation cues, not an event log. A renderer only sees
-- emissions since it was compiled. Readers never consume another pack's cue.
local queue,serial,last={},0,nil
function clear()
    queue,last={},nil
end
local function prune(tick)
    if last==tick then return end
    if last and tick<last then clear() end
    last=tick
    local n=0
    for _,p in ipairs(queue) do
        if tick-p.tick<16 then n=n+1;queue[n]=p end
    end
    for i=#queue,n+1,-1 do queue[i]=nil end
end

function push(owner,token,x,y,z,tick)
    prune(tick)
    local count=0
    for _,p in ipairs(queue) do
        if p.owner==owner then
            if p.tick==tick and p.token==token and p.x==x and p.y==y and p.z==z then return p.id end
            count=count+1
        end
    end
    if count>=32 or #queue>=256 then return nil,'effect_limit' end
    serial=serial+1
    queue[#queue+1]={id=serial,owner=owner,token=token,x=x,y=y,z=z,tick=tick}
    return serial
end

function source(tokens)
    local start=serial
    return function(v,tick)
        prune(tick)
        local out={}
        for _,p in ipairs(queue) do
            if p.id>start and tokens[p.token] and p.z==v.z and p.x>=v.x1 and p.x<=v.x2
                and p.y>=v.y1 and p.y<=v.y2 then
                out[#out+1]={id=p.id,token=p.token,x=p.x,y=p.y,z=p.z,age=tick-p.tick}
            end
        end
        return out
    end
end
