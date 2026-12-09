--[[
	TrailPreview
	Card art for trail cosmetics: a classic default-coloured R15 character frozen
	mid-sprint in a ViewportFrame, with the trail streaming out behind it.

	The rig (MenuRigs.Runner) is stored in its rest pose, so the stride is built
	by rotating each limb about its rig attachments. Real Trail instances don't
	render inside ViewportFrames, so the trail is a ribbon of neon segments that
	matches the in-game look (CosmeticService): colour -> color2, fading out and
	narrowing toward the tail. Lightning-style trails draw jagged bolts with a
	white core, a blue sheath, forks and sparks instead; galaxy-style trails a
	dark starry band in a nebula glow with two weaving strands and stars;
	black-hole trails a black orb with a glowing rim and accretion ring leading
	dark smoke, a snaking purple strand, glints and debris; twin trails two
	stacked ribbons; sparkle trails a ribbon shedding glints; snow trails a
	ribbon shedding six-armed snowflakes; cloud trails a faint vapour streak
	with puffy clouds along it.

	TrailPreview.zoom(item) opens the same scene large on top of the menu; for
	Gravity / Tag Effects (EffectPreview) and Emotes (EmotePreview) it plays the
	animation on a loop.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Cosmetics = require(ReplicatedStorage:WaitForChild("GraviTag").Config.CosmeticDefinitions)
local UIKit = require(script.Parent.UIKit)

local C = UIKit.Colors

local TEMPLATE = ReplicatedStorage:WaitForChild("GraviTag"):WaitForChild("MenuRigs"):WaitForChild("Runner")

-- classic default avatar colours
local SKIN = BrickColor.new("Bright yellow").Color
local SHIRT = BrickColor.new("Bright blue").Color
local PANTS = BrickColor.new("Br. yellowish green").Color
local PART_COLORS = {
	Head = SKIN,
	UpperTorso = SHIRT,
	LowerTorso = SHIRT,
	LeftUpperArm = SKIN,
	LeftLowerArm = SKIN,
	LeftHand = SKIN,
	RightUpperArm = SKIN,
	RightLowerArm = SKIN,
	RightHand = SKIN,
	LeftUpperLeg = PANTS,
	LeftLowerLeg = PANTS,
	LeftFoot = PANTS,
	RightUpperLeg = PANTS,
	RightLowerLeg = PANTS,
	RightFoot = PANTS,
}

-- Mid-stride sprint. Degrees about the body's X axis, each relative to the
-- previous joint; positive swings a limb forward.
local LEAN = -12
local POSE = {
	Left = { arm = { 55, 75, 10 }, leg = { -50, -90, 20 } }, -- left arm forward, left leg kicking back
	Right = { arm = { -45, 35, 0 }, leg = { 55, -30, -10 } }, -- right leg reaching forward
}

-- Trail ribbon, in root space: same height as the in-game trail's attachments,
-- set a little to the far side so it streams behind the body instead of through it
local TRAIL_TOP, TRAIL_BOTTOM, TRAIL_Z = 0.6, -1.2, 0.3
local TRAIL_X = -0.8
local TRAIL_LENGTH = 9
local TRAIL_SEGMENTS = 18

local TrailPreview = {}

local rest = nil -- [partName] = position relative to the root in the rest pose
local joints = nil -- [jointName] = joint pivot relative to the root

local function loadRest()
	if rest then
		return
	end
	rest, joints = {}, {}
	local root = TEMPLATE.HumanoidRootPart.CFrame
	for _, part in TEMPLATE:GetChildren() do
		if part:IsA("BasePart") then
			rest[part.Name] = root:PointToObjectSpace(part.Position)
		end
	end
	local function pivot(partName: string, attachmentName: string): Vector3
		local attachment = TEMPLATE[partName]:FindFirstChild(attachmentName)
		return root:PointToObjectSpace(attachment.WorldPosition)
	end
	joints.Root = pivot("HumanoidRootPart", "RootRigAttachment")
	joints.Waist = pivot("LowerTorso", "WaistRigAttachment")
	joints.Neck = pivot("UpperTorso", "NeckRigAttachment")
	for _, side in { "Left", "Right" } do
		joints[side .. "Shoulder"] = pivot("UpperTorso", side .. "ShoulderRigAttachment")
		joints[side .. "Elbow"] = pivot(side .. "UpperArm", side .. "ElbowRigAttachment")
		joints[side .. "Wrist"] = pivot(side .. "LowerArm", side .. "WristRigAttachment")
		joints[side .. "Hip"] = pivot("LowerTorso", side .. "HipRigAttachment")
		joints[side .. "Knee"] = pivot(side .. "UpperLeg", side .. "KneeRigAttachment")
		joints[side .. "Ankle"] = pivot(side .. "LowerLeg", side .. "AnkleRigAttachment")
	end
end

-- Rotate a three-part limb down its joint chain; each angle adds to the last.
local function poseLimb(cframes, parts: { string }, pivots: { Vector3 }, angles: { number })
	local rotation = CFrame.identity
	local placed = pivots[1]
	for index = 1, 3 do
		rotation *= CFrame.Angles(math.rad(angles[index]), 0, 0)
		cframes[parts[index]] = CFrame.new(placed) * rotation * CFrame.new(rest[parts[index]] - pivots[index])
		if index < 3 then
			placed += rotation:VectorToWorldSpace(pivots[index + 1] - pivots[index])
		end
	end
end

local function buildRunner(): Model
	local cframes = {}
	for name, position in rest do
		cframes[name] = CFrame.new(position)
	end
	for _, side in { "Left", "Right" } do
		poseLimb(
			cframes,
			{ side .. "UpperArm", side .. "LowerArm", side .. "Hand" },
			{ joints[side .. "Shoulder"], joints[side .. "Elbow"], joints[side .. "Wrist"] },
			POSE[side].arm
		)
		poseLimb(
			cframes,
			{ side .. "UpperLeg", side .. "LowerLeg", side .. "Foot" },
			{ joints[side .. "Hip"], joints[side .. "Knee"], joints[side .. "Ankle"] },
			POSE[side].leg
		)
	end

	local lean = CFrame.Angles(math.rad(LEAN), 0, 0)
	for name, cframe in cframes do
		cframes[name] = lean * cframe
	end
	return TrailPreview.dress(cframes)
end

-- A copy of the rig in classic default colours with the classic face, each part
-- placed at cframes[partName] (root space).
function TrailPreview.dress(cframes): Model
	local model = TEMPLATE:Clone()
	for _, child in model:GetDescendants() do
		if child:IsA("Highlight") or child:IsA("BodyColors") then
			child:Destroy()
		end
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CFrame = cframes[part.Name] or part.CFrame
			part.Color = PART_COLORS[part.Name] or part.Color
			part.Transparency = if part.Name == "HumanoidRootPart" then 1 else 0
		end
	end
	if not model.Head:FindFirstChildOfClass("Decal") then
		local face = Instance.new("Decal")
		face.Name = "face"
		face.Texture = "rbxasset://textures/face.png" -- the classic smile
		face.Face = Enum.NormalId.Front
		face.Parent = model.Head
	end
	return model
end

-- R15 joint tree in the same order a Motor6D rig resolves it: each part hangs off
-- its parent at the joint's pivot.
local JOINT_TREE = {
	{ part = "LowerTorso", parent = "HumanoidRootPart", joint = "Root" },
	{ part = "UpperTorso", parent = "LowerTorso", joint = "Waist" },
	{ part = "Head", parent = "UpperTorso", joint = "Neck" },
}
for _, side in { "Left", "Right" } do
	table.insert(JOINT_TREE, { part = side .. "UpperArm", parent = "UpperTorso", joint = side .. "Shoulder" })
	table.insert(JOINT_TREE, { part = side .. "LowerArm", parent = side .. "UpperArm", joint = side .. "Elbow" })
	table.insert(JOINT_TREE, { part = side .. "Hand", parent = side .. "LowerArm", joint = side .. "Wrist" })
	table.insert(JOINT_TREE, { part = side .. "UpperLeg", parent = "LowerTorso", joint = side .. "Hip" })
	table.insert(JOINT_TREE, { part = side .. "LowerLeg", parent = side .. "UpperLeg", joint = side .. "Knee" })
	table.insert(JOINT_TREE, { part = side .. "Foot", parent = side .. "LowerLeg", joint = side .. "Ankle" })
end

-- Part CFrames (root space) for a pose of Motor6D-style joint Transforms, the
-- same thing Roblox computes as Part0.CFrame * C0 * Transform * C1:Inverse().
function TrailPreview.solvePose(pose: { [string]: CFrame }): { [string]: CFrame }
	loadRest()
	local cframes = { HumanoidRootPart = CFrame.identity }
	for _, link in JOINT_TREE do
		local pivot = joints[link.joint]
		cframes[link.part] = cframes[link.parent]
			* CFrame.new(pivot - rest[link.parent])
			* (pose[link.joint] or CFrame.identity)
			* CFrame.new(rest[link.part] - pivot)
	end
	return cframes
end

-- heightScale widens / narrows the band; xShift moves it nearer (+) or further (-) from the
-- camera; yShift moves it up (+) or down (-)
local function ribbon(trail: Model, color: Color3, color2: Color3, baseTransparency: number, heightScale: number?, xShift: number?, yShift: number?)
	local center = (TRAIL_TOP + TRAIL_BOTTOM) / 2 + (yShift or 0)
	local fullHeight = (TRAIL_TOP - TRAIL_BOTTOM) * (heightScale or 1)
	local x = TRAIL_X + (xShift or 0)
	-- a gentle rise and fall so the ribbon reads as motion, not a flat sheet
	local function point(t: number): Vector3
		return Vector3.new(x, center + math.sin(t * math.pi * 1.6) * 0.35 * t, TRAIL_Z + t * TRAIL_LENGTH)
	end
	for index = 1, TRAIL_SEGMENTS do
		local t0, t1 = (index - 1) / TRAIL_SEGMENTS, index / TRAIL_SEGMENTS
		local mid = (t0 + t1) / 2
		local a, b = point(t0), point(t1)
		local segment = Instance.new("Part")
		segment.Anchored = true
		segment.Material = Enum.Material.Neon
		segment.Color = color:Lerp(color2, mid)
		segment.Transparency = math.min(baseTransparency + (0.95 - baseTransparency) * mid ^ 1.3, 0.95)
		-- same width curve as the real trail: full at the body, 20% at the tail
		segment.Size = Vector3.new(0.08, fullHeight * (1 - 0.8 * mid), (b - a).Magnitude + 0.02)
		segment.CFrame = CFrame.lookAt((a + b) / 2, b)
		segment.Parent = trail
	end
end

-- Lightning ---------------------------------------------------------------------------

-- The three main bolt heights / offsets of CosmeticService's in-game lightning trail.
local LIGHTNING_BOLTS = {
	{ x = 0.25, y = 0.45 },
	{ x = -0.3, y = -0.25 },
	{ x = 0.1, y = -0.95 },
}

local function beam(trail: Model, a: Vector3, b: Vector3, thickness: number, color: Color3, transparency: number)
	local part = Instance.new("Part")
	part.Anchored = true
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = Vector3.new(thickness, thickness, (b - a).Magnitude + thickness * 0.5)
	part.CFrame = CFrame.lookAt((a + b) / 2, b)
	part.Parent = trail
end

local function lightning(trail: Model, item)
	local rng = Random.new(1207) -- fixed seed: the same picture every time
	ribbon(trail, item.color2, item.color2, 0.7) -- faint blue glow behind the bolts

	for _, bolt in LIGHTNING_BOLTS do
		local x = TRAIL_X + bolt.x
		local points = { Vector3.new(x, bolt.y, TRAIL_Z) }
		local z = TRAIL_Z
		while z < TRAIL_Z + TRAIL_LENGTH do
			z += rng:NextNumber(0.5, 1.1)
			table.insert(points, Vector3.new(x + rng:NextNumber(-0.15, 0.15), bolt.y + rng:NextNumber(-0.6, 0.6), z))
		end
		for index = 1, #points - 1 do
			local a, b = points[index], points[index + 1]
			local t = (index - 0.5) / (#points - 1)
			local fade = t ^ 1.4
			-- blue sheath, then a thin white-hot core inside it
			beam(trail, a, b, 0.32 * (1 - 0.4 * t), item.color2, math.min(0.3 + 0.55 * fade, 0.97))
			beam(trail, a, b, 0.11 * (1 - 0.3 * t), item.color:Lerp(item.color2, t * 0.5), math.min(0.75 * fade, 0.95))
			-- the odd fork crackling off the main bolt
			if t < 0.8 and rng:NextNumber() < 0.25 then
				local fork = a + Vector3.new(0, rng:NextNumber(-0.7, 0.7), rng:NextNumber(0.4, 0.9))
				beam(trail, a, fork, 0.07, item.color:Lerp(item.color2, 0.4), math.min(0.25 + 0.6 * fade, 0.95))
			end
		end
	end

	-- sparks: small glowing dashes scattered behind the runner
	for _ = 1, 22 do
		local t = rng:NextNumber(0.05, 0.9)
		local size = rng:NextNumber(0.14, 0.26)
		local spark = Instance.new("Part")
		spark.Anchored = true
		spark.Material = Enum.Material.Neon
		spark.Color = item.color:Lerp(item.color2, rng:NextNumber(0, 0.6))
		spark.Transparency = 0.1 + 0.6 * t
		spark.Size = Vector3.new(size, size * 0.6, size * 2)
		spark.CFrame = CFrame.new(TRAIL_X + rng:NextNumber(-0.6, 0.6), rng:NextNumber(-1.4, 1), TRAIL_Z + t * TRAIL_LENGTH)
		spark.Parent = trail
	end
end

-- Galaxy -------------------------------------------------------------------------------

local GALAXY_SPACE = Color3.fromRGB(14, 10, 50)
local GALAXY_PINK = Color3.fromRGB(255, 120, 235)
local STAR_COLORS = { Color3.new(1, 1, 1), GALAXY_PINK, Color3.fromRGB(150, 190, 255) }

-- A four-point star: two thin crossed bars (facing the camera's side) and a bright centre.
local function star(trail: Model, position: Vector3, size: number, color: Color3, transparency: number)
	for _, dimensions in { Vector3.new(0.05, size, 0.05), Vector3.new(0.05, 0.05, size * 0.8) } do
		local bar = Instance.new("Part")
		bar.Anchored = true
		bar.Material = Enum.Material.Neon
		bar.Color = color
		bar.Transparency = transparency
		bar.Size = dimensions
		bar.CFrame = CFrame.new(position)
		bar.Parent = trail
	end
	local core = Instance.new("Part")
	core.Anchored = true
	core.Material = Enum.Material.Neon
	core.Color = Color3.new(1, 1, 1)
	core.Transparency = transparency
	core.Size = Vector3.new(0.13, 0.13, 0.13)
	core.CFrame = CFrame.new(position)
	core.Parent = trail
end

local function galaxy(trail: Model, item)
	local rng = Random.new(4242) -- fixed seed: the same picture every time
	ribbon(trail, GALAXY_SPACE, item.color:Lerp(GALAXY_SPACE, 0.6), 0.15, 1.3, -0.05) -- deep space band
	ribbon(trail, item.color, item.color2, 0.5, 1.9, 0.05) -- nebula glow around it

	-- two bright strands weaving around each other
	local center = (TRAIL_TOP + TRAIL_BOTTOM) / 2
	for index, phase in { 0, math.pi } do
		local previous = nil
		local steps = 36
		for step = 0, steps do
			local t = step / steps
			local angle = t * math.pi * 2.4 + phase
			local point = Vector3.new(
				TRAIL_X + 0.1 + math.cos(angle) * 0.25,
				center + math.sin(angle) * 0.95 * (0.55 + 0.45 * t),
				TRAIL_Z + t * TRAIL_LENGTH
			)
			if previous then
				local tint = if index == 1 then item.color else item.color2
				beam(trail, previous, point, 0.12 * (1 - 0.5 * t), Color3.fromRGB(220, 235, 255):Lerp(tint, t), math.min(0.05 + 0.85 * t ^ 1.5, 0.95))
			end
			previous = point
		end
	end

	-- big twinkling stars, then fine glowing specks
	for _ = 1, 9 do
		local t = rng:NextNumber(0.05, 0.95)
		local position = Vector3.new(TRAIL_X + rng:NextNumber(0, 0.8), center + rng:NextNumber(-1.5, 1.5), TRAIL_Z + t * TRAIL_LENGTH)
		star(trail, position, rng:NextNumber(0.5, 1.1), STAR_COLORS[rng:NextInteger(1, #STAR_COLORS)], 0.05 + 0.45 * t)
	end
	for _ = 1, 22 do
		local t = rng:NextNumber(0.02, 0.98)
		local size = rng:NextNumber(0.1, 0.2)
		local speck = Instance.new("Part")
		speck.Anchored = true
		speck.Material = Enum.Material.Neon
		speck.Color = STAR_COLORS[rng:NextInteger(1, #STAR_COLORS)]
		speck.Transparency = 0.1 + 0.6 * t
		speck.Size = Vector3.new(size, size, size)
		speck.CFrame = CFrame.new(TRAIL_X + rng:NextNumber(-0.4, 0.9), center + rng:NextNumber(-1.6, 1.6), TRAIL_Z + t * TRAIL_LENGTH)
		speck.Parent = trail
	end
end

-- Black hole ---------------------------------------------------------------------------

local HOLE_PINK = Color3.fromRGB(235, 150, 255)
-- matches the camera in TrailPreview.build; used to tuck the rim glow behind the orb
local CAMERA_DIRECTION = (Vector3.new(0, -0.6, 2.6) - Vector3.new(13, 1.6, -6)).Unit

local function ball(trail: Model, position: Vector3, diameter: number, color: Color3, transparency: number, material: Enum.Material)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.Material = material
	part.Color = color
	part.Transparency = transparency
	part.Size = Vector3.new(diameter, diameter, diameter)
	part.CFrame = CFrame.new(position)
	part.Parent = trail
end

local function ring(trail: Model, frame: CFrame, radius: number, thickness: number, color: Color3, transparency: number)
	local steps = 40
	local previous = nil
	for step = 0, steps do
		local angle = step / steps * math.pi * 2
		local point = frame:PointToWorldSpace(Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius))
		if previous then
			beam(trail, previous, point, thickness, color, transparency)
		end
		previous = point
	end
end

local function blackHole(trail: Model, item)
	local rng = Random.new(666) -- fixed seed: the same picture every time
	local center = (TRAIL_TOP + TRAIL_BOTTOM) / 2
	-- far enough behind the runner that the body doesn't hide it
	local orbPosition = Vector3.new(TRAIL_X + 0.3, center + 0.2, TRAIL_Z + 2.8)
	ribbon(trail, Color3.new(0, 0, 0), item.color, 0.1, 1.5, -0.05) -- dark smoke body
	ribbon(trail, item.color2, item.color2:Lerp(Color3.new(0, 0, 0), 0.3), 0.6, 2, 0.05) -- purple haze

	-- a bright strand snaking through the smoke, and a fainter one
	for _, spec in { { amp = 0.55, phase = 0, thickness = 0.1, start = 0 }, { amp = 0.35, phase = 2.2, thickness = 0.06, start = 0.35 } } do
		local previous = nil
		local steps = 36
		for step = 0, steps do
			local t = step / steps
			local point = Vector3.new(
				TRAIL_X + 0.15,
				center + math.sin(t * math.pi * 3 + spec.phase) * spec.amp * (0.4 + 0.6 * t),
				orbPosition.Z + t * (TRAIL_Z + TRAIL_LENGTH - orbPosition.Z)
			)
			if previous then
				beam(trail, previous, point, spec.thickness * (1 - 0.4 * t), HOLE_PINK:Lerp(item.color2, t), math.min(spec.start + 0.6 * t ^ 1.4, 0.95))
			end
			previous = point
		end
	end

	-- the black hole, just behind the runner: a glowing halo tucked behind a black orb
	-- reads as the bright rim, then a tilted accretion ring around both
	ball(trail, orbPosition + CAMERA_DIRECTION * 0.45, 2.15, Color3.fromRGB(200, 120, 255), 0.3, Enum.Material.Neon)
	ball(trail, orbPosition, 1.8, Color3.new(0, 0, 0), 0, Enum.Material.Neon) -- unlit: flat pitch black
	local disk = CFrame.new(orbPosition) * CFrame.Angles(math.rad(15), 0, math.rad(-20))
	ring(trail, disk, 1.55, 0.09, Color3.fromRGB(250, 225, 255), 0)
	ring(trail, disk, 1.9, 0.06, item.color2, 0.35)

	-- glowing purple glints and dark debris drifting off the trail
	for _ = 1, 14 do
		local t = rng:NextNumber(0.1, 0.95)
		local size = rng:NextNumber(0.12, 0.2)
		local glint = Instance.new("Part")
		glint.Anchored = true
		glint.Material = Enum.Material.Neon
		glint.Color = HOLE_PINK:Lerp(item.color2, rng:NextNumber())
		glint.Transparency = 0.1 + 0.5 * t
		glint.Size = Vector3.new(size, size, size)
		glint.CFrame = CFrame.new(TRAIL_X + rng:NextNumber(-0.3, 0.9), center + rng:NextNumber(-1.6, 1.4), TRAIL_Z + t * TRAIL_LENGTH)
		glint.Parent = trail
	end
	for _ = 1, 10 do
		local t = rng:NextNumber(0.15, 0.95)
		local size = rng:NextNumber(0.15, 0.3)
		local debris = Instance.new("Part")
		debris.Anchored = true
		debris.Material = Enum.Material.SmoothPlastic
		debris.Color = Color3.fromRGB(15, 10, 25)
		debris.Size = Vector3.new(size, size, size)
		debris.CFrame = CFrame.new(TRAIL_X + rng:NextNumber(-0.3, 0.9), center + rng:NextNumber(-1.5, 1.3), TRAIL_Z + t * TRAIL_LENGTH)
			* CFrame.Angles(rng:NextNumber(0, 6.3), rng:NextNumber(0, 6.3), rng:NextNumber(0, 6.3))
		debris.Parent = trail
	end
end

-- Cloud ---------------------------------------------------------------------------------

-- A faint vapour streak with puffy clouds along it: clusters of soft lit balls that
-- grow, tint toward color2 and thin out toward the tail.
local function cloud(trail: Model, item)
	local rng = Random.new(2024) -- fixed seed: the same picture every time
	local center = (TRAIL_TOP + TRAIL_BOTTOM) / 2
	ribbon(trail, item.color, item.color2, 0.6, 0.35, 0, 0.1)
	local PUFFS = 8
	for index = 1, PUFFS do
		local t = (index - 0.5) / PUFFS
		local puffCenter = Vector3.new(
			TRAIL_X - 0.2 + rng:NextNumber(-0.2, 0.2),
			center + 0.2 + math.sin(t * math.pi * 1.6) * 0.35 * t + rng:NextNumber(-0.25, 0.25),
			TRAIL_Z + 1.2 + t * (TRAIL_LENGTH - 1.2)
		)
		local scale = 0.8 + 1.1 * t
		local color = Color3.new(1, 1, 1):Lerp(item.color2, 0.1 + 0.25 * t)
		for _ = 1, 4 do
			local offset = Vector3.new(rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.35, 0.45), rng:NextNumber(-0.6, 0.6)) * scale
			ball(trail, puffCenter + offset, scale * rng:NextNumber(0.7, 1.1), color, math.min(0.05 + 0.6 * t ^ 1.3, 0.85), Enum.Material.SmoothPlastic)
		end
	end
end

local function buildTrail(item): Model
	local trail = Instance.new("Model")
	trail.Name = "Trail"
	if item.style == "lightning" then
		lightning(trail, item)
	elseif item.style == "galaxy" then
		galaxy(trail, item)
	elseif item.style == "blackhole" then
		blackHole(trail, item)
	elseif item.style == "cloud" then
		cloud(trail, item)
	elseif item.style == "twin" then
		-- same bands as CosmeticService's twin trail: upper and lower, colors swapped
		ribbon(trail, item.color, item.color2, 0.15, 0.3, 0, 0.72)
		ribbon(trail, item.color2, item.color, 0.15, 0.3, 0, -0.53)
	elseif item.style == "snow" then
		ribbon(trail, item.color, item.color2, 0.25)
		local rng = Random.new(1212) -- fixed seed: the same picture every time
		local center = (TRAIL_TOP + TRAIL_BOTTOM) / 2
		for _ = 1, 11 do
			local t = rng:NextNumber(0.05, 0.9)
			local size = rng:NextNumber(0.35, 0.6)
			local position = Vector3.new(TRAIL_X + rng:NextNumber(0, 0.9), center + rng:NextNumber(-1.6, 1) - t * 0.8, TRAIL_Z + t * TRAIL_LENGTH)
			local color = item.color:Lerp(item.color2, rng:NextNumber()):Lerp(Color3.new(1, 1, 1), 0.4)
			-- six arms: three bars crossed at 60 degrees, in the plane facing the camera's side
			for arm = 0, 2 do
				local bar = Instance.new("Part")
				bar.Anchored = true
				bar.Material = Enum.Material.Neon
				bar.Color = color
				bar.Transparency = 0.05 + 0.5 * t
				bar.Size = Vector3.new(0.05, size, 0.05)
				bar.CFrame = CFrame.new(position) * CFrame.Angles(arm * math.pi / 3 + t * 2, 0, 0)
				bar.Parent = trail
			end
		end
	elseif item.style == "sparkle" then
		ribbon(trail, item.color, item.color2, 0.25)
		local rng = Random.new(808) -- fixed seed: the same picture every time
		local center = (TRAIL_TOP + TRAIL_BOTTOM) / 2
		for _ = 1, 14 do
			local t = rng:NextNumber(0.05, 0.9)
			local size = rng:NextNumber(0.1, 0.2)
			local glint = Instance.new("Part")
			glint.Anchored = true
			glint.Material = Enum.Material.Neon
			glint.Color = item.color:Lerp(item.color2, rng:NextNumber()):Lerp(Color3.new(1, 1, 1), 0.3)
			glint.Transparency = 0.1 + 0.6 * t
			glint.Size = Vector3.new(size, size, size)
			glint.CFrame = CFrame.new(TRAIL_X + rng:NextNumber(-0.3, 0.8), center + rng:NextNumber(-1.4, 1.2), TRAIL_Z + t * TRAIL_LENGTH)
				* CFrame.Angles(0, 0, math.rad(45))
			glint.Parent = trail
		end
	else
		ribbon(trail, item.color, item.color2, 0.25)
	end
	return trail
end

-- The posed mid-sprint character on its own (EffectPreview uses it too).
function TrailPreview.runner(): Model
	loadRest()
	return buildRunner()
end

-- Fills `parent` with the preview; returns the ViewportFrame.
function TrailPreview.build(item, parent: GuiObject): ViewportFrame
	loadRest()
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "TrailPreview"
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(165, 170, 190)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-1, -1, -0.6)

	buildRunner().Parent = viewport
	buildTrail(item).Parent = viewport

	-- three-quarter view from the front: the runner faces right, the trail streams left
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(13, 1.6, -6), Vector3.new(0, -0.6, 2.6))
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	viewport.Parent = parent
	return viewport
end

-- Dark stage faintly lit in the trail's colours (shared by cards and the zoom view).
function TrailPreview.stage(item, frame: GuiObject)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.new("UIGradient", {
		Color = ColorSequence.new(C.Background:Lerp(item.color2, 0.3), C.Background:Lerp(item.color, 0.12)),
		Parent = frame,
	})
end

-- Zoom view --------------------------------------------------------------------------

local zoom = nil -- { gui, overlay, scale, stage, rarity, name }

local CATEGORY_NAMES = {
	Trails = "TRAIL",
	GravityEffects = "GRAVITY EFFECT",
	TagEffects = "TAG EFFECT",
	Emotes = "EMOTE",
}

local function stopZoomAnimation()
	if zoom and zoom.stop then
		zoom.stop()
		zoom.stop = nil
	end
end

local function closeZoom()
	if not zoom or not zoom.overlay.Visible then
		return
	end
	stopZoomAnimation()
	local fade = UIKit.tween(zoom.overlay, 0.15, { BackgroundTransparency = 1 })
	UIKit.tween(zoom.fit, 0.15, { Scale = zoom.baseScale * 0.9 })
	zoom.panel.Visible = false
	fade.Completed:Connect(function()
		if not zoom.panel.Visible then
			zoom.overlay.Visible = false
		end
	end)
end

local function buildZoom()
	local gui = UIKit.new("ScreenGui", {
		Name = "GraviTagTrailZoom",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 25, -- above the menu, below match screens
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	-- full-screen button: clicking anywhere closes
	local overlay = UIKit.new("TextButton", {
		Name = "Overlay",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	overlay.Activated:Connect(closeZoom)

	local panel = UIKit.panel({
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(760, 530),
		Parent = overlay,
	})
	local fit = UIKit.new("UIScale", { Parent = panel }) -- fits the screen; also tweened for the pop-in
	local popHolder = panel

	local stage = UIKit.new("Frame", {
		Name = "Stage",
		Size = UDim2.fromOffset(720, 405),
		Position = UDim2.fromOffset(20, 20),
		ClipsDescendants = true,
		Parent = popHolder,
	}, { UIKit.corner(12) })
	local rarity = UIKit.label({
		Text = "",
		TextSize = 14,
		Size = UDim2.fromOffset(400, 18),
		Position = UDim2.fromOffset(22, 440),
		Parent = popHolder,
	})
	local name = UIKit.label({
		Text = "",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 32,
		Size = UDim2.fromOffset(500, 38),
		Position = UDim2.fromOffset(22, 460),
		Parent = popHolder,
	})
	UIKit.label({
		Text = "CLICK ANYWHERE TO CLOSE",
		TextSize = 12,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(300, 18),
		Position = UDim2.fromOffset(438, 478),
		Parent = popHolder,
	})
	local close = UIKit.button({
		name = "Close",
		text = "X",
		size = UDim2.fromOffset(40, 40),
		position = UDim2.fromOffset(690, 30),
		textSize = 18,
		parent = popHolder,
	})
	UIKit.onClick(close, closeZoom)

	zoom = { gui = gui, overlay = overlay, panel = panel, fit = fit, baseScale = 1, stage = stage, rarity = rarity, name = name }
	local function rescale()
		local viewport = Workspace.CurrentCamera.ViewportSize
		zoom.baseScale = math.clamp(math.min(viewport.X / 1280, viewport.Y / 720) * 1.05, 0.4, 2)
		fit.Scale = zoom.baseScale
	end
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()
end

function TrailPreview.zoom(item)
	if not zoom then
		buildZoom()
	end
	stopZoomAnimation()
	for _, child in zoom.stage:GetChildren() do
		if not child:IsA("UICorner") then
			child:Destroy()
		end
	end
	TrailPreview.stage(item, zoom.stage)
	if item.category == "Trails" then
		TrailPreview.build(item, zoom.stage)
	else
		-- required here, not at the top: both preview modules require this one
		local previewModule = if item.category == "Emotes" then script.Parent.EmotePreview else script.Parent.EffectPreview
		zoom.stop = require(previewModule).build(item, zoom.stage, true)
	end
	zoom.rarity.Text = string.upper(item.rarity) .. "  " .. (CATEGORY_NAMES[item.category] or "")
	zoom.rarity.TextColor3 = Cosmetics.RarityColors[item.rarity] or C.Muted
	zoom.name.Text = item.name

	zoom.overlay.Visible = true
	zoom.panel.Visible = true
	zoom.overlay.BackgroundTransparency = 1
	UIKit.tween(zoom.overlay, 0.2, { BackgroundTransparency = 0.4 })
	zoom.fit.Scale = zoom.baseScale * 0.85
	UIKit.tween(zoom.fit, 0.3, { Scale = zoom.baseScale }, Enum.EasingStyle.Back)
end

return TrailPreview
