--[[
	SurfaceQuery
	Shared raycasting for movement. Ignores every player character and the
	GraviTagEffects folder, and only hits collidable geometry.

	A part opts out of gravity attachment with the attribute NoGravity = true.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local SurfaceQuery = {}

local EFFECTS_FOLDER_NAME = "GraviTagEffects"

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true
params.RespectCanCollide = true

local function refreshFilter()
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	local effects = Workspace:FindFirstChild(EFFECTS_FOLDER_NAME)
	if effects then
		table.insert(list, effects)
	end
	params.FilterDescendantsInstances = list
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(refreshFilter)
	player.CharacterRemoving:Connect(function()
		task.defer(refreshFilter)
	end)
end

for _, player in Players:GetPlayers() do
	watchPlayer(player)
end
Players.PlayerAdded:Connect(watchPlayer)
Players.PlayerRemoving:Connect(function()
	task.defer(refreshFilter)
end)

function SurfaceQuery.getEffectsFolder(): Folder
	local folder = Workspace:FindFirstChild(EFFECTS_FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = EFFECTS_FOLDER_NAME
		folder.Parent = Workspace
		refreshFilter()
	end
	return folder
end

function SurfaceQuery.refresh()
	refreshFilter()
end

function SurfaceQuery.cast(origin: Vector3, direction: Vector3): RaycastResult?
	return Workspace:Raycast(origin, direction, params)
end

function SurfaceQuery.isGravitySurface(result: RaycastResult?): boolean
	if not result then
		return false
	end
	local instance = result.Instance
	if instance:GetAttribute("NoGravity") then
		return false
	end
	if instance:IsA("BasePart") and instance.Transparency >= 1 and not instance:IsA("Terrain") then
		return false -- invisible boundaries are never climbable
	end
	return true
end

refreshFilter()

return SurfaceQuery
