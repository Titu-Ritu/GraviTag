--[[
	ProfileClient
	Read-only mirror of the server profile (coins, owned/equipped cosmetics,
	passes). The server pushes a fresh snapshot after every change; requests
	go through the remotes and are validated server-side.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Signal = require(GraviTag.Shared.Signal)
local remotes = GraviTag:WaitForChild("Remotes")

local ProfileClient = {}
ProfileClient.__index = ProfileClient

function ProfileClient.new()
	local self = setmetatable({}, ProfileClient)
	self.data = nil
	self.Changed = Signal.new()
	self.Notified = Signal.new() -- (message, kind)
	self.MatchEvent = Signal.new() -- (kind, data) queue / match updates, see MatchService
	return self
end

function ProfileClient:Start()
	remotes.ProfileUpdated.OnClientEvent:Connect(function(snapshot)
		if snapshot then
			self.data = snapshot
			self.Changed:Fire(snapshot)
		end
	end)
	remotes.Notify.OnClientEvent:Connect(function(message, kind)
		self.Notified:Fire(message, kind)
	end)
	remotes:WaitForChild("MatchEvent").OnClientEvent:Connect(function(kind, data)
		self.MatchEvent:Fire(kind, data or {})
	end)
	task.spawn(function()
		while not self.data do
			local ok, snapshot = pcall(remotes.GetProfile.InvokeServer, remotes.GetProfile)
			if ok and snapshot and not self.data then
				self.data = snapshot
				self.Changed:Fire(snapshot)
			end
			task.wait(0.5)
		end
	end)
end

function ProfileClient:Owns(itemId: string): boolean
	return self.data ~= nil and self.data.owned[itemId] == true
end

function ProfileClient:IsEquipped(item): boolean
	return self.data ~= nil and self.data.equipped[item.category] == item.id
end

function ProfileClient:Coins(): number
	return if self.data then self.data.coins else 0
end

function ProfileClient:OwnsPass(key: string): boolean
	return self.data ~= nil and self.data.passes[key] == true
end

local function invoke(remote: RemoteFunction, ...)
	local ok, result = pcall(remote.InvokeServer, remote, ...)
	if ok and type(result) == "table" then
		return result
	end
	return { ok = false, message = "Couldn't reach the server" }
end

function ProfileClient:Purchase(itemId: string)
	return invoke(remotes.PurchaseItem, itemId)
end

function ProfileClient:Equip(itemId: string)
	return invoke(remotes.EquipItem, itemId)
end

function ProfileClient:JoinMode(modeId: string, lobbySize: number)
	return invoke(remotes.JoinMode, modeId, lobbySize)
end

function ProfileClient:StartPractice()
	return invoke(remotes:WaitForChild("StartPractice"))
end

function ProfileClient:LeaveQueue()
	return invoke(remotes:WaitForChild("LeaveQueue"))
end

function ProfileClient:ReturnToLobby()
	return invoke(remotes.ReturnToLobby)
end

return ProfileClient
