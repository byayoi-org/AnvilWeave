---@meta
-- AnvilWeave SDK | LuaLS declarations for API 1 | editor only
-- Check capability flags before using newer features on older cores.

---@alias AW.Scalar boolean|number|string
---@alias AW.Target integer|userdata|table
---@alias AW.LogLevel 'debug'|'info'|'warn'|'error'
---@alias AW.TimeUnit 'ticks'|'frames'|'days'|'months'|'years'
---@alias AW.Need 'hunger'|'thirst'|'fatigue'|'exhaustion'|'stress'|'social'|'entertainment'
---@alias AW.Page 'home'|'mods'|'settings'|'buffs'|'features'|'runtime'|'diagnostics'|'performance'|'work'|'behavior'|'events'|'triggers'|'interactions'|'plugins'|'storage'|'notifications'|'hotkeys'|'languages'|'panels'|'debug'|'world'|'inventory'|'buildings'|'jobs'|'terrain'|'farms'|'compat'|'lifecycle'|'packs'|'discovery'|'conflicts'|'impact'|'watch'|'repair'|'plans'
---@class AW.Clock
---@field year integer
---@field year_tick integer
---@field month integer 1 to 12
---@field month_name string
---@field day integer 1 to 28
---@field hour integer 0 to 23
---@field minute integer
---@field season 'spring'|'summer'|'autumn'|'winter'
---@field phase 'day'|'night' Day starts at 06:00, night at 18:00.

---@class AW.TimeEvent: AW.Clock
---@field event string
---@field previous AW.Clock

---@class AW.CalendarRule
---@field month? integer Yearly, 1 to 12
---@field day? integer Monthly, 1 to 28. Defaults to day 1 with month, otherwise every day.
---@field hour? integer 0 to 23, defaults to midnight

---@class AW.Weather
---@field available boolean
---@field kind 'clear'|'rain'|'snow'|'unknown'

---@class AW.WeatherEvent
---@field event string
---@field kind 'clear'|'rain'|'snow'
---@field previous 'clear'|'rain'|'snow'
---@field clock AW.Clock

---@class AW.Region
---@field x integer World map position of the site
---@field y integer
---@field id? integer
---@field name? string
---@field biome? string
---@field rainfall? integer
---@field temperature? integer
---@field savagery? integer
---@field evilness? integer

---@class AW.World
---@field clock AW.Clock
---@field weather AW.Weather
---@field world_name? string
---@field width? integer
---@field height? integer
---@field site_id? integer
---@field site_name? string
---@field region? AW.Region

---@alias AW.TimeEventName
---| 'time.hour'
---| 'time.day'
---| 'time.month'
---| 'time.season'
---| 'time.year'
---| 'time.dawn'
---| 'time.dusk'

---@alias AW.WeatherEventName
---| 'weather.change'
---| 'weather.rain.start'
---| 'weather.rain.stop'
---| 'weather.snow.start'
---| 'weather.snow.stop'

---@alias AW.ItemChange
---| 'item.moved'
---| 'item.container'
---| 'item.stack'
---| 'item.wear'
---| 'item.rotten'
---| 'item.consumed'
---| 'item.destroyed'

---@alias AW.BuildingChange
---| 'building.created'
---| 'building.completed'
---| 'building.removed'
---| 'workshop.start'
---| 'workshop.stop'
---| 'workshop.idle'
---| 'workshop.queue'
---| 'workshop.state'

---@alias AW.JobChange
---| 'job.created'
---| 'job.assigned'
---| 'job.started'
---| 'job.waiting'
---| 'job.suspended'
---| 'job.resumed'
---| 'job.stalled'
---| 'job.finished'
---| 'job.cancelled'
---| 'job.ended'
---| 'haul.started'
---| 'haul.delivered'

---@alias AW.Event AW.TimeEventName|AW.WeatherEventName|AW.ItemChange|AW.BuildingChange|AW.JobChange|AW.FarmChange
---| 'map.paused'
---| 'map.unpaused'
---| 'unit.death'
---| 'item.created'
---| 'building.changed'
---| 'job.completed'
---| 'production.completed'
---| 'reaction.product'
---| 'interaction.start'
---| 'interaction.end'
---| 'unit.move.start'
---| 'unit.move.step'
---| 'unit.move.stop'
---| 'unit.move.turn'
---| 'unit.move.zchange'
---| 'unit.job.change'
---| 'unit.work.start'
---| 'unit.work.change'
---| 'unit.work.stop'
---| 'unit.work.complete'
---| 'unit.eat.start'
---| 'unit.eat.stop'
---| 'unit.drink.start'
---| 'unit.drink.stop'
---| 'unit.sleep.start'
---| 'unit.sleep.stop'
---| 'unit.rest.start'
---| 'unit.rest.stop'
---| 'unit.talk.start'
---| 'unit.talk.stop'
---| 'unit.social.start'
---| 'unit.social.stop'
---| 'unit.social.change'
---| 'unit.stress.change'
---| 'unit.stress.category'
---| 'unit.emotion.new'
---| 'unit.skill.levelup'
---| 'unit.profession.change'

---AW 1.30.1+ Read-only preflight, detach and idempotent compensation.
---@class AW.Handoff
---@field prepare? fun(resource:string|string[], nextOwner:string|table<string,string>|nil, reason:string):boolean?,string?
---@field release fun(resource:string|string[], nextOwner:string|table<string,string>|nil, reason:string):boolean?,string?
---@field rollback fun(resource:string|string[], nextOwner:string|table<string,string>|nil, reason:string):boolean?,string?

---@class AW.Spec
---@field version string Semantic version, e.g. 0.1.0
---@field unavailable? string AW 1.30.1+ Report startup failure with version only. One line, 1-512 bytes.
---@field requires? table<string, string> Required mod IDs and version ranges
---@field optional? table<string, string>
---@field conflicts? table<string, string>
---@field exclusive? string[]
---@field ui? table
---@field config? table<string, AW.Setting>
---@field configVersion? integer
---@field migrations? table
---@field translations? table<string, table<string, string>>
---@field default_language? string
---@field language_packs? table
---@field resources? AW.Resources
---@field resource_packs? table<string,AW.ResourcePack> Keys must be direct required dependencies.
---@field plugin_checks? table
---@field compatibility? AW.CompatibilitySpec
---@field lifecycle? AW.LifecycleSpec
---@field records? table

---@class AW.LifecycleSpec
---@field start fun(client: AW.Client, ctx: AW.LifecycleContext): boolean?, string?
---@field stop? fun(ctx: AW.LifecycleContext)
---@field retries? integer Maximum retries per fortress session, 0 to 5. Default 0.
---@field delay_ticks? integer Retry delay in game ticks. Default 120.
---@field recover? boolean Also recover after an AW callback is stopped by an error.

---@class AW.LifecycleContext
---@field id string
---@field session integer
---@field attempt integer
---@field reason string

---@class AW.LifecycleRow
---@field id string
---@field version string
---@field status 'waiting'|'blocked'|'running'|'starting'|'stopping'|'stopped'|'retrying'|'failed'
---@field attempts integer
---@field retries_used integer
---@field retries integer
---@field delay_ticks integer
---@field recover boolean
---@field pending boolean
---@field dependency? string Managed provider holding this start.
---@field reason? string
---@field last_error? string
---@field stop_error? string

---@class AW.LifecycleReport
---@field scope? string
---@field session integer
---@field fortress boolean
---@field mods AW.LifecycleRow[]
---@field running integer
---@field stopped integer
---@field waiting integer
---@field blocked integer
---@field failed integer
---@field retrying integer

---@alias AW.HostProfile 'fortress-lua'|'smooth-movement'|'unit-renderer-v1'

---@class AW.Component
---@field state 'absent'|'disabled'|'incomplete'|'invalid'|'unreadable'|'verified'
---@field file? string
---@field abi? table<string,string> Verified component interface versions. Check the host profile separately.

---@class AW.HostPolicy
---@field df string
---@field platform string
---@field releases string[]

---@class AW.MovementState
---@field enabled boolean
---@field flip boolean
---@field zlevel boolean

---@class AW.CompatibilitySpec
---@field profile? AW.HostProfile Exact hosts validated for this interface (AW 1.30+).
---@field df? string Required DF release or range.
---@field dfhack? string Required DFHack release or range.
---@field features? table<string, AW.CapabilityRule> Optional paths. All checks for one path must pass.

---@class AW.CapabilityRule
---@field profile? AW.HostProfile
---@field df? string
---@field dfhack? string
---@field lua? string[] Paths to raw functions under dfhack.
---@field plugins? table<string, {dfhack?: string, enabled?: boolean}> Exact plugin host only.

---@class AW.Host
---@field platform? string
---@field df? string
---@field df_raw? string
---@field dfhack? string

---@class AW.Check
---@field kind 'df'|'dfhack'|'lua'|'plugin'|'profile'
---@field profile? AW.HostProfile
---@field name string
---@field expected? string
---@field actual? string
---@field ok boolean
---@field code? string
---@field reason? string
---@field plugin? table

---@class AW.Checks
---@field ok boolean
---@field reason? string
---@field checks AW.Check[]

---@class AW.Probe: AW.Checks
---@field host AW.Host

---@class AW.FeatureCheck: AW.Checks
---@field key string

---@class AW.ModCompatibility: AW.Checks
---@field action? 'declared_match'|'fallback'|'check_aw'|'check_mod'|'dependencies'|'conflict'|'plugin'|'component'|'lifecycle'|'multiple'|'unverified'
---@field advice? string
---@field id string
---@field version? string
---@field status 'ready'|'degraded'|'blocked'|'undeclared'
---@field features AW.FeatureCheck[]

---@class AW.CompatibilityReport
---@field scope? string
---@field host AW.Host
---@field previous_dfhack? string
---@field previous_df? string Inferred stable DF version, using current platform and policy.
---@field mods AW.ModCompatibility[]
---@field changes {owner: string, feature?: string, kind: string, name: string, expected: string, before: boolean, after: boolean}[]
---@field ready integer
---@field degraded integer
---@field blocked integer
---@field undeclared integer
---@field unavailable integer

---@class AW.Setting
---@field default AW.Scalar
---@field label? string
---@field help? string
---@field integer? boolean
---@field min? number
---@field max? number
---@field step? number
---@field choices? AW.Scalar[]

---@class AW.ItemEventFilter
---@field type? string DF item token, e.g. DRINK or FOOD
---@field material? string
---@field minQuality? integer 0 to 6
---@field maxQuality? integer 0 to 6

---@class AW.ItemFilter: AW.ItemEventFilter
---@field rotten? boolean Include only spoiled items if true or exclude them if false.

---Opaque, short-lived token. Keep in the owning client's Lua state only.
---@class AW.ObjectRef

---@alias AW.ObjectKind 'unit'|'item'|'building'|'job'
---@alias AW.RefFailure 'missing'|'replaced'|'invalid_ref'|'unavailable'

---@alias AW.MilitaryFailure 'invalid_argument'|'unsupported'|'no_fortress'|'not_registered'|'unavailable'|'no_squad'|'stale_revision'|'stale_session'
---@alias AW.SquadMemberStatus 'present'|'absent'|'expedition'|'dead'|'unknown'
---@alias AW.ExpeditionState 'empty'|'local_present'|'partial'|'unresolved'|'army_linked'

---@class AW.MilitaryCapabilities
---@field roster boolean
---@field planning boolean
---@field batch_planning? boolean AW 1.54+ One fresh local roster read for 1-8 squads
---@field item_claims? boolean AW 1.54+ Checks AW military.item.<id> holders
---@field observe boolean AW 1.52+ Local comparison only. False on AW 1.51.
---@field ammunition? boolean AW 1.53+ Local ammunition diagnostics are supported
---@field depart boolean False through AW 1.54
---@field recall boolean False through AW 1.54
---@field exclusive? boolean AW 1.52+ False. No verified exclusive use.
---@field return_verified? boolean AW 1.52+ False. No verified return.
---@field reasons table<string,string> Reason codes keyed by unavailable capability

---@class AW.UniformRequirement
---@field category integer Zero-based native uniform category
---@field item_id? integer Specific local item requested by this uniform
---@field assigned integer[] Local item IDs

---@class AW.SquadDuty
---@field routine integer Zero-based index of the current routine
---@field month integer Zero-based month
---@field scheduled integer Number of scheduled orders this month
---@field orders integer Number of direct squad orders

---@class AW.SquadMemberDuty
---@field active? boolean Live duty participation. Absent when activity links cannot be verified.
---@field orders integer Number of direct orders for this position
---@field patrol boolean Current patrol assignment

---@class AW.SquadAmmoRequest
---@field amount integer Native target for this squad request. No individual quota is implied.
---@field combat boolean Combat use
---@field training boolean Training use
---@field assigned_stacks integer Number of assigned stacks
---@field assigned_rounds? integer Number of assigned rounds, when known

---@class AW.SquadAmmunition
---@field requests AW.SquadAmmoRequest[] Each request has its own squad target
---@field paired_stacks integer Number of stack-to-unit mappings. Carrying is checked separately.

---@class AW.MemberAmmunition
---@field state 'carried'|'missing'|'unknown' Local evidence from a worn quiver. Does not establish readiness.
---@field quiver_assigned? boolean The position has an assigned quiver
---@field quiver_worn? boolean The member is wearing a quiver
---@field carried_rounds? integer Rounds verified in the worn quiver
---@field combat_rounds? integer Carried rounds matching the equipped weapon and a combat request

---@class AW.SquadEquipment
---@field assigned integer[] Distinct assigned item IDs
---@field requirements AW.UniformRequirement[]
---@field missing integer[] Assigned items not verified as equipped
---@field worn integer[] Equipped item IDs
---@field carried integer[] Other inventory item IDs
---@field unfilled integer Requirements with no assigned piece
---@field unknown boolean Evidence is incomplete
---@field ammunition? AW.MemberAmmunition AW 1.53+ Omitted for melee members with no ranged evidence

---@class AW.SquadMember
---@field hf_id integer Local historical figure ID
---@field unit_id? integer Local unit ID when known
---@field army_id? integer Verified membership of an army
---@field equipment? AW.SquadEquipment Only available for a local member
---@field duty? AW.SquadMemberDuty AW 1.53+ Position-specific orders and current duty
---@field slot integer Zero-based native slot
---@field status AW.SquadMemberStatus
---@field eligible boolean
---@field occupied? boolean A tracked figure or unit resource is held
---@field reasons string[]

---@class AW.Squad
---@field id integer Local to the current world. Zero is valid.
---@field name string
---@field revision string Opaque, valid only in the current fortress session
---@field assigned integer
---@field present integer
---@field eligible integer
---@field skipped integer
---@field occupied? boolean The tracked squad resource is held
---@field duty? AW.SquadDuty AW 1.53+ Schedule and direct squad orders
---@field ammunition? AW.SquadAmmunition AW 1.53+ Local squad requests and assignment counts
---@field reasons string[]
---@field members AW.SquadMember[]

---@class AW.SquadRoster
---@field squads AW.Squad[] Empty if the fortress has no squads
---@field assigned integer
---@field present integer
---@field eligible integer
---@field skipped integer

---@class AW.ExpeditionPlan
---@field ok boolean Read-only whole-squad eligibility. Grants no authorization.
---@field squad_id integer
---@field revision string
---@field assigned integer
---@field present integer
---@field eligible integer
---@field skipped integer
---@field reasons string[]

---@class AW.ExpeditionSelection
---@field squad_id integer Local ID from the selected roster row
---@field revision string Original opaque token from that same row

---@class AW.ExpeditionBatchRow
---@field squad_id integer
---@field ok boolean
---@field revision? string Absent for stale, missing or repeated selections
---@field assigned? integer Counts are absent for a missing squad
---@field present? integer
---@field eligible? integer
---@field skipped? integer
---@field reasons string[]

---@class AW.ExpeditionBatch
---@field plans AW.ExpeditionBatchRow[] In selection order
---@field reasons string[] Distinct blocking reasons
---@field ok boolean All selections passed in the same read. Never a dispatch permit.

---Local observations only. Never use them to authorize an action or release a claim.
---@class AW.ExpeditionObservation
---@field squad_id integer
---@field revision string Current squad revision
---@field baseline string Opaque comparison token for this client, session and squad
---@field assigned integer
---@field present integer
---@field linked integer Members with status expedition
---@field absent integer
---@field dead integer
---@field unknown integer
---@field skipped integer
---@field state AW.ExpeditionState Local evidence only
---@field members AW.SquadMember[]
---@field reasons string[]
---@field compared boolean True when a previous observation baseline was available
---@field roster_changed boolean
---@field equipment_changed boolean
---@field equipment_unknown boolean Incomplete evidence prevents confirming unchanged equipment
---@field orders_changed boolean
---@field mission_assigned? boolean Native assignment, when known
---@field duty? AW.SquadDuty AW 1.54+ Same sample as the member observations
---@field ammunition? AW.SquadAmmunition AW 1.54+ Same sample as the member observations
---@field departed_verified boolean Always false through AW 1.54
---@field return_verified boolean Always false through AW 1.54
---@field exclusive_verified boolean Always false through AW 1.54

---@class AW.UnitInfo
---@field id integer
---@field histfig_id integer
---@field race integer
---@field name string
---@field active boolean
---@field alive boolean
---@field tick integer
---@field job_id? integer
---@field pos? AW.Position

---@class AW.ItemInfo
---@field id integer
---@field type string
---@field stack integer
---@field quality integer
---@field material? string
---@field pos? {x:integer,y:integer,z:integer}
---@field wear? integer
---@field rotten boolean
---@field container_id? integer

---@class AW.ItemEvent
---@field event AW.ItemChange|'item.created'
---@field id integer
---@field tick integer
---@field previous? AW.ItemInfo Absent on creation.
---@field item? AW.ItemInfo Absent on destruction or consumption of the final unit.
---@field delta? integer Signed change in stack units.
---@field reason? 'missing'|'garbage_collect' Observed lifecycle end
---@field worker_id? integer Citizen observed eating or drinking
---@field job_id? integer
---@field job? 'Eat'|'DrinkItem'

---@class AW.StockEvent
---@field event 'stock.threshold'
---@field direction 'below'|'recovered'
---@field threshold integer
---@field previous integer Previous units
---@field previous_objects integer
---@field units integer
---@field objects integer
---@field started integer First tick of this rolling count
---@field tick integer Last tick of this rolling count

---@class AW.Inventory
---@field budget_ms integer Soft time target for a scan slice
---@field scanning boolean
---@field meals boolean
---@field slice integer
---@field interval integer
---@field passes integer
---@field slices integer
---@field visited integer
---@field filters integer
---@field progress integer
---@field subscriptions {id:string,event:string,threshold?:integer,units?:integer,objects?:integer}[]

---@class AW.ItemSearch: AW.ItemFilter
---@field limit? integer

---@class AW.BuildingFilter
---@field type? string
---@field subtype? string
---@field complete? boolean
---@field limit? integer

---@class AW.BuildingEventFilter
---@field id? integer
---@field type? string
---@field subtype? string
---@field complete? boolean

---@alias AW.WorkState 'building'|'removing'|'idle'|'queued'|'suspended'|'working'

---@class AW.BuildingInfo
---@field id integer
---@field name string
---@field type string
---@field type_id integer
---@field subtype? string
---@field subtype_id integer
---@field custom_id integer
---@field pos AW.Position
---@field bounds {x1:integer,y1:integer,x2:integer,y2:integer,z:integer}
---@field job_count integer
---@field stage integer
---@field max_stage integer
---@field complete boolean

---@class AW.BuildingJob
---@field id integer
---@field job string
---@field reaction? string
---@field worker_id? integer
---@field timer integer
---@field active boolean
---@field suspended boolean
---@field repeating boolean

---@class AW.BuildingState: AW.BuildingInfo
---@field tick integer
---@field state AW.WorkState
---@field jobs AW.BuildingJob[] In queue order
---@field worker_ids integer[] Assigned workers
---@field active_job_id? integer
---@field worker_id? integer First active worker

---@class AW.BuildingEvent
---@field event AW.BuildingChange
---@field id integer
---@field tick integer
---@field building? AW.BuildingState|AW.BuildingInfo Absent on removal
---@field previous? AW.BuildingState|AW.BuildingInfo Absent on creation
---@field job_id? integer Started or stopped job
---@field worker_id? integer Started or stopped worker

---@alias AW.JobState 'waiting'|'assigned'|'working'|'hauling'|'suspended'
---@alias AW.JobOutcome 'completed'|'cancelled'|'unknown'
---@alias AW.JobReason 'native'|'destination'|'item_lost'|'removed_suspended'|'disappeared'

