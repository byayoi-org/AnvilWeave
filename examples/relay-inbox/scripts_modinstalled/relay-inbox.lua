-- Ordinary text only. No delivery capability or automatic subscription.
--@ module=true
local ID = 'relay_inbox'
local ok,aw=pcall(reqscript,'anvilweave')
if not ok or type(aw)~='table' or aw.API~=1 or not aw.register then
    if dfhack_flags.module then return end
    qerror('relay-inbox requires AnvilWeave 1.45.0 or later in 1.x.')
end
---@cast aw AW.Core

if dfhack_flags.module then
    aw.register(ID, {
        version='1.0.0',
        requires={anvilweave='^1.45.0'},
    })
    return
end
local m,why=aw.tryMod(ID,1)
if not m then qerror(why or 'Load a fortress and run anvilweave doctor.') end
if aw.MESSAGE_API~=1 then qerror('Messaging API 1 is unavailable.') end
local function checked(value,code,detail)
    if not value then qerror(tostring(code)..' '..tostring(detail)) end
    return value
end
local action,id,body,extra=...
local usage='relay-inbox [status [MESSAGE_ID] | listen | stop | send ENDPOINT "TEXT" | cancel MESSAGE_ID | pump]'
if extra then qerror(usage) end
if not action or action=='status' and not id then
    local s=checked(m:relayStatus())
    -- An endpoint can be allowed to send messages without delivery permission.
    local reason=s.messaging and (s.online and 'ready' or 'offline') or s.reason
    print(('Messaging %s / online %s / %s'):format(tostring(s.messaging),tostring(s.online),reason or 'offline'))
elseif action=='listen' and not id then
    checked(m:onMessage('display',function(e)
        if e.kind=='message' then
            -- Show metadata, never evaluate or log the private message body.
            m:watch('from',e.from)
            m:watch('bytes',#e.body)
            m:watch('last_received',e.id)
        elseif e.kind=='status' then
            m:watch('last_status',e.state)
        end
    end))
    print('Waiting for messages. Run anvilweave ui debug relay_inbox.')
elseif action=='stop' and not id then
    m:offMessage('display')
elseif action=='pump' and not id then
    local s=checked(m:messagePump())
    print(('Online %s / sent %s / received %s'):format(tostring(s.online),tostring(s.sent),tostring(s.received)))
elseif action=='send' and id and body then
    local r=checked(m:sendMessage(id,body,{ttl=300}))
    print(r.id..' '..r.state)
elseif action=='status' and id and not body then
    print(checked(m:messageStatus(id)).state)
elseif action=='cancel' and id and not body then
    print(checked(m:cancelMessage(id)).state)
else qerror(usage) end
