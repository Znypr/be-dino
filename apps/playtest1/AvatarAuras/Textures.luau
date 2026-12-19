-- GPU sprite sheets baked from the v76 lab. Only assigned textures are fetched.
local T={
    Wing=Content.fromUri("rbxassetid://99751587034178"),
    Heat=Content.fromUri("rbxassetid://110784319379881"),
    Glow=Content.fromUri("rbxassetid://122713315375810"),
    Violet=Content.fromUri("rbxassetid://77726373803769"),
    Gold=Content.fromUri("rbxassetid://86381454888431"),
    Ribbon=Content.fromUri("rbxassetid://76721578983485"),
    Pillar=Content.fromUri("rbxassetid://111281342199909"),
    dial_outer=Content.fromUri("rbxassetid://71766691597040"),
    dial_inner=Content.fromUri("rbxassetid://94670010932847"),
    dial_flares=Content.fromUri("rbxassetid://71054894294808"),
    Shadow=Content.fromUri("rbxassetid://133149893856256"),
    Torn=Content.fromUri("rbxassetid://112537752620703"),
    Wind=Content.fromUri("rbxassetid://109442793286575"),
    Winter=Content.fromUri("rbxassetid://98943507161534"),
    Fire=Content.fromUri("rbxassetid://126139190536793"),
    Ocean=Content.fromUri("rbxassetid://131948932640278"),
    Blossom=Content.fromUri("rbxassetid://108239496793639"),
    Gust=Content.fromUri("rbxassetid://109636005134847"),
    Fog=Content.fromUri("rbxassetid://123520432296299"),
    FogB=Content.fromUri("rbxassetid://71234252251342"),
}
local function tile(image,x,y,w,h)
    return {image=image,offset=Vector2.new(x,y),size=Vector2.new(w,h)}
end
local tiles={
    eclipse=tile(T.Shadow,0,0,384,384),
    wisp=tile(T.Shadow,392,0,256,256),
    wisp2=tile(T.Shadow,656,0,256,256),
    dial=tile(T.Shadow,0,392,384,384),
    timeGlint=tile(T.Shadow,392,392,96,96),
    AshVeil1=tile(T.Shadow,496,392,192,192),
    AshVeil2=tile(T.Shadow,696,392,192,192),
    AshVeil3=tile(T.Shadow,0,784,192,192),
    PlumeCuts=tile(T.Torn,0,0,384,384),
    NullSlash=tile(T.Torn,392,0,192,192),
    NullFlare=tile(T.Torn,592,0,192,192),
    quill=tile(T.Torn,792,0,192,192),
    StormCircuit=tile(T.Torn,0,392,192,192),
    StormRing=tile(T.Torn,200,392,384,384),
    arcflash=tile(T.Torn,592,392,128,128),
    Swell=tile(T.Wind,0,0,640,384),
    Curl=tile(T.Wind,0,392,640,384),
    spire=tile(T.Wind,648,392,160,160),
    crownGem=tile(T.Wind,816,392,96,96),
    LeafLight=tile(T.Wind,0,784,128,128),
    petal=tile(T.Wind,136,784,128,128),
    iceSeal=tile(T.Winter,0,0,384,384),
    iceWake=tile(T.Winter,392,0,384,384),
    rime=tile(T.Winter,0,392,320,320),
    frost=tile(T.Winter,328,392,256,256),
    iceRay=tile(T.Winter,592,392,192,192),
    coldFog=tile(T.Winter,792,392,224,224),
    SolarDisc=tile(T.Fire,0,0,384,384),
    SolarEdge=tile(T.Fire,392,0,384,384),
    SunWheel=tile(T.Fire,0,392,384,384),
    WindLeaves=tile(T.Fire,392,392,384,384),
    SunStar=tile(T.Fire,784,392,192,192),
    Cinder=tile(T.Fire,0,784,64,64),
    TidePool=tile(T.Ocean,0,0,384,384),
    Undertow=tile(T.Ocean,392,0,384,384),
    Refraction=tile(T.Ocean,0,392,320,320),
    Sunshaft=tile(T.Ocean,328,392,128,128),
    Bubble=tile(T.Ocean,464,392,80,80),
    spray=tile(T.Ocean,552,392,256,256),
    SakuraWood=tile(T.Blossom,0,0,896,576),
    SakuraGold=tile(T.Blossom,0,584,384,384),
    SakuraSeal=tile(T.Blossom,392,584,384,384),
    SakuraPetal=tile(T.Blossom,784,584,80,80),
    SakuraBloom=tile(T.Blossom,872,584,128,128),
    PetalCurrent1=tile(T.Gust,0,0,768,288),
    PetalCurrent2=tile(T.Gust,0,296,768,288),
    PetalCurrent3=tile(T.Gust,0,592,768,288),
    umbra=tile(T.Fog,0,0,256,256),
    umbra2=tile(T.FogB,0,0,256,256),
    mantle=T.Wing, SunCurl=T.Heat, SunPlume=T.Heat, SunWisp=T.Heat,
}
function T.rect(name)
    return assert(tiles[name],name)
end
function T.apply(label,tileInfo)
    label.ImageContent=tileInfo.image
    label.ImageRectOffset=tileInfo.offset
    label.ImageRectSize=tileInfo.size
end
return T
