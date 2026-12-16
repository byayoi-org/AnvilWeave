-- UTF-8 catalogs are declarations. Only a language tag is stored per site.
--@ module=true
local host_ui=reqscript('internal/anvilweave/host-ui')
local data=reqscript('internal/anvilweave/data')
local policy=reqscript('internal/anvilweave/pack-policy')
local path='anvilweave.locale/language'
local selected
local function sorted(t)
    local out={}
    for k in pairs(t) do out[#out+1]=k end
    table.sort(out)
    return out
end

local function tag(s)
    assert(type(s)=='string' and #s<=35,'expected a language tag')
    s=s:lower():gsub('_','-')
    assert(s:match('^[a-z][a-z][a-z0-9%-]*$') and not s:find('--',1,true)
        and s:sub(-1)~='-', 'invalid language tag')
    for part in s:gmatch('[^%-]+') do assert(#part<=8,'invalid language subtag') end
    return s
end

local function token(s)
    assert(type(s)=='string' and #s<=128 and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'),
        'invalid translation key')
    return s
end

local function valid(s)
    return type(s)=='string' and #s<=4096 and utf8.len(s) and not s:find('\237[\160-\191]') and
        not s:find('[%z\1-\9\11-\31\127]')
end

-- Compile once. Braces in substitutions and percent signs are always literal.
local function compile(text)
    assert(valid(text) and text:find('%S'),'expected a nonempty UTF-8 template up to 4096 bytes')
    local parts,fields,pos={},{},1
    while pos<=#text do
        local i=text:find('[{}]',pos)
        parts[#parts+1]=text:sub(pos,(i or (#text+1))-1)
        if not i then break end
        local c=text:sub(i,i)
        if text:sub(i+1,i+1)==c then
            parts[#parts+1]=c
            pos=i+2
        else
            local key=text:sub(i):match('^{([a-zA-Z_][a-zA-Z0-9_]*)}')
            assert(key,'invalid placeholder, use {name}, {{ or }}')
            fields[key]=true
            parts[#parts+1]={key}
            pos=i+#key+2
        end
    end
    return {text=text,parts=parts,signature=table.concat(sorted(fields),',')}
end

local function tables(t)
    assert(type(t)=='table' and next(t),'expected a nonempty map of language tables')
    local out={}
    for raw,strings in pairs(t) do
        local lang=tag(raw)
        assert(not out[lang],'duplicate language '..lang)
        assert(type(strings)=='table' and next(strings),'empty translation table for '..lang)
        local entries={}
        for key,text in pairs(strings) do entries[token(key)]=compile(text) end
        out[lang]=entries
    end
    return out
end

-- The registry passes a private copy. Never change an author's tables.
function validate(spec)
    if spec.translations~=nil then
        spec.translations=tables(spec.translations)
        spec.default_language=tag(spec.default_language==nil and 'en' or spec.default_language)
        assert(spec.translations[spec.default_language],'missing default language '..spec.default_language)
    else
        assert(spec.default_language==nil,'default_language requires translations')
    end
    if spec.language_packs~=nil then
        assert(type(spec.language_packs)=='table' and next(spec.language_packs),'expected language pack targets')
        for target,pack in pairs(spec.language_packs) do
            token(target)
            spec.language_packs[target]=tables(pack)
        end
    end
end

local function issue(index,owner,lang,key,kind,source)
    index.issues[#index.issues+1]={owner=owner,language=lang,key=key,code=kind,source=source}
end

local function lookup(m,key,lang)
    while lang do
        local entries=m.strings[lang]
        if entries and entries[key] then return entries[key],lang end
        lang=lang:match('^(.*)%-[^%-]+$')
    end
    return m.base[key],m.default
end

-- Collect all candidates before electing a translation. A conflicting pair
-- of add-ons never wins by load order. Author text wins over add-ons.
function build(rows,specs,packs)
    local prefs=packs and packs.prefs
    local index={mods={},tags={en=true},issues={},observed={},seen={}}
    local function add(owner,source,strings)
        local m=index.mods[owner]
        local off=source~=owner and prefs and prefs.disabled[source]
        if not m then
            if not off then issue(index,owner,'-','-','missing_target',source) end
            return
        end
        for lang,entries in pairs(strings) do
            if not off then index.tags[lang]=true end
            m.strings[lang]=m.strings[lang] or {}
            for k,entry in pairs(entries) do
                local base=m.base[k]
                if not base or base.signature~=entry.signature then
                    if not off then issue(index,owner,lang,k,base and 'placeholders' or 'unknown_key',source) end
                else
                    local slot=m.strings[lang][k] or {}
                    slot[source]=entry
                    m.strings[lang][k]=slot
                end
            end
        end
    end
    for _,row in ipairs(rows) do
        local s=specs[row.id]
        if row.ok and s.translations then
            index.mods[row.id]={base=s.translations[s.default_language],default=s.default_language,strings={}}
            add(row.id,row.id,s.translations)
        end
    end
    for _,row in ipairs(rows) do
        if row.ok then
            for target,pack in pairs(specs[row.id].language_packs or {}) do
                if target==row.id then issue(index,target,'-','-','self_pack',row.id)
                else add(target,row.id,pack) end
            end
        end
    end
    for owner,m in pairs(index.mods) do
        local inherited={}
        m.keys=sorted(m.base)
        for lang,entries in pairs(m.strings) do
            for k,slot in pairs(entries) do
                local sources=sorted(slot)
                local path=owner..'/translations/'..lang..'/'..k
                local control
                if prefs and (#sources>1 or not slot[owner]) then
                    local ids={}
                    control={path=path,target=owner,kind='translations',key=lang..'/'..k,
                        base=slot[owner] or m.base[k],options={}}
                    for _,id in ipairs(sources) do
                        if id~=owner then
                            ids[#ids+1]=id
                            control.options[id]={source=id,value=slot[id]}
                        end
                    end
                    sources=policy.leaders(prefs,path,owner,ids)
                    -- Only a deliberate per-key choice can replace author text.
                    if slot[owner] and not (#sources==1 and prefs.choices[path]==sources[1]) then
                        table.insert(sources,1,owner)
                    end
                    -- A regional catalog may have no author entry of its own.
                    -- Resolve the original sample after all parents are elected.
                    if not slot[owner] and lang:find('-',1,true) then
                        inherited[control]={key=k,parent=lang:match('^(.*)%-[^%-]+$')}
                    end
                    packs.slots[path]=control
                end
                local source=sources[1]
                local chosen=slot[source]
                for _,id in ipairs(sources) do
                    if slot[id].text~=chosen.text then
                        issue(index,owner,lang,k,'conflict',table.concat(sources,', '))
                        chosen,source=slot[owner],owner
                        if control then control.reason='conflict' end
                        break
                    end
                end
                if control then control.source=source or owner end
                entries[k]=chosen
            end
        end
        for control,info in pairs(inherited) do
            control.base=lookup(m,info.key,info.parent)
        end
    end
    return index
end

function language()
    if not selected then
        local ok,value=pcall(function() return tag(data.read(path,'en')) end)
        selected=ok and value or 'en'
    end
    return selected
end

function choose(value)
    value=tag(value)
    data.write(path,value)
    selected=value
    return value
end

function shutdown()
    selected=nil
end

local function note(index,owner,lang,key,kind)
    local id=table.concat({owner,lang,key,kind},'/')
    if index.seen[id] or #index.observed>=128 then return end
    index.seen[id]=true
    index.observed[#index.observed+1]={owner=owner,language=lang,key=key,code=kind,source=owner}
end

local function format(entry,vars)
    local out,missing,n={},nil,0
    for i,p in ipairs(entry.parts) do
        local s=p
        if type(p)=='table' then
            local v=vars[p[1]]
            if v==nil then
                s='{'..p[1]..'}'
                missing=true
            else
                assert(valid(v) or type(v)=='boolean' or (type(v)=='number' and math.abs(v)<math.huge),
                    'invalid value for '..p[1])
                s=tostring(v)
            end
        end
        n=n+#s
        assert(n<=16384,'translation too long')
        out[i]=s
    end
    return table.concat(out),missing
end

local function translate(index,owner,key,vars,locale)
    token(key)
    if vars==nil then vars={} end
    assert(type(vars)=='table' and not getmetatable(vars),'expected plain translation variables')
    local lang=locale==nil and language() or tag(locale)
    local m=index.mods[owner]
    if not m or not m.base[key] then
        note(index,owner,lang,key,'missing_key')
        return '['..owner..'.'..key..']'
    end
    local entry=lookup(m,key,lang)
    local text,missing=format(entry,vars)
    if missing then note(index,owner,lang,key,'missing_value') end
    return text,m.base[key]
end

-- Use only lossless DF conversions. A native report gets the source
-- language when a translation needs the graphical UTF-8 renderer.
local native=host_ui.native

function render(index,client,key,vars,locale,provider)
    local text,base=translate(index,provider or client.id,key,vars,locale)
    -- Preserve source-language text for recently formatted messages. Store
    -- only finished strings, never a reference to a caller's variables.
    if base and #text<=4096 and text:find('[\128-\255]') then
        local raw=native(text)
        if not raw then
            local ok,fallback=pcall(format,base,vars or {})
            if ok and #fallback<=4096 then raw=native(fallback) end
        end
        local recent=client.translation or {}
        if #recent>=16 then table.remove(recent,1) end
        recent[#recent+1]={text=text,native=raw}
        client.translation=recent
    end
    return text
end

function display(client,text,as_utf8)
    if as_utf8==false or not text:find('[\128-\255]') then return end
    local recent=client.translation or {}
    local previous
    for i=#recent,1,-1 do
        if recent[i].text==text then previous=recent[i];break end
    end
    if not as_utf8 and not previous then return end
    assert(valid(text),'invalid UTF-8 message')
    local raw=native(text)
    local fallback=previous and previous.native
    return raw or fallback or 'Translation unavailable in native text mode.',not raw
end

function window(client,title,text)
    local caption,draw_title=display(client,title)
    local body,draw_text=display(client,text)
    if draw_title or draw_text then
        local function prepare()
            local w=math.min(76,host_ui.window_size()-8)
            local msg=body and text or dfhack.df2utf(text)
            if draw_title then msg=title..'\n'..msg end
            return reqscript('internal/anvilweave/glyphs').tokens(msg,w)
        end
        local ok,tokens=pcall(prepare)
        if ok and tokens then body=tokens end
    end
    return host_ui.window(client,caption or title,body or text)
end

local reasons={missing_target='target or catalog unavailable',unknown_key='unknown pack key',
    placeholders='placeholder mismatch',conflict='different translations',self_pack='pack targets itself',
    missing_key='unknown message key',missing_value='missing variable',missing='using default language'}

function snapshot(index,scope,locale)
    local current=language()
    local lang=locale==nil and current or tag(locale)
    local tags={}
    for k in pairs(index.tags) do tags[k]=true end
    tags[current],tags[lang]=true,true
    local r={scope=scope,language=current,checked=lang,available=sorted(tags),issues={},mods={},
        missing=0,conflicts=0,total=0,translated=0}
    local function include(f)
        local src=f.source
        if scope and f.owner~=scope and (f.code=='missing' or
                not (', '..src..', '):find(', '..scope..', ',1,true)) then return end
        local copy={}
        for k,v in pairs(f) do copy[k]=v end
        copy.message=('%s / %s / %s  %s  [%s]'):format(f.owner,f.language,f.key,reasons[f.code],src)
        r.issues[#r.issues+1]=copy
        if f.code=='conflict' then r.conflicts=r.conflicts+1 end
    end
    for _,f in ipairs(index.issues) do include(f) end
    for _,f in ipairs(index.observed) do include(f) end
    for _,id in ipairs(sorted(index.mods)) do
        if not scope or scope==id then
            local m=index.mods[id]
            local row={owner=id,default=m.default,total=#m.keys,missing=0}
            for _,k in ipairs(m.keys) do
                local _,used=lookup(m,k,lang)
                if used==m.default and lang~=used and lang:sub(1,#used+1)~=used..'-' then
                    row.missing=row.missing+1
                    include{owner=id,key=k,language=lang,source=used,code='missing'}
                end
            end
            r.mods[#r.mods+1]=row
            r.total,r.missing=r.total+row.total,r.missing+row.missing
        end
    end
    table.sort(r.issues,function(a,b) return a.message<b.message end)
    r.translated=r.total-r.missing
    return r
end

local function heading(r)
    return ('Language  %s   %s  %d/%d keys   %d conflicts'):format(
        r.language,r.checked,r.translated,r.total,r.conflicts)
end

function lines(r)
    local out={heading(r),'Available  '..table.concat(r.available,', ')}
    for _,f in ipairs(r.issues) do out[#out+1]='['..f.code..'] '..f.message end
    return out
end

local names={en='English',zh='Chinese',fr='French',es='Spanish',de='German',
    ja='Japanese',ko='Korean',ru='Russian',pt='Portuguese',it='Italian'}
function content(r)
    local items={}
    for _,code in ipairs(r.available) do
        local active=code==r.language
        local label=names[code] or code
        items[#items+1]={id='language/'..code,title=label,language=code,action=not active and 'Use' or nil,
            sub=code..(active and ' / selected' or ''),state=active and 'READY' or nil,
            detail=label..'  /  '..code..'\n\n'..(active and 'Selected for this fortress.' or
                'Press Enter to use this language for all participating mods.')..
                '\n\nSave the game to keep changes. Earlier notifications retain their original text.'}
    end
    for _,m in ipairs(r.mods) do
        items[#items+1]={id='catalog/'..m.owner,title=m.owner,owner=m.owner,
            sub=('%d/%d keys'):format(m.total-m.missing,m.total),
            detail=('Default  %s\nSelected  %s\nFallback keys  %d'):format(m.default,r.checked,m.missing)}
    end
    for i,f in ipairs(r.issues) do
        items[#items+1]={id='translation/'..i,title=f.key,owner=f.owner,sub=f.language..' / '..f.code,
            state='WARNING',detail=f.message}
    end
    return items,heading(r)
end
