--!strict
-- Shared Game Configuration for Unwrap 1,000,000 Gifts (v2.0 Cozy Toy-Factory Edition)
-- Features: Manual PlateUp! start -> Shared Co-op Wooden & Brass Conveyor Factory -> Late-Game Toy Train & Overdrive Sink

local GameConfig = {}

GameConfig.TOTAL_GIFTS = 1_000_000
GameConfig.BLOCK_COUNT = 695

-- Coordinates (Concept Image 2 layout — ZERO overlap between ToyTrain radius 113 & Conveyor r >= 138!)
GameConfig.LOBBY_SPAWN = Vector3.new(0, 504, 5980)
GameConfig.LOBBY_CENTER = Vector3.new(0, 500, 6000)
GameConfig.GAME_SPAWN = Vector3.new(0, 4, 224)
GameConfig.TREE_CENTER = Vector3.new(0, 4, 0)
GameConfig.CHEST_POS = Vector3.new(218, 4, 0)
GameConfig.DELIVERY_PAD_POS = Vector3.new(184, 3, 0)
GameConfig.WORKBENCH_POS = Vector3.new(-218, 4, 0)
GameConfig.WORKBENCH_PAD_POS = Vector3.new(-180, 3, 0)
GameConfig.SAFETY_NET_Y = -25

GameConfig.UNWRAP_MAX_DISTANCE = 136
GameConfig.DELIVER_MAX_DISTANCE = 48

GameConfig.TOY_TRAIN_RADIUS = 113 -- Cleanly encircles GiftPile (outer r~104), completely inside Conveyor (min r~138)!

-- Shared Cozy Wooden & Brass Conveyor Path on the Scandinavian Rug (100% clear of Toy Train!)
GameConfig.CONVEYOR_WAYPOINTS = {
	Vector3.new(-74, 3.2, 126),  -- 1: GIFT INPUT Hopper near Santa Sack (r = 146 > 113!)
	Vector3.new(-74, 3.2, 182),  -- 2: South-West Turn
	Vector3.new(38,  3.2, 182),  -- 3: South Straight
	Vector3.new(38,  3.2, 136),  -- 4: Mid Turn (r = 141 > 113!)
	Vector3.new(150, 3.2, 136),  -- 5: East Straight
	Vector3.new(182, 5.2, 54),   -- 6: Brass Express Ramp curving right into Giant Toy Chest (r = 190 > 113!)
}

-- 10 Role-Typed Snap Sockets along the Wooden Conveyor Belt!
-- Players STILL place modules manually with Green/Red Ghost Preview, but each Stage snaps ONLY to its valid zone
-- so no player can ever misplace modules in the wrong order!
-- Stage 1 (1-2): Ribbon Slicer | Stage 2 (3-8): 6 Parallel Elf Workbenches | Stage 3 (9): Golden Polisher | Stage 4 (10): Starlight Arch
GameConfig.CONVEYOR_SOCKETS = {
	{ Index = 1,  U = 0.09, Allowed = "RibbonSlicer",   ZoneLabel = "STAGE 1: SLICER ZONE" },
	{ Index = 2,  U = 0.17, Allowed = "RibbonSlicer",   ZoneLabel = "STAGE 1: SLICER ZONE" },
	{ Index = 3,  U = 0.27, Allowed = "ElfWorkbenches", ZoneLabel = "STAGE 2: ELF ZONE" },
	{ Index = 4,  U = 0.36, Allowed = "ElfWorkbenches", ZoneLabel = "STAGE 2: ELF ZONE" },
	{ Index = 5,  U = 0.45, Allowed = "ElfWorkbenches", ZoneLabel = "STAGE 2: ELF ZONE" },
	{ Index = 6,  U = 0.54, Allowed = "ElfWorkbenches", ZoneLabel = "STAGE 2: ELF ZONE" },
	{ Index = 7,  U = 0.63, Allowed = "ElfWorkbenches", ZoneLabel = "STAGE 2: ELF ZONE" },
	{ Index = 8,  U = 0.72, Allowed = "ElfWorkbenches", ZoneLabel = "STAGE 2: ELF ZONE" },
	{ Index = 9,  U = 0.81, Allowed = "GoldenPolisher", ZoneLabel = "STAGE 3: GOLDEN POLISH" },
	{ Index = 10, U = 0.90, Allowed = "StarlightArch",  ZoneLabel = "STAGE 4: STARLIGHT" },
}

