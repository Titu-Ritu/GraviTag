--[[
	GraviTagServer
	Server entry point: initialises every service and the profile remotes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotes = ReplicatedStorage:WaitForChild("GraviTag"):WaitForChild("Remotes")
local Services = script.Parent:WaitForChild("Services")

local PlayerDataService = require(Services.PlayerDataService)
local CosmeticService = require(Services.CosmeticService)
local ShopService = require(Services.ShopService)
local MonetizationService = require(Services.MonetizationService)
local MatchService = require(Services.MatchService)
local ProgressionService = require(Services.ProgressionService)

PlayerDataService.Init()
CosmeticService.Init()
ShopService.Init(remotes)
MonetizationService.Init(remotes)
MatchService.Init(remotes)
ProgressionService.Init()

remotes.GetProfile.OnServerInvoke = function(player)
	return PlayerDataService.Snapshot(player)
end

-- Push every profile change to its owner so the UI stays in sync.
PlayerDataService.Changed:Connect(function(player)
	remotes.ProfileUpdated:FireClient(player, PlayerDataService.Snapshot(player))
end)
PlayerDataService.Loaded:Connect(function(player)
	remotes.ProfileUpdated:FireClient(player, PlayerDataService.Snapshot(player))
	if not PlayerDataService.CanSave(player) then
		remotes.Notify:FireClient(player, "Progress is not being saved this session", "warning")
	end
end)
