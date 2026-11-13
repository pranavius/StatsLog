local addonName, StatsLog = ...

local RESTING_SNAPSHOT_INTERVAL_SEC = 10
local lastRestingSnapshot

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
eventFrame:RegisterEvent("PLAYER_UPDATE_RESTING")
eventFrame:SetScript("OnEvent", function(_, event, isInitialLogin, isReloadingUi)
	if event == "PLAYER_UPDATE_RESTING" then
		local now = GetTime()
		if lastRestingSnapshot and now - lastRestingSnapshot < RESTING_SNAPSHOT_INTERVAL_SEC then
			if StatsLog.IsDeveloperMode() then
				StatsLog:PrintMessage("Skipped resting snapshot - update occurred within the last 10 seconds")
			end
			return
		end
		lastRestingSnapshot = now
	end

	if event ~= "PLAYER_ENTERING_WORLD" or isInitialLogin or isReloadingUi then
		StatsLog.SnapshotCurrentCharacter()
	end
end)

function StatsLog_AddonCompartmentOnClick()
	StatsLog.ToggleUI()
end

function StatsLog_AddonCompartmentOnEnter(_, menuItem)
	MenuUtil.ShowTooltip(menuItem, function(tooltip)
		tooltip:SetText(C_AddOns.GetAddOnMetadata(addonName, "Title"))
		tooltip:AddLine(C_AddOns.GetAddOnMetadata(addonName, "Notes"), 0.67, 0.67, 0.67, true)
		tooltip:AddLine(" ")
		tooltip:AddLine("Click to open the AddOn window", 1, 1, 1, true)
		tooltip:AddLine("Slash command: "..DARKYELLOW_FONT_COLOR:WrapTextInColorCode("/statslog").." or "..DARKYELLOW_FONT_COLOR:WrapTextInColorCode("/stats"), 1, 1, 1)
	end)
end

function StatsLog_AddonCompartmentOnLeave(_, menuItem)
	MenuUtil.HideTooltip(menuItem)
end

SLASH_STATSLOG1 = "/statslog"
SLASH_STATSLOG2 = "/stats"
SlashCmdList.STATSLOG = function(message)
	-- Extra args to slash commands are all for debugging at the moment
	if message == "acc" then
		StatsLog.PrintAccountWideStatistics()
	elseif message == "dev" then
		StatsLog:PrintMessage("developer mode "..(StatsLog.ToggleDeveloperMode() and "enabled." or "disabled."))
	elseif message == "drift" then
		StatsLog.ScanStatisticDrift()
	else
		StatsLog.ToggleUI()
	end
end
