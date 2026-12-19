--!strict
-- HUDController v3.0: PEAK Scout Handbook Aesthetic (Navy #122E48 @73%, Cream #DFDBC2, Moss #6B8C52, Amber #E06F00, Gold #FFB726, Cobalt #314BFA)
-- Fonts: FredokaOne (DarumaDropOne vibe) + Montserrat (exact PEAK info font!) with crisp Contextual Outlines & drop-shadows!
-- Zero top-level Workspace:WaitForChild, in-place Shop updates (zero dead-clicks), Role-Typed Ghost Placement!

local ExperienceNotificationService = game:GetService("ExperienceNotificationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local GameConfig = require(Shared:WaitForChild("GameConfig"))
local AudioEngine = require(script.Parent:WaitForChild("AudioEngine"))
local ToolVisuals = require(script.Parent:WaitForChild("ToolVisuals"))
local CinematicController = require(script.Parent:WaitForChild("CinematicController"))
local PlacementController = require(script.Parent:WaitForChild("PlacementController"))

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

AudioEngine.Init()
ToolVisuals.Init()
PlacementController.Init()
CinematicController.Init({
	OnEndingReturn = function()
		Remotes.LobbyAction:FireServer("ReturnToLobby")
	end,
	OnFireworks = function(n: number)
		ToolVisuals.PlayIndoorFireworks(n)
		AudioEngine.PlaySFX("Firework")
	end,
})

-- Authentic PEAK Color Palette (from SettingsColors & Handbook assets!)
local PEAK = {
	Cream        = Color3.fromRGB(223, 219, 194), -- #DFDBC2 primary paper/text
	CreamLight   = Color3.fromRGB(242, 239, 222), -- lighter card surface
	Navy         = Color3.fromRGB(18, 46, 72),    -- #122E48 primary panel & selected ink
	Earth        = Color3.fromRGB(46, 32, 23),    -- #2E2017 warm dark brown
	Sand         = Color3.fromRGB(192, 172, 141), -- #C0AC8D divider/border
	Stone        = Color3.fromRGB(112, 111, 106), -- #706F6A muted/locked
	Moss         = Color3.fromRGB(107, 140, 82),  -- #6B8C52 Wilderness Handbook green
	Cobalt       = Color3.fromRGB(49, 75, 250),   -- #314BFA vibrant blue accent
	Amber        = Color3.fromRGB(224, 111, 0),   -- #E06F00 orange CTA
	OrangeBright = Color3.fromRGB(255, 130, 45),  -- #FF822D
	Rust         = Color3.fromRGB(190, 52, 0),    -- #BE3400 danger/cancel
	Gold         = Color3.fromRGB(255, 183, 38),  -- #FFB726 finish ribbon yellow
	GoldMuted    = Color3.fromRGB(221, 190, 85),  -- #DDBE55
	GoldShadow   = Color3.fromRGB(218, 149, 30),  -- #DA951E
	Outline      = Color3.fromRGB(36, 35, 32),    -- #242320 hand-drawn ink outline
	White        = Color3.fromRGB(255, 255, 255),
}

local state = {
	InLobby = true,
	ServerRole = "HYBRID",
	SlotId = "1",
	Cash = 0,
	ToolTier = 1,
	OwnedTools = { ["1"] = true } :: { [string]: boolean },
	Levels = {} :: { [string]: number },
	FactoryLevels = {} :: { [string]: number },
	PlacedModules = {} :: { [string]: string },
	UnplacedCounts = {} :: { [string]: number },
	FactoryStats = { BeltGPS = 0, TrainGPS = 0, TotalGPS = 0, ValueMult = 1, IsBottlenecked = false, NeedsUnwrapper = false },
	OverdriveRemaining = 0,
	OverdriveCost = GameConfig.OVERDRIVE_BASE_COST,
	CarriedToys = 0,
	CarryCapacity = 10,
	UnwrappedTotal = 0,
	Bay = 1,
	GiftsLeft = GameConfig.TOTAL_GIFTS,
	ElapsedSeconds = 0,
	BoostRemaining = 0,
	MagicActive = false,
	MagicRemaining = 0,
	MysterySpeedRemaining = 0,
	Passes = {} :: { [string]: boolean },
	NotifyOptedIn = false,
	AutoUnwrap = false,
	HoldingUnwrap = false,
	MysteryActive = false,
	MysteryPos = Vector3.zero,
	MysteryExpiresAt = 0,
	MegaCrateActive = false,
	MegaCratePos = Vector3.zero,
	MegaCrateHP = 0,
	MegaCrateMaxHP = 5000,
}

-- ============================================================
-- PEAK HANDBOOK UI BUILDER HELPERS
-- ============================================================
local function addCorner(inst: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = inst
end

local function addStroke(inst: Instance, col: Color3, thick: number, trans: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = col
	s.Thickness = thick
	s.Transparency = trans or 0
	s.Parent = inst
	return s
end

-- PEAK-style panel: 73% opaque Navy (#122E48) with crisp Cream (#DFDBC2) stitched-patch rim & subtle drop shadow!
local function makePeakPanel(parent: Instance, size: UDim2, pos: UDim2, bgColor: Color3?, bgTrans: number?, radius: number?): Frame
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = bgColor or PEAK.Navy
	f.BackgroundTransparency = bgTrans or 0.27 -- exact 73% opacity from PEAK SettingsColors!
	f.BorderSizePixel = 0
	f.Parent = parent
	addCorner(f, radius or 12)
	addStroke(f, PEAK.Cream, 2, 0.15)
	return f
end

local function makeLabel(parent: Instance, props: { [string]: any }, outlineThick: number?): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Montserrat
	lbl.TextColor3 = PEAK.Cream
	lbl.TextSize = 14
	for k, v in pairs(props) do
		(lbl :: any)[k] = v
	end
	lbl.Parent = parent
	if (outlineThick or 0) > 0 then
		local st = Instance.new("UIStroke")
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		st.Thickness = outlineThick :: number
		st.Color = PEAK.Outline
		st.Parent = lbl
	end
	return lbl
end

local function makeBtn(parent: Instance, props: { [string]: any }, radius: number?, withBorder: boolean?): TextButton
	local btn = Instance.new("TextButton")
	btn.Font = Enum.Font.FredokaOne
	btn.TextColor3 = PEAK.White
	btn.TextSize = 15
	btn.AutoButtonColor = true
	btn.BorderSizePixel = 0
	for k, v in pairs(props) do
		(btn :: any)[k] = v
	end
	btn.Parent = parent
	addCorner(btn, radius or 9)
	if withBorder ~= false then
		local st = Instance.new("UIStroke")
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Thickness = 2
		st.Color = PEAK.Outline
		st.Transparency = 0.25
		st.Parent = btn
	end
	return btn
end

-- Root ScreenGui (IgnoreGuiInset = true for sleek topbar alignment)
local oldGui = playerGui:FindFirstChild("UnwrapMainHUD")
if oldGui then oldGui:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "UnwrapMainHUD"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 10
screenGui.Parent = playerGui

-- Toast Notification Pill (PEAK Cream-on-Navy pill below Event ribbon)
local toastLabel = makeLabel(screenGui, {
	Name = "ToastBanner",
	Size = UDim2.new(0, 440, 0, 32),
	Position = UDim2.new(0.5, -220, 0, 86),
	BackgroundColor3 = PEAK.Navy,
	BackgroundTransparency = 0.14,
	Font = Enum.Font.FredokaOne,
	TextSize = 14,
	TextColor3 = PEAK.Cream,
	Text = "",
	Visible = false,
	ZIndex = 30,
}, 1.4)
addCorner(toastLabel, 10)
local toastStroke = addStroke(toastLabel, PEAK.Gold, 2)

local toastSerial = 0
local function showToast(msg: string, kind: string?)
	toastSerial += 1
	local mySerial = toastSerial
	toastLabel.Text = "  " .. msg .. "  "
	toastLabel.Visible = true
	if kind == "Error" then
		toastStroke.Color = PEAK.Rust
		toastLabel.TextColor3 = Color3.fromRGB(255, 200, 190)
	elseif kind == "Warn" then
		toastStroke.Color = PEAK.OrangeBright
		toastLabel.TextColor3 = PEAK.Gold
	elseif kind == "Success" then
		toastStroke.Color = PEAK.Moss
		toastLabel.TextColor3 = Color3.fromRGB(220, 248, 204)
	else
		toastStroke.Color = PEAK.Cream
		toastLabel.TextColor3 = PEAK.Cream
	end
	task.delay(3.4, function()
		if toastSerial == mySerial then toastLabel.Visible = false end
	end)
end

local function promptFriendInvite()
	AudioEngine.PlaySFX("Click")
	task.spawn(function()
		local ok, canSend = pcall(function() return SocialService:CanSendGameInviteAsync(localPlayer) end)
		if ok and canSend then
			local opts = Instance.new("ExperienceInviteOptions")
			opts.LaunchData = "invite_" .. tostring(localPlayer.UserId)
			opts.PromptMessage = "Help unwrap 1,000,000 Christmas Gifts & build our Toy Factory!"
			pcall(function() SocialService:PromptGameInvite(localPlayer, opts) end)
		else
			showToast("Invite friends from the Roblox menu!", "Info")
		end
	end)
end

-- ============================================================
-- 1. LOBBY HUD (PEAK Minimalist Scout Pills — Collapsed Save Slots, No Donate Button!)
-- ============================================================
local lobbyRoot = Instance.new("Frame")
lobbyRoot.Name = "LobbyHUD"
lobbyRoot.Size = UDim2.fromScale(1, 1)
lobbyRoot.BackgroundTransparency = 1
lobbyRoot.Visible = true
lobbyRoot.Parent = screenGui

local inviteBanner = makePeakPanel(lobbyRoot, UDim2.new(0, 390, 0, 48), UDim2.new(0.5, -195, 0, 10), PEAK.Navy, 0.18, 12)
inviteBanner.Visible = false
addStroke(inviteBanner, PEAK.Gold, 2.5)
local inviteTitle = makeLabel(inviteBanner, { Size = UDim2.new(0.68, -12, 1, 0), Position = UDim2.new(0, 12, 0, 0), Font = Enum.Font.FredokaOne, TextSize = 15, TextColor3 = PEAK.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = "INVITE FROM FRIEND" }, 1.4)
local inviteJoinBtn = makeBtn(inviteBanner, { Size = UDim2.new(0.28, 0, 0, 32), Position = UDim2.new(0.70, 0, 0.5, -16), BackgroundColor3 = PEAK.Moss, Text = "JOIN!", TextSize = 15 }, 8)
local pendingInviteCode = ""
inviteJoinBtn.MouseButton1Click:Connect(function()
	if pendingInviteCode ~= "" then AudioEngine.PlaySFX("Click"); Remotes.LobbyAction:FireServer("RejoinRun", pendingInviteCode) end
end)

-- Top-Left Compact Lobby Controls
local slotsToggleBtn = makeBtn(lobbyRoot, {
	Size = UDim2.new(0, 184, 0, 38),
	Position = UDim2.new(0, 16, 0, 62),
	BackgroundColor3 = PEAK.Navy,
	BackgroundTransparency = 0.22,
	TextColor3 = PEAK.Cream,
	Text = "SAVE SLOTS (Slot 1)",
	TextSize = 14,
}, 10)
addStroke(slotsToggleBtn, PEAK.Cream, 2, 0.2)

local quickSoloBtn = makeBtn(lobbyRoot, {
	Size = UDim2.new(0, 184, 0, 38),
	Position = UDim2.new(0, 16, 0, 108),
	BackgroundColor3 = PEAK.Moss,
	TextColor3 = PEAK.White,
	Text = "ENTER LIVING ROOM",
	TextSize = 14,
}, 10)
local activeRejoinCode = ""
quickSoloBtn.MouseButton1Click:Connect(function()
	AudioEngine.PlaySFX("Click")
	if activeRejoinCode ~= "" then Remotes.LobbyAction:FireServer("RejoinRun", activeRejoinCode)
	else Remotes.LobbyAction:FireServer("QuickPlaySolo") end
end)

-- Collapsible PEAK Handbook Save Slots Modal
local slotsPanel = Instance.new("Frame")
slotsPanel.Size = UDim2.new(0, 316, 0, 336)
slotsPanel.Position = UDim2.new(0.5, -158, 0.5, -168)
slotsPanel.BackgroundColor3 = PEAK.Cream
slotsPanel.Visible = false
slotsPanel.ZIndex = 20
slotsPanel.Parent = lobbyRoot
addCorner(slotsPanel, 14)
addStroke(slotsPanel, PEAK.Navy, 3.5)

local slotsHeader = Instance.new("Frame")
slotsHeader.Size = UDim2.new(1, 0, 0, 42)
slotsHeader.BackgroundColor3 = PEAK.Navy
slotsHeader.BorderSizePixel = 0
slotsHeader.Parent = slotsPanel
addCorner(slotsHeader, 11)
makeLabel(slotsHeader, { Size = UDim2.new(0.78, 0, 1, 0), Position = UDim2.new(0, 14, 0, 0), Font = Enum.Font.FredokaOne, TextSize = 18, TextColor3 = PEAK.Cream, TextXAlignment = Enum.TextXAlignment.Left, Text = "SAVE SLOTS" })
local slotsCloseBtn = makeBtn(slotsHeader, { Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(1, -36, 0.5, -14), BackgroundColor3 = PEAK.Rust, Text = "X", TextSize = 14 }, 7)
slotsCloseBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); slotsPanel.Visible = false end)
slotsToggleBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); slotsPanel.Visible = not slotsPanel.Visible end)

local slotCards: { [string]: { Frame: Frame, Stroke: UIStroke, Info: TextLabel, SelectBtn: TextButton } } = {}
for i, sid in ipairs({ "1", "2", "3" }) do
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -24, 0, 82)
	card.Position = UDim2.new(0, 12, 0, 52 + (i - 1) * 90)
	card.BackgroundColor3 = PEAK.CreamLight
	card.Parent = slotsPanel
	addCorner(card, 10)
	local cStroke = addStroke(card, PEAK.Sand, 2)

	makeLabel(card, { Size = UDim2.new(0.5, 0, 0, 20), Position = UDim2.new(0, 10, 0, 6), Font = Enum.Font.FredokaOne, TextSize = 15, TextColor3 = PEAK.Navy, TextXAlignment = Enum.TextXAlignment.Left, Text = "SLOT " .. sid })
	local info = makeLabel(card, { Size = UDim2.new(1, -20, 0, 18), Position = UDim2.new(0, 10, 0, 26), Font = Enum.Font.Montserrat, TextSize = 12, TextColor3 = PEAK.Stone, TextXAlignment = Enum.TextXAlignment.Left, Text = "Empty — Fresh 1,000,000 Run" })

	local selBtn = makeBtn(card, { Size = UDim2.new(0.58, 0, 0, 26), Position = UDim2.new(0, 10, 1, -32), BackgroundColor3 = PEAK.Moss, Text = "SELECTED", TextSize = 13 }, 7)
	selBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); Remotes.LobbyAction:FireServer("SelectSlot", sid) end)

	local clrBtn = makeBtn(card, { Size = UDim2.new(0.30, 0, 0, 26), Position = UDim2.new(0.65, 0, 1, -32), BackgroundColor3 = PEAK.Rust, Text = "CLEAR", TextSize = 12 }, 7)
	clrBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); Remotes.LobbyAction:FireServer("DeleteSlot", sid) end)

	slotCards[sid] = { Frame = card, Stroke = cStroke, Info = info, SelectBtn = selBtn }
