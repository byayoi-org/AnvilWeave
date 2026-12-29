-- Standalone Lua 5.3, from the project root. Optional arguments:
-- lua tests/performance/order-ledger.lua [previous/tree|-] [pairs] [max_lines] [test_directory]
-- Both versions receive the same bytes through the real file adapter. With
-- an explicit scratch directory the benchmark reopens two generated *.test
-- files for each snapshot. Times exclude generation. OS file caching applies.
local baseline,pairs_arg,budget_arg,folder=...
local budget=tonumber(budget_arg) or 16
local function source(root,name,env)
    local dir=root..'/mod/anvilweave/scripts_modinstalled/internal/anvilweave/'
    env=setmetatable(env or {},{__index=_G})
    assert(loadfile(dir..name..'.lua','t',env))()
    return env
end
local sha=source('.','sha256')
local function records(n)
    local key,sig,proof,prev=string.format('%064x',n),('b'):rep(64),('c'):rep(64),'AWO1'
    local log,tips={},{}
    for i=1,n do
        local prefix=table.concat({string.format('%064x',i),sig,proof,i,''},' ')
        for _,phase in ipairs{'P','A'} do
            local body=prefix..phase
            prev=sha.digest(prev..body)
            log[#log+1]=body..' '..prev..'\n'
            tips[#tips+1]=prev..'\n'
        end
    end
    return key,table.concat(log),table.concat(tips)
end
local function disk_fixture(n,data,tips)
    if not folder then return end
    local files={}
    for ext,content in pairs{['.log']=data,['.tips']=tips} do
        local path=folder..'/aw-benchmark-'..n..ext..'.test'
        local file,_,code=io.open(path,'rb')
        if not file then
            assert(code==2)
            file=assert(io.open(path,'ab'))
            assert(file:seek('end')==0 and file:write(content) and file:close())
            file=assert(io.open(path,'rb'))
        end
        assert(file:read(#content+1)==content and file:close(),'use a fresh scratch directory')
        files[ext]=path
    end
    return files
end
local function trial(name,root,max_lines,n,key,data,tips,disk)
    local reads=0
    local files={['.log']=data,['.tips']=tips}
    local function open(path,mode)
        local ext=path:match('(%.[%a]+)$')
        local content=assert(files[ext])
        assert(mode=='rb')
        reads=reads+1
        if disk then return io.open(disk[ext],mode) end
        return {
            seek=function(_,op) return op=='end' and #content or 0 end,
            read=function()
                return content:sub(1,#content) -- copy the bytes on each simulated read
            end,
            close=function() return true end,
        }
    end
    local fs={getBaseDir=function() return '/offline' end,exists=function() return true end}
    local log=source(root,'host-order-log',{io={open=open},dfhack={filesystem=fs}})
    local modules={sha256=sha,['host-order-log']=log,['host-site']={read=function() end}}
    local journal=source(root,'order-ledger',{reqscript=function(k)
        return assert(modules[k:match('[^/]+$')])
    end})
    collectgarbage('collect')
    local elapsed,first,rounds=0,nil,{}
    while true do
        local t=os.clock()
        local r,err,_,p=journal.lookup(key,nil,max_lines)
        local ms=(os.clock()-t)*1000
        elapsed,first=elapsed+ms,first or ms
        rounds[#rounds+1]=ms
        if r then
            assert(r.order_id==n and r.reason=='missing_receipt' and not err)
            break
        end
        assert(max_lines and err=='journal_checking' and p.checked_lines==#rounds*max_lines
            and p.total_lines==2*n and #rounds*max_lines<p.total_lines)
    end
    local cold_reads,last=reads,rounds[#rounds]
    assert(cold_reads==(#rounds>1 and 4 or 2))
    table.sort(rounds)
    local warm={}
    for i=1,9 do
        local t=os.clock()
        local r=journal.lookup(key,nil,max_lines)
        warm[i]=(os.clock()-t)*1000
        assert(r.order_id==n and r.reason=='missing_receipt')
    end
    assert(reads==cold_reads+18)
    table.sort(warm)
    print(('%s %s pairs=%d bytes=%d tips=%d calls=%d reads=%d first_ms=%.3f last_ms=%.3f p95_ms=%.3f max_ms=%.3f total_ms=%.3f warm_median_ms=%.3f')
        :format(disk and 'disk' or 'memory',name,n,#data,#tips,#rounds,cold_reads,first,last,rounds[math.ceil(#rounds*0.95)],rounds[#rounds],elapsed,warm[5]))
end
for _,n in ipairs(pairs_arg and {assert(tonumber(pairs_arg))} or {500,7700}) do
    assert(n>=1 and n<=7700)
    local key,data,tips=records(n)
    local disk=disk_fixture(n,data,tips)
    if baseline and baseline~='-' then trial('baseline',baseline,nil,n,key,data,tips,disk) end
    trial('sync','.',nil,n,key,data,tips,disk)
    trial('paged','.',budget,n,key,data,tips,disk)
end