---@class AW.JobFilter
---@field id? integer
---@field job? string Exact DF job enum name
---@field worker_id? integer
---@field building_id? integer
---@field item_id? integer
---@field state? AW.JobState
---@field hauling? boolean
---@field reaction? string

---@class AW.JobSearch: AW.JobFilter
---@field limit? integer

---@class AW.JobWatch: AW.JobFilter
---@field after? integer Only for job.stalled. At least 10 ticks, default 1200.

---@class AW.JobHistoryFilter: AW.JobSearch
---@field outcome? AW.JobOutcome

---@class AW.Cargo
---@field id integer
---@field pos? AW.Position
---@field first_pos? AW.Position First observed tile
---@field first_in_transit boolean
---@field container_id? integer
---@field holder_id? integer
---@field carried boolean
---@field seen_away? boolean

---@class AW.Haul
---@field cargo AW.Cargo[]
---@field source? AW.Position Single cargo observed before pickup
---@field destination? AW.Position
---@field container_id? integer Target bin, barrel or vehicle
---@field in_transit boolean
---@field incomplete boolean Cargo references lost during observation

---@class AW.JobInfo
---@field do_now? boolean Native high-priority flag, if known.
---@field id integer
---@field job string
---@field state AW.JobState
---@field tick integer
---@field first_tick integer
---@field unchanged_ticks integer
---@field started boolean Work observed during this assignment
---@field picked_up boolean Hauling observed during this assignment
---@field pos? AW.Position
---@field worker_id? integer
---@field worker_pos? AW.Position
---@field building_id? integer
---@field item_ids integer[]
---@field inputs integer[]
---@field timer integer
---@field suspended boolean
---@field repeating boolean
---@field item_lost boolean
---@field reaction? string
---@field hauling boolean
---@field haul? AW.Haul

---@class AW.JobEnd
---@field previous AW.JobInfo
---@field outcome AW.JobOutcome
---@field reason AW.JobReason
---@field inferred boolean Cancellations are inferred
---@field delivered_ids? integer[]
---@field tick integer
---@field finished_tick? integer Native DFHack notification tick

---@class AW.JobEvent
---@field event AW.JobChange
---@field id integer
---@field job string
---@field tick integer
---@field previous? AW.JobInfo
---@field current? AW.JobInfo
---@field worker_id? integer
---@field building_id? integer
---@field outcome? AW.JobOutcome
---@field reason? AW.JobReason
---@field inferred? boolean
---@field delivered_ids? integer[]
---@field finished_tick? integer

---@class AW.JobIssue
---@field kind 'shared_item'|'shared_worker'|'duplicate_order'|'stalled'
---@field job_ids integer[]
---@field ticks? integer
---@field resource? integer|string

---@class AW.JobStatus
---@field tick integer
---@field interval integer
---@field observing boolean
---@field scans integer
---@field jobs AW.JobInfo[]
---@field counts table<AW.JobState,integer>
---@field hauls integer
---@field issues AW.JobIssue[]
---@field recent AW.JobEnd[]

---@class AW.BuildingStatus
---@field tick integer
---@field total integer
---@field workshops AW.BuildingState[] Includes furnaces
---@field counts table<AW.WorkState,integer>
---@field scanning boolean
---@field watching boolean
---@field interval integer
---@field workshop_interval integer
---@field slice integer
---@field progress integer
---@field passes integer
---@field slices integer
---@field samples integer

---@class AW.PanelOptions
---@field page? string Section name. Defaults to General.
---@field help? string UTF-8 text or @translation_key

---@class AW.Slider: AW.PanelOptions
---@field default? number
---@field integer? boolean
---@field step? number
---@field changed? fun(mod: AW.Client, value: number, previous: number)

---@class AW.Toggle: AW.PanelOptions
---@field default? boolean
---@field changed? fun(mod: AW.Client, value: boolean, previous: boolean)

---@class AW.Dropdown: AW.PanelOptions
---@field default? AW.Scalar
---@field labels? table<AW.Scalar, string>
---@field changed? fun(mod: AW.Client, value: AW.Scalar, previous: AW.Scalar)

---@class AW.Row
---@field id integer|string Unique within this list
---@field label string
---@field detail? string
---@field group? string

---@class AW.Notice
---@field key? string Reuse a key to merge repeats
---@field category? string
---@field priority? integer 0 to 3
---@field unit_id? integer Mutually exclusive with building_id
---@field building_id? integer
---@field silent? boolean
---@field utf8? boolean

---@class AW.NoticeFilter
---@field category? string
---@field unread? boolean
---@field min_priority? integer

---@class AW.DebugOptions
---@field kind? 'log'|'watch'|'trace'
---@field level? AW.LogLevel Minimum severity
---@field limit? integer 1 to 768

---@class AW.DebugRow
---@field kind 'log'|'watch'|'trace'
---@field owner string
---@field tick integer
---@field seq integer
---@field parent? integer
---@field level AW.LogLevel
---@field message? string
---@field key? string
---@field value? AW.Scalar
---@field changes? integer
---@field source? string
---@field label? string
---@field outcome? string
---@field reason? string
---@field ms? number

---@class AW.DebugSnapshot
---@field entries AW.DebugRow[]
---@field matched integer
---@field scope? string
---@field revision integer
---@field tracing boolean
---@field trace_owner? string
---@field overwritten_logs integer
---@field overwritten_traces integer

---@class AW.Post
---@field key? string
---@field ttl? integer Game ticks
---@field priority? integer 0 to 3
---@field mode? 'latest'|'first'|'sum'

---@class AW.Effect
---@field add? number
---@field mul? number
---@field duration? string Use a positive duration such as 2t or 3d

---@class AW.Interaction
---@field duration? integer
---@field cooldown? integer
---@field radius? integer

---@class AW.Position
---@field x integer
---@field y integer
---@field z integer

---@class AW.FortressIdentity
---@field id string Stable local fortress identifier. Copies may share the same identity.
---@field world string World digest, independent of the local site number.
---@field site integer Local site number, never a transfer address.
---@field writable boolean Whether the current host supports controlled item operations.

---Portable data only. Version 1 accepts exactly one plain iron bar.
---@class AW.DeliveryManifest
---@field format integer Schema version 1
---@field type 'BAR'
---@field material 'INORGANIC:IRON'
---@field objects integer Count of physical objects
---@field units integer Count of stack units
---@field dimension integer Material amount
---@field quality integer
---@field wear integer

---@class AW.DeliveryInspection
---@field id integer Local item ID, never part of the manifest
---@field pos AW.Position
---@field manifest AW.DeliveryManifest

---@class AW.ReceiptPreview
---@field manifest AW.DeliveryManifest
---@field pos AW.Position Destination chosen in this fortress

---@class AW.DeliveryCandidate
---@field id integer
---@field eligible boolean
---@field reason? string Rejection code
---@field explanation? string

---@class AW.DeliveryStock
---@field total integer
---@field available integer
---@field items AW.DeliveryCandidate[]

---Locally verified receipt evidence. An arbitrary file cannot authorize a deposit.
---@class AW.DeliveryTicket
---@field owner string Mod ID
---@field operation string
---@field source string
---@field target string
---@field manifest AW.DeliveryManifest

---Opaque authorization issued to this client in this loaded fortress. Never save it.
---@class AW.DeliveryApproval

---@alias AW.DeliveryState 'reserved'|'cancelled'|'debit_pending'|'debited'|'released'|'credit_pending'|'credited'|'complete'

---@class AW.DeliveryResult
---@field state AW.DeliveryState
---@field role 'source'|'target'
---@field operation string
---@field source string
---@field target string
---@field manifest AW.DeliveryManifest
---@field item_id? integer Local only
---@field ticket? AW.DeliveryTicket After a verified debit
---@field soft boolean A reservation cannot lock an item against the game itself.

---Optional transport and signed AWX1 delivery are separate capabilities.
---@class AW.RelayStatus
---@field messaging boolean Ordinary AWM1 messages are enabled
---@field remote boolean Remote physical delivery is enabled
---@field trusted boolean
---@field writable boolean Current host supports controlled item operations
---@field online boolean Local adapter heartbeat is fresh
---@field mode? 'test'|'live'
---@field reason? string
---@field service? string
---@field endpoint? string
---@field fortress? string
---@field session? string Never reuse a session after a reload

---@alias AW.RemoteRequest 'debit'|'claim'|'receipt'|'query'|'freeze'
---@alias AW.RemoteState 'reserved'|'cancelled'|'debit_pending'|'debited'|'released'|'granted'|'credit_pending'|'credited'|'complete'|'confirmed'|'frozen'

---AWX2. Always query the loaded fortress and the current relay before dispatch.
---@alias AW.CargoType 'BAR'|'BOULDER'|'ROUGH'|'WOOD'
---@alias AW.CargoMaterial 'INORGANIC:BRASS'|'INORGANIC:BRONZE'|'INORGANIC:COPPER'|'INORGANIC:GOLD'|'INORGANIC:IRON'|'INORGANIC:LEAD'|'INORGANIC:NICKEL'|'INORGANIC:PLATINUM'|'INORGANIC:SILVER'|'INORGANIC:STEEL'|'INORGANIC:TIN'|'INORGANIC:ZINC'|'INORGANIC:BASALT'|'INORGANIC:GALENA'|'INORGANIC:GRANITE'|'INORGANIC:HEMATITE'|'INORGANIC:LIMESTONE'|'INORGANIC:LIMONITE'|'INORGANIC:MAGNETITE'|'INORGANIC:MALACHITE'|'INORGANIC:MARBLE'|'INORGANIC:SLATE'|'INORGANIC:EMERALD'|'INORGANIC:RUBY'|'INORGANIC:SAPPHIRE'|'PLANT:BIRCH:WOOD'|'PLANT:MAPLE:WOOD'|'PLANT:OAK:WOOD'|'PLANT:PINE:WOOD'|'PLANT:WILLOW:WOOD'

---@class AW.CargoFilter
---@field type? AW.CargoType
---@field material? AW.CargoMaterial

---@class AW.CargoSpec
---@field type AW.CargoType
---@field material AW.CargoMaterial

---@class AW.CargoRequestLine: AW.CargoSpec
---@field objects integer Individual items, not material volume. Eight maximum across all rows.
---@field unitsPerObject? integer Must be 1
---@field dimensionPerObject? integer 150 per complete bar, 1 for all other supported profiles
---@field quality? integer Must be 0
---@field wear? integer Must be 0

---@class AW.CargoProfile: AW.CargoSpec
---@field unitsPerObject integer
---@field dimensionPerObject integer
---@field quality integer
---@field wear integer
---@field catalogGeneration integer
---@field history boolean
---@field recognize boolean
---@field send boolean
---@field receive boolean
---@field reason? string

---@class AW.CargoLimits
---@field lines integer Maximum input lines before merging
---@field objects integer Maximum count across the manifest
---@field body integer Maximum ASCII body bytes
---@field frame integer Maximum signed frame bytes
---@field page integer Local item page size
---@field batches integer Local batch capacity
---@field scan_ms integer Cooperative stock/selection time budget in milliseconds

---@class AW.CargoCapabilities: AW.RelayStatus
---@field protocols {AWX1:boolean, AWX2:boolean} Local protocol support, independent of peer support.
---@field catalog AW.CargoProfile[]
---@field limits AW.CargoLimits
---@field send boolean
---@field receive boolean

---@class AW.CargoCandidate: AW.CargoSpec
---@field id integer Local selection only
---@field eligible boolean
---@field reason? string

---@class AW.CargoCount: AW.CargoSpec
---@field total integer
---@field available integer
---@field reason? string

---@class AW.CargoStock
---@field total integer Full filtered item count
---@field available integer Full filtered exportable count
---@field lines AW.CargoCount[]
---@field items AW.CargoCandidate[]
---@field next_cursor? integer Pass as the next cursor while using the same filter

---@class AW.CargoLine: AW.CargoSpec
---@field objects integer
---@field unitsPerObject integer
---@field dimensionPerObject integer
---@field quality integer
---@field wear integer

---@class AW.CargoManifest
---@field catalogGeneration integer
---@field format integer 2
---@field body string Canonical ASCII manifest. Only this field is sent with a frame.
---@field digest string SHA-256 of the exact body bytes
---@field objects integer Total physical item count
---@field lines AW.CargoLine[] Ordered and merged

---@class AW.CargoPlanLine: AW.CargoCount
---@field objects integer
---@field missing integer

---@class AW.CargoPlan
---@field ok boolean False on shortage, with a usable manifest for demand.
---@field manifest AW.CargoManifest
---@field selection integer[] Local candidate IDs in manifest order, sorted within each line.
---@field lines AW.CargoPlanLine[]

---@class AW.CargoCheckLine: AW.CargoSpec
---@field objects integer
---@field ok boolean
---@field missing integer
---@field reason? string

---@class AW.CargoCheck
---@field ok boolean
---@field manifest AW.CargoManifest
---@field lines AW.CargoCheckLine[]
---@field positions AW.Position[] One distinct local tile per object

---@class AW.CargoError
---@field stage string
---@field line? integer One-based manifest line
---@field index? integer One-based object index
---@field missing? integer
---@field next? string
---@field lines? AW.CargoCheckLine[]

---@class AW.CargoRemoteCheck
---@field id string
---@field kind 'offer'|'order'|'grant'|'permit'|'confirmed'|'status'|'frozen'
---@field role 'source'|'target'
---@field state string
---@field expires integer Signed frame expiry in Unix seconds
---@field manifest AW.CargoManifest

---@class AW.CargoProgress: AW.CargoSpec
---@field objects integer
---@field mismatch? integer Frozen only. Recorded effects not matched by current local evidence.
---@field processed integer With recorded item evidence
---@field unknown integer Uncertain outcome, never replay
---@field remaining integer Not yet attempted

---@class AW.RemoteStatus
---@field id string Global ID for one delivery direction
---@field role 'source'|'target'
---@field operation string Local operation ID
---@field state AW.RemoteState
---@field reason? string
---@field conflict? string
---@field next string
---@field retryable boolean Only retry communication or checks, never physical changes
---@field notice boolean A freeze notice is pending
---@field protocol? string AWX2 for batch delivery
---@field manifest? AW.CargoManifest AWX2 only
---@field lines? AW.CargoProgress[] AWX2 only
---@field mismatch? integer Frozen only. Sum of mismatches in lines.
---@field processed? integer
---@field unknown? integer
---@field remaining? integer
---@field failed_index? integer One-based object index

---@class AW.RemoteCheck
---@field id string
---@field kind 'order'|'grant'|'permit'|'confirmed'|'status'|'frozen'
---@field role 'source'|'target'
---@field state string
---@field expires integer Unix seconds

---Local decision for one delivery, destination, client and loaded session.
---@class AW.RemoteApproval

---@class AW.MessageOptions
---@field id? string 64 lowercase hex digits. Keep this ID stable across retries.
---@field ttl? integer 1 to 86400 seconds, default 300

---@alias AW.MessageState 'queued'|'awaiting'|'acked'|'cancelled'|'expired'

---@class AW.MessageStatus
---@field id string Transport ID, independent of any delivery ID
---@field state AW.MessageState
---@field expires integer Unix seconds

---@class AW.MessageEvent
---@field kind 'message'|'status'
---@field id string
---@field expires integer Unix seconds
---@field state? AW.MessageState For status notifications
---@field from? string Sender endpoint
---@field source? string Sender fortress ID
---@field body? string Opaque data, never a command or authorization
---@field issued? integer Unix seconds

---@class AW.MessagePump
---@field online boolean
---@field sent boolean
---@field received boolean

---@class AW.Area
---@field x1 integer
---@field y1 integer
---@field z1 integer
---@field x2 integer
---@field y2 integer
---@field z2 integer

---@alias AW.Liquid 'dry'|'water'|'magma'
---@alias AW.TileChange 'terrain'|'dig'|'excavated'|'liquid'|'temperature'|'light'|'outside'|'subterranean'|'visibility'|'flood'|'magma'|'heat'

---@alias AW.FarmChange
---| 'crop.sown'
---| 'crop.growth'
---| 'crop.mature'
---| 'crop.harvested'
---| 'crop.removed'
---| 'farm.changed'

---@alias AW.CropStage 'sown'|'growing'|'mature'
---@class AW.CropFilter
---@field plot_id? integer
---@field id? integer Current item ID
---@field seed_id? integer Original seed item ID if known
---@field species? string Plant raw ID
---@field stage? AW.CropStage

---@class AW.Crop
---@field id integer
---@field seed_id? integer Linked across an observed unique conversion
---@field form 'seed'|'plant'
---@field plot_id integer
---@field species string
---@field stage AW.CropStage
---@field pos AW.Position
---@field duration integer
---@field counter integer
---@field progress number Growth fraction in [0, 1]

---@class AW.Farm
---@field id integer
---@field pos AW.Position
---@field crops AW.Crop[]
---@field counts table<string,integer> Standing crops per species
---@field complete boolean
---@field fertilization integer
---@field max_fertilization integer
---@field plan table<string,string> Seasonal raw IDs
---@field selected? string Current season raw ID
---@field mature integer

---@class AW.FarmEvent
---@field event AW.FarmChange
---@field tick integer
---@field id integer Current item ID or farm ID for farm.changed
---@field seed_id? integer
---@field plot_id integer
---@field species? string
---@field previous? AW.Farm|AW.Crop
---@field current? AW.Farm|AW.Crop
---@field job_id? integer Matching harvest completion
---@field finished_tick? integer

---@class AW.PlantSpecies
---@field species string
---@field name string
---@field tree boolean
---@field seed boolean
---@field duration integer
---@field underground_min integer
---@field underground_max integer
---@field seasons table<string,boolean>
---@field season string
---@field season_ok boolean
---@field window_ok boolean Season window covers growth

---@class AW.PlantingInfo
---@field tile AW.Tile
---@field plant AW.PlantSpecies
---@field soil boolean
---@field mud boolean
---@field depth_ok boolean Surface or underground match
---@field candidate boolean Preliminary assessment only

---@alias AW.PlantKind 'tree'|'shrub'
---@alias AW.PlantChange 'appeared'|'removed'|'matured'|'grown'|'died'|'felled'
---@class AW.Plant
---@field pos AW.Position Root tile
---@field tick integer
---@field species string
---@field name string
---@field kind AW.PlantKind
---@field stage 'sapling'|'tree'|'shrub'|'dead'
---@field counter integer
---@field height integer
---@field dead boolean

---@class AW.PlantFilter
---@field kind? AW.PlantKind
---@field species? string

---@class AW.PlantOptions: AW.PlantFilter
---@field changes? AW.PlantChange[]

---@class AW.PlantDelta
---@field pos AW.Position
---@field tick integer
---@field species string
---@field changes table<AW.PlantChange,boolean>
---@field job_id? integer Matched felling job

---@class AW.PlantEvent: AW.PlantDelta
---@field event 'plant.change'
---@field previous? AW.Plant
---@field current? AW.Plant

---@class AW.PlantCounts
---@field trees integer
---@field saplings integer
---@field shrubs integer
---@field dead integer
---@field hidden integer
---@field unavailable integer
---@field species table<string,integer>

---@class AW.PlantStatus
---@field id string
---@field area AW.Area
---@field total integer
---@field index integer
---@field passes integer
---@field ready boolean
---@field finished? integer
---@field counts? AW.PlantCounts
---@field events integer
---@field last? AW.PlantDelta

---@class AW.Agriculture
---@field tick integer
---@field season string
---@field farms AW.Farm[]
---@field total integer Standing crops
---@field mature integer
---@field observing boolean Farm monitoring
---@field interval integer
---@field scans integer
---@field watches AW.PlantStatus[]

---@class AW.TileFilter
---@field visible? boolean
---@field tiletype? string
---@field shape? string
---@field material? string DF tile material category
---@field liquid? AW.Liquid
---@field light? boolean
---@field outside? boolean
---@field subterranean? boolean
---@field dig? string

---@class AW.Tile: AW.TileFilter
---@field pos AW.Position
---@field visible boolean Hidden tiles have only pos and visible
---@field special? string Tile special attribute, including mining stages
---@field temperature? integer Native DF temperature units
---@field depth? integer Liquid depth from 0 to 7

---@class AW.AreaOptions
---@field changes? AW.TileChange[] Match any selected change
---@field water_at? integer Water depth threshold from 1 to 7, default 4
---@field heat_at? integer Temperature threshold in DF units, required for heat alerts

