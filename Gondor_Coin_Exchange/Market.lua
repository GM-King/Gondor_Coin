local _, E = ...
local capitals = {
    [1453]="Alliance", [1455]="Alliance", [1457]="Alliance",
    [1454]="Horde", [1456]="Horde", [1458]="Horde",
}
local neutralMarkets = { [1434]=true, [1446]=true, [1452]=true }
function E.scope()
    local faction = UnitFactionGroup("player")
    local function rule(key)
        local id = Enum.GameRule[key]
        return id and C_GameRules.IsGameRuleActive(id)
    end
    local rules = rule("PvPRuleset") and "PvP" or "PvE"
    if rule("RPRuleset") then rules = rules == "PvP" and "RPPvP" or "RP" end
    if rule("HardcoreRuleset") then rules = "HC" end
    return table.concat({GetCurrentRegion(), rules, faction}, ":")
end
function E.name(id)
    if E.baskets[id] then return E.baskets[id].name end
    return C_Item.GetItemNameByID(id) or ("Item " .. id)
end
function E.marketOpen()
    if not E.ah then return false end
    local faction = UnitFactionGroup("player")
    local auctioneer = UnitFactionGroup("npc")
    if not (issecretvalue and issecretvalue(auctioneer)) and
        (auctioneer == "Neutral" or ((auctioneer == "Alliance" or auctioneer == "Horde")
            and auctioneer ~= faction)) then return false end
    local map = C_Map.GetBestMapForUnit("player")
    for _ = 1, 6 do
        if not map or map == 0 then return false end
        if neutralMarkets[map] then return false end
        if capitals[map] then return capitals[map] == faction end
        local info = C_Map.GetMapInfo(map)
        map = info and info.parentMapID
    end
    return false
end
function E.useLowestBuyout(market)
    if market.priceMethod == "lowest-buyout" then return end
    market.priceMethod = "lowest-buyout"
    market.latest = {}
    market.scanAt, market.scan = nil, nil
    market.partialScanAt, market.partialScan = nil, nil
end
function E.addQuote(id, q, historyOnly)
    q.method = "lowest-buyout"
    local market = E.market
    local valuation = market.valuations[id]
    if not historyOnly and q.price > 0 and not q.bad and (not valuation or q.at > valuation.at
        or (q.at == valuation.at and q.price < valuation.price)) then market.valuations[id] = q end
    local current = market.latest[id]
    local rows = market.history[id] or {}
    local i = #rows
    while i > 0 and rows[i].at > q.at do i = i - 1 end
    if i > 0 and rows[i].at == q.at then
        local previous = rows[i]
        if previous.price > q.price or (previous.price == q.price and previous.units > q.units) then rows[i] = q end
    else
        table.insert(rows, i+1, q)
    end
    while rows[1] and rows[1].at < GetServerTime() - 30 * E.day do table.remove(rows, 1) end
    market.history[id] = rows
    if not historyOnly and (not current or current.at < q.at or
        (current.at == q.at and (current.price > q.price or
            (current.price == q.price and current.units > q.units)))) then market.latest[id] = q end
end
function E.applyScan(stamp, items, partial)
    if not partial then
        for id in pairs(E.market.latest) do
            if type(id) == "number" and not items[id] then items[id] = {price=0,units=0,at=stamp} end
        end
        for _, basket in pairs(E.baskets) do
            for _, id in ipairs(basket) do
                if not items[id] then items[id] = {price=0, units=0, at=stamp} end
            end
        end
    end
    for id, q in pairs(items) do E.addQuote(id, q) end
    for id, basket in pairs(E.baskets) do
        local price, units, bad = 0, math.huge
        for _, item in ipairs(basket) do
            local q = items[item]
            if not q then units = nil; break end
            price, units = price + q.price, math.min(units, q.units)
            if q.units <= 100 and not bad then bad = item end
        end
        if units then E.addQuote(id, {at=stamp, price=price, units=units, bad=bad}) end
    end
end
local function auctionatorScanner()
    local a = Auctionator
    if not a or not a.State or not a.Config or not a.Config.Options or not E.auctionatorBus then return end
    if a.Config.Get(a.Config.Options.REPLICATE_SCAN) then
        return a.State.FullScanFrameRef, "replicate"
    end
    return a.State.IncrementalScanFrameRef, "summary"
end

function E.cancelScan()
    E.scanState, E.auctionatorScan = nil, nil
    E.scanGeneration = (E.scanGeneration or 0) + 1
