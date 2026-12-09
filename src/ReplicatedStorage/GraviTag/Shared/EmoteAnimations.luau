--[[
	EmoteAnimations
	The emotes as code: each one is a pose function of time that returns joint
	rotations (R15 Motor6D Transforms, keyed by joint name). The same data drives
	the in-game animation (EmoteController) and the shop / inventory art
	(EmotePreview), so what you see on the card is what plays.

	Joint frames on R15 rigs are aligned with the body: +X rotation swings a limb
	forward, Z rotation swings an arm out to the side (+Z for the right arm, -Z for
	the left). "Root" moves the whole body (spins, flips, floating) without moving
	the physics root, so emotes never change where the player actually is.

	Joints an emote leaves out keep playing the default animation (idle breathing).
]]

local EmoteAnimations = {}

local BLEND = 0.25 -- seconds to ease into and out of every emote

local A = CFrame.Angles
local rad = math.rad

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function smooth(x: number): number
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

-- duration: seconds; snapshot: the moment shown on the shop card
local EMOTES = {}

-- Wave: right arm up beside the head, forearm waving side to side.
EMOTES.emote_wave = {
	duration = 2.6,
	snapshot = 0.95,
	pose = function(t)
		local wave = math.sin(t * 9) * rad(28)
		return {
			RightShoulder = A(0, 0, rad(155)),
			RightElbow = A(0, 0, rad(20) + wave),
			LeftShoulder = A(0, 0, rad(-8)),
			Neck = A(0, 0, math.sin(t * 4.5) * rad(6)),
			Waist = A(0, 0, rad(-5)),
		}
	end,
}

-- VIP Salute: snap the right hand to the brow, chin up, chest out, hold.
EMOTES.emote_salute = {
	duration = 2.4,
	snapshot = 1.1,
	pose = function(t)
		local snap = smooth(t / 0.35)
		return {
			RightShoulder = A(rad(95) * snap, 0, rad(-30) * snap),
			RightElbow = A(rad(125) * snap, 0, 0),
			LeftShoulder = A(0, 0, rad(-4)),
			Neck = A(rad(-8) * snap, 0, 0),
			Waist = A(rad(-4) * snap, 0, 0),
		}
	end,
}

-- Victory Spin: arms up in a V, two full turns with a little hop.
EMOTES.emote_spin = {
	duration = 2.2,
	snapshot = 0.85,
	pose = function(t)
		local spin = smooth(t / 1.6) * math.pi * 4
		local hop = math.sin(math.pi * clamp01((t - 0.2) / 1.2)) * 1.2
		local arms = smooth(t / 0.3)
		return {
			Root = CFrame.new(0, hop, 0) * A(0, spin, 0),
			RightShoulder = A(0, 0, rad(135) * arms),
			LeftShoulder = A(0, 0, rad(-135) * arms),
			RightElbow = A(0, 0, rad(15) * arms),
			LeftElbow = A(0, 0, rad(-15) * arms),
			Neck = A(rad(-15) * arms, 0, 0),
		}
	end,
}

-- Gravity Flip: crouch, spring up into a tucked backflip, land in a crouch.
EMOTES.emote_flip = {
	duration = 1.9,
	snapshot = 0.7,
	pose = function(t)
		local flight = clamp01((t - 0.3) / 1)
		local windUp = math.sin(math.pi * clamp01(t / 0.35))
		local landing = math.sin(math.pi * clamp01((t - 1.3) / 0.45))
		local squat = windUp + landing * 0.6
		local tuck = math.sin(math.pi * flight)
		local lift = tuck * 3.2
		local turn = smooth(flight) * math.pi * 2 -- +X: head goes back, a backflip
		local hip = A(rad(100) * tuck + rad(50) * squat, 0, 0)
		local knee = A(-rad(120) * tuck - rad(90) * squat, 0, 0)
		return {
			Root = CFrame.new(0, lift - squat * 0.6, 0) * A(turn, 0, 0),
			LeftHip = hip,
			RightHip = hip,
			LeftKnee = knee,
			RightKnee = knee,
			-- arms swing back on the wind-up, then up and around the knees
			LeftShoulder = A(rad(150) * tuck - rad(40) * windUp, 0, rad(-10)),
			RightShoulder = A(rad(150) * tuck - rad(40) * windUp, 0, rad(10)),
			LeftElbow = A(rad(40) * tuck, 0, 0),
			RightElbow = A(rad(40) * tuck, 0, 0),
			Waist = A(rad(25) * (tuck + squat * 0.5), 0, 0),
		}
	end,
}

