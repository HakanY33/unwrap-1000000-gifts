--!strict
-- FactoryManager v3.0: Player-Placed Conveyor Modules + Realistic Queueing, Stop-to-Unwrap Animation & Zero Train Overlap!
-- 1) ToyTrain circles cleanly at radius = 113, completely inside Conveyor (r >= 141) -> ZERO overlap!
-- 2) Players place Elf Workbenches, Ribbon Slicer, Golden Polisher & Starlight Arch onto Sockets 1..10 via Ghost Placement!
-- 3) Closed boxes NEVER enter the Toy Chest! They stop & queue up until an Elf or Ribbon Slicer stops them, plays an unwrap wiggle+confetti animation, and pops out a PBR 3D Toy!

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local FactoryManager = {}

FactoryManager.Levels = {
	ConveyorBelt = 0,
	GiftFeeder = 0,
	ElfWorkbenches = 0,
	RibbonSlicer = 0,
	GoldenPolisher = 0,
	StarlightArch = 0,
	ToyTrain = 0,
} :: { [string]: number }

-- Socket index ("1".."10") -> Module Key ("ElfWorkbenches" | "RibbonSlicer" | "GoldenPolisher" | "StarlightArch")
FactoryManager.PlacedModules = {} :: { [string]: string }
FactoryManager.OverdriveEndTime = 0
FactoryManager.OverdriveUses = 0

local factoryRoot: Model = nil :: any
local trackFolder: Folder = nil :: any
local itemsFolder: Folder = nil :: any
local trainFolder: Folder = nil :: any

local spinningGears: { BasePart } = {}
local brushParts: { BasePart } = {}
local scissorBlades: { { Part: BasePart, BaseCF: CFrame, Sign: number } } = {}
local elfPivots: { { SocketIdx: number, Model: Instance, BaseCF: CFrame, Phase: number } } = {}
local trainCarriages: { { Model: Instance, OffsetRad: number } } = {}

type BeltItem = {
	Model: Instance,
	Progress: number, -- 0..1 along polyline, 1..1.28 arc into ToyChest
	State: string, -- "Moving" | "Slicing" | "Unwrapping" | "Polishing" | "Arcing" | "Done"
	WorkTimer: number,
	BusySocket: number?,
	RibbonSliced: boolean,
	IsOpened: boolean,
	Rarity: string, -- "Normal" | "Rare" | "Legendary"
	ValueMult: number,
	ToyKey: string,
	PolishedGold: boolean,
	PolishedStar: boolean,
	NextShredAt: number,
	StuckTime: number,
}

local beltItems: { BeltItem } = {}
local socketBusyBy: { [number]: BeltItem? } = {}
local trainAngle = 0
local nextSpawnAt = 0

local onToyDeliveredCallback: ((number, number) -> ())? = nil -- (batchGifts, valueMult)

local function makePart(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function makeSignPlaque(parent: Instance, cf: CFrame, size: Vector3, text: string, bgCol: Color3, txtCol: Color3)
	local board = makePart({
		Name = "ArchPlaque",
		Size = size,
		CFrame = cf,
		Color = bgCol,
		Material = Enum.Material.Wood,
		CanCollide = false,
	}, parent)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
		if (size.X >= size.Z and (face == Enum.NormalId.Front or face == Enum.NormalId.Back))
			or (size.Z > size.X and (face == Enum.NormalId.Left or face == Enum.NormalId.Right))
		then
			local sg = Instance.new("SurfaceGui", board)
			sg.Face = face
			sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			sg.PixelsPerStud = 32
			local lbl = Instance.new("TextLabel", sg)
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundTransparency = 1
			lbl.Text = text
			lbl.TextColor3 = txtCol
			lbl.Font = Enum.Font.FredokaOne
			lbl.TextScaled = true
			local st = Instance.new("UIStroke", lbl)
			st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
			st.Thickness = 1.6
			st.Color = Color3.fromRGB(48, 22, 10)
		end
	end
end

local function clonePbrAsset(meshName: string, targetHeight: number): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local meshes = assets and assets:FindFirstChild("Meshes")
	local template = meshes and meshes:FindFirstChild(meshName)
	if not template then return nil end

	local clone = template:Clone()
	local m: Model
	if clone:IsA("Model") then
		m = clone
	else
		m = Instance.new("Model")
		m.Name = meshName
		clone.Parent = m
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CastShadow = false
		end
	end
	local _, sz = m:GetBoundingBox()
	if sz.Y > 0.01 then
		pcall(function() m:ScaleTo(targetHeight / sz.Y) end)
	end
	return m
end

local function spawnPaperShredBurst(pos: Vector3, col1: Color3, col2: Color3)
	for i = 1, 4 do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CastShadow = false
		p.Size = Vector3.new(0.8, 0.12, 0.6)
		p.Color = (i % 2 == 0) and col1 or col2
		p.Material = Enum.Material.SmoothPlastic
		p.CFrame = CFrame.new(pos) * CFrame.Angles(math.random(), math.random(), math.random())
		p.Parent = itemsFolder
		local dest = pos + Vector3.new(math.random(-5, 5), math.random(3, 7), math.random(-5, 5))
		TweenService:Create(p, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(dest) * CFrame.Angles(3, 4, 2),
			Transparency = 1,
		}):Play()
		Debris:AddItem(p, 0.42)
	end
end

-- Helper: how many copies of each placeable module are currently placed vs owned?
function FactoryManager.GetPlacedCount(moduleKey: string): number
	local n = 0
	for _, mk in pairs(FactoryManager.PlacedModules) do
		if mk == moduleKey then n += 1 end
	end
	return n
end

