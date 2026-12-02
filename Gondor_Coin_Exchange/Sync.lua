local _, E = ...
local prefix = "GondorCoin2"
local queue, pending = {}, {}
local first, last = 1, 0
local bulkTurn = false
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function enqueue(message, target)
    if last - first >= 5000 then return end
    last = last + 1
    queue[last] = {message=message,target=target}
end
function E.stopSync()
    queue, pending, first, last = {}, {}, 1, 0
end
function E.flush()
    bulkTurn = not bulkTurn
    local bulk, target
    if E.nextJournalPacket and (bulkTurn or not queue[first]) then bulk,target = E.nextJournalPacket() end
    if bulk then
        C_ChatInfo.SendAddonMessage(prefix,bulk,"WHISPER",target)
    elseif queue[first] then
        local packet = queue[first]
        C_ChatInfo.SendAddonMessage(prefix, packet.message, packet.target and "WHISPER" or "GUILD", packet.target)
        queue[first], first = nil, first + 1
    end
    local stamp = GetServerTime()
    for key, batch in pairs(pending) do
        if stamp - batch.started > 1800 then pending[key] = nil end
    end
end
function E.sendJournal(kind, body, target)
    enqueue(kind .. "|" .. E.marketKey .. "|" .. body,target)
end
local function send(kind, body)
    enqueue(kind .. "|" .. E.marketKey .. "|" .. body)