-- Zero-G Float: drift up off the ground spread like a starfish, tumble gently, settle back down.
EMOTES.emote_float = {
	duration = 3.4,
	snapshot = 1.6,
	pose = function(t)
		local rise = smooth(t / 0.9) * (1 - smooth((t - 2.5) / 0.9))
		local drift = t * 1.3
		local reach = rad(100 + math.sin(t * 2) * 10) * rise
		return {
			Root = CFrame.new(0, (2.6 + math.sin(t * 2.2) * 0.25) * rise, 0)
				* A(math.sin(drift) * rad(18) * rise, math.sin(drift * 0.7) * rad(20) * rise, math.cos(drift * 0.8) * rad(14) * rise),
			RightShoulder = A(0, 0, reach),
			LeftShoulder = A(0, 0, -reach),
			RightElbow = A(0, 0, rad(15) * rise),
			LeftElbow = A(0, 0, rad(-15) * rise),
			RightHip = A(0, 0, rad(25) * rise),
			LeftHip = A(0, 0, rad(-25) * rise),
			RightKnee = A(-rad(20) * rise, 0, 0),
			LeftKnee = A(-rad(30) * rise, 0, 0),
			Neck = A(rad(-10) * rise, 0, 0),
		}
	end,
}

-- Clap: arms forward, hands clapping together quickly.
EMOTES.emote_clap = {
	duration = 2.4,
	snapshot = 0.95,
	pose = function(t)
		local together = (math.sin(t * 14) + 1) / 2
		return {
			RightShoulder = A(rad(75), 0, -rad(10) - rad(22) * together),
			LeftShoulder = A(rad(75), 0, rad(10) + rad(22) * together),
			RightElbow = A(rad(25), 0, 0),
			LeftElbow = A(rad(25), 0, 0),
			Neck = A(-rad(4) * together, 0, 0),
		}
	end,
}

-- Cheer: both arms pumping overhead with a little bounce.
EMOTES.emote_cheer = {
	duration = 2.4,
	snapshot = 0.6,
	pose = function(t)
		local pump = (math.sin(t * 9) + 1) / 2
		return {
			Root = CFrame.new(0, 0.25 * pump, 0),
			RightShoulder = A(0, 0, rad(130 + 25 * pump)),
			LeftShoulder = A(0, 0, -rad(130 + 25 * pump)),
			RightElbow = A(0, 0, rad(20) * pump),
			LeftElbow = A(0, 0, -rad(20) * pump),
			Neck = A(rad(-10), 0, 0),
		}
	end,
}

-- Point: right arm snaps straight out ahead, left hand on the hip.
EMOTES.emote_point = {
	duration = 2.4,
	snapshot = 1,
	pose = function(t)
		local snap = smooth(t / 0.3)
		return {
			RightShoulder = A(rad(90) * snap, rad(-10) * snap, 0),
			LeftShoulder = A(0, 0, -rad(35) * snap),
			LeftElbow = A(0, 0, rad(70) * snap),
			Waist = A(0, rad(15) * snap, 0),
			Neck = A(0, -rad(10) * snap, 0),
		}
	end,
}

-- Shrug: shoulders up, forearms out, palms up, head tilted.
EMOTES.emote_shrug = {
	duration = 2,
	snapshot = 0.8,
	pose = function(t)
		local shrug = math.sin(math.pi * clamp01((t - 0.15) / 1.5))
		return {
			Root = CFrame.new(0, 0.12 * shrug, 0),
			RightShoulder = A(0, 0, rad(20) * shrug),
			LeftShoulder = A(0, 0, -rad(20) * shrug),
			RightElbow = A(rad(80) * shrug, 0, 0),
			LeftElbow = A(rad(80) * shrug, 0, 0),
			Neck = A(0, 0, rad(12) * shrug),
		}
	end,
}