-- Helper to sample conveyor path cleanly on both Server and Client (for Ghost Placement snapping!)
function GameConfig.SampleConveyorPath(u: number): (Vector3, Vector3)
	local pts = GameConfig.CONVEYOR_WAYPOINTS
	local total = 0
	local lens = { 0 }
	for i = 2, #pts do
		total += (pts[i] - pts[i - 1]).Magnitude
		lens[i] = total
	end
	local dist = math.clamp(u, 0, 1) * math.max(0.001, total)
	for i = 2, #pts do
		if dist <= lens[i] or i == #pts then
			local segLen = math.max(0.001, lens[i] - lens[i - 1])
			local t = math.clamp((dist - lens[i - 1]) / segLen, 0, 1)
			return pts[i - 1]:Lerp(pts[i], t), (pts[i] - pts[i - 1]).Unit
		end
	end
	return pts[1], Vector3.new(0, 0, 1)
end

-- Player Squad Badge Colors (P1..P4)
GameConfig.BAYS = {
	[1] = { Bay = 1, Name = "Red Squad",    Color = Color3.fromRGB(214, 56, 62) },
	[2] = { Bay = 2, Name = "Blue Squad",   Color = Color3.fromRGB(58, 138, 224) },
	[3] = { Bay = 3, Name = "Green Squad",  Color = Color3.fromRGB(48, 174, 88) },
	[4] = { Bay = 4, Name = "Purple Squad", Color = Color3.fromRGB(162, 78, 212) },
}

-- 7 Sequential Unwrap Tools (Bare Hands uses natural open hands + golden sparkles, NO blocky cubes!)
GameConfig.TOOLS = {
	[1] = {
		Tier = 1, Id = "BareHands", Name = "Bare Hands",
		Desc = "Cozy holiday mittens & quick hands — unwrap gifts by hand!",
		Power = 1.0, SwingsPerSec = 1.40, Cost = 0,
		PrimaryColor = Color3.fromRGB(235, 195, 160), AccentColor = Color3.fromRGB(218, 44, 52), Style = "Hands",
	},
	[2] = {
		Tier = 2, Id = "SafetyScissors", Name = "Safety Scissors",
		Desc = "Snip ribbons and wrapping paper twice as fast!",
		Power = 2.0, SwingsPerSec = 1.55, Cost = 260,
		PrimaryColor = Color3.fromRGB(205, 212, 224), AccentColor = Color3.fromRGB(228, 48, 56), Style = "Scissors",
	},
	[3] = {
		Tier = 3, Id = "RibbonCutter", Name = "Ribbon Cutter",
		Desc = "Precision brass blade slices bows effortlessly.",
		Power = 4.2, SwingsPerSec = 1.70, Cost = 3_200,
		PrimaryColor = Color3.fromRGB(242, 194, 62), AccentColor = Color3.fromRGB(46, 152, 92), Style = "Cutter",
	},
	[4] = {
		Tier = 4, Id = "BoxOpener", Name = "Box Opener",
		Desc = "Workshop tool pops whole stacks of boxes open!",
		Power = 6.5, SwingsPerSec = 1.75, Cost = 38_000,
		PrimaryColor = Color3.fromRGB(58, 146, 232), AccentColor = Color3.fromRGB(246, 212, 84), Style = "Opener",
	},
	[5] = {
		Tier = 5, Id = "AirShredder", Name = "Air Shredder",
		Desc = "Whirlwind paper shredder blasts wrapping clean off!",
		Power = 11.5, SwingsPerSec = 1.90, Cost = 360_000,
		PrimaryColor = Color3.fromRGB(82, 216, 238), AccentColor = Color3.fromRGB(242, 248, 255), Style = "Beam",
		BeamColor = Color3.fromRGB(120, 232, 255),
	},
	[6] = {
		Tier = 6, Id = "MagicUnwrapWand", Name = "Magic Unwrap Wand",
		Desc = "North Pole starlight wand pops dozens of gifts at once!",
		Power = 20.0, SwingsPerSec = 2.05, Cost = 3_400_000,
		PrimaryColor = Color3.fromRGB(178, 86, 242), AccentColor = Color3.fromRGB(255, 224, 108), Style = "Wand",
		BeamColor = Color3.fromRGB(214, 138, 255),
	},
	[7] = {
		Tier = 7, Id = "StarlightMegaBeam", Name = "Starlight Mega Beam",
		Desc = "Dual-barrel spinning star cannon! Ultimate unwrapper!",
		Power = 34.0, SwingsPerSec = 2.20, Cost = 26_000_000,
		PrimaryColor = Color3.fromRGB(255, 206, 72), AccentColor = Color3.fromRGB(255, 118, 186), Style = "MegaBeam",
		BeamColor = Color3.fromRGB(255, 226, 112),
	},
}