end

local rejoinBtn = quickSoloBtn

-- Top-Right Lobby Pill (Invite Friends only — Donate opens via 3D DonationBoard!)
local lobbyInviteBtn = makeBtn(lobbyRoot, {
	Size = UDim2.new(0, 152, 0, 38),
	Position = UDim2.new(1, -168, 0, 62),
	BackgroundColor3 = PEAK.Cobalt,
	TextColor3 = PEAK.White,
	Text = "INVITE FRIENDS",
	TextSize = 14,
}, 10)
lobbyInviteBtn.MouseButton1Click:Connect(promptFriendInvite)

local friendRunsFrame = makePeakPanel(lobbyRoot, UDim2.new(0, 210, 0, 86), UDim2.new(1, -226, 0, 110), PEAK.Navy, 0.22, 10)
friendRunsFrame.Visible = false
local friendRunTitle = makeLabel(friendRunsFrame, { Size = UDim2.new(1, -12, 0, 22), Position = UDim2.new(0, 6, 0, 8), Font = Enum.Font.FredokaOne, TextSize = 13, TextColor3 = PEAK.Gold, Text = "JOIN FRIEND" })
local friendJoinBtn = makeBtn(friendRunsFrame, { Size = UDim2.new(1, -16, 0, 32), Position = UDim2.new(0, 8, 1, -40), BackgroundColor3 = PEAK.Moss, Text = "JOIN", TextSize = 14 }, 8)
local activeFriendCode = ""
friendJoinBtn.MouseButton1Click:Connect(function()
	if activeFriendCode ~= "" then AudioEngine.PlaySFX("Click"); Remotes.LobbyAction:FireServer("RejoinRun", activeFriendCode) end
end)

local gazeboBar = makePeakPanel(lobbyRoot, UDim2.new(0, 390, 0, 56), UDim2.new(0.5, -195, 1, -72), PEAK.Navy, 0.20, 12)
gazeboBar.Visible = false
local gazeboLabel = makeLabel(gazeboBar, { Size = UDim2.new(0.52, -10, 1, 0), Position = UDim2.new(0, 12, 0, 0), Font = Enum.Font.FredokaOne, TextSize = 15, TextColor3 = PEAK.Cream, TextXAlignment = Enum.TextXAlignment.Left, Text = "1P SOLO — 2s" }, 1.2)
local startNowBtn = makeBtn(gazeboBar, { Size = UDim2.new(0.24, 0, 0, 36), Position = UDim2.new(0.53, 0, 0.5, -18), BackgroundColor3 = PEAK.Moss, Text = "START NOW", TextSize = 13 }, 8)
startNowBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); Remotes.LobbyAction:FireServer("StartNow") end)
local leaveGazeboBtn = makeBtn(gazeboBar, { Size = UDim2.new(0.20, 0, 0, 36), Position = UDim2.new(0.78, 0, 0.5, -18), BackgroundColor3 = PEAK.Rust, Text = "LEAVE", TextSize = 13 }, 8)
leaveGazeboBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); Remotes.LobbyAction:FireServer("LeaveGazebo") end)

-- Donations Modal (PEAK Handbook Cream Page — opened ONLY when interacting with 3D DonationBoard!)
local donateModal = Instance.new("Frame")
donateModal.Size = UDim2.new(0, 316, 0, 276)
donateModal.Position = UDim2.new(0.5, -158, 0.5, -138)
donateModal.BackgroundColor3 = PEAK.Cream
donateModal.Visible = false
donateModal.ZIndex = 22
donateModal.Parent = screenGui
addCorner(donateModal, 14)
addStroke(donateModal, PEAK.Navy, 3.5)