-- Bow: a deep bow from the waist, one hand across the chest, the other behind the back.
EMOTES.emote_bow = {
	duration = 2.6,
	snapshot = 1.2,
	pose = function(t)
		local bow = smooth(t / 0.5) * (1 - smooth((t - 1.8) / 0.5))
		return {
			Waist = A(-rad(55) * bow, 0, 0),
			Neck = A(-rad(15) * bow, 0, 0),
			RightShoulder = A(rad(70) * bow, 0, -rad(35) * bow),
			RightElbow = A(rad(80) * bow, 0, 0),
			LeftShoulder = A(-rad(35) * bow, 0, 0),
		}
	end,
}

-- Dab: one arm flung up and out, face buried in the other elbow.
EMOTES.emote_dab = {
	duration = 2,
	snapshot = 0.9,
	pose = function(t)
		local dab = smooth(t / 0.25)
		return {
			RightShoulder = A(rad(25) * dab, 0, rad(130) * dab),
			LeftShoulder = A(rad(95) * dab, 0, rad(55) * dab),
			LeftElbow = A(rad(115) * dab, 0, 0),
			Neck = A(-rad(30) * dab, rad(25) * dab, 0),
			Waist = A(-rad(10) * dab, -rad(10) * dab, 0),
		}
	end,
}

