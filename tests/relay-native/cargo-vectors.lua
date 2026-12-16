-- Verify AWX2 fixtures with the pinned DLL, including detached bodies.
local root=assert(os.getenv('AW_VECTOR_ROOT')):gsub('\\','/')
assert(root:match('/dist/remote%-1450/awx%-vectors%-%x+$'))
local scripts=assert(os.getenv('AW_VECTOR_CORE')):gsub('\\','/')..'/scripts_modinstalled/'
local api=assert(package.loadlib(assert(os.getenv('AW_VECTOR_DLL')),'luaopen_awrelay'))()
assert(api.api==1)
local modules={}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile(scripts..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local wire=reqscript('internal/anvilweave/wire')
local cargo=reqscript('internal/anvilweave/cargo')
local file=assert(io.open(root..'/cargo.txt','r'))
local service,kid,key,time,digest,body=file:read('l'):match('^(%S+) (%S+) (%x+) (%d+) (%x+) (%S+)$')
local now=assert(tonumber(time))
local trust={service=service,kid=kid,public=key,verify=api.verify}
local function decode(text)
    return (text:gsub('%x%x',function(s) return string.char(tonumber(s,16)) end))
end
local function validate(text,raw)
    local row=wire.verify(trust,text,now,false,true)
    local m=cargo.parse(raw)
    if row and m and row.manifest==m.digest then return row end
end
local rows,counts={},{}
for line in file:lines() do
    local group,name,hex=line:match('^(%a+) (%S+) (%x*)$')
    counts[group]=(counts[group] or 0)+1
    rows[#rows+1]={group,name,decode(hex)}
end
file:close()
local signed={}
for _,v in ipairs(rows) do
    if v[1]=='service' then
        local r=assert(validate(v[3],body))
        assert(r.cargo and r.kind==v[2] and r.manifest==digest and not wire.verify(trust,v[3],now))
        signed[v[2]]=r
    end
end
for _,v in ipairs(rows) do
    local kind,label,s=table.unpack(v)
    if kind=='request' then
        local session,mid=s:match('|(%x+)|(%x+)|%-$')
        assert(wire.request({kid=kid,session=session},signed.order,label,now,mid)==s)
        assert(not validate(s,body))
    elseif kind=='mismatch' then
        local r=assert(validate(s,body))
        assert(r[label]~=signed.grant[label] and wire.route(r)~=wire.route(signed.grant))
    elseif kind=='reject' then
        assert(not validate(s,body),label)
    elseif kind=='body' then
        local m=cargo.parse(s)
        if label=='invalid' then assert(not m) else assert(m and m.digest~=digest) end
    elseif kind=='extra' then
        assert(validate(s,decode(label)))
    else assert(kind=='service') end
end
assert(counts.service==7 and counts.request==6 and counts.reject==18)
assert(counts.mismatch==4 and counts.extra==6 and counts.body==32)
print('PASS AWX2 7 signed, 6 requests, 18 rejected, 4 mismatched routes, 6 additional loads, 32 body checks')
print('PASS AWX2 signed vectors and manifest bindings')