end

local function isCommodity(key)
    local info = C_AuctionHouse.GetItemKeyInfo(key)
    if info and info.isCommodity then return true end
    if (key.itemSuffix or 0) ~= 0 or (key.battlePetSpeciesID or 0) ~= 0
        or (info and (info.isEquipment or info.isPet)) then return false end
    -- Some scan keys omit the commodity flag for stackable materials.
    local _,_,_,_,_,class = C_Item.GetItemInfoInstant(key.itemID)
    if not class then return nil end
    if class ~= Enum.ItemClass.Tradegoods and class ~= Enum.ItemClass.Reagent then
        if info then return false end
        return nil
    end
    local stack = C_Item.GetItemMaxStackSizeByID(key.itemID)
    if stack then return stack > 1 end
end

function E.captureCommodity(id)
    if not E.active or not E.marketOpen() or E.scanState or not E.int(id,1,10000000) then return end
    local ah = C_AuctionHouse
    if not ah.HasFullCommoditySearchResults(id) then return end
    local count = ah.GetNumCommoditySearchResults(id)
    if not E.int(count,1,100000) then return end
    local lowest, units = math.huge, 0
    for i = 1, count do
        local row = ah.GetCommoditySearchResultInfo(id,i)
        if not row or not E.int(row.unitPrice,1,E.limit) or not E.int(row.quantity,1,1000000000) then return end
        lowest, units = math.min(lowest,row.unitPrice), units+row.quantity
    end
    local stamp = GetServerTime()
    local previous = E.market.latest[id]
    if previous and previous.price == lowest and previous.units == units and stamp-previous.at < 60 then return end
    local items = {[id]={at=stamp,price=lowest,units=units}}
    E.applyScan(stamp,items,true)
    E.rememberScan(stamp,items,true)
    E.publish()
    E.refresh()
end

-- Read distinct item keys in batches, then resolve any uncached commodity metadata.
function E.capture(source, count, read, partial)
    if not E.active or not E.marketOpen() then return end
    E.cancelScan()
    local generation, stamp = E.scanGeneration, GetServerTime()
    E.scanState = "reading"
    E.scanStatus("Reading " .. source .. " scan results…")
    local buckets, items, index = {}, {}, 1
    local function valid()
        return E.active and E.marketOpen() and E.scanGeneration == generation
    end
    local function finish(retried)
        if not valid() then return end
        local pending = {}
        for id, bucket in pairs(buckets) do
            local commodity = isCommodity(bucket.key)
            if commodity then
                items[id] = {price=math.max(1,math.floor(bucket.price+.5)), units=bucket.units, at=stamp}
            elseif commodity == nil then
                pending[id] = bucket
                if not retried then C_Item.RequestLoadItemDataByID(id) end
            end
        end
        if next(pending) and not retried then
            buckets = pending
            C_Timer.After(2,function() finish(true) end)
            return
        end
        partial = partial or next(pending) ~= nil
        E.scanState = nil
        if (count > 0 or partial) and not next(items) then
            E.scanStatus(source .. " scan returned no usable commodity data. Previous quotes kept.")
            return
        end
        local imported, eligible = 0, 0
        for _, q in pairs(items) do
            imported = imported + 1
            if q.units > 100 then eligible = eligible + 1 end
        end
        E.applyScan(stamp, items, partial)
        E.rememberScan(stamp, items, partial)
        E.publish()
        local note = partial and " · Some listings were unavailable" or ""
        E.scanStatus(("%s scan imported %d commodities · %d eligible to trade%s"):format(source,imported,eligible,note))
    end
    local function collect()
        if not valid() then return end
        local last = math.min(index+249,count)
        for i=index,last do
            local key, price, units = read(i)
            local id = key and key.itemID
            if not E.int(id,1,10000000) or not E.int(units,0,1000000000)
                or type(price) ~= "number" or not (price >= 0 and price <= E.limit) then
                partial = true
            elseif price > 0 and units > 0 then
                local bucket = buckets[id]
                if bucket then
                    bucket.price = math.min(bucket.price,price)
                    bucket.units = bucket.units + units
                else
                    buckets[id] = {price=price,units=units,key=key}
                end
            end
        end
        index = last+1
        if index <= count then C_Timer.After(.01,collect) else finish(false) end
    end
    C_Timer.After(0,collect)
end

