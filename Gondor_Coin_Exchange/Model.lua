local _, E = ...
E.baskets = {
    METALS = {name = "Metals", 2770, 2771, 2772},
    HERBS = {name = "Herbs", 2447, 765, 2449},
    CLOTH = {name = "Cloth", 2589, 2592, 4306},
}
E.day, E.limit = 86400, 9000000000000
E.balanceLimit = 9000000000000000
function E.int(n, low, high)
    return type(n) == "number" and n >= low and n <= high and n == math.floor(n)
end
function E.money(n)
    return n and string.format("%.4f $GC", n / 10000):gsub("0+ %$GC$", " $GC"):gsub("%. %$GC$", " $GC") or "Unavailable"
end
function E.marketRows(query, positions, investedOnly, priceOrder)
    local pins = E.portfolio.pins or {}
    local ids, rows = {}, {}
    for id in pairs(E.baskets) do ids[id] = true end
    for id in pairs(E.market.latest) do ids[id] = true end
    for id in pairs(pins) do ids[id] = true end
    for id, position in pairs(positions) do
        if position.qty ~= 0 then ids[id] = true end
    end
    for id in pairs(ids) do
        local position = positions[id]
        if not investedOnly or (position and position.qty ~= 0) then
            local name = E.name(id)
            if name:lower():find(query, 1, true) then
                local quote = E.market.latest[id]
                if not quote or quote.price <= 0 then quote = E.market.valuations[id] end
                rows[#rows+1] = {id=id, text=name, pinned=pins[id] == true,
                    price=quote and quote.price > 0 and quote.price or nil}
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.pinned ~= b.pinned then return a.pinned end
        if priceOrder ~= 0 and a.price ~= b.price then
            if not a.price or not b.price then return a.price ~= nil end
            if priceOrder == 1 then return a.price < b.price end
            return a.price > b.price
        end
        if a.text ~= b.text then return a.text < b.text end
        return tostring(a.id) < tostring(b.id)
    end)
    return rows
end
function E.quote(id, stamp)
    local q = E.market.latest[id]
    if not q or stamp - q.at >= E.day then
        return nil, "Visit the Auction House and sync to trade this share."
    end
    if q.bad then return nil, "Index paused: " .. E.name(q.bad) .. " is below the 101-unit minimum." end
    if q.units <= 100 then return nil, string.format("%d listed / 101 required", q.units) end
    return q
end
function E.holdings()
    local positions, cash, locked = {}, 0, 0
    for _, trade in ipairs(E.portfolio.trades) do
        local p = positions[trade.id] or {qty = 0, basis = 0}
        local delta = trade.qty * trade.price
        local remaining = p.qty + trade.qty
        if trade.action == "short" or (trade.qty > 0 and trade.action ~= "cover") then
            p.basis = p.basis + math.abs(delta)
        elseif p.qty ~= 0 then
            p.basis = math.floor(p.basis * (remaining / p.qty) + .5)
        end
        p.qty, cash = remaining, cash - delta
        positions[trade.id] = p
    end
    for _, p in pairs(positions) do
        if p.qty < 0 then locked = locked + 2 * p.basis end
    end
    local rewards = E.earned()
    return positions, rewards and rewards * 10000 + cash, locked
end
function E.checkTrade(ticket, now)
    if not E.active then return nil, "Exchange paused." end
    local journalError = E.journalTradeError and E.journalTradeError()
    if journalError then return nil, journalError end
    if not ticket then return nil, "Review the trade again." end
    if not E.int(ticket.qty, -100000, 100000) or ticket.qty == 0 then return nil, "Enter a whole share quantity." end
    if ticket.serial ~= #E.portfolio.trades then return nil, "Review the trade again." end
    local q, errorMessage = E.quote(ticket.id, now)
    if not q then return nil, errorMessage end
    if q.price ~= ticket.price or q.at ~= ticket.at then return nil, "Quote updated. Review the new price." end
    local positions, cash, locked = E.holdings()
    if not cash then return nil, "Install and enable Gondor PvP to trade." end
    local total = ticket.qty * q.price
    local position = positions[ticket.id]
    local held = position and position.qty or 0
    local action = ticket.action
    if action == "short" then
        if ticket.qty > 0 or type(ticket.id) ~= "number" then return nil, "Only commodities can be sold short." end
        if held > 0 then return nil, "Sell your long shares before opening a short." end
        if cash - locked < -total then return nil, "Insufficient $GC for collateral." end
    elseif action == "cover" then
        if ticket.qty < 0 or held > -ticket.qty then return nil, "Insufficient short shares to cover." end
        -- Covers may create debt. Only the integer precision limit applies.
        if math.abs(total) > E.balanceLimit or math.abs(cash - total) > E.balanceLimit then
            return nil, "Cover fewer shares at a time."
        end
        return true
    elseif action ~= nil then
        return nil, "Review the trade again."
    elseif ticket.qty > 0 then
        if held < 0 then return nil, "Cover your short before buying long shares." end
        if cash - locked < total then return nil, "Insufficient $GC." end
    elseif held < -ticket.qty then
        return nil, "Insufficient shares."
    end
    if math.abs(total) > E.limit or cash - total > E.limit then return nil, "Trade exceeds the wallet limit." end
    return true
end
function E.trade(ticket, now)
    local ok, reason = E.checkTrade(ticket, now)
    if not ok then return nil, reason end
    table.insert(E.portfolio.trades, {id=ticket.id, qty=ticket.qty, price=ticket.price, at=now, action=ticket.action})
    if E.recordJournal then E.recordJournal() end
    return true
end
function E.candles(points, seconds, cutoff)
    local rows, current = {}
    for _, q in ipairs(points or {}) do
        if q.at >= cutoff and q.price > 0 then
            local t = math.floor(q.at / seconds) * seconds
            if not current or current.at ~= t then
                current = {at=t, open=q.price, high=q.price, low=q.price}
                rows[#rows+1] = current
            end
            current.high = math.max(current.high, q.price)
            current.low = math.min(current.low, q.price)
            current.close, current.units = q.price, q.units
        end
    end
    return rows
end
