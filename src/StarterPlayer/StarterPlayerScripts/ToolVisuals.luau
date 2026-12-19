--!strict
-- ToolVisuals: 3D Tool Models (7 Tiers), R15 AnimationConstraint.Transform safe swing animation,
-- Wrapping Paper & Toy Pop VFX, Curved Delivery Arcs, Beam Tools, Golden Event Aura, and Indoor Fireworks!

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local ToolVisuals = {}

local localPlayer = Players.LocalPlayer
local swingAnimEndTime: { [Player]: number } = {}
local magicAuraActive = false
local vfxFolder: Folder = nil :: any

local function getVfxFolder(): Folder
	if not vfxFolder or not vfxFolder.Parent then
		vfxFolder = Instance.new("Folder")
		vfxFolder.Name = "ClientVFX"
		vfxFolder.Parent = Workspace
	end
	return vfxFolder
end

-- Build 3D model for each of the 7 sequential Unwrap Tools!
function ToolVisuals.AttachToolToCharacter(player: Player, tier: number)
	local char = player.Character
	if not char then return end
	local old = char:FindFirstChild("EquippedUnwrapTool")
	if old then old:Destroy() end

	if player:GetAttribute("InLobby") == true then
		return
	end

	local hand = (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")) :: BasePart?
	if not hand then return end

	local cfg = GameConfig.GetTool(tier)
	if cfg.Style == "Hands" then
		-- Bare Hands: Natural avatar hands (NO blocky cubes!) with subtle warm festive sparkle emitters on wrists!
		local m = Instance.new("Model")
		m.Name = "EquippedUnwrapTool"
		for _, hName in ipairs({ "RightHand", "LeftHand", "Right Arm", "Left Arm" }) do
			local h = char:FindFirstChild(hName)
			if h and h:IsA("BasePart") then
				local att = Instance.new("Attachment")
				att.Name = "HandSparkleAtt"
				att.Parent = h
				local pe = Instance.new("ParticleEmitter")
				pe.Name = "CozyHandSparkle"
				pe.Color = ColorSequence.new(Color3.fromRGB(255, 224, 124))
				pe.LightEmission = 0.5
				pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) })
				pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
				pe.Lifetime = NumberRange.new(0.35, 0.65)
				pe.Rate = 6
				pe.Speed = NumberRange.new(0.8, 2.0)
				pe.SpreadAngle = Vector2.new(40, 40)
				pe.Parent = att
				local cleanupMarker = Instance.new("ObjectValue")
				cleanupMarker.Value = att
				cleanupMarker.Parent = m
			end
		end
		m.AncestryChanged:Connect(function(_, parent)
			if not parent then
				for _, c in ipairs(m:GetChildren()) do
					if c:IsA("ObjectValue") and c.Value then
						c.Value:Destroy()
					end
				end
			end
		end)
		m.Parent = char
		return
	end

	local m = Instance.new("Model")
	m.Name = "EquippedUnwrapTool"

	-- Prefer our gorgeous generated PBR 3D Tool Mesh from ReplicatedStorage.Assets.Meshes["Tool_" .. cfg.Id]!
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local meshes = assets and assets:FindFirstChild("Meshes")
	local pbrTemplate = meshes and meshes:FindFirstChild("Tool_" .. cfg.Id)
	if pbrTemplate then
		local clone = pbrTemplate:Clone()
		local targetLen = (tier >= 6) and 4.2 or (tier >= 4 and 3.4 or 2.8)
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
			local maxDim = math.max(sz.X, sz.Y, sz.Z, 0.01)
			pcall(function() clone:ScaleTo(targetLen / maxDim) end)
			clone:PivotTo(hand.CFrame * CFrame.new(0, -0.15, -targetLen * 0.42))
		elseif rootPart then
			rootPart.CFrame = hand.CFrame * CFrame.new(0, -0.15, -targetLen * 0.42)
		end

		-- Invisible ToolTip anchor at front tip so Air Shredder / Magic Wand / Starlight Mega Beam emit beams cleanly!
		local tip = Instance.new("Part")
		tip.Name = "ToolTip"
		tip.Anchored = false
		tip.CanCollide = false
		tip.Massless = true
		tip.Transparency = 1
		tip.Size = Vector3.new(0.4, 0.4, 0.4)
		tip.CFrame = hand.CFrame * CFrame.new(0, -0.1, -targetLen * 0.88)
		local tw = Instance.new("WeldConstraint")
		tw.Part0 = hand
		tw.Part1 = tip
		tw.Parent = tip
		tip.Parent = m

		if rootPart then
			for _, d in ipairs(clone:GetDescendants()) do
				if d:IsA("BasePart") and d ~= rootPart then
					local w = Instance.new("WeldConstraint")
					w.Part0 = rootPart
					w.Part1 = d
					w.Parent = d
				end
			end
			local wm = Instance.new("WeldConstraint")
			wm.Part0 = hand
			wm.Part1 = rootPart
			wm.Parent = rootPart
		end
		clone.Parent = m
		m.Parent = char
		return
	end

	local function addToolPart(name: string, size: Vector3, offset: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?)
		local p = Instance.new("Part")
		p.Name = name
		p.CanCollide = false
		p.Massless = true
		p.CastShadow = false
		p.Size = size
		p.Color = color
		p.Material = mat
		if shape then p.Shape = shape end
		p.CFrame = hand.CFrame * offset
		local w = Instance.new("WeldConstraint")
		w.Part0 = hand
		w.Part1 = p
		w.Parent = p
		p.Parent = m
		return p
	end

	-- Handle base
	addToolPart("Handle", Vector3.new(0.45, 0.45, 1.6), CFrame.new(0, -0.25, -0.6), cfg.AccentColor, Enum.Material.SmoothPlastic)

	local tipPart: BasePart
	if cfg.Style == "Scissors" then
		addToolPart("BladeL", Vector3.new(0.15, 0.32, 2.2), CFrame.new(-0.14, -0.25, -2.0) * CFrame.Angles(0, math.rad(10), 0), cfg.PrimaryColor, Enum.Material.Metal)
		tipPart = addToolPart("BladeR", Vector3.new(0.15, 0.32, 2.2), CFrame.new(0.14, -0.25, -2.0) * CFrame.Angles(0, math.rad(-10), 0), cfg.PrimaryColor, Enum.Material.Metal)
	elseif cfg.Style == "Cutter" then
		addToolPart("Guard", Vector3.new(0.8, 0.55, 0.5), CFrame.new(0, -0.25, -1.35), cfg.PrimaryColor, Enum.Material.Metal)
		tipPart = addToolPart("Blade", Vector3.new(0.16, 0.45, 2.4), CFrame.new(0, -0.25, -2.4), cfg.PrimaryColor, Enum.Material.Metal)
	elseif cfg.Style == "Opener" then
		addToolPart("Head", Vector3.new(1.1, 0.85, 1.8), CFrame.new(0, -0.25, -2.0), cfg.PrimaryColor, Enum.Material.Metal)
		tipPart = addToolPart("Claw", Vector3.new(1.25, 0.28, 1.2), CFrame.new(0, -0.25, -3.1), cfg.AccentColor, Enum.Material.Neon)
	elseif cfg.Style == "Beam" then
		addToolPart("Barrel", Vector3.new(0.95, 0.95, 2.6), CFrame.new(0, -0.2, -2.1), cfg.PrimaryColor, Enum.Material.Metal)
		tipPart = addToolPart("Nozzle", Vector3.new(1.15, 1.15, 0.45), CFrame.new(0, -0.2, -3.5), cfg.AccentColor, Enum.Material.Neon, Enum.PartType.Cylinder)
	elseif cfg.Style == "Wand" then
		addToolPart("Shaft", Vector3.new(0.32, 0.32, 3.2), CFrame.new(0, -0.2, -2.2), cfg.PrimaryColor, Enum.Material.SmoothPlastic)
		tipPart = addToolPart("StarTip", Vector3.new(1.2, 1.2, 0.5), CFrame.new(0, -0.2, -4.0) * CFrame.Angles(0, 0, math.rad(45)), cfg.AccentColor, Enum.Material.Neon)
	else -- MegaBeam (Starlight Mega Beam: dual barrel + spinning glowing star!)
		addToolPart("Body", Vector3.new(1.5, 1.2, 2.6), CFrame.new(0, -0.2, -2.0), cfg.PrimaryColor, Enum.Material.Metal)
		addToolPart("BarrelL", Vector3.new(0.55, 0.55, 2.8), CFrame.new(-0.52, -0.1, -3.3), cfg.AccentColor, Enum.Material.Neon)
		addToolPart("BarrelR", Vector3.new(0.55, 0.55, 2.8), CFrame.new(0.52, -0.1, -3.3), cfg.AccentColor, Enum.Material.Neon)
		tipPart = addToolPart("StarCore", Vector3.new(1.4, 1.4, 1.4), CFrame.new(0, 0.65, -2.8), Color3.fromRGB(255, 232, 112), Enum.Material.Neon, Enum.PartType.Ball)
	end

	tipPart.Name = "ToolTip"
	m.Parent = char
