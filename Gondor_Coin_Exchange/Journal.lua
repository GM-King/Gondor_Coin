local _, E = ...
local wireLimit = 1000000000
local emptyHash = "00000000"
local versions, conflicts, requests, transfers, outgoing
local outgoingIndex = 0
local guid, owner, saved, recoveryUntil

local function rowText(row)
    return table.concat({row.id, row.qty, row.price, row.at, row.action or "-"}, ",")
end

local function parseRow(line)
    local id, qty, price, at, action = line:match("^([%dA-Z]+),(-?%d+),(%d+),(%d+),([%a%-]+)$")
    id, qty, price, at = tonumber(id) or id, tonumber(qty), tonumber(price), tonumber(at)
    if not (E.int(id,1,10000000) or E.baskets[id]) or not E.int(qty,-100000,100000) or qty == 0
        or not E.int(price,1,E.limit) or not E.int(at,1,4102444800) then return end
    if action ~= "-" and not (type(id) == "number" and
        ((action == "short" and qty < 0) or (action == "cover" and qty > 0))) then return end
    return {id=id, qty=qty, price=price, at=at, action=action ~= "-" and action or nil}
end

local function snapshot(trades)
    if type(trades) ~= "table" then return end
    local journal = {rows={}, hashes={[0]=emptyHash}}
    local positions = {}
    for index, trade in pairs(trades) do
        if not E.int(index,1,#trades) or type(trade) ~= "table" then return end
        if type(trade.id) ~= "number" and type(trade.id) ~= "string" then return end
        if type(trade.qty) ~= "number" or type(trade.price) ~= "number" or type(trade.at) ~= "number"
            or (trade.action and type(trade.action) ~= "string") then return end
    end
    for i = 1, #trades do
        if not trades[i] then return end
        local line = rowText(trades[i])
        local trade = parseRow(line)
        if not trade then return end
        local held = positions[trade.id] or 0
        if trade.action == "short" and held > 0 or trade.action == "cover" and held > -trade.qty
            or not trade.action and (held < 0 or held + trade.qty < 0) then return end
        positions[trade.id] = held + trade.qty
        journal.rows[i] = trade
        journal.hashes[i] = E.journalChecksum(journal.hashes[i-1] .. line)
    end
    return journal
end

local function compare(a,b)
    local common = math.min(#a.rows,#b.rows)
    if a.hashes[common] ~= b.hashes[common] then return "conflict" end
    if #a.rows < #b.rows then return "extend" end
    return "keep"
end

local function store(id, name, journal, old)
    versions[id] = journal
    local entry = saved[id] or {}
    entry.name = name
    if old and #old.rows > 0 then entry.previous = old.rows end
    entry.current = journal.rows
    saved[id] = entry
end

local function accept(id, name, journal)
    local old = versions[id]
    local decision = old and compare(old,journal) or "extend"
    if decision == "conflict" then
        saved[id] = saved[id] or {name=name, current=old.rows}
        if not conflicts[id] then
            saved[id].conflict = journal.rows
            conflicts[id] = journal
        end
    elseif decision == "extend" then
        store(id,name,journal,old)
        if id == guid then
            E.portfolio.trades = snapshot(journal.rows).rows
            recoveryUntil = nil
        end
    end
    return decision
end

local function summary(journal)
    local count = #journal.rows
    return count .. "|" .. journal.hashes[count]
end

function E.initJournal(portfolio, backups)
    E.portfolio = type(portfolio) == "table" and portfolio or {}
    guid, owner, saved = UnitGUID("player"), E.playerName(), backups
    versions, conflicts, requests, transfers, outgoing = {}, {}, {}, {}, {}
    recoveryUntil = nil
    for id, entry in pairs(saved) do
        if type(entry) == "table" and type(entry.name) == "string" then
            local current, previous = snapshot(entry.current), snapshot(entry.previous)
            versions[id] = current or previous
            conflicts[id] = snapshot(entry.conflict)
            if current and previous then accept(id,entry.name,previous) end
        end
    end
    if not guid or not owner then
        E.portfolio.trades = E.portfolio.trades or {}
        return E.portfolio
    end
    local localJournal = snapshot(E.portfolio.trades)
    local backup = versions[guid]
    if localJournal and #localJournal.rows > 0 then
        if accept(guid,owner,localJournal) == "keep" and backup and #backup.rows > #localJournal.rows then
            E.portfolio.trades = snapshot(backup.rows).rows
        end
        -- Preserve the original file on a fork. Trading stays paused.
    elseif backup and #backup.rows > 0 then
        E.portfolio.trades = snapshot(backup.rows).rows
    else
        if E.portfolio.trades ~= nil and not localJournal then
            saved[guid] = saved[guid] or {name=owner}
            saved[guid].damaged = E.portfolio.trades
        end
        E.portfolio.trades = {}
        versions[guid] = snapshot({})
        recoveryUntil = GetServerTime()+15
    end
    return E.portfolio
end

function E.journalStatus()
    if not guid or not owner then return "Waiting for character identity.", true end
    if saved[guid] and saved[guid].conflict then return "Portfolio backup conflict. Trading is paused.", true end
    if recoveryUntil and GetServerTime() < recoveryUntil then return "Checking guild backups...", true end
    return "Automatic guild backups enabled."
end

function E.journalTradeError()
    local status, blocked = E.journalStatus()
    if blocked then return status end
end

function E.journalSync()
    if not guid or not versions[guid] then return end
    E.sendJournal("Y",guid .. "|" .. summary(versions[guid]))
    if #versions[guid].rows > 0 and not (saved[guid] and saved[guid].conflict) then
        E.sendJournal("X",guid .. "|" .. summary(versions[guid]))
    end
end

function E.pauseJournal()
    requests, transfers, outgoing = {}, {}, {}
end

function E.nextJournalPacket()
    if not outgoing or #outgoing == 0 then return end
    outgoingIndex = outgoingIndex % #outgoing + 1
    local job = outgoing[outgoingIndex]
    local index = job.index
    local rows = {}
    for i = index, math.min(index+2,job.count) do rows[#rows+1] = rowText(job.journal.rows[i]) end
    job.index = index+3
    if job.index > job.count then table.remove(outgoing,outgoingIndex); outgoingIndex = outgoingIndex-1 end
    return "Z|"..E.marketKey.."|"..job.id.."|"..job.count.."|"..job.hash.."|"..job.base.."|"..index.."|"..
        table.concat(rows,";"), job.sender
end

function E.recordJournal()
    local journal = snapshot(E.portfolio.trades)
    if not journal or not guid then return end
    store(guid,owner,journal,versions[guid])
    E.sendJournal("X",guid .. "|" .. summary(journal))
end

function E.receiveJournal(kind, body, sender, senderGUID, channel)
    if not guid then return end
    local id, count, hash, extra = body:match("^(Player%-%d+%-%x+)|(%d+)|(%x+)(.*)$")
    count = tonumber(count)
    if not id or #id > 40 or not E.int(count,0,wireLimit) or #hash ~= 8 then return end
    local journal = versions[id]
    local now = GetServerTime()
    if kind == "Y" and channel == "GUILD" and senderGUID == id then
        if journal and #journal.rows >= count and #journal.rows > 0 and
            (#journal.rows > count or journal.hashes[count] ~= hash) then
            E.sendJournal("X",id .. "|" .. summary(journal),sender)
        end
    elseif kind == "X" and count > 0 and (senderGUID == id or (id == guid and channel == "WHISPER")) then
        local source = requests[id]
        if journal and journal.hashes[count] == hash then return end
        if conflicts[id] and conflicts[id].hashes[count] == hash then return end
        if source and now-source.at < 45 then return end
        local base = journal and #journal.rows < count and #journal.rows or 0
        local baseHash = base > 0 and journal.hashes[base] or emptyHash
        local name = id == guid and owner or sender
        requests[id] = {sender=sender, at=now, count=count, hash=hash, name=name}
        transfers[id] = nil
        if id == guid and #versions[guid].rows == 0 then recoveryUntil = now+45 end
        E.sendJournal("W",id.."|"..count.."|"..hash.."|"..base.."|"..baseHash,sender)
    elseif kind == "W" and channel == "WHISPER" and (id == guid or id == senderGUID) then
        local base, baseHash = extra:match("^|(%d+)|(%x+)$")
        base = tonumber(base)
        if not journal or journal.hashes[count] ~= hash or not E.int(base,0,count-1) then return end
        if journal.hashes[base] ~= baseHash then base = 0 end
        for i, job in ipairs(outgoing) do
            if job.id == id and job.sender == sender then table.remove(outgoing,i); break end
        end
        outgoing[#outgoing+1] = {id=id,count=count,hash=hash,base=base,index=base+1,journal=journal,sender=sender}
    elseif kind == "Z" and channel == "WHISPER" then
        local request = requests[id]
        if not request or request.sender ~= sender or request.count ~= count or request.hash ~= hash then return end
        local base, index, lines = extra:match("^|(%d+)|(%d+)|([%w,;%-]+)$")
        base, index = tonumber(base), tonumber(index)
        if not E.int(base,0,count-1) or not E.int(index,base+1,count)
            or (base > 0 and (not journal or not journal.rows[base])) then return end
        local batch = transfers[id] or {rows={}, got=base, base=base}
        if batch.base ~= base then return end
        local rows = {}
        for line in lines:gmatch("[^;]+") do
            local trade = parseRow(line)
            if not trade or #rows == 3 or index+#rows > count then return end
            rows[#rows+1] = trade
        end
        for i, trade in ipairs(rows) do
            local slot = index+i-1
            if not batch.rows[slot] then
                batch.rows[slot], batch.got = trade, batch.got+1
                request.at = now
                if id == guid and #versions[guid].rows == 0 then recoveryUntil = now+45 end
            end
        end
        transfers[id] = batch
        if batch.got ~= count then return end
        for i = 1, base do batch.rows[i] = journal.rows[i] end
        transfers[id], requests[id] = nil, nil
        local incoming = snapshot(batch.rows)
        if incoming and incoming.hashes[count] == hash then
            local result = accept(id,request.name,incoming)
            if id == guid and result == "extend" then E.journalSync() end
            if id ~= guid and result == "conflict" and journal then
                E.sendJournal("X",id.."|"..summary(journal),sender)
            end
            E.refresh()
        end
    end
end
