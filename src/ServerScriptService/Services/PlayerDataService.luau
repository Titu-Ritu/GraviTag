--[[
	PlayerDataService
	Loads, holds and saves each player's persistent profile.

	  * UpdateAsync with a session lock (jobId + timestamp) so two servers never
	    write the same profile; stale locks expire after SESSION_TIMEOUT.
	  * If a load fails, the player gets a temporary profile that is NEVER saved,
	    so a DataStore outage can't wipe real progress.
	  * Autosave, save on leave, and save on shutdown (BindToClose).

	Studio: enable Game Settings -> Security -> "Enable Studio Access to API
	Services" to test saving. Without it, profiles are temporary (warned once).
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local EconomyConfig = require(GraviTag.Config.EconomyConfig)
local Cosmetics = require(GraviTag.Config.CosmeticDefinitions)
local Signal = require(GraviTag.Shared.Signal)

local STORE_NAME = "GraviTagPlayerData_v1"
local SESSION_TIMEOUT = 300
local AUTOSAVE_INTERVAL = 120
local MAX_RECEIPTS = 100

-- The game owner (chiquitinconpatas) gets a one-time balance; everyone else starts
-- with EconomyConfig.StartingCoins. Server-only, so no client can claim it.
local OWNER_USER_ID = 71814187
local OWNER_STARTING_COINS = 100000

local PlayerDataService = {}
PlayerDataService.Changed = Signal.new() -- (player, data)
PlayerDataService.Loaded = Signal.new() -- (player, data)

local profiles = {} -- [Player] = { data, canSave, key }
local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[PlayerData] DataStore unavailable:", result)
	end
end

local function defaultData()
	local data = {
		version = 1,
		coins = EconomyConfig.StartingCoins,
		xp = 0,
		level = 1,
		owned = {},
		equipped = {},
		passes = {},
		boosts = { xpSeconds = 0, coinsSeconds = 0 },
		receipts = {},
		receiptOrder = {},
		stats = { rounds = 0, wins = 0, tags = 0 },
	}
	for _, item in Cosmetics.Items do
		if item.default then
			data.owned[item.id] = true
			data.equipped[item.category] = item.id
		end
	end
	return data
end

-- Tops the owner up to OWNER_STARTING_COINS once; the flag stops it refilling every join.
local function grantOwnerCoins(player: Player, data)
	if player.UserId == OWNER_USER_ID and not data.ownerCoinsGranted then
		data.coins = math.max(data.coins, OWNER_STARTING_COINS)
		data.ownerCoinsGranted = true
	end
	return data
end

-- Fill in fields added after a profile was first saved.
local function reconcile(data)
	for key, value in defaultData() do
		if data[key] == nil then
			data[key] = value
		end
	end
	for _, item in Cosmetics.Items do
		if item.default then
			data.owned[item.id] = true
			if data.equipped[item.category] == nil then
				data.equipped[item.category] = item.id
			end
		end
		-- exclusive rank rewards for levels already reached (also covers rewards added later)
		if item.unlockLevel and data.level >= item.unlockLevel then
			data.owned[item.id] = true
		end
	end
	return data
end

local function loadProfile(player: Player)
	local key = "player_" .. player.UserId
	if not store then
		return grantOwnerCoins(player, reconcile(defaultData())), false
	end

	for attempt = 1, 5 do
		local lockedElsewhere = false
		local loaded = nil
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old)
				if old and old.session and old.session.jobId ~= game.JobId
					and os.time() - (old.session.time or 0) < SESSION_TIMEOUT
					and attempt < 5 then
					lockedElsewhere = true
					return nil -- cancel: another server still owns this profile
				end
				local data = grantOwnerCoins(player, reconcile(old or defaultData()))
				data.session = { jobId = game.JobId, time = os.time() }
				loaded = data
				return data
			end)
		end)
		if ok and loaded then
			return loaded, true
		elseif ok and lockedElsewhere then
			task.wait(4)
		else
			warn(("[PlayerData] load attempt %d for %s failed: %s"):format(attempt, player.Name, tostring(err)))
			if tostring(err):find("StudioAccessToApisNotAllowed") or tostring(err):find("403") then
				break
			end
			task.wait(attempt)
		end
		if not player.Parent then
			return nil, false
		end
	end
	warn("[PlayerData] using a temporary (unsaved) profile for " .. player.Name)
	return grantOwnerCoins(player, reconcile(defaultData())), false
end

local function saveProfile(player: Player, release: boolean): boolean
	local profile = profiles[player]
	if not profile or not profile.canSave or not store then
		return false
	end
	local data = profile.data
	local ok, err = pcall(function()
		store:UpdateAsync(profile.key, function(old)
			if old and old.session and old.session.jobId ~= game.JobId then
				return nil -- we lost the session lock; never overwrite another server
			end
			data.session = if release then nil else { jobId = game.JobId, time = os.time() }
			return data
		end)
	end)
	if not ok then
		warn(("[PlayerData] save for %s failed: %s"):format(player.Name, tostring(err)))
	end
	return ok
end

-- Public API ---------------------------------------------------------------------

function PlayerDataService.Get(player: Player)
	local profile = profiles[player]
	return profile and profile.data
end

function PlayerDataService.WaitFor(player: Player, timeout: number?)
	local deadline = os.clock() + (timeout or 15)
	while player.Parent and not profiles[player] and os.clock() < deadline do
		task.wait(0.1)
	end
	return PlayerDataService.Get(player)
end

function PlayerDataService.CanSave(player: Player): boolean
	local profile = profiles[player]
	return profile ~= nil and profile.canSave
end

-- All writes go through here so the client snapshot always stays in sync.
function PlayerDataService.Mutate(player: Player, mutator: (any) -> ())
	local data = PlayerDataService.Get(player)
	if not data then
		return false
	end
	mutator(data)
	PlayerDataService.Changed:Fire(player, data)
	return true
end

function PlayerDataService.RecordReceipt(data, purchaseId: string)
	data.receipts[purchaseId] = os.time()
	table.insert(data.receiptOrder, purchaseId)
	while #data.receiptOrder > MAX_RECEIPTS do
		local oldest = table.remove(data.receiptOrder, 1)
		data.receipts[oldest] = nil
	end
end

function PlayerDataService.SaveNow(player: Player): boolean
	return saveProfile(player, false)
end

-- What the client is allowed to see.
function PlayerDataService.Snapshot(player: Player)
	local data = PlayerDataService.Get(player)
	if not data then
		return nil
	end
	return {
		coins = data.coins,
		xp = data.xp,
		level = data.level,
		owned = table.clone(data.owned),
		equipped = table.clone(data.equipped),
		passes = table.clone(data.passes),
		boosts = table.clone(data.boosts),
		saving = PlayerDataService.CanSave(player),
	}
end

function PlayerDataService.Init()
	local function onPlayerAdded(player: Player)
		local data, canSave = loadProfile(player)
		if not data or not player.Parent then
			return
		end
		profiles[player] = { data = data, canSave = canSave, key = "player_" .. player.UserId }
		player:SetAttribute("Coins", data.coins)
		player:SetAttribute("Level", data.level)
		PlayerDataService.Loaded:Fire(player, data)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		saveProfile(player, true)
		profiles[player] = nil
	end)

	PlayerDataService.Changed:Connect(function(player, data)
		player:SetAttribute("Coins", data.coins)
		player:SetAttribute("Level", data.level)
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for player in profiles do
				task.spawn(saveProfile, player, false)
			end
		end
	end)

	game:BindToClose(function()
		if RunService:IsStudio() and not store then
			return
		end
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				saveProfile(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerDataService
