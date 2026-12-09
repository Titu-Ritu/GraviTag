-- Per-player cooldowns for remote requests.
local Players = game:GetService("Players")

local RateLimiter = {}
local lastCall = {} -- [Player] = { [key] = clock }

function RateLimiter.allow(player: Player, key: string, interval: number): boolean
	local calls = lastCall[player]
	if not calls then
		calls = {}
		lastCall[player] = calls
	end
	local now = os.clock()
	if calls[key] and now - calls[key] < interval then
		return false
	end
	calls[key] = now
	return true
end

Players.PlayerRemoving:Connect(function(player)
	lastCall[player] = nil
end)

return RateLimiter