local dHead = Instance.new("Frame", donateModal)
dHead.Size = UDim2.new(1, 0, 0, 40)
dHead.BackgroundColor3 = PEAK.Navy
dHead.BorderSizePixel = 0
addCorner(dHead, 11)
makeLabel(dHead, { Size = UDim2.new(0.8, 0, 1, 0), Position = UDim2.new(0, 14, 0, 0), Font = Enum.Font.FredokaOne, TextSize = 17, TextColor3 = PEAK.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = "SUPPORT THE GAME" })
local donateClose = makeBtn(dHead, { Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(1, -36, 0.5, -14), BackgroundColor3 = PEAK.Rust, Text = "X", TextSize = 14 }, 7)
donateClose.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); donateModal.Visible = false end)
for idx, don in ipairs(GameConfig.DONATION_PRODUCTS) do
	local db = makeBtn(donateModal, { Size = UDim2.new(1, -24, 0, 36), Position = UDim2.new(0, 12, 0, 50 + (idx - 1) * 43), BackgroundColor3 = PEAK.Amber, Text = "Donate " .. don.Label .. " (Top 20)", TextSize = 14 }, 8)
	db.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); Remotes.LobbyAction:FireServer("PromptProduct", don.Key) end)
end
Remotes.OpenDonatePrompt.OnClientEvent:Connect(function()
	AudioEngine.PlaySFX("Click")
	donateModal.Visible = true
end)

-- ============================================================
-- 2. GAME HUD (PEAK Minimalist Navy @73% + Cream #DFDBC2 + Gold Finish Ribbon!)
-- ============================================================
local gameRoot = Instance.new("Frame")
gameRoot.Name = "GameHUD"
gameRoot.Size = UDim2.fromScale(1, 1)
gameRoot.BackgroundTransparency = 1
gameRoot.Visible = false
gameRoot.Parent = screenGui

-- TOP-CENTER: Sleek PEAK Finish-Ribbon Counter Pill
local topCounter = makePeakPanel(gameRoot, UDim2.new(0, 316, 0, 44), UDim2.new(0.5, -158, 0, 8), PEAK.Navy, 0.25, 12)
local giftsLeftLabel = makeLabel(topCounter, {
	Size = UDim2.new(1, -16, 0, 22),
	Position = UDim2.new(0, 8, 0, 2),
	Font = Enum.Font.FredokaOne,
	TextSize = 18,
	TextColor3 = PEAK.Cream,
	Text = "1,000,000 GIFTS LEFT",
}, 1.6)

local barBg = Instance.new("Frame")
barBg.Size = UDim2.new(1, -20, 0, 13)
barBg.Position = UDim2.new(0, 10, 0, 26)
barBg.BackgroundColor3 = Color3.fromRGB(10, 24, 38)
barBg.BorderSizePixel = 0
barBg.Parent = topCounter
addCorner(barBg, 6)

local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = PEAK.Gold
barFill.BorderSizePixel = 0
barFill.Parent = barBg
addCorner(barFill, 6)

local barPctLabel = makeLabel(barBg, {
	Size = UDim2.fromScale(1, 1),
	Font = Enum.Font.Montserrat,
	TextSize = 10,
	TextColor3 = PEAK.White,
	Text = "0.00%  •  00:00",
}, 1.1)

-- Event / Overdrive / Mega Crate Ribbon directly under Top Counter
local eventBanner = makeLabel(gameRoot, {
	Size = UDim2.new(0, 340, 0, 24),
	Position = UDim2.new(0.5, -170, 0, 56),
	BackgroundColor3 = PEAK.Amber,
	BackgroundTransparency = 0.08,
	Font = Enum.Font.FredokaOne,
	TextSize = 12,
	TextColor3 = PEAK.White,
	Visible = false,
}, 1.3)
addCorner(eventBanner, 8)
addStroke(eventBanner, PEAK.Cream, 1.5, 0.2)

-- TOP-LEFT: Minimalist PEAK Scout Patch (Cash + Toys Carried Bar + Hint)
local statsCard = makePeakPanel(gameRoot, UDim2.new(0, 206, 0, 88), UDim2.new(0, 14, 0, 62), PEAK.Navy, 0.27, 12)
local cashLabel = makeLabel(statsCard, {
	Size = UDim2.new(1, -18, 0, 26),
	Position = UDim2.new(0, 10, 0, 5),
	Font = Enum.Font.FredokaOne,
	TextSize = 22,
	TextColor3 = PEAK.Gold,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "$0",
}, 1.6)

local carryLabel = makeLabel(statsCard, {
	Size = UDim2.new(1, -18, 0, 15),
	Position = UDim2.new(0, 10, 0, 33),
	Font = Enum.Font.Montserrat,
	TextSize = 11,
	TextColor3 = PEAK.Cream,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "TOYS CARRIED: 0 / 10",
})

local carryBarBg = Instance.new("Frame")
carryBarBg.Size = UDim2.new(1, -20, 0, 8)
carryBarBg.Position = UDim2.new(0, 10, 0, 51)
carryBarBg.BackgroundColor3 = Color3.fromRGB(10, 24, 38)
carryBarBg.BorderSizePixel = 0
carryBarBg.Parent = statsCard
addCorner(carryBarBg, 4)

local carryBarFill = Instance.new("Frame")
carryBarFill.Size = UDim2.fromScale(0, 1)
carryBarFill.BackgroundColor3 = PEAK.White
carryBarFill.BorderSizePixel = 0
carryBarFill.Parent = carryBarBg
addCorner(carryBarFill, 4)
-- PEAK Rainbow Stamina Gradient! (#EFE562 -> #85EE7B -> #8B7AFE -> #ED719C)
local rainbowGrad = Instance.new("UIGradient", carryBarFill)
rainbowGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0.0, Color3.fromRGB(133, 238, 123)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(239, 229, 98)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(255, 130, 45)),
	ColorSequenceKeypoint.new(1.0, Color3.fromRGB(237, 113, 156)),
})

local statusHintLabel = makeLabel(statsCard, {
	Size = UDim2.new(1, -18, 0, 18),
	Position = UDim2.new(0, 10, 0, 64),
	Font = Enum.Font.Montserrat,
	TextSize = 11,
	TextColor3 = PEAK.GoldMuted,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Walk to the Gift Pile to Unwrap!",
})

-- TOP-RIGHT: Minimal PEAK Handbook Menu + Invite + Squad Strip (NO duplicate Workshop button!)
local topRightBtns = Instance.new("Frame")
topRightBtns.Size = UDim2.new(0, 174, 0, 32)
topRightBtns.Position = UDim2.new(1, -188, 0, 62)
topRightBtns.BackgroundTransparency = 1
topRightBtns.Parent = gameRoot

local settingsBtn = makeBtn(topRightBtns, { Size = UDim2.new(0, 84, 1, 0), Position = UDim2.new(0, 0, 0, 0), BackgroundColor3 = PEAK.Navy, BackgroundTransparency = 0.22, TextColor3 = PEAK.Cream, Text = "MENU", TextSize = 13 }, 9)
addStroke(settingsBtn, PEAK.Cream, 1.8, 0.25)
local gameInviteBtn = makeBtn(topRightBtns, { Size = UDim2.new(0, 84, 1, 0), Position = UDim2.new(0, 90, 0, 0), BackgroundColor3 = PEAK.Cobalt, TextColor3 = PEAK.White, Text = "INVITE", TextSize = 13 }, 9)
gameInviteBtn.MouseButton1Click:Connect(promptFriendInvite)

local teamBoard = makePeakPanel(gameRoot, UDim2.new(0, 174, 0, 98), UDim2.new(1, -188, 0, 100), PEAK.Navy, 0.27, 11)
makeLabel(teamBoard, { Size = UDim2.new(1, -12, 0, 18), Position = UDim2.new(0, 8, 0, 4), Font = Enum.Font.FredokaOne, TextSize = 12, TextColor3 = PEAK.GoldMuted, TextXAlignment = Enum.TextXAlignment.Left, Text = "SQUAD" })
local teamRows: { { Row: Frame, Dot: Frame, Label: TextLabel } } = {}
for i = 1, 4 do
	local r = Instance.new("Frame")
	r.Size = UDim2.new(1, -12, 0, 17)
	r.Position = UDim2.new(0, 6, 0, 23 + (i - 1) * 18)
	r.BackgroundTransparency = 1
	r.Visible = false
	r.Parent = teamBoard
	local dot = Instance.new("Frame")
	dot.Size = UDim2.new(0, 8, 0, 8)
	dot.Position = UDim2.new(0, 2, 0.5, -4)
	dot.BorderSizePixel = 0
	dot.Parent = r
	addCorner(dot, 4)
	local lbl = makeLabel(r, { Size = UDim2.new(1, -16, 1, 0), Position = UDim2.new(0, 14, 0, 0), Font = Enum.Font.Montserrat, TextSize = 11, TextColor3 = PEAK.Cream, TextXAlignment = Enum.TextXAlignment.Left })
	teamRows[i] = { Row = r, Dot = dot, Label = lbl }
end

-- BOTTOM-CENTER: Sleek PEAK Tool, Unwrap, Auto & Clearly Labeled Teleport Dock!
local bottomDock = makePeakPanel(gameRoot, UDim2.new(0, 494, 0, 62), UDim2.new(0.5, -247, 1, -72), PEAK.Navy, 0.24, 14)

