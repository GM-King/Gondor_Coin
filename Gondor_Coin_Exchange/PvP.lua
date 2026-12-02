local _, E = ...
local function clean(name)
    return name:lower():gsub("%s+", "")
end
function E.playerName()
    local name, realm = UnitName("player")
    if not name then return end
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
        return name:gsub("^%s*(%S+)%s+(%S+)%s*$", "%1-%2")
    end
    return realm and realm ~= "" and name .. "-" .. realm or name
end

function E.earned()
    local data = GondorPvPCharacter
    if type(data) ~= "table" then return end
    local now, earned = GetServerTime(), 0
    for _, r in pairs(data.receipts or {}) do
        if type(r) == "table" and type(r.requester) == "string" and r.requester ~= ""
            and type(r.time) == "number" and r.time >= 0 and r.time <= 4102444800
            and E.int(r.amount, 0, 50) then earned = earned + r.amount end
    end
    for _, r in pairs(data.kosReceipts or {}) do
        if type(r) == "table" and type(r.id) == "string" and #r.id <= 220
            and type(r.owner) == "string" and type(r.victim) == "string"
            and type(r.time) == "number" and r.time >= 0 and r.time <= now + 60 then earned = earned + 5 end
    end
    local realm = GetNormalizedRealmName() or ""
    local scopes = GondorPvPKoS or {}
    local prefix = "gondor calls for raid@"
    if realm == "" then
        local raw = GetRealmName()
        if raw and scopes[prefix .. raw] then realm = raw end
        if realm == "" and (UnitGUID("player") or ""):match("^Player%-6801%-") then
            realm = "CAMWOWAU1Realm2PvP"
        end
    end
    local scope = scopes[prefix .. realm]
    local player = E.playerName()
    if not scope or not player then return earned end
    local own = clean(player)
    if not own:find("-", 1, true) then own = own .. "-" .. clean(realm) end
    local victims = {}
    for _, members in pairs(scope.deathObservations or {}) do
        local _, event = next(members)
        if event then
            local events = victims[event.victim] or {}
            events[#events+1] = {event=event, own=members[own] ~= nil}
            victims[event.victim] = events
        end
    end
    for _, rows in pairs(victims) do
        table.sort(rows, function(a,b)
            if a.event.time ~= b.event.time then return a.event.time < b.event.time end
            return a.event.id < b.event.id
        end)
        local groups = {}
        for _, row in ipairs(rows) do
            local r, group = row.event
            for i = #groups, 1, -1 do
                local candidate = groups[i]
                if r.time - candidate.time > 2 or r.previous > candidate.time then break end
                if candidate.listing == r.listing and not candidate.reporters[r.reporter] then group = candidate end
            end
            if not group then
                group = {time=r.time, listing=r.listing, reporters={}}
                groups[#groups+1] = group
            end
            group.reporters[r.reporter] = true
            if row.own and not group.own then earned, group.own = earned + 5, true end
        end
    end
    return earned
end
