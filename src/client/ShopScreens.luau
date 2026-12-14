--!strict
-- BD-1088 / docs/160 s10: the shop screens (Crystal Shops, the odds pages, the purchase confirms and the Potion Shop) were inline in
-- Bootstrap's render function. They live here now, code unchanged. Bootstrap calls attach once with its screen helpers, then
-- render(name) for every name in Shop.names. The shop state (tab, page, pending purchase) is kept here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Input = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local Marketplace = game:GetService("MarketplaceService")
local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Theme = require(Shared.UITheme)
local ModelPreview = require(Shared.ModelPreview)
local ProgressionConfig = require(Shared.ProgressionConfig)
local ProgressionRules = require(Shared.ProgressionRules)
local EggGenetics = require(Shared.EggGenetics)
local EggAppearance = require(Shared.EggAppearance)
local ShopOdds = require(Shared.ShopOdds)
local UIFormat = require(Shared.UIFormat)
local EggOutcomeView = require(Shared.EggOutcomeView)
local NotifyQueue = require(Shared.NotifyQueue)
local Sfx = require(Shared.Sfx)
local C = Theme.Colors

local Shop = {}
Shop.names = {auras = true, oddsSimple = true, eggOdds = true, eggOutcomes = true, eggPurchase = true, conditionConfirm = true, auraConfirm = true, auraInfo = true,
    potions = true, potionConfirm = true, potionReplace = true}

-- Bootstrap's screen helpers, set by attach.
local body: any, heading: any, header: any, label: any, box: any, button: any, art: any
local open: any, closeModal: any, notify: any, viewportScale: any, num: any, str: any, decoded: any, progression: any, render: any, isActive: any
local shopAction: any, shopResult: any

local chosenAura="meadow"
local cosmeticTab="auras"
local trailPage=1
local oddsLevelOverride=nil
local outcomeState={page=1,filters={}}
local potionChoice={id="speed_common",window=0} -- BD-539: the shop window the offers were drawn from
local pendingShop=nil
local function transact(action,id,replace)
    if pendingShop then notify("Purchase is still processing",C.gold) return end
    local token=Http:GenerateGUID(false)
    pendingShop={token=token,action=action,id=id,replace=replace==true,started=os.clock()}
    shopAction:FireServer(action,id,token,replace==true)
end

-- BD-1103: on a small window every 14 px text is more design px (the body is drawn smaller to fit) and the floor pass raises text and buttons to 14 / 44 px, so a
-- fixed box is too small for what is put in it. These two numbers say how tall a text box and a button must be; on a desktop window they are the old design numbers.
local function textPx(size: number): number -- the text size (design px) the window really draws
    return if require(script.Parent.ModalCompact).model().mode=="compact" then math.max(size,math.ceil(14/require(script.Parent.ModalCompact).bodyScale())) else size
