--!strict
-- BD-225 spike: low-poly generated base dinos (flag Config.LowPolyDinos, OFF by default). The server loader
-- (src/server/LowPolyDinoLoader.luau) puts the published Models into ReplicatedStorage.LowPolyDinoModels; clients clone from there.
-- clone() returns nil when the flag is off, the species is unmapped or the model did not load, so callers keep the current visual.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(script.Parent.Config)
local Assets = require(script.Parent.LowPolyDinoAssets)
local Genetics = require(script.Parent.EggGenetics)
local Texture = require(script.Parent.LowPolyTexture)
local Pose = require(script.Parent.LowPolyPose)
local Tier = require(script.Parent.LowPolyTier)
local MutationLook = require(script.Parent.MutationLook)
local Recolor = require(script.Parent.LowPolyRecolor)
local GoldTextures = require(script.Parent.GoldTextures)
local PhoneTextures = require(script.Parent.PhoneDinoTextures)
local GoldReflectance = 0.12 -- BD-1424: baked gold is SmoothPlastic with this much reflectance, no Metal shell
local Ready = require(script.Parent.LowPolyReady)
local LowPoly = {}
LowPoly.FolderName = "LowPolyDinoModels"

function LowPoly.enabled(): boolean
    return (Config :: any).LowPolyDinos == true
end
-- BD-1445 (OWNER 2026-12-10: "i want the new compy to be the new main model, instead of the old one, and we retire the old one fully"):
-- species listed here show their low-poly model even while Config.LowPolyDinos is OFF (the default line). Their legacy mesh is retired.
-- Every other species keeps exactly the flag rule above.
LowPoly.AlwaysOn = {compy = true} :: {[string]: boolean}
function LowPoly.has(speciesId: string): boolean
    return Assets[speciesId] ~= nil and (LowPoly.enabled() or LowPoly.AlwaysOn[speciesId] == true)
end
-- true when any low-poly model can be on screen (the flag, or an AlwaysOn species): the loader, animator and self-heal run then.
function LowPoly.active(): boolean
    return LowPoly.enabled() or next(LowPoly.AlwaysOn) ~= nil
end
-- Generated part names look like `"left arm"_geom`; classification lives in the pure LowPolyPose.roleOf (offline-tested per species).
function LowPoly.roleOf(name: string): string?
    return Pose.roleOf(name)
end
local function template(speciesId: string): Model?
    local folder = ReplicatedStorage:FindFirstChild(LowPoly.FolderName)
    local item = if folder then folder:FindFirstChild(speciesId) else nil
    return if item and item:IsA("Model") then item else nil
end
-- BD-381: true while the template of a mapped species has not replicated yet and the server loader is still running. Callers that
-- would otherwise fall back to the legacy model (previews) wait instead; the character visual self-heals through ResourceVisuals.
local startedAt = os.clock()
function LowPoly.pending(speciesId: string): boolean
    if not LowPoly.has(speciesId) then return false end
    return Ready.pending(true, true, template(speciesId) ~= nil, workspace:GetAttribute("LowPolyDinosLoaded") ~= nil, os.clock() - startedAt)
end
-- Fires `callback` once when `pending` turns false (template arrived, loader done or timeout). Returns immediately when not pending.
function LowPoly.whenReady(speciesId: string, callback: () -> ())
    if not LowPoly.pending(speciesId) then callback() return end
    task.spawn(function()
        while LowPoly.pending(speciesId) do task.wait(0.25) end
        callback()
    end)
end
-- Template geometry of one part (unscaled, unposed) for the 3D pattern bake: mesh id, CFrame relative to the model centre,
-- mesh->part scale and 1 / the longest model side. nil when the template is gone (the bake then uses the UV-space pattern).
local geomCache: {[string]: any} = {}
function LowPoly.geometry(speciesId: string, partName: string): any?
    local key = speciesId .. "/" .. partName
    if geomCache[key] ~= nil then return geomCache[key] or nil end
    local source = template(speciesId)
    local part = if source then source:FindFirstChild(partName) else nil
    if not source or not part or not part:IsA("MeshPart") then return nil end
    local box, size = source:GetBoundingBox()
    local ms = part.MeshSize
    local scale = Vector3.new(part.Size.X / math.max(ms.X, 1e-6), part.Size.Y / math.max(ms.Y, 1e-6), part.Size.Z / math.max(ms.Z, 1e-6))
    local geom = {meshId = part.MeshId, cframe = box:ToObjectSpace(part.CFrame), scale = scale, norm = 1 / math.max(size.X, size.Y, size.Z, 1e-6)}
    geomCache[key] = geom
    return geom