end

-- Play safe R15 AnimationConstraint.Transform / Motor6D swing + wrapping paper burst + optional Beam!
function ToolVisuals.PlayUnwrapVFX(data: any)
	local plr: Player? = data.Player
	local pos: Vector3 = data.Position or Vector3.new(0, 10, 0)
	local tier: number = data.ToolTier or 1
	local rarity: string = data.Rarity or "Normal"
	local toyColor: Color3 = data.ToyColor or Color3.fromRGB(245, 200, 70)
	local amount: number = data.Amount or 1

	if plr then
		swingAnimEndTime[plr] = os.clock() + 0.24
	end

	local root = getVfxFolder()
	local toolCfg = GameConfig.GetTool(tier)

	-- 1. If Air Shredder / Magic Wand / Starlight Mega Beam -> fire sleek non-blooming Beam!
	if toolCfg.BeamColor and plr and plr.Character then
		local toolModel = plr.Character:FindFirstChild("EquippedUnwrapTool")
		local tip = toolModel and toolModel:FindFirstChild("ToolTip") :: BasePart?
		if tip then
			local targetAnchor = Instance.new("Part")
			targetAnchor.Anchored = true
			targetAnchor.CanCollide = false
			targetAnchor.Transparency = 1
			targetAnchor.Size = Vector3.new(1, 1, 1)
			targetAnchor.Position = pos
			targetAnchor.Parent = root

			local a0 = Instance.new("Attachment", tip)
			local a1 = Instance.new("Attachment", targetAnchor)
			local beam = Instance.new("Beam")
			beam.Attachment0 = a0
			beam.Attachment1 = a1
			beam.Width0 = (tier == 7) and 1.6 or 0.9
			beam.Width1 = (tier == 7) and 2.8 or 1.6
			beam.FaceCamera = true
			beam.LightEmission = 0.55 -- Playbook #7.1: Safe LightEmission <= 0.6!
			beam.LightInfluence = 0
			beam.Color = ColorSequence.new(toolCfg.BeamColor)
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(1, 0.75),
			})
			beam.Parent = targetAnchor
			Debris:AddItem(a0, 0.22)
			Debris:AddItem(targetAnchor, 0.22)
		end
	end

	-- 2. Burst of colorful shredded wrapping paper & ribbons!
	local burstAnchor = Instance.new("Part")
	burstAnchor.Anchored = true
	burstAnchor.CanCollide = false
	burstAnchor.Transparency = 1
	burstAnchor.Size = Vector3.new(1, 1, 1)
	burstAnchor.Position = pos
	burstAnchor.Parent = root

	local paperColors = {
		Color3.fromRGB(224, 48, 56),
		Color3.fromRGB(48, 168, 86),
		Color3.fromRGB(248, 206, 68),
		Color3.fromRGB(64, 148, 236),
	}
	local shredCount = (rarity == "Legendary") and 8 or 5
	for i = 1, shredCount do
		local shred = Instance.new("Part")
		shred.Anchored = true
		shred.CanCollide = false
		shred.CastShadow = false
		shred.Size = Vector3.new(1.1, 0.14, 0.85)
		shred.Color = (rarity == "Rare") and Color3.fromRGB(255, 212, 68)
			or (rarity == "Legendary") and Color3.fromRGB(186, 114, 255)
			or paperColors[(i % #paperColors) + 1]
		shred.Material = (rarity ~= "Normal") and Enum.Material.Neon or Enum.Material.SmoothPlastic
		shred.CFrame = CFrame.new(pos) * CFrame.Angles(math.random(), math.random(), math.random())
		shred.Parent = root

		local dir = Vector3.new(math.random(-10, 10), math.random(5, 13), math.random(-10, 10))
		local tw = TweenService:Create(
			shred,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				CFrame = CFrame.new(pos + dir) * CFrame.Angles(math.random(1, 6), math.random(1, 6), math.random(1, 6)),
				Transparency = 1,
			}
		)
		tw:Play()
		Debris:AddItem(shred, 0.5)
	end

	-- 3. Popping 3D Toy miniature!
	local toyPop = Instance.new("Part")
	toyPop.Anchored = true
	toyPop.CanCollide = false
	toyPop.CastShadow = false
	toyPop.Shape = Enum.PartType.Ball
	toyPop.Size = Vector3.new(2.0, 2.0, 2.0)
	toyPop.Color = (rarity == "Rare") and Color3.fromRGB(255, 212, 66)
		or (rarity == "Legendary") and Color3.fromRGB(178, 112, 255)
		or toyColor
	toyPop.Material = (rarity == "Normal") and Enum.Material.SmoothPlastic or Enum.Material.Neon
	toyPop.Position = pos
	toyPop.Parent = root

	TweenService:Create(
		toyPop,
		TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = pos + Vector3.new(0, 6.5, 0), Transparency = 1, Size = Vector3.new(0.4, 0.4, 0.4) }
	):Play()
	Debris:AddItem(toyPop, 0.46)

	-- 4. Floating Crisp Text Popup (for local player or Rare/Legendary!)
	if plr == localPlayer or rarity ~= "Normal" then
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.new(0, 180, 0, 48)
		bb.StudsOffset = Vector3.new(0, 3, 0)
		bb.AlwaysOnTop = true
		bb.Parent = burstAnchor

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.TextScaled = true
		if rarity == "Legendary" then
			lbl.Text = string.format("COSMIC TOY 10x! +%d", amount)
			lbl.TextColor3 = Color3.fromRGB(214, 152, 255)
		elseif rarity == "Rare" then
			lbl.Text = string.format("GOLDEN TOY 3x! +%d", amount)
			lbl.TextColor3 = Color3.fromRGB(255, 224, 86)
		else
			lbl.Text = "+" .. tostring(amount) .. " Unwrapped!"
			lbl.TextColor3 = Color3.fromRGB(255, 248, 224)
		end
		lbl.Parent = bb
		local st = Instance.new("UIStroke", lbl)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		st.Thickness = 2
		st.Color = Color3.fromRGB(32, 18, 12)

		TweenService:Create(bb, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			StudsOffset = Vector3.new(0, 10, 0),
		}):Play()
		TweenService:Create(lbl, TweenInfo.new(0.65), { TextTransparency = 1 }):Play()
	end

	Debris:AddItem(burstAnchor, 0.72)
