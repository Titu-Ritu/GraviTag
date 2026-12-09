--[[
	MonetizationService
	Robux purchases. Paid goods are only ever granted from Roblox's own signals:

	  * Developer products -> MarketplaceService.ProcessReceipt (idempotent: each
	    PurchaseId is recorded in the profile and saved before reporting success)
	  * Game passes -> UserOwnsGamePassAsync, checked on join and after
	    PromptGamePassPurchaseFinished

	Nothing here trusts a client event. Products with id = 0 are not configured
	yet and are ignored.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local EconomyConfig = require(GraviTag.Config.EconomyConfig)
local Cosmetics = require(GraviTag.Config.CosmeticDefinitions)

local PlayerDataService = require(script.Parent.PlayerDataService)
local CosmeticService = require(script.Parent.CosmeticService)

local MonetizationService = {}
local notifyRemote: RemoteEvent

local function grantPass(player: Player, pass)
	PlayerDataService.Mutate(player, function(data)
		data.passes[pass.key] = true
		for _, item in Cosmetics.Items do
			if item.pass == pass.key then
				data.owned[item.id] = true
			end
		end
	end)
	CosmeticService.Apply(player)
end

local function refreshPasses(player: Player)
	for _, pass in EconomyConfig.GamePasses do
		if pass.id ~= 0 then
			local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.id)
			if ok and owns then
				grantPass(player, pass)
			end
		end
	end
end

local function processReceipt(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- Roblox retries next time they join
	end
	local data = PlayerDataService.WaitFor(player, 15)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if data.receipts[receipt.PurchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- already granted earlier
	end

	local product = EconomyConfig.ProductById[receipt.ProductId]
	if not product then
		warn("[Monetization] receipt for unknown product id " .. tostring(receipt.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	PlayerDataService.Mutate(player, function(profile)
		if product.kind == "coins" then
			profile.coins += product.amount
		elseif product.kind == "boost" then
			local field = product.boost .. "Seconds"
			profile.boosts[field] = math.min((profile.boosts[field] or 0) + product.minutes * 60, EconomyConfig.MaxBoostSeconds)
		end
		PlayerDataService.RecordReceipt(profile, receipt.PurchaseId)
	end)

	-- Only confirm once the grant is safely stored (Studio test sessions without
	-- DataStore access are allowed through so purchase flows can be tested).
	if PlayerDataService.SaveNow(player) or (RunService:IsStudio() and not PlayerDataService.CanSave(player)) then
		local message = if product.kind == "coins"
			then ("+%d GraviCoins"):format(product.amount)
			else product.name .. " activated"
		notifyRemote:FireClient(player, message, "success")
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function MonetizationService.Init(remotes: Folder)
	notifyRemote = remotes.Notify
	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		local pass = EconomyConfig.PassById[passId]
		if not purchased or not pass then
			return
		end
		-- verify with Roblox rather than trusting the event alone
		local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId)
		if ok and owns then
			grantPass(player, pass)
			notifyRemote:FireClient(player, pass.name .. " unlocked!", "success")
		end
	end)

	PlayerDataService.Loaded:Connect(function(player)
		refreshPasses(player)
	end)
end

return MonetizationService
