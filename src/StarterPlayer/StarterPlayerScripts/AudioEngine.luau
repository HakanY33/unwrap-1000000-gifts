--!strict
-- AudioEngine (v1.4 Anti-Fatigue SoundService Audio API)
-- Playbook #5: ALL AudioPlayers + AudioDeviceOutput MUST live under SoundService.GameAudio (never PlayerGui — survives Esc+R resets!)
-- Includes per-SFX cooldowns, pentatonic rapid-unwrap pitch softening (-32%), soft Legendary chime, CALM SFX mode, and 1.2s BGM crossfade!

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local AudioEngine = {}

AudioEngine.CalmSFX = false
AudioEngine.MusicVolume = 0.35
AudioEngine.SfxVolume = 0.70

local rootFolder: Folder = nil :: any
local deviceOut: AudioDeviceOutput = nil :: any
local cozyBgm: AudioPlayer = nil :: any
local magicBgm: AudioPlayer = nil :: any
local isMagicBgmActive = false

local sfxPlayers: { [string]: AudioPlayer } = {}
local lastPlayedAt: { [string]: number } = {}
local rapidStreak = 0
local lastUnwrapAt = 0

-- Pentatonic pitch ratios for musical rapid unwrapping (never harsh!)
local PENTATONIC = { 1.0, 1.122, 1.260, 1.498, 1.682, 1.498, 1.260, 1.122 }

-- Safe standard Roblox audio IDs (creator can swap to custom festive tracks anytime)
local ASSETS = {
	CozyBGM   = "rbxassetid://1848354536", -- Relaxed cozy winter/acoustic vibe
	MagicBGM  = "rbxassetid://1846458016", -- Cheerful festive event music
	Unwrap    = "rbxassetid://9119713951", -- Crisp soft paper tear / pop
	Deliver   = "rbxassetid://9125402735", -- Warm wooden chime / cash clink
	Rare      = "rbxassetid://9119720940", -- Sparkly golden chime (verified audio)
	Legendary = "rbxassetid://9125402735", -- Gentle bell chime (verified audio, NOT loud sting!)
	Purchase  = "rbxassetid://9119720940", -- Satisfying soft button upgrade chime
	Firework  = "rbxassetid://9114224721", -- Soft festive celebration pop
	Click     = "rbxassetid://9119713951", -- Light UI click
}

local COOLDOWNS = {
	Unwrap    = 0.16, -- Anti-fatigue cooldown (Playbook #5: 0.15s - 0.22s)
	Deliver   = 0.22,
	Rare      = 0.35,
	Legendary = 0.65, -- Soft chime cooldown (Playbook #5)
	Purchase  = 0.12,
	Firework  = 0.30,
	Click     = 0.08,
}

local function wireToOutput(playerObj: AudioPlayer)
	local w = Instance.new("Wire")
	w.SourceInstance = playerObj
	w.TargetInstance = deviceOut
	w.Parent = playerObj
end

local function makeAudioPlayer(name: string, assetId: string, looped: boolean, volume: number): AudioPlayer
	local ap = Instance.new("AudioPlayer")
	ap.Name = name
	pcall(function()
		ap.Asset = assetId
	end)
	ap.Looping = looped
	ap.Volume = volume
	ap.Parent = rootFolder
	wireToOutput(ap)
	return ap
end

function AudioEngine.Init()
	local existing = SoundService:FindFirstChild("GameAudio")
	if existing then
		existing:Destroy()
	end

	rootFolder = Instance.new("Folder")
	rootFolder.Name = "GameAudio"
	rootFolder.Parent = SoundService

	deviceOut = Instance.new("AudioDeviceOutput")
	deviceOut.Name = "MainOutput"
	deviceOut.Parent = rootFolder

	cozyBgm = makeAudioPlayer("CozyBGM", ASSETS.CozyBGM, true, AudioEngine.MusicVolume)
	magicBgm = makeAudioPlayer("MagicBGM", ASSETS.MagicBGM, true, 0)

	pcall(function()
		cozyBgm:Play()
		magicBgm:Play()
	end)

	for key, assetId in pairs(ASSETS) do
		if key ~= "CozyBGM" and key ~= "MagicBGM" then
			sfxPlayers[key] = makeAudioPlayer("SFX_" .. key, assetId, false, AudioEngine.SfxVolume)
		end
	end
end

function AudioEngine.SetCalmSFX(enabled: boolean)
	AudioEngine.CalmSFX = enabled
end

function AudioEngine.SetMusicVolume(vol: number)
	AudioEngine.MusicVolume = math.clamp(vol, 0, 1)
	if not cozyBgm or not magicBgm then return end
	cozyBgm.Volume = isMagicBgmActive and 0 or AudioEngine.MusicVolume
	magicBgm.Volume = isMagicBgmActive and AudioEngine.MusicVolume or 0
end

function AudioEngine.SetSfxVolume(vol: number)
	AudioEngine.SfxVolume = math.clamp(vol, 0, 1)
end

-- Smooth 1.2s TweenService BGM Crossfade for Christmas Morning Magic Event (Playbook #5)
function AudioEngine.SetMagicEventMusic(active: boolean)
	if isMagicBgmActive == active then
		return
	end
	isMagicBgmActive = active
	if not cozyBgm or not magicBgm then return end

	local ti = TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	TweenService:Create(cozyBgm, ti, { Volume = active and 0 or AudioEngine.MusicVolume }):Play()
	TweenService:Create(magicBgm, ti, { Volume = active and AudioEngine.MusicVolume or 0 }):Play()
end

function AudioEngine.PlaySFX(key: string)
	local ap = sfxPlayers[key]
	if not ap then return end
	if AudioEngine.SfxVolume <= 0.01 then return end

	local now = os.clock()
	local cd = COOLDOWNS[key] or 0.15
	if AudioEngine.CalmSFX then
		cd *= 1.55
	end
	if (now - (lastPlayedAt[key] or 0)) < cd then
		return
	end
	lastPlayedAt[key] = now

	local vol = AudioEngine.SfxVolume
	local pitch = 1.0

	if key == "Unwrap" then
		if (now - lastUnwrapAt) < 0.45 then
			rapidStreak = math.min(20, rapidStreak + 1)
		else
			rapidStreak = 0
		end
		lastUnwrapAt = now
		pitch = PENTATONIC[(rapidStreak % #PENTATONIC) + 1]
		-- Soften volume by 32% during rapid consecutive unwrapping (Playbook #5)
		if rapidStreak >= 3 then
			vol *= 0.68
		end
		vol *= 0.65
	elseif key == "Legendary" then
		vol *= 0.58 -- Gentle soft chime, never ear-blasting!
		pitch = 1.15
	elseif key == "Rare" then
		vol *= 0.62
		pitch = 1.08
	elseif key == "Click" then
		vol *= 0.35
		pitch = 1.35
	end

	if AudioEngine.CalmSFX then
		vol *= 0.45
	end

	ap.Volume = vol
	ap.PlaybackSpeed = pitch
	pcall(function()
		ap.TimePosition = 0
		ap:Play()
	end)
end

return AudioEngine
