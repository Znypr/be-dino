-- HUD layout gate, live dump (tools/verify_hud_layout.py, docs/267 "HUD layout gate"). Run in Studio PLAY, Client datamodel (execute_luau),
-- with the Device Simulator on the size to check (667x375 phone, 1280x720 desktop). Returns ONE JSON string: save it as
-- build/qa-<date>/hud-<w>x<h>-<state>.json and run `python tools/verify_hud_layout.py <file>`.
--
-- What counts as a HUD piece: every visible GuiObject in PlayerGui that carries the attribute HudRole, plus every visible top-level piece of
-- an enabled ScreenGui (a child of the ScreenGui, or of a full-screen transparent holder) that draws something. A piece's rect is the box
-- around what it actually draws (an empty transparent holder draws nothing and is skipped). Pieces without HudRole get their role from the
-- name map in verify_hud_layout.py; an unknown role is a failure there (R7), so new HUD pieces must set HudRole.
-- Roblox's own touch controls (TouchGui: jump button, thumbstick) are reported as zones, never as pieces.
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui")
local cam = workspace.CurrentCamera
local vw, vh = cam.ViewportSize.X, cam.ViewportSize.Y
local inset = GuiService:GetGuiInset()

local SKIP_GUIS = {StartupUI = true, Freecam = true, TouchGui = true}

local function shown(o: Instance): boolean
	local p: Instance? = o
	while p and p ~= gui do
		if p:IsA("GuiObject") and not (p :: GuiObject).Visible then return false end
		if p:IsA("LayerCollector") and not (p :: LayerCollector).Enabled then return false end
		p = p.Parent
	end
	return true
end