---@class AW.TileDelta
---@field tick integer
---@field pos AW.Position
---@field changes table<AW.TileChange,boolean>
---@field crossings table<string,'rise'|'fall'>

---@class AW.TileEvent: AW.TileDelta
---@field event 'tile.change'
---@field previous AW.Tile
---@field current AW.Tile

---@class AW.AreaCounts
---@field visible integer
---@field hidden integer
---@field unavailable integer
---@field water integer
---@field magma integer
---@field light integer
---@field outside integer
---@field subterranean integer
---@field designated integer
---@field min_temp? integer
---@field max_temp? integer

---@class AW.AreaStatus
---@field id string
---@field area AW.Area
---@field total integer
---@field index integer Tiles sampled in the current pass
---@field passes integer Completed passes for these bounds
---@field ready boolean This listener has sampled every tile
---@field finished? integer Last completed pass tick
---@field counts? AW.AreaCounts Last completed pass
---@field events integer
---@field last? AW.TileDelta
---@field water_at integer
---@field heat_at? integer

---@class AW.TerrainStatus
---@field size AW.Position Dimensions in tiles
---@field tick integer
---@field interval integer
---@field budget integer
---@field slices integer
---@field areas integer Distinct areas
---@field watches AW.AreaStatus[]
---@field tile? AW.Tile Present if a position was provided and the block is allocated

---@class AW.ScreenTile
---@field x integer Map viewport column, not a UI column
---@field y integer Map viewport row

---@class AW.MapViewport
---@field x1 integer
---@field y1 integer
---@field x2 integer
---@field y2 integer
---@field z integer
---@field width integer
---@field height integer
---@field map_width integer
---@field map_height integer

---@class AW.Viewport
---@field width integer Interface width in UI cells
---@field height integer Interface height in UI cells
---@field left integer
---@field top integer
---@field screen_width integer
---@field screen_height integer
---@field graphics boolean
---@field map? AW.MapViewport

---@alias AW.Icon 'star'|'heart'|'warning'|'info'|'check'
---@alias AW.InputKind 'click'|'right'|'activate'|'press'|'drag'|'release'|'cancel'|'scroll'

---@alias AW.WindowLayout string|AW.WindowRow|AW.WindowColumn
---@class AW.WindowRow
---@field row AW.WindowLayout[] Side-by-side panes

---@class AW.WindowColumn
---@field column AW.WindowLayout[] Stacked panes

---@class AW.WindowTab
---@field title string
---@field layout AW.WindowLayout

---@class AW.WindowOptions
---@field title? string UTF-8 title or @translation_key
---@field layout? AW.WindowLayout Page name, row or column. Mutually exclusive with tabs.
---@field tabs? (string|AW.WindowTab)[] One to twelve tabs
---@field x? integer Negative coordinates anchor to the far edge
---@field y? integer
---@field width? integer 20..84, default 44, grows to fit panes
---@field height? integer 8..34, default 17, grows to fit panes
---@field remember? boolean Remember position and dimensions per site. Default true.
---@field resource? string Require an existing claim

---@class AW.WindowStatus
---@field owner string
---@field key string
---@field state 'pending'|'active'|'waiting'|'no_space'|'failed'
---@field front boolean Topmost visible AW window
---@field tab integer One-based selected tab
---@field tab_count integer
---@field remember boolean
---@field x? integer
---@field y? integer
---@field width? integer
---@field height? integer
---@field save_error? string
---@field last_error? string
---@field panes AW.HudStatus[] Current tab, in declaration order

---@class AW.HudOptions
---@field width? integer Maximum width, 18..52, default 34
---@field height? integer Maximum height, 5..19, default 13
---@field x? integer Set either coordinate to opt out of automatic placement
---@field y? integer Negative values anchor to the far edge
---@field layer? integer Higher layers draw later
---@field resource? string Require ownership of an existing resource
---@field title? string UTF-8 title or @translation_key

---@class AW.HudStatus
---@field owner string
---@field page string
---@field state 'pending'|'active'|'no_space'|'waiting'|'failed'
---@field section 'controls'|'list'|'dropdown'
---@field section_key? string
---@field x? integer
---@field y? integer
---@field width? integer
---@field height? integer
---@field first? integer First visible row, 0 if empty
---@field last? integer
---@field total? integer Layout rows including button groups
---@field last_error? string

---@class AW.InputEvent
---@field delta? integer Scroll up -1 or down 1
---@field page? boolean Page-sized scroll requested
---@field kind AW.InputKind
---@field key string
---@field layer_key string
---@field x? integer UI column, absent for activation without a pointer
---@field y? integer
---@field start_x? integer
---@field start_y? integer
---@field dx? integer Total movement from press
---@field dy? integer
---@field inside boolean
---@field focused boolean
---@field reason? string Reason for cancellation

---@class AW.RegionOptions
---@field scroll? boolean Receive contextual wheel and page events inside the region
---@field tooltip? string One UTF-8 line
---@field tooltipFallback? string Printable ASCII
---@field right? boolean Opt in to right clicks
---@field drag? boolean Press, drag and release or cancel instead of click
---@field keyboard? boolean A click grants SELECT focus, Esc releases it

---@class AW.ButtonOptions: AW.RegionOptions
---@field color? integer
---@field fallback? string Printable ASCII

---@class AW.InputStatus
---@field owner string
---@field layer_key string
---@field key string
---@field x integer
---@field y integer
---@field width integer
---@field height integer
---@field events integer
---@field hovered boolean
---@field focused boolean
---@field captured boolean
---@field state 'active'|'failed'
---@field last_error? string

---@class AW.ResourceImage: AW.ImageOptions
---@field path string Relative PNG
---@field tiles? integer Expected cell count, default 1

---@class AW.ResourceSound: AW.SoundOptions
---@field path string Relative WAV

---@class AW.Resources
---@field images? table<string,string|AW.ResourceImage>
---@field sounds? table<string,string|AW.ResourceSound>
---@field animations? table<string,AW.AnimationOptions> Local image keys only. No on_event or resource.
---@field translations? table<string,table<string,string>>
---@field default_language? string

---@class AW.AnimationPatch
---@field frames? integer[]
---@field duration? integer
---@field fade_in? integer
---@field fade_out? integer
---@field easing? 'linear'|'smooth'|'ease_in'|'ease_out'

---@class AW.ResourcePack
---@field images? table<string,string> Paths relative to this add-on
---@field sounds? table<string,string>
---@field animations? table<string,AW.AnimationPatch>
---@field translations? table<string,table<string,string>>

---@class AW.ResourceBinding
---@field owner string
---@field target string
---@field source string
---@field kind 'images'|'sounds'|'animations'
---@field key string
---@field state 'ready'|'fallback'|'failed'|'removed'
---@field reason? string
---@field fallback? string Reason for using original
---@field attempted? string Override provider even when fallback is active
---@field retained? boolean Old binding preserved after failure

---@class AW.ResourceResult
---@field ready integer Includes successful fallbacks
---@field failed integer
---@field fallbacks integer
---@field entries AW.ResourceBinding[]

---@class AW.ResourcePlan
---@field target string
---@field key string
---@field kind string
---@field source string
---@field reason? string
---@field candidates string[]
---@field choice? string Saved choice, including temporarily absent or disabled providers

---@class AW.ResourceProvider
---@field id string
---@field version string
---@field targets string[]
---@field enabled boolean
---@field priority integer 0 to 999, higher wins

---@class AW.ResourceStatus
---@field providers AW.ResourceProvider[] AW 1.41+ Fortress-local overrides
---@field preference_error? string Unreadable record, defaults active
---@field entries AW.ResourcePlan[]
---@field bindings AW.ResourceBinding[]
---@field issues {code:string, message:string, target:string, key:string}[]
---@field translations {target:string, keys:integer, languages:string[]}[]

---@class AW.SoundPlayOptions
---@field volume? number Multiplier for this play, 0..1

---@class AW.SoundOptions: AW.SoundPlayOptions
---@field bus? 'sfx'|'ui' Follows this fortress audio slider, default sfx
---@field cooldown? integer Minimum gap between successful starts in ms, default 150

---@class AW.SoundStatus
---@field owner string
---@field key string
---@field path string Relative WAV path
---@field state 'idle'|'playing'
---@field bus 'sfx'|'ui'
---@field volume number
---@field client_volume number
---@field gain number Current combined gain
---@field cooldown integer
---@field duration integer Milliseconds
---@field rate integer Sample rate
---@field channels integer
---@field refs integer Bindings sharing PCM
---@field plays integer
---@field rejected integer
---@field last_error? string
---@field reload_error? string

---@class AW.AudioStatus
---@field entries AW.SoundStatus[] Filtered by client if requested
---@field backend string Component availability. The output device opens on first play.
---@field active integer Global active voices
---@field samples integer
---@field bytes integer Shared PCM size
---@field bindings integer
---@field reuses integer
---@field plays integer
---@field rejected integer

---@class AW.AnimationPose
---@field owner string
---@field key string
---@field image string
---@field clock 'ms'|'ticks'
---@field duration integer
---@field elapsed integer Position within one cycle
---@field cycle integer Completed cycles
---@field frame integer One-based index within the sequence
---@field tile? integer One-based tile in the registered image, absent for whole grids
---@field loop boolean
---@field x integer Starting anchor
---@field y integer Starting anchor
---@field dx integer Current displacement in cells
---@field dy integer Current displacement in cells
---@field opacity number 0 to 1 in steps of 1/8

---@class AW.AnimationEvent: AW.AnimationPose
---@field kind 'start'|'frame'|'loop'|'seek'|'finish'
---@field loops integer Cycles crossed since the previous sample

---@class AW.AnimationStatus: AW.AnimationPose
---@field state 'playing'|'paused'|'waiting'|'failed'
---@field layer integer
---@field resource? string
---@field last_error? string
---@field draws integer Committed frames including transparent endpoints
---@field fallbacks integer

---@class AW.AnimationOptions
---@field image string Local registered image key
---@field x? integer Starting column. Negative values anchor at the right.
---@field y? integer Starting row. Negative values anchor at the bottom.
---@field dx? integer Horizontal travel in cells
---@field dy? integer Vertical travel in cells
---@field frames? integer[] Ordered tile indices. Omit to move the whole grid.
---@field duration? integer Length of one cycle in clock units, default 1000
---@field clock? 'ms'|'ticks' Default ms, ticks pause with the game
---@field loop? boolean Repeat until stopped
---@field easing? 'linear'|'smooth'|'ease_in'|'ease_out' Applies to position only
---@field fade_in? integer Start ramp in clock units
---@field fade_out? integer End ramp in clock units
---@field layer? integer Draw order, default 0
---@field resource? string Draw while owning this resource
---@field on_event? fun(e:AW.AnimationEvent) At most once per committed overlay frame

---@class AW.ImageOptions
---@field tile_width? integer Pixel width, requires tile_height. Omit both to load one cell.
---@field tile_height? integer Pixel height. The grid must divide the PNG exactly.
---@field fallback? string 1..32 printable ASCII characters, default "?"

---@class AW.ImageStatus
---@field owner string
---@field key string
---@field path string Relative PNG path
---@field state 'ready'|'fallback'
---@field reason? string Initial load failure
---@field reload_error? string Last failed replacement, original image retained
---@field last_fallback? string Last draw failure, cleared on recovery
---@field columns integer
---@field rows integer
---@field refs integer Shared bindings
---@field fade_ready boolean Shared alpha variants are available
---@field draws integer
---@field fallbacks integer

---@class AW.AssetCache
---@field lifetime 'dynamic'|'process' AW 1.38+ Host texture disposal policy
---@field retired integer Sheets with no users after the grace period
---@field retained_sheets integer Idle sheets kept until reuse or process exit
---@field retained_tiles integer Idle tiles counting against the global cap
---@field retained_pixels integer Idle pixels counting against the global cap
---@field sheets integer Includes sheets awaiting release
---@field tiles integer
---@field pixels integer
---@field retiring integer
---@field uploads integer
---@field reuses integer
---@field released integer
---@field release_errors integer

---@class AW.AssetStatus
---@field entries AW.ImageStatus[]
---@field cache AW.AssetCache Global even when entries are filtered

---@class AW.RenderFrame
---@field image fun(self:AW.RenderFrame,x:integer,y:integer,key:string,index?:integer) AW 1.37+ Whole grid or one row-major cell (1-based)
---@field imageButton fun(self:AW.RenderFrame,key:string,x:integer,y:integer,image:string,fn:fun(e:AW.InputEvent),opts?:AW.RegionOptions,index?:integer) AW 1.37+ Hit area follows actual image or text
---@field button fun(self:AW.RenderFrame,key:string,x:integer,y:integer,text:string,fn:fun(e:AW.InputEvent),opts?:AW.ButtonOptions) AW 1.34+ Clickable text
---@field region fun(self:AW.RenderFrame,key:string,x:integer,y:integer,w:integer,h:integer,fn:fun(e:AW.InputEvent),opts?:AW.RegionOptions) AW 1.34+ Explicit UI hit area
---@field width integer Interface width
---@field height integer Interface height
---@field graphics boolean
---@field text fun(self:AW.RenderFrame,x:integer,y:integer,s:string,color?:integer,fallback?:string) One UTF-8 line with optional printable ASCII fallback
---@field icon fun(self:AW.RenderFrame,x:integer,y:integer,key:AW.Icon,color?:integer)
---@field mark fun(self:AW.RenderFrame,pos:AW.Position,char?:string,color?:integer):boolean
---@field mapToScreen fun(self:AW.RenderFrame,pos:AW.Position):AW.ScreenTile?
---@field screenToMap fun(self:AW.RenderFrame,x:integer,y:integer):AW.Position?

---@class AW.RenderOptions
---@field layer? integer Lower layers draw first. Ties use owner/key.
---@field resource? string Draw only while owning this claim.

---@class AW.RenderStatus
---@field owner string
---@field key string
---@field layer integer
---@field state 'active'|'waiting'|'failed'
---@field resource? string
---@field frames integer
---@field fallbacks integer
---@field last_error? string

---@alias AW.SharedValue AW.Scalar|table Plain data only, up to 32 table levels and 4096 expanded values.
---@alias AW.SharedKind 'data'|'config'

---@class AW.SharedKey
---@field provider string
---@field key string
---@field kind AW.SharedKind
---@field version string Interface version, independent of the provider's mod version.

---@class AW.SharedEvent
---@field provider string
---@field key string
---@field available boolean Check this flag even when the shared value is false.
---@field value? AW.SharedValue A detached copy when available.
---@field kind? AW.SharedKind
---@field version? string
---@field reason? string Present when unavailable.

---@class AW.Client
---@field id string Registered mod ID
local Client = {}

---AW 1.40+ Bind local media or a required provider under "provider.key".
---@param provider? string
---@return AW.ResourceResult? report
---@return string? reason
function Client:useResources(provider) end

---AW 1.40+ Release this client's bindings from one manifest.
---@param provider? string
---@return boolean removed
function Client:releaseResources(provider) end

---AW 1.39+ Register a relative 16-bit PCM WAV up to 5 s and 1 MiB.
---@param key string
---@param path string
---@param opts? AW.SoundOptions
---@return boolean registered
---@return string? reason
function Client:registerSound(key, path, opts) end

---AW 1.39+ Try to play one short cue. Check the reason on unsupported hosts.
---@param key string
---@param opts? AW.SoundPlayOptions
---@return boolean started
---@return string? reason
function Client:playSound(key, opts) end

---AW 1.39+ Stop only the caller's current cue, retaining its binding.
---@param key string
---@return boolean stopped
function Client:stopSound(key) end

---AW 1.39+ Set the client's volume multiplier for current and future playback.
---@param volume number 0..1
---@return number volume
function Client:setSoundVolume(volume) end

---AW 1.39+ Stop and unregister a cue.
---@param key string
---@return boolean removed
function Client:removeSound(key) end

---AW 1.38+ Start or replace an animation outside render callbacks.
---@param key string
---@param opts? AW.AnimationOptions Omit to use a bound animation preset on AW 1.40+
---@return boolean playing
---@return string? reason
function Client:playAnimation(key, opts) end

---AW 1.38+ Freeze the timeline, keeping its current pose visible.
---@param key string
---@return boolean changed
function Client:pauseAnimation(key) end

---AW 1.38+ Resume without including time spent explicitly paused.
---@param key string
---@return boolean changed
function Client:resumeAnimation(key) end

---AW 1.38+ Move to a position within one cycle, preserving pause state.
---@param key string
---@param elapsed integer
---@return boolean changed
function Client:seekAnimation(key, elapsed) end

---AW 1.38+ Remove the layer without a finish event. The image remains registered.
---@param key string
---@return boolean removed
function Client:stopAnimation(key) end

---AW 1.37+ Register a PNG relative to the declaring script, outside render callbacks.
---@param key string
---@param path string
---@param opts? AW.ImageOptions
---@return boolean ready
---@return string? reason
function Client:registerImage(key, path, opts) end

---AW 1.37+ Drop one binding. Shared sheets survive until the last binding is gone.
---@param key string
---@return boolean removed
function Client:removeImage(key) end

---AW 1.36+ Open or replace a non-modal fortress window using existing controls.
---@param key string
---@param opts? AW.WindowOptions
---@return boolean registered
function Client:openWindow(key, opts) end

---AW 1.36+ Close an owned non-modal window. closeWindows() handles message dialogs only.
---@param key string
---@return boolean closed
function Client:closeWindow(key) end

---AW 1.36+ Raise a window within the shared fortress overlay.
---@param key string
---@return boolean raised
function Client:focusWindow(key) end

---AW 1.36+ Select a tab without discarding other tabs' scroll positions.
---@param key string
---@param tab integer One-based index
---@return boolean selected
function Client:selectWindowTab(key, tab) end

---AW 1.36+ Forget saved geometry for this open window and restore declared bounds.
---@param key string
---@return boolean reset
function Client:resetWindow(key) end

---AW 1.35+ Display an existing controls page on the default fortress screen.
---@param page? string Defaults to General
---@param opts? AW.HudOptions
---@return boolean registered
function Client:showHud(page, opts) end

---AW 1.35+ Hide a page without removing controls or saved values.
---@param page? string Defaults to General
---@return boolean removed
function Client:hideHud(page) end

---AW 1.34+ Send activate to a published region of this client, e.g. from a hotkey.
---@param layer string Render registration key
---@param key string Region key
---@return boolean delivered
function Client:activateInput(layer, key) end

---AW 1.34+ Release this client's keyboard focus.
---@return boolean released
function Client:blurInput() end

---AW 1.33+ Register or replace a layer. Frame methods expire on return.
---UI coordinates start at (0,0). -1 anchors the far edge.
---@param key string
---@param fn fun(frame:AW.RenderFrame)
---@param opts? AW.RenderOptions
---@return boolean
function Client:onRender(key, fn, opts) end

---@param key string
---@return boolean removed
function Client:offRender(key) end

---AW 1.33+ Fresh snapshot. The map grid can differ from the UI grid.
---@return AW.Viewport?
function Client:viewport() end

---@param pos AW.Position
---@return AW.ScreenTile? tile Nil outside this viewport or z-level.
function Client:mapToScreen(pos) end

---@param x integer
---@param y integer
---@return AW.Position? pos
function Client:screenToMap(x, y) end

---AW 1.33+ Dismiss this client's active message windows.
---@return integer closed
function Client:closeWindows() end

---@param message any
---Print a message. AW 1.20+ also records it at info level.
function Client:log(message) end

---@param level AW.LogLevel
---@param message any
---AW 1.20+ Record a diagnostic without throwing an error.
function Client:logAt(level, message) end

---AW 1.20+ Publish a watch value for the current session.
---@param key string
---@param value AW.Scalar
---@return boolean accepted
---@return string? reason
function Client:watch(key, value) end

---@param key string
---@return boolean
function Client:unwatch(key) end

---AW 1.18+ Translate a key with optional named values.
---@param key string
---@param vars? table
---@param tag? string
---@param provider? string AW 1.40+ Translate using a directly required provider
---@return string
function Client:t(key, vars, tag, provider) end

---AW 1.16+ Send a one-line notification, up to 240 bytes.
---@param text string
---@param options? AW.Notice
---@return integer? id
---@return string state
function Client:notify(text, options) end

---@param filter? AW.NoticeFilter
---@return table
function Client:notifications(filter) end

---@param id integer
---@return boolean
function Client:readNotification(id) end

---@return integer
function Client:clearNotifications() end

