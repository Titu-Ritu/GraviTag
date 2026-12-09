--[[
	EffectsController
	Local feedback for movement: slide dust, wall-run sparks, edge-wrap rings, a
	subtle screen tint on gravity changes, and optional sounds (asset IDs live in
	MovementConfig.Sounds).

	Cosmetic effects (CosmeticFX): your equipped Gravity Effect plays where you
	shift gravity and is reported to the server, which relays it so other players
	see it. The server also sends Tag Effects (played on the tagged player) and
	other players' gravity shifts, which play here.
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Config = require(GraviTag.Config.MovementConfig)
local Cosmetics = require(GraviTag.Config.CosmeticDefinitions)
local SurfaceQuery = require(GraviTag.Shared.SurfaceQuery)
local CosmeticFX = require(GraviTag.Shared.CosmeticFX)

local fxRemote: RemoteEvent = GraviTag:WaitForChild("Remotes"):WaitForChild("CosmeticFX")

local CYAN = Config.Effects.Cyan
local ORANGE = Config.Effects.Orange

local EffectsController = {}
EffectsController.__index = EffectsController

local function makeEmitter(parent: Instance, properties): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	for key, value in properties do
		emitter[key] = value
	end
	emitter.Parent = parent
	return emitter
end

function EffectsController.new(ctx)
	local self = setmetatable({}, EffectsController)
	self.ctx = ctx
	self.sounds = {}

	local flash = Lighting:FindFirstChild("GT_ShiftFlash") or Instance.new("ColorCorrectionEffect")
	flash.Name = "GT_ShiftFlash"
	flash.Parent = Lighting
	self.flash = flash

	ctx.events.StateChanged:Connect(function(newState)
		self:_onStateChanged(newState)
	end)
	ctx.events.GravityShift:Connect(function(position, normal, attached)
		self:_onGravityShift(position, normal, attached)
	end)
	ctx.events.SurfaceChanged:Connect(function(position, normal)
		self:_ring(position, normal, CYAN, 5)
	end)
	ctx.events.Landed:Connect(function(impact)
		if impact > 0.25 and self.dust then
			self.dust:Emit(math.floor(impact * 24))
			self:_play("Land")
		end
	end)
	ctx.events.WallJump:Connect(function()
		if self.sparks then
			self.sparks:Emit(14)
		end
		self:_play("WallJump")
	end)

	fxRemote.OnClientEvent:Connect(function(kind, itemId, position, normal)
		local item = Cosmetics.ById[itemId or ""]
		if not item or typeof(position) ~= "Vector3" then
			return
		end
		if kind == "Gravity" and typeof(normal) == "Vector3" then
			CosmeticFX.play(item, CosmeticFX.surfaceFrame(position, normal))
		elseif kind == "Tag" then
			CosmeticFX.play(item, CFrame.new(position))
		end
	end)

	RunService.RenderStepped:Connect(function()
		self:_update()
	end)
	return self
end

function EffectsController:BindCharacter(character: Model)
	local ctx = self.ctx
	local root = character:WaitForChild("HumanoidRootPart")

	local feet = Instance.new("Attachment")
	feet.Name = "GT_FeetFX"
	feet.Position = Vector3.new(0, -(ctx.hoverHeight or 3) + 0.3, 0)
	feet.Parent = root

	local side = Instance.new("Attachment")
	side.Name = "GT_WallFX"
	side.Parent = root

	self.wallAttachment = side
	self.dust = makeEmitter(feet, {
		Color = ColorSequence.new(Color3.fromRGB(190, 230, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0.35, 1),
		Lifetime = NumberRange.new(0.25, 0.45),
		Rate = 45,
		Speed = NumberRange.new(4, 9),
		SpreadAngle = Vector2.new(50, 50),
		LightEmission = 0.5,
		Drag = 4,
	})
	self.sparks = makeEmitter(side, {
		Color = ColorSequence.new(CYAN),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 1),
		Lifetime = NumberRange.new(0.2, 0.4),
		Rate = 35,
		Speed = NumberRange.new(4, 10),
		SpreadAngle = Vector2.new(60, 60),
		Acceleration = Vector3.new(0, -30, 0),
		LightEmission = 1,
	})
end

function EffectsController:_update()
	local ctx = self.ctx
	if ctx.state == "WallRun" and self.wallAttachment and ctx.root and ctx.wallNormal then
		self.wallAttachment.Position = ctx.root.CFrame:VectorToObjectSpace(-ctx.wallNormal) * 1.1
	end
end

function EffectsController:_onStateChanged(newState: string)
	if self.dust then
		self.dust.Enabled = newState == "Slide"
	end
	if self.sparks then
		self.sparks.Enabled = newState == "WallRun"
	end
	if newState == "Slide" then
		self:_play("Slide")
	elseif newState == "WallRun" then
		self:_play("WallRun")
	end
end

function EffectsController:_onGravityShift(position: Vector3, normal: Vector3, attached: boolean)
	-- the equipped Gravity Effect (set by the server), played here and relayed to everyone else
	local effect = Cosmetics.ById[self.ctx.player:GetAttribute("Equipped_GravityEffects") or ""]
	if effect then
		CosmeticFX.play(effect, CosmeticFX.surfaceFrame(position, normal))
		fxRemote:FireServer("Gravity", position, normal)
	else
		self:_ring(position, normal, if attached then CYAN else ORANGE, if attached then 9 else 6)
	end
	self:_play(if attached then "GravityAttach" else "GravityRelease")

	if not self.ctx.settings.ReducedMotion then
		local flash = self.flash
		flash.TintColor = if attached then Color3.fromRGB(200, 240, 255) else Color3.fromRGB(255, 225, 210)
		flash.Contrast = 0.12
		TweenService:Create(flash, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			TintColor = Color3.new(1, 1, 1),
			Contrast = 0,
		}):Play()
	end
end

-- Expanding neon shockwave disc on a surface.
function EffectsController:_ring(position: Vector3, normal: Vector3, color: Color3, size: number)
	local ring = Instance.new("Part")
	ring.Name = "GT_Ring"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.35
	ring.Size = Vector3.new(0.1, 1.5, 1.5)
	local perpendicular = normal:Cross(if math.abs(normal.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis).Unit
	ring.CFrame = CFrame.fromMatrix(position + normal * 0.08, normal, perpendicular)
	ring.Parent = SurfaceQuery.getEffectsFolder()
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, size, size),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.5)
end

function EffectsController:_play(name: string)
	local soundId = Config.Sounds[name]
	if not soundId or soundId == "" then
		return
	end
	local sound = self.sounds[name]
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "GT_" .. name
		sound.SoundId = soundId
		sound.Volume = 0.5
		sound.Parent = SoundService
		self.sounds[name] = sound
	end
	SoundService:PlayLocalSound(sound)
end

return EffectsController