local equippedToolLabel = makeLabel(bottomDock, { Size = UDim2.new(0, 130, 0, 22), Position = UDim2.new(0, 12, 0, 10), Font = Enum.Font.FredokaOne, TextSize = 15, TextColor3 = PEAK.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = "Bare Hands" }, 1.4)
local equippedToolSub = makeLabel(bottomDock, { Size = UDim2.new(0, 130, 0, 15), Position = UDim2.new(0, 12, 0, 34), Font = Enum.Font.Montserrat, TextSize = 11, TextColor3 = PEAK.Cream, TextXAlignment = Enum.TextXAlignment.Left, Text = "Tier 1/7  •  1.0x" })

local unwrapBtn = makeBtn(bottomDock, { Size = UDim2.new(0, 106, 0, 42), Position = UDim2.new(0, 146, 0.5, -21), BackgroundColor3 = PEAK.Amber, Text = "UNWRAP!", TextSize = 16 }, 10)
unwrapBtn.MouseButton1Down:Connect(function() state.HoldingUnwrap = true end)
unwrapBtn.MouseButton1Up:Connect(function() state.HoldingUnwrap = false end)
unwrapBtn.MouseLeave:Connect(function() state.HoldingUnwrap = false end)

local autoBtn = makeBtn(bottomDock, { Size = UDim2.new(0, 62, 0, 42), Position = UDim2.new(0, 258, 0.5, -21), BackgroundColor3 = PEAK.Earth, TextColor3 = PEAK.Cream, Text = "AUTO\nOFF", TextSize = 12 }, 9)
autoBtn.MouseButton1Click:Connect(function()
	AudioEngine.PlaySFX("Click")
	state.AutoUnwrap = not state.AutoUnwrap
	autoBtn.Text = state.AutoUnwrap and "AUTO\nON" or "AUTO\nOFF"
	autoBtn.BackgroundColor3 = state.AutoUnwrap and PEAK.Moss or PEAK.Earth
end)

-- Clearly Labeled Quick Teleport Patch
local tpBox = Instance.new("Frame")
tpBox.Size = UDim2.new(0, 160, 0, 50)
tpBox.Position = UDim2.new(0, 326, 0.5, -25)
tpBox.BackgroundColor3 = PEAK.Earth
tpBox.BackgroundTransparency = 0.25
tpBox.Parent = bottomDock
addCorner(tpBox, 9)
addStroke(tpBox, PEAK.Sand, 1.2, 0.4)

makeLabel(tpBox, { Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 0, 2), Font = Enum.Font.Montserrat, TextSize = 9, TextColor3 = PEAK.GoldMuted, Text = "QUICK TELEPORT" })

local function warpTo(pos: Vector3, lookAt: Vector3)
	AudioEngine.PlaySFX("Click")
	local char = localPlayer.Character
	if char then char:PivotTo(CFrame.lookAt(pos, lookAt)) end
end
local tpTree  = makeBtn(tpBox, { Size = UDim2.new(0, 73, 0, 16), Position = UDim2.new(0, 5, 0, 15), BackgroundColor3 = PEAK.Moss, Text = ">> TREE", TextSize = 10 }, 5, false)
local tpChest = makeBtn(tpBox, { Size = UDim2.new(0, 73, 0, 16), Position = UDim2.new(0, 82, 0, 15), BackgroundColor3 = PEAK.GoldShadow, Text = ">> CHEST", TextSize = 10 }, 5, false)
local tpBench = makeBtn(tpBox, { Size = UDim2.new(0, 73, 0, 16), Position = UDim2.new(0, 5, 0, 32), BackgroundColor3 = PEAK.Cobalt, Text = ">> BENCH", TextSize = 10 }, 5, false)
local tpFact  = makeBtn(tpBox, { Size = UDim2.new(0, 73, 0, 16), Position = UDim2.new(0, 82, 0, 32), BackgroundColor3 = PEAK.Amber, Text = ">> BELT", TextSize = 10 }, 5, false)

tpTree.MouseButton1Click:Connect(function() warpTo(Vector3.new(0, 4, 124), GameConfig.TREE_CENTER) end)
tpChest.MouseButton1Click:Connect(function() warpTo(GameConfig.DELIVERY_PAD_POS + Vector3.new(0, 2, 0), GameConfig.CHEST_POS) end)
tpBench.MouseButton1Click:Connect(function() warpTo(GameConfig.WORKBENCH_PAD_POS + Vector3.new(0, 2, 0), GameConfig.WORKBENCH_POS) end)
tpFact.MouseButton1Click:Connect(function() warpTo(Vector3.new(0, 4, 212), Vector3.new(20, 4, 145)) end)

-- ============================================================
-- 3. PEAK WILDERNESS-HANDBOOK STYLE WORKSHOP MODAL!
-- Warm Cream Paper (#DFDBC2), Deep Navy (#122E48) Header & Inverted Tabs, Moss Green (#6B8C52) Cover Rim!
-- ============================================================
local shopModal = Instance.new("Frame")
shopModal.Name = "ShopModal"
shopModal.Size = UDim2.new(0, 580, 0, 396)
shopModal.Position = UDim2.new(0.5, -290, 0.5, -212)
shopModal.BackgroundColor3 = PEAK.Cream -- Authentic PEAK Handbook Paper!
shopModal.Visible = false
shopModal.ZIndex = 18
shopModal.Parent = screenGui
addCorner(shopModal, 16)
addStroke(shopModal, PEAK.Moss, 4.5) -- PEAK Wilderness Handbook Moss Cover Border!

local shopHeader = Instance.new("Frame")
shopHeader.Size = UDim2.new(1, 0, 0, 46)
shopHeader.BackgroundColor3 = PEAK.Navy
shopHeader.BorderSizePixel = 0
shopHeader.Parent = shopModal
addCorner(shopHeader, 13)

makeLabel(shopHeader, { Size = UDim2.new(0.76, 0, 1, 0), Position = UDim2.new(0, 18, 0, 0), Font = Enum.Font.FredokaOne, TextSize = 20, TextColor3 = PEAK.Cream, TextXAlignment = Enum.TextXAlignment.Left, Text = "SANTA'S WORKSHOP HANDBOOK" })
local shopCloseBtn = makeBtn(shopHeader, { Size = UDim2.new(0, 32, 0, 32), Position = UDim2.new(1, -40, 0.5, -16), BackgroundColor3 = PEAK.Rust, Text = "X", TextSize = 15 }, 8)
shopCloseBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); shopModal.Visible = false end)

-- PEAK Inverted Tabs (Selected = Cream bg + Navy ink, Unselected = Navy bg + Cream ink!)
local tabNames = { "FACTORY", "TOOLS", "SKILLS", "BOOSTS" }
local tabButtons: { [string]: TextButton } = {}
local tabPages: { [string]: ScrollingFrame } = {}
local activeTab = "FACTORY"

local function selectTab(name: string)
	activeTab = name
	for tName, btn in pairs(tabButtons) do
		local isSel = (tName == name)
		btn.BackgroundColor3 = isSel and PEAK.CreamLight or PEAK.Navy
		btn.TextColor3 = isSel and PEAK.Navy or PEAK.Cream
		tabPages[tName].Visible = isSel
	end
end

for idx, tName in ipairs(tabNames) do
	local tb = makeBtn(shopModal, {
		Size = UDim2.new(0, 132, 0, 32),
		Position = UDim2.new(0, 14 + (idx - 1) * 140, 0, 54),
		BackgroundColor3 = PEAK.Navy,
		TextColor3 = PEAK.Cream,
		Text = tName,
		TextSize = 14,
	}, 8)
	tb.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); selectTab(tName) end)
	tabButtons[tName] = tb

	local sf = Instance.new("ScrollingFrame")
	sf.Name = "Page_" .. tName
	sf.Size = UDim2.new(1, -24, 1, -102)
	sf.Position = UDim2.new(0, 12, 0, 94)
	sf.BackgroundTransparency = 1
	sf.ScrollBarThickness = 5
	sf.ScrollBarImageColor3 = PEAK.Navy
	sf.CanvasSize = UDim2.new(0, 0, 0, 0)
	sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sf.Visible = (tName == activeTab)
	sf.Parent = shopModal
	local lay = Instance.new("UIListLayout", sf)
	lay.Padding = UDim.new(0, 8)
	tabPages[tName] = sf
end

local function makeHandbookRow(parent: Instance, height: number?): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -10, 0, height or 62)
	row.BackgroundColor3 = PEAK.CreamLight
	row.Parent = parent
	addCorner(row, 10)
	addStroke(row, PEAK.Sand, 1.8)
	return row
end

-- === TAB 1: SHARED CO-OP FACTORY + STAGE BADGES + OVERDRIVE ===
local factoryBanner = makeHandbookRow(tabPages.FACTORY, 50)
factoryBanner.BackgroundColor3 = PEAK.Navy
local factoryStatusLabel = makeLabel(factoryBanner, {
	Size = UDim2.new(0.60, 0, 1, -6),
	Position = UDim2.new(0, 12, 0, 3),
	Font = Enum.Font.Montserrat,
	TextSize = 12,
	TextColor3 = PEAK.Cream,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
	Text = "Shared Living Room Factory: Build Wooden Conveyor Belt first!",
})
local overdriveBtn = makeBtn(factoryBanner, {
	Size = UDim2.new(0.36, 0, 0, 34),
	Position = UDim2.new(0.62, 0, 0.5, -17),
	BackgroundColor3 = PEAK.Amber,
	Text = "OVERDRIVE ($2.5K)",
	TextSize = 12,
}, 8)
overdriveBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Purchase"); Remotes.FactoryOverdriveRequest:FireServer() end)