end

-- Curved 3D Toy Delivery Arc from Player into Giant Toy Chest!
function ToolVisuals.PlayDeliverVFX(data: any)
	local fromPos: Vector3 = data.FromPos or Vector3.new(170, 5, 0)
	local toPos: Vector3 = data.ToPos or (GameConfig.CHEST_POS + Vector3.new(0, 20, 0))
	local count: number = math.clamp(data.ToyCount or 3, 1, 8)
	local cashEarned: number = data.CashEarned or 0
	local plr: Player? = data.Player

	local root = getVfxFolder()

	for i = 1, count do
		task.delay((i - 1) * 0.045, function()
			local tSpec = GameConfig.TOY_TYPES[((i - 1) % #GameConfig.TOY_TYPES) + 1]
			local toy = Instance.new("Part")
			toy.Anchored = true
			toy.CanCollide = false
			toy.CastShadow = false
			toy.Size = Vector3.new(2.2, 2.2, 2.2)
			toy.Color = tSpec.Color
			toy.Material = Enum.Material.SmoothPlastic
			toy.Position = fromPos
			toy.Parent = root

			local startT = os.clock()
			local dur = 0.48
			local arcH = 22 + (i % 3) * 6
			local conn: RBXScriptConnection
			conn = RunService.RenderStepped:Connect(function()
				local u = math.clamp((os.clock() - startT) / dur, 0, 1)
				if not toy.Parent then
					conn:Disconnect()
					return
				end
				local p = fromPos:Lerp(toPos, u) + Vector3.new(0, math.sin(u * math.pi) * arcH, 0)
				toy.CFrame = CFrame.new(p) * CFrame.Angles(u * 6, u * 8, 0)
				if u >= 1 then
					conn:Disconnect()
					toy:Destroy()
				end
			end)
		end)
	end

	-- Floating Cash earned popup above Toy Chest
	if plr == localPlayer and cashEarned > 0 then
		local anchor = Instance.new("Part")
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(1, 1, 1)
		anchor.Position = toPos + Vector3.new(0, 8, 0)
		anchor.Parent = root

		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.new(0, 220, 0, 56)
		bb.AlwaysOnTop = true
		bb.Parent = anchor

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Text = "+$" .. GameConfig.FormatShort(cashEarned)
		lbl.TextColor3 = Color3.fromRGB(110, 255, 138)
		lbl.Font = Enum.Font.FredokaOne
		lbl.TextScaled = true
		lbl.Parent = bb
		local st = Instance.new("UIStroke", lbl)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		st.Thickness = 2.5
		st.Color = Color3.fromRGB(18, 48, 22)

		TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			StudsOffset = Vector3.new(0, 12, 0),
		}):Play()
		TweenService:Create(lbl, TweenInfo.new(0.9), { TextTransparency = 1 }):Play()
		Debris:AddItem(anchor, 1.0)
	end
