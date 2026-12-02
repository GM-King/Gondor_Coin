local _, E = ...
local capitals = { [84]="Alliance", [87]="Alliance", [89]="Alliance",
    [85]="Horde", [88]="Horde", [90]="Horde" }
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
    return E.ah and capitals[C_Map.GetBestMapForUnit("player")] == UnitFactionGroup("player")
end
function E.addQuote(id, q, historyOnly)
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
function E.applyScan(stamp, items)
    for id in pairs(E.market.latest) do
        if type(id) == "number" and not items[id] then items[id] = {price=0,units=0,at=stamp} end
    end
    for _, basket in pairs(E.baskets) do
        for _, id in ipairs(basket) do
            if not items[id] then items[id] = {price=0, units=0, at=stamp} end
        end
    end
    for id, q in pairs(items) do E.addQuote(id, q) end
    for id, basket in pairs(E.baskets) do
        local price, units, bad = 0, math.huge
        for _, item in ipairs(basket) do
            local q = items[item]
            price, units = price + q.price, math.min(units, q.units)
            if q.units <= 100 and not bad then bad = item end
        end
        E.addQuote(id, {at=stamp, price=price, units=units, bad=bad})
    end
end
function E.capture()
    if not E.marketOpen() then return end
    local stamp, levels, items = GetServerTime(), {}, {}
    local count = C_AuctionHouse.GetNumReplicateItems()
    if not E.int(count, 0, 1000000) then return end
    E.scanGeneration = (E.scanGeneration or 0) + 1
    local generation, index = E.scanGeneration, 0
    local function valid()
        return E.active and E.marketOpen() and E.scanGeneration == generation
    end
    local function finish()
        if not valid() then return end
        for id, rows in pairs(levels) do
            local info = C_AuctionHouse.GetItemKeyInfo(C_AuctionHouse.MakeItemKey(id))
            if info and info.isCommodity then
                local price, units = E.mark(rows)
                items[id] = {price=price, units=units, at=stamp}
            elseif not info and E.market.latest[id] then
                E.status = "Auction item data is incomplete. Previous quotes kept."
                E.refresh()
                return
            end
        end
        E.applyScan(stamp, items)
        E.rememberScan(stamp, items)
        E.publish()
        E.status = "Auction prices synced."
        E.refresh()
    end
    local function collect()
        if not valid() then return end
        local bound = math.min(index + 500, count)
        for i = index, bound - 1 do
            local _, _, units, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id = C_AuctionHouse.GetReplicateItemInfo(i)
            if not E.int(id, 1, 10000000) then
                -- An incomplete row cannot prove that a previously listed item is absent.
                E.status = "Incomplete auction scan. Previous quotes kept."
                E.refresh()
                return
            end
            if E.int(units, 1, 100000000) and E.int(buyout, 1, E.limit) then
                local rows = levels[id]
                if not rows then rows = {}; levels[id] = rows end
                rows[#rows+1] = {buyout / units, units}
            end
        end
        index = bound
        C_Timer.After(0, index < count and collect or finish)
    end
    collect()
end
function E.startScan()
    if not E.marketOpen() then return "Open a faction auction house in a capital city to sync." end
    if E.lastRequest and GetServerTime() - E.lastRequest < 900 then return "Full scans are limited to once per 15 minutes." end
    E.lastRequest = GetServerTime()
    C_AuctionHouse.ReplicateItems()
    return "Requested full auction scan."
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
