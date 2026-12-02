local frame = CreateFrame("Frame")
local ready, active
local function allowed()
    if not ready or InCombatLockdown() or UnitAffectingCombat("player") then return false end
    local _, kind = IsInInstance()
    if (issecretvalue and issecretvalue(kind)) or kind == "pvp" or kind == "arena" then return false end
    local guild = GetGuildInfo("player")
    return not (issecretvalue and issecretvalue(guild)) and type(guild) == "string"
        and guild:lower() == "gondor calls for raid"
end

local function reconcile()
    active = allowed()
    if active and not GondorCoinExchange then
        C_AddOns.LoadAddOn("Gondor_Coin_Exchange")
    end
    if GondorCoinExchange then GondorCoinExchange.SetActive(active) end
end

frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LEAVING_WORLD" then ready = false end
    if event == "PLAYER_ENTERING_WORLD" then ready = true end
    if event == "PLAYER_REGEN_DISABLED" then
        active = false
        if GondorCoinExchange then GondorCoinExchange.SetActive(false) end
        return
    end
    reconcile()
end)
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_ENABLED",
    "PLAYER_REGEN_DISABLED", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "ZONE_CHANGED_NEW_AREA"}) do
    frame:RegisterEvent(event)
end

SLASH_GONDORCOIN1 = "/gc"
SlashCmdList.GONDORCOIN = function(input)
    reconcile()
    if active and GondorCoinExchange then
        GondorCoinExchange.Command(input)
    elseif active then
        print("Gondor Coin: enable Gondor Coin Exchange in your addon list.")
    else
        print("Gondor Coin is available to Gondor Calls For Raid outside combat and battlegrounds.")
    end
end
