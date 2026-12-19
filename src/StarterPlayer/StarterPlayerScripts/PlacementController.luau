--!strict
-- PlacementController: Interactive Green/Red Ghost Placement System along the Wooden Conveyor Belt!
-- Hover mouse over Conveyor Sockets (1..10) -> Translucent Green (valid) or Red (occupied) hologram snaps into place -> Click to Place!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlacementController = {}

local localPlayer = Players.LocalPlayer
local isPlacing = false
local activeModuleKey = ""
local isMoveMode = false
local hoveredSocketIdx = 1
local placedMap: { [string]: string } = {}

local ghostFolder: Folder? = nil
local ghostModel: Model? = nil
local socketRings: { [number]: BasePart } = {}
local bannerGui: ScreenGui? = nil
local bannerTitle: TextLabel? = nil
local onDoneCallback: (() -> ())? = nil

local GREEN_COL = Color3.fromRGB(107, 198, 92)   -- PEAK Moss/Bright Green (valid matching socket)
local RED_COL = Color3.fromRGB(224, 68, 52)      -- PEAK Warm Red (occupied / wrong zone)
local MUTED_COL = Color3.fromRGB(135, 122, 102)  -- PEAK Stone Gray (other module zones)

local function isSocketValidFor(socketIdx: number, moduleKey: string): boolean
	local sock = GameConfig.CONVEYOR_SOCKETS[socketIdx]
	if not sock then return false end
	if sock.Allowed ~= moduleKey then return false end
	return placedMap[tostring(socketIdx)] == nil
end

local function clearVisuals()
	if ghostFolder then
		ghostFolder:Destroy()
		ghostFolder = nil
	end
	ghostModel = nil
	table.clear(socketRings)
	if bannerGui then
		bannerGui:Destroy()
		bannerGui = nil
	end
end

function PlacementController.Cancel()
	if not isPlacing then return end
	isPlacing = false
	activeModuleKey = ""
	clearVisuals()
	if onDoneCallback then onDoneCallback() end
end

function PlacementController.IsActive(): boolean
	return isPlacing
end

function PlacementController.UpdatePlacedMap(newMap: { [string]: string }?)
	table.clear(placedMap)
	if type(newMap) == "table" then
		for k, v in pairs(newMap) do
			placedMap[tostring(k)] = v
		end
	end
end

