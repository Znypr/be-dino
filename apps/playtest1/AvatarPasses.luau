-- Avatar ownership is derived from Roblox. Never trust a client or a saved paid flag.
local Passes = {}

function Passes.new(items, marketplace)
    local paid, byPass, valid = {}, {}, {}
    for _, item in items do
        if not item.paidOnly then continue end
        local id = item.passId
        paid[item.id] = true
        if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 or id > 9007199254740991 then continue end
        -- A duplicate pass is ambiguous. Disable every mapping for it.
        if byPass[id] ~= nil then byPass[id] = false else byPass[id] = item.id end
    end
    for pass, id in byPass do
        if id then valid[id] = pass end
    end
    local api = {}
    function api.paid(id)
        return paid[id] == true
    end
    function api.verify(player, id)
        local pass = valid[id]
        if not pass then return false end
        local ok, result = pcall(function()
            return marketplace:GetPassOwnershipAsync(player, pass)
        end)
        return ok and type(result) == "table" and result.Owned == true
    end
    function api.saved(owned)
        local copy = table.clone(owned)
        copy.aura = table.clone(owned.aura or {})
        for id in paid do copy.aura[id] = nil end
        return copy
    end
    function api.load(player, owned)
        local result = api.saved(owned)
        for id in valid do
            if api.verify(player, id) then result.aura[id] = true end
        end
        return result
    end
    function api.listen(grant)
        return marketplace.PromptGamePassPurchaseFinished:Connect(function(player, pass, purchased)
            local id = byPass[pass]
            if purchased and id and api.verify(player, id) then grant(player, id) end
        end)
    end
    return api
end

return Passes