---Read this mod's site record. The default is not saved.
---@param key string
---@param default? any
---@return any
function Client:get(key, default) end

---@param key string
---@param value any
---Store plain JSON-compatible data for this fortress.
function Client:set(key, value) end

---@param key string
---@return boolean?
function Client:delete(key) end

---@param key string
---@return any
function Client:previewData(key) end

---@param key string
---@param apply? boolean
---@return any
function Client:recoverData(key, apply) end

---@return table
function Client:previewConfig() end

---@param apply? boolean
---@return table
function Client:recoverConfig(apply) end

---@param key? string
---@return any
function Client:config(key) end

---@param patch table
---@return table
function Client:configure(patch) end

---@param key? string
---@return table
function Client:resetConfig(key) end

---@param values table
---@return boolean imported
---@return table values
function Client:importConfig(values) end

---@param key string
---@param label string
---@param reader function
---@param writer function
function Client:feature(key, label, reader, writer) end

---@param key string
---@param field AW.Setting
---@param reader function
---@param writer function
function Client:option(key, field, reader, writer) end

---@param key string
---@return AW.Scalar
function Client:optionValue(key) end

---@param key string
---@param value AW.Scalar
---@return AW.Scalar
function Client:setOption(key, value) end

---@param key string
---@return AW.Scalar
function Client:resetOption(key) end

---@param key string
---@return boolean
function Client:removeOption(key) end

---@param key string
---@return boolean
function Client:enabled(key) end

---@param key string
---@param enabled boolean
---@return boolean
function Client:setEnabled(key, enabled) end

---@param key string
---@return boolean
function Client:removeFeature(key) end

---@param key string
---@param spec table
function Client:tab(key, spec) end

---@param key string
---@return boolean
function Client:removeTab(key) end

---@param key string
---@param label string
---@param action fun(mod:AW.Client)
---@param help? string
---@param page? string
---Pass page on AW 1.19+ to show a panel-only action.
function Client:button(key, label, action, help, page) end

---@param key string
---@return boolean
function Client:removeButton(key) end

---@param key? string
---@return table
function Client:showTab(key) end

---@param key? string
---@return table
function Client:openSettings(key) end

---@param title string
---@param text string
---@return table?
function Client:window(title, text) end

---AW 1.19+ Create a slider. Returns the current fortress value.
---@param key string
---@param label string
---@param min number
---@param max number
---@param opts? AW.Slider|number AW 1.50+ accepts a numeric default in place of the options table.
---@return number value
function Client:slider(key, label, min, max, opts) end

---AW 1.19+ Create a toggle, off by default.
---@param key string
---@param label string
---@param opts? AW.Toggle|boolean AW 1.50+ accepts a boolean default in place of the options table.
---@return boolean
function Client:toggle(key, label, opts) end

---AW 1.19+ Use unique choices of one type.
---@param key string
---@param label string
---@param choices AW.Scalar[]
---@param opts? AW.Dropdown
---@return AW.Scalar
function Client:dropdown(key, label, choices, opts) end

---@param key string
---@param label string
---@param value number
---@param total number
---@param opts? AW.PanelOptions
---AW 1.19+ Update a snapshot. Value must be between zero and total.
function Client:progress(key, label, value, total, opts) end

---@param key string
---@param label string
---@param text string
---@param level? 'info'|'ok'|'warning'|'error'
---@param opts? AW.PanelOptions
function Client:status(key, label, text, level, opts) end

---@param key string
---@param label string
---@param rows AW.Row[]
---@param action? fun(mod:AW.Client,id:integer|string)
---@param opts? AW.PanelOptions
function Client:list(key, label, rows, action, opts) end

---@param key string
---@return AW.Scalar
function Client:controlValue(key) end

---@param key string
---@param value AW.Scalar
---@return AW.Scalar value
---@return boolean callback_ok
function Client:setControl(key, value) end

---@param key string
---@return AW.Scalar value
---@return boolean callback_ok
function Client:resetControl(key) end

---@param key string
---@return boolean
function Client:removeControl(key) end

---AW 1.19+ Returns nil and busy if another mod owns the active view.
---@param page? string
---@return table? window
---@return string? reason
function Client:showPanel(page) end

---@param key string
---@param combo string
---@param fn function
---@param opts? table
---@return table
function Client:hotkey(key, combo, fn, opts) end

---@param key string
---@return boolean
function Client:removeHotkey(key) end

---@return table
function Client:hotkeys() end

---AW 1.32+ Capture a live object for later use within this client and map.
---@param kind AW.ObjectKind
---@param id integer
---@return AW.ObjectRef? ref
---@return AW.RefFailure? reason
function Client:objectRef(kind, id) end

---AW 1.32+ Recheck identity and read a detached snapshot. Job lookup scans live jobs.
---@param ref AW.ObjectRef
---@return AW.UnitInfo|AW.ItemInfo|AW.BuildingInfo|AW.JobInfo|nil snapshot
---@return AW.RefFailure? reason
function Client:resolveRef(ref) end

---@param id integer
---@return any
function Client:unit(id) end

---@return any
function Client:selected() end

---Returns live DF objects. Keep only IDs between callbacks.
---@return any[]
function Client:citizens() end

---AW 1.51+ Check capabilities on a registered client in the current fortress.
---@return AW.MilitaryCapabilities? capabilities
---@return AW.MilitaryFailure? code
---@return string? explanation
function Client:militaryCapabilities() end

---AW 1.51+ Read a detached local snapshot on demand. An empty roster is a success.
---@return AW.SquadRoster? roster
---@return AW.MilitaryFailure? code
---@return string? explanation
function Client:squadRoster() end

---AW 1.51+ Recheck the selected squad without reserving resources or issuing orders.
---@param squad_id integer From the selected squad
---@param revision string Unchanged revision from the same snapshot
---@return AW.ExpeditionPlan? plan A plan with ok=false contains the reasons for refusal
---@return AW.MilitaryFailure? code
---@return string? explanation
function Client:planExpedition(squad_id, revision) end

---AW 1.54+ Requires batch_planning. No reservations, orders or implicit renewal.
---@param selections AW.ExpeditionSelection[] One to eight rows in a dense array
---@return AW.ExpeditionBatch? batch
---@return AW.MilitaryFailure? code
---@return string? explanation
function Client:planExpeditions(selections) end

---AW 1.52+ Check cap.observe first. Reads local state without issuing orders.
---@param squad_id integer From the selected squad
---@param baseline? string Pass the token returned for this squad or omit to establish or reuse it
---@return AW.ExpeditionObservation? observation
---@return AW.MilitaryFailure? code
---@return string? explanation
function Client:observeExpedition(squad_id, baseline) end

---@param target AW.Target
---@return table?
function Client:unitState(target) end

---@param which? string
---@return table[]
function Client:unitsWithState(which) end

---@param first AW.Target
---@param second AW.Target
---@return number?
function Client:distance(first, second) end

---@param target AW.Target
---@param radius integer
---@param opts? table
---@return table[]
function Client:nearbyUnits(target, radius, opts) end

---@param target AW.Target
---@param radius integer
---@param opts? table
---@return table[]
function Client:nearbyBuildings(target, radius, opts) end

---@param target AW.Target
---@return table[]
function Client:zonesAt(target) end

---@param target AW.Target
---@return table[]
function Client:roomsAt(target) end

---@param first AW.Target
---@param second AW.Target
---@param radius? integer
---@return table?
function Client:sharedRoom(first, second, radius) end

---@param first AW.Target
---@param second AW.Target
---@return table?
function Client:relationship(first, second) end

---@param first AW.Target
---@param second AW.Target
---@param kind string
---@return boolean
function Client:hasRelationship(first, second, kind) end

---@param target AW.Target
---@param kind? string
---@return table[]
function Client:relationships(target, kind) end

---@param target AW.Target
---@param window? integer
---@return table[]
function Client:recentContacts(target, window) end

---@param target AW.Target
---@param kind string
---@param options? table
---@return table? record
---@return boolean? added
function Client:remember(target, kind, options) end

---@param target AW.Target
---@param options? table
---@return table[]
function Client:memories(target, options) end

---@param target AW.Target
---@param kind string
---@param options? table
---@return table?
function Client:lastMemory(target, kind, options) end

---@param target AW.Target
---@param kind string
---@return integer
function Client:forgetMemories(target, kind) end

---@param target AW.Target
---@return number? stress
---@return integer? category
function Client:stress(target) end

---@param target AW.Target
---@return table?
function Client:profession(target) end

---@param target AW.Target
---@return table[]?
function Client:skills(target) end

---@param target AW.Target
---@param key integer|string
---@return table?
function Client:skill(target, key) end

---@param target AW.Target
---@return table?
function Client:bestSkill(target) end

---@param first AW.Target
---@param second AW.Target
---@param key integer|string
---@return number? gap
---@return table? a
---@return table? b
function Client:skillGap(first, second, key) end

---@param job integer|string
---@return string?
function Client:jobSkill(job) end

---@param key integer|string
---@param limit? integer
---@return table[]
function Client:workersFor(key, limit) end

---@param target AW.Target
---@param keys? string[]
---@return table?
function Client:personality(target, keys) end

---@param target AW.Target
---@param token string
---@return number? value
---@return number? base
---@return number? modifier
function Client:trait(target, token) end

---@param target AW.Target
---@param kind? string
---@return table[]?
function Client:preferences(target, kind) end

---@param target AW.Target
---@return table[]?
function Client:interests(target) end

---@param target AW.Target
---@param kind string
---@param token string
---@return boolean?
function Client:likes(target, kind, token) end

---@param target AW.Target
---@param kind string
---@param token string
---@return boolean?
function Client:dislikes(target, kind, token) end

---@param target AW.Target
---@return table?
function Client:needs(target) end

---@param target AW.Target
---@param key AW.Need
---@return number?
function Client:need(target, key) end

---@param target AW.Target
---@return table?
function Client:latestEmotion(target) end

---@param target AW.Target
---@return boolean
function Client:isMoving(target) end

---@param target AW.Target
---@return boolean
function Client:isWorking(target) end

---@param target AW.Target
---@return boolean
function Client:isTalking(target) end

---@param target AW.Target
---@return boolean
function Client:isSocializing(target) end

---@param target AW.Target
---@return boolean
function Client:isEating(target) end

---@param target AW.Target
---@return boolean
function Client:isDrinking(target) end

---@param target AW.Target
---@return boolean
function Client:isSleeping(target) end

---@param target AW.Target
---@return boolean
function Client:isResting(target) end

---@param target AW.Target
---@param attr string
---@return table?
function Client:stat(target, attr) end

---@param target AW.Target
---@param attr string
---@param key string
---@param opts AW.Effect
---@return table?
function Client:preview(target, attr, key, opts) end

---@param target AW.Target
---@param attr string
---@param key string
---@param opts AW.Effect
---@return table?
function Client:buff(target, attr, key, opts) end

---@param targets AW.Target[]
---@param attr string
---@param key string
---@param opts AW.Effect
---@return integer
function Client:buffMany(targets, attr, key, opts) end

---@param target AW.Target
---@param attr string
---@param key string
---@return boolean
function Client:unbuff(target, attr, key) end

---@return integer removed
---@return integer pending
function Client:clearBuffs() end

---@param target AW.Target
---@return any
function Client:item(target) end

---@return any
function Client:selectedItem() end

---@param target any
---@return table?
function Client:material(target) end

---@param target AW.Target
---@return AW.ItemInfo?
function Client:itemInfo(target) end

---AW 1.43+ Read eligibility and normalize a local item. No reservation.
---@param item_id integer
---@param export? boolean Also check export restrictions when true.
---@return AW.DeliveryInspection? inspection
---@return string? code
---@return string? explanation
function Client:inspectDelivery(item_id, export) end

---AW 1.43+ Count physical items and report why each excluded item is unavailable.
---@param export? boolean
---@return AW.DeliveryStock? stock
---@return string? code
---@return string? explanation
function Client:deliveryStock(export) end

---AW 1.43+ Check a portable manifest and local tile without approving a deposit.
---@param manifest AW.DeliveryManifest
---@param pos AW.Position
---@return AW.ReceiptPreview? preview
---@return string? code
---@return string? explanation
function Client:checkReceipt(manifest, pos) end

---AW 1.43+ Soft reservation. Reuse an operation only for the same item and target.
---@param operation string
---@param item_id integer
---@param target string Receiver's fortress identity
---@param export? boolean
---@return AW.DeliveryResult? result
---@return string? code
---@return string? explanation
function Client:reserveItem(operation, item_id, target, export) end

---AW 1.43+ Release an uncommitted reservation. Never refunds a debit.
---@param operation string
---@return AW.DeliveryResult? result
---@return string? code
---@return string? explanation
function Client:cancelDelivery(operation) end

---AW 1.43+ Recheck and debit a reserved item. Save and reload before verification.
---@param operation string
---@return AW.DeliveryResult? result
---@return string? code
---@return string? explanation
function Client:dispatchItem(operation) end

---AW 1.43+ Inspect a local operation without attempting a debit or deposit.
---@param operation string
---@return AW.DeliveryResult? result
---@return string? code
---@return string? explanation
function Client:deliveryStatus(operation) end

---AW 1.43+ Compare the reloaded save against the independent local record.
---@param operation string
---@return AW.DeliveryResult? result
---@return string? code
---@return string? explanation
function Client:verifyDelivery(operation) end

---AW 1.43+ Approve a verified ticket and local destination for this session.
---@param ticket AW.DeliveryTicket
---@param pos AW.Position
---@return AW.DeliveryApproval? approval
---@return string? code
---@return string? explanation
function Client:approveDelivery(ticket, pos) end

---AW 1.43+ Commit a locally approved deposit. Save and reload before verification.
---@param approval AW.DeliveryApproval
---@return AW.DeliveryResult? result
---@return string? code
---@return string? explanation
function Client:receiveDelivery(approval) end

---AW 1.47+ Read local declarations, material availability and live permissions. Check both peers separately.
---@return AW.CargoCapabilities? capabilities
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail
function Client:cargoCapabilities() end

---AW 1.47+ Full filtered counts and one local page, recomputed on each request.
---@param filter? AW.CargoFilter
---@param cursor? integer Pass the previous next_cursor for the same filter
---@return AW.CargoStock? stock
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail
function Client:cargoStock(filter, cursor) end

---AW 1.47+ Build a canonical demand or supply manifest without taking reservations.
---@param lines AW.CargoRequestLine[] One to five rows and a maximum of eight objects
---@return AW.CargoPlan? plan
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail
function Client:planCargo(lines) end

---AW 1.47+ Check all local materials and receiving tiles. No approval or claim.
---@param body string Canonical manifest body
---@param positions AW.Position[] One distinct local destination per object, in manifest order
---@return AW.CargoCheck? check
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail
function Client:checkCargo(body, positions) end

---AW 1.47+ Verify the target-bound offer and return a ready request to the authenticated service.
---@param offer string Signed AWX2 offer
---@param body string Canonical manifest body
---@param positions AW.Position[]
---@return string? ready
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail
function Client:preflightCargo(offer, body, positions) end

---AW 1.47+ Verify an accepted AWX2 order and reserve its whole selection without deducting stock.
---@param order string Signed AWX2 order
---@param body string Canonical manifest body
---@param selection integer[] Local IDs in manifest order
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail
function Client:bindRemoteCargo(order, body, selection) end

---AW 1.47+ Validate a signed AWX2 message, body, route and optional local receiving tiles.
---@param wire string
---@param body string Canonical manifest body
---@param positions? AW.Position[]
---@return AW.CargoRemoteCheck? check
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail
function Client:checkRemoteCargo(wire, body, positions) end

---AW 1.47+ Record a verified grant, confirmation, status or freeze. No automatic physical operations.
---@param wire string
---@param body string Canonical manifest body
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail
function Client:importRemoteCargo(wire, body) end

---AW 1.45+ Check player opt-in, adapter, trust and host capability separately.
---@return AW.RelayStatus
function Client:relayStatus() end

---AW 1.45+ Bind an authenticated order to one export-eligible local iron bar.
---@param order string Signed AWX1 order
---@param item_id integer
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
function Client:bindRemote(order, item_id) end

---AW 1.45+ Cancel a reservation only before deduction.
---@param id string Global delivery ID
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail AWX2 failures only
function Client:cancelRemote(id) end

---AW 1.45+ Deduct after local confirmation. Never automatically retry.
---@param id string
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail AWX2 failures only
function Client:dispatchRemote(id) end

---AW 1.45+ Verify the observed debit or deposit after saving and reloading.
---@param id string
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail AWX2 failures only
function Client:verifyRemote(id) end

---AW 1.45+ Obtain an AWX1 or AWX2 (1.47+) request for an authenticated endpoint connection.
---@param id string
---@param kind AW.RemoteRequest
---@return string? wire
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail AWX2 failures only
function Client:remoteRequest(id, kind) end

---AW 1.45+ Validate a signed envelope and optional destination without moving items.
---@param wire string
---@param pos? AW.Position
---@return AW.RemoteCheck? check
---@return string? code
---@return string? explanation
function Client:checkRemote(wire, pos) end

---AW 1.45+ Import a signed message. A grant alone cannot create an item.
---@param wire string
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
function Client:importRemote(wire) end

---AW 1.45+ Obtain local approval after the player confirms a tile or entire batch. Never persist the handle.
---@param id string
---@param pos AW.Position|AW.Position[] One AWX1 tile, or an AWX2 tile array in manifest order
---@return AW.RemoteApproval? approval
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail AWX2 failures only
function Client:approveRemote(id, pos) end

---AW 1.45+ Commit with a current local approval and a fresh one-time server permit.
---@param approval AW.RemoteApproval
---@param permit string Signed response to the current claim
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail AWX2 failures only
function Client:receiveRemote(approval, permit) end

---AW 1.45+ Inspect one delivery or omit the ID for this mod and fortress.
---@overload fun(self: AW.Client): AW.RemoteStatus[]?, string?, string?
---@param id string
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
---@return AW.CargoError? detail AWX2 failures only
function Client:remoteStatus(id) end

---AW 1.45+ Stop further changes and retain a pending freeze notification.
---@param id string
---@return AW.RemoteStatus? result
---@return string? code
---@return string? explanation
function Client:freezeRemote(id) end

---AW 1.45+ Queue an opaque message. ACK only means transport acceptance.
---@param to string Recipient endpoint
---@param body string 1 to 4096 bytes
---@param opts? AW.MessageOptions
---@return AW.MessageStatus? result
---@return string? code
---@return string? explanation
function Client:sendMessage(to, body, opts) end

---AW 1.45+ Read this channel's local transport state.
---@param id string Transport message ID
---@return AW.MessageStatus? result
---@return string? code
---@return string? explanation
function Client:messageStatus(id) end

---AW 1.45+ Withdraw an unsent, queued message.
---@param id string Transport message ID
---@return AW.MessageStatus? result
---@return string? code
---@return string? explanation
function Client:cancelMessage(id) end

---AW 1.45+ Subscribe to ordinary messages and transport status for this session.
---@param key string
---@param fn fun(event: AW.MessageEvent)
---@return boolean? registered
---@return string? code
---@return string? explanation
function Client:onMessage(key, fn) end

---AW 1.45+ Remove this client's listener.
---@param key string
---@return boolean? removed
---@return string? code
---@return string? explanation
function Client:offMessage(key) end

---AW 1.45+ Process at most one outbound and one inbound envelope locally.
---@return AW.MessagePump? result
---@return string? code
---@return string? explanation
function Client:messagePump() end

---@param filter? AW.ItemSearch
---@return any[]
function Client:items(filter) end

---@param filter? AW.ItemFilter
---@return integer units
---@return integer stacks
function Client:countItems(filter) end

---@param id AW.Target
---@return any
function Client:building(id) end

---@return any
function Client:selectedBuilding() end

---@param pos AW.Position
---@return any
function Client:buildingAt(pos) end

---@param target AW.Target
---@return AW.BuildingInfo?
function Client:buildingInfo(target) end

---AW 1.24+ Check the actual footprint, including holes and Z level.
---@param target AW.Target
---@param pos AW.Position
---@return boolean
function Client:buildingContains(target, pos) end

---@param target AW.Target
---@param limit? integer
---@return AW.Position[]? tiles
---@return boolean? truncated
function Client:buildingTiles(target, limit) end

---@param target AW.Target
---@return integer[]? ids Contained items and job inputs, deduplicated
function Client:buildingItemIds(target) end