end
local function fitH(text: string,size: number,width: number,minH: number): number -- height a wrapped text needs (0.5 em per character, 1.05 em per line)
    local px=textPx(size)
    return math.max(minH,math.ceil(math.max(1,math.ceil(#text*.5*px/width))*px*1.05))
end
local function buttonH(minH: number): number
    return if require(script.Parent.ModalCompact).model().mode=="compact" then math.max(minH,math.ceil(45/require(script.Parent.ModalCompact).bodyScale())) else minH
end

-- d: {body, heading, header, label, box, button, art, open, close, notify, viewportScale, num, str, decoded, progression, render, active}
function Shop.attach(d: any)
    body, heading, header, label, box, button, art = d.body, d.heading, d.header, d.label, d.box, d.button, d.art
    open, notify, num, str, decoded = d.open, d.notify, d.num, d.str, d.decoded
    closeModal = d.close -- BD-1287: the compact landing window has its own X
    if Config.MenuManagerEnabled == true then require(script.Parent.MenuManager).attach(d.open) end -- BD-1394: one screen at a time (flag off = never required)
    -- BD-1101: the scale the body REALLY renders at (ModalCompact.bodyScale = panel scale x the narrow-width fit), not only the panel scale: at 500 px the fit is 0.71, so a
    -- button laid out for 45 px at the panel scale rendered 32 px and the floor pass grew it up over the heading strip.
    viewportScale = function() return require(script.Parent.ModalCompact).bodyScale() end
    progression, render, isActive = d.progression, d.render, d.active
    local remotes = ReplicatedStorage:WaitForChild("BeDinoRemotes", 60) :: Folder
    shopAction = remotes:WaitForChild("ProgressionAction")
    shopResult = remotes:WaitForChild("ProgressionResult")
    shopResult.OnClientEvent:Connect(function(token,ok,status)
        if pendingShop and pendingShop.token==token then pendingShop=nil end
        if ok then Sfx.play("shop_buy") end
        notify(if ok then "Done!" else NotifyQueue.statusText(status),if ok then C.accent else C.red,{key=if ok then "ok" else "error"})
        local current=isActive() if current=="auras" or current=="potions" then body:ClearAllChildren() render(current) end
    end)
end

-- BD-1479 (HudV3InventoryEnabled): the HUD "+" opens one Shop page directly (tab = a Crystal Shop page such as "crystals", screen = "auras"
-- or "potions"); openScreen / closeScreen let the Dinos panel hand over to a Bootstrap screen. Never a purchase or a prompt.
function Shop.openPage(tab: string?, screen: string)
    if open == nil then return end
    if tab then
        cosmeticTab = tab
        require(script.Parent.ShopTiles).landing = false
    end
    open(screen)
end
function Shop.openScreen(name: string)
    if open then open(name) end
end
function Shop.closeScreen()
    if closeModal then closeModal() end
end

-- Bootstrap's HUD tick: a purchase with no answer after 8 s is sent again with the same token (a delayed result cannot charge twice).
function Shop.retryPending()
    if pendingShop and os.clock()-pendingShop.started>8 then
        pendingShop.started=os.clock()
        shopAction:FireServer(pendingShop.action,pendingShop.id,pendingShop.token,pendingShop.replace)
    end
end

function Shop.render(name: string)
    if name=="auras" then
        local ToyboxPage=require(script.Parent.ShopToyboxPage) -- BD-1178 (docs/231): the Toybox page, only while the flag is on and the card pictures are bound
        local toybox=ToyboxPage.active()
        heading.Text,header.BackgroundColor3=if toybox then "Crystal Shop" else "Crystal Shops",C.purple
        local p=progression()
        p.trails=p.trails or {}
        local isTrail=cosmeticTab=="trails"
        local touch=Input.TouchEnabled or require(script.Parent.ModalCompact).model().mode=="compact" -- BD-1101: a small PC window gets the same room-for-44-px layout as a phone
        local targetHeight=if touch then math.max(45,45/viewportScale()) else 44
        local tabsHeight=if touch then targetHeight else (if toybox then 44 else 40)
        local cardsY=tabsHeight+12
        -- BD-1101/BD-1103: on a small window the visible body is taller than 402 design px (innerH) and every 14 px text and 44 px button is bigger in design px,
        -- so the card is as tall as the room (never less than its parts need: name, chips, a 56 px picture, two text lines, the button); it scrolls when it must.
        local bodyH=if touch then math.max(402,require(script.Parent.ModalCompact).bodyHeight()) else 402
        local function cardHeightFor(y: number): number return math.max(68+56+52+targetHeight+10,bodyH-y-targetHeight-12) end
        local cardsHeight=if touch then cardHeightFor(cardsY) else 270
        local buyY=cardsHeight-targetHeight-10
        if cosmeticTab=="conditions" and num("AccountLevel")<require(Shared.FtueP1).ConditionsTabLevel then cosmeticTab="auras" isTrail=false end -- BD-445: tab hidden until level 3
        local noCrystalsHint=require(Shared.FtueP1).noCrystalsHintShown(num("Crystals"),cosmeticTab)
        local hintInFooter=noCrystalsHint and (cosmeticTab=="auras" or cosmeticTab=="trails") -- BD-445/BD-529: the hint takes the footer line of the aura and trail pages
        if noCrystalsHint and not hintInFooter then label(body,require(Shared.FtueP1).NoCrystalsHint,0,362,824,34,22,C.gold) end -- BD-445
        -- BD-532 (docs/115 EG1): the server refuses random crystal items under this exact rule (Shared/PaidRandomGate); the egg and the condition
        -- upgrade are greyed out "Coming soon" BEFORE the tap instead of answering "Not available yet" after it. The policy gate is not loosened.
        local PaidRandomGate=require(Shared.PaidRandomGate)
        local randomBlocked=PaidRandomGate.blocked(Config.DeveloperProducts,Config.PaidRandomItemsEnabled,require(script.Parent.PrivateState).get("PaidRandomEligible"))
        local ShopTiles=require(script.Parent.ShopTiles) -- BD-047: tab icons; each shows only when its image id exists
        local shopTabs=require(Shared.FtueP1).shopTabs(num("AccountLevel"))
        -- BD-1531 (Config.ShopV2Enabled, owner 2026-12-14): the shop v2 window (featured egg, bundles, crystal and growth packs) is the landing and the Crystals page;
        -- Robux items only say "Soon!" (nothing is bought or prompted there). Flag off = this block does nothing; it returns false when the kit window cannot open.
        if Config.ShopV2Enabled==true and (ShopTiles.landing or cosmeticTab=="crystals") then
            local eggPrice=ProgressionConfig.RandomEggPrice
            if require(script.Parent.ShopV2Window).build(body,{eggPrice=eggPrice,eggBlocked=randomBlocked,scrollTo=if ShopTiles.landing then nil else "crystals",close=closeModal,
                onSoon=function() Sfx.play("ui_click") notify("Soon!",C.gold,{key="shop_soon"}) end,
                onEgg=function()
                    Sfx.play("ui_click")
                    if randomBlocked then notify("Soon!",C.gold,{key="shop_soon"}) return end -- BD-532: the same gate as the Eggs page
                    if num("Crystals")<eggPrice then notify("Need "..eggPrice.." Crystals",C.gold) return end -- BD-530
                    open("eggPurchase")
                end,
                onTab=function(tab) Sfx.play("ui_click") ShopTiles.landing=false cosmeticTab=tab open("auras") end,
                openPotions=function() Sfx.play("ui_click") ShopTiles.landing=false if require(script.Parent.HubTravelClient).press("potions") then return end open("potions") end}) then return end
        end
        if ShopTiles.landing then
            ShopTiles.build({label=label,box=box},body,{tabs=shopTabs,info=ShopTiles.info(p,ProgressionConfig.RandomEggPrice,num("Crystals"),randomBlocked),
                onPick=function(tab) Sfx.play("ui_click") ShopTiles.landing=false cosmeticTab=tab open("auras") end,close=closeModal,
                openPotions=function() Sfx.play("ui_click") ShopTiles.landing=false if require(script.Parent.HubTravelClient).press("potions") then return end open("potions") end,
                progress={auras=ProgressionConfig.Auras,ownedAuras=p.auras,trails=ProgressionConfig.Trails,ownedTrails=p.trails,level=num("AccountLevel"),eggPrice=ProgressionConfig.RandomEggPrice,eggBlocked=randomBlocked}}) -- BD-1287 v3: the featured cards
            return
        end
        -- BD-1457 (Studio QA 2026-12-11, lead: ONE shop look): with Config.MenusSaeFrameEnabled the Auras / Trails / Eggs pages are the same kit window as
        -- Featured, the rail outside (Featured and Potions one tap away); flag off = this line does nothing and the old pages below draw
        if Config.MenusSaeFrameEnabled==true and (cosmeticTab=="auras" or cosmeticTab=="trails" or cosmeticTab=="eggs") then
            local isTrailPage=cosmeticTab=="trails"
            local perkShown=Config.FastTravelPerk and Config.CaveHub and require(Shared.FtueP1).fastTravelEntryShown(num("AccountLevel"),type(p.perks)=="table" and p.perks.fastTravel==true)
            local perkOwned=type(p.perks)=="table" and p.perks.fastTravel==true
            if require(script.Parent.ShopSaeLanding).category(body,{tab=cosmeticTab,page=if isTrailPage then trailPage else 1,close=closeModal,
                progress={items=if isTrailPage then ProgressionConfig.Trails else ProgressionConfig.Auras,owned=if isTrailPage then p.trails else p.auras,
                    equipped=if isTrailPage then p.equippedTrail or "" else p.equippedAura,level=num("AccountLevel")},
                eggs={price=ProgressionConfig.RandomEggPrice,blocked=randomBlocked,perk=if perkShown then {price=ProgressionConfig.FastTravelPrice,owned=perkOwned} else nil},
                onEntry=function(entry) Sfx.play("ui_click") -- the same taps as the old cards and buttons
                    if entry.key=="chances" then oddsLevelOverride=nil outcomeState={page=1,filters={}} open("oddsSimple") return end
                    if entry.key=="perk" then if not perkOwned then transact("buyPerk","fastTravel") open("auras") end return end
                    if entry.tab=="eggs" then
                        if entry.state=="soon" then return end -- BD-532: greyed out, no confirm
                        if num("Crystals")<ProgressionConfig.RandomEggPrice then notify("Need "..ProgressionConfig.RandomEggPrice.." Crystals",C.gold) return end -- BD-530
                        open("eggPurchase") return
                    end
                    local item=entry.item
                    if entry.state=="locked" then notify("Requires account level "..item.level,C.gold) return end
                    if entry.state=="owned" or entry.state=="equipped" then transact(if isTrailPage then "equipTrail" else "equipAura",if entry.state=="equipped" then "" else item.id) return end
                    chosenAura=item.id open("auraConfirm")
                end,
                onPage=function(page) Sfx.play("ui_click") trailPage=page open("auras") end,
                onTab=function(tab) Sfx.play("ui_click")
                    if tab=="featured" then ShopTiles.enter(shopTabs) else cosmeticTab=tab end
                    open("auras")
                end,
                openPotions=function() Sfx.play("ui_click") if require(script.Parent.HubTravelClient).press("potions") then return end open("potions") end,
            }) then return end
        end
        local bodyW=require(Shared.ToyboxShop).usableWidth(require(script.Parent.ModalCompact).bodyWidth(),require(script.Parent.ModalCompact).model().mode=="compact")
        if toybox then
            -- BD-1178: cream tab chips (the selected one amber), "Styling: <dino>" on the right, the crystal wallet in the header; the pages below sit on cream panels
            local speciesId=str("EquippedSpeciesId","compy")
            local tabRows=ToyboxPage.tabs(body,{tabs=shopTabs,current=cosmeticTab,height=tabsHeight,bodyW=bodyW,textPx=textPx(18),
                styling=if cosmeticTab=="auras" or cosmeticTab=="trails" then (Config.SpeciesDisplayNames[speciesId] or require(Shared.SecretSpeciesConfig).name(speciesId)) else nil,
                onTab=function(tab) cosmeticTab=tab open("auras") end,onStyling=function() open("collection") end})
            cardsY=tabRows+12
            local mark=Instance.new("Frame") mark.Name,mark.BackgroundTransparency,mark.Size,mark.Parent="ShopWalletMark",1,UDim2.fromOffset(0,0),body
            local Compact=require(script.Parent.ModalCompact)
            local signature=Compact.signature() -- the window was resized while the shop is open: the cards and chips are drawn again for the new body
            local stop=Compact.onLayout(function() if Compact.signature()~=signature and mark.Parent and isActive()=="auras" then body:ClearAllChildren() render("auras") end end)
            mark.Destroying:Connect(stop)
            local parts=require(script.Parent.ModalCompact).parts()
            ToyboxPage.wallet({art=art,label=label},header,mark,num("Crystals"),if parts then parts.closeButton.Size.X.Offset else 48)
            if cosmeticTab~="auras" and cosmeticTab~="trails" then ToyboxPage.panel(body,cardsY-6,bodyW,require(script.Parent.ModalCompact).bodyHeight()-cardsY+6) end
        else
            for i,tab in shopTabs do
                local tabButton=button(body,string.upper(tab),(i-1)*165,0,155,tabsHeight,if cosmeticTab==tab then C.blue else C.card,function() cosmeticTab=tab open("auras") end)
                tabButton.TextSize=20
                ShopTiles.decorateTab(tabButton,tab,tabsHeight)
            end
        end
        if cosmeticTab=="eggs" then
            if not ShopTiles.eggProduct(body,20,cardsY+12,220) then art(body,"egg",20,cardsY+12,220) end
            local menus=Config.MenusCohesionEnabled==true -- BD-1237 (docs/240 step 4): ink words on the cream card, a grey Chances button, a grouped balance
            local eggTitle=label(body,"Random Egg",270,cardsY,535,40,30,C.gold)
            local eggPrice=label(body,ProgressionConfig.RandomEggPrice.." Crystals\nBalance: "..(if menus then require(Shared.MenusCohesionRules).grouped(num("Crystals")) else tostring(num("Crystals"))).."  •  Level "..num("AccountLevel"),270,cardsY+45,535,60,22)
            if menus and toybox then ToyboxPage.ink(eggTitle) ToyboxPage.ink(eggPrice) end
            button(body,"Chances",270,cardsY+119,535,targetHeight,if menus then C.card else C.blue,function() oddsLevelOverride=nil outcomeState={page=1,filters={}} open("oddsSimple") end)
            if randomBlocked then -- BD-532: greyed out, no confirm, nothing to tap
                local soon=button(body,string.upper(PaidRandomGate.ComingSoon),270,cardsY+targetHeight+130,535,targetHeight,C.card,function() end)
                soon.Name,soon.AutoButtonColor,soon.TextTransparency="BuyEggComingSoon",false,.15
            else
                local eggShort=num("Crystals")<ProgressionConfig.RandomEggPrice -- BD-530: no confirm screen with a negative balance
                button(body,if eggShort then "NEED "..ProgressionConfig.RandomEggPrice.." CRYSTALS" else "BUY EGG",270,cardsY+targetHeight+130,535,targetHeight,if eggShort then C.card else C.accent,function()
                    if eggShort then notify("Need "..ProgressionConfig.RandomEggPrice.." Crystals",C.gold) return end
                    open("eggPurchase")
                end).Name="BuyEggButton"
            end
            -- BD-391/405 (docs/115 D22): Fast travel perk, bought with crystals. PROVISIONAL price. Walking stays the default.
            if Config.FastTravelPerk and Config.CaveHub and require(Shared.FtueP1).fastTravelEntryShown(num("AccountLevel"),type(p.perks)=="table" and p.perks.fastTravel==true) then -- BD-447
                local owned=type(p.perks)=="table" and p.perks.fastTravel==true
                local perkPrice=ProgressionConfig.FastTravelPrice
                label(body,"Fast travel: zip to the shops",0,math.max(cardsY+targetHeight*2+150,336),520,34,22,C.gold)
                button(body,if owned then "YOURS" else perkPrice.." Crystals",540,math.max(cardsY+targetHeight*2+146,332),284,targetHeight,if owned then C.card else C.accent,function()
                    if not owned then transact("buyPerk","fastTravel") open("auras") end
                end).Active=not owned
            end
            return
        elseif cosmeticTab=="conditions" then
            local weights=ShopOdds.conditionPercents(p.conditionLevel or 0) -- BD-045: normalized percents
            local upgrade=ProgressionConfig.ConditionUpgrades[(p.conditionLevel or 0)+1]
            -- docs/73: plain egg per condition on a floor swatch; chance only (no stats text, no odds screen).
            local safeLine=require(Shared.OddsCopy).safeEggsLine(require(Shared.FtueRules).safeEggsLeftView(require(Shared.FtueRules).collectionCopies(decoded("CollectionJson","{}")),num("ActiveChestCount"),num("QueuedEggsWaiting")))
            if safeLine then label(body,safeLine,0,cardsY,824,30,20,C.gold) end -- BD-372/365: the safe-first-eggs note, only while true
            -- BD-394: the Blender stage when uploaded (ConditionStageAssetIds); else the live egg tiles.
            local staged=require(script.Parent.ConditionStage).background(body,0,cardsY+62,824,144)
            for i,row in ProgressionConfig.Conditions do
                local x=(i-1)*165
                label(body,row.name,x,cardsY+32,155,28,22)
                local tile=box(body,x,cardsY+62,155,144,Color3.fromRGB(122,148,112):Lerp(C.panel,.25),24)
                if staged then tile.BackgroundTransparency=1 end
                if not (staged and require(script.Parent.ConditionStage).egg(tile,row.id)) then
                    -- BD-141: the flat official egg render + this condition's registered overlay (docs/77) fills the tile. The 3D viewport egg
                    -- could fall back to a plain cream shape, so the tile uses the deterministic image path (never a bare box).
                    local pic=require(script.Parent.EggPicture).add(tile,EggGenetics.neutral(row.id),150)
                    pic.Name,pic.AnchorPoint,pic.Position="ConditionEggPicture",Vector2.new(.5,.5),UDim2.fromScale(.5,.5)
                end
                label(body,string.format("%g%%",weights[i]),x,cardsY+210,155,34,24,C.blue)
            end
            local upgradeText,upgradeOk=require(Shared.FtueP1).upgradeButton(upgrade,num("AccountLevel"),num("Crystals")) -- BD-372: grey with the reason, never green over a lock
            if randomBlocked then upgradeText,upgradeOk=PaidRandomGate.ComingSoon,false end -- BD-532: the server refuses upgradeCondition under the same rule
            local upgradeButton=button(body,upgradeText,142,cardsY+254,540,targetHeight,if upgradeOk then C.accent else C.card,function() if upgradeOk and upgrade then open("conditionConfirm") end end)
            upgradeButton.TextSize=20
            upgradeButton.Name=if upgradeOk then "UpgradeButton" else "UpgradeLocked"
            if not upgradeOk then upgradeButton.AutoButtonColor=false upgradeButton.TextTransparency=.15 end
            label(body,require(Shared.FtueP1).upgradeHint(upgrade,num("AccountLevel")),0,cardsY+254+targetHeight+4,824,30,19,C.gold)
            return
        elseif cosmeticTab=="crystals" then
            -- BD-179: one card per pack in a 3-wide grid (same card look as the potion shop). Prices load from the marketplace.
            label(body,"You have "..num("Crystals").." Crystals",0,cardsY-4,824,34,26,C.gold)
            local cardRules=require(Shared.ShopCardState)
            if cardRules.packsView(Config.CrystalPacksEnabled)==cardRules.SoonView then
                -- BD-546: packs are off: one friendly card, no price button and no price lookup. Same flag as the server (Config.CrystalPacksEnabled).
                local soon=box(body,142,cardsY+50,540,200,C.card:Lerp(C.purple,.25),24)
                soon.Name="CrystalsComingSoon"
                art(soon,"amber",224,14,92)
                local soonTitle,soonLine=cardRules.SoonTitle,cardRules.SoonLine
                if (Config :: any).HudV3InventoryEnabled==true then soonTitle,soonLine=cardRules.earnCard((Config :: any).CrystalPensEnabled==true) end -- BD-1479: the "+" lands here: ways to earn
                label(soon,soonTitle,0,110,540,46,36,C.gold)
                label(soon,soonLine,0,156,540,32,22)
                return
            end
            local products={} for id,amount in Config.DeveloperProducts do table.insert(products,{id=id,amount=amount}) end
            table.sort(products,function(a,b) return a.amount<b.amount end)
            if #products==0 then label(body,"Crystal packs are not ready yet",0,cardsY+80,824,60,27)
            else
                local gridTop=cardsY+58
                local grid=Instance.new("ScrollingFrame") grid.Name="CrystalGrid"
                grid.BackgroundTransparency,grid.BorderSizePixel,grid.ScrollBarThickness,grid.ZIndex=1,0,8,body.ZIndex+1
                grid.Position,grid.Size=UDim2.fromOffset(0,gridTop),UDim2.fromOffset(824,402-gridTop)
                grid.CanvasSize=UDim2.fromOffset(0,math.ceil(#products/3)*152) grid.Parent=body
                local cards={}
                for i,product in products do
                    local x=((i-1)%3)*276 local y=math.floor((i-1)/3)*152
                    local card=box(grid,x,y,264,144,C.card:Lerp(C.purple,.25),24)
                    local iconSize=52+math.min(i,6)*4 -- art grows with pack size
                    art(card,"amber",10+(76-iconSize)/2,8+(76-iconSize)/2,iconSize)
                    label(card,tostring(product.amount),92,6,166,44,32,C.gold)
                    label(card,"Crystals",92,48,166,26,19)
                    local tag=label(card,"",92,74,166,20,16,C.accent) tag.Visible=false
                    local b=button(card,require(Shared.ShopCardState).packButton(nil),8,96,248,44,C.gold:Lerp(C.panel,.35),function() end)
                    b.TextScaled=true b.TextWrapped=false b.Active=false -- BD-430: the price always fits the button, never "..."
                    local fit=Instance.new("UITextSizeConstraint") fit.MaxTextSize,fit.MinTextSize,fit.Parent=22,14,b -- docs/114 s4.4: never under 14 px
                    cards[i]={button=b,tag=tag}
                end
                -- Each card shows its price as soon as it is known; a price that never arrives stays "Price soon".
                local ShopCardState=require(Shared.ShopCardState)
                local prices={}
                local function paint(i,product)
                    local c=cards[i]
                    if not c or not c.button.Parent then return end
                    local price=prices[i]
                    c.button.Text=ShopCardState.packButton(price)
                    if price and Config.CrystalPacksEnabled==true then
                        c.button.Active=true c.button.BackgroundColor3=C.gold:Lerp(C.panel,.1)
                        if not c.wired then c.wired=true c.button.Activated:Connect(function() Marketplace:PromptProductPurchase(player,product.id) end) end
                    end
                end
                local function tags()
                    local baseRate=if prices[1] then products[1].amount/prices[1] else nil
                    for i,product in products do
                        local price=prices[i]
                        if price and baseRate and i>1 and cards[i] then
                            local bonus=math.floor((product.amount/price/baseRate-1)*100+.5)
                            if bonus>=1 then cards[i].tag.Text="+"..bonus.."% extra" cards[i].tag.Visible=true end
                        end
                    end
                end
                for i,product in products do
                    task.spawn(function()
                        local ok,info=pcall(function() return Marketplace:GetProductInfo(product.id,Enum.InfoType.Product) end)
                        if ok and info.IsForSale~=false and typeof(info.PriceInRobux)=="number" then prices[i]=info.PriceInRobux end
                        if grid.Parent then paint(i,product) tags() end
                    end)
                end
            end
            return
        end
        -- BD-393: say whose style this is (the one equipped dino) and where to change it; the cards move down a little.
        local owned=if isTrail then p.trails else p.auras
        local equippedId=if isTrail then p.equippedTrail or "" else p.equippedAura
        local items=if isTrail then ProgressionConfig.Trails else ProgressionConfig.Auras
        local cardsParent,cells=body,nil
        if toybox then
            -- BD-1178: no "For:" strip and no pages: the cards fill the body width in equal columns and the rows below the first scroll
            local viewTop=cardsY
            if hintInFooter then viewTop=ToyboxPage.hint({label=label},body,require(Shared.FtueP1).NoCrystalsHint,cardsY,bodyW,textPx(18)) end
            local grid
            cardsParent,grid=ToyboxPage.grid(body,viewTop,bodyW,require(script.Parent.ModalCompact).bodyHeight()-viewTop,viewportScale(),#items,targetHeight)
            cells=grid.cells
        else
        local headerH=if touch then math.max(require(Shared.ShopForDino).HeaderHeight,math.ceil(28/viewportScale())+8) else require(Shared.ShopForDino).HeaderHeight
        require(script.Parent.ShopCards).forHeader({label=label,box=box},body,cardsY-2,str("EquippedSpeciesId","compy"),headerH)
        cardsY+=headerH
        cardsHeight=if touch then cardHeightFor(cardsY) else require(Shared.ShopForDino).CardsHeightDesktop
        buyY=cardsHeight-targetHeight-10
        end
        for i,item in items do
            if not toybox and isTrail and (i<(trailPage-1)*3+1 or i>trailPage*3) then continue end
            local slot=if isTrail then (i-1)%3 else i-1
            local cell=if cells then cells[i] else nil
            -- BD-142/BD-143: big live previews, rarity chip, words for speed, shared card states (src/client/ShopCards).
            local equipped,locked=equippedId==item.id,isTrail and num("AccountLevel")<item.level and not owned[item.id]
            require(script.Parent.ShopCards).build({label=label,box=box,button=button,art=art},cardsParent,{
                kind=if isTrail then "trail" else "aura",item=item,speciesId=str("EquippedSpeciesId","compy"),owned=owned[item.id]==true,equipped=equipped,level=num("AccountLevel"),
                x=if cell then cell.x else slot*276,y=if cell then cell.y else cardsY,width=if cell then cell.w else nil,height=if cell then cell.h else cardsHeight,buyY=buyY,targetHeight=targetHeight,scale=viewportScale(),
                onPress=function()
                    if locked then notify("Requires account level "..item.level,C.gold) return end
                    if owned[item.id] then transact(if isTrail then "equipTrail" else "equipAura",if equipped then "" else item.id)
                    else chosenAura=item.id open("auraConfirm") end
                end,
                onInfo=function() chosenAura=item.id open("auraInfo") end}) -- BD-1144: the Info word of the price card (read-only page, no buying there)
        end
        if toybox then return end -- BD-1178: no footer line and no page arrows (the wallet is in the header, the grid scrolls)
        local footerY=if touch then math.max(bodyH-targetHeight,cardsY+cardsHeight+12) else 402-targetHeight
        if isTrail then
            -- BD-334: the arrow that cannot go further is dimmed and inert (page 1 "<", page 4 ">").
            button(body,"<",0,footerY,110,targetHeight,if trailPage<=1 then C.card else C.blue,function() if trailPage<=1 then return end trailPage=math.max(1,trailPage-1) open("auras") end).TextTransparency=if trailPage<=1 then .6 else 0
            button(body,">",714,footerY,110,targetHeight,if trailPage>=4 then C.card else C.blue,function() if trailPage>=4 then return end trailPage=math.min(4,trailPage+1) open("auras") end).TextTransparency=if trailPage>=4 then .6 else 0
        end
        label(body,(if hintInFooter then require(Shared.FtueP1).NoCrystalsHint else "Level "..num("AccountLevel").." • "..num("Crystals").." Crystals")..(if isTrail then " • "..trailPage.." / 4" else ""),115,footerY,590,targetHeight,21,C.gold)
    elseif name=="oddsSimple" then
        -- BD-270: short, kid-readable odds (src/shared/OddsCopy). Every group adds up to 100%.
        local OddsCopy=require(Shared.OddsCopy)
        local upgradeOdds=oddsLevelOverride~=nil
        heading.Text,header.BackgroundColor3=if upgradeOdds then "Upgrade Chances" else "Egg Chances",C.blue
        local groups=if upgradeOdds then OddsCopy.upgradeGroups(oddsLevelOverride :: number) else OddsCopy.eggGroups(progression().conditionLevel or 0,require(Shared.FtueRules).safeEggsLeftView(require(Shared.FtueRules).collectionCopies(decoded("CollectionJson","{}")),num("ActiveChestCount"),num("QueuedEggsWaiting"))) -- BD-365: the safe-eggs line only while true
        if Config.MenusCohesionEnabled==true then -- BD-1237 (docs/240 step 4): kid words on a cream panel, the exact numbers one tap away
            local notes=OddsCopy.notes(not upgradeOdds)
            if not upgradeOdds then for _,note in OddsCopy.freeEggNotes(Config.SecretSpeciesEnabled==true and #require(Shared.SecretSpeciesConfig).readyIds()>0) do table.insert(notes,note) end end
            return require(script.Parent.MenusCohesion).chances({body=body,groups=groups,notes=notes,exact=function() open("eggOdds") end,back=function() open(if upgradeOdds then "conditionConfirm" else "eggPurchase") end})
        end
        local list=Instance.new("ScrollingFrame") list.Name,list.BackgroundTransparency,list.BorderSizePixel,list.Size,list.ScrollBarThickness,list.ZIndex,list.Parent="OddsSimple",1,0,UDim2.fromOffset(824,308),8,24,body
        local lineY=0
        for _,group in groups do
            label(list,group.title,10,lineY,790,34,26,C.gold) lineY+=36
            for _,row in group.rows do
                label(list,row.name,30,lineY,520,30,22).TextXAlignment=Enum.TextXAlignment.Left
                label(list,row.text,560,lineY,220,30,22,C.blue).TextXAlignment=Enum.TextXAlignment.Right
                lineY+=32
            end
            if group.note then local nh=fitH(group.note,OddsCopy.NoteTextSize,790,28) label(list,group.note,10,lineY,790,nh,OddsCopy.NoteTextSize) lineY+=nh+2 end -- BD-1103: the box grows with the text on a small window
            label(list,"Total: 100%",10,lineY,790,26,17,C.gold) lineY+=36
        end
        for _,note in OddsCopy.notes(not upgradeOdds) do local nh=fitH(note,19,790,28) label(list,note,10,lineY,790,nh,19) lineY+=nh+4 end
        -- BD-606: a line about the secret dino in FREE eggs, only while one can drop
        if not upgradeOdds then for _,note in OddsCopy.freeEggNotes(Config.SecretSpeciesEnabled==true and #require(Shared.SecretSpeciesConfig).readyIds()>0) do local nh=fitH(note,19,790,28) label(list,note,10,lineY,790,nh,19) lineY+=nh+4 end end
        list.CanvasSize=UDim2.fromOffset(0,lineY)
        button(body,"MORE DETAILS",0,322,402,math.max(64,45/viewportScale()),C.blue,function() open("eggOdds") end).TextSize=20
        button(body,"BACK",422,322,402,math.max(64,45/viewportScale()),C.blue,function() open(if upgradeOdds then "conditionConfirm" else "eggPurchase") end)
    elseif name=="eggOdds" then
        heading.Text,header.BackgroundColor3="Egg Chances",C.blue
        local level=oddsLevelOverride or progression().conditionLevel or 0
        local lines=ShopOdds.lines(level)
        if Config.MenusCohesionEnabled==true then return require(script.Parent.MenusCohesion).exact({body=body,lines=lines,outcomes=function() open("eggOutcomes") end,back=function() open("auras") end}) end -- BD-1237
        local list=Instance.new("ScrollingFrame") list.Name,list.BackgroundTransparency,list.BorderSizePixel,list.Size,list.CanvasSize,list.ScrollBarThickness,list.ZIndex,list.Parent="EggOdds",1,0,UDim2.fromOffset(824,308),UDim2.fromOffset(0,#lines*46),8,24,body
        local lineY=0
        for _,line in lines do
            local lineHeight=if #line>95 then 88 elseif #line>60 then 66 else 44
            require(Shared.RarityWord).paintLabel(label(list,line,10,lineY,790,lineHeight,21)) -- BD-1120: "Rainbow (Epic): 1%" shows Epic in its colour
            lineY+=lineHeight+2
        end
        list.CanvasSize=UDim2.fromOffset(0,lineY)
        button(body,"All outcomes",0,322,402,math.max(64,45/viewportScale()),C.blue,function() open("eggOutcomes") end).TextSize=20
        button(body,"Back",422,322,402,math.max(64,45/viewportScale()),C.blue,function() open("auras") end)
    elseif name=="eggOutcomes" then
        heading.Text,header.BackgroundColor3="Final Egg Outcomes",C.blue
        EggOutcomeView.add(body,outcomeState,oddsLevelOverride or progression().conditionLevel or 0,
            math.max(64,45/viewportScale()),function() open("eggOutcomes") end,function() open("eggOdds") end)
    elseif name=="eggPurchase" or name=="conditionConfirm" then
        local p=progression()
        local upgrade=ProgressionConfig.ConditionUpgrades[(p.conditionLevel or 0)+1]
        local isEgg=name=="eggPurchase"
        heading.Text,header.BackgroundColor3=if isEgg then "Buy Random Egg?" else "Upgrade Conditions?",C.gold
        local price=if isEgg then ProgressionConfig.RandomEggPrice elseif upgrade then upgrade.price else 0
        local OddsCopy=require(Shared.OddsCopy)
        if Config.MenusCohesionEnabled==true then -- BD-1237 (docs/240 step 4): cream panels, CONFIRM the one green button, Chances and CANCEL grey
            local Rules=require(Shared.MenusCohesionRules)
            local line=if isEgg then OddsCopy.hatchSentence(p.conditionLevel or 0) else OddsCopy.upgradeUnlock(if upgrade then upgrade.requiredLevel else nil,num("AccountLevel"))..(if upgrade then " Only new eggs get better chances." else "")
            return require(script.Parent.MenusCohesion).confirm({body=body,picture="egg",title=if isEgg then "Random Egg" else "Better eggs",
                rows={{"Price",Rules.grouped(price).." Crystals"},{"After",Rules.grouped(num("Crystals")-price)}},line=line,buttons={
                {"Chances",function() oddsLevelOverride=if isEgg then nil else (if upgrade then upgrade.level else nil) outcomeState={page=1,filters={}} open("oddsSimple") end,false},
                {"CANCEL",function() open("auras") end,false},
                {"CONFIRM",function() transact(if isEgg then "buyEgg" else "upgradeCondition",if isEgg then "random" elseif upgrade then tostring(upgrade.level) else "") open("auras") end,true}}})
        end
        if isEgg or not upgrade then art(body,"egg",20,15,200)
        else -- BD-303: show the egg whose chance grows most, not a plain egg
            local tile=box(body,20,15,200,175,Color3.fromRGB(122,148,112):Lerp(C.panel,.25),24)
            local view=ModelPreview.add(tile,"egg")
            view:SetAttribute("InspectZoom",1.6)
            EggAppearance.apply(view,EggGenetics.neutral(OddsCopy.biggestGain(upgrade.level-1,upgrade.level)),true)
        end
        label(body,price.." Crystals\nBalance after: "..(num("Crystals")-price),260,10,550,80,27,C.gold)
        label(body,if isEgg then OddsCopy.hatchSentence(p.conditionLevel or 0) else OddsCopy.upgradeUnlock(if upgrade then upgrade.requiredLevel else nil,num("AccountLevel"))..(if upgrade then " Only new eggs get better chances." else ""),260,105,550,95,23)
        if not isEgg and upgrade then
            local parts={} local newOdds=ShopOdds.conditionPercents(upgrade.level) for i,row in ProgressionConfig.Conditions do table.insert(parts,row.name.." "..string.format("%g",newOdds[i]).."%") end
            label(body,table.concat(parts," • "),0,213,824,60,21,C.blue)
        end
        -- BD-270: the odds button sits before every random, crystal-costing action (egg purchase and condition upgrade).
        button(body,"Chances",0,300,250,math.max(64,45/viewportScale()),C.blue,function()
            oddsLevelOverride=if isEgg then nil else (if upgrade then upgrade.level else nil)
            outcomeState={page=1,filters={}} open("oddsSimple")
        end).TextSize=20
        button(body,"CONFIRM",270,300,270,math.max(64,45/viewportScale()),C.accent,function()
            transact(if isEgg then "buyEgg" else "upgradeCondition",if isEgg then "random" elseif upgrade then tostring(upgrade.level) else "") open("auras")
        end)
        button(body,"CANCEL",560,300,264,math.max(64,45/viewportScale()),C.red,function() open("auras") end)
    elseif name=="auraConfirm" then
        local isTrail=cosmeticTab=="trails"
        local item=ProgressionRules.item(if isTrail then ProgressionConfig.Trails else ProgressionConfig.Auras,chosenAura)
        heading.Text,header.BackgroundColor3=if isTrail then "Buy Trail?" else "Buy Aura?",C.purple
        local ToyboxPage=require(script.Parent.ShopToyboxPage) -- BD-1178: on the Toybox page the popup sits on a cream panel with dark words (no text on studs)
        local onPanel=ToyboxPage.active()
        if onPanel then ToyboxPage.panel(body,0,require(Shared.ToyboxShop).usableWidth(require(script.Parent.ModalCompact).bodyWidth(),require(script.Parent.ModalCompact).model().mode=="compact"),require(script.Parent.ModalCompact).bodyHeight()) end
        art(body,(if isTrail then "trail_" else "aura_")..item.id,30,25,220)
        local nameLine=label(body,item.name.." • "..(if isTrail then "Cosmetic trail" else (UIFormat.boost("Growth",item.growth) or "Growth")),290,24,510,70,29)
        local priceLine=label(body,item.price.." Crystals\nBalance after purchase: "..(num("Crystals")-item.price),290,125,510,90,25,C.gold)
        if onPanel then ToyboxPage.ink(nameLine) ToyboxPage.ink(priceLine) end
        local buyH=buttonH(57) -- BD-1103: BUY and CANCEL never touch, however big the 44 px floor makes them
        local toybox=Theme.Toybox and Theme.Toybox.Kit.ready(require(Shared.AssetSlots).Images,"card") and require(Shared.ToyboxShop).confirm(item.name,isTrail) or nil -- BD-1178 (docs/231): "Buy X?" and "Not now", same buttons
        if toybox then heading.Text=toybox.title end
        -- BD-1463 (Studio QA 2026-12-11, 667 x 375): stacked, CANCEL sat at y 338 of a 317 px canvas (only a scroll showed it). When the stack does not
        -- fit the body that is on screen, BUY and CANCEL sit side by side, both as tall as BUY, on the bottom of the visible body.
        local cancelH=buttonH(45)
        local bodyH=require(script.Parent.ModalCompact).bodyHeight()
        local stacked=261+buyH+19+cancelH<=bodyH
        local rowY=if stacked then 261 else math.min(261,bodyH-buyH-6)
        button(body,if toybox then toybox.buy else (if isTrail then "BUY TRAIL" else "BUY AURA"),290,rowY,if stacked then 510 else 250,buyH,C.accent,function() transact(if isTrail then "buyTrail" else "buyAura",item.id) open("auras") end)
        if stacked then
            button(body,if toybox then toybox.cancel else "CANCEL",290,261+buyH+19,510,cancelH,if toybox then C.card else C.red,function() open("auras") end)
        else
            button(body,if toybox then toybox.cancel else "CANCEL",550,rowY,250,buyH,if toybox then C.card else C.red,function() open("auras") end)
        end
    elseif name=="auraInfo" then
        -- BD-1118 / BD-1144 (docs/202 R3, docs/213): the read-only details page behind the Info word of a price card. The name in its tier colour, the short
        -- lines of ShopPreview.infoLines with the rarity word coloured (RarityWord), a Back button and NO buy button: buying stays on auraConfirm.
        local isTrail=cosmeticTab=="trails"
        local item=ProgressionRules.item(if isTrail then ProgressionConfig.Trails else ProgressionConfig.Auras,chosenAura)
        local p=progression()
        local owned=if isTrail then (p.trails or {}) else p.auras
        local equippedId=if isTrail then p.equippedTrail or "" else p.equippedAura
        heading.Text,header.BackgroundColor3=if isTrail then "About this trail" else "About this aura",C.purple
        art(body,(if isTrail then "trail_" else "aura_")..item.id,30,25,220)
        local RarityWord=require(Shared.RarityWord)
        local _,tierColour=RarityWord.get(item.rarity)
        local nameH=fitH(item.name,29,510,40)
        label(body,item.name,290,24,510,nameH,29,tierColour).Name="InfoName"
        local lineY=24+nameH+8
        local lines=require(Shared.ShopPreview).infoLines(item,isTrail,{owned=owned[item.id]==true,equipped=equippedId==item.id},if isTrail then nil else UIFormat.boost("Growth",item.growth))
        for i,line in lines do
            local lh=fitH(line,22,510,30)
            local l=label(body,line,290,lineY,510,lh,22) l.Name="InfoLine"..i l.TextXAlignment=Enum.TextXAlignment.Left
            RarityWord.paintLabel(l)
            lineY+=lh+4
        end
        button(body,"BACK",290,math.max(lineY+12,261),510,buttonH(45),C.blue,function() open("auras") end).Name="InfoBack"
    elseif name=="potions" then
        heading.Text,header.BackgroundColor3="Potion Shop",C.accent
        local p=progression()
        -- BD-051: server-clock rotation. Offers/stock come from the shared deterministic rules; the server re-checks every purchase.
        local window=ProgressionRules.shopWindow(workspace:GetServerTimeNow())
        potionChoice.window=window
        -- BD-1296 (docs/246 slice 2): with Config.MenusSaeFrameEnabled the shop is the kit window (PotionSaeShop); flag off = this line does nothing
        if Config.MenusSaeFrameEnabled==true and require(script.Parent.PotionSaeShop).build(body,{p=p,window=window,close=closeModal,
            onBuy=function(item) potionChoice.id=item.id open("potionConfirm") end,
            onUse=function(item)
                potionChoice.id=item.id
                local buff=p.buffs[item.kind]
                if buff and buff.expiresAt>workspace:GetServerTimeNow() then open("potionReplace") else transact("usePotion",item.id,false) end
            end,
            onTab=function(tab) -- the shop tabs on the rail: Featured = the Crystal Shop landing, the others its pages
                Sfx.play("ui_click")
                local ShopTiles=require(script.Parent.ShopTiles)
                if tab=="featured" then ShopTiles.enter(require(Shared.FtueP1).shopTabs(num("AccountLevel"))) else ShopTiles.landing=false cosmeticTab=tab end
                open("auras")
            end,
            rerender=function() Sfx.play("ui_click") body:ClearAllChildren() render("potions") end,
            restocked=function()
                if isActive()~="potions" then return end
                notify("Potion shop restocked",C.blue,{key="potion_restock",icon="potion_speed_Common"}) Sfx.play("shop_refresh")
                body:ClearAllChildren() render("potions")
            end}) then return end
        -- BD-1205 (docs/236): with Config.ToyboxUIEnabled the Potion Shop is drawn by PotionToyboxPage (cream cards that fill the body, green crystal buy buttons,
        -- the owned potions on a cream panel); flag off = every line below runs as before.
        local PotionToybox=if Theme.Toybox then require(script.Parent.PotionToyboxPage) else nil
        local restock: any
        if PotionToybox then
            local compact=require(script.Parent.ModalCompact)
            local parts=compact.parts()
            restock=PotionToybox.build({label=label,button=button,art=art},body,header,{scale=viewportScale(),
                bodyW=require(Shared.ToyboxShop).usableWidth(compact.bodyWidth(),compact.model().mode=="compact"),bodyH=compact.bodyHeight(),
                p=p,window=window,crystals=num("Crystals"),closeSide=if parts then parts.closeButton.Size.X.Offset else 48,
                onBuy=function(item) potionChoice.id=item.id open("potionConfirm") end,
                onUse=function(item)
                    potionChoice.id=item.id
                    local buff=p.buffs[item.kind]
                    if buff and buff.expiresAt>workspace:GetServerTimeNow() then open("potionReplace") else transact("usePotion",item.id,false) end
                end}).restock
        else
            restock=label(body,"",0,0,824,32,21,C.gold)
        end
        local function header_text()
            local left=math.max(0,math.ceil(ProgressionRules.shopEndsAt(window)-workspace:GetServerTimeNow()))
            restock.Text=if PotionToybox then require(Shared.TimerWords).restockIn(left) else require(Shared.TimerWords).restock(num("Crystals"),left,Config.TimerChipsEnabled==true) -- BD-1124: "New in 25 s" with the flag on
        end
        header_text()
        task.spawn(function()
            while restock.Parent and isActive()=="potions" do
                task.wait(1)
                if not restock.Parent or isActive()~="potions" then return end
                if ProgressionRules.shopWindow(workspace:GetServerTimeNow())~=window then
                    notify("Potion shop restocked",C.blue,{key="potion_restock",icon="potion_speed_Common"}) Sfx.play("shop_refresh")
                    body:ClearAllChildren() render("potions") return
                end
                header_text()
            end
        end)
        -- docs/68: 6 offers in a 3x2 grid plus the owned list scroll together, so the panel fits a phone landscape (UIScale) and desktop.
        -- BD-1103: every height below is the old design number on a desktop window; on a small window the text and button floors (14 / 44 px) make the parts taller, so
        -- the card, the row pitch and everything under the grid follow (a hint over the second row, a price over a name and a USE row under the hint were the slips).
        if not PotionToybox then -- BD-1205: the Toybox page above is the whole screen; the lines up to the matching `end` are the old page (not re-indented)
        local potionOffers=ProgressionRules.shopOffers(window)
        local nameH,leftH,btnH,useH=math.max(24,textPx(19)+5),math.max(20,textPx(16)+4),buttonH(44),buttonH(44)
        local descH=36
        for _,offer in potionOffers do
            local item=ProgressionRules.item(ProgressionConfig.Potions,offer.id)
            descH=math.max(descH,fitH(UIFormat.potion(item.kind,item.multiplier,item.duration),16,186,36))
        end
        local cardH=2+nameH+descH+leftH+2+btnH+4 -- 132 on a desktop window
        local pitch=cardH+8
        local scrollerH=math.max(368,(if require(script.Parent.ModalCompact).model().mode=="compact" then require(script.Parent.ModalCompact).bodyHeight() else 402)-34)
        local scroller=Instance.new("ScrollingFrame")
        scroller.Name="PotionScroll"
        scroller.Position,scroller.Size,scroller.BackgroundTransparency=UDim2.fromOffset(0,34),UDim2.fromOffset(824,scrollerH),1
        scroller.BorderSizePixel,scroller.ScrollBarThickness,scroller.ZIndex,scroller.Parent=0,8,body.ZIndex+1,body
        scroller.ScrollingDirection=Enum.ScrollingDirection.Y
        local rarityColor=Theme.RarityColors
        local function bottle(item) return "potion_"..item.kind.."_"..item.rarity end -- native vector bottle (PotionArt): shape = effect, trim/glow/pips = rarity
        for i,offer in potionOffers do
            local item=ProgressionRules.item(ProgressionConfig.Potions,offer.id)
            local left=ProgressionRules.shopRemaining(p,window,offer.id)
            local x=((i-1)%3)*276 local y=math.floor((i-1)/3)*pitch
            local color=rarityColor[item.rarity] or C.accent
            -- BD-267: shared card states (Normal / Sold out): src/shared/ShopCardState + src/client/ShopCard.
            local ShopCardState,ShopCard=require(Shared.ShopCardState),require(script.Parent.ShopCard)
            local look=ShopCardState.look({left=left,buyButton=item.price.." Crystals"},item.price.." Crystals")
            local card=box(scroller,x,y,264,cardH,ShopCard.cardColor(C.card:Lerp(color,.28),look),24)
            art(card,bottle(item),6,8,64)
            label(card,item.name,74,2,186,nameH,19,color)
            label(card,UIFormat.potion(item.kind,item.multiplier,item.duration),74,2+nameH,186,descH,16)
            label(card,if left>0 then left.." left" else look.caption,74,2+nameH+descH,186,leftH,16,ShopCard.captionColor(look))
            local buy=button(card,look.buttonText,8,2+nameH+descH+leftH+2,248,btnH,color:Lerp(C.panel,.45),function() -- docs/114 s4.4: 44 px target
                if left>0 then potionChoice.id=item.id open("potionConfirm") end
            end)
            ShopCard.styleButton(buy,look,color:Lerp(C.panel,.45))
            buy.TextSize=16
        end
        local hintY,hintH,titleH=2*pitch-2,math.max(20,textPx(15)+5),math.max(22,textPx(18)+4)
        label(scroller,"Rarer potions show up less often.",0,hintY,824,hintH,15,C.gold):SetAttribute("TextKind","note") -- BD-1119: a hint (note, 14 px floor)
        label(scroller,"Your potions (tap to use)",0,hintY+hintH,824,titleH,18,C.gold)
        local listY=hintY+hintH+titleH+2 -- 322 on a desktop window
        local slot=0
        for _,item in ProgressionConfig.Potions do
            local owned=p.potions[item.id] or 0
            if owned>0 then
                local x=(slot%3)*276 local y=listY+math.floor(slot/3)*(useH+6)
                slot+=1
                local useButton=button(scroller,item.name.." x"..owned.."  USE",x,y,264,useH,C.purple,function()
                    potionChoice.id=item.id
                    local buff=p.buffs[item.kind]
                    if buff and buff.expiresAt>workspace:GetServerTimeNow() then open("potionReplace") else transact("usePotion",item.id,false) end
                end)
                useButton.TextSize=16
                -- BD-101: the owner's potion icon beside the name (a sibling above the button, so the text keeps its own padding);
                -- no valid image id -> no icon and the button looks exactly as before.
                if require(Shared.PotionArt).icon(scroller,item.id,UDim2.fromOffset(34,34),UDim2.fromOffset(x+5,y+useH/2),useButton.ZIndex+1) then
                    local pad=Instance.new("UIPadding") pad.PaddingLeft=UDim.new(0,40) pad.Parent=useButton
                end
            end
        end
        if slot==0 then label(scroller,"Buy a potion above to use it",0,listY,824,math.max(32,textPx(18)+6),18) end
        scroller.CanvasSize=UDim2.fromOffset(0,listY+math.max(1,math.ceil(slot/3))*(useH+6)+8)
        end -- BD-1205: if not PotionToybox
    elseif name=="potionConfirm" or name=="potionReplace" then
        local item=ProgressionRules.item(ProgressionConfig.Potions,potionChoice.id)
        local replacing=name=="potionReplace"
        heading.Text,header.BackgroundColor3=if replacing then "Replace Active Potion?" else "Buy Potion?",C.accent
        local onPanel=Theme.Toybox~=nil -- BD-1205: on the Toybox look the confirm sits on a cream panel with dark words (no text on studs), CANCEL is grey, not red
        local TP=require(script.Parent.ShopToyboxPage)
        local compact=require(script.Parent.ModalCompact)
        if onPanel then TP.panel(body,0,require(Shared.ToyboxShop).usableWidth(compact.bodyWidth(),compact.model().mode=="compact"),compact.bodyHeight()) end
        art(body,"potion_"..item.kind.."_"..item.rarity,30,22,220)
        local nameLine=label(body,item.name.." • "..UIFormat.potion(item.kind,item.multiplier,item.duration),290,15,510,62,28)
        local priceLine=label(body,if replacing then "Using this ends your old "..item.kind.." potion" else UIFormat.duration(item.duration).." • "..item.price.." Crystals\nBalance after purchase: "..(num("Crystals")-item.price),290,101,510,135,24,C.gold)
        if onPanel then TP.ink(nameLine) TP.ink(priceLine) end
        local buyH=buttonH(58) -- BD-1103: BUY and CANCEL never touch
        button(body,if replacing then "Replace" else "BUY POTION",290,263,510,buyH,C.accent,function()
            if replacing then transact("usePotion",item.id,true) else transact("buyPotion",item.id.."@"..potionChoice.window,false) end
            open("potions")
        end)
        button(body,"CANCEL",290,263+buyH+18,510,buttonH(44),if onPanel then C.card else C.red,function() open("potions") end)
    end
end

return Shop
