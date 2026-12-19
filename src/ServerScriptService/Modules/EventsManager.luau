--!strict
-- EventsManager:
-- 1) Christmas Morning Magic Event (2x Cash & 2x Luck, golden fireplace glow, warm sparkles, music crossfade)
-- 2) Mystery Golden Present (every 4 min, accessible front/side floor, AlwaysOnTop distance/timer billboard, giant golden pillar, 75s lifetime)
-- 3) Milestone Fireworks (250K / 500K / 750K / 900K / 1M)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local EventsManager = {}

EventsManager.MagicEventEndTime = 0
EventsManager.MysterySpeedEndTime = 0

local activeMysteryModel: Model? = nil
local activeMysteryExpiresAt = 0
local activeMysteryPos = Vector3.zero
local activeMysteryClaimed = false

local activeMegaCrateModel: Model? = nil
local activeMegaCrateHP = 0
local activeMegaCrateMaxHP = GameConfig.MEGA_CRATE_HP
local activeMegaCratePos = Vector3.zero

local remotes: Folder = nil :: any
local dynamicRoot: Folder = nil :: any
local onMysteryClaimedCallback: ((Player) -> ())? = nil
local onMegaCrateHitCallback: ((Player, number, boolean) -> ())? = nil
local hasActiveGamePlayersCallback: (() -> boolean)? = nil

function EventsManager.IsMagicEventActive(): boolean
	return os.clock() < EventsManager.MagicEventEndTime
end

function EventsManager.IsMysterySpeedActive(): boolean
	return os.clock() < EventsManager.MysterySpeedEndTime
end

local function setFireplaceMagicLook(active: boolean)
	local room = Workspace:FindFirstChild("LivingRoom")
	if not room then return end
	local fp = room:FindFirstChild("GiantFireplace")
	if not fp then return end
	local fc = fp:FindFirstChild("FireplaceFlameCore")
	if fc and fc:IsA("BasePart") then
		fc.Color = active and Color3.fromRGB(255, 224, 92) or Color3.fromRGB(255, 112, 32)
		local hl = fc:FindFirstChild("HearthGlow")
		if hl and hl:IsA("PointLight") then
			hl.Color = active and Color3.fromRGB(255, 234, 138) or Color3.fromRGB(255, 182, 108)
			hl.Brightness = active and 2.8 or 1.9
		end
	end
end

local function broadcastEventState(triggeredBy: string?)
	local rem = math.max(0, math.floor(EventsManager.MagicEventEndTime - os.clock()))
	local speedRem = math.max(0, math.floor(EventsManager.MysterySpeedEndTime - os.clock()))
	remotes.EventUpdate:FireAllClients({
		MagicActive = rem > 0,
		MagicRemaining = rem,
		MysterySpeedRemaining = speedRem,
		TriggeredBy = triggeredBy,
	})
end

function EventsManager.TriggerMagicEvent(durationSec: number, triggeredBy: string?)
	local now = os.clock()
	local base = math.max(now, EventsManager.MagicEventEndTime)
	EventsManager.MagicEventEndTime = base + durationSec
	setFireplaceMagicLook(true)
	broadcastEventState(triggeredBy)
end

local function clearMysteryPresent()
	if activeMysteryModel then
		activeMysteryModel:Destroy()
		activeMysteryModel = nil
	end
	activeMysteryExpiresAt = 0
	remotes.MysteryPresentUpdate:FireAllClients({ Active = false })
end

