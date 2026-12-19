--!strict
-- Main Server Orchestrator for Unwrap 1,000,000 Gifts (v1.4 Quality)

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Modules = script.Parent:WaitForChild("Modules")

local GameConfig = require(Shared:WaitForChild("GameConfig"))
local DataManager = require(Modules:WaitForChild("DataManager"))
local GiftPileManager = require(Modules:WaitForChild("GiftPileManager"))
local FactoryManager = require(Modules:WaitForChild("FactoryManager"))
local EventsManager = require(Modules:WaitForChild("EventsManager"))
local LobbyServer = require(Modules:WaitForChild("LobbyServer"))

type PlayerSession = {
	Player: Player,
	InLobby: boolean,
	SaveLoaded: boolean,
	SlotId: string,
	Bay: number,
	Cash: number,
	ToolTier: number,
	OwnedTools: { [string]: boolean },
	Levels: { [string]: number },
	CarriedToys: number,
	CarriedCashValue: number,
	UnwrappedTotal: number,
	LastUnwrapTime: number,
	BoostEndTime: number,
	Passes: { [string]: boolean },
	NotifyOptedIn: boolean,
	PartyLabel: string,
	IntroPlayed: boolean,
	CashValueObj: IntValue?,
	UnwrappedValueObj: IntValue?,
	SyncingLeaderstats: boolean,
}

local sessions: { [Player]: PlayerSession } = {}
local bayOwners: { [number]: Player? } = { [1] = nil, [2] = nil, [3] = nil, [4] = nil }
local runParticipants: { [number]: string } = {}
local activeRunAccessCode = ""
local activeRunHostName = "Santa's Squad"
local runInitialized = false
local processedReceipts: { [string]: boolean } = {}

local function assignSquadBay(player: Player): number
	for b = 1, 4 do
		if bayOwners[b] == player then return b end
	end
	for b = 1, 4 do
		if bayOwners[b] == nil then
			bayOwners[b] = player
			player:SetAttribute("PlayerBay", b)
			return b
		end
	end
	player:SetAttribute("PlayerBay", 1)
	return 1
end

local function releaseSquadBay(player: Player)
	for b = 1, 4 do
		if bayOwners[b] == player then
			bayOwners[b] = nil
		end
	end
end

local function hasAnyGoldenMaster(): boolean
	for _, s in pairs(sessions) do
		if not s.InLobby and s.Passes.GoldenHelper == true then
			return true
		end
	end
	return false
end

-- Forward declarations
local syncPlayerState: (Player) -> ()
local broadcastFactoryState: () -> ()
local saveSessionToSlot: (PlayerSession) -> ()
local updateCarriedToyVisuals: (PlayerSession) -> ()

local function countActiveGamePlayers(): number
	local n = 0
	for _, s in pairs(sessions) do
		if not s.InLobby then n += 1 end
	end
	return n
end

local function broadcastTeamLeaderboard()
	local board = {}
	for plr, s in pairs(sessions) do
		if not s.InLobby then
			table.insert(board, {
				UserId = plr.UserId,
				Name = plr.DisplayName,
				Bay = s.Bay,
				Unwrapped = math.floor(s.UnwrappedTotal),
				ToolTier = s.ToolTier,
			})
		end
	end
	table.sort(board, function(a, b) return a.Unwrapped > b.Unwrapped end)
	for plr, s in pairs(sessions) do
		if not s.InLobby then
			Remotes.GiftPileUpdate:FireClient(plr, {
				GiftsLeft = math.floor(GiftPileManager.GiftsLeft),
				ElapsedSeconds = math.floor(GiftPileManager.ElapsedSeconds),
				Leaderboard = board,
			})
		end
	end
end

broadcastFactoryState = function()
	local stats = GameConfig.GetSharedFactoryStats(FactoryManager.Levels, hasAnyGoldenMaster(), FactoryManager.IsOverdriveActive())
	stats.NeedsUnwrapper = (FactoryManager.Levels.ConveyorBelt or 0) > 0 and not FactoryManager.HasAnyPlacedUnwrapper()
	local overRem = math.max(0, math.floor(FactoryManager.OverdriveEndTime - os.clock()))
	local unplaced = FactoryManager.GetUnplacedCounts()
	for plr, s in pairs(sessions) do
		if not s.InLobby then
			Remotes.FactoryStateSync:FireClient(plr, {
				FactoryLevels = FactoryManager.Levels,
				PlacedModules = FactoryManager.PlacedModules,
				UnplacedCounts = unplaced,
				OverdriveRemaining = overRem,
				OverdriveUses = FactoryManager.OverdriveUses,
				OverdriveCost = GameConfig.GetOverdriveCost(FactoryManager.OverdriveUses, s.Levels.ToyValue or 0),
				Stats = stats,
			})
		end
	end
end

local function applyWalkSpeed(s: PlayerSession)
	local char = s.Player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = s.InLobby and 24 or GameConfig.GetWalkSpeed(s.Levels.WalkSpeed or 0)
	end
end

