-- Dump a generated parts model from YOUR OWN test Studio to tools/blender/mesh_receiver.py (start it first, in the background:
-- python tools/blender/mesh_receiver.py --timeout 600). Run with execute_luau (Edit). Set MODEL and DIR below. Writes
-- build/dino-dump/<DIR>/<Part>.obj + <Part>.png + parts.json (model space: feet at y = 0, studs). Textures go in 900 KB chunks.
local MODEL = workspace.NewSp.S_species_C -- the generated Model
local DIR = "species_c" -- build/dino-dump/<DIR>
-- part name words generate_mesh used (explicit parts); the first word found in a MeshPart's name becomes its file name
local WORDS = {"Head", "Body", "Tail", "Neck", "LeftArm", "RightArm", "LeftLeg", "RightLeg", "LeftWing", "RightWing",
    "FrontLeftFlipper", "FrontRightFlipper", "BackLeftFlipper", "BackRightFlipper"}

local AS = game:GetService("AssetService")
local HS = game:GetService("HttpService")
local URL = "http://127.0.0.1:8767/save?dir=" .. DIR .. "&name="
local cf, size = MODEL:GetBoundingBox()
local origin = CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0))
local CH = 900 * 1024
local info, log = {}, {}
for _, p in MODEL:GetDescendants() do
    if not p:IsA("MeshPart") then continue end
    local name
    for _, w in WORDS do if p.Name:find(w, 1, true) then name = w end end
    name = name or p.Name:gsub("[^%w]", "")
    local em = AS:CreateEditableMeshAsync(Content.fromUri(p.MeshId))
    local scale = p.Size / p.MeshSize
    local rel = origin:Inverse() * p.CFrame
    local lines = {"o " .. name}
    local vidx, uvidx, nv, nu = {}, {}, 0, 0
    for _, v in em:GetVertices() do
        nv += 1
        vidx[v] = nv
        local w = rel * (em:GetPosition(v) * scale)
        table.insert(lines, string.format("v %.5f %.5f %.5f", w.X, w.Y, w.Z))
    end
    for _, u in em:GetUVs() do
        nu += 1
        uvidx[u] = nu
        local uv = em:GetUV(u)
        table.insert(lines, string.format("vt %.6f %.6f", uv.X, 1 - uv.Y))
    end
    local nf = 0
    for _, f in em:GetFaces() do
        local vs, us = em:GetFaceVertices(f), em:GetFaceUVs(f)
        local parts = {}
        for i, v in vs do table.insert(parts, vidx[v] .. "/" .. (us[i] and uvidx[us[i]] or "")) end
        table.insert(lines, "f " .. table.concat(parts, " "))
        nf += 1
    end
    HS:PostAsync(URL .. name .. ".obj", table.concat(lines, "\n"), Enum.HttpContentType.TextPlain)
    local img = AS:CreateEditableImageAsync(Content.fromUri(p.TextureID))
    local isz = img.Size
    local s = buffer.tostring(img:ReadPixelsBuffer(Vector2.zero, isz))
    local k = 0
    for i = 1, #s, CH do
        HS:PostAsync(URL .. string.format("%s_%dx%d.rgba.%d", name, isz.X, isz.Y, k), s:sub(i, i + CH - 1), Enum.HttpContentType.TextPlain)
        k += 1
    end
    local pos = rel.Position
    info[name] = {centre = {pos.X, pos.Y, pos.Z}, size = {p.Size.X, p.Size.Y, p.Size.Z}, tris = nf}
    table.insert(log, string.format("%s v=%d uv=%d f=%d tex=%dx%d chunks=%d", name, nv, nu, nf, isz.X, isz.Y, k))
    task.wait()
end
HS:PostAsync(URL .. "parts.json", HS:JSONEncode(info), Enum.HttpContentType.ApplicationJson)
HS:PostAsync("http://127.0.0.1:8767/done", "x")
return table.concat(log, "\n")
