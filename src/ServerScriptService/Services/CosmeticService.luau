--[[
	CosmeticService
	Applies a player's equipped cosmetics to their character so everyone sees them:
	trail ribbon and title nameplate. Gravity/tag effect choices are exposed as
	player attributes for the client effect code. Never touches movement or collision.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Cosmetics = require(GraviTag.Config.CosmeticDefinitions)

local Progression = require(GraviTag.Config.ProgressionConfig)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RateLimiter = require(script.Parent.RateLimiter)

local fxRemote: RemoteEvent = GraviTag:WaitForChild("Remotes"):WaitForChild("CosmeticFX")
local emoteRemote: RemoteEvent = GraviTag:WaitForChild("Remotes"):WaitForChild("Emote")
local GRAVITY_FX_RANGE = 20 -- a reported shift must be this close to the player

local CosmeticService = {}

local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

local function clearNamed(parent: Instance?, name: string)
	if not parent then
		return
	end
	for _, child in parent:GetChildren() do
		if child.Name == name then
			child:Destroy()
		end
	end
end

-- Lightning: four thin bolts (heights / offsets on the root) over a soft glow.
-- The client (TrailFX) jitters each bolt's attachments every few frames, which
-- is what turns the straight trails into jagged lightning.
local BOLTS = {
	{ x = 0.25, y = 0.45, z = 0.35 },
	{ x = -0.3, y = -0.25, z = 0.4 },
	{ x = 0.1, y = -0.95, z = 0.3 },
	{ x = -0.1, y = 0.1, z = 0.45 },
}
local BOLT_THICKNESS = 0.14

local function newAttachment(root: BasePart, name: string, position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = position
	attachment:SetAttribute("GT_Base", position) -- rest position for the jitter
	attachment.Parent = root
	return attachment
end

local function applyLightning(root: BasePart, item)
	-- soft blue glow behind the bolts
	local glow = Instance.new("Trail")
	glow.Name = "GT_Trail"
	glow.Attachment0 = newAttachment(root, "GT_TrailTop", Vector3.new(0, 0.7, 0.3))
	glow.Attachment1 = newAttachment(root, "GT_TrailBottom", Vector3.new(0, -1.3, 0.3))
	glow.Color = ColorSequence.new(item.color2)
	glow.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	glow.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.3) })
	glow.Lifetime = 0.3
	glow.MinLength = 0.2
	glow.LightEmission = 1
	glow.LightInfluence = 0
	glow.FaceCamera = true
	glow.Parent = root

	for index, bolt in BOLTS do
		local center = Vector3.new(bolt.x, bolt.y, bolt.z)
		local trail = Instance.new("Trail")
		trail.Name = "GT_Trail"
		trail.Attachment0 = newAttachment(root, "GT_TrailBolt", center + Vector3.new(0, BOLT_THICKNESS / 2, 0))
		trail.Attachment1 = newAttachment(root, "GT_TrailBolt", center - Vector3.new(0, BOLT_THICKNESS / 2, 0))
		-- white-hot near the runner, cooling to electric blue
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, item.color),
			ColorSequenceKeypoint.new(0.35, item.color:Lerp(item.color2, 0.5)),
			ColorSequenceKeypoint.new(1, item.color2),
		})
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.6, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.4) })
		trail.Lifetime = 0.3 + index * 0.05
		trail.MinLength = 0.1
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.Brightness = 4
		trail.FaceCamera = true
		CollectionService:AddTag(trail, "GT_LightningBolt")
		trail.Parent = root
	end

	-- little sparks thrown off behind you (TrailFX turns them off while standing still)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "GT_TrailSparks"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(item.color, item.color2)
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.25, 0.5)
	sparks.Rate = 30
	sparks.Speed = NumberRange.new(2, 5)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Drag = 3
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Enabled = false
	CollectionService:AddTag(sparks, "GT_MotionParticles")
	sparks.Parent = root