end
local function encode(bytes)
    local chars, a, b, bits, value = {}, 1, 0, 0, 0
    for i = 1, #bytes do
        local c = bytes:byte(i)
        a = (a + c) % 65521
        b = (b + a) % 65521
        value, bits = value * 256 + c, bits + 8
        while bits >= 6 do
            bits = bits - 6
            local unit = 2 ^ bits
            local index = math.floor(value / unit) + 1
            chars[#chars+1], value = alphabet:sub(index, index), value % unit
        end
    end
    if bits > 0 then
        local index = value * 2 ^ (6 - bits) + 1
        chars[#chars+1] = alphabet:sub(index, index)
    end
    return table.concat(chars), string.format("%08x", 65536 * b + a)
end
local function decode(value)
    local chars, bits, acc = {}, 0, 0
    for i = 1, #value do
        local at = alphabet:find(value:sub(i,i), 1, true)
        if not at then return end
        bits, acc = bits + 6, 64 * acc + at - 1
        if bits >= 8 then
            bits = bits - 8
            local unit = 2 ^ bits
            chars[#chars+1], acc = string.char(math.floor(acc / unit)), acc % unit
        end
    end
    return table.concat(chars)
end
function E.journalChecksum(value)
    local _, checksum = encode(value)
    return checksum
end
function E.link(value)
    local payload = value:match("^GCL2%.([%w_%-]+)%.[%w_%-]+$")
    if not payload or #value > 500 then return "Paste your private /war link code." end
    local raw = decode(payload)
    if not raw then return "Invalid link code." end
    E.portfolio.link = value
    return raw:match('"group":"([a-f0-9]+)"') and "Linked. Alt grouping will sync with the guild." or "Linked. Run /war link again to enable alt grouping."
end
local function currentLink()
    return E.portfolio.link or (GondorPvPCharacter and GondorPvPCharacter.coinEvidence and GondorPvPCharacter.coinEvidence.link)
end
local function group()
    local link = currentLink()
    local payload = link and link:match("^GCL2%.([%w_%-]+)%.")
    local decoded = payload and decode(payload)
    local value = decoded and decoded:match('"group":"([a-f0-9]+)"')
    return value and #value == 24 and value or "-"
end
function E.valuation()
    local holdings, cash = E.holdings()
    if not cash then return end
    local total, oldest = cash
    for id, p in pairs(holdings) do
        if p.qty ~= 0 then
            local q = E.market.valuations[id]
            if not q then return nil, holdings, cash end
            total = total + p.qty * q.price
            oldest = math.min(oldest or q.at, q.at)
        end
    end
    return total, holdings, cash, oldest
end
function E.export()
    local link, guid, name = currentLink(), UnitGUID("player"), E.playerName()
    if not link or not guid or not name then return nil, "Run /war link in Discord, then /gc link in WoW." end
    local total, holdings, cash, oldest = E.valuation()
    if not cash then return nil, "Gondor PvP earnings are unavailable." end
    local stamp = GetServerTime()
    E.portfolio.sequence = (E.portfolio.sequence or 0) + 1
    local lines = {table.concat({guid,name,stamp,E.portfolio.sequence,link,"portfolio"}, "\t"),
        table.concat({("%.0f"):format(cash),total and ("%.0f"):format(total) or "-",oldest or "-"}, "\t")}
    for id, p in pairs(holdings) do
        if p.qty ~= 0 then
            local q = E.market.valuations[id]
            lines[#lines+1] = table.concat({id,p.qty,p.basis,q and q.price or "-",
                E.name(id):gsub("[%c|]", ""):sub(1, 96)}, "\t")
        end
    end
    local encoded, checksum = encode(table.concat(lines, "\n"))
    local chunks, size = {}, 3500
    local count = math.ceil(#encoded / size)
    if count > 64 then return nil, "Portfolio exceeds the export limit." end
    for i = 1, count do
        chunks[i] = ("GC3.%s.%d.%d.%s"):format(checksum,i,count,encoded:sub((i-1)*size+1,i*size))
    end
    return chunks
end
local function key(name)
    local realm = GetNormalizedRealmName()
    local base, suffix = name:match("^(.*)%-([^%-]+)$")
    if suffix and realm and suffix:lower() == realm:lower() then name = base end
    return name:lower():gsub("^%s*(%S+)%s+(%S+)%s*$", "%1-%2"):gsub("%-$", "")
end
function E.roster()
    local roster = {}
    local guids = {}
    local realm = GetNormalizedRealmName()
    local n = GetNumGuildMembers()
    if not E.int(n, 1, 3000) then return end
    local needsGUIDs
    for i = 1, n do
        local name, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" then return end
        local base, suffix = name:match("^(.*)%-([^%-]+)$")
        if suffix and realm and suffix:lower() == realm:lower() then name = base end
        roster[key(name)] = name
        if not (issecretvalue and issecretvalue(guid)) and type(guid) == "string" then
            guids[key(name)] = guid
        else
            needsGUIDs = true
        end
    end
    if needsGUIDs and C_Club and C_Club.GetGuildClubId then
        local club = C_Club.GetGuildClubId()
        if not (issecretvalue and issecretvalue(club)) and club then
            local members = C_Club.GetClubMembers(club)
            if not (issecretvalue and issecretvalue(members)) then
                for _, member in ipairs(members or {}) do
                    local info = C_Club.GetMemberInfo(club,member)
                    if not (issecretvalue and issecretvalue(info)) and info
                        and not (issecretvalue and (issecretvalue(info.name) or issecretvalue(info.guid)))
                        and type(info.name) == "string" and type(info.guid) == "string" and roster[key(info.name)] then
                        guids[key(info.name)] = info.guid
                    end
                end
            end
        end
    end
    E.rosterGUIDs = guids
    return roster
end
local function report(name, at, total, oldest, linked)
    local id = key(name)
    local previous = E.market.ranks[id]
    if previous and previous.at >= at then return end
    E.market.ranks[id] = {name=name, at=at, total=total, oldest=oldest, group=linked}
end
local function sendRank(kind, r)
    send(kind, table.concat({r.name, r.at, ("%.0f"):format(r.total), r.oldest, r.group}, "|"))
end
function E.publish(force)
    local total, _, _, oldest = E.valuation()
    local name = E.playerName()
    if not name or not total or not E.int(total, -E.balanceLimit, E.balanceLimit) then return end
    local linked, stamp = group(), GetServerTime()
    oldest = oldest or 0
    local previous = E.market.ranks[key(name)]
    if previous and previous.at == stamp and (previous.total ~= total or previous.oldest ~= oldest or previous.group ~= linked) then return end
    if not previous or previous.total ~= total or previous.oldest ~= oldest or previous.group ~= linked then
        report(name, stamp, total, oldest, linked)
    end
    local r = E.market.ranks[key(name)]
    if force or E.lastRank ~= r then
        E.lastRank = r
        sendRank("R", r)
    end
end
function E.standings()
    local groups, rows, roster = {}, {}, E.roster() or E.lastRoster or {}
    if E.playerName() then roster[key(E.playerName())] = E.playerName() end
    for id, r in pairs(E.market.ranks) do
        if roster[id] then
            local groupId = r.group == "-" and id or r.group
            local row = groups[groupId]
            if not row then
                row = {name=r.name,total=0,at=r.at,oldest=r.oldest,chars={}}
                groups[groupId], rows[#rows+1] = row, row
            end
            row.chars[#row.chars+1] = r
            row.total = row.total + r.total
            row.at = math.min(row.at,r.at)
            if r.oldest > 0 then row.oldest = row.oldest == 0 and r.oldest or math.min(row.oldest,r.oldest) end
            if r.name < row.name then row.name = r.name end
            if E.playerName() and id == key(E.playerName()) then row.own = true end
        end
    end
    table.sort(rows,function(a,b)
        if a.total == b.total then return a.name < b.name end
        return a.total > b.total
    end)
    for i, row in ipairs(rows) do
        row.rank = i > 1 and rows[i-1].total == row.total and rows[i-1].rank or i
        table.sort(row.chars,function(a,b) return a.name < b.name end)
    end
    return rows
end
local function sendScan(stamp, items, partial)
    local records = {}
    for id, q in pairs(items) do records[#records+1] = table.concat({id,q.price,q.units},",") end
    table.sort(records)
    if #records == 0 then return end
    local chunks, line = {}, ""
    for _, entry in ipairs(records) do
        if #line + #entry >= 185 then chunks[#chunks+1], line = line, "" end
        line = line .. entry .. ";"
    end
    chunks[#chunks+1] = line
    if #chunks > 2048 then return end
    for i, chunk in ipairs(chunks) do
        send(partial and "P" or "Q", table.concat({stamp,i,#chunks,chunk},"|"))
    end
end
function E.rememberScan(stamp, items, partial)
    local market = E.market
    if partial then
        market.partialScanAt, market.partialScan = stamp, items
    elseif not market.scanAt or stamp >= market.scanAt then
        market.scanAt, market.scan = stamp, items
    end
    sendScan(stamp, items, partial)
end
function E.request()
    send("H", tostring(E.market.scanAt or 0))
    E.publish(true)
end
function E.requestHistory(id)
    local stamp = GetServerTime()
    E.historyRequests = E.historyRequests or {}
    if stamp - (E.historyRequests[id] or 0) < 180 then return end
    E.historyRequests[id] = stamp
    send("J", tostring(id))
end
function E.register()
    C_ChatInfo.RegisterAddonMessagePrefix(prefix)
end
function E.receive(p, data, channel, sender)
    if p ~= prefix or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
    if issecretvalue and (issecretvalue(data) or issecretvalue(sender)) then return end
    local kind, scope, body = data:match("^(%u)|([^|]+)|(.+)$")
    if not kind or scope ~= E.marketKey then return end
    local roster = E.lastRoster
    if not roster or not roster[key(sender)] or (E.playerName() and key(sender) == key(E.playerName())) then return end
    if kind == "X" or kind == "Y" or kind == "Z" or kind == "W" then
        if E.receiveJournal then E.receiveJournal(kind,body,sender,E.rosterGUIDs and E.rosterGUIDs[key(sender)],channel) end
        return
    end
    if channel ~= "GUILD" then return end
    local now = GetServerTime()
    if kind == "H" then
        if E.lastResponse and now - E.lastResponse < 120 then return end
        E.lastResponse = now
        if E.market.scanAt and E.market.scanAt > (tonumber(body) or 0) and now - E.market.scanAt < E.day then
            sendScan(E.market.scanAt, E.market.scan)
        end
        if E.market.partialScanAt and E.market.partialScanAt > math.max(tonumber(body) or 0,E.market.scanAt or 0)
            and now - E.market.partialScanAt < E.day then
            sendScan(E.market.partialScanAt, E.market.partialScan, true)
        end
        for id, r in pairs(E.market.ranks) do
            if roster[id] then sendRank("B", r) end
        end
    elseif kind == "J" then
        local id = tonumber(body) or (E.baskets[body] and body)
        if not id or not E.market.history[id] then return end
        E.historyResponses = E.historyResponses or {}
        if now - (E.historyResponses[id] or 0) < 180 then return end
        E.historyResponses[id] = now
        local points = E.market.history[id]
        -- Send the actual observations that define hourly and daily candles.
        local byBucket, buckets = {}, {}
        for _, q in ipairs(points) do
            if q.method == "lowest-buyout" and q.at >= now - 30*E.day then
                local period = q.at > now-E.day and 3600 or E.day
                local interval = period .. ":" .. math.floor(q.at/period)
                local bar = byBucket[interval]
                if not bar then
                    bar = {open=q,high=q,low=q}
                    byBucket[interval], buckets[#buckets+1] = bar, bar
                end
                if q.price > bar.high.price then bar.high = q end
                if q.price < bar.low.price then bar.low = q end
                bar.close = q
            end
        end
        local chunk = ""
        for _, bar in ipairs(buckets) do
            local sent = {}
            for _, q in ipairs({bar.open,bar.high,bar.low,bar.close}) do
                if not sent[q] then
                    sent[q] = true
                    local row = table.concat({q.at,q.price,q.units,q.bad or 0}, ",") .. ";"
                    if #chunk+#row > 166 then send("K", tostring(id).."|"..chunk); chunk = "" end
                    chunk = chunk .. row
                end
            end
        end
        if chunk ~= "" then send("K", tostring(id).."|"..chunk) end
    elseif kind == "K" then
        local instrument, list = body:match("^([A-Z0-9]+)|([%d,;]+)$")
        local id = instrument and (tonumber(instrument) or (E.baskets[instrument] and instrument))
        if not id or not E.historyRequests or now - (E.historyRequests[id] or 0) > 180 then return end
        for entry in list:gmatch("([^;]+);") do
            local at, price, units, bad = entry:match("^(%d+),(%d+),(%d+),(%d+)$")
            at, price, units, bad = tonumber(at),tonumber(price),tonumber(units),tonumber(bad)
            if E.int(at,now-30*E.day,now) and E.int(price,0,E.limit) and E.int(units,0,1000000000)
                and E.int(bad,0,10000000) then
                E.addQuote(id,{at=at,price=price,units=units,bad=bad>0 and bad or nil}, true)
            end
        end
        E.refresh()
    elseif kind == "R" or kind == "B" then
        local name, at, total, oldest, linked = body:match("^([^|]+)|(%d+)|(-?%d+)|(%d+)|([a-f0-9%-]+)$")
        at,total,oldest = tonumber(at),tonumber(total),tonumber(oldest)
        if not name or not roster[key(name)] or (kind == "R" and key(name) ~= key(sender))
            or not E.int(at, 1, now) or not E.int(total, -E.balanceLimit, E.balanceLimit) or not E.int(oldest, 0, at)
            or (linked ~= "-" and (#linked ~= 24 or not linked:match("^[a-f0-9]+$"))) then return end
        report(roster[key(name)],at,total,oldest,linked)
        E.refresh()
    elseif kind == "Q" or kind == "P" then
        local at, part, count, list = body:match("^(%d+)|(%d+)|(%d+)|([%d,;]+)$")
        at,part,count = tonumber(at),tonumber(part),tonumber(count)
        if not E.int(at, now-30*E.day, now) or not E.int(count,1,2048) or not E.int(part,1,count) then return end
        local id = sender .. "|" .. kind .. "|" .. at
        local batch = pending[id]
        if not batch then
            local size = 0
            for _ in pairs(pending) do size = size + 1 end
            if size >= 12 then return end
            batch = {started=now, count=count, received=0, parts={}}
            pending[id] = batch
        end
        if batch.count ~= count or batch.parts[part] then return end
        batch.parts[part], batch.received = list, batch.received + 1
        if batch.received ~= count then return end
        pending[id] = nil
        local items = {}
        for _, chunk in ipairs(batch.parts) do
            for entry in chunk:gmatch("([^;]+);") do
                local item, price, units = entry:match("^(%d+),(%d+),(%d+)$")
                item,price,units = tonumber(item),tonumber(price),tonumber(units)
                if not E.int(item,1,10000000) or not E.int(price,0,E.limit) or not E.int(units,0,1000000000)
                    or ((price == 0) ~= (units == 0)) or items[item] then return end
                items[item] = {at=at,price=price,units=units}
            end
        end
        E.applyScan(at,items,kind=="P")
        if kind=="P" then
            if not E.market.partialScanAt or at > E.market.partialScanAt then
                E.market.partialScanAt,E.market.partialScan = at,items
            end
        elseif not E.market.scanAt or at > E.market.scanAt then
            E.market.scanAt,E.market.scan = at,items
        end
        E.publish()
        E.refresh()
    end
end
