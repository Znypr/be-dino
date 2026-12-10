--!strict
-- BD-1394: while a full menu is open (the shared window's cover or the Fusion menu) the HUD hides; it comes back when the menu closes.
-- Config.MenuManagerEnabled false = this script returns at once; nothing is watched. Rules: Shared/MenuManagerRules.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
if (Config :: any).MenuManagerEnabled ~= true then return end
local Rules = require(Shared:WaitForChild("MenuManagerRules"))
local Manager = require(script.Parent:WaitForChild("MenuManager"))
local MenuWatch = require(script.Parent:WaitForChild("MenuWatch"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("BeDinoUI") :: ScreenGui
local release: (() -> ())? = nil
local watch: MenuWatch.Watch? = nil
local function update()
    local w = watch
    if not w then return end
    local hide = Rules.hudHidden(true, Rules.menuOpen(w.scrimOpen(), w.fusionOpen()))
    if hide and not release then
        release = Manager.acquire(gui)
    elseif not hide and release then
        local r = release
        release = nil
        r()
    end
end
watch = MenuWatch.watch(playerGui, update)
update()
