--!strict
-- BD-1510: pure rules of the Studio-only QA mutation test hook (server/MutationTestHook, tools/verify_mutation_test_hook.py).
-- QA sets workspace attributes in a Studio Play session to force a mutation look on the player's dino or on the next wild spawns,
-- for the owner's context pictures (docs/270 s8). Look only: nothing here or in the hook ever writes a profile.
-- OWNER 2026-12-13 (docs/115 "Mutations stack, never replace"): a forced mutation is a layer ON TOP of the genes / pattern and the
-- modifier (shiny, stage); layer() adds fields and never clears one.
local R = {}

-- The one switch: Studio (read on the server) AND the art preview harness flag, pinned off in every release profile.
R.Switch = "ArtTestHarnessEnabled"

R.Attributes = {
    look = {mutation = "BeDinoTest_Mutation", stage = "BeDinoTest_Stage", shiny = "BeDinoTest_Shiny"},
    wild = {mutation = "BeDinoTest_WildMutation", stage = "BeDinoTest_WildStage", shiny = "BeDinoTest_WildShiny"},
}

R.Stages = {"gold", "emerald", "diamond"}

function R.allowed(isStudio: any, config: any): boolean
    return isStudio == true and type(config) == "table" and config[R.Switch] == true
end

-- get(name) -> the attribute value; kind = "look" | "wild"; mutationIds = the EventMutations ids. Junk values are ignored.
-- Returns {mutationId?, stage?, shiny?} or nil when nothing valid is set (nil = the real look).
function R.read(get: (string) -> any, kind: string, mutationIds: {string}): {[string]: any}?
    local names = R.Attributes[kind]
    if not names then return nil end
    local out: {[string]: any} = {}
    local m = get(names.mutation)
    if type(m) == "string" and table.find(mutationIds, m) then out.mutationId = m end
    local s = get(names.stage)
    if type(s) == "string" and table.find(R.Stages, s) then out.stage = s end
    if get(names.shiny) == true then out.shiny = true end
    if next(out) == nil then return nil end
    return out
end

-- The traits with the override layered on top: a new table, every existing field kept (genes untouched), only the forced fields set.
function R.layer(traits: any, override: any): any
    local out = {}
    if type(traits) == "table" then for k, v in traits do out[k] = v end end
    if type(override) ~= "table" then return out end
    if override.mutationId ~= nil then out.mutationId = override.mutationId end
    if override.stage ~= nil then out.stage = override.stage end
    if override.shiny == true then out.shiny = true end
    return out
end

-- A short key of an override, so the hook rebuilds only when it really changed ("" = no override).
function R.key(override: any): string
    if type(override) ~= "table" then return "" end
    return tostring(override.mutationId or "") .. "|" .. tostring(override.stage or "") .. "|" .. (if override.shiny == true then "shiny" else "")
end

return R
