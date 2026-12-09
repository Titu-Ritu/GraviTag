--[[
	MovementConfig
	Central tuning for every GraviTag movement system. Speeds are studs/second,
	durations are seconds, stamina is a 0..Max fraction.

	FAIRNESS RULE: these values must be identical for every player. Never scale
	them from purchases, passes or boosts. The only scaling is the server-set
	SpeedMultiplier attribute for the tagger role (see ModeConfig lobbies).
]]

local MovementConfig = {
	WalkSpeed = 16,
	SprintSpeed = 25,
	JumpHeight = 7.2,
	GroundMomentumDecay = 6, -- excess speed bleed on the ground (1/s)
	AirMomentumDecay = 0.9, -- excess speed bleed in the air (1/s)
	AirAcceleration = 40, -- how fast input can redirect horizontal velocity in the air (studs/s^2)
	MomentumLockTime = 0.25, -- air steering suspended after wall / gravity jumps
	AlignResponsiveness = 45, -- body orientation stiffness
	ShowDebug = true, -- movement state readout on the HUD (turn off for release)

	Stamina = {
		Max = 1,
		SprintDrainPerSecond = 1 / 8, -- ~8 s of continuous sprint
		RegenPerSecond = 1 / 5, -- ~5 s from empty to full
		RegenDelay = 0.6,
		ExhaustedRecoverThreshold = 0.35, -- after hitting 0, sprint unlocks at this level
		LowThreshold = 0.4,
		TiredThreshold = 0.15,
		SlideCost = 0.06,
		WallRunDrainPerSecond = 0.15,
		WallJumpCost = 0.08,
		GravityAttachCost = 0.05,
		GravityDrainPerSecond = 0.07, -- only on walls / ceilings
	},

	Slide = {
		MinEntrySpeed = 18,
		EntryBoost = 6, -- entry speed is max(current, Sprint + boost); boosts never stack
		MaxSpeed = 44,
		Decay = 1.1, -- exponential friction (1/s)
		SlopeAcceleration = 110, -- scaled by how downhill the slide is
		ExitSpeed = 11,
		MaxDuration = 1.6, -- on flat ground; downhill slides keep going
		Cooldown = 0.35,
		SteerRate = 1.8, -- rad/s
		InputBuffer = 0.25, -- press slide just before landing to slide on touchdown
		HipHeightScale = 0.35,
		BlockedSpeedRatio = 0.35, -- end slide when real speed falls below this ratio (hit a wall)
	},

	WallRun = {
		DetectDistance = 3.2,
		MinSpeed = 12,
		MinHeightAboveFloor = 2.5,
		MaxWallNormalY = 0.35,
		SameWallDot = 0.8, -- can't re-run the same wall until landing
		BaseSpeed = 26,
		MaxSpeed = 40,
		Friction = 2,
		VerticalCarry = 0.4,
		EntryUpSpeed = 6,
		Gravity = 26,
		MaxFallSpeed = 18,
		MaxDuration = 1.8,
		WallOffset = 1.8,
		StickStrength = 10,
		DetachPush = 6,
		JumpOut = 34,
		JumpUp = 46,
		JumpForwardKeep = 0.85,
		Cooldown = 0.25,
	},

	Gravity = {
		AttachRange = 9,
		FloorDot = 0.75, -- surfaces with normal.Y above this are floors (normal movement)
		WalkSpeed = 16,
		SprintSpeed = 23,
		Acceleration = 12,
		Deceleration = 10,
		MomentumDecay = 1.5, -- excess speed carried onto a surface bleeds off at this rate (1/s)
		MaxCarrySpeed = 40,
		SpringStrength = 14,
		MaxSnapSpeed = 45,
		ProbeExtra = 3,
		SurfaceGravity = 110,
		EdgeGrace = 0.3,
		WrapDepth = 1.2,
		WrapReach = 4.5,
		WrapCooldown = 0.15,
		ForwardProbe = 2.5,
		ConcaveDot = 0.7,
		OrientationSpeed = 10,
		JumpPower = 46,
		ReleasePush = 8,
		MantleInset = 1.5, -- how far past the ledge edge a vault places you
		MantleUp = 30, -- fallback launch when the ledge has no headroom
		MantleForward = 10,
		AttachCooldown = 0.35,
	},

	Camera = {
		BaseFOV = 72,
		SpeedFOVBonus = 10,
		FOVReferenceSpeed = 40,
		FOVSmoothing = 6,
		MouseSensitivity = 0.0032, -- radians per pixel
		TouchSensitivity = 0.0055,
		GamepadLookSpeed = 3.5, -- radians per second at full stick
		GamepadDeadzone = 0.15,
		PitchLimit = 80,
		EyeHeight = 1.5,
		UpSmoothing = 7,
		UpSmoothingReduced = 3,
		WallRunTilt = 9,
		WallRunTiltReduced = 3,
		LandingDip = 0.6,
		ReducedMotionScale = 0.35,
		SlideCameraDrop = 1.6, -- used for R6 rigs, which can't lower HipHeight
	},

	Effects = {
		Cyan = Color3.fromRGB(0, 210, 255),
		Orange = Color3.fromRGB(255, 80, 40),
		GravityBurstCount = 24,
	},

	-- Placeholder audio. Set to "rbxassetid://<id>" once you own/license the sounds.
	Sounds = {
		Slide = "",
		WallRun = "",
		WallJump = "",
		GravityAttach = "",
		GravityRelease = "",
		Land = "",
	},
}

return MovementConfig