end

-- Galaxy: a dark "space" band inside a blue-violet nebula glow, two bright strands
-- that weave around each other (TrailFX moves them on a sine wave), and stars.
local GALAXY_SPACE = Color3.fromRGB(14, 10, 50)
local GALAXY_PINK = Color3.fromRGB(255, 120, 235)
local STAR_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local function galaxyTrail(root: BasePart, top: Vector3, bottom: Vector3, props)
	local trail = Instance.new("Trail")
	trail.Name = "GT_Trail"
	trail.Attachment0 = newAttachment(root, "GT_TrailBolt", top)
	trail.Attachment1 = newAttachment(root, "GT_TrailBolt", bottom)
	trail.MinLength = 0.1
	trail.LightInfluence = 0
	trail.FaceCamera = true
	for key, value in props do
		trail[key] = value
	end
	trail.Parent = root
	return trail
end

local function starEmitter(root: BasePart, color: ColorSequence, size: number, rate: number)
	local stars = Instance.new("ParticleEmitter")
	stars.Name = "GT_TrailSparks"
	stars.Texture = STAR_TEXTURE
	stars.Color = color
	-- twinkle: grow in, then shrink away
	stars.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.25, size),
		NumberSequenceKeypoint.new(0.6, size * 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	stars.Lifetime = NumberRange.new(0.8, 1.6)
	stars.Rate = rate
	stars.Speed = NumberRange.new(0.5, 2)
	stars.SpreadAngle = Vector2.new(180, 180)
	stars.Drag = 2
	stars.LightEmission = 1
	stars.LightInfluence = 0
	stars.Brightness = 3
	stars.Enabled = false
	CollectionService:AddTag(stars, "GT_MotionParticles")
	stars.Parent = root
end

local function applyGalaxy(root: BasePart, item)
	-- deep space body: dark, not glowing, so it reads as a window into space
	galaxyTrail(root, Vector3.new(0, 0.5, 0.35), Vector3.new(0, -1.1, 0.35), {
		Color = ColorSequence.new(GALAXY_SPACE, item.color:Lerp(GALAXY_SPACE, 0.6)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = 0.55,
		LightEmission = 0,
	})
	-- nebula glow around it: blue near the runner, violet and pink further back
	galaxyTrail(root, Vector3.new(0, 0.9, 0.3), Vector3.new(0, -1.5, 0.3), {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, item.color),
			ColorSequenceKeypoint.new(0.5, item.color2),
			ColorSequenceKeypoint.new(1, GALAXY_PINK),
		}),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }),
		WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.5) }),
		Lifetime = 0.6,
		LightEmission = 1,
	})
	-- two bright strands, half a wave apart so they cross over each other
	for index, phase in { 0, math.pi } do
		local center = Vector3.new(0, -0.3, 0.4)
		local strand = galaxyTrail(root, center + Vector3.new(0, 0.06, 0), center - Vector3.new(0, 0.06, 0), {
			Color = ColorSequence.new(Color3.fromRGB(220, 235, 255), if index == 1 then item.color else item.color2),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.7, 0.4),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Lifetime = 0.6,
			LightEmission = 1,
			Brightness = 3,
		})
		strand:SetAttribute("GT_WaveAmp", 0.7)
		strand:SetAttribute("GT_WavePhase", phase)
		CollectionService:AddTag(strand, "GT_WaveStrand")
	end
	-- big twinkling stars, plus fine star dust
	starEmitter(root, ColorSequence.new(Color3.new(1, 1, 1), GALAXY_PINK), 1.3, 14)
	starEmitter(root, ColorSequence.new(Color3.fromRGB(170, 200, 255), item.color2), 0.45, 40)
end

-- Black hole: a black orb behind the runner with a glowing rim and a tilted
-- accretion ring, trailing dark smoke, a purple haze and a snaking strand.
local HOLE_PINK = Color3.fromRGB(235, 150, 255)
local HOLE_RING_RADIUS = 1.5
local HOLE_RING_TILT = CFrame.Angles(math.rad(15), 0, math.rad(-20))
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"

