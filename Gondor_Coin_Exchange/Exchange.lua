local _, E = ...
local events = CreateFrame("Frame")
local ticker
GondorCoinMarket = GondorCoinMarket or {}
GondorCoinPortfolio = GondorCoinPortfolio or {trades={}}
E.portfolio = GondorCoinPortfolio

local function activate()
    E.marketKey = E.scope()
    local market = GondorCoinMarket[E.marketKey]
    if not market then
        market = {latest={},history={},ranks={},valuations={}}
        GondorCoinMarket[E.marketKey] = market
    end
    E.market = market
    E.lastRoster = E.roster()
    E.ah = AuctionHouseFrame and AuctionHouseFrame:IsShown()
    E.register()
    E.request()
end

events:SetScript("OnEvent", function(_, event, ...)
    if not E.active then return end
    if event == "AUCTION_HOUSE_SHOW" then E.ah = true
    elseif event == "AUCTION_HOUSE_CLOSED" then
        E.ah = false
        E.scanGeneration = (E.scanGeneration or 0) + 1
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then E.capture()
    elseif event == "CHAT_MSG_ADDON" then E.receive(...)
    elseif event == "GUILD_ROSTER_UPDATE" then
        local roster = E.roster()
        if roster then
            E.lastRoster = roster
            if not E.rosterReady then E.rosterReady = true; E.request() end
        end
        E.refresh()
    end
end)

GondorCoinExchange = {}
function GondorCoinExchange.SetActive(active)
    if E.active == active then return end
    E.active = active
    if active then
        activate()
        for _, event in ipairs({"AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","REPLICATE_ITEM_LIST_UPDATE",
            "CHAT_MSG_ADDON","GUILD_ROSTER_UPDATE"}) do events:RegisterEvent(event) end
        local tick = 0
        ticker = C_Timer.NewTicker(.2, function()
            E.flush()
            tick = tick + 1
            if tick % 150 == 0 then E.publish(); E.refresh() end
        end)
    else
        E.scanGeneration = (E.scanGeneration or 0) + 1
        events:UnregisterAllEvents()
        if ticker then ticker:Cancel(); ticker = nil end
        E.stopSync()
        E.close()
    end
end

function GondorCoinExchange.Command(input)
    if not E.active then return end
    E.command(input)
end
