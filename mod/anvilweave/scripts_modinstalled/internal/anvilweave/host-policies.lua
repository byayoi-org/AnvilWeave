--@ module=true
-- A review of one contract grants no other contract. Add an exact release
-- only after running the corresponding title and fortress integration tests.
-- Return fresh data every time so readers cannot edit the running policy.
function list()
    local state=reqscript('internal/anvilweave/components').status('unit-renderer-v1')
    return {
        ['audio-v1']=reqscript('internal/anvilweave/components').status('audio-v1')=='verified' and {
            {df='53.17',platform='windows',releases={'53.17-r1','53.17-r2'}},
            {df='53.18',platform='windows',releases={'53.18-r1'}},
        } or {},
        ['unit-renderer-v1']=state=='verified' and {
            {df='53.17',platform='windows',releases={'53.17-r1','53.17-r2'}},
            {df='53.18',platform='windows',releases={'53.18-r1'}},
        } or {},
        ['fortress-lua']={
            {df='53.17',platform='windows',releases={'53.17-r1','53.17-r2'}},
            {df='53.18',platform='windows',releases={'53.18-r1'}},
        },
        ['simulation-directives-v1']={
            {df='53.18',platform='windows',releases={'53.18-r1'}},
        },
        ['military-roster-v1']={
            {df='53.17',platform='windows',releases={'53.17-r1','53.17-r2'}},
            {df='53.18',platform='windows',releases={'53.18-r1'}},
        },
        ['delivery-iron-v1']={
            {df='53.17',platform='windows',releases={'53.17-r1','53.17-r2'}},
            {df='53.18',platform='windows',releases={'53.18-r1'}},
        },
        ['smooth-movement']={
            {df='53.17',platform='windows',releases={'53.17-r1','53.17-r2'}},
            {df='53.18',platform='windows',releases={'53.18-r1'}},
        },
    }
end
