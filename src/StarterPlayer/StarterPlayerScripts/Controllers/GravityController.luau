--[[
	GravityController
	GraviTag's signature surface walking. While attached, the Humanoid sits in the
	Physics state, world gravity is cancelled by a VectorForce, and this module
	drives the root part directly:

	  * a spring holds the body at hover height above the current surface plane
	  * input moves the body tangentially, relative to the camera's yaw frame
	  * concave corners (wall -> ceiling) are detected with a forward probe
	  * convex edges (around a building corner) wrap the body around the edge
	  * momentum is rotated through every transition instead of being lost

	Floors (normal.Y >= FloorDot) always use normal Humanoid movement, so walking
	from a wall onto the ground or over a rooftop ledge detaches automatically.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Config = require(GraviTag.Config.MovementConfig)
local MathUtil = require(GraviTag.Shared.MathUtil)
local SurfaceQuery = require(GraviTag.Shared.SurfaceQuery)

local cfg = Config.Gravity
local WORLD_UP = Vector3.yAxis

local GravityController = {}

local function isFloor(normal: Vector3): boolean
	return normal.Y >= cfg.FloorDot
end
GravityController.isFloor = isFloor

local function isAttachable(result: RaycastResult?): boolean
	return result ~= nil and SurfaceQuery.isGravitySurface(result) and not isFloor(result.Normal)
end

-- Best surface for the attach button: what the camera points at first, then the nearest nearby wall/ceiling.
function GravityController.FindSurface(ctx): RaycastResult?
	local root = ctx.root
	if not root then
		return nil
	end
	local camera = Workspace.CurrentCamera
	if camera then
		local cameraCFrame = camera.CFrame
		local hit = SurfaceQuery.cast(cameraCFrame.Position, cameraCFrame.LookVector * (cfg.AttachRange + Config.Camera.EyeHeight))
		if isAttachable(hit) then
			return hit
		end
	end
	local yaw = ctx.yawFrame
	local best: RaycastResult? = nil
	for _, direction in { yaw.RightVector, -yaw.RightVector, yaw.LookVector, -yaw.LookVector, yaw.UpVector } do
		local hit = SurfaceQuery.cast(root.Position, direction * cfg.AttachRange)
		if isAttachable(hit) and (best == nil or hit.Distance < best.Distance) then
			best = hit
		end
	end
	return best
end

function GravityController.AttachTo(ctx, mover, hit: RaycastResult): boolean
	if not isAttachable(hit) or os.clock() < ctx.gravityCooldownUntil then
		return false
	end
	if not ctx.stamina:TrySpend(Config.Stamina.GravityAttachCost) then
		ctx.events.GravityFailed:Fire("stamina")
		return false
	end

	local root = ctx.root
	ctx.surfaceNormal = hit.Normal
	ctx.surfacePoint = hit.Position
	ctx.bodyUp = root.CFrame.UpVector
	ctx.edgeTimer = 0
	ctx.wrapCooldownUntil = 0

	mover:EnterPhysics()
	-- keep the part of our momentum that runs along the new surface
	root.AssemblyLinearVelocity = MathUtil.projectOnPlane(root.AssemblyLinearVelocity, hit.Normal)
	mover:SetState("Gravity")
	ctx.events.GravityShift:Fire(hit.Position, hit.Normal, true)
	return true
end

function GravityController.TryAttach(ctx, mover): boolean
	local hit = GravityController.FindSurface(ctx)
	if hit then
		return GravityController.AttachTo(ctx, mover, hit)
	end
	ctx.events.GravityFailed:Fire("nosurface")
	return false
end

function GravityController.Detach(ctx, mover, velocity: Vector3)
	ctx.gravityCooldownUntil = os.clock() + cfg.AttachCooldown
	ctx.surfaceNormal = nil
	ctx.gravityUp = WORLD_UP
	mover:ExitPhysics(velocity)
	mover:EnterAir(velocity, Config.MomentumLockTime)
	ctx.events.GravityShift:Fire(ctx.root.Position, WORLD_UP, false)
end

-- Climbed over a ledge onto walkable ground: place the body on the ledge (if there's
-- headroom) and let the camera ease across, instead of hoping a launch makes it.
local function vaultOntoLedge(ctx, mover, n: Vector3, ledge: RaycastResult)
	local root = ctx.root
	local over = MathUtil.safeUnit(MathUtil.flat(-n), Vector3.zero)
	local headroom = SurfaceQuery.cast(ledge.Position + ledge.Normal * 0.1, ledge.Normal * (ctx.hoverHeight + 2.5))
	if headroom == nil then
		local target = ledge.Position + over * cfg.MantleInset + ledge.Normal * ctx.hoverHeight
		local facing = MathUtil.safeUnit(MathUtil.flat(ctx.yawFrame.LookVector), over)
		local oldPosition = root.Position
		root.CFrame = CFrame.lookAt(target, target + facing)
		ctx.events.Teleported:Fire(target - oldPosition)
		GravityController.Detach(ctx, mover, over * cfg.MantleForward)
	else
		GravityController.Detach(ctx, mover, WORLD_UP * cfg.MantleUp + over * cfg.MantleForward)
	end
end

-- Rotate the body around the convex edge between the current plane and `wrap`.
local function wrapAroundEdge(ctx, n: Vector3, wrap: RaycastResult): CFrame
	local root = ctx.root
	local newNormal = wrap.Normal
	local rotation = MathUtil.rotationBetween(n, newNormal)

	-- edge point: slide from the wrap hit along the new face until we reach the old plane
	local along = MathUtil.safeUnit(MathUtil.projectOnPlane(n, newNormal), n)
	local depth = (wrap.Position - ctx.surfacePoint):Dot(n)
	local rate = along:Dot(n)
	local edge = wrap.Position
	if math.abs(rate) > 0.05 then
		edge = wrap.Position + along * (-depth / rate)
	end

	local oldPosition = root.Position
	local newPosition = edge + rotation:VectorToWorldSpace(oldPosition - edge)
	root.CFrame = rotation * root.CFrame.Rotation + newPosition
	ctx.bodyUp = rotation:VectorToWorldSpace(ctx.bodyUp)
	ctx.events.Teleported:Fire(newPosition - oldPosition)
	return rotation
end

function GravityController.Update(ctx, mover, dt: number, moveVector: Vector3)
	local root = ctx.root
	local input = ctx.input
	local stamina = ctx.stamina
	local now = os.clock()
	local n: Vector3 = ctx.surfaceNormal
	local velocity = root.AssemblyLinearVelocity

	if input:Consume("Jump", 0.15) then
		GravityController.Detach(ctx, mover, MathUtil.projectOnPlane(velocity, n) + n * cfg.JumpPower)
		return
	end
	if input:Consume("Gravity", 0.15) then
		GravityController.Detach(ctx, mover, velocity + n * cfg.ReleasePush)
		return
	end

	-- no drain while emoting on a wall, so an emote never drops you off mid-animation;
	-- recovery is paused too (MovementController), so stamina is simply frozen
	if not isFloor(n) and not ctx.emote then
		stamina:Drain(Config.Stamina.GravityDrainPerSecond * dt)
	end
	if stamina.value <= 0 then
		GravityController.Detach(ctx, mover, velocity + n * cfg.ReleasePush)
		return
	end

	local tangential = MathUtil.projectOnPlane(velocity, n)

	-- Concave corner ahead (wall -> ceiling, wall -> wall, or back down onto a floor)
	if tangential.Magnitude > 1 then
		local forward = tangential.Unit
		local origin = root.Position - n * (ctx.hoverHeight * 0.5)
		local front = SurfaceQuery.cast(origin, forward * (cfg.ForwardProbe + tangential.Magnitude * dt))
		if front and SurfaceQuery.isGravitySurface(front) and front.Normal:Dot(n) < cfg.ConcaveDot then
			if isFloor(front.Normal) then
				GravityController.Detach(ctx, mover, velocity)
				return
			end
			tangential = MathUtil.rotationBetween(n, front.Normal):VectorToWorldSpace(tangential)
			n = front.Normal
			ctx.surfacePoint = front.Position
			ctx.events.SurfaceChanged:Fire(front.Position, n)
		end
	end

	-- Probe straight into the surface
	local down = SurfaceQuery.cast(root.Position, -n * (ctx.hoverHeight + cfg.ProbeExtra))
	if down and SurfaceQuery.isGravitySurface(down) then
		if down.Normal:Dot(n) < 0.999 then
			if isFloor(down.Normal) then
				GravityController.Detach(ctx, mover, velocity)
				return
			end
			tangential = MathUtil.rotationBetween(n, down.Normal):VectorToWorldSpace(tangential)
			n = down.Normal
		end
		ctx.surfacePoint = down.Position
		ctx.edgeTimer = 0
	else
		-- Convex edge: look back underneath ourselves for the face we just walked over
		ctx.edgeTimer += dt
		if now >= ctx.wrapCooldownUntil and tangential.Magnitude > 1 then
			local forward = tangential.Unit
			local origin = root.Position - n * (ctx.hoverHeight + cfg.WrapDepth)
			local wrap = SurfaceQuery.cast(origin, -forward * cfg.WrapReach)
			if wrap and SurfaceQuery.isGravitySurface(wrap) and wrap.Normal:Dot(n) < cfg.ConcaveDot then
				if isFloor(wrap.Normal) then
					vaultOntoLedge(ctx, mover, n, wrap)
					return
				end
				local rotation = wrapAroundEdge(ctx, n, wrap)
				tangential = rotation:VectorToWorldSpace(tangential)
				n = wrap.Normal
				ctx.surfacePoint = wrap.Position
				ctx.wrapCooldownUntil = now + cfg.WrapCooldown
				ctx.edgeTimer = 0
				ctx.events.SurfaceChanged:Fire(wrap.Position, n)
			end
		end
		if ctx.edgeTimer > cfg.EdgeGrace then
			GravityController.Detach(ctx, mover, velocity)
			return
		end
	end
	ctx.surfaceNormal = n

	-- Body orientation eases toward the surface normal
	ctx.bodyUp = MathUtil.slerpDirection(ctx.bodyUp, n, MathUtil.expAlpha(cfg.OrientationSpeed, dt))
	ctx.gravityUp = ctx.bodyUp

	-- Tangential movement from input, carrying excess momentum
	local sprinting = input:IsSprinting() and moveVector.Magnitude > 0.1 and stamina:CanSprint()
	ctx.isSprinting = sprinting
	if sprinting then
		stamina:Drain(Config.Stamina.SprintDrainPerSecond * dt)
	end
	local moveDirection = mover:GetMoveDirection(moveVector, n)
	local baseSpeed = (if sprinting then cfg.SprintSpeed else cfg.WalkSpeed) * (ctx.player:GetAttribute("SpeedMultiplier") or 1)
	local desired
	if moveDirection.Magnitude > 0.05 then
		local speed = baseSpeed
		local current = tangential.Magnitude
		if current > baseSpeed and tangential:Dot(moveDirection) > 0.3 * current then
			speed = math.min(current, cfg.MaxCarrySpeed) * math.exp(-cfg.MomentumDecay * dt)
		end
		desired = moveDirection * speed
		tangential = tangential:Lerp(desired, MathUtil.expAlpha(cfg.Acceleration, dt))
	else
		tangential = tangential:Lerp(Vector3.zero, MathUtil.expAlpha(cfg.Deceleration, dt))
	end

	-- Spring toward hover height above the surface plane
	local height = (root.Position - ctx.surfacePoint):Dot(n)
	local normalSpeed = math.clamp((ctx.hoverHeight - height) * cfg.SpringStrength, -cfg.MaxSnapSpeed, cfg.MaxSnapSpeed)
	if ctx.edgeTimer > 0 then
		normalSpeed -= cfg.SurfaceGravity * ctx.edgeTimer
	end

	root.AssemblyLinearVelocity = tangential + n * normalSpeed

	-- while emoting the camera orbits freely; the body holds its facing
	if ctx.emote then
		return
	end
	local look = MathUtil.projectOnPlane(ctx.yawFrame.LookVector, ctx.bodyUp)
	local previous = MathUtil.projectOnPlane(ctx.facing, ctx.bodyUp)
	ctx.facing = MathUtil.safeUnit(look, MathUtil.safeUnit(previous, ctx.bodyUp:Cross(Vector3.xAxis).Unit))
end

return GravityController
