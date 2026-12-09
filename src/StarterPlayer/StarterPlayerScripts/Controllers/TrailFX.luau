--[[
	TrailFX
	Client-side animation for special trails on every character (CosmeticService
	builds them on the server):

	  * Lightning bolts: each bolt's two attachments jump to a new random offset
	    every frame, so the trail behind a moving runner draws as a jagged,
	    crackling zigzag. Done locally, so it costs no network traffic.
	  * Galaxy strands: each strand rides a smooth sine wave (GT_WaveAmp /
	    GT_WavePhase), so two strands half a wave apart weave around each other.
	  * Trail particles (sparks, stars) only emit while the character is moving.
	  * Snow trails (GT_SnowTrail): moving runners shed six-armed snowflakes built
	    from neon bars (particles have no snowflake image), which drift down,
	    spin and melt away.
	  * Animated titles (GT_AnimatedTitle gradients): a shine sweeps across the text.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SurfaceQuery = require(ReplicatedStorage:WaitForChild("GraviTag").Shared.SurfaceQuery)

local JITTER_INTERVAL = 0 -- seconds between jumps; raise for bigger, smoother zigzags
local JITTER_UP = 0.4 -- studs up/down
local JITTER_SIDE = 0.2 -- studs left/right
local WAVE_SPEED = 14 -- radians per second; at sprint speed one wave is ~11 studs long
local SPARK_MIN_SPEED = 8

local SNOW_INTERVAL = 0.07 -- seconds between flakes from one moving runner
local SNOW_LIFETIME = 1.1
local SNOW_FALL = 1.5 -- studs per second
local MAX_FLAKES = 120 -- across everyone, so a crowd of snow trails stays cheap

local TrailFX = {}

local flakes = {} -- live snowflakes: { bars, origin, start, size, spin, tilt, drift }
local lastFlake = setmetatable({}, { __mode = "k" }) -- [trail] = os.clock() of its last flake

-- Three thin bars crossed at 60 degrees: a six-armed snowflake.
local function spawnFlake(rng: Random, root: BasePart, color: Color3)
	local bars = {}
	for index = 1, 3 do
		local bar = Instance.new("Part")
		bar.Anchored = true
		bar.CanCollide = false
		bar.CanQuery = false
		bar.CanTouch = false
		bar.CastShadow = false
		bar.Material = Enum.Material.Neon
		bar.Color = color
		bar.Parent = SurfaceQuery.getEffectsFolder()
		bars[index] = bar
	end
	table.insert(flakes, {
		bars = bars,
		origin = root.CFrame:PointToWorldSpace(Vector3.new(rng:NextNumber(-0.8, 0.8), rng:NextNumber(-1.3, 0.7), rng:NextNumber(0.5, 1.5))),
		start = os.clock(),
		size = rng:NextNumber(0.35, 0.6),
		spin = rng:NextNumber(-3, 3),
		tilt = CFrame.Angles(rng:NextNumber(-0.6, 0.6), rng:NextNumber(0, math.pi * 2), 0),
		drift = rng:NextNumber(0, math.pi * 2),
	})
end

local function updateFlakes(now: number)
	for index = #flakes, 1, -1 do
		local flake = flakes[index]
		local age = now - flake.start
		local t = age / SNOW_LIFETIME
		if t >= 1 then
			for _, bar in flake.bars do
				bar:Destroy()
			end
			table.remove(flakes, index)
			continue
		end
		local position = flake.origin + Vector3.new(math.sin(age * 3 + flake.drift) * 0.25, -SNOW_FALL * age, 0)
		local frame = CFrame.new(position) * flake.tilt * CFrame.Angles(0, flake.spin * age, 0)
		local size = flake.size * (1 - 0.5 * t) -- melts as it falls
		for index, bar in flake.bars do
			bar.Size = Vector3.new(0.05, size, 0.05)
			bar.CFrame = frame * CFrame.Angles(0, 0, (index - 1) * math.pi / 3)
			bar.Transparency = t * t
		end
	end
end

function TrailFX.Start()
	local rng = Random.new()
	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		if elapsed < JITTER_INTERVAL then
			return
		end
		elapsed = 0

		for _, trail in CollectionService:GetTagged("GT_LightningBolt") do
			local a0, a1 = trail.Attachment0, trail.Attachment1
			local base0 = a0 and a0:GetAttribute("GT_Base")
			local base1 = a1 and a1:GetAttribute("GT_Base")
			if base0 and base1 then
				local offset = Vector3.new(rng:NextNumber(-JITTER_SIDE, JITTER_SIDE), rng:NextNumber(-JITTER_UP, JITTER_UP), 0)
				a0.Position = base0 + offset
				a1.Position = base1 + offset
			end
		end

		local now = os.clock()
		for _, strand in CollectionService:GetTagged("GT_WaveStrand") do
			local a0, a1 = strand.Attachment0, strand.Attachment1
			local base0 = a0 and a0:GetAttribute("GT_Base")
			local base1 = a1 and a1:GetAttribute("GT_Base")
			if base0 and base1 then
				local angle = now * WAVE_SPEED + (strand:GetAttribute("GT_WavePhase") or 0)
				local amp = strand:GetAttribute("GT_WaveAmp") or 0.5
				local offset = Vector3.new(math.cos(angle) * amp * 0.4, math.sin(angle) * amp, 0)
				a0.Position = base0 + offset
				a1.Position = base1 + offset
			end
		end

		for _, sparks in CollectionService:GetTagged("GT_MotionParticles") do
			local root = sparks.Parent
			sparks.Enabled = root ~= nil
				and root:IsA("BasePart")
				and root.AssemblyLinearVelocity.Magnitude > SPARK_MIN_SPEED
		end

		for _, trail in CollectionService:GetTagged("GT_SnowTrail") do
			local root = trail.Parent
			if
				root
				and root:IsA("BasePart")
				and root.AssemblyLinearVelocity.Magnitude > SPARK_MIN_SPEED
				and #flakes < MAX_FLAKES
				and now - (lastFlake[trail] or 0) >= SNOW_INTERVAL
			then
				lastFlake[trail] = now
				local keypoints = trail.Color.Keypoints
				local color = keypoints[1].Value:Lerp(keypoints[#keypoints].Value, rng:NextNumber())
				spawnFlake(rng, root, color:Lerp(Color3.new(1, 1, 1), 0.4))
			end
		end
		updateFlakes(now)

		-- sweep the shine across animated titles every ~2.5 s
		local sweep = (now % 2.5) / 2.5 * 2.4 - 1.2
		for _, gradient in CollectionService:GetTagged("GT_AnimatedTitle") do
			gradient.Offset = Vector2.new(sweep, 0)
		end
	end)
end

return TrailFX
