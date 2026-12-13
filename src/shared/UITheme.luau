--!strict
local TweenService = game:GetService("TweenService")
local Vectors = require(script.Parent.IconVectors)
local EventVectors = require(script.Parent.EventIconVectors)
local Artwork = require(script.Parent.Artwork)
local IconLayout = require(script.Parent.UIIconLayout)
local TrailArtwork = require(script.Parent.TrailArtwork)
local FxUi = require(script.Parent.FxUi)
local PotionArt = require(script.Parent.PotionArt)
local Config = require(script.Parent.Config)
local UIMotion = require(script.Parent.UIMotion)
local Theme = {}
Theme.BackgroundImageId = ""
Theme.MotionEnabled = true
-- One tween per target prevents rapid input from stacking competing animations.
local tweens: {[Instance]: Tween} = setmetatable({}, {__mode="k"}) :: any
-- Stops the running Theme.animate tween of target (if any) and leaves its properties where they are.
function Theme.cancel(target: Instance)
    local previous = tweens[target]
    if previous then previous:Cancel() tweens[target] = nil end
end
function Theme.animate(target: Instance, seconds: number, goals: any, style: Enum.EasingStyle?)
    local previous = tweens[target]
    if previous then previous:Cancel() tweens[target] = nil end
    if not Theme.MotionEnabled then
        for property, value in goals do (target :: any)[property] = value end
        return
    end
    local tween = TweenService:Create(target,TweenInfo.new(seconds,style or Enum.EasingStyle.Quad,Enum.EasingDirection.Out),goals)
    tweens[target] = tween
    tween.Completed:Once(function()
        if tweens[target] == tween then tweens[target] = nil end
    end)
    tween:Play()
