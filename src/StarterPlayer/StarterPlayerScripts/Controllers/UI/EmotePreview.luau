--[[
	EmotePreview
	Card art for emotes: the classic default character on a floor tile, posed by
	the real emote animation (EmoteAnimations). Cards show the emote's signature
	moment; the zoom view plays it on a loop.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EmoteAnimations = require(ReplicatedStorage:WaitForChild("GraviTag").Shared.EmoteAnimations)
local TrailPreview = require(script.Parent.TrailPreview)

local FLOOR_TOP = -3 -- the rig's feet rest here
local LOOP_PAUSE = 0.6 -- seconds standing still between replays in the zoom view

local EmotePreview = {}

local function place(model: Model, cframes)
	for _, part in model:GetChildren() do
		local cframe = part:IsA("BasePart") and cframes[part.Name]
		if cframe then
			part.CFrame = cframe
		end
	end
end

-- Fills `parent` with the preview. With `animate`, the emote loops and the
-- returned function stops it; otherwise it shows the emote's snapshot moment.
function EmotePreview.build(item, parent: GuiObject, animate: boolean?): () -> ()
	local emote = EmoteAnimations.get(item.id)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "EmotePreview"
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(165, 170, 190)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-1, -1, -0.6)

	local function poseAt(t: number)
		return TrailPreview.solvePose(if emote then EmoteAnimations.pose(item.id, t) else {})
	end
	local model = TrailPreview.dress(poseAt(if emote then emote.snapshot else 0))
	model.Parent = viewport

	local floor = Instance.new("Part")
	floor.Anchored = true
	floor.Material = Enum.Material.SmoothPlastic
	floor.Color = Color3.fromRGB(22, 30, 52)
	floor.Size = Vector3.new(10, 0.3, 10)
	floor.CFrame = CFrame.new(0, FLOOR_TOP - 0.15, 0)
	floor.Parent = viewport

	-- front three-quarter view, framed with headroom for flips and floating
	local camera = Instance.new("Camera")
	camera.FieldOfView = 34
	camera.CFrame = CFrame.lookAt(Vector3.new(8, 2.2, -15), Vector3.new(0, 1, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent

	if not animate or not emote then
		return function() end
	end
	local start = os.clock()
	local connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - start) % (emote.duration + LOOP_PAUSE)
		place(model, poseAt(math.min(t, emote.duration)))
	end)
	return function()
		connection:Disconnect()
	end
end

return EmotePreview