function FactoryManager.GetMaxPlaceable(moduleKey: string): number
	local lv = FactoryManager.Levels[moduleKey] or 0
	if lv <= 0 then return 0 end
	if moduleKey == "ElfWorkbenches" then
		return lv -- Each ElfWorkbench level gives 1 placeable Elf station (up to 6!)
	elseif moduleKey == "RibbonSlicer" or moduleKey == "GoldenPolisher" or moduleKey == "StarlightArch" then
		return 1 -- 1 placeable arch (higher levels upgrade its speed/power in place!)
	end
	return 0
end

function FactoryManager.GetUnplacedCounts(): { [string]: number }
	local out = {}
	for _, key in ipairs({ "ElfWorkbenches", "RibbonSlicer", "GoldenPolisher", "StarlightArch" }) do
		local diff = FactoryManager.GetMaxPlaceable(key) - FactoryManager.GetPlacedCount(key)
		out[key] = math.max(0, diff)
	end
	return out
end

function FactoryManager.HasAnyPlacedUnwrapper(): boolean
	for _, mk in pairs(FactoryManager.PlacedModules) do
		if mk == "ElfWorkbenches" then
			return true
		end
	end
	return false
end

-- Place (or move) a module onto Socket 1..10
function FactoryManager.PlaceModuleAtSocket(moduleKey: string, socketIdx: number, isMove: boolean?): (boolean, string)
	if (FactoryManager.Levels.ConveyorBelt or 0) <= 0 then
		return false, "Build the Wooden Conveyor Belt first!"
	end
	if socketIdx < 1 or socketIdx > #GameConfig.CONVEYOR_SOCKETS then
		return false, "Invalid conveyor socket."
	end
	local sockCfg = GameConfig.CONVEYOR_SOCKETS[socketIdx]
	if sockCfg.Allowed and sockCfg.Allowed ~= moduleKey then
		local modCfg = GameConfig.FACTORY_MODULES[moduleKey]
		local expectedZone = "its matching zone"
		for _, s in ipairs(GameConfig.CONVEYOR_SOCKETS) do
			if s.Allowed == moduleKey and s.ZoneLabel then
				expectedZone = s.ZoneLabel
				break
			end
		end
		return false, string.format("%s belongs in %s!", modCfg and modCfg.Name or moduleKey, expectedZone)
	end
	local sKey = tostring(socketIdx)
	if FactoryManager.PlacedModules[sKey] ~= nil then
		return false, "That socket is already occupied!"
	end

	if isMove then
		-- Remove an existing copy of this module first (for arches or moving an elf)
		local removed = false
		for oldSk, mk in pairs(FactoryManager.PlacedModules) do
			if mk == moduleKey then
				FactoryManager.PlacedModules[oldSk] = nil
				removed = true
				break
			end
		end
		if not removed then
			return false, "No placed module to move."
		end
	else
		local unplaced = FactoryManager.GetMaxPlaceable(moduleKey) - FactoryManager.GetPlacedCount(moduleKey)
		if unplaced <= 0 then
			return false, "No unplaced " .. moduleKey .. " available."
		end
	end

	FactoryManager.PlacedModules[sKey] = moduleKey
	FactoryManager.RebuildVisuals()

	-- CRITICAL BUGFIX: Release any busy locks & rescue closed boxes already queued past the newly placed unwrapper!
	if moduleKey == "ElfWorkbenches" or moduleKey == "RibbonSlicer" then
		for _, item in ipairs(beltItems) do
			if item.State == "Unwrapping" or item.State == "Polishing" then
				item.State = "Moving"
				item.BusySocket = nil
			end
		end
	end
	return true, "Placed on Socket " .. sKey .. "!"
end

