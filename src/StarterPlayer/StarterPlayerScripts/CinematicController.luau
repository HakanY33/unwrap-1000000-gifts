--!strict
-- CinematicController:
-- 1) 4-Stop Intro Cinematic + SKIP button (Toy-Sized Christmas Morning Magic!)
-- 2) Ending Celebration Cinematic ("CHRISTMAS MORNING COMPLETE!" + Return to Lobby)
-- StreamingEnabled safe: calls RequestStreamAroundAsync before camera sweeps (Playbook #7.5)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local CinematicController = {}

local localPlayer = Players.LocalPlayer
local isPlaying = false
local skipRequested = false
local activeTween: Tween? = nil
local onEndingReturnCallback: (() -> ())? = nil
local onFireworksCallback: ((number) -> ())? = nil

local function buildCinematicGui(isEnding: boolean): (ScreenGui, TextLabel, TextLabel, TextButton)
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("CinematicOverlay")
	if old then old:Destroy() end

	local sg = Instance.new("ScreenGui")
	sg.Name = "CinematicOverlay"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.DisplayOrder = 50
	sg.Parent = playerGui

	local mainHud = playerGui:FindFirstChild("UnwrapMainHUD")
	if mainHud and mainHud:IsA("ScreenGui") then
		mainHud.Enabled = false
	end

	-- Warm letterbox bars
	local topBar = Instance.new("Frame")
	topBar.Size = UDim2.new(1, 0, 0, 58)
	topBar.BackgroundColor3 = Color3.fromRGB(16, 10, 12)
	topBar.BackgroundTransparency = 0.15
	topBar.BorderSizePixel = 0
	topBar.Parent = sg

	local botBar = Instance.new("Frame")
	botBar.Size = UDim2.new(1, 0, 0, 122)
	botBar.Position = UDim2.new(0, 0, 1, -122)
	botBar.BackgroundColor3 = Color3.fromRGB(16, 10, 12)
	botBar.BackgroundTransparency = 0.12
	botBar.BorderSizePixel = 0
	botBar.Parent = sg

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.84, 0, 0, 38)
	title.Position = UDim2.new(0.08, 0, 0, 12)
	title.BackgroundTransparency = 1
	title.Text = isEnding and "CHRISTMAS MORNING COMPLETE!" or "CHRISTMAS MORNING!"
	title.TextColor3 = Color3.fromRGB(255, 224, 102)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Parent = botBar
	local ts = Instance.new("UIStroke", title)
	ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	ts.Thickness = 2.2
	ts.Color = Color3.fromRGB(36, 14, 10)

	local caption = Instance.new("TextLabel")
	caption.Size = UDim2.new(0.82, 0, 0, 56)
	caption.Position = UDim2.new(0.09, 0, 0, 52)
	caption.BackgroundTransparency = 1
	caption.Text = ""
	caption.TextColor3 = Color3.fromRGB(248, 242, 232)
	caption.Font = Enum.Font.GothamBold
	caption.TextScaled = true
	caption.TextWrapped = true
	caption.Parent = botBar
	local cs = Instance.new("UIStroke", caption)
	cs.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	cs.Thickness = 1.6

	local actionBtn = Instance.new("TextButton")
	actionBtn.Size = UDim2.new(0, 170, 0, 44)
	actionBtn.Position = UDim2.new(1, -190, 0, 10)
	actionBtn.BackgroundColor3 = isEnding and Color3.fromRGB(48, 176, 88) or Color3.fromRGB(196, 46, 54)
	actionBtn.Text = isEnding and "RETURN TO LOBBY" or "SKIP INTRO >>"
	actionBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	actionBtn.Font = Enum.Font.FredokaOne
	actionBtn.TextScaled = true
	actionBtn.Parent = topBar
	Instance.new("UICorner", actionBtn).CornerRadius = UDim.new(0, 10)
	local bs = Instance.new("UIStroke", actionBtn)
	bs.Color = Color3.fromRGB(255, 230, 142)
	bs.Thickness = 2

	return sg, title, caption, actionBtn
end

local function restoreCamera()
	local pg = localPlayer:FindFirstChild("PlayerGui")
	local mainHud = pg and pg:FindFirstChild("UnwrapMainHUD")
	if mainHud and mainHud:IsA("ScreenGui") then
		mainHud.Enabled = true
	end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	cam.CameraType = Enum.CameraType.Custom
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	end
end

