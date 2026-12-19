--!strict
-- LobbyServer: Single-Place Multi-Private Server Architecture (LOBBY / GAME / HYBRID)
-- Manages 4 Party Gazebos (1P..4P), ReserveServer + TeleportAsync, Live Rejoin, Friend Join, Invites & Top 20 Donation Board

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))
local DataManager = require(script.Parent:WaitForChild("DataManager"))

local LobbyServer = {}

local IS_RESERVED_GAME_SERVER = (game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0)
LobbyServer.SERVER_ROLE = if RunService:IsStudio()
	then "HYBRID"
	elseif IS_RESERVED_GAME_SERVER then "GAME"
	else "LOBBY"

type GazeboState = {
	Id: number,
	MaxPlayers: number,
	Title: string,
	Pad: BasePart,
	Players: { Player },
	Countdown: number?,
	Launching: boolean,
}

local gazebos: { [number]: GazeboState } = {}
local playerGazebo: { [Player]: number } = {}
local remotes: Folder = nil :: any
local onHybridLaunchCallback: (({ Player }, string) -> ())? = nil

local function updateGazeboBillboard(g: GazeboState)
	local bb = g.Pad:FindFirstChild("QueueBillboard")
	if not bb then return end
	local t1 = bb:FindFirstChild("TitleLabel", true)
	local t2 = bb:FindFirstChild("StatusLabel", true)
	if t1 and t1:IsA("TextLabel") then
		t1.Text = string.format("%s  (%d/%d)", g.Title, #g.Players, g.MaxPlayers)
	end
	if t2 and t2:IsA("TextLabel") then
		if g.Launching then
			t2.Text = "LAUNCHING TO LIVING ROOM..."
		elseif #g.Players == 0 then
			t2.Text = "STEP IN TO JOIN"
		elseif g.Countdown then
			t2.Text = string.format("STARTING IN %ds...", math.ceil(g.Countdown))
		else
			t2.Text = "WAITING FOR PLAYERS..."
		end
	end
end

local function broadcastLobbyStateTo(player: Player)
	local profile = DataManager.GetProfile(player)
	local gid = playerGazebo[player]
	local gazeboInfo = nil
	if gid and gazebos[gid] then
		local g = gazebos[gid]
		local names = {}
		for _, p in ipairs(g.Players) do
			table.insert(names, p.DisplayName)
		end
		gazeboInfo = {
			Id = g.Id,
			Title = g.Title,
			MaxPlayers = g.MaxPlayers,
			Players = names,
			IsHost = (g.Players[1] == player),
			Countdown = g.Countdown and math.ceil(g.Countdown) or nil,
		}
	end

	-- Query MemoryStore for own live run (REJOIN RUN) and online friends' live runs (JOIN FRIEND)
	local ownRun = DataManager.GetLiveRunForUser(player.UserId)
	if ownRun and type(ownRun.AccessCode) == "string" then
		DataManager.AuthorizeRejoinCode(player, ownRun.AccessCode)
	end

	local friendRuns = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			local fRun = DataManager.GetLiveRunForUser(other.UserId)
			if fRun and type(fRun.AccessCode) == "string" then
				DataManager.AuthorizeRejoinCode(player, fRun.AccessCode)
				table.insert(friendRuns, {
					FriendName = other.DisplayName,
					HostName = fRun.HostName,
					GiftsLeft = fRun.GiftsLeft,
					PlayersCount = fRun.PlayersCount,
					AccessCode = fRun.AccessCode,
				})
			end
		end
	end

	-- Check SocialService LaunchData invite ("invite_<userId>")
	local inviteInfo = nil
	local joinData = player:GetJoinData()
	if joinData and type(joinData.LaunchData) == "string" and string.sub(joinData.LaunchData, 1, 7) == "invite_" then
		local inviterId = tonumber(string.sub(joinData.LaunchData, 8))
		if inviterId then
			local invRun = DataManager.GetLiveRunForUser(inviterId)
			if invRun and type(invRun.AccessCode) == "string" then
				DataManager.AuthorizeRejoinCode(player, invRun.AccessCode)
				inviteInfo = {
					InviterId = inviterId,
					HostName = invRun.HostName,
					GiftsLeft = invRun.GiftsLeft,
					AccessCode = invRun.AccessCode,
				}
			end
		end
	end

	remotes.LobbyStateSync:FireClient(player, {
		ServerRole = LobbyServer.SERVER_ROLE,
		InLobby = player:GetAttribute("InLobby") == true,
		SelectedSlot = profile.SelectedSlot,
		Slots = profile.Slots,
		NotifyOptedIn = profile.NotifyOptedIn,
		Gazebo = gazeboInfo,
		RejoinRun = ownRun,
		FriendRuns = friendRuns,
		InviteInfo = inviteInfo,
	})
end

function LobbyServer.SyncPlayerLobby(player: Player)
	broadcastLobbyStateTo(player)
end

function LobbyServer.LeaveGazebo(player: Player)
	local gid = playerGazebo[player]
	if not gid then return end
	playerGazebo[player] = nil
	local g = gazebos[gid]
	if not g then return end
	for i = #g.Players, 1, -1 do
		if g.Players[i] == player then
			table.remove(g.Players, i)
		end
	end
	if #g.Players == 0 then
		g.Countdown = nil
	end
	updateGazeboBillboard(g)
	for _, p in ipairs(g.Players) do
		broadcastLobbyStateTo(p)
	end
	broadcastLobbyStateTo(player)
end

local function launchGazebo(g: GazeboState)
	if g.Launching or #g.Players == 0 then
		return
	end
	g.Launching = true
	g.Countdown = nil
	updateGazeboBillboard(g)

	local party = table.clone(g.Players)
	local host = party[1]
	local slotByUserId: { [string]: string } = {}
	for _, p in ipairs(party) do
		local prof = DataManager.GetProfile(p)
		slotByUserId[tostring(p.UserId)] = prof.SelectedSlot
		playerGazebo[p] = nil
	end
	table.clear(g.Players)

	if LobbyServer.SERVER_ROLE == "HYBRID" then
		-- Studio seamless transition straight into Living Room!
		if onHybridLaunchCallback then
			onHybridLaunchCallback(party, g.Title)
		end
		g.Launching = false
		updateGazeboBillboard(g)
		return
	end

	-- Live Public LOBBY: Reserve private game server & teleport party!
	task.spawn(function()
		local ok, accessCode = pcall(function()
			return TeleportService:ReserveServer(game.PlaceId)
		end)
		if not ok or type(accessCode) ~= "string" then
			warn("[LobbyServer] ReserveServer failed: " .. tostring(accessCode))
			for _, p in ipairs(party) do
				remotes.ToastMessage:FireClient(p, "Could not start room right now — please try again!", "Error")
			end
			g.Launching = false
			updateGazeboBillboard(g)
			return
		end

		local opts = Instance.new("TeleportOptions")
		opts.ReservedServerAccessCode = accessCode
		opts:SetTeleportData({
			HostUserId = host.UserId,
			HostName = host.DisplayName,
			PartyLabel = g.Title,
			SlotByUserId = slotByUserId,
			AccessCode = accessCode,
		})

		local tpOk, tpErr = pcall(function()
			TeleportService:TeleportAsync(game.PlaceId, party, opts)
		end)
		if not tpOk then
			warn("[LobbyServer] TeleportAsync failed: " .. tostring(tpErr))
			for _, p in ipairs(party) do
				remotes.ToastMessage:FireClient(p, "Teleport failed — please try again!", "Error")
			end
		end
		task.wait(3)
		g.Launching = false
		updateGazeboBillboard(g)
	end)
end

function LobbyServer.StartNow(player: Player)
	local gid = playerGazebo[player]
	if not gid then return end
	local g = gazebos[gid]
	if not g or g.Launching then return end
	if g.Players[1] == player then
		launchGazebo(g)
	end
end

function LobbyServer.TeleportToAuthorizedRun(player: Player, accessCode: string)
	if LobbyServer.SERVER_ROLE == "HYBRID" then
		-- In Studio, just warp into the local Living Room!
		if onHybridLaunchCallback then
			onHybridLaunchCallback({ player }, "Rejoin Run")
		end
		return
	end
	-- Playbook #3 Security Guard: ONLY teleport to server-authorized codes from MemoryStore!
	if not DataManager.IsRejoinCodeAuthorized(player, accessCode) then
		remotes.ToastMessage:FireClient(player, "That room is no longer active.", "Error")
		return
	end
	local prof = DataManager.GetProfile(player)
	local opts = Instance.new("TeleportOptions")
	opts.ReservedServerAccessCode = accessCode
	opts:SetTeleportData({
		Rejoining = true,
		SlotByUserId = { [tostring(player.UserId)] = prof.SelectedSlot },
		AccessCode = accessCode,
	})
	pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, { player }, opts)
	end)
