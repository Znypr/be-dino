# Owner playtest: progression, fixed rarity and access cleanup (2026-12-17)

Provisional, **not a released balance**. ProgressionCurveV2Enabled is off in development/default and on in playtest/rehearsal. No live publish. This branch is based on main 1dfdff2, not the owner's newer local Studio HUD.

| Rarity | Normal catch strength | Normal pen crystals/s | Wild roll % |
|---|---:|---:|---:|
| Common | 30 | 0.5 | 86 |
| Uncommon | 125 | 2 | 11 |
| Rare | 500 | 8 | 2.4 |
| Epic | 2,000 | 32 | 0.5 |
| Legendary | 7,750 | 128 | 0.09 |
| Mythic | 30,000 | 512 | 0.009 |
| Secret | 125,000 | 2,048 | 0.001 |

Capture and pen size multipliers: Tiny .8, Small .9, Normal 1, Big 1.35, Gigantic 2, Jurassic 3. Physical size/collider stays on its existing curve. Growth strength uses GrowthScore / GrowthPerFood, not the capped body scale. Existing species keep their canonical tier except T-Rex is Mythic (only), Spinosaurus/Mosasaurus Legendary only. Each wild rarity rolls from exactly one species pool; no adaptive rarity or weather rarity boost in V2. Announced Legendary/Mythic/Secret are normal size for now. Pen income uses actual identity stage and wild traits with diminishing returns; combined size/trait multiplier stays below 3.15, so maxed lower rarity cannot exceed weakest next rarity. Micro/Giant/Titan/Colossal aliases are supported for pen income; old saved pen accrual is paid at the old rate on the first V2 refresh. Pen extension prices are x30, shop costs still require an economy pass. The existing UI uses server rates, now shown /s on the pen panel/sign with V2. Equip Best sends one reserved command, server ranks all owned dinos and clears manual picks/out in the lease-checked transaction; no mass remote requests. No automatic swaps on normal Equip.

Wild population capped at 80 server-wide and 16 in a player's radius. Food has a bounded density pass that can double existing valid ground pickups to at most 7200; no authored layout changes. Actual counts/pacing/phone performance require Studio checks. Larger island and authored map regeneration are not included; enlarging the boundary alone would leave unpopulated land and may overlap home plots. Owner's screenshots show a different build (circle Q/V, rate per second, Micro size); exact M/menu and teleport shortcuts not found in current main. Owner/admin only: remove unpublished-Studio blanket authorization; explicit Roblox user IDs, experience creator, or group rank 255 only; local test clients never admins. Gate art preview and screen tour as well. F2 stays owner-only. Existing legitimate Home flow stays; icon-only Home/Chomp in current source.

Acceptance: test fresh and old saves (no retroactive income; no reset), full pen and full herd with excluded better dino (one swap transaction; idempotent retry); test T-Rex across biomes (only Mythic), Legendary/Gigantic vs Common/Jurassic, high rarity power attainable without changing model scale; confirm non-admin client F2 and direct remote denied, owner retains panel; measure food per minute, actual common density and fps on mobile; test buttons at phone/desktop resolutions. No Roblox Studio run performed from this environment.
