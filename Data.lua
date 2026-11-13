local _, StatsLog = ...

local ACCOUNT_WIDE_FLAG = ACHIEVEMENT_FLAGS_ACCOUNT or 0x20000

local function doesSearchTermMatch(text, searchTerm)
	local lowerCaseSearchTerm = searchTerm:lower()
	return (text or ""):lower():find(lowerCaseSearchTerm, 1, true) ~= nil
end

---@class CategoryHeader
---@field isHeader boolean
---@field name string
---@field indent number

---@class CategoryStatistic
---@field id number
---@field name string
---@field categoryID number
---@field parentCategoryID number?
---@field indent number
---@field isAccountWide boolean

---Returns row details to render for a category - category, child categories (if any), and related stats.
---Returns `nil` if nothing under the category passes `isVisible`, so empty categories (and parents whose
---children are all empty) are left out.
---@param childrenByParent table<number, number[]>
---@param categoryID number
---@param depth number
---@param isVisible (fun(CategoryStatistic): boolean)|boolean|nil
---@param searchText string?
---@return (CategoryHeader|CategoryStatistic)[]? categoryRows
local function getRowsForCategory(childrenByParent, categoryID, depth, isVisible, searchText)
	local categoryName = GetCategoryInfo(categoryID)
	-- Matching category keeps everything. Otherwise, only matching stats and their category header(s) are kept.
	if searchText and doesSearchTermMatch(categoryName, searchText) then
		searchText = nil
	end

	local _, parentID = GetCategoryInfo(categoryID)
	local categoryRows = { { isHeader = true, name = categoryName, indent = depth } }

	for index = 1, (GetCategoryNumAchievements(categoryID)) do
		local statisticID, name, _, _, _, _, _, _, flags = GetAchievementInfo(categoryID, index)
		if statisticID then
			local row = {
				id = statisticID,
				name = name,
				categoryID = categoryID,
				parentCategoryID = parentID and parentID > 0 and parentID or nil,
				indent = depth + 1,
				isAccountWide = bit.band(flags or 0, ACCOUNT_WIDE_FLAG) ~= 0,
			}
			if (not isVisible or isVisible(row)) and (not searchText or doesSearchTermMatch(name, searchText)) then
				categoryRows[#categoryRows + 1] = row
			end
		end
	end

	for _, childID in ipairs(childrenByParent[categoryID] or {}) do
		local childRows = getRowsForCategory(childrenByParent, childID, depth + 1, isVisible, searchText)
		if childRows then
			for _, childRow in ipairs(childRows) do
				categoryRows[#categoryRows + 1] = childRow
			end
		end
	end

	-- No stats to show (only category header)
	if #categoryRows == 1 then
		return nil
	end
	return categoryRows
end

---@alias RowSeparator { isSeparator: true }

---Builds rows for stats grouped by category (and parent category if applicable).
---Returns `nil` if any of the necessary API functions are not available
---@param isVisible (fun(CategoryStatistic): boolean)|boolean|nil
---@param searchText string?
---@return (CategoryHeader|CategoryStatistic|RowSeparator)[]? rows
function StatsLog.BuildRows(isVisible, searchText)
	if searchText == "" then
		searchText = nil
	end

	if not (GetStatisticsCategoryList and GetCategoryInfo and GetCategoryNumAchievements and GetAchievementInfo) then
		return nil
	end

	local categoryIDs = GetStatisticsCategoryList()
	local isListed = {}
	for _, categoryID in ipairs(categoryIDs) do
		isListed[categoryID] = true
	end

	-- A category is top-level unless its parent is also in the statistics list.
	local topLevelIDs, childrenByParent = {}, {}
	for _, categoryID in ipairs(categoryIDs) do
		local _, parentID = GetCategoryInfo(categoryID)
		if parentID and isListed[parentID] then
			childrenByParent[parentID] = childrenByParent[parentID] or {}
			tinsert(childrenByParent[parentID], categoryID)
		else
			tinsert(topLevelIDs, categoryID)
		end
	end

	local rows = {}
	for _, categoryID in ipairs(topLevelIDs) do
		local categoryRows = getRowsForCategory(childrenByParent, categoryID, 0, isVisible, searchText)
		if categoryRows then
			if #rows > 0 then
				rows[#rows + 1] = { isSeparator = true }
			end
			for _, categoryRow in ipairs(categoryRows) do
				rows[#rows + 1] = categoryRow
			end
		end
	end
	return rows
end

---@class KnownIssue
---@field title string
---@field details string

-- Statistic ID & issue details shown when hovering the warning icon on a statistic's row
---@type table<number, KnownIssue>
StatsLog.KnownIssues = {
	[926] = {
		title = "Counts progress, not Exalted",
		details = "This statistic appears to count reputation with any progress instead of ones that you reach Exalted with.",
	},
	[1202] = {
		title = "Counts progress, not maximum skill",
		details = "This statistic appears to count weapon skills with any progress instead of ones that you reach maximum skill level with.",
	},
}

---**DEBUGGING FUNCTION:** Prints every account-wide statistic and its value to chat
function StatsLog.PrintAccountWideStatistics()
	local rows = StatsLog.BuildRows()
	if not rows then
		StatsLog:PrintMessage("One or more required APIs not available.")
		return
	end

	for _, row in ipairs(rows) do
		if row.isAccountWide then
			---@cast row CategoryStatistic
			print(row.id, "--", row.name, "=", (GetStatistic(row.id)))
		end
	end
end

---**DEBUGGING FUNCTION:** Finds statistics whose returned values don't align with the expected values/actual completed criteria.
---Only works for plain numbers right now - not foolproof (don't got time for all that)
function StatsLog.ScanStatisticDrift()
	local rows = StatsLog.BuildRows()
	if not rows then
		StatsLog:PrintMessage("the statistics API is not available on this client.")
		return
	end

	local flaggedCount = 0
	for _, row in ipairs(rows) do
		if row.id then
			local criteriaCount = GetAchievementNumCriteria(row.id)
			local progressCount, hasIncompleteProgress = 0, false
			for index = 1, criteriaCount do
				local _, _, _, quantity, requirement = GetAchievementCriteriaInfo(row.id, index)
				if (quantity or 0) > 0 then
					progressCount = progressCount + 1
					hasIncompleteProgress = hasIncompleteProgress or quantity < (requirement or 0)
				end
			end

			local value = tonumber((GetStatistic(row.id)))
			if criteriaCount > 1 and hasIncompleteProgress and progressCount == value then
				flaggedCount = flaggedCount + 1
				StatsLog:PrintMessage(row.id, row.name, progressCount, StatsLog.KnownIssues[row.id] and "(known)" or "(NEW)")
			end
		end
	end
	StatsLog:PrintMessage(("drift scan flagged %d statistic(s)."):format(flaggedCount))
end