-- The ring is two curved Beams: half-ellipses from the left edge to the right
-- edge, one bulging forward and one back. Each beam's curve follows its
-- attachments' X axis, so both attachments point along the ring's tangent.
local function accretionRing(orb: BasePart, radius: number, width: number, color: ColorSequence, transparency: number)
	local tangent = HOLE_RING_TILT:VectorToWorldSpace(Vector3.zAxis)
	local normal = HOLE_RING_TILT:VectorToWorldSpace(Vector3.yAxis)
	local function edge(side: number): Attachment
		local attachment = Instance.new("Attachment")
		attachment.CFrame = CFrame.fromMatrix(HOLE_RING_TILT:VectorToWorldSpace(Vector3.new(side * radius, 0, 0)), tangent, normal)
		attachment.Parent = orb
		return attachment
	end
	local left, right = edge(-1), edge(1)
	local handle = radius * 4 / 3 -- cubic handle length that makes a half-circle
	for _, bulge in { 1, -1 } do
		local beam = Instance.new("Beam")
		beam.Attachment0 = left
		beam.Attachment1 = right
		beam.CurveSize0 = handle * bulge
		beam.CurveSize1 = -handle * bulge
		beam.Segments = 24
		beam.Width0 = width
		beam.Width1 = width
		beam.Color = color
		beam.Transparency = NumberSequence.new(transparency)
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.FaceCamera = true
		beam.Parent = orb
	end
end

local function applyBlackHole(root: BasePart, item)
	local purple = item.color2
	-- dark smoke body
	galaxyTrail(root, Vector3.new(0, 0.8, 0.6), Vector3.new(0, -1.4, 0.6), {
		Color = ColorSequence.new(Color3.new(0, 0, 0), item.color),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.7, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
		WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.35) }),
		Lifetime = 0.7,
		LightEmission = 0,
	})
	-- purple haze around the smoke
	galaxyTrail(root, Vector3.new(0, 1, 0.5), Vector3.new(0, -1.6, 0.5), {
		Color = ColorSequence.new(purple),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) }),
		WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.3) }),
		Lifetime = 0.6,
		LightEmission = 1,
	})
	-- a bright strand snaking through, and a fainter one
	for _, spec in { { amp = 0.55, phase = 0, start = 0 }, { amp = 0.35, phase = 2.2, start = 0.4 } } do
		local center = Vector3.new(0, -0.3, 0.6)
		local strand = galaxyTrail(root, center + Vector3.new(0, 0.06, 0), center - Vector3.new(0, 0.06, 0), {
			Color = ColorSequence.new(HOLE_PINK, purple),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, spec.start),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Lifetime = 0.7,
			LightEmission = 1,
			Brightness = 3,
		})
		strand:SetAttribute("GT_WaveAmp", spec.amp)
		strand:SetAttribute("GT_WavePhase", spec.phase)
		CollectionService:AddTag(strand, "GT_WaveStrand")
	end

	-- the black hole: a black orb floating behind the runner
	local orb = Instance.new("Part")
	orb.Name = "GT_TrailOrb"
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.new(1.7, 1.7, 1.7)
	orb.Color = Color3.new(0, 0, 0)
	orb.Material = Enum.Material.Neon -- black neon is unlit: flat, pitch black, no shine
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.Massless = true
	orb.CastShadow = false
	orb.CFrame = root.CFrame * CFrame.new(0, -0.3, 1.9)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = orb
	weld.Parent = orb
	-- glowing rim around the edge of the event horizon
	local rim = Instance.new("Highlight")
	rim.FillTransparency = 1
	rim.OutlineColor = HOLE_PINK
	rim.OutlineTransparency = 0
	rim.DepthMode = Enum.HighlightDepthMode.Occluded
	rim.Parent = orb
	-- accretion ring: bright inner band plus a soft wider glow
	accretionRing(orb, HOLE_RING_RADIUS, 0.2, ColorSequence.new(Color3.new(1, 0.9, 1), HOLE_PINK), 0)
	accretionRing(orb, HOLE_RING_RADIUS * 1.15, 0.6, ColorSequence.new(purple), 0.45)
	orb.Parent = root

	-- purple glints and wisps of dark smoke drifting off (only while moving)
	starEmitter(root, ColorSequence.new(HOLE_PINK, purple), 0.5, 18)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "GT_TrailSparks"
	smoke.Texture = SMOKE_TEXTURE
	smoke.Color = ColorSequence.new(Color3.new(0, 0, 0), item.color)
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 2.5) })
	smoke.Lifetime = NumberRange.new(0.6, 1)
	smoke.Rate = 20
	smoke.Speed = NumberRange.new(0.3, 1)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.RotSpeed = NumberRange.new(-40, 40)
	smoke.LightEmission = 0
	smoke.LightInfluence = 0
	smoke.Enabled = false
	CollectionService:AddTag(smoke, "GT_MotionParticles")
	smoke.Parent = root
