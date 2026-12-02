local _, E = ...
E.baskets = {
    METALS = {name = "Metals", 2770, 2771, 2772},
    HERBS = {name = "Herbs", 2447, 765, 2449},
    CLOTH = {name = "Cloth", 2589, 2592, 4306},
}
E.day, E.limit = 86400, 9000000000000
function E.int(n, low, high)
    return type(n) == "number" and n >= low and n <= high and n == math.floor(n)
end
function E.money(n)
    return n and string.format("%.4f $GC", n / 10000):gsub("0+ %$GC$", " $GC"):gsub("%. %$GC$", " $GC") or "Unavailable"
end
function E.mark(levels)
    table.sort(levels, function(a, b) return a[1] < b[1] end)
    local count, cost, depth = 0, 0, 0
    for _, level in ipairs(levels) do
        local take = math.min(level[2], 100 - depth)
        cost, depth, count = cost + level[1] * take, depth + take, count + level[2]
    end
    return depth > 0 and math.max(1, math.floor(cost / depth + .5)) or 0, count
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
    local positions, cash = {}, 0
    for _, trade in ipairs(E.portfolio.trades) do
        local p = positions[trade.id] or {qty = 0, basis = 0}
        local delta = trade.qty * trade.price
        if trade.qty > 0 then
            p.basis = p.basis + delta
        elseif p.qty > 0 then
            p.basis = math.floor(p.basis * (p.qty + trade.qty) / p.qty + .5)
        end
        p.qty, cash = p.qty + trade.qty, cash - delta
        positions[trade.id] = p
    end
    local rewards = E.earned()
    return positions, rewards and rewards * 10000 + cash
end
function E.trade(ticket, now)
    if not E.active then return nil, "Exchange paused." end
    if not ticket then return nil, "Review the trade again." end
    if not E.int(ticket.qty, -100000, 100000) or ticket.qty == 0 then return nil, "Enter a whole share quantity." end
    if ticket.serial ~= #E.portfolio.trades then return nil, "Review the trade again." end
    local q, errorMessage = E.quote(ticket.id, now)
    if not q then return nil, errorMessage end
    if q.price ~= ticket.price or q.at ~= ticket.at then return nil, "Quote updated. Review the new price." end
    local positions, cash = E.holdings()
    if not cash then return nil, "Install and enable Gondor PvP to trade." end
    local total = ticket.qty * q.price
    if math.abs(total) > E.limit or math.abs(cash - total) > E.limit then return nil, "Trade exceeds the wallet limit." end
    if ticket.qty > 0 and cash < total then return nil, "Insufficient $GC." end
    if ticket.qty < 0 and (not positions[ticket.id] or positions[ticket.id].qty < -ticket.qty) then return nil, "Insufficient shares." end
    table.insert(E.portfolio.trades, {id=ticket.id, qty=ticket.qty, price=q.price, at=now})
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