-- Robot: snaps between four stiff poses, 2.5 a second.
local ROBOT_JOINTS = { "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow", "Waist", "Neck" }
local ROBOT_POSES = {
	{ RightShoulder = A(0, 0, rad(80)), RightElbow = A(0, 0, rad(90)), LeftShoulder = A(0, 0, -rad(10)), Waist = A(0, rad(20), 0) },
	{ LeftShoulder = A(0, 0, -rad(80)), LeftElbow = A(0, 0, -rad(90)), RightShoulder = A(0, 0, rad(10)), Waist = A(0, -rad(20), 0) },
	{ RightShoulder = A(rad(90), 0, 0), LeftShoulder = A(rad(90), 0, 0), RightElbow = A(rad(90), 0, 0), LeftElbow = A(rad(90), 0, 0), Neck = A(0, rad(30), 0) },
	{ RightShoulder = A(rad(90), 0, 0), LeftShoulder = A(rad(90), 0, 0), Neck = A(0, -rad(30), 0) },
}
EMOTES.emote_robot = {
	duration = 3,
	snapshot = 0.7,
	pose = function(t)
		local step = ROBOT_POSES[math.floor(t * 2.5) % #ROBOT_POSES + 1]
		local pose = {}
		for _, joint in ROBOT_JOINTS do
			pose[joint] = step[joint] or CFrame.identity -- every joint held, so the snaps stay stiff
		end
		return pose
	end,
}

-- Air Guitar: one hand on the neck, the other strumming hard, head banging.
EMOTES.emote_guitar = {
	duration = 3,
	snapshot = 1,
	pose = function(t)
		local strum = math.sin(t * 16)
		local bang = math.abs(math.sin(t * 8))
		return {
			Root = CFrame.new(0, -0.2 * bang, 0),
			LeftShoulder = A(rad(55), 0, -rad(30)),
			LeftElbow = A(rad(35), 0, 0),
			RightShoulder = A(rad(25), 0, rad(15)),
			RightElbow = A(rad(75) + strum * rad(25), 0, 0),
			Waist = A(rad(10), 0, 0),
			Neck = A(-rad(12) - bang * rad(18), 0, 0),
			RightHip = A(rad(8) * bang, 0, 0),
			LeftHip = A(rad(8) * bang, 0, 0),
			RightKnee = A(-rad(15) * bang, 0, 0),
			LeftKnee = A(-rad(15) * bang, 0, 0),
		}
	end,
}

-- Jumping Jacks: arms and legs out and in with a hop each time.
EMOTES.emote_jacks = {
	duration = 3,
	snapshot = 0.45,
	pose = function(t)
		local open = (1 - math.cos(t * 7)) / 2
		return {
			Root = CFrame.new(0, math.abs(math.sin(t * 7)) * 0.5, 0),
			RightShoulder = A(0, 0, rad(15 + 150 * open)),
			LeftShoulder = A(0, 0, -rad(15 + 150 * open)),
			RightHip = A(0, 0, rad(22) * open),
			LeftHip = A(0, 0, -rad(22) * open),
		}
	end,
}

-- Push-Ups: drop face-down into a plank and pump out push-ups, then stand back up.
EMOTES.emote_pushup = {
	duration = 3.4,
	snapshot = 1.4,
	pose = function(t)
		local down = smooth(t / 0.45) * (1 - smooth((t - 2.95) / 0.45))
		local dip = (1 - math.cos(math.max(t - 0.45, 0) * 4.5)) / 2 * down
		return {
			Root = CFrame.new(0, -1.6 * down - 0.5 * dip, 0) * A(-rad(90) * down, 0, 0), -- -X tips the body face-down
			RightShoulder = A(rad(90) * down - rad(35) * dip, 0, rad(15) * down),
			LeftShoulder = A(rad(90) * down - rad(35) * dip, 0, -rad(15) * down),
			RightElbow = A(rad(70) * dip, 0, 0),
			LeftElbow = A(rad(70) * dip, 0, 0),
			Neck = A(rad(20) * down, 0, 0),
		}
	end,
}

-- Chill Sit: sit down cross-legged, lean back and look around.
EMOTES.emote_sit = {
	duration = 3.6,
	snapshot = 1.6,
	pose = function(t)
		local sit = smooth(t / 0.6) * (1 - smooth((t - 3) / 0.6))
		return {
			Root = CFrame.new(0, -1.75 * sit, 0),
			RightHip = A(rad(85) * sit, 0, rad(30) * sit),
			LeftHip = A(rad(85) * sit, 0, -rad(30) * sit),
			RightKnee = A(-rad(125) * sit, 0, 0),
			LeftKnee = A(-rad(125) * sit, 0, 0),
			RightShoulder = A(rad(25) * sit, 0, rad(10) * sit),
			LeftShoulder = A(rad(25) * sit, 0, -rad(10) * sit),
			RightElbow = A(rad(45) * sit, 0, 0),
			LeftElbow = A(rad(45) * sit, 0, 0),
			Waist = A(rad(8) * sit, 0, 0),
			Neck = A(0, math.sin(t * 1.2) * rad(15) * sit, 0),
		}
	end,
}

-- Moonwalk: feet glide alternately, heel up, body leaning back.
EMOTES.emote_moonwalk = {
	duration = 3.2,
	snapshot = 1,
	pose = function(t)
		local step = t * 5
		return {
			Root = CFrame.new(0, 0, math.sin(step * 0.5) * 0.25) * A(rad(4), 0, 0),
			RightHip = A(math.sin(step) * rad(18), 0, 0),
			LeftHip = A(-math.sin(step) * rad(18), 0, 0),
			RightKnee = A(-math.max(0, math.sin(step)) * rad(45), 0, 0),
			LeftKnee = A(-math.max(0, -math.sin(step)) * rad(45), 0, 0),
			RightShoulder = A(math.sin(step) * rad(15), 0, rad(8)),
			LeftShoulder = A(-math.sin(step) * rad(15), 0, -rad(8)),
			Waist = A(rad(6), 0, 0),
			Neck = A(-rad(5) + math.sin(step * 2) * rad(4), 0, 0),
		}
	end,
}

-- Levitate: cross-legged, hands on knees, rising off the ground and turning slowly once.
EMOTES.emote_meditate = {
	duration = 3.8,
	snapshot = 1.9,
	pose = function(t)
		local rise = smooth(t / 0.9) * (1 - smooth((t - 3) / 0.8))
		local turn = smooth((t - 0.6) / 2.6) * math.pi * 2 -- one full turn, ending facing forward
		return {
			Root = CFrame.new(0, (1.4 + math.sin(t * 2) * 0.15) * rise, 0) * A(0, turn, 0),
			RightHip = A(rad(85) * rise, 0, rad(35) * rise),
			LeftHip = A(rad(85) * rise, 0, -rad(35) * rise),
			RightKnee = A(-rad(130) * rise, 0, 0),
			LeftKnee = A(-rad(130) * rise, 0, 0),
			RightShoulder = A(rad(20) * rise, 0, rad(25) * rise),
			LeftShoulder = A(rad(20) * rise, 0, -rad(25) * rise),
			RightElbow = A(rad(50) * rise, 0, 0),
			LeftElbow = A(rad(50) * rise, 0, 0),
			Neck = A(-rad(8) * rise, 0, 0),
		}
	end,
}

-- Cartwheel: arms up and legs spread, a full sideways wheel over the hands.
EMOTES.emote_cartwheel = {
	duration = 2.3,
	snapshot = 0.9,
	pose = function(t)
		local wheel = clamp01((t - 0.25) / 1.6)
		local spread = smooth(t / 0.25) * (1 - smooth((t - 1.9) / 0.3))
		return {
			Root = CFrame.new(0, math.sin(math.pi * wheel) * 1.4, 0) * A(0, 0, smooth(wheel) * math.pi * 2),
			RightShoulder = A(0, 0, rad(165) * spread),
			LeftShoulder = A(0, 0, -rad(165) * spread),
			RightHip = A(0, 0, rad(35) * spread),
			LeftHip = A(0, 0, -rad(35) * spread),
		}
	end,
}

-- Anti-Gravity Spin: float up, flip upside down, spin twice with arms out, flip back and land.
EMOTES.emote_upsidedown = {
	duration = 4.2,
	snapshot = 1.9,
	pose = function(t)
		local rise = smooth(t / 0.8) * (1 - smooth((t - 3.4) / 0.8))
		local flip = smooth((t - 0.4) / 0.7) * (1 - smooth((t - 2.9) / 0.7))
		local spin = smooth((t - 1.1) / 1.8) * math.pi * 4
		return {
			Root = CFrame.new(0, 3.4 * rise, 0) * A(0, spin, 0) * A(math.pi * flip, 0, 0),
			RightShoulder = A(0, 0, rad(95) * rise),
			LeftShoulder = A(0, 0, -rad(95) * rise),
			RightHip = A(0, 0, rad(8) * rise),
			LeftHip = A(0, 0, -rad(8) * rise),
			Neck = A(rad(15) * flip, 0, 0),
		}
	end,
}

-- Singularity (Exclusive, Event Horizon LV 50): rise up, curl into a tight ball and spin
-- end over end, then burst open, arms and legs flung wide, and drop back down.
EMOTES.emote_singularity = {
	duration = 2.6,
	snapshot = 1.2,
	pose = function(t)
		local rise = smooth(t / 0.5) * (1 - smooth((t - 2.2) / 0.4))
		local tuck = smooth((t - 0.2) / 0.4) * (1 - smooth((t - 1.9) / 0.25))
		local spread = math.sin(math.pi * clamp01((t - 1.9) / 0.5))
		local spin = smooth((t - 0.4) / 1.5) -- whole turns only, so it ends upright
		return {
			Root = CFrame.new(0, 2.2 * rise, 0) * A(0, spin * math.pi * 2, 0) * A(spin * math.pi * 4, 0, 0),
			Waist = A(-rad(30) * tuck, 0, 0),
			Neck = A(-rad(25) * tuck, 0, 0),
			RightHip = A(rad(110) * tuck, 0, rad(30) * spread),
			LeftHip = A(rad(110) * tuck, 0, -rad(30) * spread),
			RightKnee = A(-rad(130) * tuck, 0, 0),
			LeftKnee = A(-rad(130) * tuck, 0, 0),
			RightShoulder = A(rad(120) * tuck, 0, rad(20) * tuck + rad(150) * spread),
			LeftShoulder = A(rad(120) * tuck, 0, -rad(20) * tuck - rad(150) * spread),
			RightElbow = A(rad(90) * tuck, 0, 0),
			LeftElbow = A(rad(90) * tuck, 0, 0),
		}
	end,
}

-- Public API ---------------------------------------------------------------------------

function EmoteAnimations.get(emoteId: string)
	return EMOTES[emoteId]
end

-- Joint transforms at time t, already eased in at the start and out at the end.
function EmoteAnimations.pose(emoteId: string, t: number): { [string]: CFrame }
	local emote = EMOTES[emoteId]
	local weight = smooth(t / BLEND) * (1 - smooth((t - (emote.duration - BLEND)) / BLEND))
	local pose = {}
	for joint, transform in emote.pose(t) do
		pose[joint] = CFrame.identity:Lerp(transform, weight)
	end
	return pose
end

return EmoteAnimations