end

-- Twin: two thinner ribbons stacked one above the other, colors swapped.
local function applyTwin(root: BasePart, item)
	for index, band in { { top = 0.7, bottom = 0.15 }, { top = -0.55, bottom = -1.1 } } do
		galaxyTrail(root, Vector3.new(0, band.top, 0.3), Vector3.new(0, band.bottom, 0.3), {
			Color = if index == 1 then ColorSequence.new(item.color, item.color2) else ColorSequence.new(item.color2, item.color),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) }),
			WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.25) }),
			Lifetime = 0.4,
			LightEmission = 0.8,
		})
	end
end

-- Cloud: a soft vapour band that spreads out as it drifts, plus billowing puffs
-- left hanging in the air behind you (only while moving), like a contrail.
local function applyCloud(root: BasePart, item)
	local soft = Color3.new(1, 1, 1):Lerp(item.color2, 0.2)
	galaxyTrail(root, Vector3.new(0, 0.6, 0.35), Vector3.new(0, -1.2, 0.35), {
		Color = ColorSequence.new(item.color, soft),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(0.5, 0.7),
			NumberSequenceKeypoint.new(1, 1),
		}),
		WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.4) }),
		Lifetime = 0.6,
		LightEmission = 0.2,
	})
	local puffs = Instance.new("ParticleEmitter")
	puffs.Name = "GT_TrailSparks"
	puffs.Texture = SMOKE_TEXTURE
	puffs.Color = ColorSequence.new(item.color, soft)
	puffs.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, 0.2),
		NumberSequenceKeypoint.new(0.6, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	puffs.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3.2) })
	puffs.Lifetime = NumberRange.new(0.9, 1.4)
	puffs.Rate = 28
	puffs.Speed = NumberRange.new(0.2, 0.8)
	puffs.SpreadAngle = Vector2.new(180, 180)
	puffs.Drag = 2
	puffs.Rotation = NumberRange.new(0, 360)
	puffs.RotSpeed = NumberRange.new(-30, 30)
	puffs.LightEmission = 0.15
	puffs.LightInfluence = 0.4
	puffs.Enabled = false
	CollectionService:AddTag(puffs, "GT_MotionParticles")
	puffs.Parent = root
end