-- Personal Skills (5 Personal Upgrades)
GameConfig.PERSONAL_ORDER = { "CarryCapacity", "ToyValue", "UnwrapSpeed", "WalkSpeed", "ToyLuck" }
GameConfig.UPGRADES = {
	CarryCapacity = {
		Name = "Carry Capacity", Category = "Personal",
		Desc = "Carry more 3D toys per trip to the Toy Chest (+6/lvl).",
		BaseCost = 50, Growth = 1.76, MaxLevel = 20,
	},
	ToyValue = {
		Name = "Toy Value", Category = "Personal",
		Desc = "Earn +25% more Cash per delivered toy.",
		BaseCost = 85, Growth = 2.02, MaxLevel = 18,
	},
	UnwrapSpeed = {
		Name = "Unwrap Speed", Category = "Personal",
		Desc = "Unwrap gifts +10% faster with any tool.",
		BaseCost = 105, Growth = 1.95, MaxLevel = 15,
	},
	WalkSpeed = {
		Name = "Walk Speed", Category = "Personal",
		Desc = "Zip across the giant Christmas rug faster!",
		BaseCost = 70, Growth = 1.78, MaxLevel = 12,
	},
	ToyLuck = {
		Name = "Toy Luck", Category = "Personal",
		Desc = "Higher chance for Golden (3x) & Crystal (10x) toys!",
		BaseCost = 125, Growth = 2.06, MaxLevel = 14,
	},
}

-- Shared Co-op Living Room Toy-Factory Modules (PlateUp! + Satisfactory cozy loop + Late-Game Money Sinks!)
-- Anyone in the room can contribute & upgrade; the ENTIRE squad shares the living wooden factory!
GameConfig.FACTORY_ORDER = {
	"ConveyorBelt",
	"GiftFeeder",
	"ElfWorkbenches",
	"RibbonSlicer",
	"GoldenPolisher",
	"StarlightArch",
	"ToyTrain",
}

GameConfig.FACTORY_MODULES = {
	ConveyorBelt = {
		Name = "Wooden Conveyor Belt",
		Short = "Belt Mk",
		Desc = "Lay Oak → Brass → Candy-Cane → Starlight conveyor tracks from Sack to Toy Chest!",
		BaseCost = 350, Growth = 12.0, MaxLevel = 4,
		TierNames = { "Oak Wood (Mk1)", "Brass Gear (Mk2)", "Candy-Cane Turbo (Mk3)", "Starlight Express (Mk4)" },
	},
	GiftFeeder = {
		Name = "Gift Input Hopper",
		Short = "Feeder",
		Desc = "Crank-powered wooden feeder pulls bigger gift stacks onto the belt!",
		BaseCost = 450, Growth = 2.45, MaxLevel = 10,
		RequiresBelt = true,
	},
	ElfWorkbenches = {
		Name = "Elf Workbenches",
		Short = "Elves",
		StageTag = "STAGE 2 · ELF ZONE",
		Desc = "6 Parallel Unwrappers! Place in Elf Zone (Sockets 3-8) to unwrap gifts into 3D toys!",
		BaseCost = 320, Growth = 2.65, MaxLevel = 6,
		RequiresBelt = true,
	},
	RibbonSlicer = {
		Name = "Ribbon Slicer Arch",
		Short = "Slicer",
		StageTag = "STAGE 1 · SLICER ZONE",
		Desc = "Pre-Cutter! Place in Slicer Zone (Sockets 1-2) so Elves unwrap boxes 3x faster + Bonus Cash!",
		BaseCost = 1_800, Growth = 2.75, MaxLevel = 8,
		RequiresBelt = true,
	},
	GoldenPolisher = {
		Name = "Golden Polisher Arch",
		Short = "Polisher",
		StageTag = "STAGE 3 · POLISH ZONE",
		Desc = "Place at Socket 9 (after Elves) to polish 3D toys into GOLDEN TOYS (3x Cash)!",
		BaseCost = 14_000, Growth = 2.95, MaxLevel = 8,
		RequiresBelt = true,
	},
	StarlightArch = {
		Name = "Starlight Crystalizer",
		Short = "Crystalizer",
		StageTag = "STAGE 4 · STARLIGHT",
		Desc = "Place at Socket 10 (before Toy Chest) to infuse toys into CRYSTAL TOYS (10x Cash)!",
		BaseCost = 220_000, Growth = 3.40, MaxLevel = 6,
		RequiresBelt = true,
	},
	ToyTrain = {
		Name = "Christmas Express Train",
		Short = "Toy Train",
		Desc = "Late-game miniature train circles the Giant Tree sweeping massive gift hauls (+carriages)!",
		BaseCost = 950_000, Growth = 3.80, MaxLevel = 6,
		RequiresBelt = false,
	},
}

