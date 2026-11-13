local addonName, StatsLog = ...

local ROW_HEIGHT = 20
local KNOWN_ISSUE_ICON_SIZE = 20
local ICON_COLUMN_WIDTH = KNOWN_ISSUE_ICON_SIZE + 5
local INDENT_WIDTH = 15

local CHARACTER_TAB, ACCOUNT_TAB, OPTIONS_TAB = 1, 2, 3
local CHARACTER_DROPDOWN_ICON_SIZE = 16
local CONNECT_LINKS = {
	{ icon = "X-logo", text = "@PranaviusWoW" },
	{ icon = "Github-logo", text = "Pranavius" },
}
local DISCORD_URL = "https://discord.gg/Vj3D5GeQZh"

---@class StatsLogFrame : Frame & BasicFrameTemplateWithInset

---@class KnownIssueButton : Button
---@field issue KnownIssue
---@field texture Texture

local frame

---@param button KnownIssueButton
local function showIssueTooltip(button)
	local issue = button.issue
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip:SetText(issue.title, 1, 0.82, 0)
	GameTooltip:AddLine(issue.details, 1, 1, 1, true)
	GameTooltip:Show()
end

---Shows a tooltip on each row containing statistic and category IDs when developer mode is enabled
---@param row table
local function showDeveloperTooltip(row)
	local data = row.data
	if not (StatsLog.IsDeveloperMode() and data and data.id) then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetText(data.name, 1, 0.82, 0)
	GameTooltip:AddDoubleLine("Achievement ID", data.id, 1, 1, 1, 1, 1, 1)
	GameTooltip:AddDoubleLine("Category ID", data.categoryID, 1, 1, 1, 1, 1, 1)
	if data.parentCategoryID then
		GameTooltip:AddDoubleLine("Parent category ID", data.parentCategoryID, 1, 1, 1, 1, 1, 1)
	end
	GameTooltip:Show()
end

---@class StatsLogRow: Frame
---@field issueButton KnownIssueButton
---@field name FontString
---@field value FontString
---@field divider Texture
---@field data (CategoryHeader | CategoryStatistic | {isSeparator: true})[]?

---@param row StatsLogRow
local function createRowContents(row)
	row:EnableMouse(true)
	row:SetScript("OnEnter", showDeveloperTooltip)
	row:SetScript("OnLeave", GameTooltip_Hide)

	---@type KnownIssueButton
	local issueButton = CreateFrame("Button", nil, row)
	issueButton:SetSize(KNOWN_ISSUE_ICON_SIZE, KNOWN_ISSUE_ICON_SIZE)
	issueButton:SetPoint("LEFT", 5, 0)
	issueButton:SetScript("OnEnter", showIssueTooltip)
	issueButton:SetScript("OnLeave", GameTooltip_Hide)
	issueButton.texture = issueButton:CreateTexture(nil, "ARTWORK")
	issueButton.texture:SetAllPoints()
	issueButton.texture:SetTexture("Interface\\DialogFrame\\DialogAlertIcon")
	row.issueButton = issueButton

	row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.value:SetPoint("RIGHT", -10, 0)
	row.value:SetJustifyH("RIGHT")

	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	row.name:SetJustifyH("LEFT")

	row.divider = row:CreateTexture(nil, "ARTWORK")
	row.divider:SetColorTexture(1, 1, 1, 0.25)
	row.divider:SetHeight(1)
	row.divider:SetPoint("LEFT", 5, 0)
	row.divider:SetPoint("RIGHT", -5, 0)
end