-- does this object itself put pixels on the screen?
local function draws(o: GuiObject): boolean
	if o.AbsoluteSize.X < 1 or o.AbsoluteSize.Y < 1 then return false end
	if o:IsA("CanvasGroup") and (o :: CanvasGroup).GroupTransparency >= 0.99 then return false end
	if o.BackgroundTransparency < 0.99 then return true end
	if (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")) then
		local t = o :: TextLabel
		if t.TextTransparency < 0.99 and t.ContentText ~= "" then return true end
	end
	if (o:IsA("ImageLabel") or o:IsA("ImageButton")) then
		local im = o :: ImageLabel
		if im.ImageTransparency < 0.99 and im.Image ~= "" then return true end
	end
	if o:IsA("ViewportFrame") then return true end
	return false
end

local function canvasOf(sg: ScreenGui): (number, number)
	-- top-left of the canvas in viewport pixels (IgnoreGuiInset=false gives a canvas below the top bar)
	if sg.IgnoreGuiInset or sg.ScreenInsets == Enum.ScreenInsets.None then return 0, 0 end
	return inset.X, inset.Y
end

local function fullScreen(o: GuiObject): boolean
	return o.AbsoluteSize.X >= vw * 0.9 and o.AbsoluteSize.Y >= (vh - inset.Y) * 0.8
end

local pieces = {}
local modal = false

local function textOf(o: Instance): string?
	if o:IsA("TextLabel") or o:IsA("TextButton") then
		local t = (o :: TextLabel).ContentText
		if t ~= "" then return t end
	end
	for _, d in o:GetDescendants() do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and shown(d) and (d :: TextLabel).ContentText ~= "" then return (d :: TextLabel).ContentText end
	end
	return nil
end

local function add(o: GuiObject, sg: ScreenGui)
	-- the box around everything this piece draws
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	local function grow(g: GuiObject)
		local a, s = g.AbsolutePosition, g.AbsoluteSize
		if (g:IsA("TextLabel") or g:IsA("TextButton")) and g.BackgroundTransparency >= 0.99 then
			-- BD-1520: a text with no background draws only its glyphs: measure TextBounds, placed by its alignment, not the label's
			-- box (a "Shop" word box 3 px taller than its plate made the left stack's gaps look uneven)
			local t = g :: TextLabel
			local tb = Vector2.new(math.min(t.TextBounds.X, s.X), math.min(t.TextBounds.Y, s.Y))
			local fx = if t.TextXAlignment == Enum.TextXAlignment.Left then 0 elseif t.TextXAlignment == Enum.TextXAlignment.Right then 1 else 0.5
			local fy = if t.TextYAlignment == Enum.TextYAlignment.Top then 0 elseif t.TextYAlignment == Enum.TextYAlignment.Bottom then 1 else 0.5
			a, s = Vector2.new(a.X + (s.X - tb.X) * fx, a.Y + (s.Y - tb.Y) * fy), tb
		end
		x0, y0 = math.min(x0, a.X), math.min(y0, a.Y)
		x1, y1 = math.max(x1, a.X + s.X), math.max(y1, a.Y + s.Y)
	end
	if draws(o) then grow(o) end
	for _, d in o:GetDescendants() do
		if d:IsA("GuiObject") and shown(d) and draws(d) then grow(d) end
	end
	if x0 == math.huge then return end
	local cx, cy = canvasOf(sg)
	if x1 + cx <= 0 or y1 + cy <= 0 or x0 + cx >= vw or y0 + cy >= vh then return end -- parked off the screen (x = -2000): not shown
	local path = {}
	local p: Instance? = o
	while p and p ~= gui do table.insert(path, 1, p.Name) p = p.Parent end
	local childNames = {}
	for _, c in o:GetChildren() do
		if c:IsA("GuiObject") and shown(c) then table.insert(childNames, c.Name) end
		if #childNames >= 6 then break end
	end
	table.insert(pieces, {
		path = table.concat(path, "/"),
		name = o.Name,
		class = o.ClassName,
		role = o:GetAttribute("HudRole"),
		dest = o:GetAttribute("Destination"), -- PhoneHud tiles: auras (Shop), collection (Index), eggs, settings, potions, fusion, home
		button = o:IsA("GuiButton"),
		-- the tap area of a button is its own box (a small drawn "+" may sit in a 44 px tap area)
		hit = if o:IsA("GuiButton") then {o.AbsolutePosition.X + cx, o.AbsolutePosition.Y + cy, o.AbsoluteSize.X, o.AbsoluteSize.Y} else nil,
		text = textOf(o),
		children = childNames,
		gui = sg.Name,
		displayOrder = sg.DisplayOrder,
		z = o.ZIndex,
		-- viewport pixels (the top bar is y 0 .. inset)
		rect = {x0 + cx, y0 + cy, x1 - x0, y1 - y0},
	})
end

local function walk(holder: Instance, sg: ScreenGui, depth: number)
	for _, o in holder:GetChildren() do
		if o:IsA("GuiObject") and shown(o) then
			if o:GetAttribute("HudRole") ~= nil then
				add(o, sg)
			elseif fullScreen(o) then
				if draws(o) and o.BackgroundTransparency < 0.9 then modal = true end -- a scrim / cover: a modal is open
				if depth < 3 then walk(o, sg, depth + 1) end
			else
				-- tagged descendants of an untagged piece are reported on their own too
				local tagged = false
				for _, d in o:GetDescendants() do
					if d:IsA("GuiObject") and d:GetAttribute("HudRole") ~= nil and shown(d) then tagged = true add(d, sg) end
				end
				if not tagged then add(o, sg) end
			end
		end
	end
end

for _, sg in gui:GetChildren() do
	if sg:IsA("ScreenGui") and sg.Enabled and not SKIP_GUIS[sg.Name] then walk(sg, sg, 0) end
end

-- Roblox's touch controls as zones
local zones = {}
local touchGui = gui:FindFirstChild("TouchGui")
if touchGui and touchGui:IsA("ScreenGui") and touchGui.Enabled then
	local cx, cy = canvasOf(touchGui)
	local jump = touchGui:FindFirstChild("JumpButton", true)
	if jump and jump:IsA("GuiObject") and shown(jump) then
		zones.jump = {jump.AbsolutePosition.X + cx, jump.AbsolutePosition.Y + cy, jump.AbsoluteSize.X, jump.AbsoluteSize.Y}
	end
	local stick = touchGui:FindFirstChild("DynamicThumbstickFrame", true) or touchGui:FindFirstChild("ThumbstickFrame", true)
	if stick and stick:IsA("GuiObject") and shown(stick) then
		-- BD-1520: the dynamic thumbstick frame is a large touch area, not a drawing. Use the ring Roblox actually draws at rest
		-- (ThumbstickStart; a classic ThumbstickFrame is itself the ring), padded by 10 % a side for the knob's travel: the same
		-- zone the offline twin uses (HudV3Rules thumbZone = PhoneHudLayout.thumbGuess + 2u), so live and twin agree.
		local ring = stick:FindFirstChild("ThumbstickStart", true)
		local r: GuiObject = if ring and ring:IsA("GuiObject") and ring.AbsoluteSize.X > 0 then ring :: GuiObject else stick :: GuiObject
		if r == stick and stick.Name == "DynamicThumbstickFrame" then
			-- no ring drawn yet: the old guess, the left 25 % x bottom 45 % of the canvas
			zones.thumbstick = {0, inset.Y + (vh - inset.Y) * 0.55, vw * 0.25, (vh - inset.Y) * 0.45}
		else
			local pad = r.AbsoluteSize.X * 0.1
			zones.thumbstick = {r.AbsolutePosition.X + cx - pad, r.AbsolutePosition.Y + cy - pad, r.AbsoluteSize.X + 2 * pad, r.AbsoluteSize.Y + 2 * pad}
		end
	end
end
-- Roblox's top-left buttons (menu, chat) live in the top bar: y 0 .. inset.Y, x 0 .. about 3 buttons
zones.robloxTopLeft = {0, 0, math.max(inset.X, 0) + 3 * 48, inset.Y}

local state = player:GetAttribute("Location")
return HttpService:JSONEncode({
	viewport = {vw, vh},
	inset = {inset.X, inset.Y},
	-- the Device Simulator phone keeps KeyboardEnabled in Studio, so TouchEnabled alone decides "phone"
	touch = UserInputService.TouchEnabled,
	location = state,
	modal = modal,
	menuOpen = player:GetAttribute("MenuOpen"),
	zones = zones,
	pieces = pieces,
})
