-- Run in Playtest 1 Edit. Set cast to true to restore the original shadows.
local cast = false
local kit = game:GetService("ServerStorage"):FindFirstChild("PenKit")
assert(kit, "Missing PenKit")
local selected = {}
for _, model in kit:GetChildren() do
    for _, part in model:GetDescendants() do
        if (part:IsA("WedgePart") or part:IsA("CornerWedgePart"))
            and part.Size.Magnitude < 0.65 and part:FindFirstAncestor("Fence Post") then
            table.insert(selected, part)
        end
    end
end
assert(#selected == 712, "Pen kits changed. Review the selection before applying.")
for _, part in selected do part.CastShadow = cast end
return #selected