local factoryRowRefs: { [string]: { Title: TextLabel, BuyBtn: TextButton, MoveBtn: TextButton? } } = {}
local isPlaceableKey = { ElfWorkbenches = true, RibbonSlicer = true, GoldenPolisher = true, StarlightArch = true }

local function beginGhostPlacement(key: string, moveMode: boolean)
	shopModal.Visible = false
	PlacementController.UpdatePlacedMap(state.PlacedModules)
	local char = localPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp and (hrp.Position - Vector3.new(20, 4, 160)).Magnitude > 140 then
		char:PivotTo(CFrame.lookAt(Vector3.new(0, 4, 212), Vector3.new(20, 4, 145)))
	end
	PlacementController.Start(key, moveMode)
end

for _, key in ipairs(GameConfig.FACTORY_ORDER) do
	local cfg = GameConfig.FACTORY_MODULES[key]
	local row = makeHandbookRow(tabPages.FACTORY, cfg.StageTag and 78 or 64)

	-- Optional crisp Stage Patch Badge so the 4-stage pipeline is self-explanatory!
	local titleY = 6
	if cfg.StageTag then
		local badge = makeLabel(row, {
			Size = UDim2.new(0, 148, 0, 15),
			Position = UDim2.new(0, 10, 0, 5),
			BackgroundColor3 = PEAK.Navy,
			BackgroundTransparency = 0.05,
			Font = Enum.Font.Montserrat,
			TextSize = 9,
			TextColor3 = PEAK.Gold,
			Text = " " .. cfg.StageTag .. " ",
		})
		addCorner(badge, 5)
		titleY = 22
	end

	local tLbl = makeLabel(row, { Size = UDim2.new(0.58, 0, 0, 20), Position = UDim2.new(0, 10, 0, titleY), Font = Enum.Font.FredokaOne, TextSize = 15, TextColor3 = PEAK.Navy, TextXAlignment = Enum.TextXAlignment.Left, Text = cfg.Name .. " (0/" .. cfg.MaxLevel .. ")" })
	makeLabel(row, { Size = UDim2.new(0.58, 0, 0, 30), Position = UDim2.new(0, 10, 0, titleY + 20), Font = Enum.Font.Montserrat, TextSize = 10, TextColor3 = PEAK.Stone, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, Text = cfg.Desc })

	local moveBtn: TextButton? = nil
	if isPlaceableKey[key] then
		moveBtn = makeBtn(row, { Size = UDim2.new(0.11, 0, 0, 38), Position = UDim2.new(0.59, 0, 0.5, -19), BackgroundColor3 = PEAK.Cobalt, Text = "MOVE", TextSize = 11, Visible = false }, 8)
		moveBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); beginGhostPlacement(key, true) end)
	end

	local buyBtn = makeBtn(row, { Size = UDim2.new(0.27, 0, 0, 38), Position = UDim2.new(0.71, 0, 0.5, -19), BackgroundColor3 = PEAK.Moss, Text = "$350", TextSize = 13 }, 8)
	buyBtn.MouseButton1Click:Connect(function()
		local unplaced = state.UnplacedCounts[key] or 0
		if isPlaceableKey[key] and unplaced > 0 then
			AudioEngine.PlaySFX("Click")
			beginGhostPlacement(key, false)
			return
		end
		AudioEngine.PlaySFX("Purchase")
		local cur = state.FactoryLevels[key] or 0
		local cost = GameConfig.GetFactoryCost(key, cur)
		local beltOk = (not cfg.RequiresBelt) or ((state.FactoryLevels.ConveyorBelt or 0) > 0)
		local willNeedPlace = isPlaceableKey[key] and (key == "ElfWorkbenches" or cur == 0)
		Remotes.BuyFactoryRequest:FireServer(key)
		if willNeedPlace and beltOk and state.Cash >= cost and cur < cfg.MaxLevel then
			task.delay(0.22, function() beginGhostPlacement(key, false) end)
		end
	end)
	factoryRowRefs[key] = { Title = tLbl, BuyBtn = buyBtn, MoveBtn = moveBtn }
end

-- === TAB 2: 7 SEQUENTIAL UNWRAP TOOLS ===
local toolRowRefs: { [number]: { BuyBtn: TextButton } } = {}
for tier, cfg in ipairs(GameConfig.TOOLS) do
	local row = makeHandbookRow(tabPages.TOOLS, 58)
	makeLabel(row, { Size = UDim2.new(0.66, 0, 0, 22), Position = UDim2.new(0, 10, 0, 6), Font = Enum.Font.FredokaOne, TextSize = 15, TextColor3 = PEAK.Navy, TextXAlignment = Enum.TextXAlignment.Left, Text = string.format("%d. %s  (%.1fx Power)", tier, cfg.Name, cfg.Power) })
	makeLabel(row, { Size = UDim2.new(0.66, 0, 0, 24), Position = UDim2.new(0, 10, 0, 28), Font = Enum.Font.Montserrat, TextSize = 11, TextColor3 = PEAK.Stone, TextXAlignment = Enum.TextXAlignment.Left, Text = cfg.Desc })
	local buyBtn = makeBtn(row, { Size = UDim2.new(0.29, 0, 0, 36), Position = UDim2.new(0.69, 0, 0.5, -18), BackgroundColor3 = PEAK.Moss, Text = "FREE", TextSize = 14 }, 8)
	buyBtn.MouseButton1Click:Connect(function()
		AudioEngine.PlaySFX("Purchase")
		if state.OwnedTools[tostring(tier)] then Remotes.EquipToolRequest:FireServer(tier)
		else Remotes.BuyToolRequest:FireServer(tier) end
	end)
	toolRowRefs[tier] = { BuyBtn = buyBtn }
end

-- === TAB 3: 5 PERSONAL SKILLS ===
local upgradeRowRefs: { [string]: { Title: TextLabel, BuyBtn: TextButton } } = {}
for _, key in ipairs(GameConfig.PERSONAL_ORDER) do
	local cfg = GameConfig.UPGRADES[key]
	local row = makeHandbookRow(tabPages.SKILLS, 58)
	local tLbl = makeLabel(row, { Size = UDim2.new(0.66, 0, 0, 22), Position = UDim2.new(0, 10, 0, 6), Font = Enum.Font.FredokaOne, TextSize = 15, TextColor3 = PEAK.Navy, TextXAlignment = Enum.TextXAlignment.Left, Text = cfg.Name .. " (0/" .. cfg.MaxLevel .. ")" })
	makeLabel(row, { Size = UDim2.new(0.66, 0, 0, 24), Position = UDim2.new(0, 10, 0, 28), Font = Enum.Font.Montserrat, TextSize = 11, TextColor3 = PEAK.Stone, TextXAlignment = Enum.TextXAlignment.Left, Text = cfg.Desc })
	local buyBtn = makeBtn(row, { Size = UDim2.new(0.29, 0, 0, 36), Position = UDim2.new(0.69, 0, 0.5, -18), BackgroundColor3 = PEAK.Moss, Text = "$50", TextSize = 14 }, 8)
	buyBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Purchase"); Remotes.BuyUpgradeRequest:FireServer(key) end)
	upgradeRowRefs[key] = { Title = tLbl, BuyBtn = buyBtn }
end

-- === TAB 4: GAMEPASSES & DEV PRODUCTS ===
local passRowRefs: { [string]: TextButton } = {}
for key, gp in pairs(GameConfig.GAMEPASSES) do
	local row = makeHandbookRow(tabPages.BOOSTS, 58)
	makeLabel(row, { Size = UDim2.new(0.66, 0, 0, 22), Position = UDim2.new(0, 10, 0, 6), Font = Enum.Font.FredokaOne, TextSize = 15, TextColor3 = PEAK.Amber, TextXAlignment = Enum.TextXAlignment.Left, Text = "[PASS] " .. gp.Name })
	makeLabel(row, { Size = UDim2.new(0.66, 0, 0, 24), Position = UDim2.new(0, 10, 0, 28), Font = Enum.Font.Montserrat, TextSize = 11, TextColor3 = PEAK.Stone, TextXAlignment = Enum.TextXAlignment.Left, Text = gp.Desc })
	local pb = makeBtn(row, { Size = UDim2.new(0.29, 0, 0, 36), Position = UDim2.new(0.69, 0, 0.5, -18), BackgroundColor3 = PEAK.GoldShadow, Text = tostring(gp.Price) .. " R$", TextSize = 14 }, 8)
	pb.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); Remotes.LobbyAction:FireServer("PromptGamePass", key) end)
	passRowRefs[key] = pb
end
for key, prod in pairs(GameConfig.DEV_PRODUCTS) do
	local row = makeHandbookRow(tabPages.BOOSTS, 58)
	makeLabel(row, { Size = UDim2.new(0.66, 0, 0, 22), Position = UDim2.new(0, 10, 0, 6), Font = Enum.Font.FredokaOne, TextSize = 15, TextColor3 = PEAK.Cobalt, TextXAlignment = Enum.TextXAlignment.Left, Text = "[BOOST] " .. prod.Name })
	makeLabel(row, { Size = UDim2.new(0.66, 0, 0, 24), Position = UDim2.new(0, 10, 0, 28), Font = Enum.Font.Montserrat, TextSize = 11, TextColor3 = PEAK.Stone, TextXAlignment = Enum.TextXAlignment.Left, Text = prod.Desc })
	local pb = makeBtn(row, { Size = UDim2.new(0.29, 0, 0, 36), Position = UDim2.new(0.69, 0, 0.5, -18), BackgroundColor3 = PEAK.Cobalt, Text = tostring(prod.Price) .. " R$", TextSize = 14 }, 8)
	pb.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); Remotes.LobbyAction:FireServer("PromptProduct", key) end)
