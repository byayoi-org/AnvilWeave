--@ module=true
-- Project JSON only. Keep the original bytes for the exact-match cache.
-- The caller still validates fields, geometry, layers and merged pixels.
local limit,block=8388608,8192
local function extended(cap) return cap==16777216 or cap==33554432 end
local escapes={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
-- Unescaped ASCII except quotes and backslashes, in three ranges.
-- A single C scan handles the entire common case of a base64 tile.
local special='[^ -!#-[^-\127%]]'

local function parse(bytes,reader,cap,check,total,large)
    -- A maximum edit can carry 4096 x 17 pairs alongside its survey.
    -- Do not relax the expansion ceiling for untrusted default readers.
    local maxNodes=large and 393216 or 262144
    local raw=not bytes and {}
    local page,pos,base,eof='',1,0,false
    local work,nodes=0,0
    local function progress(i)
        if check then check('parse',i,math.max(i,total or cap)) end
    end
    local function pulse()
        work=work+1
        if work==128 then
            work=0
            progress(base+pos-1)
        end
    end
    local function refill()
        if eof then return false end
        base,pos=base+#page,1
        progress(base)
        if bytes then
            page=bytes:sub(base+1,base+block)
            eof=base+#page==cap
        else
            -- Short reads are not EOF. Coalesce them before retaining raw
            -- data so even a one-byte reader cannot grow a huge index.
            local parts,n={},0
            while n<block do
                local count=math.min(block-n,cap-base-n+1)
                local piece,err=reader(count)
                if piece==nil then
                    assert(err==nil)
                    eof=true
                    break
                end
                assert(type(piece)=='string' and #piece>0 and #piece<=count)
                n=n+#piece
                assert(base+n<=cap)
                parts[#parts+1]=piece
                pulse()
            end
            page=#parts==1 and parts[1] or table.concat(parts)
            raw[#raw+1]=page
        end
        return #page>0
    end
    local function peek()
        if pos<=#page or refill() then return page:sub(pos,pos) end
    end
    local function take(n)
        if pos+n-1>#page then
            local head=page:sub(pos)
            assert(refill())
            return head..take(n-#head)
        end
        pos=pos+n
        return page:sub(pos-n,pos-1)
    end
    local function token()
        while peek() do
            pos=page:find('[^ \t\r\n]',pos) or #page+1
            if pos<=#page then return page:sub(pos,pos) end
        end
    end
    local function hex()
        local s=take(4)
        assert(s:match('^%x%x%x%x$'))
        return tonumber(s,16)
    end
    local function escaped()
        local ch=take(1)
        if ch~='u' then return assert(escapes[ch]) end
        local cp=hex()
        if cp>=0xd800 and cp<=0xdbff then
            assert(take(2)=='\\u')
            local low=hex()
            assert(low>=0xdc00 and low<=0xdfff)
            cp=0x10000+(cp-0xd800)*1024+(low-0xdc00)
        end
        assert(cp<0xd800 or cp>0xdfff)
        return utf8.char(cp)
    end
    local function quoted()
        pos=pos+1
        local pieces,blocks
        while true do
            local start=pos
            pos=page:find(special,pos) or #page+1
            local c=page:byte(pos)
            local span=page:sub(start,pos-1)
            if c==34 and not pieces then pos=pos+1;return span end
            pieces=pieces or {}
            if span~='' then pieces[#pieces+1]=span end
            if c==34 then
                pos=pos+1
                if not blocks then return table.concat(pieces) end
                blocks[#blocks+1]=table.concat(pieces)
                return table.concat(blocks)
            elseif not c then
                assert(refill())
            elseif c==92 then
                pos=pos+1
                pieces[#pieces+1]=escaped()
            else
                assert(c>=0xc2 and c<=0xf4)
                local s=take(c<0xe0 and 2 or c<0xf0 and 3 or 4)
                local cp=utf8.codepoint(s)
                assert(cp<0xd800 or cp>0xdfff)
                pieces[#pieces+1]=s
            end
            if #pieces>=256 then
                blocks=blocks or {}
                blocks[#blocks+1]=table.concat(pieces)
                pieces={}
            end
            pulse()
        end
    end
    local function number()
        local s=''
        repeat
            local start=pos
            pos=page:find('[^0-9.eE+%-]',pos) or #page+1
            assert(#s+pos-start<=128)
            s=s..page:sub(start,pos-1)
        until pos<=#page or not peek()
        local i=assert(s:match('^%-?[1-9][0-9]*()') or s:match('^%-?0()'))
        i=s:match('^%.[0-9]+()',i) or i
        i=s:match('^[eE][+-]?[0-9]+()',i) or i
        assert(i>#s)
        local n=tonumber(s)
        assert(n and math.abs(n)<math.huge)
        return n
    end
    -- The largest legal survey has at most 262144 / 3 row strings.
    -- Bound expansion from hostile arrays of tiny values independently
    -- of the file cap. Never erase fields or array entries via JSON null.
    local function value(depth)
        pulse()
        nodes=nodes+1
        assert(nodes<=maxNodes and depth<=32)
        local c=token()
        if c=='"' then return quoted() end
        if c=='t' then assert(take(4)=='true');return true end
        if c=='f' then assert(take(5)=='false');return false end
        if c=='-' or c and c:match('[0-9]') then return number() end
        assert(c=='{' or c=='[')
        local object=c=='{'
        local close=object and '}' or ']'
        local out={}
        pos=pos+1
        if token()==close then pos=pos+1;return out end
        while true do
            local key
            if object then
                assert(token()=='"')
                key=quoted()
                assert(#key<=256 and out[key]==nil and token()==':')
                pos=pos+1
            else key=#out+1 end
            out[key]=value(depth+1)
            local sep=token()
            pos=pos+1
            if sep==close then return out end
            assert(sep==',')
        end
    end
    local doc=value(1)
    assert(not token())
    local size=base+#page
    if check then check('parse',size,size) end
    return doc,bytes or table.concat(raw)
end

local function run(...)
    -- Lua 5.3 pcall is yieldable. No callback runs inside gsub or a C
    -- iterator, and suspended readers never share parser state.
    local ok,doc,raw=pcall(parse,...)
    if not ok then return nil,'invalid_project' end
    return doc,nil,raw
end
function decode(bytes,check,cap)
    if type(bytes)~='string' or #bytes>(extended(cap) and cap or limit) then return nil,'invalid_project' end
    return run(bytes,nil,#bytes,check,nil,cap==33554432)
end
-- The optional file length is a progress hint only. Always probe for EOF.
function read(reader,cap,check,total)
    if type(reader)~='function' or type(cap)~='number' or not math.tointeger(cap) or cap<0 then
        return nil,'invalid_project'
    end
    return run(nil,reader,extended(cap) and cap or math.min(cap,limit),check,total,cap==33554432)
end

-- Internal only, for newly built, validated Studio snapshots. Keep the
-- host JSON encoder for every other value (including UTF-8 layer names).
function encode_project(doc,encode,check)
    local chunks,buf,bytes={},{},0
    local function emit(s)
        buf[#buf+1]=s
        bytes=bytes+#s
        if bytes>=65536 then
            chunks[#chunks+1]=table.concat(buf)
            buf,bytes={},0
            check()
        end
    end
    local function array(data)
        emit('[')
        for i,p in ipairs(data) do
            if i>1 then emit(',') end
            local k,v=p[1],p[2]
            if type(k)=='string' and type(v)=='string' and not k:find('[^0-9:xA-Za-z]') and
                  not v:find('[^+/0-9=A-Za-z]') then
                emit('["')
                emit(k)
                emit('","')
                emit(v)
                emit('"]')
            else emit(encode(p)) end
            if i%16==0 then check() end
        end
        emit(']')
    end
    local function object(item,project)
        local keys={}
        for k in pairs(item) do keys[#keys+1]=k end
        table.sort(keys)
        emit('{')
        for i,k in ipairs(keys) do
            if i>1 then emit(',') end
            emit(encode(k)..':')
            local v=item[k]
            if k=='tiles' or k=='mask' then array(v)
            elseif project and (k=='layers' or k=='stack') then
                emit('[')
                for j,l in ipairs(v) do
                    if j>1 then emit(',') end
                    object(l)
                end
                emit(']')
            else emit(encode(v)) end
            check()
        end
        emit('}')
    end
    object(doc,true)
    chunks[#chunks+1]=table.concat(buf)
    check()
    return table.concat(chunks)
end
