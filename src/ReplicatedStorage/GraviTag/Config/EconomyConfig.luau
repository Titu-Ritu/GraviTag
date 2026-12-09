--[[
	EconomyConfig
	All Robux products and GraviCoin settings in one place. Prices are PROPOSED
	starting prices; the Robux price shown to players is fetched from
	MarketplaceService whenever an id is configured.

	id = 0 means "not created yet". Create the pass/product in Creator Dashboard
	(Monetization -> Passes / Developer Products), then paste its id here.
	Never invent ids. Unconfigured products show COMING SOON and can't be bought.
]]

local EconomyConfig = {
	CurrencyName = "GraviCoins",
	StartingCoins = 0, -- balance for brand-new players (the owner's grant is in PlayerDataService)
	MaxBoostSeconds = 24 * 60 * 60, -- boost purchases stack up to this cap

	GamePasses = {
		{ key = "VIP", name = "VIP", id = 2037344768, price = 399, description = "VIP nameplate, VIP Aurum trail, VIP Salute emote and +25% GraviCoins from matches." },
		{ key = "DoubleCoins", name = "2x GraviCoins", id = 2037764739, price = 249, description = "Permanently double the GraviCoins you earn from matches." },
		{ key = "DoubleXP", name = "2x XP", id = 2037764741, price = 199, description = "Permanently double the XP you earn from matches." },
		{ key = "PremiumEffects", name = "Premium Effects Pack", id = 2040494310, price = 149, description = "Unlocks the Cyber Pulse trail and Dark Matter gravity effect." },
		{ key = "CustomTagEffects", name = "Custom Tag Effects", id = 2036882757, price = 99, description = "Unlocks Energy Explosion and Shadow Burst tag effects." },
		{ key = "SeasonPremium", name = "Season 1 Premium Pass", id = 2036624811, price = 299, description = "Season 1: Zero Gravity premium track - double GraviCoins from every level-up, plus 250 bonus GraviCoins every 5 levels." },
	},

	CoinPacks = {
		{ key = "Coins500", amount = 500, id = 3718875069, price = 49 },
		{ key = "Coins1200", amount = 1200, id = 3718875148, price = 99 },
		{ key = "Coins3000", amount = 3000, id = 3718875196, price = 199, tag = "POPULAR" },
		{ key = "Coins7000", amount = 7000, id = 3718875232, price = 399 },
		{ key = "Coins16000", amount = 16000, id = 3718875276, price = 799, tag = "BEST VALUE" },
	},

	Boosts = {
		{ key = "XPBoost", name = "2x XP Boost", boost = "xp", minutes = 30, id = 3718875391, price = 49, description = "Double XP for 30 minutes of active match time. Buying again adds time." },
		{ key = "CoinBoost", name = "2x Coin Boost", boost = "coins", minutes = 30, id = 3718875498, price = 49, description = "Double match GraviCoins for 30 minutes of active match time. Buying again adds time." },
	},
}

-- Lookups (only configured ids are indexed)
EconomyConfig.PassByKey = {}
EconomyConfig.PassById = {}
for _, pass in EconomyConfig.GamePasses do
	EconomyConfig.PassByKey[pass.key] = pass
	if pass.id ~= 0 then
		EconomyConfig.PassById[pass.id] = pass
	end
end

EconomyConfig.ProductById = {}
for _, pack in EconomyConfig.CoinPacks do
	pack.kind = "coins"
	if pack.id ~= 0 then
		EconomyConfig.ProductById[pack.id] = pack
	end
end
for _, boost in EconomyConfig.Boosts do
	boost.kind = "boost"
	if boost.id ~= 0 then
		EconomyConfig.ProductById[boost.id] = boost
	end
end

return EconomyConfig
