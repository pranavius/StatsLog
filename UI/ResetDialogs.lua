local _, StatsLog = ...

local choiceDialog, characterDialog

---Creates a dialog frame using provided attributes
---@param name string
---@param title string
---@param height number
---@return Frame & BasicFrameTemplateWithInset dialog
local function createDialogFrame(name, title, height)
	local dialog = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
	dialog:Hide()
	dialog:SetSize(360, height)
	dialog:SetPoint("CENTER")
	dialog:SetFrameStrata("DIALOG")
	dialog:EnableMouse(true)
	tinsert(UISpecialFrames, name)

	dialog.TitleText:SetText(title)

	dialog.text = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	dialog.text:SetPoint("TOP", 0, -35)
	dialog.text:SetWidth(320)
	dialog.text:SetJustifyH("CENTER")
	return dialog
end

---@param dialog Frame & BasicFrameTemplateWithInset
---@param label string
---@param width number? Default width is 100
---@return Button button
local function createDialogButton(dialog, label, width)
	local button = CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
	button:SetSize(width or 100, 25)
	button:SetText(label)
	return button
end

---Executes the provided callback function to clear AddOn data, then reloads the UI.
local function clearDataAndReload(clearDataCallback)
	clearDataCallback()
	ReloadUI()
end

local function createCharacterDialog()
	local dialog = createDialogFrame("StatsLogResetCharacterDialog", "Clear Character Data", 210)
	dialog.text:SetText("Choose a character to delete statistics for\n\n"..ERROR_COLOR:WrapTextInColorCode("Clearing data will reload the UI"))

	dialog.dropdown = CreateFrame("DropdownButton", nil, dialog, "WowStyle1DropdownTemplate")
	dialog.dropdown:SetPoint("TOP", 0, -100)
	dialog.dropdown:SetWidth(300)
	dialog.dropdown:SetDefaultText("Select a character")
	dialog.dropdown:SetupMenu(function(_, rootDescription)
		StatsLog.BuildCharacterMenu(
			rootDescription,
			function(key) return dialog.selectedKey == key end,
			function(key)
				dialog.selectedKey = key
				dialog.confirm:Enable()
			end
		)
	end)

	dialog.confirm = createDialogButton(dialog, "Confirm")
	dialog.confirm:SetPoint("BOTTOMRIGHT", dialog, "BOTTOM", -5, 15)
	dialog.confirm:SetScript("OnClick", function()
		clearDataAndReload(function() StatsLog.GetCharacters()[dialog.selectedKey] = nil end)
	end)

	local cancel = createDialogButton(dialog, "Cancel")
	cancel:SetPoint("BOTTOMLEFT", dialog, "BOTTOM", 5, 15)
	cancel:SetScript("OnClick", function()
		dialog:Hide()
	end)

	dialog:SetScript("OnShow", function()
		dialog.selectedKey = nil
		dialog.confirm:Disable()
		dialog.dropdown:GenerateMenu()
	end)
	return dialog
end

local function CreateChoiceDialog()
	local dialog = createDialogFrame("StatsLogResetDialog", "Clear Statistics Data", 210)
	dialog.text:SetText("Which saved data do you want to clear?\n\n"
		..DARKYELLOW_FONT_COLOR:WrapTextInColorCode("Character:").." Delete data for one character\n"
		..DARKYELLOW_FONT_COLOR:WrapTextInColorCode("Account:").." Delete data for all tracked characters\n\n"
		..ERROR_COLOR:WrapTextInColorCode("Clearing data will reload the UI")
	)

	local character = createDialogButton(dialog, "Character")
	character:SetPoint("BOTTOM", dialog, "BOTTOM", -105, 15)
	character:SetScript("OnClick", function()
		dialog:Hide()
		characterDialog = characterDialog or createCharacterDialog()
		characterDialog:Show()
	end)

	local account = createDialogButton(dialog, "Account")
	account:SetPoint("BOTTOM", dialog, "BOTTOM", 0, 15)
	account:SetScript("OnClick", function()
		clearDataAndReload(function() StatsLogDB = nil end)
	end)

	local cancel = createDialogButton(dialog, "Cancel")
	cancel:SetPoint("BOTTOM", dialog, "BOTTOM", 105, 15)
	cancel:SetScript("OnClick", function()
		dialog:Hide()
	end)
	return dialog
end

function StatsLog.ShowResetDialog()
	choiceDialog = choiceDialog or CreateChoiceDialog()
	choiceDialog:Show()
end