---@param row StatsLogRow
---@param data (CategoryHeader|CategoryStatistic|{isSeparator: true})[]
local function initializeRow(row, data)
	if not row.name then
		createRowContents(row)
	end

	row.data = data
	row.divider:SetShown(data.isSeparator == true)
	if data.isSeparator then
		row.name:SetText("")
		row.value:SetText("")
		row.issueButton:Hide()
		return
	end

	row.name:ClearAllPoints()
	row.name:SetPoint("LEFT", ICON_COLUMN_WIDTH + data.indent * INDENT_WIDTH, 0)
	row.name:SetPoint("RIGHT", row.value, "LEFT", -10, 0)
	row.name:SetText(data.name..(data.isAccountWide and " (account)" or ""))

	if data.isHeader then
		row.name:SetFontObject("GameFontNormal")
		row.value:SetText("")
		row.issueButton:Hide()
		return
	end

	---@cast data CategoryStatistic

	row.name:SetFontObject("GameFontHighlight")
	-- A nil character key means the account total; the selection is remembered for the Character tab only.
	local characterKey = frame.selectedTab == CHARACTER_TAB and frame.selectedCharacterKey or nil
	row.value:SetText(StatsLog.GetDisplayValue(data, characterKey))

	local issue = StatsLog.KnownIssues[data.id]
	row.issueButton.issue = issue
	row.issueButton:SetShown(issue ~= nil)
end

local TAB_NAMES = { [ACCOUNT_TAB] = "Account Total", [CHARACTER_TAB] = "Character", [OPTIONS_TAB] = "About/Options" }

---@param row CategoryStatistic
---@return boolean
local function hasAccountData(row)
	return not StatsLog.HasNoAccountData(row)
end

---Fetches rows to show based on current tab + search text
---@return (CategoryHeader | CategoryStatistic | {isSeparator: true})[]? visibleRows
local function getVisibleRows()
	local isVisible = frame.selectedTab == ACCOUNT_TAB and hasAccountData or nil
	return StatsLog.BuildRows(isVisible, frame.searchText)
end

local function refreshRows()
	frame.ScrollBox:SetDataProvider(CreateDataProvider(getVisibleRows()))
end

---Returns a formatted label used to identify characters in dropdowns (race icon, class icon, and name)
---@param character CharacterData
---@return string characterLabel
function StatsLog.GetCharacterLabel(character)
	local color = RAID_CLASS_COLORS[character.classFile]
	local name = character.name
	if color then
		name = color:WrapTextInColorCode(name)
	end

	local raceIcon = ("|A:%s:%d:%d|a"):format(GetRaceAtlas(character.raceFile:lower(), character.gender), CHARACTER_DROPDOWN_ICON_SIZE, CHARACTER_DROPDOWN_ICON_SIZE)
	local classIcon = ("|A:%s:%d:%d|a"):format(GetClassAtlas(character.classFile:lower()), CHARACTER_DROPDOWN_ICON_SIZE, CHARACTER_DROPDOWN_ICON_SIZE)
	return ("%s%s %s"):format(raceIcon, classIcon, name)
end

---@param characterKey string
---@return boolean
local function isCharacterSelected(characterKey)
	return frame.selectedCharacterKey == characterKey
end

---@param characterKey string
local function selectCharacter(characterKey)
	frame.selectedCharacterKey = characterKey
	refreshRows()
end

---@param tabID number
local function selectTab(tabID)
	frame.selectedTab = tabID
	PanelTemplates_SetTab(frame, tabID)

	local isCharacterTab = tabID == CHARACTER_TAB
	local isOptionsTab = tabID == OPTIONS_TAB
	frame.OptionsPanel:SetShown(isOptionsTab)
	frame.ScrollBox:SetShown(not isOptionsTab)
	frame.ScrollBar:SetShown(not isOptionsTab)
	frame.SearchBox:SetShown(not isOptionsTab)
	frame.CharacterDropdown:SetShown(isCharacterTab)
	if isOptionsTab then
		return
	end

	if isCharacterTab then
		-- Keep the previous selection if that character still exists, otherwise default to the current one.
		local characters = StatsLog.GetCharacters()
		if not characters[frame.selectedCharacterKey] then
			frame.selectedCharacterKey = characters[StatsLog.GetCurrentCharacterKey()] and StatsLog.GetCurrentCharacterKey()
				or StatsLog.GetSortedCharacterKeys()[1]
		end
		frame.CharacterDropdown:GenerateMenu()
	end

	refreshRows()
end