---@param target AW.Target
---@return integer[]? ids Assigned workers
function Client:buildingWorkerIds(target) end

---@param target AW.Target
---@param max_age? integer Cache age in ticks, default 0
---@return AW.BuildingState?
function Client:buildingState(target, max_age) end

---@param filter? AW.BuildingFilter
---@return any[]
function Client:buildings(filter) end

---@param job any
---@return any
function Client:jobBuilding(job) end

---AW 1.2+ Share item counts across mods. Cache age is in ticks.
---@param filter? AW.ItemFilter
---@param max_age? integer
---@return integer units
---@return integer stacks
function Client:cachedCountItems(filter, max_age) end

---@param filter? AW.BuildingFilter
---@param max_age? integer
---@return integer[]
function Client:cachedBuildingIds(filter, max_age) end

---@param max_age? integer
---@return integer[]
function Client:cachedCitizenIds(max_age) end

---@param key string
---@param step fun(step:integer,frame:integer):boolean?
function Client:task(key, step) end

---@param key string
---@return boolean
function Client:cancelTask(key) end

---@param key string
---@param filter AW.ItemFilter|nil
---@param done fun(units:integer?,stacks:integer?,err:string?,rolling:boolean?)
function Client:countItemsAsync(key, filter, done) end

---AW 1.42+ Publish a fortress-local snapshot. Replaces any config binding at this key.
---@param key string
---@param value AW.SharedValue
---@param version? string Interface version X.Y.Z, defaults to 1.0.0.
---@return boolean ok
---@return boolean changed
function Client:shareData(key, value, version) end

---AW 1.42+ Publish a declared AW config key and track future changes.
---@param key string
---@param version? string Interface version X.Y.Z, defaults to 1.0.0.
---@return boolean ok
---@return boolean changed
function Client:shareConfig(key, version) end

---AW 1.42+ Withdraw this client's publication without changing the config value.
---@param key string
---@return boolean removed
function Client:unshare(key) end

---AW 1.42+ Read a snapshot from this mod or a compatible direct dependency.
---@param provider string
---@param key string
---@param range? string Interface version range.
---@return boolean available
---@return AW.SharedValue valueOrReason A detached value on success or a reason string on failure.
---@return string? version Interface version on success.
function Client:readShared(provider, key, range) end

---AW 1.42+ List visible publications sorted by provider and key.
---@param provider? string Omit to list all accessible providers.
---@param range? string Interface version range.
---@return AW.SharedKey[]
function Client:sharedKeys(provider, range) end

---AW 1.42+ Receive initial state and changes. A declared optional provider can appear later.
---@param provider string
---@param key string
---@param listenerKey string
---@param fn fun(event: AW.SharedEvent)
---@param range? string Interface version range.
---@return boolean registered
function Client:onShared(provider, key, listenerKey, fn, range) end

---AW 1.42+ Remove this client's listener for one publication.
---@param provider string
---@param key string
---@param listenerKey string
---@return boolean removed
function Client:offShared(provider, key, listenerKey) end

---@param source string
---@param topic string
---@param key string
---@param fn fun(data:any,sender:string)
function Client:listen(source, topic, key, fn) end

---@param source string
---@param topic string
---@param key string
---@return boolean
function Client:unlisten(source, topic, key) end

---@param topic string
---@param payload? any
---@return integer delivered
---@return integer failed
---@return string? reason
function Client:emit(topic, payload) end

---@param service string
---@param fn fun(request:any,caller:string):any
function Client:provide(service, fn) end

---@param service string
---@return boolean
function Client:withdraw(service) end

---@param provider string
---@param service string
---@param request? any
---@return boolean ok
---@return any reply
function Client:call(provider, service, request) end

---@param topic string
---@param payload any
---@param opts? AW.Post
---@return string? state
---@return string? reason
function Client:post(topic, payload, opts) end

---@param topic string
---@param key string
---@return boolean
function Client:cancelPost(topic, key) end

---@param topic string
---@param outcome string
---@param data table
function Client:recordEvent(topic, outcome, data) end

---@param rows table[]
---@param turn integer
---@param window integer
---@return integer? index
---@return string? reason
function Client:pickEvent(rows, turn, window) end

---@param resource string
---@param priority? integer
---@param onLost? function|AW.Handoff
---@return boolean held
---@return string? owner
---@return string? failure
function Client:claim(resource, priority, onLost) end

---@param resource string
---@return boolean
function Client:release(resource) end

---@param resource string
---@return boolean
function Client:owns(resource) end

---@param resource string
---@return string?
function Client:holder(resource) end

---AW 1.2+ Acquire the entire resource set together or wait.
---@param resources string[]
---@param priority? integer
---@param onLost? function|AW.Handoff
---@return boolean held
---@return string? owner
---@return string? failure
---@return string? blocked
function Client:claimMany(resources, priority, onLost) end

---@param resources string[]
---@return boolean
function Client:releaseMany(resources) end

---@param resources string[]
---@return boolean
function Client:ownsMany(resources) end

---@param kind string
---@param input AW.Target[]
---@param opts? AW.Interaction
---@return integer? id
---@return string? reason
---@return integer? unit
---@return string? owner
function Client:interact(kind, input, opts) end

---@param id integer
---@return boolean
---@return string? reason
function Client:finishInteraction(id) end

---@param id integer
---@return boolean
---@return string? reason
function Client:cancelInteraction(id) end

---@param target AW.Target
---@return table?
function Client:interactionFor(target) end

---@param target AW.Target
---@return boolean active
---@return string? owner
---@return integer? id
function Client:isInteracting(target) end

---AW 1.22+ Read a detached fortress snapshot.
---@return AW.World
function Client:world() end

---@return AW.Clock
function Client:clock() end

---@return AW.Weather
function Client:weather() end

---AW 1.22+ Repeat at the specified fortress calendar boundary.
---@param key string
---@param spec AW.CalendarRule
---@param fn fun(event:AW.TimeEvent)
function Client:onDate(key, spec, fn) end

---@param key string
---@return boolean
function Client:offDate(key) end

---AW 1.23+ Subscribe to detached item snapshots. Cancel using off(event, key).
---@overload fun(self: AW.Client, event: AW.ItemChange|'item.created', key: string, fn: fun(e: AW.ItemEvent))
---@param event AW.ItemChange|'item.created'
---@param key string
---@param filter AW.ItemEventFilter|nil
---@param fn fun(e: AW.ItemEvent)
function Client:onItem(event, key, filter, fn) end

---AW 1.24+ Filter building lifecycle or workshop activity. Cancel with off(event, key).
---@overload fun(self: AW.Client, event: AW.BuildingChange, key: string, fn: fun(e: AW.BuildingEvent))
---@param event AW.BuildingChange
---@param key string
---@param filter AW.BuildingEventFilter|nil
---@param fn fun(e: AW.BuildingEvent)
function Client:onBuilding(event, key, filter, fn) end

---AW 1.27+ Read planted crops and farm plans without starting an observer.
---@return AW.Farm[]
function Client:farms() end

---@param target integer|table|userdata
---@return AW.Farm?
function Client:farm(target) end

---@param filter? AW.CropFilter
---@return AW.Crop[]
function Client:crops(filter) end

---@overload fun(self: AW.Client, event: AW.FarmChange, key: string, fn: fun(e: AW.FarmEvent))
---@param event AW.FarmChange
---@param key string
---@param filter AW.CropFilter|nil Only plot_id applies to farm.changed
---@param fn fun(e: AW.FarmEvent)
function Client:onFarm(event, key, filter, fn) end

---@param species string Plant raw ID
---@return AW.PlantSpecies?
function Client:plantSpecies(species) end

---@param pos AW.Position
---@param species string Plant raw ID
---@return AW.PlantingInfo?
function Client:plantingInfo(pos, species) end

---@param pos AW.Position
---@return AW.Plant? plant Wild plant rooted here
function Client:plantAt(pos) end

---@param area AW.Area|AW.Position Up to 256 tiles
---@param filter? AW.PlantFilter
---@return AW.Plant[]
function Client:plants(area, filter) end

---@param key string
---@param area AW.Area|AW.Position Up to 65536 tiles
---@param fn fun(e: AW.PlantEvent)
---@param opts? AW.PlantOptions
function Client:watchPlants(key, area, fn, opts) end

---@param key string
---@return boolean
function Client:unwatchPlants(key) end

---@param key string
---@return AW.PlantStatus?
function Client:plantStatus(key) end

---AW 1.28+ Check a declared capability at the time of use.
---@param key string
---@return boolean ok, string? reason
function Client:canUse(key) end

---AW 1.28+ Invoke one branch. Errors in the chosen callback propagate.
---@param key string
---@param primary fun(client: AW.Client): any
---@param fallback? fun(client: AW.Client, reason: string): any
---@return any, ...
function Client:withFeature(key,primary,fallback) end

---AW 1.26+ Return the map cursor or viewport center.
---@return AW.Position
function Client:mapFocus() end

---@param pos AW.Position
---@return AW.Tile? tile Absent for unallocated blocks
function Client:tile(pos) end

---@param pos AW.Position
---@param radius integer
---@param z_range? integer Defaults to the same floor
---@return AW.Area bounds Inclusive, clipped to map edges
function Client:areaAround(pos, radius, z_range) end

---@param area AW.Area|AW.Position Up to 256 tiles
---@param filter? AW.TileFilter
---@return AW.Tile[]
function Client:tiles(area, filter) end

---AW 1.26+ Observe up to 65536 tiles. The first sample of each tile is silent.
---@param key string
---@param area AW.Area|AW.Position
---@param fn fun(e: AW.TileEvent)
---@param opts? AW.AreaOptions
function Client:watchArea(key, area, fn, opts) end

---@param key string
---@return boolean
function Client:unwatchArea(key) end

---@param key string
---@return AW.AreaStatus?
function Client:areaStatus(key) end

---AW 1.25+ Register a job or delivery observer. Remove with off(event, key).
---@overload fun(self: AW.Client, event: AW.JobChange, key: string, fn: fun(e: AW.JobEvent))
---@param event AW.JobChange
---@param key string
---@param filter AW.JobWatch|nil
---@param fn fun(e: AW.JobEvent)
function Client:onJob(event, key, filter, fn) end

---@param id integer
---@return AW.JobInfo?
function Client:jobInfo(id) end

---@param filter? AW.JobSearch
---@return AW.JobInfo[]
function Client:jobs(filter) end

---@param filter? AW.JobSearch
---@return AW.JobInfo[]
function Client:hauls(filter) end

---@param after? integer No-progress threshold in observed ticks
---@return AW.JobIssue[]
function Client:jobIssues(after) end

---@param filter? AW.JobHistoryFilter
---@return AW.JobEnd[] Up to 32 observed endings, newest first
function Client:jobHistory(filter) end

---AW 1.23+ Fires when units drop below the threshold or recover to it.
---@param key string
---@param filter AW.ItemFilter|nil
---@param threshold integer
---@param fn fun(e: AW.StockEvent)
function Client:watchStock(key, filter, threshold, fn) end

---@param key string
---@return boolean
function Client:offStock(key) end

---@overload fun(self: AW.Client, event: AW.TimeEventName, key: string, fn: fun(event: AW.TimeEvent))
---@overload fun(self: AW.Client, event: AW.WeatherEventName, key: string, fn: fun(event: AW.WeatherEvent))
---@overload fun(self: AW.Client, event: AW.ItemChange, key: string, fn: fun(event: AW.ItemEvent))
---@overload fun(self: AW.Client, event: AW.BuildingChange, key: string, fn: fun(event: AW.BuildingEvent))
---@overload fun(self: AW.Client, event: AW.JobChange, key: string, fn: fun(event: AW.JobEvent))
---@overload fun(self: AW.Client, event: 'item.created', key: string, fn: fun(id: integer))
---@param event AW.Event
---@param key string
---@param fn fun(event:any)
---Register once per fortress. Reusing a key on the same event replaces the callback.
function Client:on(event, key, fn) end

---@param event AW.Event|'plant.change'|'tile.change'|'stock.threshold'|'time.date'|'unit.need'|'unit.range'|'unit.trigger'
---@param key string
---@return boolean
function Client:off(event, key) end

---@param event AW.Event|'plant.change'|'tile.change'|'stock.threshold'|'time.date'|'unit.need'|'unit.range'|'unit.trigger'
---@param key string
---@return boolean
function Client:isListening(event, key) end

---@overload fun(self: AW.Client, key: string, fn: fun(event: table))
---@param key string
---@param filter table
---@param fn fun(event:table)
function Client:onProduction(key, filter, fn) end

---@param key string
---@param code string
---@param fn fun(event:table)
function Client:onReaction(key, code, fn) end

---@param key string
---@param target AW.Target
---@param radius integer
---@param fn fun(event:table)
---@param opts? table
function Client:watchRange(key, target, radius, fn, opts) end

---@param key string
---@return boolean
function Client:unwatchRange(key) end

---@param key string
---@param need AW.Need
---@param threshold number
---@param fn fun(event:table)
---@param opts? table
function Client:watchNeed(key, need, threshold, fn, opts) end

---@param key string
---@return boolean
function Client:unwatchNeed(key) end

---@param key string
---@param rule table
---@param fn fun(event:table)
function Client:trigger(key, rule, fn) end

---@param key string
---@return boolean
function Client:untrigger(key) end

---@param key string
---@param amount integer
---@param unit AW.TimeUnit
---@param fn fun()
---Schedule one callback in the current session.
function Client:after(key, amount, unit, fn) end

---@param key string
---@param amount integer
---@param unit AW.TimeUnit
---@param fn fun()
---Run periodically. Game time stops on pause, frames continue.
function Client:every(key, amount, unit, fn) end

---@param key string
---@return boolean
function Client:cancel(key) end

---Remove this client's session registrations.
function Client:clear() end

---@class AW.DiscoveryEntry
---@field name string Top-level script name without .lua.
---@field scope 'installed'|'active'
---@field selected? boolean Missing if the resolver could not be queried.
---@field resolved_by? string DF package ID only if another candidate is known.
---@field resolved_scope? 'installed'|'active'

---@class AW.DiscoveryFinding
---@field world_build? integer World load order build for active_version_mismatch.
---@field disk_build? integer On-disk build for active_version_mismatch.
---@field combo? string Normalized hotkey for hotkey_overlap.
---@field focus? string Example overlapping focus, empty for global.
---@field peer_entry? string Other directly targeted script, never its arguments.
---@field code 'hotkey_overlap'|'active_version_mismatch'|'missing_provider'|'duplicate_id'|'different_origin'|'legacy_client'|'declaration_blocked'|'entry_shadows'|'entry_shadowed'|'entry_unresolved'|'resolution_changed'|'scope_override'
---@field severity 'warning'|'unknown'|'info'
---@field entry? string
---@field scope? 'installed'|'active'
---@field peer? string DF package for entry conflicts or AW ID for a registry finding.
---@field peer_scope? 'installed'|'active'
---@field count? integer Number of displaced entries for entry_shadows.
---@field range? string Required AW version for missing_provider.

---@class AW.DiscoveryCandidate
---@field id string
---@field name string
---@field scope 'installed'|'active'
---@field numeric_version? integer
---@field selected? boolean

---@class AW.DiscoveryCollision
---@field cross_package boolean
---@field resolution 'selected'|'unattributed'|'inconsistent'|'unknown'
---@field winner? AW.DiscoveryCandidate
---@field candidates AW.DiscoveryCandidate[]

---@class AW.DiscoveryAnalysis
---@field status 'observed'|'partial'|'unavailable'|'not_found'|'no_entries'
---@field entries integer
---@field warnings integer Warning findings, not unique conflicts.
---@field unknown integer Findings with unresolved or changing evidence.
---@field affected integer Packages with at least one warning.
---@field collisions integer Cross-package command groups in scope, regardless of resolution.

---@class AW.DiscoveryDeclaration
---@field id string AW ID attributed to this script root.
---@field version? string
---@field ok boolean Registry result only.

---@class AW.DiscoveryPackage
---@field findings? AW.DiscoveryFinding[] Present when analysis_api is 1.
---@field id string DF package ID.
---@field version? string Displayed package version. May not be SemVer.
---@field numeric_version? integer
---@field active boolean Listed in the current world.
---@field active_numeric_version? integer Build from world load order, matched by ID and path.
---@field mounted boolean At least one DFHack script root is mounted.
---@field state 'registered'|'external'|'no_scripts'|'unlinked'
---@field entries AW.DiscoveryEntry[]
---@field declarations AW.DiscoveryDeclaration[]
---@field needed_by string[] Registered clients missing an AW provider of this name.
---@field other_source boolean A declaration uses this ID without a matching root.
---@field legacy boolean A same-ID AW client is open without a declaration.
---@field duplicate boolean
---@field blocked? boolean
---@field shadowed integer

---@class AW.ScriptInfo
---@field id string DF package ID.
---@field name string Exact top-level command name.
---@field version? string
---@field numeric_version? integer
---@field scope 'installed'|'active'
---@field world boolean
---@field active boolean
---@field state 'registered'|'external'|'no_scripts'|'unlinked'
---@field legacy boolean
---@field other_source boolean
---@field sha256 string SHA-256 of the file on disk. Not an authentication claim.
---@field bytes integer Raw file length, up to 65536 bytes.

---@class AW.DiscoveryShortcuts
---@field status 'observed'|'partial'|'unavailable'
---@field reason? string
---@field matched integer Directly matched bindings in scope.
---@field overlaps integer Distinct pairs of scripts and keys touching this scope.

---@class AW.ConflictBuild
---@field ref integer
---@field id string
---@field sample? integer
---@field current? integer
---@field world? integer
---@field match 'matched'|'mismatch'|'ambiguous'|'missing'|'unknown'

---@class AW.ConflictLocation
---@field ref integer
---@field path string Package-relative evidence only.
---@field line integer

---@class AW.ConflictIssue
---@field classification? 'blocked'|'observed'|'potential'|'informational'|'unknown' AW 1.54.9+. Describes the finding only.
---@field action? string Stable advice code. Never execute.
---@field advice? string Plain English advice.
---@field source 'aw'|'live'|'offline'
---@field severity 'blocked'|'warning'|'unknown'|'info'
---@field code string
---@field packages string[]
---@field owners? string[]
---@field subject? string
---@field context? string
---@field range? string
---@field entry? string
---@field scope? string
---@field peer_entry? string
---@field peer_scope? string
---@field match? 'matched'|'mismatch'|'ambiguous'|'missing'|'unknown'
---@field locations? AW.ConflictLocation[]
---@field builds? AW.ConflictBuild[]

---@class AW.ConflictInventory
---@field available boolean
---@field world boolean
---@field partial boolean
---@field reason? string
---@field packages integer
---@field related integer
---@field shortcuts 'observed'|'partial'|'unavailable'

---@class AW.ConflictSample
---@field status 'absent'|'loaded'|'invalid'|'unavailable'
---@field reason? string
---@field utc? string
---@field partial boolean
---@field packages integer
---@field related integer
---@field findings integer

---@class AW.ConflictReport
---@field assessments? {blocked:integer,observed:integer,potential:integer,informational:integer,unknown:integer}
---@field scope? string
---@field registered integer
---@field inventory AW.ConflictInventory
---@field offline AW.ConflictSample
---@field partial boolean
---@field truncated boolean
---@field counts {aw:integer,live:integer,offline:integer,blocked:integer,warning:integer,unknown:integer,info:integer}
---@field issues AW.ConflictIssue[]

---@class AW.DiscoveryReport
---@field shortcuts? AW.DiscoveryShortcuts Independent read-only check. A missing field means an older core.
---@field analysis_api? integer Check for 1 on cores that support conflict analysis.
---@field analysis? AW.DiscoveryAnalysis
---@field collisions? AW.DiscoveryCollision[] Includes same-package overrides.
---@field available boolean
---@field world boolean
---@field partial boolean
---@field reason? string
---@field packages AW.DiscoveryPackage[]
---@field registered integer
---@field external integer
---@field no_scripts integer
---@field unlinked integer
---@field shadowed integer

---@class AW.RepairStep
---@field id string
---@field before string
---@field after string|false False for an isolation trial
---@field source 'candidate'|'baseline'|'isolate'

---@class AW.RepairPlan
---@field changes table<string,string|false> Input to updateImpact
---@field steps AW.RepairStep[]
---@field restored string[]
---@field blocked string[] Newly blocked registrations
---@field lost string[] Surviving clients losing one or more optional dependencies
---@field gained string[] Surviving clients gaining one or more optional dependencies
---@field removed string[] Only simulated removals
---@field remaining integer Total blocked after all steps
---@field status 'recommended'|'alternative'|'isolation'|'risk'