end
selectTab("FACTORY")

-- IN-PLACE SHOP UPDATES (Playbook #7.4 — Zero dead-clicks!)
local function updateShopAffordabilityInPlace()
	local fStats = state.FactoryStats
	local beltLv = state.FactoryLevels.ConveyorBelt or 0
	if beltLv <= 0 and (state.FactoryLevels.ToyTrain or 0) <= 0 then
		factoryStatusLabel.Text = "Step 1: Build Wooden Conveyor Belt -> Place Elves in Stage 2!"
	elseif fStats.NeedsUnwrapper then
		factoryStatusLabel.Text = "Belt active! Buy & place an Elf Workbench in Stage 2 (Sockets 3-8)!"
	else
		factoryStatusLabel.Text = string.format("Pipeline: Slicer -> Elves -> Polisher -> Starlight  |  %.1fx Value", fStats.ValueMult)
	end

	if state.OverdriveRemaining > 0 then
		overdriveBtn.Text = string.format("TURBO 2.5x (%ds)", state.OverdriveRemaining)
		overdriveBtn.BackgroundColor3 = PEAK.Moss
	else
		overdriveBtn.Text = "OVERDRIVE ($" .. GameConfig.FormatShort(state.OverdriveCost) .. ")"
		local canOver = (beltLv > 0 or (state.FactoryLevels.ToyTrain or 0) > 0) and (state.Cash >= state.OverdriveCost)
		overdriveBtn.BackgroundColor3 = canOver and PEAK.Amber or PEAK.Stone
	end

	for _, key in ipairs(GameConfig.FACTORY_ORDER) do
		local cfg = GameConfig.FACTORY_MODULES[key]
		local ref = factoryRowRefs[key]
		local cur = state.FactoryLevels[key] or 0
		local unplaced = state.UnplacedCounts[key] or 0
		if key == "ConveyorBelt" and cur > 0 and cfg.TierNames then
			ref.Title.Text = string.format("%s — %s (%d/%d)", cfg.Name, cfg.TierNames[cur] or "", cur, cfg.MaxLevel)
		else
			ref.Title.Text = string.format("%s (Lv.%d/%d)", cfg.Name, cur, cfg.MaxLevel)
		end

		if ref.MoveBtn then
			local hasPlaced = false
			for _, mk in pairs(state.PlacedModules) do
				if mk == key then hasPlaced = true; break end
			end
			-- Move button useful for multi-socket zones (Slicer 1-2, Elves 3-8)
			ref.MoveBtn.Visible = hasPlaced and (key == "ElfWorkbenches" or key == "RibbonSlicer")
		end

		if unplaced > 0 then
			ref.BuyBtn.Text = "PLACE (" .. tostring(unplaced) .. ")"
			ref.BuyBtn.BackgroundColor3 = PEAK.Amber
		elseif cur >= cfg.MaxLevel then
			ref.BuyBtn.Text = "MAXED"
			ref.BuyBtn.BackgroundColor3 = PEAK.GoldShadow
		elseif cfg.RequiresBelt and beltLv <= 0 then
			ref.BuyBtn.Text = "NEEDS BELT"
			ref.BuyBtn.BackgroundColor3 = PEAK.Stone
		else
			local cost = GameConfig.GetFactoryCost(key, cur)
			local verb = (isPlaceableKey[key] and (key == "ElfWorkbenches" or cur == 0)) and "PLACE $" or (cur == 0 and "BUILD $" or "UPG $")
			ref.BuyBtn.Text = verb .. GameConfig.FormatShort(cost)
			ref.BuyBtn.BackgroundColor3 = (state.Cash >= cost) and PEAK.Moss or PEAK.Stone
		end
	end

	for tier, cfg in ipairs(GameConfig.TOOLS) do
		local ref = toolRowRefs[tier]
		local owned = state.OwnedTools[tostring(tier)] == true
		local prevOwned = (tier == 1) or (state.OwnedTools[tostring(tier - 1)] == true)
		if owned then
			ref.BuyBtn.Text = (state.ToolTier == tier) and "EQUIPPED" or "EQUIP"
			ref.BuyBtn.BackgroundColor3 = (state.ToolTier == tier) and PEAK.Cobalt or PEAK.Moss
		elseif not prevOwned then
			ref.BuyBtn.Text = "LOCKED"
			ref.BuyBtn.BackgroundColor3 = PEAK.Stone
		elseif state.Cash >= cfg.Cost then
			ref.BuyBtn.Text = "BUY $" .. GameConfig.FormatShort(cfg.Cost)
			ref.BuyBtn.BackgroundColor3 = PEAK.Moss
		else
			ref.BuyBtn.Text = "$" .. GameConfig.FormatShort(cfg.Cost)
			ref.BuyBtn.BackgroundColor3 = PEAK.Stone
		end
	end

	for key, ref in pairs(upgradeRowRefs) do
		local cfg = GameConfig.UPGRADES[key]
		local cur = state.Levels[key] or 0
		ref.Title.Text = string.format("%s (Lv.%d/%d)", cfg.Name, cur, cfg.MaxLevel)
		if cur >= cfg.MaxLevel then
			ref.BuyBtn.Text = "MAXED"
			ref.BuyBtn.BackgroundColor3 = PEAK.GoldShadow
		else
			local cost = GameConfig.GetUpgradeCost(key, cur)
			ref.BuyBtn.Text = "$" .. GameConfig.FormatShort(cost)
			ref.BuyBtn.BackgroundColor3 = (state.Cash >= cost) and PEAK.Moss or PEAK.Stone
		end
	end

	for key, btn in pairs(passRowRefs) do
		if state.Passes[key] then
			btn.Text = "OWNED"
			btn.BackgroundColor3 = PEAK.Moss
		else
			btn.Text = tostring(GameConfig.GAMEPASSES[key].Price) .. " R$"
			btn.BackgroundColor3 = PEAK.GoldShadow
		end
	end
end

-- ============================================================
-- 4. PEAK SETTINGS & CODES MODAL (Navy & Cream)
-- ============================================================
local settingsModal = Instance.new("Frame")
settingsModal.Size = UDim2.new(0, 384, 0, 372)
settingsModal.Position = UDim2.new(0.5, -192, 0.5, -186)
settingsModal.BackgroundColor3 = PEAK.Cream
settingsModal.Visible = false
settingsModal.ZIndex = 20
settingsModal.Parent = screenGui
addCorner(settingsModal, 14)
addStroke(settingsModal, PEAK.Navy, 3.5)

local setHead = Instance.new("Frame", settingsModal)
setHead.Size = UDim2.new(1, 0, 0, 42)
setHead.BackgroundColor3 = PEAK.Navy
setHead.BorderSizePixel = 0
addCorner(setHead, 11)
makeLabel(setHead, { Size = UDim2.new(0.75, 0, 1, 0), Position = UDim2.new(0, 14, 0, 0), Font = Enum.Font.FredokaOne, TextSize = 18, TextColor3 = PEAK.Cream, TextXAlignment = Enum.TextXAlignment.Left, Text = "SETTINGS & CODES" })
local setClose = makeBtn(setHead, { Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(1, -36, 0.5, -14), BackgroundColor3 = PEAK.Rust, Text = "X", TextSize = 14 }, 7)
setClose.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); settingsModal.Visible = false end)
settingsBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); settingsModal.Visible = not settingsModal.Visible end)

local calmBtn = makeBtn(settingsModal, { Size = UDim2.new(1, -28, 0, 34), Position = UDim2.new(0, 14, 0, 52), BackgroundColor3 = PEAK.Navy, TextColor3 = PEAK.Cream, Text = "CALM SFX MODE: OFF", TextSize = 14 }, 8)
calmBtn.MouseButton1Click:Connect(function()
	AudioEngine.SetCalmSFX(not AudioEngine.CalmSFX)
	calmBtn.Text = AudioEngine.CalmSFX and "CALM SFX MODE: ON" or "CALM SFX MODE: OFF"
	calmBtn.BackgroundColor3 = AudioEngine.CalmSFX and PEAK.Moss or PEAK.Navy
end)

local musicOn, sfxOn = true, true
local musicBtn = makeBtn(settingsModal, { Size = UDim2.new(0.45, 0, 0, 32), Position = UDim2.new(0, 14, 0, 94), BackgroundColor3 = PEAK.Cobalt, Text = "MUSIC: ON", TextSize = 13 }, 8)
musicBtn.MouseButton1Click:Connect(function() musicOn = not musicOn; AudioEngine.SetMusicVolume(musicOn and 0.35 or 0); musicBtn.Text = musicOn and "MUSIC: ON" or "MUSIC: OFF" end)
local sfxBtn = makeBtn(settingsModal, { Size = UDim2.new(0.45, 0, 0, 32), Position = UDim2.new(0.51, 0, 0, 94), BackgroundColor3 = PEAK.Cobalt, Text = "SFX: ON", TextSize = 13 }, 8)
sfxBtn.MouseButton1Click:Connect(function() sfxOn = not sfxOn; AudioEngine.SetSfxVolume(sfxOn and 0.70 or 0); sfxBtn.Text = sfxOn and "SFX: ON" or "SFX: OFF" end)