-- Repeatable Late-Game Money Sink: Factory Overdrive Lever (30s of 3x All-Factory Turbo!)
GameConfig.OVERDRIVE_DURATION = 30
GameConfig.OVERDRIVE_BASE_COST = 2_500

-- Backward-compatible key list for DataManager save slots
GameConfig.UPGRADE_ORDER = {
	"CarryCapacity", "ToyValue", "UnwrapSpeed", "WalkSpeed", "ToyLuck",
}

-- Toy Rarities & Archetypes
GameConfig.RARITIES = {
	Normal    = { Id = "Normal",    Label = "Toy",                Mult = 1,  Color = Color3.fromRGB(245, 245, 250) },
	Rare      = { Id = "Rare",      Label = "Golden Toy",         Mult = 3,  Color = Color3.fromRGB(255, 208, 66) },
	Legendary = { Id = "Legendary", Label = "Cosmic Crystal Toy", Mult = 10, Color = Color3.fromRGB(168, 108, 255) },
}

GameConfig.TOY_TYPES = {
	{ Name = "Teddy Bear",        MeshKey = "TeddyBear",   Color = Color3.fromRGB(178, 114, 62) },
	{ Name = "Wooden Train",      MeshKey = "WoodenTrain", Color = Color3.fromRGB(224, 54, 58)  },
	{ Name = "Plush Duck",        MeshKey = "ToyDuck",     Color = Color3.fromRGB(248, 212, 62) },
	{ Name = "Toy Rocket",        MeshKey = "ToyRocket",   Color = Color3.fromRGB(238, 126, 48) },
	{ Name = "Wooden Nutcracker", MeshKey = "Nutcracker",  Color = Color3.fromRGB(196, 42, 48)  },
}

-- Milestones (unwrapped counts)
GameConfig.MILESTONES = {
	{ Target = 250_000,   Label = "250,000 GIFTS UNWRAPPED!", ChestStage = 1 },
	{ Target = 500_000,   Label = "HALFWAY THERE! 500,000 UNWRAPPED!", ChestStage = 2 },
	{ Target = 750_000,   Label = "750,000 GIFTS UNWRAPPED!", ChestStage = 3 },
	{ Target = 900_000,   Label = "FINAL STRETCH! 900,000 UNWRAPPED!", ChestStage = 4 },
	{ Target = 1_000_000, Label = "CHRISTMAS MORNING COMPLETE!", ChestStage = 4 },
}

-- Monetization Catalog (Live Roblox Creator Dashboard IDs — Universe 10790833059)
GameConfig.GAMEPASSES = {
	AutoDeliver  = { Id = 2128820281, Price = 199, Name = "Auto-Deliver Magic",  Desc = "Unwrapped toys fly straight to the Toy Chest automatically!" },
	DoubleSpeed  = { Id = 2129648420, Price = 129, Name = "2x Unwrap Speed",     Desc = "Permanently doubles your manual unwrap speed!" },
	GoldenHelper = { Id = 2129708170, Price = 99,  Name = "Golden Master Elf",   Desc = "Summons a Golden Master Elf boosting the shared factory +35%!" },
	DoubleLuck   = { Id = 2129124277, Price = 79,  Name = "2x Rare Toy Luck",    Desc = "Doubles your chance of Golden (3x) & Crystal (10x) toys!" },
}