local function buildGhostShape(moduleKey: string, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = "PlacementGhost"

	local function gp(size: Vector3, localCF: CFrame, shape: Enum.PartType?)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Transparency = 0.45
		p.Color = GREEN_COL
		p.Size = size
		if shape then p.Shape = shape end
		p.CFrame = localCF
		p.Parent = m
		return p
	end

	local anchor = gp(Vector3.new(1, 1, 1), CFrame.identity)
	anchor.Transparency = 1
	m.PrimaryPart = anchor

	if moduleKey == "ElfWorkbenches" then
		-- Elf Stool + Silhouette right beside the belt!
		gp(Vector3.new(5.4, 2.2, 4.2), CFrame.new(8.8, -1.8, 0))
		gp(Vector3.new(2.4, 4.4, 2.0), CFrame.new(8.8, 1.8, 0))
		gp(Vector3.new(2.0, 2.0, 2.0), CFrame.new(8.8, 4.4, 0), Enum.PartType.Ball)
	else
		-- Arch Silhouette straddling the conveyor belt!
		gp(Vector3.new(2.8, 14.5, 2.8), CFrame.new(-6.8, 4.8, 0))
		gp(Vector3.new(2.8, 14.5, 2.8), CFrame.new(6.8, 4.8, 0))
		gp(Vector3.new(17.0, 3.0, 4.2), CFrame.new(0, 12.6, 0))
	end

	m.Parent = parent
	return m
end

local function setGhostColor(isValid: boolean)
	if not ghostModel then return end
	local col = isValid and GREEN_COL or RED_COL
	for _, p in ipairs(ghostModel:GetChildren()) do
		if p:IsA("BasePart") and p ~= ghostModel.PrimaryPart then
			p.Color = col
		end
	end
end

local function confirmPlacement()
	if not isPlacing then return end
	if not isSocketValidFor(hoveredSocketIdx, activeModuleKey) then
		return -- Red / occupied or wrong zone!
	end
	local modKey = activeModuleKey
	local moveFlag = isMoveMode
	PlacementController.Cancel()
	if moveFlag then
		Remotes.MoveFactoryModuleRequest:FireServer(modKey, hoveredSocketIdx)
	else
		Remotes.PlaceFactoryModuleRequest:FireServer(modKey, hoveredSocketIdx)
	end
end

function PlacementController.Start(moduleKey: string, moveMode: boolean?, onDone: (() -> ())?)
	PlacementController.Cancel()
	isPlacing = true
	activeModuleKey = moduleKey
	isMoveMode = moveMode == true
	onDoneCallback = onDone

	local root = Instance.new("Folder")
	root.Name = "ClientPlacementGhosts"
	root.Parent = Workspace
	ghostFolder = root

	-- Render Glowing Role-Typed Socket Rings (ONLY matching zone lights up bright GREEN!)
	for _, sock in ipairs(GameConfig.CONVEYOR_SOCKETS) do
		local pos = GameConfig.SampleConveyorPath(sock.U)
		local matchesRole = (sock.Allowed == moduleKey)
		local occupied = placedMap[tostring(sock.Index)] ~= nil
		local ring = Instance.new("Part")
		ring.Name = "SocketRing_" .. sock.Index
		ring.Anchored = true
		ring.CanCollide = false
		ring.CastShadow = false
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = matchesRole and Vector3.new(0.55, 8.8, 8.8) or Vector3.new(0.3, 5.2, 5.2)
		ring.CFrame = CFrame.new(pos.X, pos.Y + 0.35, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
		ring.Material = Enum.Material.Neon
		ring.Transparency = matchesRole and 0.25 or 0.72
		ring.Color = if not matchesRole then MUTED_COL elseif occupied then RED_COL else GREEN_COL
		ring.Parent = root
		socketRings[sock.Index] = ring
	end

	ghostModel = buildGhostShape(moduleKey, root)

	-- PEAK-Styled Navy & Cream Placement Banner!
	local pg = localPlayer:WaitForChild("PlayerGui")
	local sg = Instance.new("ScreenGui")
	sg.Name = "PlacementBannerGui"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.DisplayOrder = 25
	sg.Parent = pg
	bannerGui = sg

	local shadow = Instance.new("Frame")
	shadow.Size = UDim2.new(0, 504, 0, 60)
	shadow.Position = UDim2.new(0.5, -252, 1, -138)
	shadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	shadow.BackgroundTransparency = 0.55
	shadow.BorderSizePixel = 0
	shadow.Parent = sg
	Instance.new("UICorner", shadow).CornerRadius = UDim.new(0, 12)

	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(0, 504, 0, 60)
	bar.Position = UDim2.new(0.5, -252, 1, -142)
	bar.BackgroundColor3 = Color3.fromRGB(18, 46, 72) -- PEAK #122E48
	bar.BackgroundTransparency = 0.22
	bar.Parent = sg
	Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 12)
	local bs = Instance.new("UIStroke", bar)
	bs.Color = Color3.fromRGB(223, 219, 194) -- PEAK #DFDBC2 cream border
	bs.Thickness = 2.5

	local cfg = GameConfig.FACTORY_MODULES[moduleKey]
	local modName = cfg and cfg.Name or moduleKey

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.56, -12, 1, -8)
	lbl.Position = UDim2.new(0, 14, 0, 4)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextSize = 15
	lbl.TextColor3 = Color3.fromRGB(223, 219, 194)
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextWrapped = true
	lbl.Text = "PLACING: " .. modName
	lbl.Parent = bar
	local ls = Instance.new("UIStroke", lbl)
	ls.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	ls.Color = Color3.fromRGB(18, 22, 26)
	ls.Thickness = 1.6
	bannerTitle = lbl

	local placeBtn = Instance.new("TextButton")
	placeBtn.Size = UDim2.new(0.21, 0, 0, 38)
	placeBtn.Position = UDim2.new(0.57, 0, 0.5, -19)
	placeBtn.BackgroundColor3 = Color3.fromRGB(107, 140, 82) -- PEAK Moss Green #6B8C52
	placeBtn.Text = "PLACE"
	placeBtn.Font = Enum.Font.FredokaOne
	placeBtn.TextSize = 16
	placeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	placeBtn.Parent = bar
	Instance.new("UICorner", placeBtn).CornerRadius = UDim.new(0, 9)
	local ps = Instance.new("UIStroke", placeBtn)
	ps.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ps.Color = Color3.fromRGB(18, 22, 26)
	ps.Thickness = 1.8
	placeBtn.MouseButton1Click:Connect(confirmPlacement)

	local cancelBtn = Instance.new("TextButton")
	cancelBtn.Size = UDim2.new(0.18, 0, 0, 38)
	cancelBtn.Position = UDim2.new(0.80, 0, 0.5, -19)
	cancelBtn.BackgroundColor3 = Color3.fromRGB(190, 52, 0) -- PEAK #BE3400
	cancelBtn.Text = "CANCEL"
	cancelBtn.Font = Enum.Font.FredokaOne
	cancelBtn.TextSize = 13
	cancelBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	cancelBtn.Parent = bar
	Instance.new("UICorner", cancelBtn).CornerRadius = UDim.new(0, 9)
	local cs = Instance.new("UIStroke", cancelBtn)
	cs.Color = Color3.fromRGB(18, 22, 26)
	cs.Thickness = 1.8
	cancelBtn.MouseButton1Click:Connect(PlacementController.Cancel)