end
Theme.Colors = {panel=Color3.fromRGB(42,40,53),card=Color3.fromRGB(61,58,73),outline=Color3.fromRGB(13,15,20),text=Color3.new(1,1,1),accent=Color3.fromRGB(93,237,31),gold=Color3.fromRGB(255,210,43),blue=Color3.fromRGB(46,206,255),purple=Color3.fromRGB(194,86,255),red=Color3.fromRGB(247,57,48)}
-- One colour per rarity everywhere (species, potions): grey, green, blue, purple, gold, red. Index = rarity
-- rank 1..6 (Config.SpeciesRarityNames); keyed by name too for potion rarity strings.
-- OWNER 2026-12-13 ("check out common colors for rarities in roblox and use them" / "more vibrant"): the usual Roblox order, saturated:
-- Uncommon green, Rare a true blue (was cyan), Epic purple, Legendary orange-gold, Mythic red. Common keeps its grey.
Theme.RarityColors = {Color3.fromRGB(128,142,158),Color3.fromRGB(63,214,25),Color3.fromRGB(31,139,255),Color3.fromRGB(166,59,255),Color3.fromRGB(255,184,0),Color3.fromRGB(255,42,42)}
for index, name in {"Common","Uncommon","Rare","Epic","Legendary","Mythic"} do Theme.RarityColors[name] = Theme.RarityColors[index] end
-- BD-1413: the two-tone fill of a rarity WORD on a tag (UIGradient, bright top -> deep bottom; same hue as RarityColors). Secret has no
-- colour fill: black letters with a white outline (the usual Roblox "Secret" look).
Theme.RarityGradients = {
    Common = {Color3.fromRGB(230,232,236), Color3.fromRGB(158,164,174)}, Uncommon = {Color3.fromRGB(125,255,58), Color3.fromRGB(31,194,10)},
    Rare = {Color3.fromRGB(63,184,255), Color3.fromRGB(10,92,255)}, Epic = {Color3.fromRGB(210,102,255), Color3.fromRGB(138,18,255)},
    Legendary = {Color3.fromRGB(255,232,26), Color3.fromRGB(255,154,0)}, Mythic = {Color3.fromRGB(255,74,58), Color3.fromRGB(224,0,0)},
}
Theme.ImageIds = table.clone(require(script.Parent.UIIconAssets))
-- Pending owner icons (docs/120): AssetSlots.Images, "" until bound with tools/bind_assets.py. Empty ids are skipped, so every reader keeps its native fallback.
for name, id in require(script.Parent.AssetSlots).Images do if id ~= "" and Theme.ImageIds[name] == nil then Theme.ImageIds[name] = id end end
Theme.TextStyle = require(script.Parent.TextStyle) -- BD-390: readable text (light fill + dark stroke 2..3), use Theme.TextStyle.apply(label)
-- BD-1177 (docs/228 board 1, docs/230): the "Toybox" skin. Flag off (the default): Theme.Toybox is nil, Shared/ToyboxSkin is never loaded and
-- nothing below changes. Flag on: buttons get the gloss pictures (Theme.decorate), the menu window its stud body, glossy header and red X
-- (ModalCompact and FusionMenu ask Theme.Toybox), and outlined text is 3..4 px thick. Pictures whose ids are not bound keep today's look.
Theme.Toybox = if (Config :: any).ToyboxUIEnabled == true then require(script.Parent.ToyboxSkin) else nil
if Theme.Toybox then Theme.TextStyle.SkinThickness = Theme.Toybox.Kit.stroke end
function Theme.imageContent(_id: string): Content? return nil end
function Theme.decorate(object: GuiObject, radius: number)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0,radius)
    corner.Parent = object
    local border = Instance.new("UIStroke")
    border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    border.Color, border.Thickness, border.Parent = Theme.Colors.outline,3,object
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new(Color3.new(1,1,1),Color3.fromRGB(157,168,185))
    gradient.Rotation, gradient.Parent = 90,object
    if object:IsA("TextButton") then
        object.Font, object.TextStrokeColor3, object.TextStrokeTransparency = Enum.Font.FredokaOne,Theme.Colors.outline,0
        local scale = Instance.new("UIScale")
        scale.Parent = object
        local hovered, pressed = false, false
        local function animate(value: number)
            Theme.animate(scale,.09,{Scale=(if Theme.MotionEnabled then value else 1)*(object:GetAttribute("UIScaleBase") or 1)})
            Theme.animate(border,.09,{Color=if hovered or pressed then Theme.Colors.gold else Theme.Colors.outline})
        end
        -- BD-1182 (docs/228 board 6, docs/229): with Config.MotionPresetsEnabled a press sinks the button 5 px in 80 ms (no shrink) and the
        -- release pops it to 103%, then back to rest. Numbers and the Reduce Motion rule: Shared/UIMotion. The sink is a NumberValue whose
        -- change is ADDED to the button's Position, so a layout pass that moves the button meanwhile is never undone. Flag off: none of this runs.
        local presets = (Config :: any).MotionPresetsEnabled == true
        local sink: NumberValue? = nil
        local sunk, popSerial = 0, 0
        local function sinkTo(pixels: number, seconds: number)
            if sink == nil then
                if pixels == 0 then return end
                local value = Instance.new("NumberValue")
                value.Name = "PressSink"
                value.Changed:Connect(function(now: number)
                    object.Position += UDim2.fromOffset(0, now - sunk)
                    sunk = now
                end)
                value.Parent = object
                sink = value
            end
            Theme.animate(sink :: NumberValue, seconds, {Value = pixels})
        end
        local function pressDown()
            local plan = UIMotion.press(not Theme.MotionEnabled)
            popSerial += 1
            sinkTo(plan.sink, plan.seconds)
            animate(1)
        end
        local function pressUp(rest: number)
            local plan = UIMotion.release(not Theme.MotionEnabled)
            popSerial += 1
            local serial = popSerial
            sinkTo(0, plan.popSeconds)
            if plan.popSeconds <= 0 then animate(rest) return end
            Theme.animate(scale, plan.popSeconds, {Scale = plan.pop * (object:GetAttribute("UIScaleBase") or 1)})
            Theme.animate(border, .09, {Color = if hovered then Theme.Colors.gold else Theme.Colors.outline})
            task.delay(plan.popSeconds, function()
                if popSerial == serial and not pressed and object.Parent then
                    Theme.animate(scale, plan.settleSeconds, {Scale = rest * (object:GetAttribute("UIScaleBase") or 1)})
                end
            end)
        end
        local function pressLost()
            popSerial += 1
            sinkTo(0, UIMotion.press(not Theme.MotionEnabled).seconds)
        end
        object.MouseEnter:Connect(function() hovered=true animate(if pressed then .96 else 1.035) end)
        object.MouseLeave:Connect(function() hovered=false pressed=false animate(1) if presets then pressLost() end end)
        object.SelectionGained:Connect(function() hovered=true animate(1.035) end)
        object.SelectionLost:Connect(function() hovered=false pressed=false animate(1) if presets then pressLost() end end)
        object.InputBegan:Connect(function(input)
            if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch or input.KeyCode==Enum.KeyCode.ButtonA then
                pressed=true
                if presets then pressDown() else animate(.96) end
            end
        end)
        object.InputEnded:Connect(function(input)
            if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch or input.KeyCode==Enum.KeyCode.ButtonA then
                local wasPressed=pressed
                pressed=false
                local rest=if hovered and input.UserInputType~=Enum.UserInputType.Touch then 1.035 else 1
                if presets and wasPressed then pressUp(rest) else animate(rest) end
            end
        end)
        object.Destroying:Connect(function()
            local tween=tweens[scale]
            if tween then tween:Cancel() tweens[scale]=nil end
            local strokeTween=tweens[border]
            if strokeTween then strokeTween:Cancel() tweens[border]=nil end
            if sink then Theme.cancel(sink :: NumberValue) end
        end)
        if Theme.Toybox then Theme.Toybox.button(object, border) end -- BD-1177: the gloss button picture
    end