---@class AW.RepairPlansReport
---@field scope 'registered'
---@field blocked integer Current blocked count
---@field targets integer Distinct IDs with choices
---@field limit integer Search budget
---@field evaluated integer Number of distinct trials performed
---@field truncated boolean Additional combinations were not evaluated
---@field omitted integer Beneficial evaluated plans beyond the display limit
---@field plans AW.RepairPlan[]

---@class AW.RepairRule
---@field id string Client declaring the requirement or conflict
---@field kind 'required'|'conflict'|'optional'
---@field range string Original declaration

---@class AW.RepairPreview
---@field id string
---@field version string|false False simulates removing this registration
---@field source 'candidate'|'baseline'|'isolate'
---@field fits? boolean Whether this version satisfies the displayed constraints
---@field restored string[]
---@field blocked string[] Newly blocked IDs
---@field lost string[] Previously usable clients losing an optional dependency
---@field gained string[] Previously usable clients gaining an optional dependency
---@field remaining integer Total blocked registrations after this one change

---@class AW.RepairItem
---@field code 'missing'|'version'|'incompatible'|'optional_version'|'conflict'|'exclusive'|'cycle'|'duplicate_id'|'invalid_declaration'|'unavailable'|'host_version'|'host_unknown'|'component_unavailable'
---@field target string
---@field found? string
---@field host? string
---@field resource? string
---@field expected? string
---@field direction? 'upgrade'|'downgrade'|'either'
---@field owners string[] Direct participants
---@field affected string[] Also includes blocked downstream clients
---@field rules AW.RepairRule[]
---@field ranges string[] Disjoint matching ranges, not a release list
---@field previews AW.RepairPreview[] Independent alternatives

---@class AW.RepairReport
---@field scope 'registered'
---@field items AW.RepairItem[]
---@field blocked integer
---@field warnings integer
---@field truncated boolean More previews were possible than the single-report limit

---@class AW.WatchHostChange
---@field key 'df'|'dfhack'|'platform'
---@field before string
---@field after string

---@class AW.WatchModChange
---@field id string
---@field before 'ready'|'blocked'|'absent'
---@field after 'ready'|'blocked'|'absent'
---@field previous? string
---@field proposed? string Current registered version
---@field action 'blocked'|'restored'|'added'|'removed'|'lost'|'gained'|'updated'|'review'
---@field reasons string[]
---@field lost string[]
---@field gained string[]

---@class AW.WatchReviewItem
---@field id string Registered consumer
---@field kind 'blocked'|'lost'|'check'
---@field via 'host'|'required'|'optional'|'indirect'|'declaration'
---@field chain string[] One path starting at the consumer, up to 16 entries
---@field truncated boolean
---@field host ('df'|'dfhack'|'platform')[]
---@field source? string Upstream declaration ID
---@field range? string Direct dependency constraint

---@class AW.WatchReview
---@field items AW.WatchReviewItem[]
---@field counts table<'blocked'|'lost'|'check',integer>
---@field unavailable? boolean True if dependency review failed

---@class AW.WatchReport
---@field review? AW.WatchReview Added in SDK 0.6.36. Does not alter the original change counts.
---@field mode 'saved'|'session'
---@field changed boolean
---@field pending boolean
---@field host AW.WatchHostChange[]
---@field mods AW.WatchModChange[]
---@field counts table<'host'|'added'|'removed'|'updated'|'blocked'|'restored'|'lost'|'gained',integer>

---@alias AW.ImpactAction 'blocked'|'still_blocked'|'restored'|'removed'|'optional'|'review'|'compatible'|'unaffected'
---@class AW.ImpactCause
---@field code string
---@field target? string
---@field range? string
---@field found? string
---@field issuer? string
---@field resource? string

---@class AW.ImpactChange
---@field id string
---@field before string
---@field after string|false False models removal.

---@class AW.ImpactLink
---@field target string
---@field optional boolean
---@field range string
---@field before string
---@field after string
---@field previous? string
---@field proposed? string

---@class AW.ImpactRow
---@field id string
---@field before 'ready'|'blocked'
---@field after 'ready'|'blocked'|'removed'
---@field previous? string
---@field proposed? string
---@field action AW.ImpactAction
---@field reason? string
---@field chain string[] One explanation, starting at this mod.
---@field root? AW.ImpactCause
---@field errors AW.ImpactCause[]
---@field previous_errors AW.ImpactCause[]
---@field dependencies AW.ImpactLink[] Only changed edges of retained clients.

---@class AW.ImpactReport
---@field scope 'registered'
---@field changes AW.ImpactChange[]
---@field mods AW.ImpactRow[]
---@field counts table<AW.ImpactAction, integer>

-- Simulation API 1 (AW 1.54.24+). Detached observations, scoped to the current session.
---@alias AW.SimConfidence 'confirmed'|'inferred'|'unknown'|'stale'
---@alias AW.SimTarget AW.Position|{item_id: integer}|{building_id: integer}|{job_id: integer}
---@alias AW.SimSectionName 'identity'|'time'|'population'|'citizens'|'animals'|'units'|'buildings'|'jobs'|'workshops'|'hauls'|'military'|'mood'|'zones'|'burrows'|'locations'|'stockpiles'|'orders'|'inventory'|'reports'|'announcements'|'performance'|'map'
---@alias AW.SimDeltaCallback fun(delta: AW.SimDelta)
---@alias AW.SimScanCallback fun(status: AW.SimStatus?, reason: string?)
---@alias AW.SimReportCallback fun(report: AW.SimReport)

---@class AW.SimOptions
---@field offset? integer Zero-based input offset. Resume with next_offset.
---@field limit? integer Industry pages allow 1..256, default 64.

---@class AW.SimPeopleFilter: AW.SimOptions
---@field scan_budget? integer 1..256 input slots. The output limit is 1..128.

---@class AW.SimReportFilter: AW.SimPeopleFilter
---@field after_id? integer
---@field type? string
---@field category? string

---@class AW.SimLocationFilter: AW.SimPeopleFilter
---@field type? string

---@class AW.SimZoneFilter: AW.SimLocationFilter
---@field location_id? integer

---@class AW.SimMedicalFilter: AW.SimPeopleFilter
---@field type? string
---@field patient_id? integer

---@class AW.SimStockpileFilter: AW.SimOptions
---@field category? string

---@class AW.SimPage
---@field rows table[]
---@field offset? integer
---@field next_offset? integer
---@field done? boolean Input exhausted. Check complete separately.
---@field scanned? integer
---@field unreadable? integer
---@field size? integer
---@field total? integer
---@field tick? integer
---@field complete? boolean
---@field confidence? AW.SimConfidence
---@field reason? string

---@class AW.SimEvidence
---@field code string
---@field confidence AW.SimConfidence
---@field item_id? integer
---@field index? integer
---@field required? integer
---@field item_type? string

---@class AW.SimItemContext
---@field purpose? 'general'|'brewing'|'storage'|'construction'|'trade'
---@field maxWear? integer 0..3, default 2.
---@field unit_id? integer Mutually exclusive with from.
---@field from? AW.Position
---@field offset? integer For filtered inventory scans only.
---@field budget? integer 1..512, default 128.

---@class AW.SimInventoryOptions
---@field filter? AW.ItemFilter
---@field context? AW.SimItemContext

---@class AW.SimPath
---@field unit_id? integer
---@field job_id? integer
---@field building_id? integer
---@field item_id? integer
---@field item_status? 'available'|'excluded'|'unknown'
---@field blockers? AW.SimEvidence[]
---@field pos? AW.Position
---@field within_burrows? boolean
---@field restriction? string
---@field approach_partial? boolean
---@field connectivity_confidence? AW.SimConfidence
---@field connected? boolean Walkability group evidence only.
---@field reachable? boolean Missing when actual reachability is unknown.
---@field actual_path? 'unknown'|'at_target'|'planned'
---@field path_nodes? integer
---@field dx? integer
---@field dy? integer
---@field dz? integer
---@field manhattan? integer
---@field euclidean? number
---@field estimate? number
---@field estimate_method? string
---@field estimate_confidence? AW.SimConfidence
---@field confidence AW.SimConfidence
---@field complete boolean
---@field reason? string
---@field stale? boolean
---@field tick? integer

---@class AW.SimItemBlockers
---@field id integer
---@field quantity? integer
---@field available integer
---@field status 'available'|'excluded'|'unknown'
---@field confidence AW.SimConfidence
---@field complete boolean
---@field tick? integer

---@class AW.SimBlockerList: AW.SimItemBlockers
---@field rows AW.SimEvidence[]

---@class AW.SimAvailability: AW.SimItemBlockers
---@field type? string
---@field purpose string
---@field blockers AW.SimEvidence[]
---@field containers integer[]
---@field container_id? integer
---@field contents? integer
---@field empty? boolean
---@field reservations {resource: string, owner: string}[]
---@field jobs {id: integer, type: string, item_id: integer}[]
---@field rotten? boolean
---@field forbidden? boolean
---@field dump? boolean
---@field in_job? boolean
---@field in_building? boolean
---@field trade_designated? boolean
---@field damaged? boolean
---@field hauling? boolean
---@field military_equipment? boolean
---@field pos? AW.Position
---@field access? AW.SimPath
---@field quality? integer
---@field wear? integer
---@field material? string
---@field holder_id? integer

---@class AW.SimInventorySummary
---@field total integer Quantity in this slice.
---@field available integer
---@field excluded integer
---@field unknown integer
---@field unknown_stacks integer
---@field stacks integer
---@field size integer
---@field offset integer
---@field next_offset integer
---@field scanned integer
---@field skipped integer
---@field concealed integer
---@field done boolean
---@field partial boolean
---@field complete boolean
---@field confidence AW.SimConfidence
---@field tick? integer
---@field stale? boolean

---@class AW.SimInventoryPage: AW.SimInventorySummary
---@field rows AW.SimAvailability[]

---@class AW.SimOrderStatus
---@field id integer
---@field active? boolean
---@field validated? boolean
---@field frequency? string
---@field remaining? integer
---@field target? integer
---@field completed? integer
---@field tick? integer
---@field confidence AW.SimConfidence

---@class AW.SimOrder: AW.SimOrderStatus
---@field job? string
---@field job_type integer
---@field workshop_id? integer
---@field conditions? table[]
---@field dependencies? table[]
---@field condition_count integer
---@field dependency_count integer
---@field complete? boolean

---@class AW.SimOrderPage: AW.SimPage
---@field rows AW.SimOrder[]

---@class AW.SimPile
---@field id integer
---@field type string
---@field name? string
---@field stockpile_number? integer
---@field links? AW.SimPileLinks
---@field max_barrels? integer
---@field max_bins? integer
---@field max_wheelbarrows? integer
---@field complete? boolean
---@field x1 integer
---@field x2 integer
---@field y1 integer
---@field y2 integer
---@field z integer

---@class AW.SimPilePage: AW.SimPage
---@field rows AW.SimPile[]

---@class AW.SimPileLinks
---@field id integer
---@field use_links_only? boolean
---@field take_from_pile? integer[]
---@field give_to_pile? integer[]
---@field take_from_workshop? integer[]
---@field give_to_workshop? integer[]
---@field complete boolean

---@class AW.SimJob
---@field do_now? boolean
---@field id integer
---@field job? string
---@field worker_id? integer
---@field building_id? integer
---@field order_id? integer
---@field tick integer
---@field confidence AW.SimConfidence
---@field complete? boolean
---@field state? string
---@field requirements? table[]

---@class AW.SimDiagnosis: AW.SimJob
---@field job_id integer
---@field blockers AW.SimEvidence[]
---@field unknown string[]
---@field inventory? table Only when inventory inspection was requested.

---@class AW.SimReport
---@field id integer
---@field pos? AW.Position
---@field pos2? AW.Position
---@field speaker_id? integer
---@field text_truncated? boolean
---@field flags? table<string, boolean>
---@field year? integer
---@field tick? integer
---@field category? string
---@field type? string
---@field text? string
---@field repeat_count? integer
---@field repeated? boolean
---@field replaced? boolean
---@field may_have_missed? boolean

---@class AW.SimReportPage: AW.SimPage
---@field rows AW.SimReport[]

---@class AW.SimMapOptions: AW.SimOptions
---@field view? AW.Position Prioritize this block. Limit is 1..4, default 1.

---@class AW.SimLayerOptions: AW.SimMapOptions
---@field area AW.Area

---@class AW.SimBlock
---@field id string
---@field block_x integer
---@field block_y integer
---@field z integer
---@field tiles table[]
---@field visible integer
---@field complete boolean
---@field reason? string
---@field tick integer

---@class AW.SimBlockPage: AW.SimPage
---@field rows AW.SimBlock[]
---@field layers? table<integer, AW.SimBlock[]> Grouped by Z when requested with mapLayers.

---@class AW.SimCargo
---@field id integer
---@field pos? AW.Position
---@field source? AW.Position
---@field holder_id? integer
---@field pickup_tick? integer
---@field observed_distance? number
---@field arrival_observed? integer
---@field wait_observed? integer
---@field transport_observed? integer
---@field source_pile_now? integer
---@field target_pile_now? integer

---@class AW.SimHaul
---@field id integer
---@field job string
---@field worker_id? integer
---@field first_observed integer
---@field tick integer
---@field outcome string
---@field reason? string
---@field source? AW.Position
---@field destination? AW.Position
---@field cargo AW.SimCargo[]
---@field end_tick? integer
---@field elapsed_observed integer
---@field complete boolean
---@field confidence AW.SimConfidence

---@class AW.SimHaulHistory: AW.SimPage
---@field rows AW.SimHaul[]
---@field capacity integer

---@class AW.SimLogistics
---@field completed integer
---@field cancelled_inferred integer
---@field unknown integer
---@field observed_distance number
---@field delivered integer
---@field history_size integer
---@field complete boolean

---@class AW.SimActionCapabilities
---@field priority boolean
---@field priority_enabled boolean
---@field order boolean
---@field order_enabled boolean
---@field order_amount boolean
---@field order_amount_enabled boolean
---@field order_planning boolean
---@field order_plan_review? boolean
---@field order_create boolean
---@field order_condition boolean
---@field order_receipt_paging? boolean Read-only bounded journal validation.
---@field order_progress? boolean Historical transaction and current production evidence.
---@field order_create_enabled? boolean
---@field order_condition_enabled? boolean
---@field locate boolean
---@field enabled boolean
---@field pause boolean
---@field pause_enabled boolean
---@field burrow boolean
---@field burrow_enabled boolean
---@field world_writes boolean
---@field batch boolean
---@field request_limit integer
---@field permission string
---@field undo boolean

---@class AW.SimAction
---@field kind 'locate'|'pause'|'burrow'|'priority'|'order'|'order_create'|'order_condition'
---@field job? 'ConstructBed' Only for order_create, with amount 1..99.
---@field condition_index? integer Zero-based item condition, 0..127.
---@field expected_value? integer Original threshold, 0..9999.
---@field value? integer New threshold, 0..9999.
---@field job_id? integer Posted job targeted by priority.
---@field do_now? boolean Desired priority flag.
---@field expected_do_now? boolean Required original priority flag.
---@field order_id? integer Idle, validated, global manager order.
---@field max_workshops? integer Desired concurrent workshop cap, 0..16.
---@field expected_max_workshops? integer Original cap, 0..16.
---@field amount? integer New untouched order quantity, 1..9999. Mutually exclusive with cap.
---@field expected_amount? integer Original total and remaining quantity.
---@field target? 'unit'|'item'|'building'|'position' Required for locate.
---@field paused? boolean Desired state for pause.
---@field expected_paused? boolean Required current state for pause.
---@field unit_id? integer Resident for a single burrow change.
---@field burrow_id? integer Active burrow.
---@field assigned? boolean Desired membership.
---@field expected_assigned? boolean Required prior membership.
---@field id? integer Required for unit, item or building.
---@field pos? AW.Position Required for position.
---@field request_id? string Required for validation and execution. Up to 64 letters, digits, underscores, dots or hyphens.

---@class AW.SimRequest: AW.SimAction
---@field request_id string

---@class AW.SimActionResult: AW.SimAction
---@field state? 'pending'|'requested'|'applied'|'unchanged'|'failed'|'needs_review'
---@field observation? 'before'|'after'|'unknown'
---@field before? boolean|integer
---@field after? boolean|integer
---@field matches? boolean
---@field replayed? boolean True for the original receipt returned without a second dispatch.
---@field reason? string
---@field permitted? boolean
---@field reversible boolean
---@field changes_world boolean

---@class AW.SimWorker
---@field id integer
---@field job_id? integer
---@field eligible? boolean
---@field labor_enabled? boolean
---@field screening 'restricted'|'candidate'|'unknown'
---@field blockers AW.SimEvidence[]
---@field unknown string[]
---@field confidence AW.SimConfidence
---@field complete boolean
---@field access? AW.SimPath

---@class AW.SimWorkerPage: AW.SimPage
---@field job_id integer
---@field rows AW.SimWorker[]

---@class AW.SimStress: AW.SimPage
---@field stress integer
---@field tick integer
---@field causality 'unknown'
---@field previous_tick? integer
---@field delta? integer

---@class AW.SimNeeds
---@field entries table[]
---@field complete boolean

---@class AW.SimRestrictions: AW.SimPage
---@field unit_id integer
---@field has_active_burrow? boolean
---@field within? boolean

---@class AW.SimSnapshotOptions: AW.SimInventoryOptions
---@field identity? boolean
---@field time? boolean
---@field population? boolean
---@field citizens? boolean
---@field animals? boolean
---@field units? boolean
---@field buildings? boolean
---@field jobs? boolean
---@field workshops? boolean
---@field hauls? boolean
---@field military? boolean
---@field mood? boolean
---@field zones? boolean
---@field burrows? boolean
---@field locations? boolean
---@field stockpiles? boolean
---@field orders? boolean
---@field inventory? boolean
---@field reports? boolean
---@field announcements? boolean
---@field performance? boolean
---@field map? boolean
---@field area? AW.Area Required when map is selected.
---@field view? AW.Position
---@field summary_only? boolean Inventory counts without retaining individual item rows.
---@field budget? integer Work per step, 1..128, default 32.
---@field max_age? integer Cache lifetime in ticks, 0..1200.
---@field limit? integer Retained rows across the revision, 1..2048.
---@field refresh? boolean
---@field interval? integer Poll interval in ticks, 5..403200.
---@field capacity? integer Retained history samples, 1..64.
---@field report_filter? AW.SimReportFilter
---@field production? boolean Capture production events in history.
---@field consumption? boolean Capture consumption events in history.
---@field deaths? boolean Capture unit deaths in history.

---@class AW.SimInventoryCounts
---@field concealed integer
---@field skipped integer
---@field total integer
---@field available integer
---@field unknown integer
---@field unknown_stacks integer
---@field excluded integer
---@field stacks integer

---@class AW.SimSection
---@field stale? boolean Source reported stale data.
---@field scanned integer
---@field offset? integer
---@field count integer
---@field done boolean
---@field reason? string
---@field complete boolean
---@field consistent? boolean
---@field summary? AW.SimInventoryCounts
---@field tick? integer
---@field value? table Scalar sample in history.

---@class AW.SimStatus
---@field schema integer
---@field revision string Session-bound handle.
---@field session string
---@field cursor? string Present after collection finishes.
---@field tick integer
---@field last_tick integer
---@field collected_ms? number
---@field age_ticks integer
---@field stale boolean
---@field done boolean
---@field complete boolean False when evidence is missing even if done is true.
---@field sampled boolean
---@field atomic boolean
---@field count integer
---@field sections table<AW.SimSectionName, AW.SimSection>

---@class AW.SimSnapshot: AW.SimStatus
---@field cached boolean
---@field modules table<AW.SimSectionName, table> Scalar values or the first 64 retained rows and collection metadata.

---@class AW.SimSnapshotPage: AW.SimPage
---@field revision string
---@field next_offset integer
---@field done boolean
---@field section AW.SimSection
---@field stale boolean

---@class AW.SimDeltaOptions
---@field budget? integer 1..128.
---@field refresh? boolean

---@class AW.SimChange
---@field section AW.SimSectionName
---@field kind 'added'|'removed'|'replaced'|'changed'|'summary_changed'
---@field id integer|string
---@field fields? string[]