local function applyTrail(root: BasePart, item)
	clearNamed(root, "GT_TrailOrb")
	clearNamed(root, "GT_Trail")
	clearNamed(root, "GT_TrailTop")
	clearNamed(root, "GT_TrailBottom")
	clearNamed(root, "GT_TrailBolt")
	clearNamed(root, "GT_TrailSparks")
	if not item then
		return
	end
	if item.style == "lightning" then
		applyLightning(root, item)
		return
	elseif item.style == "galaxy" then
		applyGalaxy(root, item)
		return
	elseif item.style == "blackhole" then
		applyBlackHole(root, item)
		return
	elseif item.style == "twin" then
		applyTwin(root, item)
		return
	elseif item.style == "cloud" then
		applyCloud(root, item)
		return
	elseif item.style == "sparkle" then
		-- the plain ribbon below, plus glints shed while moving
		starEmitter(root, ColorSequence.new(item.color, item.color2), 0.4, 22)
	end
	local top = Instance.new("Attachment")
	top.Name = "GT_TrailTop"
	top.Position = Vector3.new(0, 0.6, 0.3)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Name = "GT_TrailBottom"
	bottom.Position = Vector3.new(0, -1.2, 0.3)
	bottom.Parent = root

	local trail = Instance.new("Trail")
	trail.Name = "GT_Trail"
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(item.color, item.color2)
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) })
	trail.Lifetime = 0.35
	trail.MinLength = 0.2
	trail.LightEmission = 0.7
	trail.FaceCamera = true
	if item.style == "snow" then
		-- each client drops snowflakes off this trail while its owner moves (TrailFX)
		CollectionService:AddTag(trail, "GT_SnowTrail")
	end
	trail.Parent = root
end

-- Second nameplate line: "LV 12  SKYWALKER" in the rank's color.
local function setRankLine(label: TextLabel, level: number)
	local rank = Progression.rankFor(level)
	label.Text = ("LV %d  %s"):format(level, string.upper(rank.name))
	label.TextColor3 = rank.color
end

local function applyTitle(player: Player, head: BasePart?, item, isVip: boolean)
	if not head then
		return
	end
	clearNamed(head, "GT_Title")
	if not item then
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "GT_Title"
	billboard.Size = UDim2.fromOffset(220, 44)
	billboard.StudsOffset = Vector3.new(0, 2.7, 0)
	billboard.MaxDistance = 90
	billboard.LightInfluence = 0
	billboard.PlayerToHideFrom = player -- never float in your own first-person view
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 0.6)
	label.BackgroundTransparency = 1
	label.FontFace = BOLD
	label.TextScaled = true
	label.Text = (if isVip then "VIP  " else "") .. string.upper(item.name)
	if isVip then
		label.TextColor3 = Color3.fromRGB(255, 205, 70)
	else
		-- white text tinted by a color -> color2 gradient (one solid color when they match)
		label.TextColor3 = Color3.new(1, 1, 1)
		local gradient = Instance.new("UIGradient")
		if item.animated then
			-- a white shine that TrailFX sweeps across the text
			gradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, item.color),
				ColorSequenceKeypoint.new(0.45, item.color),
				ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(0.55, item.color2),
				ColorSequenceKeypoint.new(1, item.color2),
			})
			CollectionService:AddTag(gradient, "GT_AnimatedTitle")
		else
			gradient.Color = ColorSequence.new(item.color, item.color2)
		end
		gradient.Parent = label
	end
	label.TextStrokeTransparency = 0.4
	label.TextStrokeColor3 = Color3.fromRGB(5, 8, 18)
	label.Parent = billboard

	-- level and rank under the title (kept current in Init when the level changes)
	local rankLine = Instance.new("TextLabel")
	rankLine.Name = "GT_Rank"
	rankLine.Size = UDim2.fromScale(1, 0.38)
	rankLine.Position = UDim2.fromScale(0, 0.62)
	rankLine.BackgroundTransparency = 1
	rankLine.FontFace = BOLD
	rankLine.TextScaled = true
	rankLine.TextStrokeTransparency = 0.4
	rankLine.TextStrokeColor3 = Color3.fromRGB(5, 8, 18)
	setRankLine(rankLine, player:GetAttribute("Level") or 1)
	rankLine.Parent = billboard
	billboard.Parent = head
end