-- ============================================================
-- BUILD 3D COZY WOODEN CONVEYOR + PLAYER-PLACED MODULES + NON-OVERLAPPING TRAIN!
-- ============================================================
function FactoryManager.RebuildVisuals()
	if not trackFolder or not trainFolder then return end
	trackFolder:ClearAllChildren()
	trainFolder:ClearAllChildren()
	table.clear(spinningGears)
	table.clear(brushParts)
	table.clear(scissorBlades)
	table.clear(elfPivots)
	table.clear(trainCarriages)
	table.clear(socketBusyBy)

	local beltLv = FactoryManager.Levels.ConveyorBelt or 0
	local trainLv = FactoryManager.Levels.ToyTrain or 0
	local pathPoints = GameConfig.CONVEYOR_WAYPOINTS

	if beltLv <= 0 then
		-- Subtle warm brass floor blueprint dots inviting first build!
		for i = 0, 14 do
			local p = GameConfig.SampleConveyorPath(i / 14)
			makePart({
				Name = "BlueprintMarker",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.25, 3.4, 3.4),
				CFrame = CFrame.new(p.X, 0.72, p.Z) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(224, 182, 86),
				Material = Enum.Material.SmoothPlastic,
				Transparency = 0.45,
				CanCollide = false,
			}, trackFolder)
		end
	else
		local railColors = {
			Color3.fromRGB(132, 82, 42),
			Color3.fromRGB(218, 174, 68),
			Color3.fromRGB(214, 48, 54),
			Color3.fromRGB(246, 206, 92),
		}
		local railMats = { Enum.Material.Wood, Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Metal }
		local railCol = railColors[beltLv] or railColors[1]
		local railMat = railMats[beltLv] or Enum.Material.Wood

		-- 1. Wooden & Brass Conveyor Track Segments
		for i = 2, #pathPoints do
			local a, b = pathPoints[i - 1], pathPoints[i]
			local segLen = (b - a).Magnitude
			local mid = (a + b) * 0.5
			local cf = CFrame.lookAt(mid, b)

			makePart({ Size = Vector3.new(10.4, 1.4, segLen + 3), CFrame = cf * CFrame.new(0, -0.7, 0), Color = Color3.fromRGB(118, 70, 36), Material = Enum.Material.Wood }, trackFolder)
			makePart({ Size = Vector3.new(8.2, 0.35, segLen + 2), CFrame = cf * CFrame.new(0, 0.12, 0), Color = Color3.fromRGB(242, 232, 212), Material = Enum.Material.Fabric }, trackFolder)

			local steps = math.max(2, math.floor(segLen / 11))
			for s = 0, steps do
				local zOff = -segLen * 0.5 + segLen * (s / steps)
				makePart({
					Size = Vector3.new(7.8, 0.4, 1.5),
					CFrame = cf * CFrame.new(0, 0.14, zOff),
					Color = (beltLv == 4) and Color3.fromRGB(248, 204, 76) or Color3.fromRGB(184, 42, 48),
					Material = Enum.Material.Fabric,
					CanCollide = false,
				}, trackFolder)
				if s % 2 == 0 then
					for _, side in ipairs({ -5.4, 5.4 }) do
						makePart({ Size = Vector3.new(1.4, 3.0, 1.4), CFrame = cf * CFrame.new(side * 0.88, -2.0, zOff), Color = Color3.fromRGB(98, 56, 30), Material = Enum.Material.Wood }, trackFolder)
						local gear = makePart({
							Shape = Enum.PartType.Cylinder,
							Size = Vector3.new(0.6, 2.2, 2.2),
							CFrame = cf * CFrame.new(side, -0.5, zOff),
							Color = Color3.fromRGB(228, 182, 68),
							Material = Enum.Material.Metal,
							CanCollide = false,
						}, trackFolder)
						table.insert(spinningGears, gear)
						makePart({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.7, 0.7), CFrame = cf * CFrame.new(side * 1.02, 0.55, zOff), Color = Color3.fromRGB(255, 224, 132), Material = Enum.Material.Neon, CanCollide = false }, trackFolder)
					end
				end
			end
			for _, side in ipairs({ -4.8, 4.8 }) do
				makePart({ Size = Vector3.new(1.1, 1.5, segLen + 3.5), CFrame = cf * CFrame.new(side, 0.25, 0), Color = railCol, Material = railMat }, trackFolder)
			end
		end

		for idx = 2, #pathPoints - 1 do
			local wp = pathPoints[idx]
			makePart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.0, 11.4, 11.4), CFrame = CFrame.new(wp.X, wp.Y - 0.5, wp.Z) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(122, 74, 38), Material = Enum.Material.Wood }, trackFolder)
			makePart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 9.2, 9.2), CFrame = CFrame.new(wp.X, wp.Y + 0.16, wp.Z) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(242, 232, 212), Material = Enum.Material.Fabric, CanCollide = false }, trackFolder)
		end

		-- GIFT INPUT Hopper at Waypoint 1
		local p1 = pathPoints[1]
		local hopper = Instance.new("Model")
		hopper.Name = "GiftInputHopper"
		hopper.Parent = trackFolder
		makePart({ Size = Vector3.new(14, 14, 12), Position = Vector3.new(p1.X, 7.2, p1.Z - 7), Color = Color3.fromRGB(134, 82, 42), Material = Enum.Material.Wood }, hopper)
		makePart({ Size = Vector3.new(16, 2.5, 14), Position = Vector3.new(p1.X, 14.5, p1.Z - 7), Color = Color3.fromRGB(154, 98, 52), Material = Enum.Material.Wood }, hopper)
		makePart({ Size = Vector3.new(9, 7, 1.5), Position = Vector3.new(p1.X, 4.8, p1.Z - 0.8), Color = Color3.fromRGB(46, 24, 16), Material = Enum.Material.SmoothPlastic, CanCollide = false }, hopper)
		local crank = makePart({ Size = Vector3.new(1.5, 4.5, 1.2), Position = Vector3.new(p1.X - 8.2, 8.5, p1.Z - 7), Color = Color3.fromRGB(232, 186, 68), Material = Enum.Material.Metal, CanCollide = false }, hopper)
		table.insert(spinningGears, crank)
		makeSignPlaque(hopper, CFrame.new(p1.X, 11.2, p1.Z - 0.6), Vector3.new(9.5, 2.6, 0.8), "GIFT INPUT", Color3.fromRGB(168, 112, 58), Color3.fromRGB(255, 242, 198))

		-- Brass Express Ramp into Giant Toy Chest
		local pEnd = pathPoints[#pathPoints]
		local chestMouth = GameConfig.CHEST_POS + Vector3.new(-16, 12, 0)
		local rampCF = CFrame.lookAt((pEnd + chestMouth) * 0.5, chestMouth)
		local rampLen = (chestMouth - pEnd).Magnitude
		makePart({ Size = Vector3.new(8.5, 0.8, rampLen), CFrame = rampCF, Color = Color3.fromRGB(146, 92, 48), Material = Enum.Material.Wood }, trackFolder)
		for _, side in ipairs({ -4.4, 4.4 }) do
			makePart({ Size = Vector3.new(0.8, 2.4, rampLen), CFrame = rampCF * CFrame.new(side, 1.4, 0), Color = Color3.fromRGB(232, 186, 68), Material = Enum.Material.Metal }, trackFolder)
		end

		-- 2. RENDER ALL 10 SOCKETS & PLAYER-PLACED MODULES AT THEIR EXACT CHOSEN POSITIONS!
		for _, sock in ipairs(GameConfig.CONVEYOR_SOCKETS) do
			local sPos, sDir = GameConfig.SampleConveyorPath(sock.U)
			local sCF = CFrame.lookAt(sPos, sPos + sDir)
			local modKey = FactoryManager.PlacedModules[tostring(sock.Index)]

			if not modKey then
				-- Subtle brass snap-socket marker on empty sockets!
				makePart({
					Name = "EmptySocket_" .. sock.Index,
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(0.3, 4.4, 4.4),
					CFrame = CFrame.new(sPos.X, sPos.Y + 0.22, sPos.Z) * CFrame.Angles(0, 0, math.rad(90)),
					Color = Color3.fromRGB(232, 186, 72),
					Material = Enum.Material.Metal,
					Transparency = 0.65,
					CanCollide = false,
				}, trackFolder)
			elseif modKey == "ElfWorkbenches" then
				local stModel = Instance.new("Model")
				stModel.Name = "PlacedElf_" .. sock.Index
				stModel.Parent = trackFolder
				-- Place Elf wooden stool neatly beside the right side of the belt facing inward!
				local stoolCF = sCF * CFrame.new(8.8, -1.8, 0) * CFrame.Angles(0, math.rad(90), 0)
				makePart({ Size = Vector3.new(5.4, 2.2, 4.2), CFrame = stoolCF, Color = Color3.fromRGB(128, 78, 40), Material = Enum.Material.Wood }, stModel)
				makeSignPlaque(stModel, stoolCF * CFrame.new(0, 2.5, -2.3), Vector3.new(5.8, 1.5, 0.5), "ELF BENCH", Color3.fromRGB(168, 114, 58), Color3.fromRGB(255, 244, 205))
				local elf = clonePbrAsset("ChristmasElf", 4.8)
				if elf then
					elf.Parent = stModel
					local ecf = stoolCF * CFrame.new(0, 3.2, 0)
					elf:PivotTo(ecf)
					table.insert(elfPivots, { SocketIdx = sock.Index, Model = elf, BaseCF = ecf, Phase = sock.Index * 0.9 })
				end
			elseif modKey == "RibbonSlicer" then
				local arch = Instance.new("Model")
				arch.Name = "PlacedSlicer_" .. sock.Index
				arch.Parent = trackFolder
				for _, xSide in ipairs({ -6.8, 6.8 }) do
					for seg = 0, 5 do
						makePart({
							Shape = Enum.PartType.Cylinder,
							Size = Vector3.new(2.4, 2.4, 2.4),
							CFrame = sCF * CFrame.new(xSide, -1.0 + seg * 2.4, 0) * CFrame.Angles(0, 0, math.rad(90)),
							Color = (seg % 2 == 0) and Color3.fromRGB(218, 42, 48) or Color3.fromRGB(248, 244, 238),
							Material = Enum.Material.SmoothPlastic,
						}, arch)
					end
				end
				makePart({ Size = Vector3.new(16.5, 2.6, 4.2), CFrame = sCF * CFrame.new(0, 12.6, 0), Color = Color3.fromRGB(134, 82, 42), Material = Enum.Material.Wood }, arch)
				local topGear = makePart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 5.2, 5.2), CFrame = sCF * CFrame.new(0, 15.2, 0) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(234, 188, 68), Material = Enum.Material.Metal, CanCollide = false }, arch)
				table.insert(spinningGears, topGear)
				for _, sign in ipairs({ -1, 1 }) do
					local bcf = sCF * CFrame.new(0, 6.5, 0)
					local blade = makePart({
						Size = Vector3.new(1.4, 8.2, 0.8),
						CFrame = bcf * CFrame.Angles(0, 0, math.rad(22 * sign)),
						Color = Color3.fromRGB(212, 218, 226),
						Material = Enum.Material.Metal,
						CanCollide = false,
					}, arch)
					table.insert(scissorBlades, { Part = blade, BaseCF = bcf, Sign = sign })
				end
				makeSignPlaque(arch, sCF * CFrame.new(0, 12.8, 0), Vector3.new(11.2, 3.0, 4.8), "RIBBON SLICER", Color3.fromRGB(178, 122, 62), Color3.fromRGB(255, 242, 198))
			elseif modKey == "GoldenPolisher" then
				local arch = Instance.new("Model")
				arch.Name = "PlacedPolisher_" .. sock.Index
				arch.Parent = trackFolder
				for _, xSide in ipairs({ -6.8, 6.8 }) do
					makePart({ Size = Vector3.new(3.2, 15, 3.2), CFrame = sCF * CFrame.new(xSide, 4.8, 0), Color = Color3.fromRGB(224, 178, 68), Material = Enum.Material.Metal }, arch)
					-- Soft warm brass lantern (ZERO harsh yellow floor glare!)
					local lant = makePart({ Size = Vector3.new(1.8, 2.4, 1.8), CFrame = sCF * CFrame.new(xSide * 1.42, 8.2, 0), Color = Color3.fromRGB(255, 224, 146), Material = Enum.Material.SmoothPlastic, CanCollide = false }, arch)
					local pl = Instance.new("PointLight", lant)
					pl.Color = Color3.fromRGB(255, 222, 152); pl.Brightness = 0.55; pl.Range = 22
				end
				makePart({ Size = Vector3.new(17, 3.2, 4.4), CFrame = sCF * CFrame.new(0, 12.8, 0), Color = Color3.fromRGB(238, 192, 72), Material = Enum.Material.Metal }, arch)
				for _, xOff in ipairs({ -3.0, 3.0 }) do
					local brush = makePart({
						Shape = Enum.PartType.Cylinder,
						Size = Vector3.new(6.8, 3.6, 3.6),
						CFrame = sCF * CFrame.new(xOff, 6.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
						Color = Color3.fromRGB(246, 206, 86),
						Material = Enum.Material.Fabric,
						CanCollide = false,
					}, arch)
					table.insert(brushParts, brush)
				end
				makeSignPlaque(arch, sCF * CFrame.new(0, 12.9, 0), Vector3.new(12.2, 3.0, 4.9), "GOLDEN POLISHER", Color3.fromRGB(218, 168, 52), Color3.fromRGB(64, 32, 10))
			elseif modKey == "StarlightArch" then
				local arch = Instance.new("Model")
				arch.Name = "PlacedStarlight_" .. sock.Index
				arch.Parent = trackFolder
				for _, xSide in ipairs({ -6.8, 6.8 }) do
					makePart({ Size = Vector3.new(3.0, 15, 3.0), CFrame = sCF * CFrame.new(xSide, 4.8, 0), Color = Color3.fromRGB(156, 98, 224), Material = Enum.Material.Glass, Reflectance = 0.25 }, arch)
				end
				makePart({ Size = Vector3.new(17, 3.0, 4.2), CFrame = sCF * CFrame.new(0, 12.8, 0), Color = Color3.fromRGB(168, 106, 236), Material = Enum.Material.Glass }, arch)
				local crystal = makePart({ Size = Vector3.new(3.8, 3.8, 3.8), CFrame = sCF * CFrame.new(0, 8.2, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), Color = Color3.fromRGB(212, 152, 255), Material = Enum.Material.Neon, CanCollide = false }, arch)
				table.insert(spinningGears, crystal)
				makeSignPlaque(arch, sCF * CFrame.new(0, 12.9, 0), Vector3.new(12.2, 3.0, 4.7), "STARLIGHT ARCH", Color3.fromRGB(118, 62, 188), Color3.fromRGB(255, 240, 185))
			end
		end
	end

	-- 3. CHRISTMAS EXPRESS TOY TRAIN (Cleanly at radius = 113 — ZERO overlap with Conveyor Belt!)
	if trainLv >= 1 then
		local radius = GameConfig.TOY_TRAIN_RADIUS
		local railSegs = 40
		for i = 1, railSegs do
			local a1 = ((i - 1) / railSegs) * math.pi * 2
			local a2 = (i / railSegs) * math.pi * 2
			local p1 = Vector3.new(math.cos(a1) * radius, 0.9, math.sin(a1) * radius)
			local p2 = Vector3.new(math.cos(a2) * radius, 0.9, math.sin(a2) * radius)
			local mid = (p1 + p2) * 0.5
			local cf = CFrame.lookAt(mid, p2)
			local segL = (p2 - p1).Magnitude + 0.8
			makePart({ Size = Vector3.new(7.5, 0.35, 1.6), CFrame = cf, Color = Color3.fromRGB(108, 62, 32), Material = Enum.Material.Wood, CanCollide = false }, trainFolder)
			for _, side in ipairs({ -2.7, 2.7 }) do
				makePart({ Size = Vector3.new(0.45, 0.55, segL), CFrame = cf * CFrame.new(side, 0.3, 0), Color = Color3.fromRGB(218, 174, 68), Material = Enum.Material.Metal, CanCollide = false }, trainFolder)
			end
		end
		for c = 0, trainLv do
			local car: Model
			if c == 0 then
				car = clonePbrAsset("WoodenTrain", 8.0) or Instance.new("Model")
				if #car:GetChildren() == 0 then
					makePart({ Size = Vector3.new(5.5, 5.5, 10), Position = Vector3.new(0, 3.8, 0), Color = Color3.fromRGB(196, 36, 42), Material = Enum.Material.Wood, CanCollide = false }, car)
				end
			else
				car = Instance.new("Model")
				makePart({ Size = Vector3.new(5.2, 3.4, 8.2), Position = Vector3.new(0, 3.0, 0), Color = (c % 2 == 0) and Color3.fromRGB(42, 136, 72) or Color3.fromRGB(212, 46, 52), Material = Enum.Material.Wood, CanCollide = false }, car)
				makePart({ Size = Vector3.new(3.8, 2.5, 4.8), Position = Vector3.new(0, 5.4, 0), Color = Color3.fromRGB(246, 202, 68), Material = Enum.Material.SmoothPlastic, CanCollide = false }, car)
			end
			car.Name = "TrainCar_" .. c
			car.Parent = trainFolder
			table.insert(trainCarriages, { Model = car, OffsetRad = -c * 0.125 })
		end
	end
end

local function morphItemIntoToy(item: BeltItem, pos: Vector3)
	if item.IsOpened then return end
	item.IsOpened = true
	if item.Model then item.Model:Destroy() end
	spawnPaperShredBurst(pos + Vector3.new(0, 2.6, 0), Color3.fromRGB(224, 48, 56), Color3.fromRGB(248, 206, 68))

	local toyModel = clonePbrAsset(item.ToyKey, 3.4)
	if not toyModel then
		toyModel = Instance.new("Model")
		makePart({ Shape = Enum.PartType.Ball, Size = Vector3.new(2.6, 2.6, 2.6), Color = Color3.fromRGB(246, 198, 68), Material = Enum.Material.SmoothPlastic, CanCollide = false }, toyModel)
	end
	toyModel.Name = "BeltToy_" .. item.ToyKey
	toyModel.Parent = itemsFolder
	toyModel:PivotTo(CFrame.new(pos + Vector3.new(0, 1.8, 0)))
	item.Model = toyModel
end

local function tintItemRarity(item: BeltItem, rarity: string)
	item.Rarity = rarity
	local col = (rarity == "Legendary") and Color3.fromRGB(196, 128, 255) or Color3.fromRGB(255, 212, 72)
	for _, d in ipairs(item.Model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Color = col
			if d:IsA("MeshPart") then d.Material = Enum.Material.Metal end
		end
	end
end

local function canSpawnAtStart(): boolean
	for _, item in ipairs(beltItems) do
		if item.Progress < 0.068 then
			return false -- Queue is full right up to GIFT INPUT!
		end
	end
	return #beltItems < 16
end

local function spawnBeltItem()
	if (FactoryManager.Levels.ConveyorBelt or 0) <= 0 or not canSpawnAtStart() then
		return
	end
	local giftModel = clonePbrAsset("WrappedGiftBox", 3.2)
	if not giftModel then
		giftModel = Instance.new("Model")
		makePart({ Size = Vector3.new(2.8, 2.8, 2.8), Color = Color3.fromRGB(214, 46, 52), Material = Enum.Material.SmoothPlastic, CanCollide = false }, giftModel)
	end
	giftModel.Name = "BeltGift"
	giftModel.Parent = itemsFolder
	local p1 = GameConfig.SampleConveyorPath(0)
	giftModel:PivotTo(CFrame.new(p1 + Vector3.new(0, 1.8, 0)))

	local toyPick = GameConfig.TOY_TYPES[math.random(1, #GameConfig.TOY_TYPES)]
	table.insert(beltItems, {
		Model = giftModel,
		Progress = 0,
		State = "Moving",
		WorkTimer = 0,
		BusySocket = nil,
		RibbonSliced = false,
		IsOpened = false,
		Rarity = "Normal",
		ValueMult = 1.0,
		ToyKey = toyPick.MeshKey,
		PolishedGold = false,
		PolishedStar = false,
		NextShredAt = 0,
		StuckTime = 0,
	})
end

function FactoryManager.SetLevels(levels: { [string]: number }?, placed: { [string]: string }?, overdriveUses: number?)
	for _, key in ipairs(GameConfig.FACTORY_ORDER) do
		local lv = (levels and type(levels[key]) == "number") and levels[key] or 0
		FactoryManager.Levels[key] = math.clamp(math.floor(lv), 0, GameConfig.FACTORY_MODULES[key].MaxLevel)
	end
	table.clear(FactoryManager.PlacedModules)
	if type(placed) == "table" then
		for sk, mk in pairs(placed) do
			local idx = tonumber(sk)
			local sCfg = idx and GameConfig.CONVEYOR_SOCKETS[idx]
			if type(mk) == "string" and GameConfig.FACTORY_MODULES[mk] and sCfg and sCfg.Allowed == mk then
				FactoryManager.PlacedModules[tostring(sk)] = mk
			end
		end
	end
	FactoryManager.OverdriveUses = overdriveUses or 0
	FactoryManager.RebuildVisuals()
end

function FactoryManager.ResetFactory()
	FactoryManager.SetLevels({}, {}, 0)
	FactoryManager.OverdriveEndTime = 0
	if itemsFolder then itemsFolder:ClearAllChildren() end
	table.clear(beltItems)
	table.clear(socketBusyBy)
end

function FactoryManager.IsOverdriveActive(): boolean
	return os.clock() < FactoryManager.OverdriveEndTime
end

function FactoryManager.TriggerOverdrive()
	FactoryManager.OverdriveUses += 1
	FactoryManager.OverdriveEndTime = math.max(os.clock(), FactoryManager.OverdriveEndTime) + GameConfig.OVERDRIVE_DURATION
end

function FactoryManager.Init(callbacks: { OnToyDelivered: ((number, number) -> ())? }?)
	if callbacks then
		onToyDeliveredCallback = callbacks.OnToyDelivered
	end
	local room = Workspace:WaitForChild("LivingRoom")
	local old = room:FindFirstChild("ToyFactory")
	if old then old:Destroy() end

	factoryRoot = Instance.new("Model")
	factoryRoot.Name = "ToyFactory"
	factoryRoot.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	factoryRoot.Parent = room

	trackFolder = Instance.new("Folder")
	trackFolder.Name = "TrackAndModules"
	trackFolder.Parent = factoryRoot

	itemsFolder = Instance.new("Folder")
	itemsFolder.Name = "MovingItems"
	itemsFolder.Parent = factoryRoot

	trainFolder = Instance.new("Folder")
	trainFolder.Name = "ChristmasExpressTrain"
	trainFolder.Parent = factoryRoot

	FactoryManager.RebuildVisuals()

	-- SINGLE shared 0.05s simulation loop: Realistic Queueing, Stop-to-Unwrap, Polishing & Delivery!
	local accum = 0
	local animPhase = 0
	local MIN_GAP = 0.056

	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.05 then return end
		local stepDt = accum
		accum = 0

		local inOverdrive = FactoryManager.IsOverdriveActive()
		local beltLv = FactoryManager.Levels.ConveyorBelt or 0
		local speedMult = ({ 0, 1.0, 1.6, 2.3, 3.2 })[beltLv + 1] or 3.2
		if inOverdrive then speedMult *= 2.2 end
		animPhase += stepDt * (2.6 * math.max(1, speedMult))

		for _, gear in ipairs(spinningGears) do
			if gear.Parent then gear.CFrame = gear.CFrame * CFrame.Angles(stepDt * 3.0 * math.max(1, speedMult), 0, 0) end
		end
		for _, brush in ipairs(brushParts) do
			if brush.Parent then brush.CFrame = brush.CFrame * CFrame.Angles(stepDt * 6.0 * math.max(1, speedMult), 0, 0) end
		end
		for _, sb in ipairs(scissorBlades) do
			if sb.Part.Parent then
				local snip = math.rad(14 + math.abs(math.sin(animPhase * 1.6)) * 24) * sb.Sign
				sb.Part.CFrame = sb.BaseCF * CFrame.Angles(0, 0, snip)
			end
		end

		-- Elves bob faster & lean forward enthusiastically when actively unwrapping a stopped gift box!
		for _, ep in ipairs(elfPivots) do
			if ep.Model.Parent then
				local isWorking = (socketBusyBy[ep.SocketIdx] ~= nil)
				local freq = isWorking and 4.5 or 1.1
				local bob = math.abs(math.sin(animPhase * freq + ep.Phase)) * (isWorking and 0.65 or 0.25)
				local lean = isWorking and math.rad(-14) or 0
				ep.Model:PivotTo(ep.BaseCF * CFrame.new(0, bob, 0) * CFrame.Angles(lean, 0, 0))
			end
		end

		-- Move Christmas Express Toy Train smoothly around Giant Tree (ZERO conveyor collision!)
		if #trainCarriages > 0 then
			trainAngle += stepDt * (0.28 * (inOverdrive and 2.2 or 1.0))
			local radius = GameConfig.TOY_TRAIN_RADIUS
			for _, tc in ipairs(trainCarriages) do
				if tc.Model.Parent then
					local a = trainAngle + tc.OffsetRad
					local p = Vector3.new(math.cos(a) * radius, 4.2, math.sin(a) * radius)
					local pNext = Vector3.new(math.cos(a + 0.05) * radius, 4.2, math.sin(a + 0.05) * radius)
					tc.Model:PivotTo(CFrame.lookAt(p, pNext))
				end
			end
		end

		if beltLv <= 0 then return end

		local now = os.clock()
		local feederLv = FactoryManager.Levels.GiftFeeder or 0
		local spawnInterval = math.max(0.55, (2.2 / (1 + feederLv * 0.28)) / (inOverdrive and 1.7 or 1.0))
		if now >= nextSpawnAt then
			nextSpawnAt = now + spawnInterval
			spawnBeltItem()
		end

		-- Precompute the highest U of any placed ElfWorkbench (Unwrapper)
		local lastElfU = -1
		local hasElf = false
		for _, sock in ipairs(GameConfig.CONVEYOR_SOCKETS) do
			local mk = FactoryManager.PlacedModules[tostring(sock.Index)]
			if mk == "ElfWorkbenches" then
				hasElf = true
				if sock.U > lastElfU then
					lastElfU = sock.U
				end
			end
		end

		-- Clean stale socketBusyBy entries
		for sIdx, busyItem in pairs(socketBusyBy) do
			if not busyItem or busyItem.State == "Done" or busyItem.State == "Moving" or not busyItem.Model or not busyItem.Model.Parent then
				socketBusyBy[sIdx] = nil
			end
		end

		for i = 1, #beltItems do
			local item = beltItems[i]
			if not item.Model or not item.Model.Parent then continue end

			if item.State == "Slicing" then
				-- Stage 1: Ribbon Slicer snips the ribbon off cleanly (NEVER opens the box — preps it for 3x faster Elf unwrapping + bonus value!)
				item.StuckTime = 0
				item.WorkTimer -= stepDt * (inOverdrive and 2.2 or 1.0)
				local pos, dir = GameConfig.SampleConveyorPath(item.Progress)
				local jiggle = math.sin(now * 45) * math.rad(10)
				item.Model:PivotTo(CFrame.lookAt(pos + Vector3.new(0, 1.85, 0), pos + Vector3.new(0, 1.85, 0) + dir) * CFrame.Angles(0, jiggle, 0))
				if item.WorkTimer <= 0 then
					if item.BusySocket then socketBusyBy[item.BusySocket] = nil end
					item.BusySocket = nil
					item.RibbonSliced = true
					local slLv = FactoryManager.Levels.RibbonSlicer or 1
					item.ValueMult *= (1.0 + 0.15 * slLv) -- Bonus cash for clean ribbon slicing!
					spawnPaperShredBurst(pos + Vector3.new(0, 2.8, 0), Color3.fromRGB(248, 206, 68), Color3.fromRGB(248, 244, 238))
					item.State = "Moving"
				end

			elseif item.State == "Unwrapping" then
				item.StuckTime = 0
				item.WorkTimer -= stepDt * (inOverdrive and 2.2 or 1.0)
				local pos, dir = GameConfig.SampleConveyorPath(item.Progress)
				local wiggle = math.sin(now * 38) * math.rad(14)
				item.Model:PivotTo(CFrame.lookAt(pos + Vector3.new(0, 1.9, 0), pos + Vector3.new(0, 1.9, 0) + dir) * CFrame.Angles(wiggle, wiggle * 0.7, 0))
				if now >= item.NextShredAt then
					item.NextShredAt = now + 0.22
					spawnPaperShredBurst(pos + Vector3.new(0, 2.5, 0), Color3.fromRGB(224, 48, 56), Color3.fromRGB(255, 224, 112))
				end
				if item.WorkTimer <= 0 then
					if item.BusySocket then socketBusyBy[item.BusySocket] = nil end
					item.BusySocket = nil
					morphItemIntoToy(item, pos)
					item.State = "Moving"
				end

			elseif item.State == "Polishing" then
				item.StuckTime = 0
				item.WorkTimer -= stepDt * (inOverdrive and 2.2 or 1.0)
				local pos, dir = GameConfig.SampleConveyorPath(item.Progress)
				item.Model:PivotTo(CFrame.lookAt(pos + Vector3.new(0, 2.0, 0), pos + Vector3.new(0, 2.0, 0) + dir) * CFrame.Angles(0, now * 8, 0))
				if item.WorkTimer <= 0 then
					if item.BusySocket then socketBusyBy[item.BusySocket] = nil end
					item.BusySocket = nil
					item.State = "Moving"
				end

			elseif item.State == "Arcing" then
				item.StuckTime = 0
				item.Progress += stepDt * 0.34
				local u = math.clamp((item.Progress - 1.0) / 0.28, 0, 1)
				local startArc = GameConfig.SampleConveyorPath(1.0) + Vector3.new(0, 2.2, 0)
				local p = startArc:Lerp(chestTarget, u) + Vector3.new(0, math.sin(u * math.pi) * 26, 0)
				item.Model:PivotTo(CFrame.new(p) * CFrame.Angles(u * 4, u * 5, 0))
				if u >= 1 then
					item.Model:Destroy()
					item.State = "Done"
					if onToyDeliveredCallback then
						local batchSize = math.max(1, math.floor((1 + feederLv * 1.4) * (1.22 ^ feederLv) * (inOverdrive and 2.5 or 1.0)))
						onToyDeliveredCallback(batchSize, item.ValueMult)
					end
				end

			else
				-- Rescue any closed box stranded past the last placed Elf (e.g. queued before Elf was placed!)
				if not item.IsOpened and hasElf and item.Progress > (lastElfU + 0.035) then
					local pos = GameConfig.SampleConveyorPath(math.min(1, item.Progress))
					morphItemIntoToy(item, pos)
				end

				-- Parallel Elf Bypass + Queueing:
				-- Closed boxes smoothly BYPASS a busy Elf if there is another Elf downstream!
				-- They only queue behind an item that is NOT being worked on at an earlier parallel Elf!
				local maxAllowed = 1.0
				for j = i - 1, 1, -1 do
					local ahead = beltItems[j]
					if ahead.State ~= "Arcing" and ahead.State ~= "Done" then
						-- Allow passing a box stopped at an earlier Elf if there is another Elf further down!
						local aheadAtEarlierElf = (ahead.State == "Unwrapping") and (ahead.Progress < lastElfU - 0.01)
						if not aheadAtEarlierElf then
							maxAllowed = math.min(maxAllowed, ahead.Progress - MIN_GAP)
							break
						end
					end
				end

				-- If approaching the LAST placed Elf while busy, wait cleanly behind it so no box sneaks past!
				if not item.IsOpened and hasElf then
					for _, sock in ipairs(GameConfig.CONVEYOR_SOCKETS) do
						local mk = FactoryManager.PlacedModules[tostring(sock.Index)]
						if mk == "ElfWorkbenches" and sock.U >= lastElfU - 0.001 then
							if socketBusyBy[sock.Index] ~= nil and item.Progress < sock.U then
								maxAllowed = math.min(maxAllowed, sock.U - MIN_GAP)
							end
						end
					end
				end

				-- REALISM RULE: Unopened boxes CANNOT enter the Toy Chest until an Elf unwraps them!
				if not item.IsOpened then
					maxAllowed = math.min(maxAllowed, 0.94)
				end

				local prevProgress = item.Progress
				local nextU = math.min(maxAllowed, item.Progress + stepDt * 0.085 * speedMult)
				item.Progress = math.max(item.Progress, nextU)

				-- Check placed player module sockets!
				for _, sock in ipairs(GameConfig.CONVEYOR_SOCKETS) do
					local mk = FactoryManager.PlacedModules[tostring(sock.Index)]
					if mk and math.abs(item.Progress - sock.U) <= 0.028 then
						if not item.IsOpened and not item.RibbonSliced and mk == "RibbonSlicer" then
							-- Stage 1: Ribbon Slicer Pre-Cut (fast snip! Makes downstream Elves 3x faster!)
							item.Progress = sock.U
							item.State = "Slicing"
							item.WorkTimer = 0.22
							break
						elseif not item.IsOpened and mk == "ElfWorkbenches" then
							-- Stage 2: Parallel Elf Unwrapper! (3x faster if Ribbon Slicer pre-cut it!)
							if socketBusyBy[sock.Index] == nil then
								socketBusyBy[sock.Index] = item
								item.BusySocket = sock.Index
								item.Progress = sock.U
								item.State = "Unwrapping"
								if item.RibbonSliced then
									local slLv = FactoryManager.Levels.RibbonSlicer or 1
									item.WorkTimer = math.max(0.28, 0.58 - slLv * 0.04) -- 3x faster when pre-sliced!
								else
									item.WorkTimer = 1.65 -- Slow manual untying without Ribbon Slicer!
								end
								break
							end
						elseif item.IsOpened and mk == "GoldenPolisher" and not item.PolishedGold then
							item.PolishedGold = true
							local polLv = FactoryManager.Levels.GoldenPolisher or 1
							item.ValueMult *= (1.0 + polLv * 0.25)
							tintItemRarity(item, "Rare")
							spawnPaperShredBurst(GameConfig.SampleConveyorPath(sock.U) + Vector3.new(0, 3, 0), Color3.fromRGB(255, 224, 86), Color3.fromRGB(255, 244, 175))
							item.State = "Polishing"
							item.WorkTimer = 0.28
							break
						elseif item.IsOpened and mk == "StarlightArch" and not item.PolishedStar then
							item.PolishedStar = true
							local stLv = FactoryManager.Levels.StarlightArch or 1
							item.ValueMult *= (1.0 + stLv * 0.55)
							tintItemRarity(item, "Legendary")
							spawnPaperShredBurst(GameConfig.SampleConveyorPath(sock.U) + Vector3.new(0, 3, 0), Color3.fromRGB(196, 124, 255), Color3.fromRGB(255, 232, 148))
							item.State = "Polishing"
							item.WorkTimer = 0.28
							break
						end
					end
				end

				-- Safety Deadlock Watchdog (only if an Elf exists)
				if hasElf and i == 1 and math.abs(item.Progress - prevProgress) < 0.0005 and item.State == "Moving" then
					item.StuckTime += stepDt
					if item.StuckTime >= 3.0 then
						local pos = GameConfig.SampleConveyorPath(math.min(1, item.Progress))
						if not item.IsOpened then morphItemIntoToy(item, pos) end
						item.State = "Arcing"
						item.Progress = 1.0
						item.StuckTime = 0
					end
				else
					item.StuckTime = 0
				end

				local pos, dir = GameConfig.SampleConveyorPath(math.min(1, item.Progress))
				item.Model:PivotTo(CFrame.lookAt(pos + Vector3.new(0, 1.8, 0), pos + Vector3.new(0, 1.8, 0) + dir))

				if item.State == "Moving" and item.IsOpened and item.Progress >= 0.992 then
					item.State = "Arcing"
				end
			end
		end

		-- Clean up delivered items
		for i = #beltItems, 1, -1 do
			if beltItems[i].State == "Done" or not beltItems[i].Model or not beltItems[i].Model.Parent then
				table.remove(beltItems, i)
			end
		end
	end)
end

return FactoryManager