end

-- Indoor Celebration Fireworks (Milestones 250K/500K/750K/900K & Victory!)
function ToolVisuals.PlayIndoorFireworks(burstCount: number?)
	local root = getVfxFolder()
	local n = burstCount or 7
	local fwColors = {
		Color3.fromRGB(255, 212, 72),
		Color3.fromRGB(255, 86, 92),
		Color3.fromRGB(86, 216, 255),
		Color3.fromRGB(108, 255, 146),
		Color3.fromRGB(218, 126, 255),
	}

	for b = 1, n do
		task.delay((b - 1) * 0.35, function()
			local center = Vector3.new(math.random(-150, 190), math.random(75, 160), math.random(-120, 120))
			local col = fwColors[(b % #fwColors) + 1]
			for s = 1, 14 do
				local spark = Instance.new("Part")
				spark.Anchored = true
				spark.CanCollide = false
				spark.CastShadow = false
				spark.Shape = Enum.PartType.Ball
				spark.Size = Vector3.new(2.2, 2.2, 2.2)
				spark.Color = col
				spark.Material = Enum.Material.Neon
				spark.Position = center
				spark.Parent = root

				local dir = Vector3.new(math.random(-100, 100), math.random(-70, 100), math.random(-100, 100)).Unit * math.random(22, 46)
				TweenService:Create(
					spark,
					TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Position = center + dir, Transparency = 1, Size = Vector3.new(0.3, 0.3, 0.3) }
				):Play()
				Debris:AddItem(spark, 0.9)
			end
		end)
	end
end

-- Golden Aura on Local Player during Christmas Morning Magic Event
function ToolVisuals.SetMagicEventAura(active: boolean)
	magicAuraActive = active
	local char = localPlayer.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	local old = hrp:FindFirstChild("MagicEventAura")
	if old then old:Destroy() end
	if not active then return end

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "MagicEventAura"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 224, 102))
	pe.LightEmission = 0.5
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.8, 1.4)
	pe.Rate = 18
	pe.Speed = NumberRange.new(2, 5)
	pe.SpreadAngle = Vector2.new(35, 35)
	pe.Parent = hrp