-- Puts a trail item (or nil for none) on a character's root part.
function CosmeticService.ApplyTrail(root: BasePart, item)
	applyTrail(root, item)
end

function CosmeticService.Apply(player: Player)
	local data = PlayerDataService.Get(player)
	local character = player.Character
	if not data or not character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		applyTrail(root, Cosmetics.ById[data.equipped.Trails])
	end
	applyTitle(player, character:FindFirstChild("Head") :: BasePart?, Cosmetics.ById[data.equipped.Titles], data.passes.VIP == true)

	for _, category in Cosmetics.Categories do
		player:SetAttribute("Equipped_" .. category.id, data.equipped[category.id])
	end
end

-- The tagger's equipped Tag Effect plays on the player they just tagged, for everyone listed.
function CosmeticService.PlayTagFX(viewers: { Player }, tagger: Player, position: Vector3)
	local itemId = tagger:GetAttribute("Equipped_TagEffects")
	if not Cosmetics.ById[itemId or ""] then
		return
	end
	for _, viewer in viewers do
		fxRemote:FireClient(viewer, "Tag", itemId, position)
	end
end

function CosmeticService.Init()
	-- Emotes play on the emoting player's client; relay them so everyone sees it.
	-- Only the equipped emote, and never during a live round. `false` means the
	-- player moved and cancelled theirs early; relay that so it stops everywhere.
	emoteRemote.OnServerEvent:Connect(function(player, emoteId)
		if emoteId == false then
			if RateLimiter.allow(player, "emoteStop", 0.2) then
				for _, other in Players:GetPlayers() do
					if other ~= player then
						emoteRemote:FireClient(other, player, false)
					end
				end
			end
			return
		end
		if typeof(emoteId) ~= "string" or emoteId ~= player:GetAttribute("Equipped_Emotes") then
			return
		end
		local liveRound = player:GetAttribute("InMatch") == true
			and player:GetAttribute("MatchMode") ~= "Practice"
			and player:GetAttribute("RoundOver") ~= true
		if liveRound or not RateLimiter.allow(player, "emote", 1) then
			return
		end
		for _, other in Players:GetPlayers() do
			if other ~= player then
				emoteRemote:FireClient(other, player, emoteId)
			end
		end
	end)

	-- Gravity shifts are detected on the shifting player's client (it plays its own
	-- effect); the server relays them so everyone else sees that player's effect.
	fxRemote.OnServerEvent:Connect(function(player, kind, position, normal)
		if kind ~= "Gravity" or typeof(position) ~= "Vector3" or typeof(normal) ~= "Vector3" then
			return
		end
		if not RateLimiter.allow(player, "gravityFX", 0.1) then
			return
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or (root.Position - position).Magnitude > GRAVITY_FX_RANGE or normal.Magnitude < 0.5 then
			return
		end
		local itemId = player:GetAttribute("Equipped_GravityEffects")
		if not Cosmetics.ById[itemId or ""] then
			return
		end
		for _, other in Players:GetPlayers() do
			if other ~= player then
				fxRemote:FireClient(other, "Gravity", itemId, position, normal.Unit)
			end
		end
	end)

	local function hookPlayer(player: Player)
		-- keep the nameplate's level / rank line current
		player:GetAttributeChangedSignal("Level"):Connect(function()
			local head = player.Character and player.Character:FindFirstChild("Head")
			local billboard = head and head:FindFirstChild("GT_Title")
			local rankLine = billboard and billboard:FindFirstChild("GT_Rank")
			if rankLine then
				setRankLine(rankLine, player:GetAttribute("Level") or 1)
			end
		end)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart", 10)
			character:WaitForChild("Head", 10)
			PlayerDataService.WaitFor(player)
			CosmeticService.Apply(player)
		end)
	end
	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end
	PlayerDataService.Loaded:Connect(function(player)
		CosmeticService.Apply(player)
	end)
end

return CosmeticService
