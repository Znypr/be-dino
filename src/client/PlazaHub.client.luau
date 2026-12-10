--!strict
-- BD-1221 (Config.PlazaHubEnabled, Shared/PlazaHubLayout): walk-up prompts at the four plaza stalls. A press goes through the rail's own
-- path: HubTravelClient.press(screen, true) first (so a run keeps its "At home" rule, BD-1105 / docs/104 s7.7, exactly like the rail),
-- then HubTravelClient.openScreen(screen) when the rail would open the screen. Client presentation only: nothing is sent or stored here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("PlazaHubLayout"))
if not Layout.enabled(Config) then return end
local SignCopy = require(Shared:WaitForChild("HubSignCopy"))
local Travel = require(script.Parent:WaitForChild("HubTravelClient"))
local TravelRules = require(Shared:WaitForChild("HubTravelClientRules"))
local player = game:GetService("Players").LocalPlayer
local prompts: {[ProximityPrompt]: string} = {}
local native = Config.NativePromptsEnabled == true -- BD-1400: Roblox's own prompt look, key E (gamepad X)

-- LEAD 2026-11-16 (option A): home-only stalls say "Open at HOME" in a run (the HOME button), POTIONS says "Open".
local function refresh()
    local character = player.Character
    local state = if character then character:GetAttribute("RunState") else nil
    for prompt, screen in prompts do
        local homeOnly = TravelRules.dimmed(screen, Config.CaveHub, state)
        -- BD-1400: the native card keeps its stall verb ("Hatch", "Shop") and only says "Open at HOME" when the stall is closed in a run.
        local station = prompt.Parent and prompt.Parent:GetAttribute("PlazaStation")
        prompt.ActionText = if native and not homeOnly then SignCopy.nativeAction(station) else Layout.promptText(homeOnly)
    end
end

local function attach(anchor: Instance)
    if not anchor:IsA("BasePart") or anchor:FindFirstChild("PlazaOpen") then return end
    local station, screen = anchor:GetAttribute("PlazaStation"), anchor:GetAttribute("PlazaScreen")
    if typeof(station) ~= "string" or typeof(screen) ~= "string" then return end
    local prompt = Instance.new("ProximityPrompt")
    -- BD-1248: with the shop buildings the signboard is the ONE label of a shop, so the prompt shows no object name (PlazaOneLabel)
    prompt.Name, prompt.ActionText = "PlazaOpen", "Open"
    prompt.ObjectText = if anchor:GetAttribute("PlazaOneLabel") == true then "" else SignCopy.sign(station) or ""
    prompt.KeyboardKeyCode, prompt.GamepadKeyCode = Enum.KeyCode[Layout.PromptKey], Enum.KeyCode[Layout.PromptGamepad]
    prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 0, Layout.PromptDistance, false
    if native then
        prompt.Style = Enum.ProximityPromptStyle.Default
        prompt.KeyboardKeyCode, prompt.GamepadKeyCode = Enum.KeyCode.E, Enum.KeyCode.ButtonX
        prompt.ObjectText = SignCopy.nativeObject(station)
    end
    prompt.Triggered:Connect(function()
        if Travel.press(screen, true) then return end -- blocked ("At home" in a run) or travelling: the rail's own answer
        Travel.openScreen(screen)
    end)
    prompts[prompt] = screen
    prompt.Parent = anchor
    refresh()
end
local function watch(character: Model)
    character:GetAttributeChangedSignal("RunState"):Connect(refresh)
    refresh()
end
if player.Character then watch(player.Character) end
player.CharacterAdded:Connect(watch)

local arena = workspace:WaitForChild("BeDinoArena")
local folder = arena:WaitForChild("PlazaHub", 60)
if not folder then return end
for _, d in folder:GetDescendants() do if d.Name == "PlazaPrompt" then attach(d) end end
folder.DescendantAdded:Connect(function(d) if d.Name == "PlazaPrompt" then task.defer(attach, d) end end)
