local function report()
    m:log(('Citizens: %d'):format(#m:cachedCitizenIds()))
end

if action == 'start' then
    m:every('report', 1, 'days', report)
    report()
elseif action == 'stop' then
    m:cancel('report')
    m:log('Daily census stopped.')
elseif not action or action == 'status' then
    report()
else
    qerror(usage)
end
