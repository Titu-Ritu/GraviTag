--[[
	ShopService
	Server-authoritative GraviCoin purchases and equipping. The client only ever
	sends an item id; price, ownership and balance are all checked here.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Cosmetics = require(GraviTag.Config.CosmeticDefinitions)

local PlayerDataService = require(script.Parent.PlayerDataService)
local CosmeticService = require(script.Parent.CosmeticService)
local RateLimiter = require(script.Parent.RateLimiter)

local ShopService = {}

function ShopService.Purchase(player: Player, itemId: any): (boolean, string)
	if typeof(itemId) ~= "string" then
		return false, "Invalid item"
	end
	local item = Cosmetics.ById[itemId]
	if not item or type(item.price) ~= "number" then
		return false, "That item isn't sold for GraviCoins"
	end
	local data = PlayerDataService.Get(player)
	if not data then
		return false, "Your profile is still loading"
	end
	if data.owned[itemId] then
		return false, "You already own " .. item.name
	end
	if data.coins < item.price then
		return false, "Not enough GraviCoins"
	end
	PlayerDataService.Mutate(player, function(profile)
		profile.coins -= item.price
		profile.owned[itemId] = true
	end)
	return true, "Unlocked " .. item.name
end

function ShopService.Equip(player: Player, itemId: any): (boolean, string)
	if typeof(itemId) ~= "string" then
		return false, "Invalid item"
	end
	local item = Cosmetics.ById[itemId]
	local data = PlayerDataService.Get(player)
	if not item or not data then
		return false, "Invalid item"
	end
	if not data.owned[itemId] then
		return false, "You don't own " .. item.name
	end
	PlayerDataService.Mutate(player, function(profile)
		profile.equipped[item.category] = itemId
	end)
	CosmeticService.Apply(player)
	return true, item.name .. " equipped"
end

function ShopService.Init(remotes: Folder)
	remotes.PurchaseItem.OnServerInvoke = function(player, itemId)
		if not RateLimiter.allow(player, "purchase", 0.4) then
			return { ok = false, message = "Slow down" }
		end
		local ok, message = ShopService.Purchase(player, itemId)
		return { ok = ok, message = message }
	end
	remotes.EquipItem.OnServerInvoke = function(player, itemId)
		if not RateLimiter.allow(player, "equip", 0.2) then
			return { ok = false, message = "Slow down" }
		end
		local ok, message = ShopService.Equip(player, itemId)
		return { ok = ok, message = message }
	end
end

return ShopService
