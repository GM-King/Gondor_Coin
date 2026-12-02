local _, E = ...
local events = CreateFrame("Frame")
local ticker, ahButton
local loaded, requested

function E.scanStatus(message)
    E.status = message
    if ahButton then ahButton:SetEnabled(not E.scanState) end
    if E.ah then print("Gondor Coin: " .. message) end
    E.refresh()
end

local function updateAHButton()
    if not E.active or not AuctionHouseFrame or not E.marketOpen() or C_AddOns.IsAddOnLoaded("Auctionator") then
        if ahButton then ahButton:Hide() end
        return
    end
    if not ahButton then
        ahButton = CreateFrame("Button",nil,AuctionHouseFrame,"UIPanelButtonTemplate")
        ahButton:SetSize(155,23)
        ahButton:SetPoint("TOPLEFT",AuctionHouseFrame,"TOPLEFT",68,-7)
        ahButton:SetText("Gondor Coin Full Scan")
        ahButton:SetScript("OnClick",function() E.scanStatus(E.startScan()) end)
    end
    ahButton:Show()
    ahButton:SetEnabled(not E.scanState)
end

local function activate()
    E.marketKey = E.scope()
    local market = GondorCoinMarket[E.marketKey]
    if not market then
        market = {latest={},history={},ranks={},valuations={}}
        GondorCoinMarket[E.marketKey] = market
    end
    E.market = market
    E.useLowestBuyout(market)
    E.connectAuctionator()
    E.lastRoster = E.roster()
    E.ah = AuctionHouseFrame and AuctionHouseFrame:IsShown()
    E.register()
    E.request()
    E.journalSync()
    E.showMinimap(true)
    updateAHButton()
end

events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" and (...) == "Gondor_Coin_Exchange" then
        loaded = true
        if requested then GondorCoinExchange.SetActive(true) end
        return
    end
    if not E.active then return end
    if event == "AUCTION_HOUSE_SHOW" then
        E.ah = true
        E.connectAuctionator()
        C_Timer.After(0,updateAHButton)
    elseif event == "ADDON_LOADED" then
        E.connectAuctionator()
        updateAHButton()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        E.ah = false
        E.cancelScan()
        updateAHButton()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then E.captureNative()
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "COMMODITY_SEARCH_RESULTS_ADDED" then
        E.captureCommodity(...)
    elseif event == "CHAT_MSG_ADDON" then E.receive(...)
    elseif event == "GUILD_ROSTER_UPDATE" then
        local roster = E.roster()
        if roster then
            E.lastRoster = roster
            if not E.rosterReady then E.rosterReady = true; E.request(); E.journalSync() end
        end
        E.refresh()
    end
end)
events:RegisterEvent("ADDON_LOADED")

GondorCoinExchange = {}
function GondorCoinExchange.SetActive(active)
    requested = active
    if not loaded then return end
    if E.active == active then return end
    E.active = active
    if active then
        GondorCoinMarket = GondorCoinMarket or {}
        if type(GondorCoinJournalBackups) ~= "table" then GondorCoinJournalBackups = {} end
        if not E.portfolio then GondorCoinPortfolio = E.initJournal(GondorCoinPortfolio,GondorCoinJournalBackups) end
        activate()
        for _, event in ipairs({"AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","REPLICATE_ITEM_LIST_UPDATE",
            "COMMODITY_SEARCH_RESULTS_UPDATED","COMMODITY_SEARCH_RESULTS_ADDED",
            "CHAT_MSG_ADDON","GUILD_ROSTER_UPDATE","ADDON_LOADED"}) do events:RegisterEvent(event) end
        local tick = 0
        ticker = C_Timer.NewTicker(.2, function()
            E.flush()
            tick = tick + 1
            if tick % 150 == 0 then E.publish(); E.refresh() end
            if tick % 450 == 0 then
                E.lastRoster = E.roster() or E.lastRoster
                E.journalSync()
            end
        end)
    else
        E.cancelScan()
        events:UnregisterAllEvents()
        updateAHButton()
        if ticker then ticker:Cancel(); ticker = nil end
        E.stopSync()
        E.pauseJournal()
        E.showMinimap(false)
        E.close()
    end
end

function GondorCoinExchange.Command(input)
    if not E.active then return end
    E.command(input)
end