local function createTabs()
	frame.Tabs = {}
	for tabID, tabName in ipairs(TAB_NAMES) do
		local tab = CreateFrame("Button", "StatsLogFrameTab"..tabID, frame, "PanelTabButtonTemplate")
		tab:SetID(tabID)
		tab:SetText(tabName)
		tab:SetScript("OnClick", function()
			selectTab(tabID)
		end)
		if tabID == 1 then
			tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 10, 0)
		else
			tab:SetPoint("LEFT", frame.Tabs[tabID - 1], "RIGHT", 5, 0)
		end
		frame.Tabs[tabID] = tab
	end
	PanelTemplates_SetNumTabs(frame, #frame.Tabs)
end

---Derives ruleset from "realm" names that match currently known patterns (e.g. `CAMWOWUS1Realm6PvP`, `CAMWOW US1 Realm 6 PvP`).
---Falls back to the full realm name if it doesn't match that format.
---@param realm string
---@return string ruleset
local function getRulesetName(realm)
	return realm:match("^CAMWOW%a+%d+Realm%d+(.+)$") or realm
end

---Fills a dropdown menu with one radio per saved character, grouped by ruleset
---@param rootDescription table
---@param isSelected fun(characterKey: string): boolean
---@param onSelect fun(characterKey: string)
function StatsLog.BuildCharacterMenu(rootDescription, isSelected, onSelect)
	local characters = StatsLog.GetCharacters()

	local keysByTitle, titles = {}, {}
	for _, characterKey in ipairs(StatsLog.GetSortedCharacterKeys()) do
		local title = getRulesetName(characters[characterKey].realm)
		if not keysByTitle[title] then
			keysByTitle[title] = {}
			titles[#titles + 1] = title
		end
		table.insert(keysByTitle[title], characterKey)
	end
	table.sort(titles)

	for _, title in ipairs(titles) do
		rootDescription:CreateTitle(title)
		for _, characterKey in ipairs(keysByTitle[title]) do
			rootDescription:CreateRadio(StatsLog.GetCharacterLabel(characters[characterKey]), isSelected, onSelect, characterKey)
		end
	end
end

local function createCharacterDropdown()
	local dropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
	dropdown:SetPoint("TOPLEFT", frame.SearchBox, "TOPRIGHT", 10, 5)
	dropdown:SetPoint("TOPRIGHT", -15, -35)
	dropdown:SetupMenu(function(_, rootDescription)
		StatsLog.BuildCharacterMenu(rootDescription, isCharacterSelected, selectCharacter)
	end)
	frame.CharacterDropdown = dropdown
end

local function createOptionsPanel()
	local panel = CreateFrame("Frame", nil, frame)
	panel:SetPoint("TOPLEFT", 10, -30)
	panel:SetPoint("BOTTOMRIGHT", -10, 10)

	local version = "v"..C_AddOns.GetAddOnMetadata(addonName, "Version")

	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 10, -10)
	title:SetText(("%s %s"):format(C_AddOns.GetAddOnMetadata(addonName, "Title"), version))

	local credit = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	credit:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
	credit:SetText("Created by Pranavius")

	local connect = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	connect:SetPoint("TOPLEFT", credit, "BOTTOMLEFT", 0, -25)
	connect:SetText("Connect")

	local previous = connect
	for _, link in ipairs(CONNECT_LINKS) do
		local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -5)
		text:SetText(("|TInterface\\AddOns\\%s\\Media\\%s:20:20|t  %s"):format(addonName, link.icon, link.text))
		previous = text
	end

	local discordLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	discordLabel:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -10)
	discordLabel:SetText("Discord")

	local discordBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
	discordBox:SetSize(250, 25)
	discordBox:SetPoint("LEFT", discordLabel, "RIGHT", 15, 0)
	discordBox:SetAutoFocus(false)
	discordBox:SetText(DISCORD_URL)
	discordBox:SetCursorPosition(0)
	discordBox:SetScript("OnEditFocusGained", EditBox_HighlightText)
	discordBox:SetScript("OnEscapePressed", EditBox_ClearFocus)
	discordBox:SetScript("OnTextChanged", function(self)
		-- Only meant to be copied from (blocks edits and resets the value to the Discord URL)
		if self:GetText() ~= DISCORD_URL then
			self:SetText(DISCORD_URL)
		end
	end)

	local about = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	about:SetPoint("TOPLEFT", discordLabel, "BOTTOMLEFT", 0, -25)
	about:SetWidth(440)
	about:SetJustifyH("LEFT")
	about:SetText(StatsLog.AddOnColor:WrapTextInColorCode("About the AddOn\n\n")
		.."Stats Log provides a simple interface to view tracked statistics in WoW: Forever so you can see some interesting facts about your characters' journeys.\n\n"
		.."A dropdown in the "..DARKYELLOW_FONT_COLOR:WrapTextInColorCode("Character").." tab lets you see any character's statistics without logging in to that character (shows current character by default). "
		.."Stats Log also aggregates totals & records for these statistics from tracked character across your entire account, shown in the "..DARKYELLOW_FONT_COLOR:WrapTextInColorCode("Account Total").." tab.\n\n"
		..StatsLog.AddOnColor:WrapTextInColorCode("When Statistics Are Updated\n\n")
		.."    - Character log in and log out\n"
		.."    - Reloading the UI\n"
		.."    - Opening the Stats Log window\n"
		.."    - Entering or leaving a resting area (at most once every 10 seconds)")

	local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -25)
	heading:SetText(DARKYELLOW_FONT_COLOR:WrapTextInColorCode("Options"))

	local description = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	description:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -15)
	description:SetWidth(440)
	description:SetJustifyH("LEFT")
	description:SetText("Clear saved data for one or all characters tracked in Stats Log. A character's statistics are saved again the next time you log into it.")

	local resetButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	resetButton:SetSize(100, 25)
	resetButton:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -10)
	resetButton:SetText("Clear")
	resetButton:SetScript("OnClick", function()
		StatsLog.ShowResetDialog()
	end)

	frame.OptionsPanel = panel
