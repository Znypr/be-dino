--!strict
-- BD-1531 (owner 2026-12-14, the "shop test v2" mock brought into the game; Config.ShopV2Enabled, off = today's shop unchanged): the shop v2 WINDOW.
-- It is the shop menu kit window (client/KitWindow: the studded body, the header with the red X, the tab rail outside on the right, so Auras,
-- Trails, Eggs and Potions stay one tap away) with ONE scrolling area: Featured (the Random Egg), BUNDLES (Fire and Electric pack: hero, five
-- part cards that fit, perks, Try it / gift / price), CRYSTALS (4 packs) and GROWTH (4 packs). The mock was a separate UI over the game; this
-- is rebuilt from the game kit, nothing is copied from its pixel hacks. Numbers: Shared/ShopV2Rules (pure, tools/verify_shop_v2.py); art:
-- AssetSlots.image("v3_..."), an unbound slot leaves the plain kit card.
-- PAID RULE (owner): a Robux price, a gift button and "Try it!" show their price or word and answer "Soon!" (d.onSoon). Nothing here buys
-- anything or opens a purchase prompt; there is no MarketplaceService call in any ShopV2 file. The egg goes on to the game's own crystal screen.
-- Client presentation only: no remote, no price rule, no save. build() returns false when the kit window cannot open (the caller then draws
-- the old page).
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Frame = require(Shared.SaeFrameRules)
local V2 = require(Shared.ShopV2Rules)
local KitWindow = require(script.Parent.KitWindow)
local Packs = require(script.Parent.ShopV2Packs)
local Bundles = require(script.Parent.ShopV2Bundles)
local Landing = require(script.Parent.ShopSaeLanding)

local M = {}

local BAR = 8 -- the scroll bar room at the right of the scroll area
local state = {scrollY = 0, pending = nil :: string?}

-- The window: the kit layout, made wide enough for two bundle cards side by side.
local function layout(w: number, h: number, _: number, inset: number?): any
    return V2.widen(Frame.layout(w, h, 1, inset), w)
end
M.layout = layout

-- d = {eggPrice, eggBlocked, onEgg(), onSoon(), onTab(tab), openPotions(), close(), scrollTo = "crystals" | "growth" | ...?}
function M.build(body: GuiObject, d: any): boolean
    state.scrollY, state.pending = 0, d.scrollTo
    local function content(window: Frame, lay: any, _: Frame)
        local area = lay.cards[1]
        local plan = V2.plan(area.w - BAR)
        local scroll = Instance.new("ScrollingFrame")
        scroll.Name, scroll.BackgroundTransparency, scroll.BorderSizePixel = "ShopV2Scroll", 1, 0
        scroll.Position, scroll.Size, scroll.ZIndex = UDim2.fromOffset(area.x, area.y), UDim2.fromOffset(area.w, area.h), 35
        scroll.CanvasSize, scroll.ScrollBarThickness, scroll.ScrollingDirection = UDim2.fromOffset(0, plan.canvasH), BAR, Enum.ScrollingDirection.Y
        scroll.ClipsDescendants = true
        scroll.Parent = window
        local canvas = Instance.new("Frame")
        canvas.Name, canvas.BackgroundTransparency, canvas.BorderSizePixel = "ShopV2Canvas", 1, 0
        canvas.Size, canvas.ZIndex, canvas.Parent = UDim2.fromOffset(area.w - BAR, plan.canvasH), 36, scroll
        for _, section in V2.Sections do Packs.title(canvas, section, plan.titles[section]) end
        Packs.egg(canvas, plan, d)
        for i, bundle in V2.Bundles do Bundles.draw(canvas, plan.bundles[i], bundle, d.onSoon) end
        for i, pack in V2.CrystalPacks do
            Packs.pack(canvas, pack.id, plan.crystals[i], pack, V2.crystalName(pack), V2.CrystalCard, V2.CrystalBg, d.onSoon)
        end
        for i, pack in V2.GrowthPacks do
            Packs.pack(canvas, pack.id, plan.growth[i], pack, V2.growthName(pack), V2.GrowthCard, V2.GrowthBg, d.onSoon)
        end
        -- the scroll keeps its place when the window is drawn again (a resize); the first draw goes to the asked section
        if state.pending then
            state.scrollY, state.pending = V2.scrollTarget(plan, state.pending, area.h), nil
        end
        scroll.CanvasPosition = Vector2.new(0, math.min(state.scrollY, math.max(0, plan.canvasH - area.h)))
        scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function() state.scrollY = scroll.CanvasPosition.Y end)
    end
    return KitWindow.open(body, {
        title = Frame.Title, colour = Frame.HeaderColour, cards = {}, layout = layout,
        onClose = function() if d.close then d.close() end end,
        content = content,
        rail = {
            tabs = Frame.RailTabs, words = Frame.RailWords, selected = "featured", icon = Landing.tabIcon,
            onTab = function(tab: string)
                if tab == "featured" then return end
                if tab == "potions" then if d.openPotions then d.openPotions() end return end
                d.onTab(tab)
            end,
        },
    })
end

return M
