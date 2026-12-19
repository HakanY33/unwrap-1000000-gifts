--!strict
-- DataManager: 3 Personal Save Slots (RTBF-safe UserId keys), MemoryStore Live Rejoin, RAM Snapshots, Donations Top 20

local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local DataManager = {}

local SAVE_STORE_NAME = "Unwrap1M_Saves_v1"
local DONATION_STORE_NAME = "Unwrap1M_Donations_v1"
local LIVE_RUNS_MAP_NAME = "Unwrap1M_LiveRuns_v1"

local saveStore: DataStore? = nil
local donationStore: OrderedDataStore? = nil
local liveRunsMap: MemoryStoreHashMap? = nil

pcall(function()
	saveStore = DataStoreService:GetDataStore(SAVE_STORE_NAME)
end)
pcall(function()
	donationStore = DataStoreService:GetOrderedDataStore(DONATION_STORE_NAME)
end)
pcall(function()
	liveRunsMap = MemoryStoreService:GetHashMap(LIVE_RUNS_MAP_NAME)
end)

-- Per-player loaded profile cache + RAM snapshot for mid-run reconnects + Rejoin security allowlist
local playerProfiles: { [number]: any } = {}
DataManager.SavedRunProgress = {} :: { [number]: any }
DataManager.AllowedRejoinCodes = {} :: { [Player]: { [string]: boolean } }

function DataManager.CreateEmptySlot(slotId: string)
	local levels: { [string]: number } = {}
	for _, key in ipairs(GameConfig.UPGRADE_ORDER) do
		levels[key] = 0
	end
	local factoryLevels: { [string]: number } = {}
	for _, key in ipairs(GameConfig.FACTORY_ORDER) do
		factoryLevels[key] = 0
	end
	return {
		SlotId = slotId,
		HasData = false,
		GiftsLeft = GameConfig.TOTAL_GIFTS,
		ElapsedSeconds = 0,
		Cash = 0,
		ToolTier = 1,
		OwnedTools = { ["1"] = true }, -- String keys for safe JSON DataStore serialization!
		Levels = levels,
		FactoryLevels = factoryLevels,
		PlacedModules = {} :: { [string]: string },
		OverdriveUses = 0,
		UnwrappedTotal = 0,
		NextMilestoneIndex = 1,
		PartyLabel = "Solo Run",
		Completed = false,
		UpdatedAt = 0,
	}
end

local function createDefaultProfile()
	return {
		SelectedSlot = "1",
		Slots = {
			["1"] = DataManager.CreateEmptySlot("1"),
			["2"] = DataManager.CreateEmptySlot("2"),
			["3"] = DataManager.CreateEmptySlot("3"),
		},
		RedeemedCodes = {} :: { [string]: boolean },
		NotifyOptedIn = false,
		TotalDonated = 0,
	}
end