end

local function createSearchBox()
	local searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
	searchBox:SetSize(240, 20)
	searchBox:SetPoint("TOPLEFT", 20, -40)
	searchBox.Instructions:SetText("Search by category or statistic name")
	searchBox:SetScript("OnTextChanged", function(self)
		SearchBoxTemplate_OnTextChanged(self)
		frame.searchText = self:GetText():lower()
		if frame.selectedTab then
			refreshRows()
		end
	end)
	frame.SearchBox = searchBox
end

local function createMainFrame()
	frame = CreateFrame("Frame", "StatsLogFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:Hide()
	frame:SetSize(520, 560)
	frame:SetPoint("CENTER")
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	tinsert(UISpecialFrames, "StatsLogFrame")

	frame.TitleText:SetText("Stats Log")

	frame.ScrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
	frame.ScrollBox:SetPoint("TOPLEFT", 10, -70) -- below the dropdown/search row
	frame.ScrollBox:SetPoint("BOTTOMRIGHT", -30, 10)

	frame.ScrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
	frame.ScrollBar:SetPoint("TOPLEFT", frame.ScrollBox, "TOPRIGHT", 5, 0)
	frame.ScrollBar:SetPoint("BOTTOMLEFT", frame.ScrollBox, "BOTTOMRIGHT", 5, 0)

	local view = CreateScrollBoxListLinearView()
	view:SetElementExtent(ROW_HEIGHT)
	view:SetElementInitializer("Frame", initializeRow)
	ScrollUtil.InitScrollBoxListWithScrollBar(frame.ScrollBox, frame.ScrollBar, view)

	createOptionsPanel()
	createSearchBox() -- must be created first so the character dropdown can anchor to it
	createCharacterDropdown()
	createTabs()
end

function StatsLog.ToggleUI()
	if not frame then
		createMainFrame()
	end

	if frame:IsShown() then
		frame:Hide()
		return
	end

	local rows = StatsLog.BuildRows()
	if not rows then
		return
	end
	StatsLog.SnapshotCurrentCharacter(rows)
	frame:Show()
	selectTab(frame.selectedTab or CHARACTER_TAB)
end