end

function ToolVisuals.Init()
	-- Track character spawns and tool tier changes for ALL players
	local function hookPlayer(plr: Player)
		local function refresh()
			local tier = tonumber(plr:GetAttribute("EquippedToolTier")) or 1
			ToolVisuals.AttachToolToCharacter(plr, tier)
			if plr == localPlayer and magicAuraActive then
				ToolVisuals.SetMagicEventAura(true)
			end
		end
		plr:GetAttributeChangedSignal("EquippedToolTier"):Connect(refresh)
		plr:GetAttributeChangedSignal("InLobby"):Connect(refresh)
		plr.CharacterAdded:Connect(function()
			task.delay(0.35, refresh)
		end)
		if plr.Character then
			refresh()
		end
	end

	for _, p in ipairs(Players:GetPlayers()) do
		hookPlayer(p)
	end
	Players.PlayerAdded:Connect(hookPlayer)

	-- R15 AnimationConstraint.Transform safe dual-arm & tool swing animation in PreSimulation (Playbook #7.2 — NEVER write C0/C1!)
	RunService.PreSimulation:Connect(function()
		local now = os.clock()
		for plr, endT in pairs(swingAnimEndTime) do
			if now >= endT then
				swingAnimEndTime[plr] = nil
			else
				local char = plr.Character
				if char then
					local rem = (endT - now) / 0.24
					local tier = tonumber(plr:GetAttribute("EquippedToolTier")) or 1
					local swingAngle = math.sin(rem * math.pi) * math.rad(-62)
					local rightUpper = char:FindFirstChild("RightUpperArm") or char:FindFirstChild("Torso")
					if rightUpper then
						local joint = rightUpper:FindFirstChild("RightShoulder")
						if joint and (joint:IsA("AnimationConstraint") or joint:IsA("Motor6D")) then
							pcall(function()
								(joint :: any).Transform = CFrame.Angles(swingAngle, 0, math.rad(12) * math.sin(rem * math.pi)) * (joint :: any).Transform
							end)
						end
					end
					-- For Bare Hands (Tier 1), animate Left Arm in joyful alternating unwrap motion too!
					if tier == 1 then
						local leftUpper = char:FindFirstChild("LeftUpperArm") or char:FindFirstChild("Torso")
						if leftUpper then
							local lJoint = leftUpper:FindFirstChild("LeftShoulder")
							if lJoint and (lJoint:IsA("AnimationConstraint") or lJoint:IsA("Motor6D")) then
								local oppSwing = math.sin(rem * math.pi) * math.rad(-44)
								pcall(function()
									(lJoint :: any).Transform = CFrame.Angles(oppSwing, 0, math.rad(-10) * math.sin(rem * math.pi)) * (lJoint :: any).Transform
								end)
							end
						end
					end
				end
			end
		end
	end)
end

return ToolVisuals