end
function Theme.texture(parent: GuiObject, width: number, height: number)
    local pattern = Instance.new("Frame")
    pattern.Name,pattern.Size,pattern.BackgroundTransparency,pattern.ClipsDescendants = "FossilTexture",UDim2.fromScale(1,1),1,true
    pattern.ZIndex,pattern.Parent = parent.ZIndex,parent
    -- Bound decoration cost on large panels instead of creating hundreds of studs.
    local step=math.max(24,math.ceil(math.sqrt(width*height/100)))
    for x=8,width,step do for y=8,height,step do
        local stud = Instance.new("Frame")
        stud.Position,stud.Size = UDim2.fromOffset(x,y),UDim2.fromOffset(7,7)
        stud.BackgroundColor3,stud.BackgroundTransparency,stud.BorderSizePixel = Color3.new(1,1,1),.95,0
        stud.ZIndex,stud.Parent = parent.ZIndex,pattern
        local edge = Instance.new("UIStroke")
        edge.Color,edge.Transparency,edge.Thickness,edge.Parent = Color3.new(0,0,0),.85,1,stud
    end end
end
-- Original scalable graphics render sharply at any card size; uploaded original PNGs override them.
local function nativeIcon(parent: GuiObject,id: string): Frame?
    local uploaded = Theme.ImageIds[id]
    if uploaded and uploaded ~= "" then
        local root = Instance.new("Frame")
        root.Name,root.BackgroundTransparency,root.Size = "Art_"..id,1,UDim2.fromOffset(42,42)
        root.Position,root.ZIndex,root.Parent = UDim2.fromOffset(8,5),parent.ZIndex+1,parent
        local image = Instance.new("ImageLabel")
        image.Name,image.ScaleType = id,Enum.ScaleType.Fit
        local imageScale = IconLayout[id] or 1
        image.AnchorPoint,image.Position = Vector2.new(.5,.5),UDim2.fromScale(.5,.5)
        image.Image,image.Size,image.BackgroundTransparency,image.ZIndex,image.Parent = uploaded,UDim2.fromScale(imageScale,imageScale),1,root.ZIndex,root
        return root
    end
    if id=="amber" then
        local root=Instance.new("Frame")
        root.Name,root.BackgroundTransparency,root.Size="Art_amber",1,UDim2.fromOffset(42,42)
        root.Position,root.ZIndex,root.Parent=UDim2.fromOffset(8,5),parent.ZIndex+1,parent
        -- Reuse the original crystal model at full geometry quality without upload IDs.
        local preview=require(script.Parent.ModelPreview).add(root,"amber")
        preview.Size=UDim2.fromScale(1,1)
        return root
    end
    if id=="egg_nest" or id=="egg_nest_single" then -- Fallback only (docs/72, BD-094): used when the uploaded id (egg-nest-v1.png / egg-nest-single-v1.png, UIIconAssets) is empty; the bound image is handled by nativeIcon above
        local root=Instance.new("Frame")
        root.Name,root.BackgroundTransparency,root.Size="Art_"..id,1,UDim2.fromOffset(42,42)
        root.Position,root.ZIndex,root.Parent=UDim2.fromOffset(8,5),parent.ZIndex+1,parent
        local function blob(color: Color3,x: number,y: number,w: number,h: number)
            local f=Instance.new("Frame")
            f.BorderSizePixel,f.BackgroundColor3=0,color
            f.Position,f.Size,f.ZIndex,f.Parent=UDim2.fromScale(x,y),UDim2.fromScale(w,h),root.ZIndex,root
            local c=Instance.new("UICorner") c.CornerRadius=UDim.new(.5,0) c.Parent=f
        end
        blob(Color3.fromRGB(126,88,52),0,.5,1,.42)
        blob(Color3.fromRGB(240,228,196),.3,0,.4,.66)
        blob(Color3.fromRGB(96,64,36),0,.66,1,.2)
        return root
    end
    local data = EventVectors[id] or Vectors[id]
    if not data then return nil end
    local root = Instance.new("Frame")
    root.Name,root.BackgroundTransparency,root.Size = "Art_"..id,1,UDim2.fromOffset(42,42)
    root.Position,root.ZIndex,root.Parent = UDim2.fromOffset(8,5),parent.ZIndex+1,parent
    for _,shape in data do
        local part=Instance.new("Frame")
        part.BorderSizePixel=0
        part.Position=UDim2.fromScale(shape.x/100,shape.y/100)
        part.Size=UDim2.fromScale(shape.w/100,shape.h/100)
        part.Rotation=shape.rotation
        part.BackgroundColor3=Color3.fromHex(shape.color:sub(2))
        part.ZIndex,part.Parent=root.ZIndex,root
        if shape.color~="#142035" then
            local sheen=Instance.new("UIGradient")
            sheen.Color=ColorSequence.new(Color3.new(1,1,1),Color3.fromRGB(184,195,214))
            sheen.Rotation,sheen.Parent=90,part
        end
        if shape.radius>0 then
            local round=Instance.new("UICorner")
            round.CornerRadius=UDim.new(shape.radius/math.min(shape.w,shape.h),0)
            round.Parent=part
        end
    end
    return root
end
function Theme.icon(parent: GuiObject,id: string): Frame?
    local trail=string.match(id,"^trail_(%w+)$")
    if trail then
        local art=TrailArtwork.build(parent,trail)
        if art then FxUi.decorateIcon(art,id,not Theme.MotionEnabled) end -- docs/93: animated preview, static ribbon under it
        return art
    end
    PotionArt.ReduceMotion=not Theme.MotionEnabled -- BD-214: 3D potion models spin slowly, still under Reduce Motion
    local icon=Artwork.build(parent,id,nativeIcon) or nativeIcon(parent,id)
    if icon and string.sub(id,1,5)=="aura_" then FxUi.decorateIcon(icon,id,not Theme.MotionEnabled) end
    return icon
end
return Theme
