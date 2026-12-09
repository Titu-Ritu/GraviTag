-- Game modes shown on the PLAY screen. Only `available` modes can be joined.
-- This module is sent to every player, so upcoming modes are only anonymous
-- placeholders here (the PLAY screen shows them blurred). Their real names and
-- plans live server-only in ServerStorage.UpcomingModes until they launch.
local ModeConfig = {
	-- Studio playtests only: a queue starts after this many seconds with whoever is
	-- in it, so matches can be tested solo. Live servers always wait for a full lobby.
	StudioQuickStart = 8,

	Modes = {
		{
			id = "Classic",
			name = "CLASSIC TAG",
			description = "One player is IT. Tag someone to pass it on. Spend the least time as the tagger to win up to 60 GraviCoins.",
			available = true,
			map = "NeonBox", -- compact enclosed arena; every wall and the ceiling is climbable
			mapName = "NEON BOX",
			banner = "rbxassetid://75663688632808", -- PLAY screen card art: a tagger chasing a runner in Neon Box
			-- part of the image to show, in its stored pixels (Roblox keeps it at 1024 x 374):
			-- x, y, width, height. Keeps the chase on the right, clear of the title.
			bannerRect = { 84, 62, 618, 226 },
			players = "1V1 / 4 / 6 / 8 PLAYERS",
			length = "2-3 MIN ROUNDS",
			-- One tagger per match. Smaller lobbies give the tagger more speed so they
			-- can still catch someone (1.2 = 20% faster walking and sprinting).
			-- `label` replaces "<size> PLAYERS" on buttons; `placeRewards` overrides the
			-- mode's (1v1 only pays the winner, so two players can't farm 2nd place), and
			-- `roundLength` the mode's round length in seconds (1v1 rounds are shorter).
			lobbies = {
				{ size = 2, taggerSpeed = 1.25, label = "1V1", placeRewards = { 50 }, roundLength = 120 },
				{ size = 4, taggerSpeed = 1.2 },
				{ size = 6, taggerSpeed = 1.12 },
				{ size = 8, taggerSpeed = 1.05 },
			},
			roundLength = 180, -- seconds, counted from the tagger's release
			releaseDelay = 5, -- tagger is held at spawn while runners scatter
			tagRange = 5.5, -- studs between characters
			tagBackImmunity = 2, -- after you tag someone, seconds before they can tag you back
			-- GraviCoins by place at the end of the round. Players are ranked by total
			-- time spent as the tagger, least time first; tied times share a place.
			placeRewards = { 50, 35, 25 },
			-- GraviCoins every player still in the match at the end gets, on top of any place reward
			finishReward = 10,
			-- Seconds taken off the starting tagger's total, since they didn't choose to be IT.
			firstTaggerCredit = 5,
		},
		{
			id = "Practice",
			name = "FREE PRACTICE",
			description = "Your own private arena. No tagger, no timer - just run around.",
			available = true,
			practice = true, -- solo: one player per copy of the map, no rounds or rewards
			map = "NeonBox",
			mapName = "NEON BOX",
		},
		{ id = "Upcoming1", name = "???", available = false },
		{ id = "Upcoming2", name = "???", available = false },
		{ id = "Upcoming3", name = "???", available = false },
		{ id = "Upcoming4", name = "???", available = false },
	},
}

ModeConfig.ById = {}
for _, mode in ModeConfig.Modes do
	ModeConfig.ById[mode.id] = mode
end

return ModeConfig