function EventsManager.SpawnMysteryPresent()
	if activeMysteryModel then
		clearMysteryPresent()
	end

	-- Accessible front/side open carpet zone (never inside furniture or pile!) — Playbook #7.7
	local candidates = {
		Vector3.new(-85, 4, 165),
		Vector3.new(85, 4, 165),
		Vector3.new(135, 4, 115),
		Vector3.new(-135, 4, 115),
		Vector3.new(0, 4, 198),
		Vector3.new(130, 4, -95),
		Vector3.new(-130, 4, -95),
	}
	local pos = candidates[math.random(1, #candidates)]
	activeMysteryPos = pos
	activeMysteryClaimed = false
	activeMysteryExpiresAt = os.clock() + GameConfig.MYSTERY_LIFETIME

	local m = Instance.new("Model")
	m.Name = "MysteryGoldenPresent"

	local box = Instance.new("Part")
	box.Name = "PresentBox"
	box.Anchored = true
	box.CanCollide = false
	box.Size = Vector3.new(9, 9, 9)
	box.Position = pos + Vector3.new(0, 1.5, 0)
	box.Color = Color3.fromRGB(255, 206, 56)
	box.Material = Enum.Material.Metal
	box.Reflectance = 0.25
	box.Parent = m

	-- Ribbon bands
	local r1 = Instance.new("Part")
	r1.Name = "Ribbon1"
	r1.Anchored = true
	r1.CanCollide = false
	r1.Size = Vector3.new(9.5, 9.5, 2.2)
	r1.Position = box.Position
	r1.Color = Color3.fromRGB(224, 42, 48)
	r1.Material = Enum.Material.Fabric
	r1.Parent = m

	local r2 = Instance.new("Part")
	r2.Name = "Ribbon2"
	r2.Anchored = true
	r2.CanCollide = false
	r2.Size = Vector3.new(2.2, 9.5, 9.5)
	r2.Position = box.Position
	r2.Color = Color3.fromRGB(224, 42, 48)
	r2.Material = Enum.Material.Fabric
	r2.Parent = m

	-- Giant Golden Light Pillar (Beam with LightEmission <= 0.6 so zero Bloom whiteout!)
	local topAnchor = Instance.new("Part")
	topAnchor.Name = "BeamTop"
	topAnchor.Anchored = true
	topAnchor.CanCollide = false
	topAnchor.Transparency = 1
	topAnchor.Size = Vector3.new(1, 1, 1)
	topAnchor.Position = pos + Vector3.new(0, 180, 0)
	topAnchor.Parent = m

	local a0 = Instance.new("Attachment", box)
	local a1 = Instance.new("Attachment", topAnchor)
	local pillar = Instance.new("Beam")
	pillar.Attachment0 = a0
	pillar.Attachment1 = a1
	pillar.Width0 = 10
	pillar.Width1 = 16
	pillar.FaceCamera = true
	pillar.LightEmission = 0.55
	pillar.LightInfluence = 0
	pillar.Color = ColorSequence.new(Color3.fromRGB(255, 224, 96))
	pillar.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.7, 0.55),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	pillar.Parent = box

	-- AlwaysOnTop live BillboardGui (Playbook #7.7)
	local bb = Instance.new("BillboardGui")
	bb.Name = "MysteryBillboard"
	bb.Size = UDim2.new(0, 230, 0, 74)
	bb.StudsOffset = Vector3.new(0, 11, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 500
	bb.Parent = box

	local bf = Instance.new("Frame")
	bf.Size = UDim2.fromScale(1, 1)
	bf.BackgroundColor3 = Color3.fromRGB(58, 34, 12)
	bf.BackgroundTransparency = 0.12
	bf.Parent = bb
	Instance.new("UICorner", bf).CornerRadius = UDim.new(0, 10)
	local st = Instance.new("UIStroke", bf)
	st.Color = Color3.fromRGB(255, 214, 72)
	st.Thickness = 2.5

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, -8, 0.52, 0)
	title.Position = UDim2.new(0, 4, 0, 2)
	title.BackgroundTransparency = 1
	title.Text = "MYSTERY GOLDEN PRESENT!"
	title.TextColor3 = Color3.fromRGB(255, 232, 112)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Parent = bf
	local ts = Instance.new("UIStroke", title)
	ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	ts.Thickness = 1.8

	local sub = Instance.new("TextLabel")
	sub.Name = "TimerLabel"
	sub.Size = UDim2.new(1, -8, 0.42, 0)
	sub.Position = UDim2.new(0, 4, 0.52, 0)
	sub.BackgroundTransparency = 1
	sub.Text = "75s LEFT - TOUCH TO OPEN!"
	sub.TextColor3 = Color3.fromRGB(255, 255, 255)
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.Parent = bf
	local ss = Instance.new("UIStroke", sub)
	ss.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	ss.Thickness = 1.4

	-- ProximityPrompt AND Touch claim
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = "Open Golden Present!"
	pp.ObjectText = "Team Jackpot + Mega Speed"
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 18
	pp.Parent = box

	local function handleClaim(player: Player)
		if activeMysteryClaimed or player:GetAttribute("InLobby") == true then
			return
		end
		activeMysteryClaimed = true
		EventsManager.MysterySpeedEndTime = math.max(os.clock(), EventsManager.MysterySpeedEndTime) + 25
		clearMysteryPresent()
		broadcastEventState(nil)
		if onMysteryClaimedCallback then
			onMysteryClaimedCallback(player)
		end
	end

	pp.Triggered:Connect(handleClaim)
	box.Touched:Connect(function(hit)
		local char = hit.Parent
		if char then
			local plr = Players:GetPlayerFromCharacter(char)
			if plr then
				handleClaim(plr)
			end
		end
	end)

	m.Parent = dynamicRoot
	activeMysteryModel = m

	remotes.MysteryPresentUpdate:FireAllClients({
		Active = true,
		Position = pos,
		ExpiresAt = activeMysteryExpiresAt,
		Lifetime = GameConfig.MYSTERY_LIFETIME,
	})
end

function EventsManager.FireMilestoneCelebration(targetCount: number, label: string)
	remotes.MilestoneCelebration:FireAllClients({
		Target = targetCount,
		Label = label,
	})
end

-- ============================================================
-- CO-OP MEGA BOSS GIFT CRATE (5,000 Gifts Active Field Event!)
-- ============================================================
local function clearMegaCrate()
	if activeMegaCrateModel then
		activeMegaCrateModel:Destroy()
		activeMegaCrateModel = nil
	end
	activeMegaCrateHP = 0
	remotes.MegaCrateUpdate:FireAllClients({ Active = false })
end

function EventsManager.SpawnMegaCrate()
	if activeMegaCrateModel then clearMegaCrate() end
	local spots = {
		Vector3.new(-115, 7, 175),
		Vector3.new(115, 7, 175),
		Vector3.new(-110, 7, -145),
		Vector3.new(110, 7, -145),
	}
	activeMegaCratePos = spots[math.random(1, #spots)]
	activeMegaCrateMaxHP = GameConfig.MEGA_CRATE_HP
	activeMegaCrateHP = activeMegaCrateMaxHP

	local m = Instance.new("Model")
	m.Name = "MegaBossGiftCrate"

	local box = Instance.new("Part")
	box.Name = "CrateBox"
	box.Anchored = true
	box.Size = Vector3.new(14, 14, 14)
	box.Position = activeMegaCratePos
	box.Color = Color3.fromRGB(196, 36, 44)
	box.Material = Enum.Material.SmoothPlastic
	box.Parent = m

	for _, sz in ipairs({ Vector3.new(14.6, 14.6, 3.0), Vector3.new(3.0, 14.6, 14.6) }) do
		local rib = Instance.new("Part")
		rib.Anchored = true
		rib.CanCollide = false
		rib.Size = sz
		rib.Position = activeMegaCratePos
		rib.Color = Color3.fromRGB(246, 202, 68)
		rib.Material = Enum.Material.Fabric
		rib.Parent = m
	end

	-- Sleek Compact HP Billboard
	local bb = Instance.new("BillboardGui", box)
	bb.Name = "CrateHP"
	bb.Size = UDim2.new(0, 180, 0, 48)
	bb.StudsOffset = Vector3.new(0, 11, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 260
	local f = Instance.new("Frame", bb)
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Color3.fromRGB(48, 22, 18)
	f.BackgroundTransparency = 0.12
	Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
	local st = Instance.new("UIStroke", f)
	st.Color = Color3.fromRGB(246, 202, 68)
	st.Thickness = 2
	local lbl = Instance.new("TextLabel", f)
	lbl.Name = "HPLabel"
	lbl.Size = UDim2.new(1, -8, 1, -6)
	lbl.Position = UDim2.new(0, 4, 0, 3)
	lbl.BackgroundTransparency = 1
	lbl.Text = "MEGA GIFT CRATE\n5,000 / 5,000"
	lbl.TextColor3 = Color3.fromRGB(255, 232, 138)
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
	local ts = Instance.new("UIStroke", lbl)
	ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	ts.Thickness = 1.5

	m.Parent = dynamicRoot
	activeMegaCrateModel = m

	remotes.MegaCrateUpdate:FireAllClients({
		Active = true,
		Position = activeMegaCratePos,
		HP = activeMegaCrateHP,
		MaxHP = activeMegaCrateMaxHP,
	})
end

function EventsManager.DamageMegaCrate(player: Player, power: number): (boolean, Vector3)
	if not activeMegaCrateModel or activeMegaCrateHP <= 0 then
		return false, Vector3.zero
	end
	local dmg = math.max(15, math.floor(power * 28))
	activeMegaCrateHP = math.max(0, activeMegaCrateHP - dmg)
	local pos = activeMegaCratePos

	local box = activeMegaCrateModel:FindFirstChild("CrateBox")
	if box then
		local lbl = box:FindFirstChild("HPLabel", true)
		if lbl and lbl:IsA("TextLabel") then
			lbl.Text = string.format("MEGA GIFT CRATE\n%s / %s", GameConfig.FormatNumber(activeMegaCrateHP), GameConfig.FormatNumber(activeMegaCrateMaxHP))
		end
	end

	local cracked = (activeMegaCrateHP <= 0)
	if cracked then
		clearMegaCrate()
	else
		remotes.MegaCrateUpdate:FireAllClients({
			Active = true,
			Position = pos,
			HP = activeMegaCrateHP,
			MaxHP = activeMegaCrateMaxHP,
		})
	end

	if onMegaCrateHitCallback then
		onMegaCrateHitCallback(player, dmg, cracked)
	end
	return true, pos
end

function EventsManager.GetMegaCratePosition(): Vector3?
	return activeMegaCrateModel and activeMegaCratePos or nil
end

function EventsManager.Init(remotesFolder: Folder, callbacks: { OnMysteryClaimed: (Player) -> (), OnMegaCrateHit: ((Player, number, boolean) -> ())?, HasActiveGamePlayers: () -> boolean })
	remotes = remotesFolder
	onMysteryClaimedCallback = callbacks.OnMysteryClaimed
	onMegaCrateHitCallback = callbacks.OnMegaCrateHit
	hasActiveGamePlayersCallback = callbacks.HasActiveGamePlayers

	dynamicRoot = Workspace:FindFirstChild("DynamicObjects") :: Folder
	if not dynamicRoot then
		dynamicRoot = Instance.new("Folder")
		dynamicRoot.Name = "DynamicObjects"
		dynamicRoot.Parent = Workspace
	end

	-- Background Event Scheduler Loop (1s ticks)
	task.spawn(function()
		local nextMagicAt = os.clock() + GameConfig.MAGIC_EVENT_INTERVAL
		local nextMysteryAt = os.clock() + 120
		local nextMegaCrateAt = os.clock() + 150
		local wasMagic = false

		while true do
			task.wait(1)
			local now = os.clock()
			local hasPlayers = hasActiveGamePlayersCallback and hasActiveGamePlayersCallback() or false

			-- Check Magic Event end
			local isMagic = now < EventsManager.MagicEventEndTime
			if wasMagic and not isMagic then
				setFireplaceMagicLook(false)
				broadcastEventState(nil)
			end
			wasMagic = isMagic

			-- Auto-trigger periodic Christmas Morning Magic Event
			if hasPlayers and now >= nextMagicAt then
				nextMagicAt = now + GameConfig.MAGIC_EVENT_INTERVAL
				EventsManager.TriggerMagicEvent(GameConfig.MAGIC_EVENT_DURATION, "Christmas Morning Magic")
			end

			-- Auto-spawn Co-op Mega Boss Gift Crate!
			if hasPlayers and not activeMegaCrateModel and now >= nextMegaCrateAt then
				nextMegaCrateAt = now + GameConfig.MEGA_CRATE_INTERVAL
				EventsManager.SpawnMegaCrate()
			end

			-- Update or expire active Mystery Golden Present
			if activeMysteryModel then
				local rem = math.max(0, math.ceil(activeMysteryExpiresAt - now))
				local box = activeMysteryModel:FindFirstChild("PresentBox")
				if box then
					local bb = box:FindFirstChild("MysteryBillboard")
					if bb then
						local tl = bb:FindFirstChild("TimerLabel", true)
						if tl and tl:IsA("TextLabel") then
							tl.Text = tostring(rem) .. "s LEFT - TOUCH TO OPEN!"
						end
					end
				end
				if rem <= 0 then
					clearMysteryPresent()
				end
			elseif hasPlayers and now >= nextMysteryAt then
				nextMysteryAt = now + GameConfig.MYSTERY_INTERVAL
				EventsManager.SpawnMysteryPresent()
			end
		end
	end)
end

return EventsManager
