-- Run in an isolated Studio client with the AvatarAuras modules under
-- ReplicatedStorage.Optimized and a local player character.
local player = game.Players.LocalPlayer
local render = require(game.ReplicatedStorage.Optimized.Renderer)
local budget = 250

for slot = 1, 10 do
    for _, scale in {0.45, 1.17, 2.5} do
        local folder = Instance.new("Folder")
        local step = render(slot, folder, player.Character, scale)
        -- Tidal Spiral creates its wave strips on the first step.
        step(0, Vector3.zero, Vector3.zAxis)
        local count = #folder:GetDescendants()
        assert(count <= budget, string.format("Slot %d uses %d instances", slot, count))
        for frame = 1, 140 do
            local angle = frame * 0.12
            local direction = Vector3.new(math.sin(angle), 0, math.cos(angle))
            step(0.1, Vector3.new(0, 0, frame * 0.01), direction)
            assert(#folder:GetDescendants() == count, "Instance count changed in slot " .. slot)
            if frame % 30 == 0 then task.wait() end
        end
        folder:Destroy()
    end
end
return "All ten full aura renderers passed at three scales"
