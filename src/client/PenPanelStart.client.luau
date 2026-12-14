--!strict
-- BD-1535 (Config.PenPanelEnabled, off by default): the one-line starter of client/PenPanel (a LocalScript of its own, so Bootstrap.client,
-- which is at its size ceiling, does not grow). With the flag off this script returns on its first lines and PenPanel is never required.
-- A failing panel never breaks the rest of the client (pcall).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
if Config.PenPanelEnabled ~= true or Config.CrystalPensEnabled ~= true then return end

local ok, panel = pcall(function() return require(script.Parent:WaitForChild("PenPanel")) end)
if ok then
    local started, err = pcall(panel.start)
    if not started then warn("[Be Dino] pen panel start: " .. tostring(err)) end
else
    warn("[Be Dino] pen panel: " .. tostring(panel))
end
