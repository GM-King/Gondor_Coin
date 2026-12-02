local E = {}
local now = 1796200000
GetServerTime = function() return now end
GetNormalizedRealmName = function() return "" end
GetRealmName = function() return "" end
UnitName = function() return "Test-Member" end
UnitGUID = function() return "Player-6801-ABCD" end
for _, file in ipairs({"Model","PvP","Market","Sync"}) do
    assert(loadfile(addonPath .. "/" .. file .. ".lua"))("Gondor_Coin_Exchange", E)
end
E.portfolio = {trades={}}
E.market = {latest={},history={},valuations={},ranks={}}
E.marketKey = "3:PvP:Horde"
E.active = true
E.name = function(id) return tostring(id) end
E.refresh = function() end
GondorPvPCharacter = {receipts={{requester="guildmate",time=now,amount=10}}}
assert(E.earned() == 10)
if pvpPath then
    CreateFrame = function() return {RegisterEvent=function() end,SetScript=function() end} end
    local GP = {db=GondorPvPCharacter, guildName="Gondor Calls For Raid"}
    GP.db.kosReceipts = {legacy={id="legacy",owner="test-member",victim="opponent-oak",time=now-60}}
    local function death(reporter, sequence, at)
        return {id=reporter..":"..at..":"..sequence,reporter=reporter,victim="opponent-oak",
            author=reporter,listing="listing",previous=0,time=at}
    end
    local nearby = death("test-member",1,now-10)
    local duplicate = death("other-member",1,now-9)
    local separate = death("test-member",2,now-3)
    local scope = {deathObservations={
        [nearby.id]={["test-member"]=nearby},
        [duplicate.id]={["test-member"]=duplicate,["other-member"]=duplicate},
        [separate.id]={["test-member"]=separate},
    }}
    GondorPvPKoS = {["gondor calls for raid@CAMWOWAU1Realm2PvP"]=scope}
    for _, file in ipairs({"Network","KoS","KoSDeaths"}) do
        assert(loadfile(pvpPath .. "/" .. file .. ".lua"))("Gondor_PvP", GP)
    end
    GP.KoS.store = scope
    assert(GP.Network.Points()==25 and E.earned()==GP.Network.Points())
    GP.db.kosReceipts, GondorPvPKoS = nil, nil
