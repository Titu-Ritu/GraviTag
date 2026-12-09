--[[
	EffectPreview
	Card art for Gravity Effects and Tag Effects: the same mid-sprint character as
	the trail cards, on a small floor tile, with the real effect from CosmeticFX.

	  * Gravity effects burst on the floor at the runner's feet.
	  * Tag effects go off around the runner's body (as if they were just tagged).

	Cards show one frozen frame; the zoom view loops the full animation.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CosmeticFX = require(ReplicatedStorage:WaitForChild("GraviTag").Shared.CosmeticFX)
local TrailPreview = require(script.Parent.TrailPreview)

local FLOOR_TOP = -3.25 -- just under the runner's feet
local LOOP_PAUSE = 0.5 -- seconds between replays in the zoom view

local EffectPreview = {}

-- Fills `parent` with the preview. With `animate`, the effect replays on a loop
-- and the returned function stops it; otherwise it shows the effect's best frame.
function EffectPreview.build(item, parent: GuiObject, animate: boolean?): () -> ()
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "EffectPreview"
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(165, 170, 190)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-1, -1, -0.6)

	TrailPreview.runner().Parent = viewport
	local floor = Instance.new("Part")
	floor.Anchored = true
	floor.Material = Enum.Material.SmoothPlastic
	floor.Color = Color3.fromRGB(22, 30, 52)
	floor.Size = Vector3.new(12, 0.3, 12)
	floor.CFrame = CFrame.new(0, FLOOR_TOP - 0.15, 0.5)
	floor.Parent = viewport

	local origin = if item.category == "TagEffects" then CFrame.new(0, -0.4, 0) else CFrame.new(0, FLOOR_TOP + 0.02, 0.4)
	local effect = Instance.new("Model")
	effect.Name = "Effect"
	effect.Parent = viewport
	local update, duration, snapshot = CosmeticFX.build(item, effect, origin)

	-- a little higher and further back than the trail shots so the whole burst fits
	local camera = Instance.new("Camera")
	camera.FieldOfView = 34
	camera.CFrame = CFrame.lookAt(Vector3.new(12, 3, -8.5), Vector3.new(0, -1, 0.5))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent

	if not animate then
		update(snapshot)
		return function() end
	end
	local start = os.clock()
	local connection = RunService.RenderStepped:Connect(function()
		local elapsed = (os.clock() - start) % (duration + LOOP_PAUSE)
		if elapsed <= duration then
			effect.Parent = viewport
			update(elapsed / duration)
		else
			effect.Parent = nil -- hidden during the pause
		end
	end)
	return function()
		connection:Disconnect()
	end
end

return EffectPreview