local codeBox = Instance.new("TextBox")
codeBox.Size = UDim2.new(0.62, 0, 0, 34)
codeBox.Position = UDim2.new(0, 14, 0, 138)
codeBox.BackgroundColor3 = PEAK.CreamLight
codeBox.PlaceholderText = "Promo Code (e.g. MERRY2026)"
codeBox.PlaceholderColor3 = PEAK.Stone
codeBox.Text = ""
codeBox.TextColor3 = PEAK.Navy
codeBox.Font = Enum.Font.Montserrat
codeBox.TextSize = 13
codeBox.ClearTextOnFocus = false
codeBox.Parent = settingsModal
addCorner(codeBox, 8)
addStroke(codeBox, PEAK.Sand, 1.8)
local redeemBtn = makeBtn(settingsModal, { Size = UDim2.new(0.28, 0, 0, 34), Position = UDim2.new(0.68, 0, 0, 138), BackgroundColor3 = PEAK.Moss, Text = "REDEEM", TextSize = 13 }, 8)
redeemBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); if codeBox.Text ~= "" then Remotes.LobbyAction:FireServer("RedeemCode", codeBox.Text); codeBox.Text = "" end end)

local notifyBtn = makeBtn(settingsModal, { Size = UDim2.new(1, -28, 0, 36), Position = UDim2.new(0, 14, 0, 182), BackgroundColor3 = PEAK.Amber, Text = "ENABLE NOTIFICATIONS (+2 CARRY CAP!)", TextSize = 13 }, 8)
notifyBtn.MouseButton1Click:Connect(function()
	AudioEngine.PlaySFX("Click")
	if state.NotifyOptedIn then showToast("+2 Carry Capacity already unlocked!", "Info"); return end
	task.spawn(function()
		local ok, canPrompt = pcall(function() return ExperienceNotificationService:CanPromptOptInAsync() end)
		if ok and canPrompt then pcall(function() ExperienceNotificationService:PromptOptIn() end) end
		Remotes.LobbyAction:FireServer("ConfirmNotifyOptIn")
	end)
end)

local saveNowBtn = makeBtn(settingsModal, { Size = UDim2.new(0.45, 0, 0, 36), Position = UDim2.new(0, 14, 0, 228), BackgroundColor3 = PEAK.Moss, Text = "SAVE NOW", TextSize = 14 }, 8)
saveNowBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Purchase"); Remotes.LobbyAction:FireServer("SaveNow") end)
local replayIntroBtn = makeBtn(settingsModal, { Size = UDim2.new(0.45, 0, 0, 36), Position = UDim2.new(0.51, 0, 0, 228), BackgroundColor3 = PEAK.Navy, TextColor3 = PEAK.Cream, Text = "REPLAY INTRO", TextSize = 13 }, 8)
replayIntroBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); settingsModal.Visible = false; Remotes.LobbyAction:FireServer("ReplayIntro") end)

local returnLobbyBtn = makeBtn(settingsModal, { Size = UDim2.new(1, -28, 0, 40), Position = UDim2.new(0, 14, 0, 276), BackgroundColor3 = PEAK.Rust, Text = "SAVE & RETURN TO LOBBY", TextSize = 14 }, 8)
returnLobbyBtn.MouseButton1Click:Connect(function() AudioEngine.PlaySFX("Click"); settingsModal.Visible = false; shopModal.Visible = false; Remotes.LobbyAction:FireServer("ReturnToLobby") end)

-- ============================================================
-- STATE UPDATES & REMOTE HANDLERS
-- ============================================================
local function formatTime(sec: number): string
	return string.format("%02d:%02d", math.floor(sec / 60), sec % 60)
end

local function refreshHUD()
	lobbyRoot.Visible = state.InLobby
	gameRoot.Visible = not state.InLobby
	if state.InLobby then shopModal.Visible = false; return end

	cashLabel.Text = "$" .. GameConfig.FormatShort(state.Cash)
	carryLabel.Text = string.format("TOYS CARRIED: %d / %d", state.CarriedToys, state.CarryCapacity)
	local carryFrac = math.clamp(state.CarriedToys / math.max(1, state.CarryCapacity), 0, 1)
	carryBarFill.Size = UDim2.fromScale(carryFrac, 1)

	giftsLeftLabel.Text = GameConfig.FormatNumber(state.GiftsLeft) .. " GIFTS LEFT"
	local pct = math.clamp((GameConfig.TOTAL_GIFTS - state.GiftsLeft) / GameConfig.TOTAL_GIFTS, 0, 1)
	barFill.Size = UDim2.fromScale(pct, 1)
	barPctLabel.Text = string.format("%.2f%%  •  %s", pct * 100, formatTime(state.ElapsedSeconds))

	local tool = GameConfig.GetTool(state.ToolTier)
	equippedToolLabel.Text = tool.Name
	equippedToolSub.Text = string.format("Tier %d/7  •  %.1fx", tool.Tier, tool.Power)

	notifyBtn.Text = state.NotifyOptedIn and "+2 CARRY CAP UNLOCKED!" or "ENABLE NOTIFICATIONS (+2 CARRY CAP!)"
	notifyBtn.BackgroundColor3 = state.NotifyOptedIn and PEAK.Moss or PEAK.Amber

	updateShopAffordabilityInPlace()
end

Remotes.StateSync.OnClientEvent:Connect(function(data: any)
	state.InLobby = data.InLobby == true
	state.SlotId = data.SlotId or state.SlotId
	state.Cash = data.Cash or 0
	state.ToolTier = data.ToolTier or 1
	state.OwnedTools = data.OwnedTools or { ["1"] = true }
	state.Levels = data.Levels or {}
	state.CarriedToys = data.CarriedToys or 0
	state.CarryCapacity = data.CarryCapacity or 10
	state.UnwrappedTotal = data.UnwrappedTotal or 0
	state.Bay = data.Bay or 1
	state.GiftsLeft = data.GiftsLeft or state.GiftsLeft
	state.ElapsedSeconds = data.ElapsedSeconds or state.ElapsedSeconds
	state.BoostRemaining = data.BoostRemaining or 0
	state.MagicActive = data.MagicActive == true
	state.MagicRemaining = data.MagicRemaining or 0
	state.MysterySpeedRemaining = data.MysterySpeedRemaining or 0
	state.Passes = data.Passes or {}
	state.NotifyOptedIn = data.NotifyOptedIn == true

	AudioEngine.SetMagicEventMusic(state.MagicActive and not state.InLobby)
	ToolVisuals.SetMagicEventAura(state.MagicActive and not state.InLobby)
	refreshHUD()
end)

Remotes.FactoryStateSync.OnClientEvent:Connect(function(data: any)
	if type(data.FactoryLevels) == "table" then state.FactoryLevels = data.FactoryLevels end
	if type(data.PlacedModules) == "table" then
		state.PlacedModules = data.PlacedModules
		PlacementController.UpdatePlacedMap(data.PlacedModules)
	end
	if type(data.UnplacedCounts) == "table" then state.UnplacedCounts = data.UnplacedCounts end
	if type(data.Stats) == "table" then state.FactoryStats = data.Stats end
	state.OverdriveRemaining = data.OverdriveRemaining or 0
	state.OverdriveCost = data.OverdriveCost or GameConfig.OVERDRIVE_BASE_COST
	updateShopAffordabilityInPlace()
end)

Remotes.MegaCrateUpdate.OnClientEvent:Connect(function(data: any)
	state.MegaCrateActive = data.Active == true
	if state.MegaCrateActive then
		state.MegaCratePos = data.Position or Vector3.zero
		state.MegaCrateHP = data.HP or 0
		state.MegaCrateMaxHP = data.MaxHP or 5000
	end
end)

Remotes.GiftPileUpdate.OnClientEvent:Connect(function(data: any)
	if type(data.GiftsLeft) == "number" then state.GiftsLeft = data.GiftsLeft end
	if type(data.ElapsedSeconds) == "number" then state.ElapsedSeconds = data.ElapsedSeconds end
	if type(data.Leaderboard) == "table" then
		for i = 1, 4 do
			local entry = data.Leaderboard[i]
			local r = teamRows[i]
			if entry then
				r.Row.Visible = true
				local bCfg = GameConfig.BAYS[entry.Bay or 1] or GameConfig.BAYS[1]
				r.Dot.BackgroundColor3 = bCfg.Color
				r.Label.Text = string.format("%s — %s", entry.Name, GameConfig.FormatShort(entry.Unwrapped or 0))
			else
				r.Row.Visible = false
			end
		end
	end
	refreshHUD()
end)