end
-- Gene colours AND patterns (docs/87 low-poly language: matte, solid black eyes, cream belly). The model's own texture is KEPT, so
-- eyes/belly never disappear: it is shown immediately (tinted by MeshPart.Color as the cheap fallback), then each part's texture is
-- swapped for a bake (LowPolyTexture: LowPolyRecolor colours + LowPolyPattern procedural mask in the part's own UV space + LowPolyTier
-- additive tint) that only touches body-colour pixels. Blank pattern = the blended gene colour; any other pattern = primary colour
-- with the secondary colour in the pattern regions, the share following genes.blend. Fused tier (LPTier attribute, "gold" /
-- "emerald" / "diamond") adds the tier tint, Metal/Glass + reflectance on body-colour parts and one soft sparkle; base stays matte.
local genesOf = setmetatable({} :: {[Instance]: any}, {__mode = "k"})
LowPoly.Far = 160 -- studs: beyond this a world dino keeps the cheap tint (BD-203 LOD rule)
local function motionEnabled(): boolean
    if not game:GetService("RunService"):IsClient() then return true end
    local ok, theme = pcall(function() return require(script.Parent.UITheme) end)
    return not ok or theme.MotionEnabled ~= false
end
-- BD-308: sparkle sized and rated with the dino (a T-Rex gets bigger, more frequent sparks than a Compy), none under Reduce Motion
-- (Calm motion): the tier then reads by its tint, baked sheen and material alone (nothing moves).
local function sparkle(container: Instance, body: BasePart?, entry: any?)
    local old = container:FindFirstChild("LPTierSparkle", true)
    if old then old:Destroy() end
    if not entry or not body or entry.sparkleRate <= 0 or not motionEnabled() then return end
    local Effects = require(script.Parent.EffectAssets)
    local longest = 6 -- a Compy is about 6 studs long after LowPolyDinoAssets.scale, a T-Rex about 12
    if container:IsA("Model") then local _, size = container:GetBoundingBox() longest = math.max(size.X, size.Y, size.Z, 1) end
    local k = math.clamp(longest / 6, 0.7, 2)
    local emitter = Instance.new("ParticleEmitter")
    emitter.Name = "LPTierSparkle"
    emitter.Texture = Effects.resolve("sparkSheet")
    if Effects.isSheet("sparkSheet") then
        emitter.FlipbookLayout, emitter.FlipbookMode = Enum.ParticleFlipbookLayout.Grid4x4, Enum.ParticleFlipbookMode.OneShot
    end
    emitter.Color = ColorSequence.new(Color3.fromRGB(entry.sparkle[1], entry.sparkle[2], entry.sparkle[3]))
    emitter.LightEmission, emitter.LightInfluence = 0.6, 0.3
    emitter.Rate, emitter.Lifetime = entry.sparkleRate * k, NumberRange.new(0.8, 1.2)
    emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.55 * k), NumberSequenceKeypoint.new(1, 0)})
    emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.2), NumberSequenceKeypoint.new(1, 1)})
    emitter.Speed, emitter.SpreadAngle, emitter.Rotation = NumberRange.new(0.2, 0.5), Vector2.new(180, 180), NumberRange.new(0, 360)
    emitter.Parent = body
end
-- Fallback (bake denied / cache full / far away): the model's OWN texture stays (eyes, belly, claws intact, species colour). A plain
-- MeshPart.Color is ignored on a textured MeshPart in Studio, so no tint is applied (docs/105: option 'keep the original texture').
-- One part's bake (body/head 256 px, other parts 128 px; BD-306): texture on success, the cheap tint when denied / full / failed.
local function partBake(container: Instance, species: string, part: MeshPart, textureId: string, role: string, spec: Texture.Spec, key: string)
    part:SetAttribute("LPLod", "baking")
    local geom = LowPoly.geometry(species, part.Name)
    local content = Texture.acquire(part, textureId, species, spec, geom, Texture.sizeFor(role), function() return part.Parent ~= nil and container:GetAttribute("LPLookKey") == key end)
    if not part.Parent or container:GetAttribute("LPLookKey") ~= key then return end
    if content then part.TextureContent, part.Color = content, Color3.new(1, 1, 1) part:SetAttribute("LPLod", "texture")
    else part.TextureID = textureId part.Color = Color3.new(1, 1, 1) part:SetAttribute("LPLod", "tint") end