---@class AW.SimDelta
---@field age_ticks? integer
---@field stale? boolean
---@field revision? string
---@field cursor? string Repeat the same cursor while done is false.
---@field previous? string
---@field done? boolean
---@field baseline? boolean
---@field changes? AW.SimChange[]
---@field resync? boolean Rebuild the baseline when true.
---@field incomplete? AW.SimSectionName[]
---@field reason? string
---@field from_tick? integer
---@field to_tick? integer
---@field sampled? boolean
---@field may_have_missed? boolean
---@field complete? boolean

---@class AW.SimHistorySample
---@field age_ticks? integer
---@field stale? boolean
---@field session string
---@field revision string
---@field tick integer
---@field complete boolean
---@field sections table<AW.SimSectionName, AW.SimSection>
---@field events table[]
---@field dropped_events integer
---@field events_truncated? boolean
---@field logistics? AW.SimLogistics

---@class AW.SimHistory: AW.SimPage
---@field session string
---@field capacity integer
---@field dropped integer
---@field rows AW.SimHistorySample[]
---@field next_offset integer
---@field done boolean

---@class AW.SimCapabilities
---@field inventory_changes boolean
---@field inventory_watch boolean
---@field inventory_local_updates boolean
---@field api integer
---@field schema integer
---@field session string
---@field host AW.Host
---@field sections AW.SimSectionName[]
---@field max_revisions integer
---@field max_rows integer
---@field max_nodes integer
---@field max_changes integer
---@field max_budget integer
---@field max_map_blocks integer
---@field subscriptions integer
---@field history_samples integer
---@field page_size integer
---@field sampled boolean
---@field native_path boolean
---@field native_subsystem_timings boolean
---@field native_writes boolean
---@field client_transport boolean
---@field metrics table<string, boolean>

---@class AW.SimObserver
---@field schema integer
---@field session string
---@field enabled boolean
---@field mode 'local_pull_adapter'
---@field network boolean
---@field read_only boolean
---@field action_access boolean
---@field arbitrary_code boolean
---@field snapshot boolean
---@field delta boolean

---@class AW.SimSummary
---@field session string
---@field identity? AW.FortressIdentity
---@field time? table
---@field active_units? integer
---@field buildings? integer
---@field items_in_play? integer
---@field orders? integer
---@field squads? integer
---@field complete boolean

---@class AW.SimLoad: AW.SimSummary
---@field liquid_tiles_observed? integer
---@field jobs_observed? integer
---@field animals_observed? integer
---@field observation_tick? integer

---@class AW.SimMetrics
---@field tick integer
---@field source string
---@field paused? boolean
---@field lua_kib number
---@field simulation_fps? number
---@field render_fps? number
---@field native_module_timing 'unavailable'

---@class AW.SimSectionMetrics
---@field calls integer
---@field scanned integer
---@field skipped_links integer
---@field ms number
---@field max_ms number
---@field next_budget integer
---@field histogram_ms integer[] Non-overlapping bins ending at 1, 2, 4, 8, 16 and above 16 ms.

---@class AW.InventoryScanMetrics
---@field clients integer
---@field streams integer
---@field hits integer
---@field scanned integer
---@field steps integer
---@field changes integer
---@field rounds? integer
---@field stale_rounds? integer
---@field stale_age? integer
---@field stale_creations? integer
---@field stale_claims? integer
---@field verify_steps? integer
---@field gaps_verified? integer
---@field gap_fallbacks? integer
---@field before_records? integer
---@field group_reads? integer
---@field group_repairs? integer
---@field group_moves? integer
---@field group_rescans? integer
---@field group_drift_repairs? integer
---@field group_cross_checks? integer
---@field local_retries? integer
---@field local_recovered? integer
---@field shape_retries? integer
---@field shape_recovered? integer
---@field recheck_reads? integer
---@field proof_failures? integer
---@field suppressed_discards? integer
---@field drift_rounds? integer
---@field watchers? integer
---@field rebased? integer
---@field signals? integer
---@field signal_replacements? integer
---@field coalesced? integer
---@field targeted? integer
---@field native_created? boolean
---@field overflow? integer
---@field patches? integer
---@field probes? integer
---@field avoided? integer
---@field point_only? integer
---@field point_updates? integer
---@field tail_reads? integer
---@field invalidations? integer
---@field group_failures? table<string,integer>
---@field discard_reasons? table<string,integer>

---@class AW.SimScans
---@field inventory? AW.InventoryScanMetrics
---@field by_section table<AW.SimSectionName, AW.SimSectionMetrics>
---@field session string
---@field calls table<string, {count: integer, ms: number, max_ms: number, errors: integer}>
---@field scanned integer
---@field steps integer
---@field changes integer
---@field subscriptions integer
---@field callbacks integer
---@field clock string
---@field inclusive boolean

---@class AW.SimCache
---@field hits integer
---@field misses integer
---@field hit_rate? number
---@field evictions integer
---@field revisions integer
---@field capacity integer

---@class AW.SimPerformance
---@field simulation AW.SimMetrics
---@field load AW.SimLoad
---@field cache AW.SimCache
---@field scans AW.SimScans
---@field aw? table
---@field dispatch? table
---@field scheduler? table

---@class AW.SimRegion: AW.SimPage
---@field components integer
---@field unknown integer
---@field stale boolean

---@class AW.SimDependencies
---@field id integer
---@field job_id integer
---@field order_id? integer
---@field building_id? integer
---@field built? boolean
---@field items table[]
---@field order_dependencies? AW.SimPage
---@field order_error? string
---@field prerequisite_jobs 'unknown'
---@field tick integer
---@field complete boolean

---@class AW.SimPileSettings
---@field id integer
---@field enabled_categories table
---@field filters table
---@field complete boolean

---@class AW.SimCapacity
---@field id integer
---@field offset integer
---@field next_offset integer
---@field size integer
---@field tiles integer
---@field occupied_tiles integer
---@field unknown_tiles integer
---@field unit 'map_tile'
---@field done boolean
---@field complete boolean

---@class AW.SimWorkshop
---@field id integer
---@field type string
---@field links AW.SimPileLinks
---@field built? boolean
---@field profile? table
---@field jobs? table[]
---@field contents? table[]
---@field inventory? table
---@field confidence AW.SimConfidence
---@field complete boolean

---@class AW.SimGraph: AW.SimPage
---@field rows AW.SimPileLinks[]
---@field edges {from: integer, to: integer, confidence: AW.SimConfidence, source: string}[]

---@class AW.SimLabors
---@field id integer
---@field enabled string[]
---@field disabled string[]
---@field unknown string[]
---@field complete boolean

---@class AW.SimTraffic
---@field pos AW.Position
---@field traffic? string
---@field traffic_id integer
---@field restricted boolean

---@class AW.SimBurrow
---@field id integer
---@field name? string
---@field active? boolean
---@field contains? boolean
---@field suspended? boolean
---@field block_count integer
---@field unit_count integer
---@field complete boolean

---@class AW.SimZone
---@field id integer
---@field type? string
---@field type_id integer
---@field room boolean
---@field active boolean
---@field owner_unit_id? integer
---@field location_id? integer
---@field location? table
---@field bounds {x1: integer, x2: integer, y1: integer, y2: integer, z: integer}
---@field complete boolean

---@class AW.SimHealth
---@field unit_id integer
---@field blood_count integer
---@field blood_max integer
---@field wound_count integer
---@field infection_level integer
---@field fever integer
---@field pain integer
---@field unconscious integer
---@field paralysis integer

---@class AW.SimMedical
---@field unit_id integer
---@field flags table<string, boolean>
---@field history table[]
---@field complete boolean

---@class AW.SimHospital
---@field id integer
---@field type 'HOSPITAL'
---@field resources? table
---@field complete boolean

---@class AW.SimFlows: AW.SimPage
---@field unresolved integer

---@class AW.SimPermissions
---@field order_create? boolean
---@field order_condition? boolean
---@field priority? boolean
---@field order? boolean
---@field locate? boolean
---@field pause? boolean
---@field burrow? boolean

---@param item_id integer
---@param context? AW.SimItemContext
---@return AW.SimAvailability? result
---@return string? reason
function Client:itemAvailability(item_id, context) end

---Only confirmed available rows from this slice.
---@param filter? AW.ItemFilter
---@param context? AW.SimItemContext
---@return AW.SimInventoryPage? result
---@return string? reason
function Client:availableItems(filter, context) end

---Check partial and complete before using the count as a total.
---@param filter? AW.ItemFilter
---@param context? AW.SimItemContext
---@return AW.SimInventorySummary? result
---@return string? reason
function Client:countAvailableItems(filter, context) end

---@param item_id integer
---@param context? AW.SimItemContext
---@return AW.SimBlockerList? result
---@return string? reason
function Client:itemBlockers(item_id, context) end

---@param filter? AW.ItemFilter
---@param context? AW.SimItemContext
---@return AW.SimInventorySummary? result
---@return string? reason
function Client:inventorySummary(filter, context) end

---Inspect up to 512 input slots, including excluded and uncertain rows.
---@param offset integer
---@param budget integer
---@param options? AW.SimInventoryOptions
---@return AW.SimInventoryPage? result
---@return string? reason
function Client:inventoryPage(offset, budget, options) end

---@class AW.InventoryWarmup
---@field mode 'summary'|'details'|'changes'
---@field steps integer
---@field work_ms number
---@field max_step_ms number
---@field steps_ms number[]
---@field step_names string[]
---@field wait_frames integer
---@field frames? integer Scheduler turns spent preparing, including waits, excluding callback delivery.
---@field max_frame_ms? number Largest measured preparation cost in one turn.

---Load inventory readers over several frames. Does not scan inventory. Cancel with cancelTask(key).
---@param key string
---@param mode 'summary'|'details'|'changes'
---@param callback fun(timing:AW.InventoryWarmup?,reason:string?)
---@return boolean? accepted
---@return string? reason
function Client:prepareInventoryScan(key, mode, callback) end

---@class AW.InventoryFeedOptions
---@field budget? integer Maximum raw slots per call, 1..128.
---@field limit? integer Maximum changes per page, 1..128.
---@field max_age? integer Stale threshold, in game ticks.
---@field purpose? 'general'|'brewing'|'construction'|'trade'|'storage'
---@field maxWear? integer

---@class AW.InventoryFact
---@field type? string
---@field material? string
---@field quality? integer
---@field wear? integer
---@field quantity? integer
---@field available integer
---@field status 'available'|'unknown'|'excluded'
---@field complete boolean
---@field forbidden boolean
---@field rotten boolean
---@field dump boolean
---@field in_job boolean
---@field in_building boolean
---@field trade_designated boolean
---@field military_equipment boolean
---@field reserved boolean
---@field holder_id? integer
---@field container_id? integer
---@field pos? AW.Position

---@class AW.InventoryChange
---@field id integer
---@field kind 'added'|'removed'|'changed'
---@field before? AW.InventoryFact
---@field after? AW.InventoryFact
---@field available_delta? integer
---@field quantity_delta? integer

---@class AW.InventoryWindow
---@field generation? integer Present on results pages.
---@field cursor string
---@field phase 'scan'|'verify'|'changes'
---@field baseline boolean
---@field done boolean
---@field changes AW.InventoryChange[]
---@field scanned integer
---@field size integer
---@field tick integer
---@field last_tick integer
---@field age_ticks integer
---@field sampled boolean
---@field may_have_missed boolean
---@field stale boolean
---@field consistent boolean
---@field complete boolean
---@field summary? AW.SimInventoryCounts

---Pass the newest returned cursor each time. Only publish staged changes when done.
---@param cursor? string
---@param options? AW.InventoryFeedOptions Only for the first call.
---@return AW.InventoryWindow? page
---@return string? reason
function Client:inventoryChanges(cursor, options) end

---@param cursor? string
---@return boolean? cancelled
---@return string? reason
function Client:cancelInventoryChanges(cursor) end

---@class AW.OrderPlanRequest
---@field kind 'create'|'condition'|'review'
---@field review? boolean Request an identity-bound, short-lived review handle.
---@field review_token? table Original handle. Never copy, persist or transmit it.
---@field template_id? integer
---@field amount? integer
---@field order_id? integer
---@field condition_index? integer Zero-based native condition index.
---@field expected_value? integer
---@field value? integer

---@class AW.OrderPlan
---@field kind 'create'|'condition'
---@field review_token? table
---@field reviewed? boolean
---@field replayed? boolean True for a historical review. Does not check the source again.
---@field source_id integer
---@field tick integer
---@field read_only boolean
---@field executable boolean
---@field reason string
---@field source AW.SimOrder
---@field amount? integer
---@field condition_index? integer
---@field before? integer
---@field after? integer
---@field comparison? string
---@field threshold_met? string

---Read-only feasibility check. Does not authorize or submit work.
---@param request AW.OrderPlanRequest
---@return AW.OrderPlan? plan
---@return string? reason
function Client:planWorkOrder(request) end

---@class AW.JournalCheck
---@field checked_lines integer
---@field total_lines integer

---@class AW.OrderProgress
---@field state 'queued'|'validated'|'active'|'partial'|'remaining_zero'|'absent'|'changed'|'unknown'
---@field tick? integer
---@field reason? string
---@field basis? 'template'|'definition'
---@field target? integer
---@field remaining? integer
---@field active? boolean
---@field validated? boolean
---@field threshold? integer
---@field jobs_complete? boolean
---@field linked_jobs? integer

---@class AW.WorkOrderReceipt
---@field transaction? 'committed'|'incomplete'|'missing_receipt'|'missing_journal'
---@field session_only? boolean First journal write failed. This session can report needs_review without a durable receipt.
---@field progress? AW.OrderProgress
---@field request_id string
---@field order_id integer
---@field kind? 'order_create'|'order_condition'
---@field state 'applied'|'needs_review'
---@field observation 'before'|'after'|'unknown'
---@field reason? string

---@class AW.WorkOrderReplay: AW.WorkOrderReceipt
---@field replayed true
---@field changes_world false
---@field reversible false

---Read both records and recheck the live order. Never grants, writes or retries.
---@param request_id string
---@param options? {max_lines:integer} Omit for synchronous lookup. Use 1..128 lines per poll.
---@return AW.WorkOrderReceipt? receipt
---@return string? reason
---@return AW.JournalCheck? progress Only for journal_checking. Poll on a later frame.
function Client:workOrderReceipt(request_id, options) end

---@class AW.InventoryWatchOptions
---@field interval? integer Simulation ticks per observation interval, 30..12000.
---@field audit_every? integer Full audit every 1..8 intervals, default 1. Product with interval must not exceed 12000.
---@field budget? integer Maximum stacks per scan step, 1..128.

---@class AW.InventoryEvent
---@field kind 'baseline'|'changes'|'hint'|'patch'|'resync'|'stopped'
---@field provisional? boolean Preview only, never confirmation.
---@field discard? boolean Clear the provisional layer without modifying the baseline.
---@field estimate? AW.SimInventoryCounts Absolute preview, replace rather than add.
---@field rows? AW.SimAvailability[] Current visible observations, never deltas.
---@field updated_ids? integer[] Optional changed IDs in this hint's visible rows. Absence cannot establish removal.
---@field changes? AW.InventoryChange[]
---@field generation? integer
---@field done? boolean
---@field complete? boolean
---@field stale? boolean
---@field consistent? boolean
---@field summary? AW.SimInventoryCounts
---@field reason? string

---Shared general inventory. Only publish reconciliation results on the last page.
---@overload fun(self:AW.Client,key:string,callback:fun(event:AW.InventoryEvent)):boolean?,string?
---@param key string
---@param options AW.InventoryWatchOptions
---@param callback fun(event:AW.InventoryEvent)
---@return boolean? subscribed
---@return string? reason
function Client:watchInventory(key, options, callback) end

---@param key string
---@return boolean? removed
---@return string? reason
function Client:unwatchInventory(key) end

---@param a AW.Position
---@param b AW.Position
---@return AW.SimPath? result
---@return string? reason
function Client:connectivity(a, b) end

---Connectivity alone cannot establish reachability.
---@param unit_id integer
---@param target AW.SimTarget
---@return AW.SimPath? result
---@return string? reason
function Client:canReach(unit_id, target) end

---@param unit_id integer
---@param item_id integer
---@return AW.SimPath? result
---@return string? reason
function Client:canAccessItem(unit_id, item_id) end

---@param unit_id integer
---@param building_id integer
---@return AW.SimPath? result
---@return string? reason
function Client:canAccessBuilding(unit_id, building_id) end

---Geometric distance, independent of pathfinding.
---@param a AW.Position
---@param b AW.Position
---@return AW.SimPath? result
---@return string? reason
function Client:pathDistance(a, b) end

---@param unit_id integer
---@param target AW.SimTarget
---@return AW.SimPath? result
---@return string? reason
function Client:pathEstimate(unit_id, target) end

---@param area AW.Area
---@return AW.SimRegion? result
---@return string? reason
function Client:regionConnectivity(area) end

---@param job_id integer
---@return AW.SimJob? result
---@return string? reason
function Client:jobRequirements(job_id) end

---@param job_id integer
---@param options? AW.SimOptions
---@return AW.SimDiagnosis? result
---@return string? reason
function Client:jobBlockers(job_id, options) end

---@param job_id integer
---@return AW.SimDependencies? result
---@return string? reason
function Client:jobDependencies(job_id) end

---@param job_id integer
---@param options? AW.SimOptions
---@return AW.SimWorkerPage? result
---@return string? reason
function Client:jobCandidates(job_id, options) end

---@param job_id integer
---@return AW.SimJob? result
---@return string? reason
function Client:jobProgress(job_id) end

---Pass options to inspect a bounded inventory slice.
---@param job_id integer
---@param options? AW.SimOptions
---@return AW.SimDiagnosis? result
---@return string? reason
function Client:jobDiagnosis(job_id, options) end

---@param options? AW.SimOptions
---@return AW.SimPilePage? result
---@return string? reason
function Client:stockpiles(options) end

---@param stockpile_id integer
---@return AW.SimPile? result
---@return string? reason
function Client:stockpileInfo(stockpile_id) end

---@param stockpile_id integer
---@param options? AW.SimStockpileFilter
---@return AW.SimPileSettings? result
---@return string? reason
function Client:stockpileSettings(stockpile_id, options) end

---@param stockpile_id integer
---@return AW.SimPileLinks? result
---@return string? reason
function Client:stockpileLinks(stockpile_id) end

---Occupancy is measured in tiles.
---@param stockpile_id integer
---@param options? AW.SimOptions
---@return AW.SimCapacity? result
---@return string? reason
function Client:stockpileCapacity(stockpile_id, options) end

---@param workshop_id integer
---@return AW.SimWorkshop? result
---@return string? reason
function Client:workshopInputs(workshop_id) end

---@param workshop_id integer
---@return AW.SimWorkshop? result
---@return string? reason
function Client:workshopOutputs(workshop_id) end

---@param workshop_id integer
---@param options? AW.SimOptions
---@return AW.SimWorkshop? result
---@return string? reason
function Client:workshopSupply(workshop_id, options) end

---@param options? AW.SimOptions
---@return AW.SimGraph? result
---@return string? reason
function Client:supplyGraph(options) end

---@param options? AW.SimOptions
---@return AW.SimOrderPage? result
---@return string? reason
function Client:workOrders(options) end

---@param order_id integer
---@return AW.SimOrder? result
---@return string? reason
function Client:workOrderInfo(order_id) end

---@param order_id integer
---@return AW.SimPage? result
---@return string? reason
function Client:workOrderConditions(order_id) end

---@param order_id integer
---@return AW.SimPage? result
---@return string? reason
function Client:workOrderDependencies(order_id) end

---@param order_id integer
---@return AW.SimPage? result
---@return string? reason
function Client:workOrderJobs(order_id) end

---@param order_id integer
---@return AW.SimOrderStatus? result
---@return string? reason
function Client:workOrderStatus(order_id) end

---@param unit_id integer
---@return AW.SimLabors? result
---@return string? reason
function Client:unitLabors(unit_id) end

---@param options? AW.SimOptions
---@return AW.SimPage? result
---@return string? reason
function Client:workDetails(options) end

---@param unit_id integer
---@param options? AW.SimOptions
---@return AW.SimPage? result
---@return string? reason
function Client:unitWorkDetails(unit_id, options) end

---@param unit_id integer
---@param job_id integer
---@return AW.SimWorker? result
---@return string? reason
function Client:unitJobEligibility(unit_id, job_id) end

---Candidates passing observed restrictions. Native assignment remains unknown.
---@param job_id integer
---@param options? AW.SimOptions
---@return AW.SimWorkerPage? result
---@return string? reason
function Client:availableWorkers(job_id, options) end