Remotes.LobbyStateSync.OnClientEvent:Connect(function(data: any)
	state.ServerRole = data.ServerRole or state.ServerRole
	state.InLobby = data.InLobby == true
	state.NotifyOptedIn = data.NotifyOptedIn == true
	local selected = data.SelectedSlot or "1"
	slotsToggleBtn.Text = "SAVE SLOTS (Slot " .. tostring(selected) .. ")"

	if type(data.Slots) == "table" then
		for _, sid in ipairs({ "1", "2", "3" }) do
			local slot = data.Slots[sid]
			local card = slotCards[sid]
			if card and slot then
				local isSel = (sid == selected)
				card.Stroke.Color = isSel and PEAK.Moss or PEAK.Sand
				card.Stroke.Thickness = isSel and 2.5 or 1.8
				card.SelectBtn.Text = isSel and "SELECTED" or "SELECT"
				card.SelectBtn.BackgroundColor3 = isSel and PEAK.Moss or PEAK.Navy
				if slot.HasData then
					local pct = math.floor(((GameConfig.TOTAL_GIFTS - (slot.GiftsLeft or GameConfig.TOTAL_GIFTS)) / GameConfig.TOTAL_GIFTS) * 100)
					card.Info.Text = string.format("%d%% Done • $%s • %s", pct, GameConfig.FormatShort(slot.Cash or 0), slot.PartyLabel or "Run")
				else
					card.Info.Text = "Empty — Fresh 1,000,000 Run"
				end
			end
		end
	end

	if type(data.RejoinRun) == "table" and type(data.RejoinRun.AccessCode) == "string" then
		activeRejoinCode = data.RejoinRun.AccessCode
		rejoinBtn.Visible = true
		rejoinBtn.Text = "REJOIN (" .. GameConfig.FormatShort(data.RejoinRun.GiftsLeft or 0) .. " left)"
		rejoinBtn.BackgroundColor3 = PEAK.Moss
	elseif state.ServerRole == "HYBRID" then
		activeRejoinCode = ""
		rejoinBtn.Visible = true
		rejoinBtn.Text = "ENTER LIVING ROOM"
		rejoinBtn.BackgroundColor3 = PEAK.Moss
	else
		activeRejoinCode = ""
		rejoinBtn.Visible = false
	end

	if type(data.FriendRuns) == "table" and #data.FriendRuns > 0 then
		local fr = data.FriendRuns[1]
		activeFriendCode = fr.AccessCode
		friendRunTitle.Text = "JOIN " .. tostring(fr.FriendName)
		friendJoinBtn.Text = string.format("JOIN (%s left)", GameConfig.FormatShort(fr.GiftsLeft or 0))
		friendRunsFrame.Visible = true
	else
		activeFriendCode = ""
		friendRunsFrame.Visible = false
	end

	if type(data.InviteInfo) == "table" and type(data.InviteInfo.AccessCode) == "string" then
		pendingInviteCode = data.InviteInfo.AccessCode
		inviteTitle.Text = "INVITE FROM " .. string.upper(tostring(data.InviteInfo.HostName or "FRIEND"))
		inviteBanner.Visible = true
	else
		pendingInviteCode = ""
		inviteBanner.Visible = false
	end

	if type(data.Gazebo) == "table" then
		local g = data.Gazebo
		gazeboBar.Visible = true
		local cdTxt = g.Countdown and (tostring(g.Countdown) .. "s") or "Waiting"
		gazeboLabel.Text = string.format("%s (%d/%d) — %s", g.Title, #(g.Players or {}), g.MaxPlayers, cdTxt)
		startNowBtn.Visible = (g.IsHost == true)
	else
		gazeboBar.Visible = false
	end
	refreshHUD()
end)

Remotes.UnwrapVFX.OnClientEvent:Connect(function(data: any)
	ToolVisuals.PlayUnwrapVFX(data)
	if data.Player == localPlayer then
		AudioEngine.PlaySFX("Unwrap")
		if data.Rarity == "Legendary" then AudioEngine.PlaySFX("Legendary")
		elseif data.Rarity == "Rare" then AudioEngine.PlaySFX("Rare") end
	end
end)

Remotes.DeliverVFX.OnClientEvent:Connect(function(data: any)
	ToolVisuals.PlayDeliverVFX(data)
	if data.Player == localPlayer then AudioEngine.PlaySFX("Deliver") end
end)

Remotes.EventUpdate.OnClientEvent:Connect(function(data: any)
	state.MagicActive = data.MagicActive == true
	state.MagicRemaining = data.MagicRemaining or 0
	state.MysterySpeedRemaining = data.MysterySpeedRemaining or 0
	AudioEngine.SetMagicEventMusic(state.MagicActive and not state.InLobby)
	ToolVisuals.SetMagicEventAura(state.MagicActive and not state.InLobby)
	if state.MagicActive and data.TriggeredBy then
		showToast("CHRISTMAS MORNING MAGIC! 2x Cash & 2x Luck!", "Success")
	end
end)

Remotes.MilestoneCelebration.OnClientEvent:Connect(function(data: any)
	showToast(tostring(data.Label or "MILESTONE REACHED!"), "Success")
	ToolVisuals.PlayIndoorFireworks(9)
	AudioEngine.PlaySFX("Firework")
end)

Remotes.MysteryPresentUpdate.OnClientEvent:Connect(function(data: any)
	state.MysteryActive = data.Active == true
	if state.MysteryActive then
		state.MysteryPos = data.Position or Vector3.zero
		state.MysteryExpiresAt = os.clock() + (data.Lifetime or 75)
		showToast("MYSTERY GOLDEN PRESENT spawned! Follow the golden light pillar!", "Success")
		AudioEngine.PlaySFX("Rare")
	end
end)

Remotes.CinematicTrigger.OnClientEvent:Connect(function(kind: string)
	if kind == "Intro" then CinematicController.PlayIntro()
	elseif kind == "Ending" then CinematicController.PlayEnding() end
end)

Remotes.ToastMessage.OnClientEvent:Connect(function(msg: string, kind: string?)
	showToast(msg, kind)
end)

-- ============================================================
-- INPUT & PROXIMITY LOOP
-- ============================================================
local mouseDownInWorld = false
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or state.InLobby or PlacementController.IsActive() then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		mouseDownInWorld = true
	elseif input.KeyCode == Enum.KeyCode.E then
		Remotes.UnwrapRequest:FireServer()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		mouseDownInWorld = false
	end
end)

local wasOnBenchPad = false
local lastUnwrapSend = 0

RunService.Heartbeat:Connect(function()
	if state.InLobby then return end
	local char = localPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then return end

	local pos = hrp.Position
	local nearPile = Vector3.new(pos.X, 0, pos.Z).Magnitude <= GameConfig.UNWRAP_MAX_DISTANCE
	local nearCrate = state.MegaCrateActive and ((pos - state.MegaCratePos).Magnitude <= 36)
	local nearChest = (pos - GameConfig.DELIVERY_PAD_POS).Magnitude <= 34
	local onBenchPad = (pos - GameConfig.WORKBENCH_PAD_POS).Magnitude <= 28

	if onBenchPad and not wasOnBenchPad then
		shopModal.Visible = true
		AudioEngine.PlaySFX("Click")
	end
	wasOnBenchPad = onBenchPad

	if nearCrate then
		statusHintLabel.Text = "Smash the MEGA GIFT CRATE together!"
		statusHintLabel.TextColor3 = PEAK.Gold
	elseif state.CarriedToys >= state.CarryCapacity and not state.Passes.AutoDeliver then
		statusHintLabel.Text = "Arms Full! Deliver to the TOY CHEST!"
		statusHintLabel.TextColor3 = PEAK.OrangeBright
	elseif nearPile then
		statusHintLabel.Text = "Click / Hold UNWRAP to open gifts!"
		statusHintLabel.TextColor3 = Color3.fromRGB(162, 236, 148)
	elseif nearChest then
		statusHintLabel.Text = "Delivering toys to the Toy Chest!"
		statusHintLabel.TextColor3 = PEAK.Gold
	elseif state.FactoryStats.NeedsUnwrapper then
		statusHintLabel.Text = "Visit BENCH -> Place Elf in Stage 2!"
		statusHintLabel.TextColor3 = PEAK.OrangeBright
	else
		statusHintLabel.Text = "Walk to the Gift Pile to Unwrap!"
		statusHintLabel.TextColor3 = PEAK.GoldMuted
	end

	if state.OverdriveRemaining > 0 then
		eventBanner.Visible = true
		eventBanner.Text = string.format("FACTORY OVERDRIVE — 2.5x TURBO (%ds)", state.OverdriveRemaining)
		eventBanner.BackgroundColor3 = PEAK.Amber
	elseif state.MagicActive then
		eventBanner.Visible = true
		eventBanner.Text = string.format("CHRISTMAS MAGIC (2x CASH & LUCK) — %ds", math.max(0, state.MagicRemaining))
		eventBanner.BackgroundColor3 = PEAK.GoldShadow
	elseif state.MegaCrateActive then
		eventBanner.Visible = true
		eventBanner.Text = string.format("MEGA BOSS GIFT CRATE! %s / %s HP", GameConfig.FormatNumber(state.MegaCrateHP), GameConfig.FormatNumber(state.MegaCrateMaxHP))
		eventBanner.BackgroundColor3 = PEAK.Rust
	elseif state.MysteryActive then
		local dist = math.floor((pos - state.MysteryPos).Magnitude)
		local rem = math.max(0, math.ceil(state.MysteryExpiresAt - os.clock()))
		eventBanner.Visible = true
		eventBanner.Text = string.format("MYSTERY GOLDEN PRESENT: %d studs (%ds)", dist, rem)
		eventBanner.BackgroundColor3 = PEAK.GoldShadow
	elseif state.MysterySpeedRemaining > 0 then
		eventBanner.Visible = true
		eventBanner.Text = string.format("MEGA SPEED BOOST ACTIVE (%ds)", state.MysterySpeedRemaining)
		eventBanner.BackgroundColor3 = PEAK.Cobalt
	else
		eventBanner.Visible = false
	end

	local wantsUnwrap = state.HoldingUnwrap or mouseDownInWorld or state.AutoUnwrap
	if wantsUnwrap and (nearPile or nearCrate) and (nearCrate or state.Passes.AutoDeliver or state.CarriedToys < state.CarryCapacity) then
		local now = os.clock()
		if (now - lastUnwrapSend) >= 0.14 then
			lastUnwrapSend = now
			Remotes.UnwrapRequest:FireServer()
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		if state.MagicRemaining > 0 then state.MagicRemaining -= 1; if state.MagicRemaining <= 0 then state.MagicActive = false end end
		if state.MysterySpeedRemaining > 0 then state.MysterySpeedRemaining -= 1 end
		if state.OverdriveRemaining > 0 then state.OverdriveRemaining -= 1 end
	end
end)