end

function PlacementController.Init()
	RunService.RenderStepped:Connect(function()
		if not isPlacing or not ghostModel then return end
		local cam = Workspace.CurrentCamera
		if not cam then return end

		local mousePos = UserInputService:GetMouseLocation()
		local ray = cam:ViewportPointToRay(mousePos.X, mousePos.Y)
		local targetWorld = Vector3.zero
		if math.abs(ray.Direction.Y) > 0.001 then
			local t = (3.2 - ray.Origin.Y) / ray.Direction.Y
			if t > 0 and t < 500 then
				targetWorld = ray.Origin + ray.Direction * t
			end
		end
		if targetWorld == Vector3.zero then
			local char = localPlayer.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			targetWorld = hrp and hrp.Position or Vector3.new(0, 3.2, 160)
		end

		-- Snap ONLY among this module's valid Role-Typed Zone sockets (so ghost always guides player cleanly!)
		local bestIdx = 1
		local bestDist = math.huge
		for _, sock in ipairs(GameConfig.CONVEYOR_SOCKETS) do
			if sock.Allowed == activeModuleKey then
				local pos = GameConfig.SampleConveyorPath(sock.U)
				local d = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(targetWorld.X, 0, targetWorld.Z)).Magnitude
				if d < bestDist then
					bestDist = d
					bestIdx = sock.Index
				end
			end
		end

		hoveredSocketIdx = bestIdx
		local sock = GameConfig.CONVEYOR_SOCKETS[bestIdx]
		local sPos, sDir = GameConfig.SampleConveyorPath(sock.U)
		local sCF = CFrame.lookAt(sPos, sPos + sDir)
		ghostModel:PivotTo(sCF)

		local isValid = isSocketValidFor(bestIdx, activeModuleKey)
		setGhostColor(isValid)
		if bannerTitle then
			local cfg = GameConfig.FACTORY_MODULES[activeModuleKey]
			local modName = cfg and cfg.Name or activeModuleKey
			bannerTitle.Text = string.format(
				"%s  •  %s\nSocket %d — %s",
				modName,
				sock.ZoneLabel or "",
				bestIdx,
				isValid and "GREEN: Click to Place!" or "RED: Occupied!"
			)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gp)
		if gp or not isPlacing then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			confirmPlacement()
		elseif input.KeyCode == Enum.KeyCode.Escape then
			PlacementController.Cancel()
		end
	end)
end

return PlacementController
