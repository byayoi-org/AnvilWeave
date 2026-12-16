// Optional integration test. Pass the LuaLS executable and a generated project folder.
// The unsaved buffers below are sent over stdio only.
import assert from 'node:assert/strict'
import {spawn} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {join, resolve, basename} from 'node:path'
import {pathToFileURL} from 'node:url'
import {setTimeout as sleep} from 'node:timers/promises'

const [, , server, project] = process.argv
assert(server && project, 'node tests/sdk/luals.mjs <lua-language-server> <generated-project>')
const dir = resolve(project)
const rootUri = pathToFileURL(dir).href
const path = join(dir, 'scripts_modinstalled', basename(dir)+'.lua')
const uri = pathToFileURL(path).href
const source = readFileSync(path, 'utf8').split('-- Your mod starts here')[0]
const child = spawn(resolve(server), [], {cwd:dir, windowsHide:true, stdio:['pipe','pipe','inherit']})
const pending = new Map()
let input = Buffer.alloc(0), serial = 0, version = 1
function send(message) {
    const body = Buffer.from(JSON.stringify({jsonrpc:'2.0',...message}))
    child.stdin.write('Content-Length: '+body.length+'\r\n\r\n')
    child.stdin.write(body)
}
function request(method, params) {
    return new Promise((yes,no)=>{
        const id = ++serial
        const timer = setTimeout(()=>no(new Error('Timeout: '+method)),10000)
        pending.set(id, msg=>{
            clearTimeout(timer)
            if (msg.error) no(new Error(JSON.stringify(msg.error)))
            else yes(msg.result)
        })
        send({id,method,params})
    })
}
child.stdout.on('data', chunk=>{
    input=Buffer.concat([input,chunk])
    while (input.length) {
        const offset=input.indexOf('\r\n\r\n')
        if (offset<0) return
        const length=Number(/Content-Length: *(\d+)/i.exec(input.toString('ascii',0,offset))[1])
        const end=offset+4+length
        if (input.length<end) return
        const m=JSON.parse(input.toString('utf8',offset+4,end))
        input=input.subarray(end)
        if (m.method && m.id!=null) {
            const result=m.method==='workspace/configuration' ? m.params.items.map(()=>null) : null
            send({id:m.id,result})
        } else if (pending.has(m.id)) {
            pending.get(m.id)(m)
            pending.delete(m.id)
        }
    }
})
async function probe(prefix,method='completion',suffix='') {
    const text=source+prefix
    const lines=text.split('\n')
    const position={line:lines.length-1,character:lines.at(-1).length}
    send({method:'textDocument/didChange',params:{textDocument:{uri,version:++version},contentChanges:[{text:text+suffix}]}})
    const result=await request('textDocument/'+method,{textDocument:{uri},position,context:{triggerKind:1}})
    return method==='completion' ? (result?.items ?? result ?? []).map(item=>item.label) : result
}
try {
    await request('initialize',{processId:process.pid,rootUri,capabilities:{},
        workspaceFolders:[{uri:rootUri,name:basename(dir)}]})
    send({method:'initialized',params:{}})
    send({method:'textDocument/didOpen',params:{textDocument:{uri,languageId:'lua',version,text:source}}})
    let methods=[]
    for (let i=0;i<30;i++) {
        await sleep(200)
        methods=await probe('m:')
        if (methods.length>60) break
    }
    for (const name of ['slider','onProduction','cachedCountItems','watch','claimMany','objectRef','resolveRef','onRender','offRender','registerImage','removeImage','useResources','releaseResources','registerSound','playSound','stopSound','setSoundVolume','removeSound','playAnimation','pauseAnimation','resumeAnimation','seekAnimation','stopAnimation','activateInput','blurInput','showHud','hideHud','openWindow','closeWindow','focusWindow','selectWindowTab','resetWindow','viewport','mapToScreen','screenToMap','closeWindows','on','onDate','clock','weather','world','onItem','watchStock','offStock',
                        'buildingState','buildingTiles','buildingContains','buildingItemIds','buildingWorkerIds','onBuilding',
                        'jobs','jobInfo','jobHistory','onJob','jobIssues','hauls',
                        'tile','tiles','mapFocus','areaAround','watchArea','unwatchArea','areaStatus',
                        'farms','farm','crops','onFarm','plantSpecies','plantingInfo','plantAt','plants',
                        'watchPlants','unwatchPlants','plantStatus','canUse','withFeature',
                        'shareData','shareConfig','unshare','readShared','sharedKeys','onShared','offShared',
                        'inspectDelivery','deliveryStock','checkReceipt','reserveItem','cancelDelivery','dispatchItem',
                        'deliveryStatus','verifyDelivery','approveDelivery','receiveDelivery',
                        'cargoCapabilities','cargoStock','planCargo','checkCargo','preflightCargo',
                        'bindRemoteCargo','checkRemoteCargo','importRemoteCargo',
                        'relayStatus','bindRemote','cancelRemote','dispatchRemote','verifyRemote','remoteRequest',
                        'checkRemote','importRemote','approveRemote','receiveRemote','remoteStatus','freezeRemote',
                        'sendMessage','messageStatus','cancelMessage','onMessage','offMessage','messagePump']) {
        // Some servers cap an unfiltered result at 100 candidates.
        const match=label=>label.split('(')[0]===name
        if (!methods.some(match)) {
            const narrowed=await probe('m:'+name.slice(0,2))
            assert(narrowed.some(match), 'No client completion for '+name)
        }
    }
    const api=await probe('aw.')
    // A broad query may omit valid names. Verify them with a narrower prefix.
    for (const name of ['debugSnapshot', 'world', 'inventory', 'buildingStatus', 'jobStatus', 'terrainStatus', 'agriculture',
                        'probe', 'compatibility', 'hostProfiles', 'components', 'HANDOFF_API', 'AVAILABILITY_API', 'INTEROP_API', 'DELIVERY_API', 'REMOTE_API', 'MESSAGE_API', 'DISCOVERY_API', 'SCRIPT_INFO_API', 'scriptInfo', 'CARGO_API', 'discovery', 'fortressIdentity',
                        'OBJECT_API', 'RENDER_API', 'renderStatus', 'INPUT_API', 'inputStatus', 'HUD_API', 'hudStatus', 'WINDOW_API', 'windowStatus', 'ASSET_API', 'assetStatus', 'ANIMATION_API', 'animationStatus', 'PACK_MANAGER_API', 'RESOURCE_API', 'resourceStatus', 'AUDIO_API', 'audioStatus',
                        'isFortressLoaded', 'mapSize', 'smoothMovement', 'lifecycle', 'restart', 'stop']) {
        const match=label=>label.split('(')[0]===name
        if (!api.some(match)) {
            const narrowed=await probe('aw.'+name.slice(0,3))
            assert(narrowed.some(match),'No core completion for '+name)
            console.log('Verified by prefix:',name,'unfiltered candidates:',api.length)
        }
    }
    const layout=await probe("m:showHud('General', {",'completion',"})")
    for (const field of ['width','height','title','layer','resource'])
        assert(layout.some(label=>label===field || label===field+'?'),'Missing HUD option '+field+' in '+layout)
    const check=await probe("aw.probe({df='53.17'}).",'completion',"ok")
    assert(check.includes('checks') && check.includes('host'), 'Missing compatibility report fields')
    const life=await probe('aw.lifecycle().mods[1].','completion','status')
    assert(life.includes('retries_used') && life.includes('last_error'),'Missing lifecycle status fields')
    const direct=await probe("local mod = reqscript('anvilweave').mod('example')\nmod:sli")
    assert(direct.some(label=>label.startsWith('slider')), 'No client completion from reqscript')
    const args=await probe("m:slider('target', 'Target', ", 'signatureHelp', '1, 500)')
    assert(args?.signatures.some(s=>/slider.*key.*label.*min.*max.*opts/.test(s.label)), JSON.stringify(args))
    const subscription=await probe("m:onShared('orchard','target','display', ", 'signatureHelp', "function(e) end, '^1.0.0')")
    assert(subscription?.signatures.some(s=>/onShared.*provider.*key.*listenerKey.*fn.*range/.test(s.label)), JSON.stringify(subscription))
    const shared=await probe("local s=m:sharedKeys('orchard')[1]\nprint(s.",'completion',")")
    for (const field of ['provider','key','kind','version'])
        assert(shared.includes(field),'Missing shared key field '+field+' in '+shared)
    const snapshot=await probe("m:onShared('orchard','target','display',function(e) print(e.",'completion',") end,'^1.0.0')")
    for (const field of ['provider','key','available','value','version','kind','reason'])
        assert(snapshot.includes(field),'Missing shared snapshot field '+field+' in '+snapshot)
    console.log('Verified shared keys and snapshot fields.',subscription.signatures[0].label)
    const hold=await probe("m:reserveItem('example', 12, ", 'signatureHelp', "'target', false)")
    assert(hold?.signatures.some(s=>/reserveItem.*operation.*item_id.*target.*export/.test(s.label)), JSON.stringify(hold))
    for (const [call,fields] of [
        ["aw.scriptInfo('demo','demo')", ['sha256','bytes','name','id','state','scope','version','numeric_version']],
        ['aw.discovery()', ['available','partial','packages','shadowed','world','reason']],
        ['aw.discovery().packages[1]', ['id','state','declarations','legacy','entries','active','mounted','needed_by']],
        ['aw.discovery().packages[1].entries[1]', ['name','selected','scope','resolved_by']],
        ['aw.discovery().packages[1].declarations[1]', ['id','version','ok']],
        ['aw.fortressIdentity()', ['id','world','site','writable']],
        ['m:inspectDelivery(12)', ['id','manifest','pos']],
        ['assert(m:inspectDelivery(12)).manifest', ['format','type','material','objects','units','dimension','quality','wear']],
        ['assert(m:deliveryStock()).items[1]', ['id','eligible','reason','explanation']],
        ["m:deliveryStatus('example')", ['state','role','operation','source','target','manifest','item_id','ticket','soft']],
        ["assert(m:verifyDelivery('example')).ticket", ['owner','operation','source','target','manifest']]
    ]) {
        const actual=await probe('local result='+call+'\nif result then print(result.', 'completion', ') end')
        for (const f of fields) assert(actual.includes(f),'Missing '+f+' in '+call+' '+actual)
    }
    console.log('Verified item delivery and fortress identity fields.',hold.signatures[0].label)
    const claim=await probe("m:receiveRemote(approval, ", 'signatureHelp', "'permit')")
    assert(claim?.signatures.some(s=>/receiveRemote.*approval.*permit/.test(s.label)), JSON.stringify(claim))
    for (const [call,fields] of [
        ['m:cargoCapabilities()', ['protocols','catalog','online','writable','send','receive','reason','limits']],
        ['assert(m:cargoCapabilities()).limits', ['lines','objects','body','frame','page','batches']],
        ['assert(m:cargoCapabilities()).catalog[1]', ['type','material','recognize','send','receive','dimensionPerObject']],
        ['m:cargoStock()', ['items','lines','total','available','next_cursor']],
        ['assert(m:cargoStock()).items[1]', ['id','type','material','eligible','reason']],
        ['m:planCargo({})', ['ok','manifest','selection','lines']],
        ['assert(m:planCargo({})).manifest', ['format','body','digest','objects','lines']],
        ['assert(m:planCargo({})).lines[1]', ['type','material','objects','available','missing']],
        ["m:checkCargo('body',{})", ['ok','manifest','lines','positions']],
        ["m:checkRemoteCargo('wire','body')", ['id','role','state','kind','manifest']],
        ["m:importRemoteCargo('wire','body')", ['protocol','manifest','lines','processed','unknown','remaining','failed_index']],
        ['m:relayStatus()', ['remote','messaging','trusted','writable','online','mode','reason','service','endpoint','fortress','session']],
        ["m:remoteStatus('example')", ['id','role','operation','state','reason','conflict','next','retryable','notice']],
        ['assert(m:remoteStatus())[1]', ['id','operation','state']],
        ["m:checkRemote('wire')", ['id','kind','role','state','expires']],
        ["m:sendMessage('peer','data')", ['id','state','expires']],
        ['m:messagePump()', ['online','sent','received']]
    ]) {
        const actual=await probe('local result='+call+'\nif result then print(result.', 'completion', ') end')
        for (const f of fields) assert(actual.includes(f),'Missing '+f+' in '+call+' '+actual)
    }
    console.log('Verified cargo, remote delivery and ordinary message fields.',claim.signatures[0].label)
    const events=await probe("m:on('",'completion',"', 'test', function() end)")
    assert(events.some(label=>label.includes('unit.eat.start')), 'Missing event literals: '+events.slice(0,8))
    for (const name of ['time.season','weather.rain.start','item.destroyed','building.completed','workshop.idle','job.ended','haul.delivered','crop.harvested','farm.changed'])
        assert(events.some(label=>label.includes(name)), 'Missing event literal '+name)
    for (const [use,field] of [["m:onDate('date', {hour=6}, ", 'month_name'],
                               ["m:onMessage('mail', ", 'body'],
                               ["m:withFeature('dimensions', ", 'id'],
                               ["m:onItem('item.stack', 'count', {type='DRINK'}, ", 'delta'],
                               ["m:onBuilding('workshop.start', 'work', {type='Workshop'}, ", 'worker_id'],
                               ["m:onJob('haul.delivered', 'delivery', {hauling=true}, ", 'delivered_ids'],
                               ["m:watchArea('gate', m:mapFocus(), ", 'crossings'],
                               ["m:watchPlants('grove', m:mapFocus(), ", 'changes'],
                               ["m:onFarm('crop.mature', 'food', {plot_id=8}, ", 'plot_id'],
                               ["m:watchStock('drinks', {type='DRINK'}, 50, ", 'direction'],
                               ["m:on('time.season', 'season', ", 'season'],
                               ["m:on('weather.change', 'rain', ", 'kind']]) {
        const fields=await probe(use+"function(e) print(e.",'completion',") end)")
        assert(fields.includes(field),'Missing '+field+' for '+use+fields.slice(0,12))
    }
    const frame=await probe("m:onRender('hud', function(f) f:",'completion',"text(0, 0, 'ok') end)")
    for (const name of ['text','mark','icon','image','imageButton','button','region','mapToScreen','screenToMap'])
        assert(frame.some(label=>label.split('(')[0]===name),'Missing render method '+name+' in '+frame)
    const input=await probe("m:onRender('hud', function(f) f:button('open', 0, 0, 'Open', function(e) print(e.",'completion',") end) end)")
    for (const field of ['kind','layer_key','focused','dx','inside','delta','page'])
        assert(input.includes(field),'Missing input event field '+field+' in '+input)
    const hud=await probe("local r=aw.hudStatus()[1]\nprint(r.",'completion',")")
    for (const field of ['owner','section','width','first','last','total'])
        assert(hud.includes(field),'Missing HUD status field '+field+' in '+hud)
    const provider=await probe("local p=aw.resourceStatus().providers[1]\nprint(p.",'completion',")")
    for (const field of ['id','version','targets','enabled','priority'])
        assert(provider.includes(field),'Missing pack provider '+field)
    const pack=await probe("local r=aw.resourceStatus().bindings[1]\nprint(r.",'completion',")")
    for (const field of ['owner','target','source','kind','key','state','reason','fallback','retained'])
        assert(pack.includes(field),'Missing pack status '+field+' in '+pack)
    const sound=await probe("m:registerSound('ping','sounds/chime.wav',{",'completion',"})")
    for (const field of ['bus','volume','cooldown'])
        assert(sound.some(label=>label===field || label===field+'?'),'Missing sound option '+field)
    const clip=await probe("local r=aw.audioStatus().entries[1]\nprint(r.",'completion',")")
    for (const field of ['owner','state','duration','rate','gain','refs','plays','last_error'])
        assert(clip.includes(field),'Missing sound status '+field+' in '+clip)
    const anim=await probe("m:playAnimation('move',{",'completion',"})")
    for (const field of ['image','frames','clock','duration','dx','dy','easing','fade_in','fade_out','on_event'])
        assert(anim.some(label=>label===field || label===field+'?'),'Missing animation option '+field)
    const pose=await probe("local r=aw.animationStatus()[1]\nprint(r.",'completion',")")
    for (const field of ['state','elapsed','cycle','frame','tile','opacity','draws','fallbacks'])
        assert(pose.includes(field),'Missing animation status '+field+' in '+pose)
    const imageOptions=await probe("m:registerImage('logo','art/03.png',{",'completion',"})")
    for (const field of ['tile_width','tile_height','fallback'])
        assert(imageOptions.some(label=>label===field || label===field+'?'),'Missing image option '+field)
    const binding=await probe("local r=aw.assetStatus().entries[1]\nprint(r.",'completion',")")
    for (const field of ['owner','key','path','state','columns','refs','fade_ready','reload_error','last_fallback'])
        assert(binding.includes(field),'Missing asset field '+field+' in '+binding)
    const pool=await probe("local r=aw.assetStatus().cache\nprint(r.",'completion',")")
    for (const field of ['sheets','tiles','pixels','retiring','uploads','reuses','released','release_errors','lifetime','retained_tiles'])
        assert(pool.includes(field),'Missing cache field '+field+' in '+pool)
    const windowOptions=await probe("m:openWindow('main', {",'completion', "})")
    for (const field of ['title','width','height','resource','remember','tabs','layout'])
        assert(windowOptions.some(label=>label===field || label===field+'?'), 'Missing window option '+field)
    const win=await probe("local r=aw.windowStatus()[1]\nprint(r.",'completion',")")
    for (const field of ['tab','tab_count','panes','front','save_error'])
        assert(win.includes(field),'Missing window status field '+field+' in '+win)
    const pane=await probe("local p=aw.windowStatus()[1].panes[1]\nprint(p.",'completion',")")
    for (const field of ['page','section','first','last','total'])
        assert(pane.includes(field),'Missing pane field '+field+' in '+pane)
    const units=await probe("m:every('test', 1, '",'completion',"', function() end)")
    assert(units.some(label=>label.includes('days')), 'Missing time units: '+units.slice(0,8))
    console.log('PASS LuaLS core, client, render frame, input, HUD, window, PNG asset, animation, audio, resources, shared data, delivery, relay, message, event and timer completion. '+args.signatures[0].label)
    await request('shutdown',null)
    send({method:'exit'})
} finally {
    child.stdin.end()
    const stop=setTimeout(()=>child.kill(),1500)
    child.once('exit',()=>clearTimeout(stop))
}