---@param unit_id integer
---@return AW.SimWorker? result
---@return string? reason
function Client:workerRestrictions(unit_id) end

---@param unit_id integer
---@param filter? AW.SimPeopleFilter
---@return AW.SimPage? result
---@return string? reason
function Client:unitEmotions(unit_id, filter) end

---@param unit_id integer
---@param filter? AW.SimPeopleFilter
---@return AW.SimPage? result
---@return string? reason
function Client:unitThoughts(unit_id, filter) end

---@param unit_id integer
---@param filter? AW.SimPeopleFilter
---@return AW.SimPage? result
---@return string? reason
function Client:unitMemories(unit_id, filter) end

---@param unit_id integer
---@param filter? AW.SimPeopleFilter
---@return AW.SimStress? result
---@return string? reason
function Client:unitStressFactors(unit_id, filter) end

---@param unit_id integer
---@return AW.SimNeeds? result
---@return string? reason
function Client:unitNeedStatus(unit_id) end

---@param filter? AW.SimPeopleFilter
---@return AW.SimPage? result
---@return string? reason
function Client:burrows(filter) end

---@param burrow_id integer
---@param pos? AW.Position
---@return AW.SimBurrow? result
---@return string? reason
function Client:burrowInfo(burrow_id, pos) end

---@param unit_id integer
---@param filter? AW.SimPeopleFilter
---@return AW.SimRestrictions? result
---@return string? reason
function Client:unitBurrows(unit_id, filter) end

---@param unit_id integer
---@param pos? AW.Position
---@param filter? AW.SimPeopleFilter
---@return AW.SimRestrictions? result
---@return string? reason
function Client:unitRestrictions(unit_id, pos, filter) end

---@param filter? AW.SimZoneFilter
---@return AW.SimPage? result
---@return string? reason
function Client:zones(filter) end

---@param zone_id integer
---@return AW.SimZone? result
---@return string? reason
function Client:zoneInfo(zone_id) end

---@param zone_id integer
---@return AW.SimZone? result
---@return string? reason
function Client:roomInfo(zone_id) end

---@param filter? AW.SimLocationFilter
---@return AW.SimPage? result
---@return string? reason
function Client:locations(filter) end

---@param pos AW.Position
---@return AW.SimTraffic? result
---@return string? reason
function Client:trafficInfo(pos) end

---@param filter? AW.SimReportFilter
---@return AW.SimReportPage? result
---@return string? reason
function Client:announcements(filter) end

---@param filter? AW.SimReportFilter
---@return AW.SimReportPage? result
---@return string? reason
function Client:gameReports(filter) end

---@param filter? AW.SimReportFilter
---@return AW.SimReportPage? result
---@return string? reason
function Client:combatReports(filter) end

---@param unit_id integer
---@return AW.SimHealth? result
---@return string? reason
function Client:unitHealth(unit_id) end

---@param unit_id integer
---@param filter? AW.SimPeopleFilter
---@return AW.SimPage? result
---@return string? reason
function Client:unitWounds(unit_id, filter) end

---@param unit_id integer
---@param filter? AW.SimPeopleFilter
---@return AW.SimPage? result
---@return string? reason
function Client:unitBodyParts(unit_id, filter) end

---@param unit_id integer
---@return AW.SimMedical? result
---@return string? reason
function Client:unitMedicalNeeds(unit_id) end

---@param filter? AW.SimMedicalFilter
---@return AW.SimPage? result
---@return string? reason
function Client:medicalJobs(filter) end

---@param location_id integer
---@return AW.SimHospital? result
---@return string? reason
function Client:hospitalStatus(location_id) end

---Coordinates are 16x16 block indices and a tile Z level.
---@param block_x integer
---@param block_y integer
---@param z integer
---@return AW.SimBlock? result
---@return string? reason
function Client:mapBlock(block_x, block_y, z) end

---@param area AW.Area
---@param options? AW.SimMapOptions
---@return AW.SimBlockPage? result
---@return string? reason
function Client:mapBlocks(area, options) end

---@param options AW.SimLayerOptions
---@return AW.SimBlockPage? result
---@return string? reason
function Client:mapLayers(options) end

---@param job_id integer
---@return AW.SimHaul? result
---@return string? reason
function Client:haulInfo(job_id) end

---@param filter? AW.JobHistoryFilter
---@return AW.SimHaulHistory? result
---@return string? reason
function Client:haulHistory(filter) end

---@param item_id integer
---@return AW.SimHaulHistory? result
---@return string? reason
function Client:itemMovementHistory(item_id) end

---@param stockpile_id integer
---@return AW.SimFlows? result
---@return string? reason
function Client:stockpileFlows(stockpile_id) end

---@param filter? AW.JobHistoryFilter
---@return AW.SimLogistics? result
---@return string? reason
function Client:logisticsSummary(filter) end

---@return AW.SimActionCapabilities? result
---@return string? reason
function Client:actionCapabilities() end

---Each operation needs a local grant. World edits require a matching one-shot permit.
---@param permission AW.SimPermissions
---@return boolean? result
---@return string? reason
function Client:enableActions(permission) end

---@param action AW.SimAction
---@return AW.SimActionResult? result
---@return string? reason
function Client:previewAction(action) end

---@param action AW.SimRequest
---@return AW.SimActionResult? result
---@return string? reason
function Client:validateAction(action) end

---Dispatch a permitted operation. Reusing a matching request ID returns its prior result.
---@param action AW.SimRequest
---@return AW.SimActionResult|AW.WorkOrderReplay|nil result
---@return string? reason
function Client:executeAction(action) end

---@param request_id string
---@return AW.SimActionResult|AW.WorkOrderReceipt|nil result A work order lookup may lack kind, changes_world and reversible.
---@return string? reason
function Client:actionStatus(request_id) end

---Alias of createSnapshot. Omitting options selects identity, time and population.
---@param options? AW.SimSnapshotOptions
---@return AW.SimSnapshot? result
---@return string? reason
function Client:fortressSnapshot(options) end

---@return AW.SimSummary? result
---@return string? reason
function Client:fortressSummary() end

---@return AW.SimCapabilities? result
---@return string? reason
function Client:fortressCapabilities() end

---@param revision string
---@return AW.SimStatus? result
---@return string? reason
function Client:snapshotStatus(revision) end

---Starts a sampled observation. Continue by revision until done, then verify complete.
---@param options? AW.SimSnapshotOptions
---@return AW.SimSnapshot? result
---@return string? reason
function Client:createSnapshot(options) end

---Pass a completed cursor. Repeat while pending and rebuild the baseline on resync.
---@param cursor string
---@param options? AW.SimDeltaOptions
---@return AW.SimDelta? result
---@return string? reason
function Client:getChanges(cursor, options) end

---@param key string
---@param options AW.SimSnapshotOptions
---@param callback AW.SimDeltaCallback
---@return boolean? result
---@return string? reason
function Client:subscribeChanges(key, options, callback) end

---@param key string
---@return boolean? result
---@return string? reason
function Client:unsubscribeChanges(key) end

---@param revision string
---@param budget? integer
---@return AW.SimStatus? result
---@return string? reason
function Client:continueSnapshot(revision, budget) end

---@param revision string
---@return boolean? result
---@return string? reason
function Client:cancelSnapshot(revision) end

---Page up to 128 retained rows. A pending section may receive additional rows.
---@param revision string
---@param section AW.SimSectionName
---@param offset? integer
---@param limit? integer
---@return AW.SimSnapshotPage? result
---@return string? reason
function Client:snapshotPage(revision, section, offset, limit) end

---Schedule bounded steps and return the revision immediately.
---@param key string
---@param options AW.SimSnapshotOptions
---@param callback AW.SimScanCallback
---@return string? result
---@return string? reason
function Client:scanSnapshot(key, options, callback) end

---@param cursor string
---@param options? AW.SimDeltaOptions
---@return AW.SimDelta? result
---@return string? reason
function Client:mapChanges(cursor, options) end

---@param key string
---@param area AW.Area
---@param callback AW.SimDeltaCallback
---@return boolean? result
---@return string? reason
function Client:watchMapBlocks(key, area, callback) end

---@param key string
---@return boolean? result
---@return string? reason
function Client:unwatchMapBlocks(key) end

---@overload fun(self: AW.Client, key: string, callback: AW.SimReportCallback): boolean?, string?
---@param key string
---@param filter AW.SimReportFilter?
---@param callback AW.SimReportCallback
---@return boolean? result
---@return string? reason
function Client:onAnnouncement(key, filter, callback) end

---@overload fun(self: AW.Client, key: string, callback: AW.SimReportCallback): boolean?, string?
---@param key string
---@param filter AW.SimReportFilter?
---@param callback AW.SimReportCallback
---@return boolean? result
---@return string? reason
function Client:onGameReport(key, filter, callback) end

---@param key string
---@return boolean? result
---@return string? reason
function Client:offAnnouncement(key) end

---@param key string
---@return boolean? result
---@return string? reason
function Client:offGameReport(key) end

---@return AW.SimMetrics? result
---@return string? reason
function Client:simulationMetrics() end

---@return AW.SimLoad? result
---@return string? reason
function Client:worldLoadMetrics() end

---@return AW.SimScans? result
---@return string? reason
function Client:scanMetrics() end

---@return AW.SimCache? result
---@return string? reason
function Client:cacheMetrics() end

---@return AW.SimPerformance? result
---@return string? reason
function Client:performanceSnapshot() end

---Keep a bounded in-memory history until unsubscribed or the session ends.
---@param key string
---@param options AW.SimSnapshotOptions
---@return boolean? result
---@return string? reason
function Client:subscribeHistory(key, options) end

---@param key string
---@return boolean? result
---@return string? reason
function Client:unsubscribeHistory(key) end

---Return up to 64 retained samples from a zero-based offset.
---@param key string
---@param offset? integer
---@param limit? integer
---@return AW.SimHistory? result
---@return string? reason
function Client:exportHistory(key, offset, limit) end

---@return AW.SimObserver? result
---@return string? reason
function Client:observerCapabilities() end

---@class AW.Core
---@field VERSION string
---@field API integer
---@field BUFF_API integer
---@field REGISTRY_API integer
---@field UI_API integer
---@field INDUSTRY_API integer
---@field COOP_API integer
---@field INTEROP_API integer
---@field DELIVERY_API integer
---@field REMOTE_API integer
---@field MESSAGE_API integer
---@field DISCOVERY_API integer
---@field CONFLICTS_API integer
---@field IMPACT_API integer
---@field WATCH_API integer
---@field REPAIR_API integer
---@field REPAIR_PLANS_API integer
---@field SCRIPT_INFO_API integer
---@field CARGO_API integer
---@field MILITARY_API integer AW 1.51+ Check for 1 before querying capabilities
---@field CLAIM_API integer
---@field CLAIM_MANY_API integer
---@field HANDOFF_API integer
---@field AVAILABILITY_API integer
---@field SETTINGS_API integer
---@field DIAGNOSTICS_API integer
---@field PERFORMANCE_API integer
---@field WORK_API integer
---@field BEHAVIOR_API integer
---@field LIFE_API integer
---@field SOCIAL_API integer
---@field RELATIONSHIP_API integer
---@field MEMORY_API integer
---@field SPATIAL_API integer
---@field NEEDS_API integer
---@field PERSONALITY_API integer
---@field SKILLS_API integer
---@field DISPATCH_API integer
---@field TRIGGER_API integer
---@field SAMPLING_API integer
---@field INTERACTION_API integer
---@field AUDIT_API integer
---@field PLUGIN_API integer
---@field PLUGIN_CENTER_API integer
---@field STORAGE_API integer
---@field NOTIFICATION_API integer
---@field HOTKEY_API integer
---@field LOCALIZATION_API integer
---@field PANEL_API integer
---@field DEBUG_API integer
---@field WORLD_API integer
---@field INVENTORY_API integer
---@field SIMULATION_API integer AW 1.54.24+ (1)
---@field BUILDING_API integer
---@field JOB_API integer
---@field TERRAIN_API integer
---@field AGRICULTURE_API integer
---@field COMPAT_API integer
---@field HOST_API integer
---@field OBJECT_API integer
---@field RENDER_API integer
---@field INPUT_API integer
---@field HUD_API integer
---@field WINDOW_API integer
---@field ASSET_API integer
---@field ANIMATION_API integer
---@field PACK_MANAGER_API integer
---@field RESOURCE_API integer
---@field AUDIO_API integer
---@field COMPONENT_API integer
---@field LIFECYCLE_API integer
local Core = {}

---AW 1.40+ Inspect resolved manifests, actual bindings and conflicts without loading files.
---@param id? string
---@return AW.ResourceStatus
function Core.resourceStatus(id) end

---AW 1.39+ Detached bindings, availability, cache and playback counters.
---@param id? string
---@return AW.AudioStatus
function Core.audioStatus(id) end

---AW 1.38+ Detached timeline snapshots sorted by client and key.
---@param id? string
---@return AW.AnimationStatus[]
function Core.animationStatus(id) end

---AW 1.37+ Detached client bindings and shared texture accounting.
---@param id? string
---@return AW.AssetStatus
function Core.assetStatus(id) end

---AW 1.36+ Detached snapshots of registered windows, back to front.
---@param id? string
---@return AW.WindowStatus[]
function Core.windowStatus(id) end

---AW 1.35+ Inspect page layout and scroll positions in drawing order.
---@param id? string
---@return AW.HudStatus[]
function Core.hudStatus(id) end

---AW 1.34+ Snapshot of published UI regions in drawing order.
---@param id? string
---@return AW.InputStatus[]
function Core.inputStatus(id) end

---AW 1.33+ Detached layer reports in draw order.
---@param id? string
---@return AW.RenderStatus[]
function Core.renderStatus(id) end

---Declare the mod and its dependencies before the module-mode return.
---@param id string
---@param spec AW.Spec
---@return boolean
function Core.register(id, spec) end

---@param id string
---@return boolean
function Core.unregister(id) end

---@param id string
---@param range? string
---@return boolean ok
---@return string? reason
function Core.check(id, range) end

---@return table[]
function Core.diagnose() end

---AW 1.46+ Inspect DF packages on explicit request. Never use as a provider or runtime check.
---@param id? string Exact DF package ID, independent of the AW declaration.
---@return AW.DiscoveryReport
function Core.discovery(id) end

---Joint version trials for registered mods. Check REPAIR_PLANS_API == 1.
---@param candidates? table<string,string|string[]> One or more versions per provider
---@return AW.RepairPlansReport? report
---@return string? code
---@return string? id
function Core.repairPlans(candidates) end

---Read-only registered dependency advice. Check REPAIR_API == 1.
---@param candidates? table<string,string> Hypothetical versions, each tested independently
---@return AW.RepairReport? report
---@return string? code
---@return string? id
function Core.repairAdvice(candidates) end

---Read-only fortress version and dependency changes. Check WATCH_API == 1.
---@return AW.WatchReport? report
---@return string? code
function Core.compatibilityWatch() end

---AW 1.54.10 standard. Check IMPACT_API == 1. Simulate current declarations only.
---@param changes table<string,string|false> Registered IDs to stable versions or false to remove.
---@return AW.ImpactReport? report
---@return string? code
---@return string? id
function Core.updateImpact(changes) end

---Read-only cross-package findings. Check CONFLICTS_API == 1 before use.
---@param id? string Exact DF package ID.
---@return AW.ConflictReport
function Core.conflicts(id) end

---AW 1.48+ Identify a selected top-level script without loading it.
---@param id string
---@param name string
---@return AW.ScriptInfo? info
---@return string? reason
function Core.scriptInfo(id,name) end

---@param id? string
---@return table
function Core.diagnostics(id) end

---@param id? string
---@return table
function Core.audit(id) end

---@param id? string
---@return table
function Core.storage(id) end

---@param id? string
---@param filter? AW.NoticeFilter
---@return table
function Core.notifications(id, filter) end

---@param id? string
---@return table
function Core.hotkeys(id) end

---@return string
function Core.language() end

---@param tag string
---@return string
function Core.setLanguage(tag) end

---@param id? string
---@param tag? string
---@return table
function Core.languages(id, tag) end

---@param name string
---@param expected? string
---@return table
function Core.pluginStatus(name, expected) end

---@param id? string
---@return table
function Core.plugins(id) end

---@return table[]
function Core.panels() end

---AW 1.22+ Requires a loaded fortress.
---@return AW.World
function Core.world() end

---AW 1.43+ Use the stable ID as the transfer address. Requires a loaded fortress.
---@return AW.FortressIdentity? identity
---@return string? code
---@return string? explanation
function Core.fortressIdentity() end

---AW 1.23+ Inspect the current shared inventory scan without starting it.
---@return AW.Inventory
function Core.inventory() end

---AW 1.24+ Query workshops and furnaces without enabling observation.
---@return AW.BuildingStatus
function Core.buildingStatus() end

---AW 1.25+ Read active job snapshots, recent endings and potential conflicts.
---@return AW.JobStatus
function Core.jobStatus() end

---AW 1.26+ Report map size and shared area sampling statistics.
---@param pos? AW.Position
---@return AW.TerrainStatus
function Core.terrainStatus(pos) end

---AW 1.27+ Farm plots, crop counts and vegetation watches.
---@return AW.Agriculture
function Core.agriculture() end

---AW 1.30+ A detached copy of the host policies in this library build.
---@return table<AW.HostProfile, AW.HostPolicy[]>
function Core.hostProfiles() end

---AW 1.30+ File verification only. Check the host with probe before use.
---@return table<string,AW.Component>
function Core.components() end

---AW 1.30+ True in a loaded fortress.
---@return boolean
function Core.isFortressLoaded() end

---AW 1.30+ Read fortress map dimensions in tiles without touching DF objects.
---@return {x: integer, y: integer, z: integer}? size
---@return string? reason
function Core.mapSize() end

---AW 1.30+ Read current smooth-movement settings. Never changes plugin state.
---@return AW.MovementState? state
---@return string? reason
function Core.smoothMovement() end

---AW 1.28+ Read-only probe, including outside a fortress.
---@param rule AW.CapabilityRule
---@return AW.Probe
function Core.probe(rule) end

---AW 1.28+ Compare current declarations against an optional previous DFHack version.
---@param id? string
---@param previous_dfhack? string
---@return AW.CompatibilityReport
function Core.compatibility(id,previous_dfhack) end

---AW 1.29+ Inspect opted-in mods without starting them.
---@param id? string
---@return AW.LifecycleReport
function Core.lifecycle(id) end

---AW 1.29+ Stop a managed mod until explicit restart or the next fortress session.
---@param id string
---@return AW.LifecycleRow
function Core.stop(id) end

---AW 1.29+ Reset the retry budget and start with a new client if dependencies allow.
---@param id string
---@return AW.LifecycleRow
function Core.restart(id) end

---AW 1.20+ Read a copy of the debug journal, newest first.
---@param id? string
---@param opts? AW.DebugOptions
---@return AW.DebugSnapshot
function Core.debugSnapshot(id, opts) end

---@param on boolean
---@param id? string
---@return boolean
function Core.setTrace(on, id) end

---@param id? string
---@return string
function Core.debugReport(id) end

---@param page? AW.Page|string
---@param id? string
---@param section? string
---@return table
function Core.show(page, id, section) end

---Get a client for the loaded fortress. Use a unique, stable mod ID.
---@param id string
---@param api? integer
---@return AW.Client
function Core.mod(id, api) end

---Safely request a client. Handle nil before using the client.
---@param id string
---@param api? integer
---@return AW.Client? client
---@return string? reason
function Core.tryMod(id, api) end

---@return table[]
function Core.claims() end

---@param action? 'start'|'stop'|'reset'
---@return boolean active
---@return table[] rows
function Core.profile(action) end

---@param id? string
---@return table
function Core.performance(id) end

---@param owner? string
---@return table
function Core.triggerStats(owner) end

---@param owner? string
---@return table
function Core.interactions(owner) end

---@param owner? string
---@return table
function Core.dispatchStats(owner) end

---@return table
function Core.workload() end

---@return table
function Core.behavior() end

function Core.invalidateCache() end

-- Only the DFHack globals used by generated scripts.
---@type {maps: {getTileSize: fun(): integer, integer, integer}}
dfhack = {}

---@type {module: boolean}
dfhack_flags = {}

---@param message string
function qerror(message) end

---@overload fun(name: 'anvilweave'): AW.Core
---@param name string
---@return any
function reqscript(name) end
