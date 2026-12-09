--[[
	MovementController
	Explicit movement state machine for the local character.

	  Ground  - Humanoid walking / sprinting, momentum bleeds toward target speed
	  Air     - Humanoid freefall, momentum carried with low drag
	  Slide   - Humanoid driven along a committed direction with a friction curve + slope gravity
	  WallRun - Humanoid in Physics state, root driven along the wall
	  Gravity - Humanoid in Physics state, see GravityController
	  Dead

	Chains: Sprint -> Slide -> Jump -> WallRun -> Gravity attach -> Wall jump -> Sprint.
	Runs on PreSimulation so velocity writes land in the very next physics step and
	override the default ControlModule's Humanoid:Move for that frame.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Config = require(GraviTag.Config.MovementConfig)
local MathUtil = require(GraviTag.Shared.MathUtil)
local SurfaceQuery = require(GraviTag.Shared.SurfaceQuery)
local GravityController = require(script.Parent.GravityController)

local WORLD_UP = Vector3.yAxis

-- Role speed set by the server (the Classic Tag tagger is faster in small lobbies).
local function roleSpeed(ctx): number
	return ctx.player:GetAttribute("SpeedMultiplier") or 1
end

local State = {
	Ground = "Ground",
	Air = "Air",
	Slide = "Slide",
	WallRun = "WallRun",
	Gravity = "Gravity",
	Dead = "Dead",
}

local MovementController = {}
MovementController.__index = MovementController
MovementController.State = State

function MovementController.new(ctx)
	local self = setmetatable({}, MovementController)
	self.ctx = ctx
	self.connections = {}

	ctx.state = State.Ground
	ctx.stateStart = os.clock()
	ctx.gravityUp = WORLD_UP
	ctx.bodyUp = WORLD_UP
	ctx.facing = -Vector3.zAxis
	ctx.momentum = Config.WalkSpeed
	ctx.isSprinting = false
	ctx.gravityCooldownUntil = 0
	ctx.wrapCooldownUntil = 0
	ctx.edgeTimer = 0
	ctx.slideCooldownUntil = 0
	ctx.wallRunCooldownUntil = 0
	ctx.lockUntil = 0
	ctx.lockDirection = -Vector3.zAxis
	ctx.wallSide = 0
	ctx.lastAirVelocityY = 0
	return self
end

-- Character lifecycle ------------------------------------------------------------

function MovementController:BindCharacter(character: Model)
	for _, connection in self.connections do
		connection:Disconnect()
	end
	table.clear(self.connections)

	local ctx = self.ctx
	ctx.root = nil
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart

	ctx.character = character
	ctx.humanoid = humanoid
	ctx.isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	ctx.baseHipHeight = humanoid.HipHeight
	ctx.hoverHeight = if ctx.isR15 then humanoid.HipHeight + root.Size.Y / 2 else 3

	humanoid.AutoRotate = false
	-- the body is legitimately tilted on walls/ceilings; never let the Humanoid trip over
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = Config.JumpHeight
	humanoid.WalkSpeed = Config.WalkSpeed

	local attachment = Instance.new("Attachment")
	attachment.Name = "GT_MoveAttachment"
	attachment.Parent = root

	local align = Instance.new("AlignOrientation")
	align.Name = "GT_Align"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.RigidityEnabled = false
	align.MaxTorque = math.huge
	align.MaxAngularVelocity = math.huge
	align.Responsiveness = Config.AlignResponsiveness
	align.CFrame = root.CFrame.Rotation
	align.Parent = root

	local antiGravity = Instance.new("VectorForce")
	antiGravity.Name = "GT_AntiGravity"
	antiGravity.Attachment0 = attachment
	antiGravity.RelativeTo = Enum.ActuatorRelativeTo.World
	antiGravity.ApplyAtCenterOfMass = true
	antiGravity.Force = Vector3.zero
	antiGravity.Enabled = false
	antiGravity.Parent = root

	ctx.align = align
	ctx.antiGravity = antiGravity
	ctx.facing = MathUtil.safeUnit(MathUtil.flat(root.CFrame.LookVector), -Vector3.zAxis)
	ctx.bodyUp = WORLD_UP
	ctx.gravityUp = WORLD_UP
	ctx.surfaceNormal = nil
	ctx.momentum = Config.WalkSpeed
	ctx.lastWallNormal = nil
	ctx.lockUntil = 0
	ctx.stamina:Reset()
	ctx.root = root
	self:SetState(State.Ground, true)

	table.insert(self.connections, humanoid.Died:Connect(function()
		antiGravity.Enabled = false
		align.Enabled = false
		self:SetState(State.Dead)
	end))
end

function MovementController:Start()
	RunService.PreSimulation:Connect(function(dt)
		self:Step(dt)
	end)
end

-- State helpers --------------------------------------------------------------------

function MovementController:SetState(newState: string, force: boolean?)
	local ctx = self.ctx
	local oldState = ctx.state
	if oldState == newState and not force then
		return
	end
	ctx.state = newState
	ctx.stateStart = os.clock()
	if newState == State.WallRun or newState == State.Gravity then
		-- a jump pressed to get here must not instantly launch us off the surface
		ctx.input:Consume("Jump", math.huge)
	end
	ctx.player:SetAttribute("GT_MoveState", newState)
	ctx.events.StateChanged:Fire(newState, oldState)
end

function MovementController:EnterPhysics()
	local ctx = self.ctx
	ctx.antiGravity.Force = WORLD_UP * ctx.root.AssemblyMass * Workspace.Gravity
	ctx.antiGravity.Enabled = true
	if ctx.humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
		ctx.humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end
end

function MovementController:ExitPhysics(velocity: Vector3)
	local ctx = self.ctx
	ctx.antiGravity.Enabled = false
	ctx.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	ctx.root.AssemblyLinearVelocity = velocity
end

function MovementController:EnterAir(velocity: Vector3, lockTime: number)
	local ctx = self.ctx
	local flatVelocity = MathUtil.flat(velocity)
	ctx.momentum = math.max(flatVelocity.Magnitude, Config.WalkSpeed)
	if lockTime > 0 and flatVelocity.Magnitude > 1 then
		ctx.lockUntil = os.clock() + lockTime
		ctx.lockDirection = flatVelocity.Unit
	end
	ctx.lastAirVelocityY = velocity.Y
	self:SetState(State.Air)
end

-- World-space move direction from the input vector, on the plane with the given normal.
function MovementController:GetMoveDirection(moveVector: Vector3, planeNormal: Vector3): Vector3
	if moveVector.Magnitude < 0.05 then
		return Vector3.zero
	end
	local yaw = self.ctx.yawFrame
	local forward = MathUtil.safeUnit(MathUtil.projectOnPlane(yaw.LookVector, planeNormal), Vector3.zero)
	local right = MathUtil.safeUnit(MathUtil.projectOnPlane(yaw.RightVector, planeNormal), Vector3.zero)
	local direction = right * moveVector.X - forward * moveVector.Z
	if direction.Magnitude > 1 then
		direction = direction.Unit
	end
	return direction
end

-- Main step ------------------------------------------------------------------------

function MovementController:Step(dt: number)
	local ctx = self.ctx
	local root = ctx.root
	if not root or not root.Parent or ctx.state == State.Dead then
		return
	end

	-- stamina is frozen while emoting: no recovery (and GravityController skips wall drain)
	if not ctx.emote then
		ctx.stamina:Update(dt)
	end
	local moveVector = ctx.input:GetMoveVector()
	ctx.moveVector = moveVector

	local state = ctx.state
	if state == State.Ground then
		self:_updateGround(dt, moveVector)
	elseif state == State.Air then
		self:_updateAir(dt, moveVector)
	elseif state == State.Slide then
		self:_updateSlide(dt, moveVector)
	elseif state == State.WallRun then
		self:_updateWallRun(dt, moveVector)
	elseif state == State.Gravity then
		GravityController.Update(ctx, self, dt, moveVector)
	end

	self:_updateHipHeight(dt)
	self:_updateOrientation()
	self:_watchdog()
end

-- Ground / sprint ------------------------------------------------------------------

function MovementController:_updateSprint(dt: number, moveVector: Vector3)
	local ctx = self.ctx
	if moveVector.Magnitude < 0.1 then
		ctx.input:CancelSprintToggle()
	end
	local wantsSprint = ctx.input:IsSprinting() and moveVector.Magnitude > 0.1 and moveVector.Z < 0.2
	ctx.isSprinting = wantsSprint and ctx.stamina:CanSprint()
	if ctx.isSprinting then
		ctx.stamina:Drain(Config.Stamina.SprintDrainPerSecond * dt)
	end
end

function MovementController:_updateGround(dt: number, moveVector: Vector3)
	local ctx = self.ctx
	local humanoid = ctx.humanoid
	if humanoid.FloorMaterial == Enum.Material.Air then
		self:EnterAir(ctx.root.AssemblyLinearVelocity, 0)
		return
	end

	self:_updateSprint(dt, moveVector)

	if ctx.input:IsBuffered("Slide", Config.Slide.InputBuffer) and self:_tryStartSlide() then
		ctx.input:Consume("Slide", math.huge)
		return
	end
	if ctx.input:Consume("Gravity", 0.15) and GravityController.TryAttach(ctx, self) then
		return
	end

	local target = (if ctx.isSprinting then Config.SprintSpeed else Config.WalkSpeed) * roleSpeed(ctx)
	if ctx.momentum > target then
		ctx.momentum = target + (ctx.momentum - target) * math.exp(-Config.GroundMomentumDecay * dt)
	else
		ctx.momentum = target
	end
	humanoid.WalkSpeed = ctx.momentum
	humanoid:Move(self:GetMoveDirection(moveVector, WORLD_UP), false)
end

-- Air ------------------------------------------------------------------------------

function MovementController:_land()
	local ctx = self.ctx
	local impact = math.clamp(-ctx.lastAirVelocityY / 120, 0, 1)
	ctx.lastWallNormal = nil
	ctx.lockUntil = 0
	self:SetState(State.Ground)
	ctx.events.Landed:Fire(impact)
end

function MovementController:_updateAir(dt: number, moveVector: Vector3)
	local ctx = self.ctx
	local humanoid = ctx.humanoid
	local root = ctx.root
	local velocity = root.AssemblyLinearVelocity

	if humanoid.FloorMaterial ~= Enum.Material.Air and velocity.Y < 1 then
		self:_land()
		return
	end
	ctx.lastAirVelocityY = velocity.Y

	if ctx.input:Consume("Gravity", 0.15) and GravityController.TryAttach(ctx, self) then
		return
	end
	if self:_tryStartWallRun(moveVector) then
		return
	end

	local flatVelocity = MathUtil.flat(velocity)
	if os.clock() < ctx.lockUntil then
		-- just launched off a wall/surface: hold the launch direction briefly
		humanoid.WalkSpeed = math.max(flatVelocity.Magnitude, 1)
		humanoid:Move(MathUtil.safeUnit(flatVelocity, ctx.lockDirection), false)
		return
	end

	local target = (if ctx.input:IsSprinting() and ctx.stamina:CanSprint() then Config.SprintSpeed else Config.WalkSpeed)
		* roleSpeed(ctx)
	ctx.momentum = math.max(target, target + (ctx.momentum - target) * math.exp(-Config.AirMomentumDecay * dt))

	-- Air control: steer the current velocity toward the input at a capped rate so
	-- launches (wall jumps, gravity jumps, slide jumps) keep their momentum.
	local direction = self:GetMoveDirection(moveVector, WORLD_UP)
	local desired = if direction.Magnitude < 0.05 then flatVelocity else direction * ctx.momentum
	local delta = desired - flatVelocity
	local maxDelta = Config.AirAcceleration * dt
	if delta.Magnitude > maxDelta then
		delta = delta.Unit * maxDelta
	end
	local steered = flatVelocity + delta
	humanoid.WalkSpeed = steered.Magnitude
	humanoid:Move(MathUtil.safeUnit(steered, Vector3.zero), false)
end

-- Slide ----------------------------------------------------------------------------

function MovementController:_tryStartSlide(): boolean
	local ctx = self.ctx
	local cfg = Config.Slide
	if os.clock() < ctx.slideCooldownUntil then
		return false
	end
	local flatVelocity = MathUtil.flat(ctx.root.AssemblyLinearVelocity)
	if flatVelocity.Magnitude < cfg.MinEntrySpeed then
		return false
	end
	if not ctx.stamina:TrySpend(Config.Stamina.SlideCost) then
		return false
	end
	ctx.slideDirection = flatVelocity.Unit
	ctx.slideSpeed = math.min(math.max(flatVelocity.Magnitude, Config.SprintSpeed + cfg.EntryBoost), cfg.MaxSpeed)
	self:SetState(State.Slide)
	return true
end

function MovementController:_endSlide()
	local ctx = self.ctx
	ctx.momentum = math.max(ctx.momentum, ctx.slideSpeed or 0)
	ctx.slideCooldownUntil = os.clock() + Config.Slide.Cooldown
end

function MovementController:_updateSlide(dt: number, moveVector: Vector3)
	local ctx = self.ctx
	local cfg = Config.Slide
	local humanoid = ctx.humanoid
	local root = ctx.root

	if humanoid.FloorMaterial == Enum.Material.Air then
		self:_endSlide()
		local carried = ctx.momentum
		self:EnterAir(root.AssemblyLinearVelocity, 0)
		ctx.momentum = math.max(ctx.momentum, carried)
		return
	end
	if ctx.input:Consume("Gravity", 0.15) and GravityController.TryAttach(ctx, self) then
		self:_endSlide()
		return
	end

	-- friction curve + slope gravity
	local floor = SurfaceQuery.cast(root.Position, -WORLD_UP * (ctx.hoverHeight + 2))
	local floorNormal = if floor then floor.Normal else WORLD_UP
	local downhill = floorNormal:Dot(ctx.slideDirection)
	ctx.slideSpeed = ctx.slideSpeed * math.exp(-cfg.Decay * dt) + cfg.SlopeAcceleration * downhill * dt
	ctx.slideSpeed = math.min(ctx.slideSpeed, cfg.MaxSpeed)

	-- gentle steering
	local steer = self:GetMoveDirection(moveVector, WORLD_UP)
	if steer.Magnitude > 0.1 and steer:Dot(ctx.slideDirection) > -0.5 then
		local turned = MathUtil.rotateTowards(ctx.slideDirection, steer.Unit, cfg.SteerRate * dt)
		ctx.slideDirection = MathUtil.safeUnit(MathUtil.flat(turned), ctx.slideDirection)
	end

	local elapsed = os.clock() - ctx.stateStart
	local actualSpeed = MathUtil.flat(root.AssemblyLinearVelocity).Magnitude
	local blocked = elapsed > 0.15 and actualSpeed < ctx.slideSpeed * cfg.BlockedSpeedRatio
	if ctx.slideSpeed < cfg.ExitSpeed or blocked or (elapsed > cfg.MaxDuration and downhill < 0.1) then
		self:_endSlide()
		self:SetState(State.Ground)
		return
	end

	humanoid.WalkSpeed = ctx.slideSpeed
	humanoid:Move(ctx.slideDirection, false)
end

-- Wall run -------------------------------------------------------------------------

function MovementController:_tryStartWallRun(moveVector: Vector3): boolean
	local ctx = self.ctx
	local cfg = Config.WallRun
	local root = ctx.root
	if os.clock() < ctx.wallRunCooldownUntil or moveVector.Z > -0.3 then
		return false
	end
	if ctx.stamina.exhausted or ctx.stamina.value < 0.05 then
		return false
	end
	local velocity = root.AssemblyLinearVelocity
	local flatVelocity = MathUtil.flat(velocity)
	if flatVelocity.Magnitude < cfg.MinSpeed then
		return false
	end
	if SurfaceQuery.cast(root.Position, -WORLD_UP * (ctx.hoverHeight + cfg.MinHeightAboveFloor)) then
		return false
	end

	local right = MathUtil.safeUnit(MathUtil.flat(ctx.yawFrame.RightVector), Vector3.xAxis)
	local forward = MathUtil.safeUnit(MathUtil.flat(ctx.yawFrame.LookVector), -Vector3.zAxis)
	for _, side in { 1, -1 } do
		for _, direction in { right * side, (right * side + forward * 0.7).Unit } do
			local hit = SurfaceQuery.cast(root.Position, direction * cfg.DetectDistance)
			if hit and SurfaceQuery.isGravitySurface(hit) and math.abs(hit.Normal.Y) <= cfg.MaxWallNormalY then
				local sameWall = ctx.lastWallNormal ~= nil and hit.Normal:Dot(ctx.lastWallNormal) > cfg.SameWallDot
				local tangent = MathUtil.flat(MathUtil.projectOnPlane(flatVelocity, hit.Normal))
				if not sameWall and tangent.Magnitude >= cfg.MinSpeed * 0.5 then
					self:_enterWallRun(hit, side, tangent, velocity)
					return true
				end
			end
		end
	end
	return false
end

function MovementController:_enterWallRun(hit: RaycastResult, side: number, tangent: Vector3, velocity: Vector3)
	local ctx = self.ctx
	local cfg = Config.WallRun
	ctx.wallNormal = hit.Normal
	ctx.wallSide = side
	ctx.wallTangent = tangent.Unit
	ctx.wallSpeed = math.clamp(math.max(tangent.Magnitude, cfg.BaseSpeed), 0, cfg.MaxSpeed)
	ctx.wallVerticalSpeed = math.max(velocity.Y * cfg.VerticalCarry, cfg.EntryUpSpeed)
	self:EnterPhysics()
	self:SetState(State.WallRun)
end

function MovementController:_endWallRun(push: number)
	local ctx = self.ctx
	ctx.lastWallNormal = ctx.wallNormal
	ctx.wallRunCooldownUntil = os.clock() + Config.WallRun.Cooldown
	local velocity = ctx.root.AssemblyLinearVelocity + ctx.wallNormal * push
	self:ExitPhysics(velocity)
	self:EnterAir(velocity, 0)
end

function MovementController:_wallJump()
	local ctx = self.ctx
	local cfg = Config.WallRun
	if not ctx.stamina:TrySpend(Config.Stamina.WallJumpCost) then
		self:_endWallRun(cfg.DetachPush)
		return
	end
	local velocity = ctx.wallNormal * cfg.JumpOut + WORLD_UP * cfg.JumpUp + ctx.wallTangent * ctx.wallSpeed * cfg.JumpForwardKeep
	ctx.lastWallNormal = ctx.wallNormal
	ctx.wallRunCooldownUntil = os.clock() + cfg.Cooldown
	self:ExitPhysics(velocity)
	self:EnterAir(velocity, Config.MomentumLockTime)
	ctx.events.WallJump:Fire(ctx.wallNormal)
end

function MovementController:_updateWallRun(dt: number, moveVector: Vector3)
	local ctx = self.ctx
	local cfg = Config.WallRun
	local root = ctx.root
	local n: Vector3 = ctx.wallNormal

	if ctx.input:Consume("Jump", 0.15) then
		self:_wallJump()
		return
	end
	if ctx.input:Consume("Gravity", 0.15) then
		local hit = SurfaceQuery.cast(root.Position, -n * (cfg.DetectDistance + 1))
		if hit and GravityController.AttachTo(ctx, self, hit) then
			ctx.lastWallNormal = n
			return
		end
	end

	local wall = SurfaceQuery.cast(root.Position, -n * (cfg.DetectDistance + 0.75))
	if not (wall and SurfaceQuery.isGravitySurface(wall) and math.abs(wall.Normal.Y) <= cfg.MaxWallNormalY) then
		self:_endWallRun(0)
		return
	end
	n = wall.Normal
	ctx.wallNormal = n

	ctx.stamina:Drain(Config.Stamina.WallRunDrainPerSecond * dt)
	local elapsed = os.clock() - ctx.stateStart
	if elapsed > cfg.MaxDuration or ctx.stamina.value <= 0 or moveVector.Z > -0.1 then
		self:_endWallRun(cfg.DetachPush)
		return
	end
	if SurfaceQuery.cast(root.Position, -WORLD_UP * (ctx.hoverHeight + 0.3)) then
		self:_endWallRun(0)
		return
	end

	local tangent = MathUtil.safeUnit(MathUtil.flat(MathUtil.projectOnPlane(ctx.wallTangent, n)), ctx.wallTangent)
	ctx.wallTangent = tangent
	if SurfaceQuery.cast(root.Position, tangent * 2.5) then
		self:_endWallRun(cfg.DetachPush)
		return
	end

	ctx.wallSpeed = math.max(ctx.wallSpeed - cfg.Friction * dt, cfg.MinSpeed)
	ctx.wallVerticalSpeed = math.max(ctx.wallVerticalSpeed - cfg.Gravity * dt, -cfg.MaxFallSpeed)
	local distance = (root.Position - wall.Position):Dot(n)
	local stick = (cfg.WallOffset - distance) * cfg.StickStrength
	root.AssemblyLinearVelocity = tangent * ctx.wallSpeed + WORLD_UP * ctx.wallVerticalSpeed + n * stick
	ctx.facing = tangent
end

-- Shared per-frame upkeep ------------------------------------------------------------

function MovementController:_updateHipHeight(dt: number)
	local ctx = self.ctx
	if not ctx.isR15 then
		return
	end
	local target = if ctx.state == State.Slide then ctx.baseHipHeight * Config.Slide.HipHeightScale else ctx.baseHipHeight
	local humanoid = ctx.humanoid
	if math.abs(humanoid.HipHeight - target) > 0.01 then
		humanoid.HipHeight = MathUtil.lerp(humanoid.HipHeight, target, MathUtil.expAlpha(18, dt))
	end
end

function MovementController:_updateOrientation()
	local ctx = self.ctx
	local up = WORLD_UP
	if ctx.state == State.Gravity then
		up = ctx.bodyUp
	else
		ctx.bodyUp = WORLD_UP
		-- while emoting the camera orbits freely; the body holds its facing
		if ctx.state ~= State.WallRun and not ctx.emote then
			ctx.facing = MathUtil.safeUnit(MathUtil.flat(ctx.yawFrame.LookVector), MathUtil.flat(ctx.facing))
		end
	end
	local facing = MathUtil.safeUnit(MathUtil.projectOnPlane(ctx.facing, up), MathUtil.projectOnPlane(Vector3.zAxis, up).Unit)
	ctx.align.CFrame = CFrame.fromMatrix(Vector3.zero, facing:Cross(up), up)
end

-- Recover from any state the Humanoid or physics pushed us into unexpectedly.
function MovementController:_watchdog()
	local ctx = self.ctx
	local humanoid = ctx.humanoid
	local humanoidState = humanoid:GetState()
	local wantsPhysics = ctx.state == State.WallRun or ctx.state == State.Gravity
	if wantsPhysics then
		if humanoidState ~= Enum.HumanoidStateType.Physics and humanoidState ~= Enum.HumanoidStateType.Dead then
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end
	elseif humanoidState == Enum.HumanoidStateType.Physics then
		ctx.antiGravity.Enabled = false
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end

	local position = ctx.root.Position
	if position ~= position then
		humanoid.Health = 0 -- NaN position: respawn rather than leave the player stuck
	end
end

return MovementController
