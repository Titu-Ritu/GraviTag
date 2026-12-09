--[[
	ProgressionService
	Turns a finished round into GraviCoins and XP for one player and applies it:

	  * base coins (place + finishing) and base XP (finishing, place, tags made,
	    untouchable bonus) from MatchService
	  * pass and boost bonuses from ProgressionConfig, added together; active boosts
	    spend the round's match time
	  * level-ups, with level-up GraviCoins (doubled, plus a milestone bonus, for
	    Season 1 Premium Pass owners), and Exclusive rank rewards unlocked
	    (CosmeticDefinitions unlockLevel)

	Returns a breakdown the client shows on the results screen. Also keeps the
	player list's Level / Rank leaderboard (leaderstats) up to date.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Progression = require(GraviTag.Config.ProgressionConfig)
local Cosmetics = require(GraviTag.Config.CosmeticDefinitions)

local PlayerDataService = require(script.Parent.PlayerDataService)

local ProgressionService = {}

-- Sums the bonuses this profile has right now; returns the total and their labels.
local function bonusesFor(data, list): (number, { string })
	local total, labels = 0, {}
	for _, bonus in list do
		local active = if bonus.source == "pass"
			then data.passes[bonus.key] == true
			else (data.boosts[bonus.key] or 0) > 0
		if active then
			total += bonus.amount
			table.insert(labels, bonus.label)
		end
	end
	return total, labels
end

-- round: { baseCoins, place, tags, untouchable, seconds }
function ProgressionService.AwardRound(player: Player, round)
	local breakdown = nil
	PlayerDataService.Mutate(player, function(data)
		local coinBonus, coinLabels = bonusesFor(data, Progression.CoinBonuses)
		local xpBonus, xpLabels = bonusesFor(data, Progression.XPBonuses)

		local baseXP = Progression.FinishXP
			+ (Progression.PlaceXP[round.place] or 0)
			+ round.tags * Progression.TagXP
			+ (if round.untouchable then Progression.UntouchableXP else 0)
		local coins = math.round(round.baseCoins * (1 + coinBonus))
		local xp = math.round(baseXP * (1 + xpBonus))

		-- boosts last "N minutes of match time": this round used some up
		for _, field in { "coinsSeconds", "xpSeconds" } do
			data.boosts[field] = math.max(0, (data.boosts[field] or 0) - round.seconds)
		end

		-- XP and level-ups
		local startLevel = data.level
		local premium = data.passes.SeasonPremium == true
		local levelCoins = 0
		data.xp += xp
		while data.level < Progression.MaxLevel and data.xp >= Progression.xpToNext(data.level) do
			data.xp -= Progression.xpToNext(data.level)
			data.level += 1
			levelCoins += Progression.levelUpCoins(data.level, premium)
		end
		if data.level >= Progression.MaxLevel then
			data.xp = 0
		end
		data.coins += coins + levelCoins

		-- exclusive rank rewards for the levels just reached
		local unlocked = {}
		for _, item in Cosmetics.Items do
			if item.unlockLevel and item.unlockLevel > startLevel and item.unlockLevel <= data.level then
				data.owned[item.id] = true
				table.insert(unlocked, item.name)
			end
		end
		local newRank = Progression.rankFor(data.level)

		breakdown = {
			baseCoins = round.baseCoins,
			coins = coins,
			coinBonuses = coinLabels,
			baseXP = baseXP,
			xp = xp,
			xpBonuses = xpLabels,
			startLevel = startLevel,
			startXP = 0, -- filled in below
			level = data.level,
			xpInto = data.xp,
			levelCoins = levelCoins,
			premium = premium,
			rankUp = if newRank ~= Progression.rankFor(startLevel) then newRank.name else nil,
			unlocked = unlocked,
		}
		-- where the XP bar started, so the client can animate it filling
		local before = data.xp - xp
		local level = data.level
		while before < 0 and level > startLevel do
			level -= 1
			before += Progression.xpToNext(level)
		end
		breakdown.startXP = math.max(before, 0)
	end)
	return breakdown
end

-- Level and Rank in the player list, for everyone on the server to see.
function ProgressionService.Init()
	local function hookPlayer(player: Player)
		local stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local level = Instance.new("IntValue")
		level.Name = "Level"
		level.Parent = stats
		local rank = Instance.new("StringValue")
		rank.Name = "Rank"
		rank.Parent = stats
		local function refresh()
			local current = player:GetAttribute("Level") or 1 -- set by PlayerDataService
			level.Value = current
			rank.Value = Progression.rankFor(current).name
		end
		player:GetAttributeChangedSignal("Level"):Connect(refresh)
		refresh()
		stats.Parent = player
	end
	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end
end

return ProgressionService
