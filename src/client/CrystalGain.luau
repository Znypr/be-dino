--!strict
-- BD-1475 (Studio 2026-12-11): the top toast read "+1000050 Crystals", the whole balance, not the gain. The first snapshot after join sets the balance
-- and is never a "gain". The snapshot can arrive before the profile loads (Crystals 0), so the baseline is only taken once ProfileRevision is there
-- (the same sync that fills Crystals sets it). observe(amount) returns the real gain since the last call (0 for the first sync, negative when spent).
local CrystalGain = {}

type State = {get: (string) -> any, onChanged: (string, (any) -> ()) -> any}

function CrystalGain.new(state: State, startAmount: number)
    local function synced(): boolean return state.get("ProfileRevision") ~= nil end
    local baselined = synced()
    local last = startAmount
    local self = {}
    state.onChanged("ProfileRevision", function() if not baselined and synced() then baselined = true end end) -- Crystals came a message before it
    function self.observe(amount: number): number
        local delta = amount - last
        last = amount
        if not baselined then
            if synced() then baselined = true end
            return 0
        end
        return delta
    end
    return self
end

return CrystalGain