function CinematicController.PlayIntro()
	if isPlaying then return end
	isPlaying = true
	skipRequested = false

	-- StreamingEnabled safe pre-stream around Living Room center (Playbook #7.5)
	pcall(function()
		localPlayer:RequestStreamAroundAsync(GameConfig.TREE_CENTER, 3)
	end)

	local cam = Workspace.CurrentCamera
	if not cam then
		isPlaying = false
		return
	end

	local sg, titleLbl, captionLbl, skipBtn = buildCinematicGui(false)
	skipBtn.MouseButton1Click:Connect(function()
		skipRequested = true
		if activeTween then
			activeTween:Cancel()
		end
	end)

	cam.CameraType = Enum.CameraType.Scriptable

	-- 4-Stop Toy-Sized Christmas Morning Intro!
	local stops = {
		{
			Title = "NOEL MORNING!",
			Caption = "Santa just slid down the giant stone chimney with his magical sack...",
			From = CFrame.lookAt(Vector3.new(165, 118, 95), Vector3.new(355, 58, 0)),
			To = CFrame.lookAt(Vector3.new(145, 92, 65), Vector3.new(340, 48, 0)),
			Duration = 3.2,
		},
		{
			Title = "1,000,000 GIFTS!",
			Caption = "...and poured 1,000,000 gifts under the giant glowing Christmas Tree!",
			From = CFrame.lookAt(Vector3.new(-155, 88, 165), Vector3.new(0, 46, 0)),
			To = CFrame.lookAt(Vector3.new(-80, 62, 175), Vector3.new(0, 35, 0)),
			Duration = 3.4,
		},
		{
			Title = "TOY-SIZED MAGIC!",
			Caption = "Poof! Santa's playful spell shrank your squad to toy size! Look how huge everything is!",
			From = CFrame.lookAt(Vector3.new(10, 58, 225), Vector3.new(0, 55, 0)),
			To = CFrame.lookAt(Vector3.new(0, 12, 182), Vector3.new(0, 68, 0)),
			Duration = 3.6,
		},
		{
			Title = "YOUR MISSION",
			Caption = "Unwrap all 1,000,000 gifts, fill the Giant Toy Chest, upgrade tools & build Conveyor Belts!",
			From = CFrame.lookAt(Vector3.new(80, 42, 145), Vector3.new(218, 24, 0)),
			To = CFrame.lookAt(Vector3.new(0, 18, 172), Vector3.new(0, 26, 0)),
			Duration = 3.4,
		},
	}

	task.spawn(function()
		for _, stop in ipairs(stops) do
			if skipRequested then break end
			titleLbl.Text = stop.Title
			captionLbl.Text = stop.Caption
			cam.CFrame = stop.From
			activeTween = TweenService:Create(cam, TweenInfo.new(stop.Duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
				CFrame = stop.To,
			})
			activeTween:Play()
			local t0 = os.clock()
			while not skipRequested and (os.clock() - t0) < stop.Duration do
				task.wait(0.05)
			end
		end

		if activeTween then
			activeTween:Cancel()
			activeTween = nil
		end
		sg:Destroy()
		restoreCamera()
		isPlaying = false
	end)
end

function CinematicController.PlayEnding()
	if isPlaying then
		skipRequested = true
		task.wait(0.2)
	end
	isPlaying = true
	skipRequested = false

	local cam = Workspace.CurrentCamera
	if not cam then
		isPlaying = false
		return
	end

	local sg, titleLbl, captionLbl, returnBtn = buildCinematicGui(true)
	titleLbl.Text = "CHRISTMAS MORNING COMPLETE!"
	captionLbl.Text = "All 1,000,000 gifts unwrapped! The Giant Toy Chest is overflowing with toys!"

	returnBtn.MouseButton1Click:Connect(function()
		skipRequested = true
		if activeTween then activeTween:Cancel() end
		sg:Destroy()
		restoreCamera()
		isPlaying = false
		if onEndingReturnCallback then
			onEndingReturnCallback()
		end
	end)

	cam.CameraType = Enum.CameraType.Scriptable
	if onFireworksCallback then
		onFireworksCallback(14)
	end

	task.spawn(function()
		-- Sweep from glowing Tree Star to overflowing Toy Chest!
		cam.CFrame = CFrame.lookAt(Vector3.new(0, 165, 195), Vector3.new(0, 225, 0))
		activeTween = TweenService:Create(cam, TweenInfo.new(4.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
			CFrame = CFrame.lookAt(Vector3.new(115, 58, 95), GameConfig.CHEST_POS + Vector3.new(0, 22, 0)),
		})
		activeTween:Play()

		local t0 = os.clock()
		while not skipRequested and (os.clock() - t0) < 12 do
			task.wait(0.1)
		end

		if sg.Parent then
			sg:Destroy()
			restoreCamera()
			isPlaying = false
			if onEndingReturnCallback then
				onEndingReturnCallback()
			end
		end
	end)
end

function CinematicController.Init(callbacks: { OnEndingReturn: () -> (), OnFireworks: (number) -> () })
	onEndingReturnCallback = callbacks.OnEndingReturn
	onFireworksCallback = callbacks.OnFireworks
end

return CinematicController
