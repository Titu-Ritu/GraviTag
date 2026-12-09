--[[
	CameraController
	First-person camera that lives in a smoothed "up frame" following the
	player's gravity. Yaw/pitch are relative to that frame, so when gravity
	rotates the view is carried around continuously instead of snapping.

	Also owns: speed-based FOV, wall-run tilt, landing dip, hiding the local
	character, and mouse lock. ctx.uiCaptured = true frees the mouse for menus.

	While ctx.emote is set (EmoteController), the camera eases back to a
	third-person shot behind the player, fading the body in, then eases back into
	first person as the emote ends. Looking around orbits the shot around the
	player (yaw swings it around, pitch raises or lowers it). If the emote is
	cancelled early (the player moved), the camera eases back in from wherever it is. It follows the player's gravity, so it works
	on walls and ceilings too.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Config = require(GraviTag.Config.MovementConfig)
local MathUtil = require(GraviTag.Shared.MathUtil)
local SurfaceQuery = require(GraviTag.Shared.SurfaceQuery)

local Cfg = Config.Camera
local WORLD_UP = Vector3.yAxis

local EMOTE_BLEND = 0.5 -- seconds to swing out to third person, and back again at the end
local EMOTE_CANCEL_BLEND = 0.3 -- seconds to swing back in when an emote is cancelled by moving
-- Emote shots to try, in order: { distance back, height out from the surface you
-- stand on }. Straight back is often blocked on a wall or in a corner, while
-- "out from the surface" is always open space, so later shots lean that way.
local EMOTE_SHOTS = { { 9, 2.2 }, { 6, 5 }, { 3, 7 }, { 0.5, 8 } }
local EMOTE_PITCH_SCALE = 0.6 -- how far looking up/down swings the orbit (keeps it off the floor)

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local CameraController = {}
CameraController.__index = CameraController

function CameraController.new(ctx)
	local self = setmetatable({}, CameraController)
	self.ctx = ctx
	self.yaw = 0
	self.pitch = 0
	self.roll = 0
	self.upFrame = CFrame.identity
	self.eyeDrop = 0
	self.dip = 0
	self.positionOffset = Vector3.zero
	self.hiddenParts = {}
	ctx.yawFrame = CFrame.identity

	ctx.events.Landed:Connect(function(impact)
		local scale = if ctx.settings.ReducedMotion then Cfg.ReducedMotionScale else 1
		self.dip = math.max(self.dip, impact * Cfg.LandingDip * scale)
	end)
	-- keep the eye where it was when the body is moved around an edge, then ease in
	ctx.events.Teleported:Connect(function(delta)
		self.positionOffset -= delta
	end)
	-- server teleports (joining a map, returning to the lobby) say which way to face
	ctx.player:GetAttributeChangedSignal("GT_SpawnSerial"):Connect(function()
		local look = ctx.player:GetAttribute("GT_SpawnLook")
		if typeof(look) == "Vector3" then
			self:FaceDirection(look)
		end
	end)
	return self
end

function CameraController:FaceDirection(look: Vector3)
	self.upFrame = CFrame.identity
	self.yaw = math.atan2(-look.X, -look.Z)
	self.pitch = 0
	self.positionOffset = Vector3.zero
	self.ctx.yawFrame = CFrame.Angles(0, self.yaw, 0)
end

function CameraController:BindCharacter(character: Model)
	if self.descendantConnection then
		self.descendantConnection:Disconnect()
	end
	self.hiddenParts = {}
	local function track(descendant)
		if descendant:IsA("BasePart") or descendant:IsA("Decal") then
			table.insert(self.hiddenParts, descendant)
		end
	end
	for _, descendant in character:GetDescendants() do
		track(descendant)
	end
	self.descendantConnection = character.DescendantAdded:Connect(track)

	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local look = root.CFrame.LookVector
	self.yaw = math.atan2(-look.X, -look.Z)
	self.pitch = 0
	self.roll = 0
	self.upFrame = CFrame.identity
	self.positionOffset = Vector3.zero
end

function CameraController:Start()
	RunService:BindToRenderStep("GraviTagCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
		self:Update(dt)
	end)
end

function CameraController:Update(dt: number)
	local ctx = self.ctx
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if ctx.cameraOverride then
		-- a menu scene owns the camera; keep the mouse free and drop look input
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		ctx.input:ConsumeLook()
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end

	local settings = ctx.settings
	local reduced = settings.ReducedMotion

	-- Studio-only hook so automated playtests can aim the camera (degrees)
	if RunService:IsStudio() then
		local debugYaw = ctx.player:GetAttribute("GT_DebugYaw")
		if debugYaw then
			self.upFrame = CFrame.identity
			self.yaw = math.rad(debugYaw)
			self.pitch = math.rad(ctx.player:GetAttribute("GT_DebugPitch") or 0)
			ctx.player:SetAttribute("GT_DebugYaw", nil)
			ctx.player:SetAttribute("GT_DebugPitch", nil)
		end
	end

	-- Look input
	local mouse, touch, pad = ctx.input:ConsumeLook()
	local dx = mouse.X * Cfg.MouseSensitivity * settings.MouseSensitivity
		+ touch.X * Cfg.TouchSensitivity * settings.TouchSensitivity
		+ pad.X * Cfg.GamepadLookSpeed * settings.GamepadSensitivity * dt
	local dy = mouse.Y * Cfg.MouseSensitivity * settings.MouseSensitivity
		+ touch.Y * Cfg.TouchSensitivity * settings.TouchSensitivity
		+ pad.Y * Cfg.GamepadLookSpeed * settings.GamepadSensitivity * dt
	if settings.InvertY then
		dy = -dy
	end
	self.yaw = (self.yaw - dx) % (math.pi * 2)
	local pitchLimit = math.rad(Cfg.PitchLimit)
	self.pitch = math.clamp(self.pitch - dy, -pitchLimit, pitchLimit)

	-- Gravity-aligned up frame, eased so orientation changes never snap
	local targetUp = ctx.gravityUp or WORLD_UP
	local upRate = if reduced then Cfg.UpSmoothingReduced else Cfg.UpSmoothing
	local rotation = MathUtil.rotationBetween(self.upFrame.UpVector, targetUp, MathUtil.expAlpha(upRate, dt))
	self.upFrame = (rotation * self.upFrame):Orthonormalize()
	local yawFrame = self.upFrame * CFrame.Angles(0, self.yaw, 0)
	ctx.yawFrame = yawFrame

	-- Wall-run tilt leans away from the wall
	local tilt = 0
	if ctx.state == "WallRun" then
		tilt = math.rad(if reduced then Cfg.WallRunTiltReduced else Cfg.WallRunTilt) * ctx.wallSide
	end
	self.roll = MathUtil.lerp(self.roll, tilt, MathUtil.expAlpha(8, dt))

	local root = ctx.root
	if root and root.Parent then
		local dropTarget = if ctx.state == "Slide" and not ctx.isR15 then Cfg.SlideCameraDrop else 0
		self.eyeDrop = MathUtil.lerp(self.eyeDrop, dropTarget, MathUtil.expAlpha(12, dt))
		self.dip *= math.exp(-8 * dt)
		self.positionOffset *= math.exp(-14 * dt)

		local up = self.upFrame.UpVector
		local eye = root.Position + self.positionOffset + up * (Cfg.EyeHeight - self.eyeDrop - self.dip)
		camera.CFrame = CFrame.new(eye) * yawFrame * CFrame.Angles(self.pitch, 0, 0) * CFrame.Angles(0, 0, self.roll)
		camera.Focus = CFrame.new(eye)
		self.emoteBlend = self:_emoteCamera(camera, root, yawFrame, dt)

		-- Speed FOV
		local planarSpeed = MathUtil.projectOnPlane(root.AssemblyLinearVelocity, targetUp).Magnitude
		local speedFactor = math.clamp((planarSpeed - Config.WalkSpeed) / (Cfg.FOVReferenceSpeed - Config.WalkSpeed), 0, 1)
		local bonus = Cfg.SpeedFOVBonus * speedFactor * (if reduced then Cfg.ReducedMotionScale else 1)
		camera.FieldOfView = MathUtil.lerp(camera.FieldOfView, Cfg.BaseFOV + bonus, MathUtil.expAlpha(Cfg.FOVSmoothing, dt))
	end

	-- hidden in first person; fades in as an emote swings the camera out
	local hidden = 1 - (self.emoteBlend or 0)
	for _, part in self.hiddenParts do
		part.LocalTransparencyModifier = hidden
	end

	if ctx.uiCaptured then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	end
end

-- Blends the first-person camera toward the emote shot; returns the blend (0..1).
function CameraController:_emoteCamera(camera: Camera, root: BasePart, yawFrame: CFrame, dt: number): number
	local emote = self.ctx.emote
	local blend
	if emote then
		local t = os.clock() - emote.start
		blend = smooth(t / EMOTE_BLEND) * (1 - smooth((t - (emote.duration - EMOTE_BLEND)) / EMOTE_BLEND))
	else
		-- cancelled mid-emote: ease back in from the current blend (a no-op after a
		-- natural finish, which has already blended down to 0)
		blend = math.max(0, (self.emoteBlend or 0) - dt / EMOTE_CANCEL_BLEND)
	end
	if blend <= 0 then
		return 0
	end
	local up = self.upFrame.UpVector
	local focus = root.Position + up * 0.6
	-- looking up swings the shot down (and vice versa); rotating about the camera's
	-- right axis keeps every shot in the up/look plane
	local tilt = CFrame.fromAxisAngle(yawFrame.RightVector, self.pitch * EMOTE_PITCH_SCALE)
	local look = tilt * yawFrame.LookVector
	local shotUp = tilt * up
	-- behind the player (where they're looking from): the first shot with a clear view,
	-- or the last one pulled in short of whatever blocks it
	local desired
	for _, shot in EMOTE_SHOTS do
		desired = focus - look * shot[1] + shotUp * shot[2]
		local hit = SurfaceQuery.cast(focus, desired - focus)
		if not hit then
			break
		end
		desired = hit.Position + (focus - hit.Position).Unit * 0.5
	end
	-- every shot lies in the plane of `up` and the look direction, so this up hint
	-- never rolls the camera, even for the near-overhead shot
	local upHint = (shotUp + look).Unit
	camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(desired, focus, upHint), blend)
	return blend
end

return CameraController
