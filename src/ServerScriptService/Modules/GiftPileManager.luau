--!strict
-- GiftPileManager: Manages 1,000,000 Gift Pile (695 carvable blocks), Toy Chest 4-stage 3D toy filling, Milestones & Victory

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local GiftPileManager = {}

GiftPileManager.GiftsLeft = GameConfig.TOTAL_GIFTS
GiftPileManager.ElapsedSeconds = 0
GiftPileManager.NextMilestoneIndex = 1
GiftPileManager.Completed = false

local giftBlocks: { [number]: BasePart } = {}
local hiddenCount = 0
local chestStages: { [number]: Folder } = {}
local revealedChestStage = 0

local onMilestoneCallback: ((number, string) -> ())? = nil
local onVictoryCallback: (() -> ())? = nil
local onPileChangedCallback: ((number, number) -> ())? = nil

function GiftPileManager.Init(callbacks: { OnMilestone: (number, string) -> (), OnVictory: () -> (), OnPileChanged: (number, number) -> () })
	onMilestoneCallback = callbacks.OnMilestone
	onVictoryCallback = callbacks.OnVictory
	onPileChangedCallback = callbacks.OnPileChanged

	local room = Workspace:WaitForChild("LivingRoom")
	local pile = room:WaitForChild("GiftPile")
	table.clear(giftBlocks)

	for _, child in ipairs(pile:GetChildren()) do
		if child:IsA("BasePart") then
			local idx = child:GetAttribute("BlockIndex")
			if type(idx) == "number" then
				giftBlocks[idx] = child
			end
		end
	end

	local chest = room:FindFirstChild("ToyChest")
	if chest then
		local fillFolder = chest:FindFirstChild("FillStages")
		if fillFolder then
			for stage = 1, 4 do
				local sf = fillFolder:FindFirstChild("Stage_" .. stage)
				if sf and sf:IsA("Folder") then
					chestStages[stage] = sf
				end
			end
		end
	end
end

local function setBlockVisible(idx: number, visible: boolean)
	local block = giftBlocks[idx]
	if not block then return end
	block.Transparency = visible and 0 or 1
	block.CanCollide = visible
	local rib = block:FindFirstChild("Ribbon")
	if rib and rib:IsA("BasePart") then
		rib.Transparency = visible and 0 or 1
	end
end

local function updateToyChestStages(unwrapped: number)
	local frac = unwrapped / GameConfig.TOTAL_GIFTS
	local targetStage = 0
	if frac >= 0.90 then
		targetStage = 4
	elseif frac >= 0.75 then
		targetStage = 3
	elseif frac >= 0.50 then
		targetStage = 2
	elseif frac >= 0.25 then
		targetStage = 1
	end

	if targetStage == revealedChestStage then
		return
	end

	for stage = 1, 4 do
		local sf = chestStages[stage]
		if sf then
			local show = (stage <= targetStage)
			for _, p in ipairs(sf:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Transparency = show and 0 or 1
				end
			end
		end
	end
	revealedChestStage = targetStage
end

local function syncCarvedBlocks()
	local unwrapped = GameConfig.TOTAL_GIFTS - GiftPileManager.GiftsLeft
	local desiredHidden = math.clamp(math.floor((unwrapped / GameConfig.TOTAL_GIFTS) * GameConfig.BLOCK_COUNT), 0, GameConfig.BLOCK_COUNT)
	if GiftPileManager.GiftsLeft <= 0 then
		desiredHidden = GameConfig.BLOCK_COUNT
	end

	if desiredHidden > hiddenCount then
		for i = hiddenCount + 1, desiredHidden do
			setBlockVisible(i, false)
		end
	elseif desiredHidden < hiddenCount then
		for i = desiredHidden + 1, hiddenCount do
			setBlockVisible(i, true)
		end
	end
	hiddenCount = desiredHidden
	updateToyChestStages(unwrapped)
end

-- Restores the 695-block mountain proportionally for a loaded save slot & fast-forwards NextMilestoneIndex!
function GiftPileManager.RestoreMountainToGiftsLeft(targetGiftsLeft: number, elapsedSec: number?)
	GiftPileManager.GiftsLeft = math.clamp(math.floor(targetGiftsLeft), 0, GameConfig.TOTAL_GIFTS)
	GiftPileManager.ElapsedSeconds = math.max(0, elapsedSec or 0)
	GiftPileManager.Completed = (GiftPileManager.GiftsLeft <= 0)

	local unwrapped = GameConfig.TOTAL_GIFTS - GiftPileManager.GiftsLeft
	-- Fast-forward NextMilestoneIndex past already-reached milestones (Playbook #2)
	local nextIdx = 1
	while nextIdx <= #GameConfig.MILESTONES and unwrapped >= GameConfig.MILESTONES[nextIdx].Target do
		nextIdx += 1
	end
	GiftPileManager.NextMilestoneIndex = nextIdx

	-- Reset all blocks cleanly then carve proportionally
	hiddenCount = 0
	for i = 1, GameConfig.BLOCK_COUNT do
		setBlockVisible(i, true)
	end
	revealedChestStage = -1
	syncCarvedBlocks()

	if onPileChangedCallback then
		onPileChangedCallback(GiftPileManager.GiftsLeft, GiftPileManager.ElapsedSeconds)
	end
end

function GiftPileManager.DeductGifts(amount: number): number
	if GiftPileManager.Completed or amount <= 0 then
		return 0
	end
	local actual = math.min(GiftPileManager.GiftsLeft, amount)
	GiftPileManager.GiftsLeft -= actual
	syncCarvedBlocks()

	local unwrapped = GameConfig.TOTAL_GIFTS - GiftPileManager.GiftsLeft

	-- Check milestones
	while GiftPileManager.NextMilestoneIndex <= #GameConfig.MILESTONES do
		local ms = GameConfig.MILESTONES[GiftPileManager.NextMilestoneIndex]
		if unwrapped >= ms.Target then
			GiftPileManager.NextMilestoneIndex += 1
			if ms.Target >= GameConfig.TOTAL_GIFTS then
				GiftPileManager.Completed = true
				if onVictoryCallback then
					onVictoryCallback()
				end
			else
				if onMilestoneCallback then
					onMilestoneCallback(ms.Target, ms.Label)
				end
			end
		else
			break
		end
	end

	if onPileChangedCallback then
		onPileChangedCallback(GiftPileManager.GiftsLeft, GiftPileManager.ElapsedSeconds)
	end

	return actual
end

function GiftPileManager.GetSampleGiftPosition(): Vector3
	-- Returns a position on one of the currently visible outer gift blocks for crisp VFX!
	local startIdx = math.clamp(hiddenCount + 1, 1, GameConfig.BLOCK_COUNT)
	local pickIdx = math.min(GameConfig.BLOCK_COUNT, startIdx + math.random(0, 24))
	local block = giftBlocks[pickIdx]
	if block then
		return block.Position + Vector3.new(0, block.Size.Y * 0.5, 0)
	end
	return GameConfig.TREE_CENTER + Vector3.new(math.random(-40, 40), 8, math.random(-40, 40))
end

return GiftPileManager
