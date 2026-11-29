local _, StatsLog = ...

local MISSING_VALUE = "--"

---@class CharacterData
---@field guid string
---@field raceFile string
---@field classFile string
---@field gender string
---@field statistics table<number, string>

---@return table<string, CharacterData> characters
local function getCharacters()
	StatsLogDB = StatsLogDB or {}
	StatsLogDB.characters = StatsLogDB.characters or {}
	return StatsLogDB.characters
end
StatsLog.GetCharacters = getCharacters

---@return boolean isDeveloperModeEnabled
function StatsLog.IsDeveloperMode()
	return StatsLogDB ~= nil and StatsLogDB.developerMode == true
end

---@return boolean isDeveloperModeEnabled
function StatsLog.ToggleDeveloperMode()
	StatsLogDB = StatsLogDB or {}
	StatsLogDB.developerMode = not StatsLogDB.developerMode
	return StatsLogDB.developerMode
end

---Version 1.1.0: One-time migration from the old `Name-Realm` keys and `name`/`realm` fields to `Name` keys.
---Names are unique per region. `guid` is filled in the next time a character logs in.
function StatsLog.MigrateCharacters()
	local characters = getCharacters()
	local oldKeys = {}
	for key in pairs(characters) do
		if key:find("-", 1, true) then
			oldKeys[#oldKeys + 1] = key
		end
	end

	if #oldKeys > 0 and StatsLog.IsDeveloperMode() then
		StatsLog:PrintMessage(string.format("Keys with hyphen or realm name found (%d), running SavedVariables migration", #oldKeys))
	end

	for _, oldKey in ipairs(oldKeys) do
		local character = characters[oldKey]
		characters[oldKey] = nil
		characters[character.name or oldKey:match("^[^-]+")] = character
		character.name, character.realm = nil, nil
	end

	if StatsLog.IsDeveloperMode() then
		StatsLog:PrintMessage(string.format("Migration complete, %d keys migrated to new format", #oldKeys))
	end
end

---Returns first and second names. Falls back to first name only in case second name is unavailable for some reason.
---@return string name
local function getCurrentCharacterName()
	local firstName, secondName = UnitName("player")
	if secondName and secondName ~= "" then
		return firstName.." "..secondName
	end
	return firstName
end

---Matches by GUID first, then by name.
---*Matching fallback is necessary for migrated entries from name-realm keys (prior to 1.1.0) that don't have GUID populated yet*
---@return string key
function StatsLog.GetCurrentCharacterKey()
	local guid = UnitGUID("player")
	for key, character in pairs(getCharacters()) do
		if character.guid == guid then
			return key
		end
	end
	return getCurrentCharacterName()
end

---Returns all tracked character keys (character names) sorted alphabetically.
---@return string[] keys
function StatsLog.GetSortedCharacterKeys()
	local keys = {}
	for key in pairs(getCharacters()) do
		keys[#keys + 1] = key
	end
	table.sort(keys)
	return keys
end

---Saves the current character's statistics to saved variables.
---@param rows (CategoryHeader|CategoryStatistic|RowSeparator)[]? Pass already-built rows to avoid rebuilding
function StatsLog.SnapshotCurrentCharacter(rows)
	rows = rows or StatsLog.BuildRows()
	if not rows then
		return
	end

	local statistics, count = {}, 0
	for _, row in ipairs(rows) do
		if row.id then
			local text = GetStatistic(row.id)
			if text and text ~= "" and text ~= MISSING_VALUE then
				statistics[row.id] = text
				count = count + 1
			end
		end
	end

	-- If statistics are not yet available, keep existing data instead of wiping it
	if count == 0 then
		if StatsLog.IsDeveloperMode() then
			StatsLog:PrintMessage("refresh skipped, no statistics available yet.")
		end
		return
	end

	local _, raceFile = UnitRace("player")
	local _, classFile = UnitClass("player")
	local characters = getCharacters()
	local oldKey, newKey = StatsLog.GetCurrentCharacterKey(), getCurrentCharacterName()
	if oldKey ~= newKey then
		characters[oldKey] = nil -- character renamed
	end
	characters[newKey] = {
		guid = UnitGUID("player"),
		raceFile = raceFile,
		classFile = classFile,
		gender = UnitSex("player") == 3 and "female" or "male",
		statistics = statistics,
	}

	if StatsLog.IsDeveloperMode() then
		StatsLog:PrintMessage(("refreshed %d statistics."):format(count))
	end
end

-- Statistics whose name contains any of these words (case-insensitive, whole word) should return the maximum available value, not a sum
local RECORD_KEYWORDS = { "most", "highest", "largest", "longest", "biggest", "greatest", "best" }

---@param row CategoryStatistic
---@return boolean
local function usesHighestValue(row)
	-- Any statistic counted account-wide should use the highest value instead of summing all character values
	if row.isAccountWide then
		return true
	end
	local name = row.name:lower()
	for _, keyword in ipairs(RECORD_KEYWORDS) do
		-- %f[%a] / %f[%A] are word boundaries, so "most" doesn't match inside "almost"
		if name:find("%f[%a]"..keyword.."%f[%A]") then
			return true
		end
	end
	return false
end

local COIN_VALUES_IN_COPPER = { Gold = 10000, Silver = 100, Copper = 1 }

---Converts a coin string from GetStatistic (e.g. "3|T...UI-GoldIcon...|t 62|T...UI-SilverIcon...|t") to copper.
---@param text string
---@return number? copper nil when the text is not a coin string
local function parseCoinText(text)
	local copper
	for amount, coin in text:gmatch("([%d,]+)|TInterface\\MoneyFrame\\UI%-(%a+)Icon") do
		copper = (copper or 0) + tonumber((amount:gsub(",", ""))) * (COIN_VALUES_IN_COPPER[coin] or 0)
	end
	return copper
end

---Combines values for a statistic across all known characters (numbers and coin amounts only).
---When a numerical value is returned, the function returns both a localized string representation of the number and the raw number value itself
---@param row CategoryStatistic
---@return string value
---@return number? rawValue
local function getCombinedValue(row)
	local texts, numbers = {}, {}
	local isCoin = false
	local bestLabelledText, bestLabelledCount = nil, -1
	for _, character in pairs(getCharacters()) do
		local text = character.statistics[row.id]
		if text then
			texts[#texts + 1] = text
			local coin = parseCoinText(text)
			isCoin = isCoin or coin ~= nil
			local number = coin or tonumber((text:gsub(",", "")))
			if number then
				numbers[#numbers + 1] = number
			else
				-- "Most" statistics with values that contain non-numeric characters (example: "79 (Beasts)")
				local countText = text:match("^([%d,]+) %(")
				local count = countText and tonumber((countText:gsub(",", "")))
				if count and count > bestLabelledCount then
					bestLabelledCount, bestLabelledText = count, text
				end
			end
		end
	end

	if #texts == 0 then
		return MISSING_VALUE
	end
	if bestLabelledText and #numbers == 0 then
		return bestLabelledText
	end
	if #numbers < #texts then
		return #texts == 1 and texts[1] or "n/a"
	end

	local combined = 0
	for _, number in ipairs(numbers) do
		combined = usesHighestValue(row) and math.max(combined, number) or (combined + number)
	end
	return isCoin and C_CurrencyInfo.GetCoinTextureString(combined) or BreakUpLargeNumbers(combined), combined
end

---Returns `true` when no tracked characters have data for a statistic, `false` otherwise. A value of 0 for a statistic results in `true`.
---@param row CategoryStatistic
---@return boolean
function StatsLog.HasNoAccountData(row)
	return (getCombinedValue(row)) == MISSING_VALUE
end

---Returns the display value for a statistic given a `characterKey`.
---When `characterKey` is `nil` or is not part of tracked data, the account total across all tracked characters is returned.
---@param row CategoryStatistic
---@param characterKey string?
---@return string displayValue
function StatsLog.GetDisplayValue(row, characterKey)
	if characterKey then
		local character = getCharacters()[characterKey]
		return character and character.statistics[row.id] or MISSING_VALUE
	end
	return (getCombinedValue(row))
end