end

function LobbyServer.RefreshDonationBoard()
	local lobby = Workspace:FindFirstChild("LobbyIsland")
	if not lobby then return end
	local board = lobby:FindFirstChild("DonationBoard")
	if not board then return end
	local list = board:FindFirstChild("DonorList", true)
	if not list or not list:IsA("ScrollingFrame") then return end

	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end

	local top = DataManager.GetTopDonors(20)
	if #top == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 34)
		empty.BackgroundTransparency = 1
		empty.Text = "Be the first Christmas Supporter!"
		empty.TextColor3 = Color3.fromRGB(235, 224, 198)
		empty.Font = Enum.Font.GothamBold
		empty.TextScaled = true
		empty.Parent = list
		return
	end

	for rank, entry in ipairs(top) do
		local name = "Player #" .. tostring(entry.UserId)
		pcall(function()
			name = Players:GetNameFromUserIdAsync(entry.UserId)
		end)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -6, 0, 32)
		row.BackgroundColor3 = (rank <= 3) and Color3.fromRGB(78, 44, 24) or Color3.fromRGB(48, 30, 26)
		row.Parent = list
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -12, 1, 0)
		lbl.Position = UDim2.new(0, 6, 0, 0)
		lbl.BackgroundTransparency = 1
		lbl.Text = string.format("#%d  %s  —  %s R$", rank, name, GameConfig.FormatNumber(entry.Amount))
		lbl.TextColor3 = (rank == 1) and Color3.fromRGB(255, 224, 86) or Color3.fromRGB(246, 240, 226)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextScaled = true
		lbl.Parent = row
	end