local function reconcileProfile(raw: any)
	local def = createDefaultProfile()
	if type(raw) ~= "table" then
		return def
	end
	if type(raw.SelectedSlot) == "string" and (raw.SelectedSlot == "1" or raw.SelectedSlot == "2" or raw.SelectedSlot == "3") then
		def.SelectedSlot = raw.SelectedSlot
	end
	if type(raw.Slots) == "table" then
		for _, sid in ipairs({ "1", "2", "3" }) do
			local src = raw.Slots[sid]
			if type(src) == "table" then
				local dst = def.Slots[sid]
				dst.HasData = src.HasData == true
				dst.GiftsLeft = type(src.GiftsLeft) == "number" and math.clamp(src.GiftsLeft, 0, GameConfig.TOTAL_GIFTS) or GameConfig.TOTAL_GIFTS
				dst.ElapsedSeconds = type(src.ElapsedSeconds) == "number" and math.max(0, src.ElapsedSeconds) or 0
				dst.Cash = type(src.Cash) == "number" and math.max(0, src.Cash) or 0
				dst.ToolTier = type(src.ToolTier) == "number" and math.clamp(src.ToolTier, 1, #GameConfig.TOOLS) or 1
				dst.UnwrappedTotal = type(src.UnwrappedTotal) == "number" and math.max(0, src.UnwrappedTotal) or 0
				dst.NextMilestoneIndex = type(src.NextMilestoneIndex) == "number" and math.max(1, src.NextMilestoneIndex) or 1
				dst.PartyLabel = type(src.PartyLabel) == "string" and src.PartyLabel or "Solo Run"
				dst.Completed = src.Completed == true
				dst.UpdatedAt = type(src.UpdatedAt) == "number" and src.UpdatedAt or 0
				if type(src.OwnedTools) == "table" then
					dst.OwnedTools = { ["1"] = true }
					for k, v in pairs(src.OwnedTools) do
						if v then dst.OwnedTools[tostring(k)] = true end
					end
				end
				if type(src.Levels) == "table" then
					for _, key in ipairs(GameConfig.UPGRADE_ORDER) do
						local lv = src.Levels[key]
						if type(lv) == "number" then
							dst.Levels[key] = math.clamp(math.floor(lv), 0, GameConfig.UPGRADES[key].MaxLevel)
						end
					end
				end
				if type(src.FactoryLevels) == "table" then
					for _, key in ipairs(GameConfig.FACTORY_ORDER) do
						local lv = src.FactoryLevels[key]
						if type(lv) == "number" then
							dst.FactoryLevels[key] = math.clamp(math.floor(lv), 0, GameConfig.FACTORY_MODULES[key].MaxLevel)
						end
					end
				end
				if type(src.PlacedModules) == "table" then
					for sk, mk in pairs(src.PlacedModules) do
						if type(mk) == "string" and GameConfig.FACTORY_MODULES[mk] then
							dst.PlacedModules[tostring(sk)] = mk
						end
					end
				end
				dst.OverdriveUses = type(src.OverdriveUses) == "number" and math.max(0, math.floor(src.OverdriveUses)) or 0
			end
		end
	end
	if type(raw.RedeemedCodes) == "table" then
		for k, v in pairs(raw.RedeemedCodes) do
			if v then def.RedeemedCodes[tostring(k)] = true end
		end
	end
	def.NotifyOptedIn = raw.NotifyOptedIn == true
	def.TotalDonated = type(raw.TotalDonated) == "number" and raw.TotalDonated or 0
	return def
end

function DataManager.LoadProfile(player: Player)
	local uid = player.UserId
	if playerProfiles[uid] then
		return playerProfiles[uid]
	end
	local raw = nil
	if saveStore then
		local ok, res = pcall(function()
			return saveStore:GetAsync(tostring(uid)) -- Strictly UserId key for automated RTBF!
		end)
		if ok then
			raw = res
		end
	end
	local profile = reconcileProfile(raw)
	playerProfiles[uid] = profile
	return profile
end

function DataManager.GetProfile(player: Player)
	return playerProfiles[player.UserId] or DataManager.LoadProfile(player)
end

function DataManager.SaveProfile(player: Player): boolean
	local profile = playerProfiles[player.UserId]
	if not profile or not saveStore then
		return false
	end
	local ok, err = pcall(function()
		saveStore:SetAsync(tostring(player.UserId), profile)
	end)
	if not ok and not RunService:IsStudio() then
		warn("[DataManager] Save failed for " .. player.Name .. ": " .. tostring(err))
	end
	return ok
end

function DataManager.DeleteSlot(player: Player, slotId: string)
	if slotId ~= "1" and slotId ~= "2" and slotId ~= "3" then
		return
	end
	local profile = DataManager.GetProfile(player)
	profile.Slots[slotId] = DataManager.CreateEmptySlot(slotId)
	DataManager.SaveProfile(player)
end

function DataManager.CleanupPlayer(player: Player)
	DataManager.AllowedRejoinCodes[player] = nil
	playerProfiles[player.UserId] = nil
end

-- ============================================================
-- LIVE REJOIN & FRIEND RUNS (MemoryStore HashMap)
-- ============================================================
function DataManager.PublishLiveRun(participants: { [number]: string }, accessCode: string, hostName: string, giftsLeft: number, playersCount: number)
	if not liveRunsMap or accessCode == "" then
		return
	end
	local payload = {
		AccessCode = accessCode,
		HostName = hostName,
		GiftsLeft = math.floor(giftsLeft),
		PlayersCount = playersCount,
		UpdatedAt = os.time(),
	}
	for userId, _ in pairs(participants) do
		pcall(function()
			liveRunsMap:SetAsync("u_" .. tostring(userId), payload, 1800)
		end)
	end
end

function DataManager.ClearLiveRuns(participants: { [number]: string })
	if not liveRunsMap then
		return
	end
	for userId, _ in pairs(participants) do
		pcall(function()
			liveRunsMap:RemoveAsync("u_" .. tostring(userId))
		end)
	end
end

function DataManager.GetLiveRunForUser(userId: number)
	if not liveRunsMap then
		return nil
	end
	local ok, data = pcall(function()
		return liveRunsMap:GetAsync("u_" .. tostring(userId))
	end)
	if not ok or type(data) ~= "table" then
		return nil
	end
	-- Stale guard: 120 seconds (Playbook #3)
	if type(data.UpdatedAt) ~= "number" or (os.time() - data.UpdatedAt) > 120 then
		return nil
	end
	return data
end

function DataManager.AuthorizeRejoinCode(player: Player, accessCode: string)
	if not DataManager.AllowedRejoinCodes[player] then
		DataManager.AllowedRejoinCodes[player] = {}
	end
	DataManager.AllowedRejoinCodes[player][accessCode] = true
end

function DataManager.IsRejoinCodeAuthorized(player: Player, accessCode: string): boolean
	local map = DataManager.AllowedRejoinCodes[player]
	return map ~= nil and map[accessCode] == true
end

-- ============================================================
-- TOP 20 DONATION LEADERBOARD (OrderedDataStore)
-- ============================================================
function DataManager.RecordDonation(player: Player, robuxAmount: number)
	local profile = DataManager.GetProfile(player)
	profile.TotalDonated += robuxAmount
	DataManager.SaveProfile(player)
	if donationStore then
		pcall(function()
			donationStore:IncrementAsync(tostring(player.UserId), robuxAmount)
		end)
	end
end

function DataManager.GetTopDonors(limit: number): { { UserId: number, Amount: number } }
	local out = {}
	if not donationStore then
		return out
	end
	local ok, pages = pcall(function()
		return donationStore:GetSortedAsync(false, limit or 20)
	end)
	if not ok or not pages then
		return out
	end
	local entries = pages:GetCurrentPage()
	for _, entry in ipairs(entries) do
		local uid = tonumber(entry.key)
		if uid then
			table.insert(out, { UserId = uid, Amount = tonumber(entry.value) or 0 })
		end
	end
	return out
end

return DataManager