end
-- BD-518: the event mutation (ember, frost ...) rides on the container attribute LPMutation and is BAKED into the body-colour pixels
-- (MeshPart.Color is ignored on a baked texture, so MutationLook.apply alone shows nothing on a low-poly dino). Never on fused tiers.
local function mutationOf(container: Instance, tier: any): string?
    local id = container:GetAttribute("LPMutation")
    if tier or type(id) ~= "string" or id == "" or not MutationLook.get(id) then return nil end
    return id
end
function LowPoly.setMutation(container: Instance, id: any)
    local want = if type(id) == "string" and id ~= "" and MutationLook.get(id) then id else nil
    if container:GetAttribute("LPMutation") == want then return end
    container:SetAttribute("LPMutation", want)
    container:SetAttribute("LPLookKey", nil)
    LowPoly.tint(container, nil)
end
function LowPoly.tint(container: Instance, genes: any)
    if genes then genesOf[container] = genes else genes = genesOf[container] end
    local entry = Tier.get(container:GetAttribute("LPTier"))
    local species = tostring(container:GetAttribute("LPSpecies") or container.Name)
    -- BD-1424 (docs/265 s9, fix C): flag on + Gold tier -> each part with a baked gold texture wears it (no bake, no gloss shell); the rest keep
    -- today's Gold look. Leaving the Gold tier (or the flag) gives those parts their own texture back.
    local goldBaked = entry ~= nil and entry.id == "gold" and (Config :: any).GoldBakedTexturesEnabled == true
    if not goldBaked then
        for _, part in container:GetDescendants() do
            if part:IsA("MeshPart") and part:GetAttribute("LPGoldBaked") then
                Texture.release(part)
                part.TextureID = tostring(part:GetAttribute("LPTexture") or "")
                part:SetAttribute("LPGoldBaked", nil)
                container:SetAttribute("LPLookKey", nil)
            end
        end
    end
    local valid = genes ~= nil and Genetics.valid(genes)
    local spec: Texture.Spec? = nil
    if valid then
        local a, b = Genetics.color(genes.primaryColorId).rgb, Genetics.color(genes.secondaryColorId).rgb
        local patternId = if genes.patternId and table.find(Genetics.Patterns, genes.patternId) then genes.patternId else "01_blank"
        local primary = if patternId == "01_blank" then Genetics.tint(genes) else Color3.fromRGB(a[1], a[2], a[3])
        spec = {primary = primary, secondary = Color3.fromRGB(b[1], b[2], b[3]), same = genes.primaryColorId == genes.secondaryColorId,
            primaryShare = math.clamp((genes.blend or 50) / 100, 0, 1), patternId = patternId, tier = if entry then entry.id else nil, seedName = "",
            mutation = mutationOf(container, entry)}
    elseif not entry then return end
    if not spec then -- no genes (Index stage tiles, fusion previews): a fused tier still bakes over the species' own colour, so the tier reads (BD-326)
        local own = Color3.new(1, 1, 1)
        spec = {primary = own, secondary = own, same = false, primaryShare = 1, patternId = "01_blank", tier = (entry :: any).id, seedName = "", own = true}
    end
    local camera = workspace.CurrentCamera
    local body: BasePart? = nil
    local textured: {{part: MeshPart, textureId: string, role: string}} = {}
    for _, part in container:GetDescendants() do
        if part:IsA("MeshPart") then
            local textureId = part:GetAttribute("LPTexture")
            local role = tostring(part:GetAttribute("LPRole") or "body")
            if role == "body" and not body then body = part end
            local eyeish = type(textureId) ~= "string" or textureId == ""
            local goldId = if goldBaked and not eyeish then GoldTextures.get(species, part.Name) else nil
            if goldId then
                Texture.release(part)
                part.TextureID = goldId
                part.Color, part.Material, part.Reflectance = Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, GoldReflectance
                part:SetAttribute("LPGoldBaked", true)
                part:SetAttribute("LPLod", "gold")
                container:SetAttribute("LPLookKey", nil) -- an in-flight bake of this part must not overwrite the gold texture
                continue
            end
            -- BD-173: base dinos matte; only a fused tier gets Metal/Glass + reflectance, and only on textured body-colour parts.
            if entry and not eyeish then
                part.Material = (Enum.Material :: any)[entry.material] or Enum.Material.Metal
                part.Reflectance = math.min(entry.reflectance, Tier.MaxReflectance)
            else part.Material, part.Reflectance = Enum.Material.Plastic, 0 end
            if eyeish or not spec then part.Color = Color3.new(1, 1, 1) continue end
            table.insert(textured, {part = part, textureId = textureId, role = role})
        end
    end
    sparkle(container, body, entry)
    if not spec or #textured == 0 then return end
    local s = spec :: Texture.Spec
    local anchor = body or textured[1].part
    local far = camera ~= nil and anchor:IsDescendantOf(workspace) and (camera.CFrame.Position - anchor.Position).Magnitude > LowPoly.Far
    local key = Texture.key(species, s) .. (if far then "|far" else "|near")
    if container:GetAttribute("LPLookKey") == key and container:GetAttribute("LPLod") ~= "baking" then return end
    container:SetAttribute("LPLookKey", key)
    -- cheap tint at once (shows while the bakes run, or stays when far / denied / full); the model's own texture is never cleared
    for _, t in textured do
        Texture.release(t.part)
        t.part.TextureID = t.textureId
        t.part.Color = Color3.new(1, 1, 1)
        t.part:SetAttribute("LPLod", "tint")
    end
    if far then container:SetAttribute("LPLod", "tint") return end
    container:SetAttribute("LPLod", "baking")
    task.spawn(function()
        local left = #textured
        local textures = 0
        for _, t in textured do
            local ps = table.clone(s)
            ps.seedName = species .. "|" .. t.role
            task.spawn(function()
                partBake(container, species, t.part, t.textureId, t.role, ps, key)
                if t.part:GetAttribute("LPLod") == "texture" then textures += 1 end
                left -= 1
            end)
        end
        while left > 0 do task.wait(0.1) end
        if container:GetAttribute("LPLookKey") ~= key then return end
        -- "texture" = every part baked, "parts" = some on the tint (cache full / budget), "tint" = none
        container:SetAttribute("LPLod", if textures == #textured then "texture" elseif textures > 0 then "parts" else "tint")
    end)
end
-- Fused tier look on a low-poly model (nil / "base" / false restores matte). Reads the same stage strings as the rest of the game.
function LowPoly.applyTier(container: Instance, stage: any)
    local entry = Tier.get(stage)
    container:SetAttribute("LPTier", if entry then entry.id else nil)
    container:SetAttribute("LPLookKey", nil)
    LowPoly.tint(container, nil)
end
-- Maintenance (client only): far world dinos drop to the cheap tint (bakes released), near ones get their bakes back as slots free up.
if game:GetService("RunService"):IsClient() then
    task.spawn(function()
        while true do
            task.wait(1.5)
            if not LowPoly.active() then continue end
            pcall(function()
                local camera = workspace.CurrentCamera
                for container, _ in genesOf do
                    if camera and container.Parent and container:IsDescendantOf(workspace) and container:IsA("Model") then
                        local far = (camera.CFrame.Position - container:GetPivot().Position).Magnitude > LowPoly.Far
                        local key = tostring(container:GetAttribute("LPLookKey") or "")
                        local wasFar = string.sub(key, -4) == "|far"
                        local lod = container:GetAttribute("LPLod")
                        -- a near dino left on the tint (cache full / budget) retries every 10 s as slots free up
                        local stale = not far and (lod == "tint" or lod == "parts") and os.clock() >= (tonumber(container:GetAttribute("LPRetryAt")) or 0)
                        if key ~= "" and (far ~= wasFar or stale) then
                            container:SetAttribute("LPRetryAt", os.clock() + 10)
                            container:SetAttribute("LPLookKey", nil)
                            LowPoly.tint(container, nil)
                        end
                    end
                end
            end)
        end
    end)
end
function LowPoly.clone(speciesId: string, genes: any?): Model?
    if not LowPoly.has(speciesId) then return nil end
    local source = template(speciesId)
    if not source then return nil end
    local copy = source:Clone()
    local info = (Assets :: any)[speciesId]
    local parts: {MeshPart} = {}
    for _, item in copy:GetDescendants() do
        if item:IsA("LuaSourceContainer") then item:Destroy()
        elseif item:IsA("MeshPart") then table.insert(parts, item) end
    end
    if #parts == 0 then copy:Destroy() return nil end
    -- creature rig pipeline: an armature FBX can import turned (Studio 2026-12-15: the skinned Compy faced +Z and walked tail first).
    -- The game's front is -Z, so a skinned model is turned until its pelvis -> head points there (rigid models are unchanged).
    local rigRootIn = copy:FindFirstChild("RigRoot")
    if rigRootIn and rigRootIn:IsA("BasePart") then
        local pelvis, skull = rigRootIn:FindFirstChild("Pelvis", true), rigRootIn:FindFirstChild("Skull", true)
        if pelvis and skull and pelvis:IsA("Bone") and skull:IsA("Bone") then
            local f = skull.WorldPosition - pelvis.WorldPosition
            if Vector3.new(f.X, 0, f.Z).Magnitude > 1e-3 then
                local turn = math.atan2(f.X, -f.Z) -- the yaw that takes the head direction to -Z (+Z -> pi, +X -> pi/2, -Z -> 0)
                if math.abs(turn) > 1e-3 then copy:PivotTo(CFrame.Angles(0, turn, 0) * copy:GetPivot()) end
            end
        end
    end
    local box, size = copy:GetBoundingBox()
    local origin = box.Position - Vector3.new(0, size.Y / 2, 0)
    local bodyZ = box.Position.Z
    local k: number = info.scale
    -- BD-1369: a piece with no body-part word (beak, hair, ears, crest, anything new) takes the pose of the part it belongs to and turns about that
    -- part's joint (LPFollow = that part's name, read by LowPolyAnimator), so it never slides against it.
    local anchorOf: {[MeshPart]: MeshPart} = {}
    local cands: {any} = {}
    local candParts: {MeshPart} = {}
    for _, part in parts do
        local primary = Pose.primaryRole(part.Name)
        if primary then
            table.insert(cands, {role = primary, box = {part.Position.X, part.Position.Y, part.Position.Z, part.Size.X, part.Size.Y, part.Size.Z}})
            table.insert(candParts, part)
        end
    end
    for _, part in parts do
        if not Pose.primaryRole(part.Name) and #cands > 0 then
            local pick = Pose.pickAnchor({part.Position.X, part.Position.Y, part.Position.Z, part.Size.X, part.Size.Y, part.Size.Z}, cands, Pose.attachedRole(part.Name))
            if pick then anchorOf[part] = candParts[pick] end
        end
    end
    for _, part in parts do
        local anchor = anchorOf[part]
        local role = if anchor then Pose.primaryRole(anchor.Name) else LowPoly.roleOf(part.Name)
        part:SetAttribute("LPRole", role or "body")
        if anchor and role ~= "body" then part:SetAttribute("LPFollow", anchor.Name) end
        local ref = anchor or part
        -- Phone texture memory (lever 1): the same texture at the V4/V5 size (body/head 512 px, other parts 256 px) instead of the model's 1024 px
        -- copy, swapped before the clone is ever drawn so the 1024 px image is never loaded. No entry = the model's own texture.
        local small = PhoneTextures.get(speciesId, part.Name)
        if small then part.TextureID = small end
        part:SetAttribute("LPTexture", part.TextureID) -- the model's own texture (eyes, belly), kept as the fallback
        part:SetAttribute("LPSide", if ref.Position.X < box.Position.X then -1 else 1)
        part:SetAttribute("LPLead", ref.Position.Z < bodyZ)
        part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, true
        -- BD-1307: the model's own joint (PivotOffset from the Blender origin), as a fraction of the part size so it survives the scale below
        local po = part.PivotOffset.Position
        if po.Magnitude > 1e-3 then part:SetAttribute("LPJoint", Vector3.new(po.X / part.Size.X, po.Y / part.Size.Y, po.Z / part.Size.Z)) end
        part.Size *= k
        part.CFrame = CFrame.new((part.Position - origin) * k) * part.CFrame.Rotation
    end
    -- creature rig pipeline (skinned model, src/shared/CreatureRig): the RigRoot and its Bones move and scale with the parts
    local rigRoot = copy:FindFirstChild("RigRoot")
    if rigRoot and rigRoot:IsA("BasePart") then
        rigRoot.CFrame = CFrame.new((rigRoot.Position - origin) * k) * rigRoot.CFrame.Rotation
        rigRoot.CanCollide, rigRoot.CanTouch, rigRoot.CanQuery, rigRoot.Massless = false, false, false, true
        for _, bone in rigRoot:GetDescendants() do
            if bone:IsA("Bone") then bone.CFrame = bone.CFrame.Rotation + bone.CFrame.Position * k end
        end
        copy:SetAttribute("LPSkinned", true)
    end
    copy.WorldPivot = CFrame.new()
    copy.Name = speciesId
    copy:SetAttribute("LPSpecies", speciesId)
    copy:SetAttribute("LowPoly", true)
    copy:SetAttribute("UploadedModelId", info.assetId)
    copy:SetAttribute("LowPolyVersion", info.version)
    copy:SetAttribute("LPClass", info.class)
    -- the first bake waits one frame so the caller can still set LPTier (ResourceVisuals, DinosaurPreview) before any image is baked
    if genes then genesOf[copy] = genes task.defer(function() if copy.Parent then LowPoly.tint(copy, nil) end end) end
    return copy
end
return LowPoly