end

function LobbyServer.Init(remotesFolder: Folder, onHybridLaunch: ({ Player }, string) -> ())
	remotes = remotesFolder
	onHybridLaunchCallback = onHybridLaunch

	local lobby = Workspace:FindFirstChild("LobbyIsland")
	if lobby then
		local gf = lobby:FindFirstChild("PartyGazebos")
		if gf then
			for _, gm in ipairs(gf:GetChildren()) do
				local pad = gm:FindFirstChild("QueuePad")
				if pad and pad:IsA("BasePart") then
					local id = tonumber(pad:GetAttribute("GazeboId")) or 1
					gazebos[id] = {
						Id = id,
						MaxPlayers = tonumber(pad:GetAttribute("MaxPlayers")) or 1,
						Title = tostring(pad:GetAttribute("Title") or ("Gazebo " .. id)),
						Pad = pad,
						Players = {},
						Countdown = nil,
						Launching = false,
					}
					updateGazeboBillboard(gazebos[id])
				end
			end
		end
	end

	-- Gazebo Proximity & Countdown Loop (0.35s polling — reliable, zero Touched spam!)
	task.spawn(function()
		while true do
			task.wait(0.35)
			if LobbyServer.SERVER_ROLE == "GAME" then
				task.wait(5)
				continue
			end

			for _, player in ipairs(Players:GetPlayers()) do
				if player:GetAttribute("InLobby") ~= true then
					if playerGazebo[player] then
						LobbyServer.LeaveGazebo(player)
					end
					continue
				end
				local char = player.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not hrp then continue end

				local insideId: number? = nil
				for id, g in pairs(gazebos) do
					local d = hrp.Position - g.Pad.Position
					if math.abs(d.X) <= 11.5 and math.abs(d.Z) <= 11.5 and math.abs(d.Y) <= 16 then
						insideId = id
						break
					end
				end

				local prevId = playerGazebo[player]
				if insideId ~= prevId then
					if prevId then
						LobbyServer.LeaveGazebo(player)
					end
					if insideId then
						local g = gazebos[insideId]
						if g and not g.Launching and #g.Players < g.MaxPlayers then
							table.insert(g.Players, player)
							playerGazebo[player] = insideId
							if g.MaxPlayers == 1 then
								g.Countdown = 2.0 -- Quick 2s launch for Solo!
							elseif not g.Countdown then
								g.Countdown = 10.0
							end
							if #g.Players >= g.MaxPlayers and g.Countdown and g.Countdown > 2.5 then
								g.Countdown = 2.5
							end
							updateGazeboBillboard(g)
							for _, p in ipairs(g.Players) do
								broadcastLobbyStateTo(p)
							end
						end
					end
				end
			end

			-- Tick countdowns
			for _, g in pairs(gazebos) do
				if not g.Launching and #g.Players > 0 and g.Countdown then
					g.Countdown -= 0.35
					updateGazeboBillboard(g)
					if g.Countdown <= 0 then
						launchGazebo(g)
					else
						for _, p in ipairs(g.Players) do
							broadcastLobbyStateTo(p)
						end
					end
				end
			end
		end
	end)

	-- Periodic Top 20 Donation Leaderboard refresh
	task.spawn(function()
		while true do
			LobbyServer.RefreshDonationBoard()
			task.wait(90)
		end
	end)
end

return LobbyServer
