--[[
	ProgressionConfig
	XP, levels, ranks and reward bonuses, in one place (ProgressionService applies
	them on the server; the menus read them to show progress).

	XP is earned only by finishing Classic Tag rounds. A profile stores `level` and
	`xp` = progress into the current level.

	Bonuses from passes and boosts ADD together (VIP + 2x pass + boost = +225%,
	i.e. 3.25x), so stacking everything never runs away with the economy.
]]

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local ProgressionConfig = {
	-- XP from one Classic Tag round (only players still in the match at the end)
	FinishXP = 50,
	PlaceXP = { 100, 70, 50 }, -- 1st / 2nd / 3rd (by least time as the tagger)
	TagXP = 15, -- each time you tag someone
	UntouchableXP = 40, -- never the tagger all round

	MaxLevel = 100,

	-- GraviCoins for levelling up
	LevelUpCoins = 25, -- every level
	MilestoneEvery = 5,
	MilestoneCoins = 150, -- extra on every 5th level

	-- Season 1 Premium Pass: the premium reward track
	PremiumLevelUpMultiplier = 2, -- level-up coins doubled
	PremiumMilestoneCoins = 250, -- extra on every 5th level, on top of the normal milestone

	-- Match reward bonuses (fractions of the base reward, added together)
	CoinBonuses = {
		{ key = "VIP", source = "pass", amount = 0.25, label = "VIP +25%" },
		{ key = "DoubleCoins", source = "pass", amount = 1, label = "2x GraviCoins" },
		{ key = "coinsSeconds", source = "boost", amount = 1, label = "2x Coin Boost" },
	},
	XPBonuses = {
		{ key = "DoubleXP", source = "pass", amount = 1, label = "2x XP" },
		{ key = "xpSeconds", source = "boost", amount = 1, label = "2x XP Boost" },
	},

	-- Ranks: the highest one whose level you've reached
	Ranks = {
		{ level = 1, name = "Grounded", color = rgb(170, 182, 205) },
		{ level = 5, name = "Drifter", color = rgb(120, 220, 255) },
		{ level = 10, name = "Skywalker", color = rgb(0, 210, 255) },
		{ level = 20, name = "Orbiter", color = rgb(60, 150, 255) },
		{ level = 35, name = "Gravity Bender", color = rgb(175, 95, 255) },
		{ level = 50, name = "Event Horizon", color = rgb(255, 120, 220) },
		{ level = 75, name = "Zero-G Legend", color = rgb(255, 190, 40) },
	},
}

-- XP needed to go from `level` to the next one: 100, 125, 150, ...
function ProgressionConfig.xpToNext(level: number): number
	return 100 + (level - 1) * 25
end

function ProgressionConfig.rankFor(level: number)
	local current = ProgressionConfig.Ranks[1]
	for _, rank in ProgressionConfig.Ranks do
		if level >= rank.level then
			current = rank
		end
	end
	return current
end

-- GraviCoins for reaching `level`, with or without the Season 1 Premium Pass.
function ProgressionConfig.levelUpCoins(level: number, premium: boolean): number
	local coins = ProgressionConfig.LevelUpCoins * (if premium then ProgressionConfig.PremiumLevelUpMultiplier else 1)
	if level % ProgressionConfig.MilestoneEvery == 0 then
		coins += ProgressionConfig.MilestoneCoins + (if premium then ProgressionConfig.PremiumMilestoneCoins else 0)
	end
	return coins
end

return ProgressionConfig
