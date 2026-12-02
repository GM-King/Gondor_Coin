local now = 1796200000
GetServerTime = function() return now end
local clients, messages = {}, {}
local current
UnitGUID = function() return current.guid end
local function load(E,name)
    assert(loadfile(addonPath.."/"..name..".lua"))("Gondor_Coin_Exchange",E)
end
local function client(name,guid,portfolio,backups)
    local E = {guid=guid, marketKey="3:PvP:Horde", backups=backups or {}}
    E.playerName = function() return name end
    E.refresh = function() end
    for _,module in ipairs({"Model","Sync","Journal"}) do load(E,module) end
    E.sendJournal = function(kind,body,target)
        messages[#messages+1] = {sender=name,kind=kind,body=body,target=target,guid=guid}
    end
    current, clients[name] = E,E
    E.initJournal(portfolio,E.backups)
    return E
end
local function drain(dropFirstBatch)
    for iteration=1,100 do
        if #messages == 0 then
            for name,E in pairs(clients) do
                local packet,target = E.nextJournalPacket()
                if packet then
                    local body = assert(packet:match("^Z|[^|]+|(.+)$"))
                    if dropFirstBatch then
                        dropFirstBatch = false
                    else
                        E.sendJournal("Z",body,target)
                    end
                end
            end
            if #messages == 0 then
                -- A dropped packet may have left more chunks to drain.
                for name,E in pairs(clients) do
                    local packet,target = E.nextJournalPacket()
                    if packet then E.sendJournal("Z",assert(packet:match("^Z|[^|]+|(.+)$")),target) end
                end
                if #messages == 0 then return end
            end
        end
        local msg = table.remove(messages,1)
        for name,E in pairs(clients) do
            if name ~= msg.sender and (not msg.target or msg.target == name) then
                current = E
                E.receiveJournal(msg.kind,msg.body,msg.sender,msg.guid,msg.target and "WHISPER" or "GUILD")
            end
        end
    end
    error("Journal messages did not settle")
end

local ownerGUID = "Player-6801-AAAA"
local peer = client("Peer","Player-6801-BBBB")
local other = client("Other","Player-6801-CCCC")
local function order(id, qty, price, action)
    return {id=id,qty=qty,price=price,at=now,action=action}
end
local original = {
    order(2770,2,10000), order(2770,-1,11000),
    order(12363,-3,20000,"short"), order(12363,1,15000,"cover")
}
local owner = client("Owner",ownerGUID,{trades=original,link="private",pins={[2770]=true}})
assert(owner.portfolio.link=="private" and owner.portfolio.pins[2770])
owner.journalSync()
drain(true)
assert(not peer.backups[ownerGUID] or not other.backups[ownerGUID])
now = now+91
owner.journalSync()
drain()
for _,member in ipairs({peer,other}) do
    local backup=member.backups[ownerGUID]
    assert(#backup.current==4 and backup.link==nil and backup.pins==nil)
    assert(#member.portfolio.trades==0)
end

owner.portfolio.trades[5] = order(2770,1,12000)
owner.recordJournal()
drain()
assert(#peer.backups[ownerGUID].current==5 and #peer.backups[ownerGUID].previous==4)
local localRestore = client("Owner",ownerGUID,{trades={original[1]}},owner.backups)
assert(#localRestore.portfolio.trades==5)
local recovered = client("Owner",ownerGUID,{trades={}})
assert(recovered.journalTradeError())
recovered.journalSync()
drain()
assert(#recovered.portfolio.trades==5 and not recovered.journalTradeError())
recovered.earned=function() return 100 end
recovered.market={valuations={[2770]={price=12000,at=now},[12363]={price=17000,at=now}}}
local total,positions = recovered.valuation()
local _, _, locked = recovered.holdings()
assert(positions[12363].qty==-2 and locked==80000 and total==1014000)

local fork = client("Owner",ownerGUID,{trades={order(2770,2,9000)}},recovered.backups)
assert(fork.journalTradeError():find("conflict",1,true))
assert(fork.backups[ownerGUID].current[1].price==10000 and fork.backups[ownerGUID].conflict[1].price==9000)

-- WoW evaluates addon files before firing their own ADDON_LOADED event.
local E = { playerName=function() return "Owner" end, marketKey="3:PvP:Horde" }
current = {guid=ownerGUID}
for _,module in ipairs({"Model","Sync","Journal"}) do load(E,module) end
local eventFrame = {RegisterEvent=function() end,SetScript=function(self,_,fn) self.event=fn end}
CreateFrame = function() return eventFrame end
E.scope=function() return E.marketKey end
for _,method in ipairs({"useLowestBuyout","connectAuctionator","register","request","showMinimap"}) do
    E[method]=function() end
end
E.roster=function() return {} end
C_Timer={NewTicker=function() return {} end}
GondorCoinPortfolio=nil
GondorCoinJournalBackups=nil
load(E,"Exchange")
GondorCoinExchange.SetActive(true)
assert(E.portfolio==nil)
GondorCoinPortfolio={trades={order(2770,1,10000)}}
local fromDisk=GondorCoinPortfolio
eventFrame.event(eventFrame,"ADDON_LOADED","Gondor_Coin_Exchange")
assert(E.portfolio==fromDisk and #E.portfolio.trades==1)
assert(GondorCoinJournalBackups[ownerGUID].current[1].id==2770)