end
local stamp = now-70
do
    local originalMarket = E.market
    E.market = {
        latest={[101]={price=500},[102]={price=200},[103]={price=300},[104]={price=0}},
        valuations={[104]={price=400}},
    }
    local positions = {[101]={qty=1},[102]={qty=-2},[103]={qty=0},[104]={qty=2}}
    local rows = E.marketRows("",positions,true,1)
    assert(#rows==3 and rows[1].id==102 and rows[2].id==104 and rows[3].id==101)
    E.portfolio.pins = {[101]=true, [105]=true}
    rows = E.marketRows("",positions,false,1)
    assert(rows[1].id==101 and rows[2].id==105 and rows[3].id==102)
    rows = E.marketRows("10",positions,false,2)
    assert(#rows==5 and rows[1].id==101 and rows[3].id==104 and rows[5].id==102)
    rows = E.marketRows("10",positions,true,2)
    assert(#rows==3 and rows[1].id==101 and rows[3].id==102)
    rows = E.marketRows("02",positions,false,0)
    assert(#rows==1 and rows[1].id==102)
    E.portfolio.pins, E.market = nil, originalMarket
end
local sample = {at=stamp,price=10000,units=101}
E.applyScan(stamp,{[2770]=sample,[2771]=sample,[2772]=sample})
assert(E.quote(2770,stamp+86399))
assert(not E.quote(2770,stamp+86400))
assert(E.quote("METALS",now).price == 30000)
assert(E.trade({id=2770,qty=2,price=10000,at=stamp,serial=0},now))
assert(not E.trade({id=2770,qty=2,price=10000,at=stamp,serial=0},now))
assert(not E.trade({id=2770,qty=-3,price=10000,at=stamp,serial=1},now))
assert(E.trade({id=2770,qty=-1,price=10000,at=stamp,serial=1},now))
assert(E.valuation() == 100000)
E.applyScan(now,{[2770]={at=now,price=20000,units=100}})
assert(not E.quote(2770,now))
assert(not E.quote("METALS",now))
assert(E.valuation() == 110000)
assert(E.market.latest[2771].units == 0)
assert(E.market.valuations[2771] == sample)
assert(#E.candles(E.market.history[2770],E.day,now-86400) == 1)

do
    local originalPortfolio, originalMarket = E.portfolio, E.market
    E.portfolio = {trades={}}
    E.market = {latest={}, valuations={}}
    local id = 12363
    local function mark(price, units, at)
        local quote = {price=price, units=units or 101, at=at or now}
        E.market.latest[id], E.market.valuations[id] = quote, quote
    end
    local function order(qty, action, item)
        item = item or id
        local quote = E.market.latest[item]
        return {id=item, qty=qty, action=action, price=quote.price, at=quote.at, serial=#E.portfolio.trades}
    end
    mark(20000, 100)
    assert(not E.trade(order(-1,"short"),now))
    mark(20000, 101, now-E.day)
    assert(not E.trade(order(-1,"short"),now))
    mark(20000)
    E.market.latest.METALS = E.market.latest[id]
    assert(not E.trade(order(-1,"short","METALS"),now))
    assert(not E.trade(order(-1),now))
    assert(E.trade(order(1),now))
    assert(not E.trade(order(-1,"short"),now))
    assert(E.trade(order(-1),now))
    assert(E.trade(order(-2,"short"),now))
    local positions, cash, locked = E.holdings()
    assert(positions[id].qty == -2 and cash == 140000 and locked == 80000 and E.valuation() == 100000)
    assert(not E.trade(order(-4,"short"),now))
    assert(not E.trade(order(1),now))
    assert(not E.trade(order(3,"cover"),now))
    local pending = order(1,"cover")
    mark(30000)
    assert(not E.trade(pending,now))
    assert(E.valuation() == 80000)
    assert(E.trade(order(-1,"short"),now))
    mark(10000)
    assert(E.trade(order(1,"cover"),now))
    positions, cash, locked = E.holdings()
    assert(positions[id].qty == -2 and positions[id].basis == 46667 and locked == 93334)
    assert(E.valuation() == 140000)
    mark(100000)
    assert(E.trade(order(2,"cover"),now))
    positions, cash, locked = E.holdings()
    assert(positions[id].qty == 0 and positions[id].basis == 0 and cash == -40000 and locked == 0)
    assert(E.valuation() == -40000)
    assert(not E.trade(order(1),now) and not E.trade(order(-1,"short"),now))
    E.portfolio, E.market = originalPortfolio, originalMarket
end

E.lastRoster = {["test-member"]="Test-Member",alt="Alt",third="Third"}
GetNumGuildMembers = function() return 0 end
local group = "0123456789abcdef01234567"
E.receive("GondorCoin2","R|3:PvP:Horde|Alt|"..now.."|100|0|"..group,"GUILD","Alt")
E.receive("GondorCoin2","B|3:PvP:Horde|Test-Member|"..now.."|120|0|"..group,"GUILD","Alt")
E.receive("GondorCoin2","R|3:PvP:Horde|Third|"..now.."|220|0|-","GUILD","Third")
local rows = E.standings()
assert(#rows==2 and rows[1].total==220 and rows[1].rank==1 and rows[2].rank==1)
E.lastRoster.alt = nil
assert(E.standings()[2].total==120)
local old = now-100
E.receive("GondorCoin2","R|3:PvP:Horde|Third|"..old.."|999|0|-","GUILD","Third")
assert(E.standings()[1].total==220)
E.receive("GondorCoin2","Q|3:PvP:Horde|"..now.."|1|2|2770,50,999;","GUILD","Third")
assert(E.market.latest[2770].units == 100)
local packets = {}
C_ChatInfo = {SendAddonMessage=function(prefix, packet, channel)
    packets[#packets+1]={prefix,packet,channel}
end}
E.stopSync()
E.requestHistory(2770)
E.receive("GondorCoin2","K|3:PvP:Horde|2770|"..now..",50,999,0;","GUILD","Third")
assert(E.market.history[2770][2].price==50)
assert(E.market.latest[2770].units==100 and E.market.valuations[2770].price==20000)
E.stopSync()
local remoteAt = now - E.day
E.rememberScan(remoteAt, {[13463]={at=remoteAt,price=50,units=999}})
E.flush()
assert(#packets==1)
E.receive(packets[1][1],packets[1][2],packets[1][3],"Third")
assert(E.market.latest[13463].at==remoteAt)
assert(not E.quote(13463,now))
E.receive("GondorCoin2","P|3:PvP:Horde|"..(now-1).."|1|1|2771,123,124;","GUILD","Third")
assert(E.market.latest[13463].at==remoteAt)
local tasks, published, itemRows = {}, 0, 501
local map = 1454
C_Map = {GetBestMapForUnit=function() return map end,GetMapInfo=function(id)
    return {parentMapID=id==9000 and 1454 or 0}
end}
local auctioneer
UnitFactionGroup = function(unit)
    if unit == "npc" then return auctioneer end
    return "Horde"
end
C_Timer = {After=function(_, action) tasks[#tasks+1]=action end}
C_AuctionHouse = {
    GetNumReplicateItems=function() return itemRows end,
    GetReplicateItemInfo=function(index)
        return nil,nil,2,nil,nil,nil,nil,nil,nil,20,nil,nil,nil,nil,nil,nil,2770
    end,
    GetItemKeyInfo=function() return {isCommodity=true} end,
    MakeItemKey=function(id) return {itemID=id} end,
}
E.ah = true
E.scanStatus = function(message) E.status=message end
map = 1434 -- Stranglethorn Vale is outside the faction market.
assert(not E.marketOpen())
map = 1454
assert(E.marketOpen())
map = 9000
assert(E.marketOpen())
local function drain()
    while #tasks>0 do table.remove(tasks,1)() end
end
local remember = E.rememberScan
E.rememberScan = function(...)
    published=published+1
    remember(...)
end
local requested, delegated = 0, 0
C_AuctionHouse.ReplicateItems = function() requested=requested+1 end
assert(E.startScan():find("Waiting") and requested==1)
E.captureNative()
assert(published==0)
E.ah = false
E.cancelScan()
drain()
assert(published==0 and E.market.latest[2770].units==100)
E.ah, now = true, now+901
assert(E.startScan():find("Waiting") and requested==2)
E.captureNative()
drain()
assert(published==1 and E.market.latest[2770].units==1002)
now = now+901
assert(E.startScan():find("Waiting") and requested==3)
drain()
assert(E.status:find("did not return"))
assert(E.startScan():find("cooldown") and requested==3)

local eventListener
local function emit(event, rows)
    eventListener:ReceiveEvent(event,rows)
end
local replicate = {ScanStart="rs",ScanComplete="rc",ScanFailed="rf"}
local summary = {ScanStart="ss",ScanComplete="sc",ScanFailed="sf"}
local useReplicate = false
local summaryFrame = {InitiateScan=function()
    delegated=delegated+1
    emit(summary.ScanStart)
end}
Auctionator = {
    FullScan={Events=replicate}, IncrementalScan={Events=summary},
    EventBus={Register=function(_, destination, names)
        assert(#names==6 and not eventListener)
        eventListener=destination
    end},
    Config={Get=function() return useReplicate end,Options={REPLICATE_SCAN="replicate"}},
    State={IncrementalScanFrameRef=summaryFrame,FullScanFrameRef={
        CanInitiate=function() return true end,
        InitiateScan=function() emit(replicate.ScanStart) end,
    }},
}
local oldValuation = E.market.valuations[2770]
local oldBalance = E.valuation()
E.useLowestBuyout(E.market)
assert(not E.quote(2770,now) and E.market.valuations[2770]==oldValuation)
assert(E.valuation()==oldBalance and E.market.scanAt==nil)
E.receive("GondorCoin1","Q|3:PvP:Horde|"..now.."|1|1|2770,50,999;","GUILD","Third")
assert(not E.quote(2770,now))
assert(E.startScan():find("Auctionator") and delegated==1 and requested==3)
local rows={
    {itemKey={itemID=2770},minPrice=110,totalQuantity=101},
    {itemKey={itemID=2771},minPrice=200,totalQuantity=100},
}
emit(summary.ScanComplete,rows)
emit(summary.ScanComplete,rows)
drain()
assert(E.quote(2770,now).price==110 and E.quote(2770,now).units==101)
assert(not E.quote(2771,now))
assert(E.status:find("imported 2 commodities") and published==2)
while #packets > 0 do table.remove(packets) end
for _=1,100 do E.flush() end
local sent
for _, packet in ipairs(packets) do
    if packet[1]=="GondorCoin2" and packet[2]:find("2770,110,101;",1,true) then sent=true end
end
assert(sent)
now=now+1
emit(summary.ScanStart)
emit(summary.ScanComplete,rows)
drain()
assert(published==3)
now=now+1
summaryFrame.doingFullScan=true
assert(E.startScan():find("already in progress") and delegated==1)
emit(summary.ScanFailed)
assert(E.status:find("failed") and published==3)

useReplicate=true
itemRows=2
assert(E.startScan():find("Auctionator"))
E.captureNative()
emit(replicate.ScanComplete,{
    {replicateInfo={[3]=1,[10]=50,[17]=2770}},
    {replicateInfo={[3]=100,[10]=10000,[17]=2770}},
})
drain()
assert(published==4 and E.quote(2770,now).price==50 and E.quote(2770,now).units==101)
emit(replicate.ScanStart)
E.cancelScan()
emit(replicate.ScanComplete,rows)
drain()
assert(published==4)
now=now+1
Enum = {ItemClass={Tradegoods=7,Reagent=5}}
C_Item = {
    GetItemInfoInstant=function(id) return id,nil,nil,nil,nil,id==12363 and 7 or 4 end,
    GetItemMaxStackSizeByID=function(id) return id==12363 and 20 or 1 end,
}
C_AuctionHouse.GetItemKeyInfo = function() return {isCommodity=false} end
emit(summary.ScanStart)
emit(summary.ScanComplete,{
    {itemKey={itemID=12363}, minPrice=123000, totalQuantity=135},
    {itemKey={itemID=12364}, minPrice=90000, totalQuantity=400},
})
drain()
assert(E.quote(12363,now).units==135 and E.quote(12363,now).price==123000)
assert(not E.quote(12364,now))
assert(published==5)

local full = false
C_AuctionHouse.HasFullCommoditySearchResults = function() return full end
C_AuctionHouse.GetNumCommoditySearchResults = function() return 2 end
C_AuctionHouse.GetCommoditySearchResultInfo = function(_, index)
    return index==1 and {unitPrice=125000,quantity=100} or {unitPrice=120000,quantity=1}
end
now=now+1
E.captureCommodity(12363)
assert(published==5 and E.quote(12363,now).units==135)
full=true
E.captureCommodity(12363)
assert(published==6 and E.quote(12363,now).price==120000 and E.quote(12363,now).units==101)
for _, neutralMap in ipairs({1434,1446,1452}) do
    map=neutralMap
    assert(not E.marketOpen() and E.startScan():find("faction"))
    emit(summary.ScanStart)
    emit(summary.ScanComplete,rows)
    E.captureCommodity(12363)
    drain()
    assert(published==6)
end
map,auctioneer=1454,"Neutral"
assert(not E.marketOpen())
auctioneer=nil
emit(summary.ScanStart)
emit(summary.ScanComplete,rows)
map=1434
drain()
assert(published==6)
Auctionator = nil

local loader, loads, combat, kind = {}, 0, true, "none"
CreateFrame = function() return loader end
loader.SetScript = function(_,_,fn) loader.event=fn end
loader.RegisterEvent = function() end
InCombatLockdown = function() return combat end
UnitAffectingCombat = function() return combat end
IsInInstance = function() return kind~="none",kind end
GetGuildInfo = function() return "Gondor Calls For Raid" end
SlashCmdList = {}
local activation
C_AddOns = {LoadAddOn=function()
    loads=loads+1
    GondorCoinExchange = {SetActive=function(value) activation=value end}
end}
assert(loadfile(loaderPath))()
loader.event(nil,"PLAYER_ENTERING_WORLD")
assert(loads==0)
combat,kind = false,"pvp"
loader.event(nil,"PLAYER_REGEN_ENABLED")
assert(loads==0)
kind="none"
loader.event(nil,"PLAYER_ENTERING_WORLD")
assert(loads==1 and activation)
loader.event(nil,"PLAYER_REGEN_DISABLED")
assert(loads==1 and not activation)