GameConfig.DEV_PRODUCTS = {
	Boost15m  = { Id = 3748419056, Price = 3,  Name = "15m 2x Cash & Speed",       Desc = "Personal 2x Cash & Unwrap Speed for 15 minutes!" },
	Event5m   = { Id = 3748419234, Price = 5,  Name = "5m Christmas Magic Event",  Desc = "Triggers Christmas Morning Magic (2x Cash & Luck) for everyone!" },
	Event10m  = { Id = 3748419369, Price = 9,  Name = "10m Christmas Magic Event", Desc = "Triggers 10 minutes of Christmas Morning Magic for the whole room!" },
	Express5K = { Id = 3748419449, Price = 15, Name = "+5,000 Express Unwrap",     Desc = "Instantly unwraps 5,000 gifts with mega fireworks & Cash!" },
}

GameConfig.DONATION_PRODUCTS = {
	{ Key = "Donate5",   Id = 3748420037, Robux = 5,   Label = "5 R$" },
	{ Key = "Donate15",  Id = 3748420171, Robux = 15,  Label = "15 R$" },
	{ Key = "Donate50",  Id = 3748420285, Robux = 50,  Label = "50 R$" },
	{ Key = "Donate100", Id = 3748420398, Robux = 100, Label = "100 R$" },
	{ Key = "Donate500", Id = 3748420508, Robux = 500, Label = "500 R$" },
}

GameConfig.PROMO_CODES = {
	MERRY2026 = { Cash = 600,  BoostSec = 180, Label = "+$600 Cash & 3m 2x Boost!" },
	TOYSTORY  = { Cash = 450,  BoostSec = 120, Label = "+$450 Cash & 2m 2x Boost!" },
	SANTA1M   = { Cash = 1000, BoostSec = 180, Label = "+$1,000 Cash & 3m 2x Boost!" },
	COZYGIFT  = { Cash = 350,  BoostSec = 120, Label = "+$350 Cash & 2m 2x Boost!" },
}

GameConfig.MAGIC_EVENT_INTERVAL = 360
GameConfig.MAGIC_EVENT_DURATION = 90
GameConfig.MYSTERY_INTERVAL = 240
GameConfig.MYSTERY_LIFETIME = 75
GameConfig.MEGA_CRATE_INTERVAL = 210 -- Co-op Mega Boss Gift Crate every 3.5 min!
GameConfig.MEGA_CRATE_HP = 5000

-- Formula Helpers
function GameConfig.GetUpgradeCost(key: string, currentLevel: number): number
	local cfg = GameConfig.UPGRADES[key]
	if not cfg or currentLevel >= cfg.MaxLevel then return math.huge end
	return math.floor(cfg.BaseCost * (cfg.Growth ^ currentLevel) + 0.5)
end

function GameConfig.GetFactoryCost(key: string, currentLevel: number): number
	local cfg = GameConfig.FACTORY_MODULES[key]
	if not cfg or currentLevel >= cfg.MaxLevel then return math.huge end
	return math.floor(cfg.BaseCost * (cfg.Growth ^ currentLevel) + 0.5)
end

function GameConfig.GetOverdriveCost(overdriveUses: number, toyValueLevel: number): number
	return math.floor(GameConfig.OVERDRIVE_BASE_COST * (1.42 ^ overdriveUses) * (1.16 ^ toyValueLevel) + 0.5)
end