local function replicateListing(units,buyout,id)
    if not E.int(id,1,10000000) or not E.int(units,0,1000000000) or not E.int(buyout,0,E.limit) then return end
    return C_AuctionHouse.MakeItemKey(id), units > 0 and buyout/units or 0, units
end

function E.captureNative()
    if E.auctionatorBus or E.scanState ~= "native" then return end
    local count = C_AuctionHouse.GetNumReplicateItems()
    if not E.int(count,0,1000000) then return end
    E.capture("Auction House full", count, function(i)
        local _,_,units,_,_,_,_,_,_,buyout,_,_,_,_,_,_,id = C_AuctionHouse.GetReplicateItemInfo(i-1)
        return replicateListing(units,buyout,id)
    end)
end

local listener = {}
function E.connectAuctionator()
    local a = Auctionator
    if not a or E.auctionatorBus or not a.EventBus or not a.FullScan or not a.IncrementalScan
        or not a.FullScan.Events or not a.IncrementalScan.Events then return end
    local handlers, names = {}, {}
    local function register(kind, events)
        for _, action in ipairs({"ScanStart","ScanComplete","ScanFailed"}) do
            local event = events[action]
            if not event then return end
            names[#names+1] = event
            handlers[event] = {kind=kind, action=action}
        end
    end
    register("replicate",a.FullScan.Events)
    register("summary",a.IncrementalScan.Events)
    if #names ~= 6 then return end
    function listener:ReceiveEvent(event, rows)
        if not E.active or not E.marketOpen() then return end
        local info = handlers[event]
        if info.action == "ScanStart" then
            E.cancelScan()
            E.auctionatorScan = info.kind
            E.scanState = "auctionator"
            E.scanStatus("Waiting for Auctionator scan results…")
        elseif E.auctionatorScan == info.kind then
            E.cancelScan()
            if info.action == "ScanFailed" or type(rows) ~= "table" then
                E.scanStatus("Auctionator scan failed. Previous quotes kept.")
            elseif info.kind == "summary" then
                E.capture("Auctionator summary",#rows,function(i)
                    local row = rows[i]
                    if row then return row.itemKey,row.minPrice,row.totalQuantity end
                end)
            else
                local complete = #rows == C_AuctionHouse.GetNumReplicateItems()
                E.capture("Auctionator full",#rows,function(i)
                    local raw = rows[i] and rows[i].replicateInfo
                    if raw then return replicateListing(raw[3],raw[10],raw[17]) end
                end,not complete)
            end
        end
    end
    a.EventBus:Register(listener,names)
    E.auctionatorBus = a.EventBus
end

function E.startScan()
    if not E.marketOpen() then return "Open a faction auction house in a capital city to sync." end
    if E.scanState then return E.status or "Full scan in progress." end
    E.connectAuctionator()
    local scanner, kind = auctionatorScanner()
    if E.auctionatorBus then
        if not scanner then return "Auctionator is still opening. Try Sync at AH again." end
        if scanner.inProgress or scanner.doingFullScan then
            E.auctionatorScan, E.scanState = kind, "auctionator"
            return "Following the Auctionator scan already in progress…"
        end
        if kind == "replicate" and not scanner:CanInitiate() then
            return "Auctionator full scan is on cooldown."
        end
        scanner:InitiateScan()
        return E.status
    end

    local remaining = 900 - (GetServerTime() - (E.market.lastRequest or 0))
    if remaining > 0 then return ("Full scan cooldown: %d min %02d sec."):format(math.floor(remaining/60),remaining%60) end
    E.market.lastRequest = GetServerTime()
    E.cancelScan()
    E.scanState = "native"
    local generation = E.scanGeneration
    C_AuctionHouse.ReplicateItems()
    C_Timer.After(25,function()
        if E.scanGeneration ~= generation or E.scanState ~= "native" then return end
        E.cancelScan()
        E.scanStatus("The Auction House did not return a full scan. Check the scan cooldown and try again.")
    end)
    return "Waiting for the Auction House full scan…"
end
function E.auctionator(id)
    if type(id) ~= "number" or not Auctionator then return end
    local version = tonumber(C_AddOns.GetAddOnMetadata("Auctionator", "Version"))
    local database = Auctionator.Database and Auctionator.Database.db
    local epoch = Auctionator.Constants and Auctionator.Constants.SCAN_DAY_0
    if not version or version < 350 or not database or type(epoch) ~= "number" then return end
    local r = database[tostring(id)] or database[id]
    if type(r) ~= "table" or type(r.h) ~= "table" then return end
    return r, epoch
end