-- Welds up to 8 cute 3D carried toys neatly on the player's back (using our PBR generated Toy Meshes when available!)
updateCarriedToyVisuals = function(s: PlayerSession)
	local char = s.Player.Character
	if not char then return end
	local old = char:FindFirstChild("CarriedToysStack")
	if old then old:Destroy() end
	if s.InLobby or s.CarriedToys <= 0 then return end

	local torso = (char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) :: BasePart?
	if not torso then return end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local meshes = assets and assets:FindFirstChild("Meshes")
	local visibleCount = math.min(8, math.ceil(s.CarriedToys))
	local stack = Instance.new("Folder")
	stack.Name = "CarriedToysStack"
	stack.Parent = char

	for i = 1, visibleCount do
		local tSpec = GameConfig.TOY_TYPES[((i - 1) % #GameConfig.TOY_TYPES) + 1]
		local row = math.floor((i - 1) / 2)
		local col = (i - 1) % 2
		local offset = CFrame.new((col == 0 and -0.62 or 0.62), -0.2 + row * 1.05, 1.25) * CFrame.Angles(0, math.rad(i * 28), 0)

		local template = meshes and meshes:FindFirstChild(tSpec.MeshKey)
		if template then
			local clone = template:Clone()
			local rootPart: BasePart? = nil
			for _, d in ipairs(clone:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = false
					d.CanCollide = false
					d.Massless = true
					d.CastShadow = false
					if not rootPart then rootPart = d end
				end
			end
			if clone:IsA("BasePart") then
				clone.Anchored = false
				clone.CanCollide = false
				clone.Massless = true
				clone.CastShadow = false
				rootPart = clone
			end
			if clone:IsA("Model") then
				local _, sz = clone:GetBoundingBox()
				if sz.Y > 0.01 then pcall(function() clone:ScaleTo(1.35 / sz.Y) end) end
				clone:PivotTo(torso.CFrame * offset)
			elseif rootPart then
				rootPart.Size = Vector3.new(1.2, 1.2, 1.2)
				rootPart.CFrame = torso.CFrame * offset
			end
			if rootPart then
				for _, d in ipairs(clone:GetDescendants()) do
					if d:IsA("BasePart") and d ~= rootPart then
						local w = Instance.new("WeldConstraint")
						w.Part0 = rootPart
						w.Part1 = d
						w.Parent = d
					end
				end
				local wMain = Instance.new("WeldConstraint")
				wMain.Part0 = torso
				wMain.Part1 = rootPart
				wMain.Parent = rootPart
			end
			clone.Parent = stack
		else
			local p = Instance.new("Part")
			p.Name = "CarriedToy_" .. i
			p.CanCollide = false
			p.Massless = true
			p.CastShadow = false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = tSpec.Color
			p.Size = Vector3.new(1.15, 1.15, 1.15)
			p.Shape = (i % 2 == 0) and Enum.PartType.Ball or Enum.PartType.Block
			p.CFrame = torso.CFrame * offset
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = torso
			weld.Part1 = p
			weld.Parent = p
			p.Parent = stack
		end
	end
end

local function updateLeaderstatsValues(s: PlayerSession)
	local targetCash = math.floor(s.Cash)
	if s.CashValueObj and s.CashValueObj.Value ~= targetCash then
		s.SyncingLeaderstats = true
		s.CashValueObj.Value = targetCash
		s.SyncingLeaderstats = false
	end
	local targetUnw = math.floor(s.UnwrappedTotal)
	if s.UnwrappedValueObj and s.UnwrappedValueObj.Value ~= targetUnw then
		s.UnwrappedValueObj.Value = targetUnw
	end
end

syncPlayerState = function(player: Player)
	local s = sessions[player]
	if not s then return end
	updateLeaderstatsValues(s)
	local carryCap = GameConfig.GetCarryCapacity(s.Levels.CarryCapacity or 0, s.NotifyOptedIn)
	Remotes.StateSync:FireClient(player, {
		InLobby = s.InLobby,
		SlotId = s.SlotId,
		Cash = math.floor(s.Cash),
		ToolTier = s.ToolTier,
		OwnedTools = s.OwnedTools,
		Levels = s.Levels,
		CarriedToys = math.floor(s.CarriedToys),
		CarryCapacity = carryCap,
		UnwrappedTotal = math.floor(s.UnwrappedTotal),
		Bay = s.Bay,
		GiftsLeft = math.floor(GiftPileManager.GiftsLeft),
		ElapsedSeconds = math.floor(GiftPileManager.ElapsedSeconds),
		BoostRemaining = math.max(0, math.floor(s.BoostEndTime - os.clock())),
		MagicActive = EventsManager.IsMagicEventActive(),
		MagicRemaining = math.max(0, math.floor(EventsManager.MagicEventEndTime - os.clock())),
		MysterySpeedRemaining = math.max(0, math.floor(EventsManager.MysterySpeedEndTime - os.clock())),
		Passes = s.Passes,
		NotifyOptedIn = s.NotifyOptedIn,
	})
end

saveSessionToSlot = function(s: PlayerSession)
	if s.InLobby or not s.SaveLoaded then return end
	local profile = DataManager.GetProfile(s.Player)
	local slot = profile.Slots[s.SlotId] or DataManager.CreateEmptySlot(s.SlotId)
	slot.HasData = true
	slot.GiftsLeft = math.floor(GiftPileManager.GiftsLeft)
	slot.ElapsedSeconds = math.floor(GiftPileManager.ElapsedSeconds)
	slot.Cash = math.floor(s.Cash)
	slot.ToolTier = s.ToolTier
	slot.OwnedTools = table.clone(s.OwnedTools)
	slot.Levels = table.clone(s.Levels)
	slot.FactoryLevels = table.clone(FactoryManager.Levels)
	slot.PlacedModules = table.clone(FactoryManager.PlacedModules)
	slot.OverdriveUses = FactoryManager.OverdriveUses
	slot.UnwrappedTotal = math.floor(s.UnwrappedTotal)
	slot.NextMilestoneIndex = GiftPileManager.NextMilestoneIndex
	slot.PartyLabel = s.PartyLabel
	slot.Completed = GiftPileManager.Completed
	slot.UpdatedAt = os.time()
	profile.Slots[s.SlotId] = slot
	DataManager.SaveProfile(s.Player)

	DataManager.SavedRunProgress[s.Player.UserId] = {
		Cash = s.Cash,
		ToolTier = s.ToolTier,
		OwnedTools = table.clone(s.OwnedTools),
		Levels = table.clone(s.Levels),
		UnwrappedTotal = s.UnwrappedTotal,
		SlotId = s.SlotId,
	}
end

local function loadSessionFromSlot(s: PlayerSession, slotId: string, loadMountain: boolean, partyLabel: string?)
	local profile = DataManager.GetProfile(s.Player)
	s.SlotId = slotId
	profile.SelectedSlot = slotId
	s.NotifyOptedIn = profile.NotifyOptedIn
	s.PartyLabel = partyLabel or "Co-op Run"

	local snap = DataManager.SavedRunProgress[s.Player.UserId]
	local slot = profile.Slots[slotId] or DataManager.CreateEmptySlot(slotId)
	local isSavedProgress = false

	if snap then
		s.Cash = snap.Cash
		s.ToolTier = snap.ToolTier
		s.OwnedTools = table.clone(snap.OwnedTools)
		s.Levels = table.clone(snap.Levels)
		s.UnwrappedTotal = snap.UnwrappedTotal
		isSavedProgress = true
	elseif slot.HasData and not slot.Completed then
		s.Cash = slot.Cash
		s.ToolTier = slot.ToolTier
		s.OwnedTools = table.clone(slot.OwnedTools)
		s.Levels = table.clone(slot.Levels)
		s.UnwrappedTotal = slot.UnwrappedTotal
		isSavedProgress = true
	else
		s.Cash = 0
		s.ToolTier = 1
		s.OwnedTools = { ["1"] = true }
		s.Levels = {}
		for _, key in ipairs(GameConfig.UPGRADE_ORDER) do
			s.Levels[key] = 0
		end
		s.UnwrappedTotal = 0
		isSavedProgress = false
	end

	s.CarriedToys = 0
	s.CarriedCashValue = 0

	if loadMountain then
		if slot.HasData and not slot.Completed then
			GiftPileManager.RestoreMountainToGiftsLeft(slot.GiftsLeft, slot.ElapsedSeconds)
			FactoryManager.SetLevels(slot.FactoryLevels, slot.PlacedModules, slot.OverdriveUses)
		else
			GiftPileManager.RestoreMountainToGiftsLeft(GameConfig.TOTAL_GIFTS, 0)
			FactoryManager.ResetFactory()
		end
		runInitialized = true
	end

	s.SaveLoaded = true
	s.Player:SetAttribute("EquippedToolTier", s.ToolTier)
	applyWalkSpeed(s)
	updateCarriedToyVisuals(s)
	syncPlayerState(s.Player)
	broadcastFactoryState()

	if not isSavedProgress and not s.IntroPlayed then
		s.IntroPlayed = true
		task.delay(0.6, function()
			if s.Player.Parent and not s.InLobby then
				Remotes.CinematicTrigger:FireClient(s.Player, "Intro")
			end
		end)
	end
end

local function enterLivingRoom(party: { Player }, partyLabel: string)
	if #party == 0 then return end
	activeRunHostName = party[1].DisplayName
	for idx, plr in ipairs(party) do
		local s = sessions[plr]
		if not s then continue end
		s.InLobby = false
		s.IntroPlayed = false
		s.Bay = assignSquadBay(plr)
		plr:SetAttribute("InLobby", false)
		runParticipants[plr.UserId] = plr.DisplayName

		local profile = DataManager.GetProfile(plr)
		loadSessionFromSlot(s, profile.SelectedSlot, idx == 1, partyLabel)

		local char = plr.Character
		if char then
			local spreadX = (s.Bay - 2.5) * 8
			char:PivotTo(CFrame.lookAt(GameConfig.GAME_SPAWN + Vector3.new(spreadX, 0, 0), GameConfig.TREE_CENTER + Vector3.new(0, 22, 0)))
		end
		LobbyServer.SyncPlayerLobby(plr)
	end
	broadcastTeamLeaderboard()
end

local function returnPlayerToLobby(player: Player)
	local s = sessions[player]
	if not s then return end
	if not s.InLobby then saveSessionToSlot(s) end

	if LobbyServer.SERVER_ROLE == "GAME" then
		pcall(function() TeleportService:TeleportAsync(game.PlaceId, { player }) end)
		return
	end

	s.InLobby = true
	player:SetAttribute("InLobby", true)
	updateCarriedToyVisuals(s)
	applyWalkSpeed(s)
	local char = player.Character
	if char then
		char:PivotTo(CFrame.lookAt(GameConfig.LOBBY_SPAWN, GameConfig.LOBBY_CENTER + Vector3.new(0, 6, 30)))
	end
	syncPlayerState(player)
	LobbyServer.SyncPlayerLobby(player)
end

-- ============================================================
-- GAMEPLAY ACTIONS: UNWRAP, DELIVER, BUY TOOL, BUY PERSONAL, BUY SHARED FACTORY, OVERDRIVE
-- ============================================================
local function deliverCarriedToys(s: PlayerSession, isAuto: boolean)
	if s.CarriedToys <= 0 then return end
	local toyCount = s.CarriedToys
	local payout = s.CarriedCashValue
	local eventMult = EventsManager.IsMagicEventActive() and 2.0 or 1.0
	local boostMult = (os.clock() < s.BoostEndTime) and 2.0 or 1.0
	local finalCash = math.max(1, math.floor(payout * eventMult * boostMult + 0.5))

	s.CarriedToys = 0
	s.CarriedCashValue = 0
	s.Cash += finalCash

	local char = s.Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local originPos = hrp and hrp.Position or GameConfig.TREE_CENTER

	Remotes.DeliverVFX:FireAllClients({
		Player = s.Player,
		FromPos = originPos,
		ToPos = GameConfig.CHEST_POS + Vector3.new(0, 20, 0),
		ToyCount = math.min(8, math.ceil(toyCount)),
		CashEarned = finalCash,
		IsAuto = isAuto,
	})
	updateCarriedToyVisuals(s)
	syncPlayerState(s.Player)
end

Remotes.UnwrapRequest.OnServerEvent:Connect(function(player: Player, targetPos: Vector3?)
	local s = sessions[player]
	if not s or s.InLobby or GiftPileManager.Completed then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then return end

	local tool = GameConfig.GetTool(s.ToolTier)
	local speedMult = GameConfig.GetUnwrapSpeedMult(
		s.Levels.UnwrapSpeed or 0,
		s.Passes.DoubleSpeed == true,
		os.clock() < s.BoostEndTime,
		EventsManager.IsMysterySpeedActive()
	)
	local minInterval = math.max(0.11, (1.0 / (tool.SwingsPerSec * speedMult)) * 0.85)
	local now = os.clock()
	if (now - s.LastUnwrapTime) < minInterval then return end

	-- Check if hitting an active Co-op Mega Boss Gift Crate!
	local cratePos = EventsManager.GetMegaCratePosition()
	if cratePos and (hrp.Position - cratePos).Magnitude <= 36 then
		s.LastUnwrapTime = now
		local hitOk, cPos = EventsManager.DamageMegaCrate(player, tool.Power)
		if hitOk then
			Remotes.UnwrapVFX:FireAllClients({
				Player = player,
				Position = cPos + Vector3.new(0, 6, 0),
				ToolTier = s.ToolTier,
				Amount = math.max(15, math.floor(tool.Power * 28)),
				Rarity = "Rare",
				ToyColor = Color3.fromRGB(255, 212, 72),
				ToyName = "Mega Crate Hit",
			})
			return
		end
	end

	-- Otherwise check distance to main Gift Pile around the Tree
	local flatDist = Vector3.new(hrp.Position.X, 0, hrp.Position.Z).Magnitude
	if flatDist > GameConfig.UNWRAP_MAX_DISTANCE then return end
	s.LastUnwrapTime = now

	local carryCap = GameConfig.GetCarryCapacity(s.Levels.CarryCapacity or 0, s.NotifyOptedIn)
	local autoDeliver = s.Passes.AutoDeliver == true
	if not autoDeliver and s.CarriedToys >= carryCap then
		Remotes.ToastMessage:FireClient(player, "Arms full! Deliver your toys to the Toy Chest!", "Warn")
		return
	end

	local batch = math.max(1, math.floor(tool.Power + 0.5))
	if not autoDeliver then
		batch = math.min(batch, math.max(1, carryCap - math.floor(s.CarriedToys)))
	end

	local actual = GiftPileManager.DeductGifts(batch)
	if actual <= 0 then return end

	s.UnwrappedTotal += actual
	local rarity = GameConfig.RollRarity(s.Levels.ToyLuck or 0, s.Passes.DoubleLuck == true, EventsManager.IsMagicEventActive())
	local rarityCfg = GameConfig.RARITIES[rarity]
	local baseVal = GameConfig.GetToyBaseValue(s.Levels.ToyValue or 0)
	local earnedBase = actual * baseVal * rarityCfg.Mult

	local vfxPos = GiftPileManager.GetSampleGiftPosition()
	if typeof(targetPos) == "Vector3" and (targetPos - GameConfig.TREE_CENTER).Magnitude < 120 then
		vfxPos = targetPos
	end
	local toyType = GameConfig.TOY_TYPES[math.random(1, #GameConfig.TOY_TYPES)]

	if autoDeliver then
		s.CarriedToys += actual
		s.CarriedCashValue += earnedBase
		deliverCarriedToys(s, true)
	else
		s.CarriedToys = math.min(carryCap, s.CarriedToys + actual)
		s.CarriedCashValue += earnedBase
		updateCarriedToyVisuals(s)
		syncPlayerState(player)
	end

	Remotes.UnwrapVFX:FireAllClients({
		Player = player,
		Position = vfxPos,
		ToolTier = s.ToolTier,
		Amount = actual,
		Rarity = rarity,
		ToyColor = toyType.Color,
		ToyName = toyType.Name,
	})
end)

Remotes.DeliverRequest.OnServerEvent:Connect(function(player: Player)
	local s = sessions[player]
	if not s or s.InLobby or s.CarriedToys <= 0 then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then return end
	if (hrp.Position - GameConfig.DELIVERY_PAD_POS).Magnitude <= GameConfig.DELIVER_MAX_DISTANCE + 16 then
		deliverCarriedToys(s, false)
	end
end)

Remotes.BuyToolRequest.OnServerEvent:Connect(function(player: Player, tier: number)
	local s = sessions[player]
	if not s or s.InLobby or type(tier) ~= "number" then return end
	tier = math.floor(tier)
	local tool = GameConfig.TOOLS[tier]
	if not tool then return end

	local tKey = tostring(tier)
	if s.OwnedTools[tKey] then
		s.ToolTier = tier
		player:SetAttribute("EquippedToolTier", tier)
		syncPlayerState(player)
		return
	end
	if tier > 1 and not s.OwnedTools[tostring(tier - 1)] then
		Remotes.ToastMessage:FireClient(player, "Unlock the previous tool first!", "Warn")
		return
	end
	if s.Cash < tool.Cost then return end

	s.Cash -= tool.Cost
	s.OwnedTools[tKey] = true
	s.ToolTier = tier
	player:SetAttribute("EquippedToolTier", tier)
	Remotes.ToastMessage:FireClient(player, "Unlocked " .. tool.Name .. "!", "Success")
	syncPlayerState(player)
end)

Remotes.EquipToolRequest.OnServerEvent:Connect(function(player: Player, tier: number)
	local s = sessions[player]
	if not s or type(tier) ~= "number" then return end
	tier = math.floor(tier)
	if s.OwnedTools[tostring(tier)] then
		s.ToolTier = tier
		player:SetAttribute("EquippedToolTier", tier)
		syncPlayerState(player)
	end
end)

Remotes.BuyUpgradeRequest.OnServerEvent:Connect(function(player: Player, key: string)
	local s = sessions[player]
	if not s or s.InLobby or type(key) ~= "string" then return end
	local cfg = GameConfig.UPGRADES[key]
	if not cfg then return end
	local cur = s.Levels[key] or 0
	if cur >= cfg.MaxLevel then return end
	local cost = GameConfig.GetUpgradeCost(key, cur)
	if s.Cash < cost then return end

	s.Cash -= cost
	s.Levels[key] = cur + 1
	if key == "WalkSpeed" then applyWalkSpeed(s) end
	syncPlayerState(player)
	broadcastFactoryState()
end)

-- SHARED CO-OP TOY-FACTORY UPGRADES!
Remotes.BuyFactoryRequest.OnServerEvent:Connect(function(player: Player, key: string)
	local s = sessions[player]
	if not s or s.InLobby or type(key) ~= "string" then return end
	local cfg = GameConfig.FACTORY_MODULES[key]
	if not cfg then return end

	if cfg.RequiresBelt and (FactoryManager.Levels.ConveyorBelt or 0) <= 0 then
		Remotes.ToastMessage:FireClient(player, "Build the Wooden Conveyor Belt first!", "Warn")
		return
	end

	local cur = FactoryManager.Levels[key] or 0
	if cur >= cfg.MaxLevel then return end
	local cost = GameConfig.GetFactoryCost(key, cur)
	if s.Cash < cost then return end

	s.Cash -= cost
	FactoryManager.Levels[key] = cur + 1

	local isPlaceablePurchase = (key == "ElfWorkbenches")
		or ((key == "RibbonSlicer" or key == "GoldenPolisher" or key == "StarlightArch") and cur == 0)

	if not isPlaceablePurchase then
		FactoryManager.RebuildVisuals()
	end

	local msg = string.format("%s unlocked %s (Lv.%d)!", player.DisplayName, cfg.Name, cur + 1)
	if key == "ConveyorBelt" and cur == 0 then
		msg = "Wooden Conveyor built! Boxes wait until you place an Elf Workbench!"
	elseif isPlaceablePurchase then
		msg = "Bought " .. cfg.Name .. "! Click any Green Socket on the conveyor to place it!"
	end

	for plr, sess in pairs(sessions) do
		if not sess.InLobby then
			Remotes.ToastMessage:FireClient(plr, msg, "Success")
		end
	end
	syncPlayerState(player)
	broadcastFactoryState()
end)

Remotes.PlaceFactoryModuleRequest.OnServerEvent:Connect(function(player: Player, moduleKey: string, socketIdx: number)
	local s = sessions[player]
	if not s or s.InLobby or type(moduleKey) ~= "string" or type(socketIdx) ~= "number" then return end
	local ok, msg = FactoryManager.PlaceModuleAtSocket(moduleKey, math.floor(socketIdx), false)
	Remotes.ToastMessage:FireClient(player, msg, ok and "Success" or "Warn")
	if ok then
		broadcastFactoryState()
	end
end)

Remotes.MoveFactoryModuleRequest.OnServerEvent:Connect(function(player: Player, moduleKey: string, socketIdx: number)
	local s = sessions[player]
	if not s or s.InLobby or type(moduleKey) ~= "string" or type(socketIdx) ~= "number" then return end
	local ok, msg = FactoryManager.PlaceModuleAtSocket(moduleKey, math.floor(socketIdx), true)
	Remotes.ToastMessage:FireClient(player, msg, ok and "Success" or "Warn")
	if ok then
		broadcastFactoryState()
	end
end)

-- LATE-GAME MONEY SINK: Repeatable 30s 3x Factory Overdrive Lever!
Remotes.FactoryOverdriveRequest.OnServerEvent:Connect(function(player: Player)
	local s = sessions[player]
	if not s or s.InLobby then return end
	if (FactoryManager.Levels.ConveyorBelt or 0) <= 0 and (FactoryManager.Levels.ToyTrain or 0) <= 0 then
		Remotes.ToastMessage:FireClient(player, "Build a Conveyor Belt or Toy Train first!", "Warn")
		return
	end
	local cost = GameConfig.GetOverdriveCost(FactoryManager.OverdriveUses, s.Levels.ToyValue or 0)
	if s.Cash < cost then return end

	s.Cash -= cost
	FactoryManager.TriggerOverdrive()
	for plr, sess in pairs(sessions) do
		if not sess.InLobby then
			Remotes.ToastMessage:FireClient(plr, player.DisplayName .. " pulled OVERDRIVE! 3x ALL FACTORY TURBO (30s)!", "Success")
		end
	end
	syncPlayerState(player)
	broadcastFactoryState()
end)

-- ============================================================
-- LOBBY, SETTINGS, PROMO CODES, NOTIFICATIONS & MONETIZATION
-- ============================================================
Remotes.LobbyAction.OnServerEvent:Connect(function(player: Player, action: string, payload: any)
	local s = sessions[player]
	if not s then return end
	local profile = DataManager.GetProfile(player)

	if action == "SelectSlot" and (payload == "1" or payload == "2" or payload == "3") then
		profile.SelectedSlot = payload
		s.SlotId = payload
		LobbyServer.SyncPlayerLobby(player)
	elseif action == "DeleteSlot" and (payload == "1" or payload == "2" or payload == "3") then
		DataManager.DeleteSlot(player, payload)
		Remotes.ToastMessage:FireClient(player, "Save Slot " .. payload .. " cleared!", "Info")
		LobbyServer.SyncPlayerLobby(player)
	elseif action == "StartNow" then
		LobbyServer.StartNow(player)
	elseif action == "LeaveGazebo" then
		LobbyServer.LeaveGazebo(player)
	elseif action == "QuickPlaySolo" and LobbyServer.SERVER_ROLE == "HYBRID" then
		enterLivingRoom({ player }, "1P Solo")
	elseif action == "RejoinRun" and type(payload) == "string" then
		LobbyServer.TeleportToAuthorizedRun(player, payload)
	elseif action == "ReturnToLobby" then
		returnPlayerToLobby(player)
	elseif action == "SaveNow" then
		saveSessionToSlot(s)
		Remotes.ToastMessage:FireClient(player, "Progress saved to Slot " .. s.SlotId .. "!", "Success")
	elseif action == "RedeemCode" and type(payload) == "string" then
		local code = string.upper(string.gsub(payload, "%s+", ""))
		local reward = GameConfig.PROMO_CODES[code]
		if not reward then
			Remotes.ToastMessage:FireClient(player, "Invalid promo code!", "Error")
			return
		end
		if profile.RedeemedCodes[code] then
			Remotes.ToastMessage:FireClient(player, "You already redeemed " .. code .. "!", "Warn")
			return
		end
		profile.RedeemedCodes[code] = true
		s.Cash += reward.Cash
		s.BoostEndTime = math.max(os.clock(), s.BoostEndTime) + reward.BoostSec
		DataManager.SaveProfile(player)
		Remotes.ToastMessage:FireClient(player, "Code redeemed! " .. reward.Label, "Success")
		syncPlayerState(player)
	elseif action == "ConfirmNotifyOptIn" then
		if not profile.NotifyOptedIn then
			profile.NotifyOptedIn = true
			s.NotifyOptedIn = true
			DataManager.SaveProfile(player)
			Remotes.ToastMessage:FireClient(player, "+2 Permanent Carry Capacity unlocked!", "Success")
			syncPlayerState(player)
			LobbyServer.SyncPlayerLobby(player)
		end
	elseif action == "PromptGamePass" and type(payload) == "string" then
		local gp = GameConfig.GAMEPASSES[payload]
		if not gp then return end
		if gp.Id > 0 then
			MarketplaceService:PromptGamePassPurchase(player, gp.Id)
		elseif RunService:IsStudio() then
			s.Passes[payload] = true
			Remotes.ToastMessage:FireClient(player, "[Studio Test] Enabled " .. gp.Name .. "!", "Success")
			syncPlayerState(player)
			broadcastFactoryState()
		end
	elseif action == "PromptProduct" and type(payload) == "string" then
		local prod = GameConfig.DEV_PRODUCTS[payload]
		if prod then
			if prod.Id > 0 then
				MarketplaceService:PromptProductPurchase(player, prod.Id)
			elseif RunService:IsStudio() then
				if payload == "Boost15m" then
					s.BoostEndTime = math.max(os.clock(), s.BoostEndTime) + 900
				elseif payload == "Event5m" then
					EventsManager.TriggerMagicEvent(300, player.DisplayName)
				elseif payload == "Event10m" then
					EventsManager.TriggerMagicEvent(600, player.DisplayName)
				elseif payload == "Express5K" then
					local actual = GiftPileManager.DeductGifts(5000)
					s.UnwrappedTotal += actual
					s.Cash += math.floor(actual * GameConfig.GetToyBaseValue(s.Levels.ToyValue or 0) * 1.5)
				end
				Remotes.ToastMessage:FireClient(player, "[Studio Test] Activated " .. prod.Name .. "!", "Success")
				syncPlayerState(player)
			end
			return
		end
		for _, don in ipairs(GameConfig.DONATION_PRODUCTS) do
			if don.Key == payload then
				if don.Id > 0 then
					MarketplaceService:PromptProductPurchase(player, don.Id)
				elseif RunService:IsStudio() then
					DataManager.RecordDonation(player, don.Robux)
					LobbyServer.RefreshDonationBoard()
					Remotes.ToastMessage:FireClient(player, "[Studio Test] Thank you for donating " .. don.Label .. "!", "Success")
				end
				return
			end
		end
	elseif action == "ReplayIntro" and not s.InLobby then
		Remotes.CinematicTrigger:FireClient(player, "Intro")
	end
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
	if not wasPurchased then return end
	local s = sessions[player]
	if not s then return end
	for key, gp in pairs(GameConfig.GAMEPASSES) do
		if gp.Id == passId and gp.Id > 0 then
			s.Passes[key] = true
			Remotes.ToastMessage:FireClient(player, "Thank you! " .. gp.Name .. " unlocked!", "Success")
			syncPlayerState(player)
			broadcastFactoryState()
		end
	end
end)

MarketplaceService.ProcessReceipt = function(receiptInfo)
	local purchaseKey = tostring(receiptInfo.PlayerId) .. "_" .. tostring(receiptInfo.PurchaseId)
	if processedReceipts[purchaseKey] then return Enum.ProductPurchaseDecision.PurchaseGranted end
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end
	local s = sessions[player]
	if not s then return Enum.ProductPurchaseDecision.NotProcessedYet end

	local pid = receiptInfo.ProductId
	for key, prod in pairs(GameConfig.DEV_PRODUCTS) do
		if prod.Id == pid and pid > 0 then
			if key == "Boost15m" then
				s.BoostEndTime = math.max(os.clock(), s.BoostEndTime) + 900
				Remotes.ToastMessage:FireClient(player, "15m 2x Cash & Unwrap Speed activated!", "Success")
			elseif key == "Event5m" then
				EventsManager.TriggerMagicEvent(300, player.DisplayName)
			elseif key == "Event10m" then
				EventsManager.TriggerMagicEvent(600, player.DisplayName)
			elseif key == "Express5K" then
				local actual = GiftPileManager.DeductGifts(5000)
				s.UnwrappedTotal += actual
				s.Cash += math.floor(actual * GameConfig.GetToyBaseValue(s.Levels.ToyValue or 0) * 1.5)
				Remotes.MilestoneCelebration:FireAllClients(0, player.DisplayName .. " unleashed +5,000 EXPRESS UNWRAP!")
				if not s.InLobby then
					saveSessionToSlot(s)
				end
			end
			processedReceipts[purchaseKey] = true
			syncPlayerState(player)
			broadcastTeamLeaderboard()
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end
	for _, don in ipairs(GameConfig.DONATION_PRODUCTS) do
		if don.Id == pid and pid > 0 then
			DataManager.RecordDonation(player, don.Robux)
			LobbyServer.RefreshDonationBoard()
			Remotes.ToastMessage:FireAllClients(player.DisplayName .. " donated " .. don.Label .. "!", "Success")
			processedReceipts[purchaseKey] = true
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- ============================================================
-- PLAYER LIFECYCLE + WRITABLE SERVER LEADERSTATS FOR TESTING!
-- ============================================================
local function checkPlayerPasses(player: Player, s: PlayerSession)
	for key, gp in pairs(GameConfig.GAMEPASSES) do
		if gp.Id > 0 then
			local ok, owns = pcall(function() return MarketplaceService:UserOwnsGamePassAsync(player.UserId, gp.Id) end)
			if ok and owns then s.Passes[key] = true end
		end
	end
end

Players.PlayerAdded:Connect(function(player: Player)
	local profile = DataManager.LoadProfile(player)
	local startInLobby = (LobbyServer.SERVER_ROLE ~= "GAME")
	player:SetAttribute("InLobby", startInLobby)
	player:SetAttribute("EquippedToolTier", 1)

	-- Visible & Server-Editable leaderstats (Playtest convenience: edit Cash in Server Explorer!)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local cashVal = Instance.new("IntValue")
	cashVal.Name = "Cash"
	cashVal.Value = 0
	cashVal.Parent = ls

	local unwVal = Instance.new("IntValue")
	unwVal.Name = "Unwrapped"
	unwVal.Value = 0
	unwVal.Parent = ls

	local s: PlayerSession = {
		Player = player,
		InLobby = startInLobby,
		SaveLoaded = false,
		SlotId = profile.SelectedSlot,
		Bay = assignSquadBay(player),
		Cash = 0,
		ToolTier = 1,
		OwnedTools = { ["1"] = true },
		Levels = {},
		CarriedToys = 0,
		CarriedCashValue = 0,
		UnwrappedTotal = 0,
		LastUnwrapTime = 0,
		BoostEndTime = 0,
		Passes = {},
		NotifyOptedIn = profile.NotifyOptedIn,
		PartyLabel = "Solo Run",
		IntroPlayed = false,
		CashValueObj = cashVal,
		UnwrappedValueObj = unwVal,
		SyncingLeaderstats = false,
	}
	for _, key in ipairs(GameConfig.UPGRADE_ORDER) do
		s.Levels[key] = 0
	end
	sessions[player] = s

	-- Two-way sync: If creator edits Players.<Name>.leaderstats.Cash in Studio Server Explorer, apply it cleanly without recursion!
	cashVal.Changed:Connect(function(newVal: number)
		if s.SyncingLeaderstats then return end
		local clamped = math.max(0, math.floor(newVal))
		if clamped == math.floor(s.Cash) then return end
		s.Cash = clamped
		Remotes.StateSync:FireClient(player, {
			InLobby = s.InLobby,
			SlotId = s.SlotId,
			Cash = clamped,
			ToolTier = s.ToolTier,
			OwnedTools = s.OwnedTools,
			Levels = s.Levels,
			CarriedToys = math.floor(s.CarriedToys),
			CarryCapacity = GameConfig.GetCarryCapacity(s.Levels.CarryCapacity or 0, s.NotifyOptedIn),
			UnwrappedTotal = math.floor(s.UnwrappedTotal),
			Bay = s.Bay,
			GiftsLeft = math.floor(GiftPileManager.GiftsLeft),
			ElapsedSeconds = math.floor(GiftPileManager.ElapsedSeconds),
			BoostRemaining = math.max(0, math.floor(s.BoostEndTime - os.clock())),
			MagicActive = EventsManager.IsMagicEventActive(),
			MagicRemaining = math.max(0, math.floor(EventsManager.MagicEventEndTime - os.clock())),
			MysterySpeedRemaining = math.max(0, math.floor(EventsManager.MysterySpeedEndTime - os.clock())),
			Passes = s.Passes,
			NotifyOptedIn = s.NotifyOptedIn,
		})
	end)

	task.spawn(function()
		checkPlayerPasses(player, s)
		if sessions[player] == s then
			syncPlayerState(player)
			broadcastFactoryState()
		end
	end)

	player.CharacterAdded:Connect(function(char)
		task.defer(function()
			local t0 = os.clock()
			while not s.InLobby and not s.SaveLoaded and (os.clock() - t0) < 5 do
				task.wait(0.1)
			end
			applyWalkSpeed(s)
			if s.InLobby then
				char:PivotTo(CFrame.lookAt(GameConfig.LOBBY_SPAWN, GameConfig.LOBBY_CENTER + Vector3.new(0, 6, 30)))
			else
				local spreadX = (s.Bay - 2.5) * 8
				char:PivotTo(CFrame.lookAt(GameConfig.GAME_SPAWN + Vector3.new(spreadX, 0, 0), GameConfig.TREE_CENTER + Vector3.new(0, 22, 0)))
				updateCarriedToyVisuals(s)
			end
		end)
	end)

	if not startInLobby then
		local joinData = player:GetJoinData()
		local tpData = (joinData and type(joinData.TeleportData) == "table") and joinData.TeleportData or {}
		if type(tpData.AccessCode) == "string" and tpData.AccessCode ~= "" then activeRunAccessCode = tpData.AccessCode end
		if type(tpData.HostName) == "string" and tpData.HostName ~= "" then activeRunHostName = tpData.HostName end
		local chosenSlot = profile.SelectedSlot
		if type(tpData.SlotByUserId) == "table" and tpData.SlotByUserId[tostring(player.UserId)] then
			chosenSlot = tpData.SlotByUserId[tostring(player.UserId)]
		end
		local isHost = (tpData.HostUserId == player.UserId) or (not runInitialized)
		runParticipants[player.UserId] = player.DisplayName
		loadSessionFromSlot(s, chosenSlot, isHost and not runInitialized, tpData.PartyLabel)
	else
		syncPlayerState(player)
		LobbyServer.SyncPlayerLobby(player)
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	local s = sessions[player]
	if s then
		saveSessionToSlot(s)
		sessions[player] = nil
	end
	LobbyServer.LeaveGazebo(player)
	releaseSquadBay(player)
	DataManager.CleanupPlayer(player)
	broadcastTeamLeaderboard()
end)

game:BindToClose(function()
	for _, s in pairs(sessions) do saveSessionToSlot(s) end
	if activeRunAccessCode ~= "" then DataManager.ClearLiveRuns(runParticipants) end
end)

-- ============================================================
-- INITIALIZE SUBSYSTEMS & DEBUG ATTRIBUTE WATCHER
-- ============================================================
GiftPileManager.Init({
	OnMilestone = function(target: number, label: string)
		EventsManager.FireMilestoneCelebration(target, label)
	end,
	OnVictory = function()
		for _, s in pairs(sessions) do
			if not s.InLobby then
				saveSessionToSlot(s)
				Remotes.CinematicTrigger:FireClient(s.Player, "Ending")
			end
		end
		if activeRunAccessCode ~= "" then DataManager.ClearLiveRuns(runParticipants) end
	end,
	OnPileChanged = function() end,
})

FactoryManager.Init({
	-- Honest Conveyor Delivery: ONLY when an OPENED 3D toy physically lands in the Toy Chest!
	OnToyDelivered = function(batchGifts: number, valueMult: number)
		local activeCount = countActiveGamePlayers()
		if activeCount <= 0 or GiftPileManager.Completed then return end
		local actual = GiftPileManager.DeductGifts(batchGifts)
		if actual <= 0 then return end
		local magicMult = EventsManager.IsMagicEventActive() and 2.0 or 1.0
		for plr, s in pairs(sessions) do
			if not s.InLobby then
				s.UnwrappedTotal += math.max(1, math.floor(actual / activeCount))
				local baseVal = GameConfig.GetToyBaseValue(s.Levels.ToyValue or 0)
				local boostMult = (os.clock() < s.BoostEndTime) and 2.0 or 1.0
				local cashGain = math.max(1, math.floor(actual * baseVal * 0.85 * valueMult * magicMult * boostMult + 0.5))
				s.Cash += cashGain
				syncPlayerState(plr)
			end
		end
	end,
})

-- Hook 3D Lobby DonationBoard ProximityPrompt so Donations open when walking up to the board!
local lobbyModel = Workspace:FindFirstChild("LobbyIsland")
if lobbyModel then
	local dBoard = lobbyModel:FindFirstChild("DonationBoard")
	local pp = dBoard and dBoard:FindFirstChild("DonateProximityPrompt")
	if pp and pp:IsA("ProximityPrompt") then
		pp.Triggered:Connect(function(plr: Player)
			Remotes.OpenDonatePrompt:FireClient(plr)
		end)
	end
end

-- Studio Server Debug shortcut: edit LivingRoom Attribute "DebugGiftsLeft" to jump to any progress!
local lrModel = Workspace:FindFirstChild("LivingRoom")
if lrModel then
	lrModel:SetAttribute("DebugGiftsLeft", GameConfig.TOTAL_GIFTS)
	lrModel:GetAttributeChangedSignal("DebugGiftsLeft"):Connect(function()
		local v = lrModel:GetAttribute("DebugGiftsLeft")
		if type(v) == "number" and v ~= math.floor(GiftPileManager.GiftsLeft) then
			GiftPileManager.RestoreMountainToGiftsLeft(v, GiftPileManager.ElapsedSeconds)
			broadcastTeamLeaderboard()
		end
	end)
end

EventsManager.Init(Remotes, {
	HasActiveGamePlayers = function()
		return countActiveGamePlayers() > 0 and not GiftPileManager.Completed
	end,
	OnMysteryClaimed = function(claimer: Player)
		for plr, s in pairs(sessions) do
			if not s.InLobby then
				local baseVal = GameConfig.GetToyBaseValue(s.Levels.ToyValue or 0)
				local jackpot = math.max(150, math.floor(baseVal * 115))
				s.Cash += jackpot
				Remotes.ToastMessage:FireClient(plr, string.format("%s opened the Mystery Present! +$%s & 25s Mega Speed!", claimer.DisplayName, GameConfig.FormatShort(jackpot)), "Success")
				syncPlayerState(plr)
			end
		end
	end,
	OnMegaCrateHit = function(hitter: Player, dmg: number, cracked: boolean)
		local actual = GiftPileManager.DeductGifts(dmg)
		local hs = sessions[hitter]
		if hs then
			hs.UnwrappedTotal += actual
			hs.Cash += math.max(10, math.floor(actual * GameConfig.GetToyBaseValue(hs.Levels.ToyValue or 0) * 1.4))
			syncPlayerState(hitter)
		end
		if cracked then
			EventsManager.FireMilestoneCelebration(0, "MEGA GIFT CRATE CRACKED! HUGE TEAM BONUS!")
			for plr, s in pairs(sessions) do
				if not s.InLobby then
					local bonus = math.max(600, math.floor(GameConfig.GetToyBaseValue(s.Levels.ToyValue or 0) * 320))
					s.Cash += bonus
					Remotes.ToastMessage:FireClient(plr, "MEGA CRATE CRACKED! +$" .. GameConfig.FormatShort(bonus) .. " Team Bonus!", "Success")
					syncPlayerState(plr)
				end
			end
		end
	end,
})

LobbyServer.Init(Remotes, enterLivingRoom)

-- Main 1.0s Production, Proximity, Safety Net & Auto-Save Loop
task.spawn(function()
	local autoSaveTimer = 0
	local memoryStoreTimer = 0
	local wasOverdrive = false
	while true do
		task.wait(1.0)
		local activeCount = countActiveGamePlayers()
		if activeCount > 0 and not GiftPileManager.Completed then
			GiftPileManager.ElapsedSeconds += 1
		end

		local inOverdrive = FactoryManager.IsOverdriveActive()
		if wasOverdrive ~= inOverdrive then
			wasOverdrive = inOverdrive
			broadcastFactoryState()
		end

		-- Christmas Express Toy Train production (Conveyor Belt credits honestly on physical Toy Chest landing!)
		if activeCount > 0 and not GiftPileManager.Completed then
			local fStats = GameConfig.GetSharedFactoryStats(FactoryManager.Levels, hasAnyGoldenMaster(), inOverdrive)
			local trainOutput = fStats.TrainGPS * (inOverdrive and 3.0 or 1.0)
			if trainOutput > 0 then
				local batch = math.floor(trainOutput + (math.random() < (trainOutput % 1) and 1 or 0))
				if batch > 0 then
					local actual = GiftPileManager.DeductGifts(batch)
					if actual > 0 then
						local magicMult = EventsManager.IsMagicEventActive() and 2.0 or 1.0
						for plr, s in pairs(sessions) do
							if not s.InLobby then
								s.UnwrappedTotal += math.max(1, math.floor(actual / activeCount))
								local baseVal = GameConfig.GetToyBaseValue(s.Levels.ToyValue or 0)
								local boostMult = (os.clock() < s.BoostEndTime) and 2.0 or 1.0
								local cashGain = math.max(1, math.floor(actual * baseVal * 0.80 * fStats.ValueMult * magicMult * boostMult + 0.5))
								s.Cash += cashGain
								syncPlayerState(plr)
							end
						end
					end
				end
			end
		end

		for plr, s in pairs(sessions) do
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				if s.InLobby and hrp.Position.Y < 470 then
					char:PivotTo(CFrame.new(GameConfig.LOBBY_SPAWN))
				elseif not s.InLobby and hrp.Position.Y < GameConfig.SAFETY_NET_Y then
					char:PivotTo(CFrame.new(GameConfig.GAME_SPAWN))
				end
				if not s.InLobby and s.CarriedToys > 0 and (hrp.Position - GameConfig.DELIVERY_PAD_POS).Magnitude <= 30 then
					deliverCarriedToys(s, false)
				end
			end
		end

		if activeCount > 0 then
			broadcastTeamLeaderboard()
			if inOverdrive then broadcastFactoryState() end
		end

		autoSaveTimer += 1
		if autoSaveTimer >= 45 then
			autoSaveTimer = 0
			for _, s in pairs(sessions) do saveSessionToSlot(s) end
		end

		memoryStoreTimer += 1
		if memoryStoreTimer >= 25 then
			memoryStoreTimer = 0
			if activeRunAccessCode ~= "" and activeCount > 0 and not GiftPileManager.Completed then
				DataManager.PublishLiveRun(runParticipants, activeRunAccessCode, activeRunHostName, GiftPileManager.GiftsLeft, activeCount)
			end
		end
	end
end)

print("[Unwrap 1,000,000 Gifts] v2.0 Cozy Toy-Factory GameServer initialized! Role =", LobbyServer.SERVER_ROLE)