function GameConfig.GetTool(tier: number)
	return GameConfig.TOOLS[math.clamp(tier, 1, #GameConfig.TOOLS)]
end

function GameConfig.GetCarryCapacity(level: number, notifyBonus: boolean): number
	return 10 + (level * 6) + (notifyBonus and 2 or 0)
end

function GameConfig.GetWalkSpeed(level: number): number
	return 22 + (level * 2.2)
end

function GameConfig.GetUnwrapSpeedMult(level: number, hasDoubleSpeed: boolean, hasBoost: boolean, hasMysterySpeed: boolean): number
	local mult = 1.0 + (level * 0.10)
	if hasDoubleSpeed then mult *= 2.0 end
	if hasBoost then mult *= 2.0 end
	if hasMysterySpeed then mult *= 1.4 end
	return mult
end

function GameConfig.GetToyBaseValue(toyValueLevel: number): number
	return 1.6 * (1.25 ^ toyValueLevel)
end

-- Computes Shared Cozy Toy-Factory output (Gifts/sec & Value Multiplier!)
-- PlateUp! Rule: Closed boxes MUST be unwrapped by Elf Workbenches or Ribbon Slicer Arch before entering Toy Chest!
function GameConfig.GetSharedFactoryStats(fLevels: { [string]: number }, hasGoldenMaster: boolean, inOverdrive: boolean)
	local beltLv = fLevels.ConveyorBelt or 0
	local feederLv = fLevels.GiftFeeder or 0
	local elfLv = fLevels.ElfWorkbenches or 0
	local slicerLv = fLevels.RibbonSlicer or 0
	local polishLv = fLevels.GoldenPolisher or 0
	local starLv = fLevels.StarlightArch or 0
	local trainLv = fLevels.ToyTrain or 0

	local beltSpeedMult = ({ 0, 1.0, 1.75, 2.75, 4.2 })[beltLv + 1] or 4.2
	local feederRate = (beltLv > 0) and ((1.4 + feederLv * 2.2) * (1.24 ^ feederLv) * beltSpeedMult) or 0
	local unwrapCapacity = (elfLv * 3.2 * (1.25 ^ math.max(0, elfLv - 1))) + (slicerLv > 0 and (7.5 * (1.42 ^ slicerLv)) or 0)
	if hasGoldenMaster and beltLv > 0 then
		unwrapCapacity = (unwrapCapacity + 6.0) * 1.35
	end

	-- Effective belt throughput is bottlenecked by unwrapCapacity (PlateUp! cozy bottleneck rule!)
	local beltGPS = math.min(feederRate, unwrapCapacity)
	local isBottlenecked = (beltLv > 0 and feederRate > 0 and unwrapCapacity < feederRate * 0.85)

	-- Late-game Christmas Express Toy Train circles the Giant Tree independently!
	local trainGPS = (trainLv > 0) and (9.5 * trainLv * (1.35 ^ (trainLv - 1))) or 0

	local totalGPS = (beltGPS + trainGPS) * (inOverdrive and 2.5 or 1.0)

	-- Polisher & Crystalizer multiply Cash earned by factory toys!
	local valueMult = 1.0
	if polishLv > 0 then
		valueMult *= (1.0 + polishLv * 0.25) -- up to 3.0x Golden Polish!
	end
	if starLv > 0 then
		valueMult *= (1.0 + starLv * 0.55) -- up to 4.3x * 3.0x = ~13x Crystal!
	end

	return {
		BeltGPS = beltGPS,
		TrainGPS = trainGPS,
		TotalGPS = totalGPS,
		ValueMult = valueMult,
		IsBottlenecked = isBottlenecked,
		NeedsUnwrapper = (beltLv > 0 and unwrapCapacity <= 0),
	}
end

function GameConfig.RollRarity(luckLevel: number, hasDoubleLuck: boolean, inMagicEvent: boolean): string
	local mult = (hasDoubleLuck and 2.0 or 1.0) * (inMagicEvent and 2.0 or 1.0)
	local legChance = math.min(0.18, (0.012 + luckLevel * 0.0065) * mult)
	local rareChance = math.min(0.45, (0.08 + luckLevel * 0.020) * mult)
	local r = math.random()
	if r < legChance then return "Legendary"
	elseif r < legChance + rareChance then return "Rare" end
	return "Normal"
end

function GameConfig.FormatNumber(n: number): string
	local rounded = math.floor(n + 0.5)
	local s = tostring(rounded)
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

function GameConfig.FormatShort(n: number): string
	if n >= 1e9 then return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then return string.format("%.2fM", n / 1e6)
	elseif n >= 1e4 then return string.format("%.1fK", n / 1e3) end
	return GameConfig.FormatNumber(n)
end

return GameConfig

