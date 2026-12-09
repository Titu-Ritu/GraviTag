--[[
	CosmeticFX
	Every Gravity Effect and Tag Effect. Each one is built from plain neon parts so
	the same code animates in the world and inside ViewportFrames (the shop and
	inventory art), where particles don't render.

	Effects are parametric: build() returns update(alpha) for alpha 0..1, so a card
	can freeze one frame while the zoom view and the world animate the whole thing.

	An item plays the look named by its `fx` field (or its own id), drawn in the
	item's colors, so cheaper items can reuse a look in new colors.

	  origin  CFrame whose Y axis is the surface normal (gravity effects) or world up
	          (tag effects, centred on the tagged player's body)
]]

local RunService = game:GetService("RunService")

local SurfaceQuery = require(script.Parent.SurfaceQuery)

local CosmeticFX = {}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

-- Helpers ------------------------------------------------------------------------------

local function ease(alpha: number): number
	return 1 - (1 - alpha) ^ 3
end

local function clamp01(alpha: number): number
	return math.clamp(alpha, 0, 1)
end

-- Eases in and out (0..1, clamped).
local function smoothstep(alpha: number): number
	alpha = clamp01(alpha)
	return alpha * alpha * (3 - 2 * alpha)
end

local function neon(parent: Instance, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = Vector3.one * 0.2
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

local function ball(parent: Instance, color: Color3): Part
	return neon(parent, color, Enum.PartType.Ball)
end

-- Thin box from a to b.
local function stretch(part: Part, a: Vector3, b: Vector3, thickness: number, transparency: number)
	local length = (b - a).Magnitude
	part.Size = Vector3.new(thickness, thickness, math.max(length, 0.01) + thickness * 0.3)
	part.CFrame = if length > 1e-3 then CFrame.lookAt((a + b) / 2, b) else CFrame.new(a)
	part.Transparency = transparency
end

local function setBall(part: Part, position: Vector3, diameter: number, transparency: number)
	part.Size = Vector3.one * math.max(diameter, 0.05)
	part.CFrame = CFrame.new(position)
	part.Transparency = transparency
end

local function newParts(parent: Instance, count: number, color: Color3): { Part }
	local parts = {}
	for index = 1, count do
		parts[index] = neon(parent, color)
	end
	return parts
end

-- A ring of short segments; the frame's Y axis is the ring's axis.
local function setRing(ring: { Part }, frame: CFrame, radius: number, thickness: number, transparency: number, color: Color3?)
	local count = #ring
	for index, part in ring do
		local a0 = (index - 1) / count * math.pi * 2
		local a1 = index / count * math.pi * 2
		local p0 = frame:PointToWorldSpace(Vector3.new(math.cos(a0) * radius, 0, math.sin(a0) * radius))
		local p1 = frame:PointToWorldSpace(Vector3.new(math.cos(a1) * radius, 0, math.sin(a1) * radius))
		stretch(part, p0, p1, thickness, transparency)
		if color then
			part.Color = color
		end
	end
end

-- A connected line of segments through `points` (#points = #chain + 1).
local function setChain(chain: { Part }, points: { Vector3 }, thickness: number, transparency: number)
	for index, part in chain do
		stretch(part, points[index], points[index + 1], thickness, transparency)
	end
end

-- Spread-out directions on a sphere, or on the upper half for surface effects.
local function directions(count: number, seed: number, hemisphere: boolean): { Vector3 }
	local rng = Random.new(seed)
	local list = {}
	for index = 1, count do
		local y = if hemisphere then rng:NextNumber(0.15, 0.8) else rng:NextNumber(-0.9, 0.9)
		local angle = index / count * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local flat = math.sqrt(1 - y * y)
		list[index] = Vector3.new(math.cos(angle) * flat, y, math.sin(angle) * flat)
	end
	return list
end

-- Gravity effects (origin on the surface, Y = surface normal) --------------------------

local EFFECTS = {}

-- Standard Shift: a burst ring, a soft flash and shards skipping outward.
EFFECTS.gfx_standard = {
	duration = 0.6,
	snapshot = 0.3,
	build = function(model, o, item)
		local ring = newParts(model, 28, item.color)
		local core = ball(model, item.color2)
		local dirs = directions(12, 1, true)
		local shards = {}
		for index = 1, #dirs do
			shards[index] = neon(model, if index % 2 == 0 then item.color else item.color2)
		end
		return function(a)
			local e = ease(a)
			setRing(ring, o * CFrame.new(0, 0.1, 0), 0.6 + 4 * e, 0.22 * (1 - a) + 0.05, a, item.color:Lerp(item.color2, a))
			setBall(core, o:PointToWorldSpace(Vector3.new(0, 0.2, 0)), 0.6 + 2.2 * e, 0.35 + 0.65 * a)
			for index, shard in shards do
				local dir = dirs[index]
				local flat = Vector3.new(dir.X, 0, dir.Z).Unit
				local offset = flat * (0.4 + 4.5 * e) + Vector3.new(0, dir.Y * 3 * e * (1 - a * 0.6), 0)
				shard.Size = Vector3.one * 0.3 * (1 - a * 0.7)
				shard.CFrame = CFrame.new(o:PointToWorldSpace(offset)) * CFrame.Angles(a * 6 + index, a * 4, 0)
				shard.Transparency = a
			end
		end
	end,
}

-- Electric Shock: crackling bolts radiating across the surface from a white flash.
EFFECTS.gfx_shock = {
	duration = 0.55,
	snapshot = 0.3,
	build = function(model, o, item)
		local BOLTS, SEGMENTS = 7, 6
		local bolts = {}
		for index = 1, BOLTS do
			bolts[index] = { glow = newParts(model, SEGMENTS, item.color), core = newParts(model, SEGMENTS, WHITE) }
		end
		local core = ball(model, WHITE)
		local ring = newParts(model, 24, item.color)
		return function(a)
			local e = ease(a)
			local flicker = math.floor(a * 14) -- bolts re-strike ~14 times over the effect
			local length = 1 + 4.5 * e
			for index, bolt in bolts do
				local rng = Random.new(flicker * 131 + index)
				local angle = index / BOLTS * math.pi * 2 + 0.3
				local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local side = Vector3.new(-dir.Z, 0, dir.X)
				local points = { o:PointToWorldSpace(Vector3.new(0, 0.15, 0)) }
				for step = 1, SEGMENTS do
					local jitter = side * rng:NextNumber(-0.4, 0.4) + Vector3.new(0, 0.15 + rng:NextNumber(0, 0.35), 0)
					points[step + 1] = o:PointToWorldSpace(dir * (length * step / SEGMENTS) + jitter)
				end
				setChain(bolt.glow, points, 0.22, 0.4 + 0.6 * a)
				setChain(bolt.core, points, 0.07, a ^ 1.5)
			end
			setBall(core, o:PointToWorldSpace(Vector3.new(0, 0.3, 0)), 1.4 * (1 - a) + 0.2, a)
			setRing(ring, o * CFrame.new(0, 0.08, 0), 0.5 + 5 * e, 0.1, 0.3 + 0.7 * a)
		end
	end,
}

-- Neon Rings: three rings rippling out one after another, stepping up off the surface.
EFFECTS.gfx_rings = {
	duration = 0.85,
	snapshot = 0.5,
	build = function(model, o, item)
		local rings = {}
		for index = 1, 3 do
			rings[index] = newParts(model, 30, item.color:Lerp(item.color2, (index - 1) / 2))
		end
		return function(a)
			for index, ring in rings do
				local t = clamp01((a - (index - 1) * 0.18) / 0.64)
				local e = ease(t)
				local frame = o * CFrame.new(0, 0.1 + (index - 1) * 0.35 * e, 0)
				setRing(ring, frame, 0.4 + (3.2 + index * 0.6) * e, 0.2 * (1 - t) + 0.06, if t <= 0 then 1 else t)
			end
		end
	end,
}

-- Plasma Burst: a white flash ignites a wobbling plasma ball wrapped in two spinning
-- containment rings; crackling arcs lash out of it, comet-tailed blobs fly off and a
-- shockwave rolls across the surface.
EFFECTS.gfx_plasma = {
	duration = 0.8,
	snapshot = 0.3,
	build = function(model, o, item)
		local halo = ball(model, item.color)
		local outer = ball(model, item.color)
		local inner = ball(model, WHITE:Lerp(item.color2, 0.35))
		local flash = ball(model, WHITE)
		local orbitA = newParts(model, 24, item.color2)
		local orbitB = newParts(model, 24, item.color:Lerp(WHITE, 0.3))
		local shock = newParts(model, 30, item.color:Lerp(item.color2, 0.5))
		local ARCS, SEGMENTS = 6, 5
		local arcDirs = directions(ARCS, 11, false)
		local arcs = {}
		for index = 1, ARCS do
			arcs[index] = { glow = newParts(model, SEGMENTS, item.color2), core = newParts(model, SEGMENTS, WHITE) }
		end
		local dirs = directions(14, 7, true)
		local blobs, tails = {}, {}
		for index = 1, #dirs do
			local color = if index % 2 == 0 then item.color else item.color2
			blobs[index] = ball(model, color)
			tails[index] = neon(model, color)
		end
		local center = o:PointToWorldSpace(Vector3.new(0, 0.6, 0))
		local function blobAt(index: number, t: number): Vector3
			return center + o:VectorToWorldSpace(dirs[index]) * (0.6 + 5 * ease(clamp01(t)))
		end
		return function(a)
			local e = ease(a)
			local wobble = 1 + math.sin(a * 40) * 0.07 * (1 - a)
			local size = (0.6 + 3 * e) * wobble
			setBall(halo, center, size * 1.45, 0.75 + 0.25 * a)
			setBall(outer, center, size, 0.3 + 0.7 * a)
			setBall(inner, center, (0.5 + 1.6 * e) * wobble, 0.1 + 0.9 * a ^ 0.8)
			local ignite = clamp01(a / 0.22)
			setBall(flash, center, 0.8 + 2.8 * ease(ignite), 0.15 + 0.85 * ignite)

			-- two tilted rings precessing around the ball in opposite directions
			local spin = a * 9
			local base = CFrame.new(center) * o.Rotation
			setRing(orbitA, base * CFrame.Angles(0, spin, 0) * CFrame.Angles(1.1, 0, 0), size * 0.72, 0.1, 0.15 + 0.85 * a)
			setRing(orbitB, base * CFrame.Angles(0, -spin + 1.6, 0) * CFrame.Angles(-1.1, 0, 0), size * 0.8, 0.08, 0.25 + 0.75 * a)
			setRing(shock, o * CFrame.new(0, 0.08, 0), 0.5 + 5.5 * e, 0.25 * (1 - a) + 0.05, a)

			-- crackling arcs that re-strike ~16 times, fading out before the end
			local flicker = math.floor(a * 16)
			local arcFade = clamp01(a / 0.8)
			for index, arc in arcs do
				local rng = Random.new(flicker * 97 + index)
				local dir = o:VectorToWorldSpace(arcDirs[index])
				local length = size * 0.5 + 1.4 * e
				local points = { center }
				for step = 1, SEGMENTS do
					local jitter = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * 0.3
					points[step + 1] = center + dir * (length * step / SEGMENTS) + jitter
				end
				setChain(arc.glow, points, 0.16, 0.35 + 0.65 * arcFade)
				setChain(arc.core, points, 0.05, arcFade ^ 1.3)
			end

			-- blobs streak outward with glowing comet tails
			for index, blob in blobs do
				local head = blobAt(index, a)
				setBall(blob, head, 0.6 * (1 - a) + 0.1, a ^ 1.3)
				stretch(tails[index], blobAt(index, a - 0.12), head, 0.25 * (1 - a) + 0.04, 0.3 + 0.7 * a)
			end
		end
	end,
}

-- Pop: a simple swelling ball that throws glowing blobs outward (the plain cousin of
-- Plasma Burst, for cheaper items).
EFFECTS.pop = {
	duration = 0.6,
	snapshot = 0.28,
	build = function(model, o, item)
		local outer = ball(model, item.color)
		local inner = ball(model, WHITE:Lerp(item.color2, 0.4))
		local dirs = directions(10, 7, true)
		local blobs = {}
		for index = 1, #dirs do
			blobs[index] = ball(model, if index % 2 == 0 then item.color else item.color2)
		end
		return function(a)
			local e = ease(a)
			local center = o:PointToWorldSpace(Vector3.new(0, 0.4, 0))
			setBall(outer, center, 0.6 + 3 * e, 0.25 + 0.75 * a)
			setBall(inner, center, 0.4 + 1.3 * e, 0.15 + 0.85 * a)
			for index, blob in blobs do
				setBall(blob, center + o:VectorToWorldSpace(dirs[index]) * (0.6 + 4 * e), 0.5 * (1 - a) + 0.1, a ^ 1.3)
			end
		end
	end,
}

-- Space Distortion: space warps inward - a shimmering sphere, ring and streaks collapse to a point.
EFFECTS.gfx_distortion = {
	duration = 0.7,
	snapshot = 0.35,
	build = function(model, o, item)
		local warp = ball(model, item.color)
		warp.Material = Enum.Material.ForceField
		local core = ball(model, item.color2)
		local ring = newParts(model, 28, item.color)
		local streaks = newParts(model, 10, item.color:Lerp(WHITE, 0.3))
		return function(a)
			local e = ease(a)
			local center = o:PointToWorldSpace(Vector3.new(0, 0.6, 0))
			setBall(warp, center, 6 * (1 - e) + 0.4, a ^ 2)
			setBall(core, center, 1.6 * math.sin(math.pi * a) + 0.05, 0.1 + 0.4 * a)
			setRing(ring, o * CFrame.new(0, 0.1, 0), 5 * (1 - e) + 0.3, 0.15, 0.2 + 0.8 * a)
			for index, streak in streaks do
				local angle = index / #streaks * math.pi * 2
				local dir = o:VectorToWorldSpace(Vector3.new(math.cos(angle), 0.35, math.sin(angle)).Unit)
				local outer = 5.5 * (1 - e) + 0.6
				stretch(streak, center + dir * outer, center + dir * math.max(outer - 1.4, 0.3), 0.08, 0.2 + 0.8 * a)
			end
		end
	end,
}

-- Dark Matter: a black orb swells while dark tendrils writhe out from it.
EFFECTS.gfx_darkmatter = {
	duration = 0.8,
	snapshot = 0.4,
	build = function(model, o, item)
		local orb = ball(model, BLACK)
		local halo = ball(model, item.color2)
		local ring = newParts(model, 28, item.color2)
		local TENDRILS, SEGMENTS = 8, 6
		local tendrils = {}
		for index = 1, TENDRILS do
			tendrils[index] = newParts(model, SEGMENTS, item.color2:Lerp(item.color, 0.4))
		end
		return function(a)
			local e = ease(a)
			local swell = math.sin(math.pi * a)
			local center = o:PointToWorldSpace(Vector3.new(0, 0.9, 0))
			setBall(orb, center, 1.9 * swell + 0.05, 0)
			setBall(halo, center, 2.5 * swell + 0.05, 0.75 + 0.25 * a)
			setRing(ring, o * CFrame.new(0, 0.1, 0), 0.6 + 3.5 * e, 0.12, 0.2 + 0.8 * a)
			for index, chain in tendrils do
				local base = index / TENDRILS * math.pi * 2
				local points = { center }
				for step = 1, SEGMENTS do
					local f = step / SEGMENTS
					local angle = base + math.sin(a * 5 + index) * 0.7 * f
					local radius = 4 * e * f
					local offset = Vector3.new(math.cos(angle) * radius, math.sin(f * 3 + index) * 0.4 * f - 0.5 * f, math.sin(angle) * radius)
					points[step + 1] = center + o:VectorToWorldSpace(offset)
				end
				setChain(chain, points, 0.16 * (1 - a * 0.5), 0.15 + 0.85 * a)
			end
		end
	end,
}

-- Tag effects (origin at the tagged player's body, Y = up) -----------------------------

-- Standard Tag: a pillar of light, a shockwave ring and shards bursting out.
EFFECTS.tag_standard = {
	duration = 0.8,
	snapshot = 0.3,
	build = function(model, o, item)
		local pillar = neon(model, item.color2, Enum.PartType.Cylinder)
		local ring = newParts(model, 30, item.color)
		local dirs = directions(14, 3, false)
		local shards = {}
		for index = 1, #dirs do
			shards[index] = neon(model, if index % 2 == 0 then item.color else item.color2)
		end
		return function(a)
			local e = ease(a)
			local width = 0.6 + 2.2 * e
			pillar.Size = Vector3.new(9, width, width)
			pillar.CFrame = o * CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.pi / 2) -- a cylinder's axis is X; stand it up
			pillar.Transparency = 0.35 + 0.65 * a
			setRing(ring, o * CFrame.new(0, -0.3, 0), 0.8 + 4.5 * e, 0.25 * (1 - a) + 0.06, a)
			for index, shard in shards do
				shard.Size = Vector3.one * 0.35 * (1 - a * 0.6)
				shard.CFrame = CFrame.new(o:PointToWorldSpace(dirs[index] * (0.6 + 5 * e))) * CFrame.Angles(a * 5, index, a * 3)
				shard.Transparency = a
			end
		end
	end,
}

-- Lightning Strike: a flickering bolt from the sky onto the target, with a fork and ground ring.
EFFECTS.tag_lightning = {
	duration = 0.75,
	snapshot = 0.15,
	build = function(model, o, item)
		local SEGMENTS = 10
		local glow = newParts(model, SEGMENTS, item.color2)
		local core = newParts(model, SEGMENTS, WHITE:Lerp(item.color, 0.3))
		local fork = newParts(model, 4, item.color)
		local flash = ball(model, WHITE:Lerp(item.color, 0.4))
		local ring = newParts(model, 28, item.color2)
		return function(a)
			local flicker = math.floor(a * 12)
			local rng = Random.new(flicker * 71 + 5)
			local top = Vector3.new(rng:NextNumber(-1, 1), 18, rng:NextNumber(-1, 1))
			local points = {}
			for step = 0, SEGMENTS do
				local p = top:Lerp(Vector3.zero, step / SEGMENTS)
				if step > 0 and step < SEGMENTS then
					p += Vector3.new(rng:NextNumber(-0.9, 0.9), 0, rng:NextNumber(-0.9, 0.9))
				end
				points[step + 1] = o:PointToWorldSpace(p)
			end
			-- strobes for the first half, then fades
			local fade = if a < 0.45 then (if flicker % 2 == 0 then 0 else 0.3) else (a - 0.45) / 0.55
			setChain(glow, points, 0.6, clamp01(0.35 + fade * 0.65))
			setChain(core, points, 0.2, clamp01(fade))
			local forkPoints = { points[5] }
			for step = 1, 4 do
				forkPoints[step + 1] = forkPoints[step] + o:VectorToWorldSpace(Vector3.new(rng:NextNumber(0.4, 1), -1.2, rng:NextNumber(-0.6, 0.6)))
			end
			setChain(fork, forkPoints, 0.12, clamp01(0.2 + fade))
			setBall(flash, o.Position, 3.5 * (1 - ease(a)) + 0.3, 0.3 + 0.7 * a)
			setRing(ring, o * CFrame.new(0, -2.9, 0), 0.6 + 4.5 * ease(a), 0.18, a)
		end
	end,
}

-- Digital Glitch: flickering pixel cubes and horizontal glitch bars scattering off the body.
EFFECTS.tag_glitch = {
	duration = 0.85,
	snapshot = 0.3,
	build = function(model, o, item)
		local cubes, bars = {}, {}
		for index = 1, 26 do
			cubes[index] = neon(model, if index % 2 == 0 then item.color else item.color2)
		end
		for index = 1, 6 do
			bars[index] = neon(model, if index % 2 == 0 then item.color2 else item.color)
		end
		return function(a)
			local tick = math.floor(a * 16)
			local fade = a ^ 1.5
			local spread = 1 + 2.5 * ease(a)
			local function snap(value: number): number
				return math.round(value * 3) / 3 -- pixel grid
			end
			for index, cube in cubes do
				local rng = Random.new(tick * 37 + index)
				local visible = rng:NextNumber() > 0.3
				cube.Size = Vector3.one * rng:NextNumber(0.25, 0.6) * (1 - a * 0.5)
				cube.CFrame = o * CFrame.new(snap(rng:NextNumber(-1, 1) * spread), snap(rng:NextNumber(-3, 2.2)), snap(rng:NextNumber(-1, 1) * spread))
				cube.Transparency = if visible then fade else 1
			end
			for index, bar in bars do
				local rng = Random.new(tick * 53 + index * 7)
				bar.Size = Vector3.new(rng:NextNumber(1.5, 3.5), 0.14, 0.14)
				bar.CFrame = o * CFrame.new(rng:NextNumber(-1, 1), -2.8 + index * 0.85 + rng:NextNumber(-0.2, 0.2), rng:NextNumber(-0.6, 0.6))
				bar.Transparency = if rng:NextNumber() > 0.4 then fade else 1
			end
		end
	end,
}

-- Energy Explosion: a fireball with a white-hot core, a ground shockwave and falling debris.
EFFECTS.tag_explosion = {
	duration = 0.9,
	snapshot = 0.25,
	build = function(model, o, item)
		local fire = ball(model, item.color)
		local core = ball(model, item.color2)
		local ring = newParts(model, 32, item.color:Lerp(item.color2, 0.4))
		local dirs = directions(12, 11, false)
		local debris = {}
		for index = 1, #dirs do
			debris[index] = ball(model, if index % 2 == 0 then item.color else item.color2)
		end
		return function(a)
			local e = ease(a)
			setBall(fire, o.Position, 1 + 6.5 * e, 0.15 + 0.85 * a ^ 0.8)
			setBall(core, o.Position, 0.8 + 2.8 * e, 0.05 + 0.95 * a)
			setRing(ring, o * CFrame.new(0, -1.2, 0), 1 + 7 * e, 0.35 * (1 - a) + 0.08, a)
			for index, chunk in debris do
				local offset = dirs[index] * (1 + 6 * e) + Vector3.new(0, -4 * a * a, 0)
				setBall(chunk, o:PointToWorldSpace(offset), 0.45 * (1 - a) + 0.1, a ^ 1.5)
			end
		end
	end,
}

-- Shadow Burst: black spikes erupt from a dark core inside a purple ring.
EFFECTS.tag_shadow = {
	duration = 0.85,
	snapshot = 0.35,
	build = function(model, o, item)
		local orb = ball(model, BLACK)
		local ring = newParts(model, 28, item.color2)
		local dirs = directions(12, 23, false)
		local spikes = {}
		for index = 1, #dirs do
			spikes[index] = neon(model, item.color:Lerp(item.color2, (index % 3) / 3))
		end
		return function(a)
			local e = ease(a)
			local burst = math.sin(math.pi * clamp01(a * 1.3))
			setBall(orb, o.Position, 2.6 * burst + 0.05, 0.1 + 0.9 * a ^ 2)
			setRing(ring, o * CFrame.new(0, -0.5, 0), 1 + 4.5 * e, 0.2, a)
			for index, spike in spikes do
				local dir = o:VectorToWorldSpace(dirs[index])
				stretch(spike, o.Position + dir * 0.5, o.Position + dir * (0.5 + 4.5 * burst), 0.18 * (1 - a) + 0.05, 0.05 + 0.95 * a ^ 2)
			end
		end
	end,
}

-- More gravity looks ----------------------------------------------------------------------

-- Petals: soft petals spiralling up and out, tumbling as they go.
EFFECTS.petals = {
	duration = 0.8,
	snapshot = 0.35,
	build = function(model, o, item)
		local ring = newParts(model, 24, item.color2)
		local petals = {}
		for index = 1, 10 do
			petals[index] = neon(model, if index % 2 == 0 then item.color else item.color2)
		end
		return function(a)
			local e = ease(a)
			setRing(ring, o * CFrame.new(0, 0.08, 0), 0.5 + 2.5 * e, 0.1, 0.4 + 0.6 * a)
			for index, petal in petals do
				local angle = index / #petals * math.pi * 2 + e * 1.4
				local radius = 0.4 + 3.5 * e
				local offset = Vector3.new(math.cos(angle) * radius, 0.2 + 1.4 * math.sin(math.pi * a), math.sin(angle) * radius)
				petal.Size = Vector3.new(0.5, 0.06, 0.28) * (1 - a * 0.4)
				petal.CFrame = o * CFrame.new(offset) * CFrame.Angles(a * 4 + index, angle, a * 3)
				petal.Transparency = a ^ 1.4
			end
		end
	end,
}

-- Hex: two hexagon outlines expanding, the second turned and a beat behind, with corner nodes.
EFFECTS.hex = {
	duration = 0.65,
	snapshot = 0.4,
	build = function(model, o, item)
		local outer = newParts(model, 6, item.color)
		local inner = newParts(model, 6, item.color2)
		local nodes = {}
		for index = 1, 6 do
			nodes[index] = ball(model, item.color2)
		end
		return function(a)
			local e = ease(a)
			local radius = 0.5 + 4 * e
			setRing(outer, o * CFrame.new(0, 0.08, 0), radius, 0.16, a)
			local late = ease(clamp01((a - 0.15) / 0.85))
			setRing(inner, o * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, math.pi / 6, 0), 0.3 + 2.6 * late, 0.1, if late <= 0 then 1 else a)
			for index, node in nodes do
				local angle = (index - 1) / 6 * math.pi * 2
				local corner = Vector3.new(math.cos(angle) * radius, 0.1, math.sin(angle) * radius)
				setBall(node, o:PointToWorldSpace(corner), 0.35 * (1 - a) + 0.05, a)
			end
		end
	end,
}

-- Prism: a spinning crystal rises from a turning hexagon and splits its light into
-- shimmering shards that fan outward.
EFFECTS.prismshift = {
	duration = 0.7,
	snapshot = 0.4,
	build = function(model, o, item)
		local outer = newParts(model, 6, item.color)
		local inner = newParts(model, 6, item.color2)
		local crystal = neon(model, WHITE:Lerp(item.color, 0.3))
		local SHARDS = 6
		local shards, rays = {}, {}
		for index = 1, SHARDS do
			shards[index] = neon(model, item.color)
			rays[index] = neon(model, WHITE:Lerp(item.color2, 0.4))
		end
		return function(a)
			local e = ease(a)
			setRing(outer, o * CFrame.new(0, 0.08, 0) * CFrame.Angles(0, a * 1.2, 0), 0.5 + 4 * e, 0.16, a)
			local late = ease(clamp01((a - 0.15) / 0.85))
			setRing(inner, o * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, math.pi / 6 - a * 1.2, 0), 0.3 + 2.6 * late, 0.1, if late <= 0 then 1 else a)

			-- the crystal: an upright diamond spinning as it rises
			local crystalPos = o:PointToWorldSpace(Vector3.new(0, 0.8 + 0.7 * e, 0))
			crystal.Size = Vector3.new(0.55, 0.55, 0.55) * (1 - a * 0.4)
			crystal.CFrame = CFrame.new(crystalPos) * o.Rotation * CFrame.Angles(0, a * 8, 0) * CFrame.Angles(math.pi / 4, 0, math.pi / 4)
			crystal.Transparency = 0.1 + 0.9 * a ^ 1.5

			for index, shard in shards do
				local angle = index / SHARDS * math.pi * 2 + a * 1.2
				local radius = 0.4 + 3.6 * e
				local height = 0.3 + 1.4 * math.sin(math.pi * a)
				local position = o:PointToWorldSpace(Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius))
				shard.Size = Vector3.new(0.16, 0.7, 0.16) * (1 - a * 0.5)
				shard.CFrame = CFrame.new(position) * o.Rotation * CFrame.Angles(0, -angle, 0) * CFrame.Angles(0, 0, -0.6 + a * 4)
				shard.Color = item.color:Lerp(item.color2, (math.sin(a * 8 + index) + 1) / 2) -- shimmering colour shift
				shard.Transparency = a ^ 1.2
				-- a thin beam of light refracted from the crystal into each shard
				stretch(rays[index], crystalPos, position, 0.05, 0.4 + 0.6 * a)
			end
		end
	end,
}

-- Frost Nova: the floor freezes outward - a sheet of ice spreads under a glowing frost
-- front, cracked with branching frost veins, and ice spikes burst up as it passes.
EFFECTS.frostnova = {
	duration = 0.95,
	snapshot = 0.6,
	build = function(model, o, item)
		local MAX_RADIUS = 4.5
		local pale = item.color:Lerp(WHITE, 0.4)
		local sheet = neon(model, item.color, Enum.PartType.Cylinder)
		sheet.Material = Enum.Material.Ice
		local glaze = neon(model, pale, Enum.PartType.Cylinder) -- faint glow over the ice
		local front = newParts(model, 32, WHITE)
		local blast = newParts(model, 28, pale)
		local flash = ball(model, WHITE)

		-- jagged frost veins, each with one side branch
		local rng = Random.new(31)
		local VEINS, SEGMENTS = 8, 6
		local veins = {}
		for index = 1, VEINS do
			local jitter = {}
			for step = 1, SEGMENTS do
				jitter[step] = rng:NextNumber(-0.18, 0.18)
			end
			veins[index] = {
				angle = index / VEINS * math.pi * 2 + rng:NextNumber(-0.2, 0.2),
				jitter = jitter,
				branchStep = rng:NextInteger(2, 4),
				branchTurn = if rng:NextNumber() < 0.5 then -0.6 else 0.6,
				main = newParts(model, SEGMENTS, pale),
				branch = newParts(model, 2, pale),
			}
		end

		-- ice spikes waiting for the frost front to reach them
		local SPIKES = 11
		local spikes = {}
		for index = 1, SPIKES do
			local part = neon(model, if index % 3 == 0 then pale else item.color)
			part.Material = Enum.Material.Ice
			spikes[index] = {
				part = part,
				angle = index / SPIKES * math.pi * 2 + rng:NextNumber(-0.25, 0.25),
				distance = MAX_RADIUS * rng:NextNumber(0.35, 0.95),
				height = rng:NextNumber(0.6, 1.3),
				tilt = rng:NextNumber(0.2, 0.5),
			}
		end

		local function floorPoint(angle: number, radius: number, lift: number): Vector3
			return o:PointToWorldSpace(Vector3.new(math.cos(angle) * radius, lift, math.sin(angle) * radius))
		end

		return function(a)
			local radius = 0.3 + (MAX_RADIUS - 0.3) * ease(clamp01(a / 0.6))
			local fade = clamp01((a - 0.72) / 0.28) -- everything melts away at the end
			local disc = o * CFrame.new(0, 0.04, 0) * CFrame.Angles(0, 0, math.pi / 2) -- a cylinder's axis is X
			sheet.Size = Vector3.new(0.08, radius * 2, radius * 2)
			sheet.CFrame = disc
			sheet.Transparency = 0.25 + 0.75 * fade
			glaze.Size = Vector3.new(0.1, radius * 2.04, radius * 2.04)
			glaze.CFrame = disc
			glaze.Transparency = 0.8 + 0.2 * fade

			setRing(front, o * CFrame.new(0, 0.1, 0), radius, 0.14, 0.1 + 0.9 * clamp01((a - 0.45) / 0.35))
			setRing(blast, o * CFrame.new(0, 0.35, 0), 0.5 + 6 * ease(a), 0.18 * (1 - a) + 0.04, a)
			local ignite = clamp01(a / 0.2)
			setBall(flash, o:PointToWorldSpace(Vector3.new(0, 0.3, 0)), 0.6 + 2 * ease(ignite), 0.2 + 0.8 * ignite)

			local veinTransparency = 0.15 + 0.85 * fade
			for _, vein in veins do
				local points = {}
				for step = 0, SEGMENTS do
					local wiggle = if step == 0 then 0 else vein.jitter[step]
					points[step + 1] = floorPoint(vein.angle + wiggle, radius * 0.95 * step / SEGMENTS, 0.11)
				end
				setChain(vein.main, points, 0.07, veinTransparency)
				local startRadius = radius * 0.95 * vein.branchStep / SEGMENTS
				local branchAngle = vein.angle + vein.jitter[vein.branchStep]
				local branchPoints = { points[vein.branchStep + 1] }
				for step = 1, 2 do
					local reach = startRadius + radius * 0.15 * step
					branchPoints[step + 1] = floorPoint(branchAngle + vein.branchTurn * step / reach, reach, 0.11)
				end
				setChain(vein.branch, branchPoints, 0.05, veinTransparency)
			end

			for _, spike in spikes do
				local grow = ease(clamp01((radius - spike.distance) / 0.8))
				local height = math.max(spike.height * grow, 0.05)
				spike.part.Size = Vector3.new(0.24, height, 0.24)
				spike.part.CFrame = o
					* CFrame.new(math.cos(spike.angle) * spike.distance, 0, math.sin(spike.angle) * spike.distance)
					* CFrame.Angles(0, -spike.angle, 0)
					* CFrame.Angles(0, 0, -spike.tilt) -- lean outward
					* CFrame.new(0, height / 2, 0)
					* CFrame.Angles(0, math.pi / 4, 0)
				spike.part.Transparency = if grow <= 0 then 1 else 0.1 + 0.9 * fade
			end
		end
	end,
}

-- Spiral: two glowing arms curling outward like a galaxy.
EFFECTS.spiral = {
	duration = 0.7,
	snapshot = 0.45,
	build = function(model, o, item)
		local SEGMENTS = 12
		local arms = { newParts(model, SEGMENTS, item.color), newParts(model, SEGMENTS, item.color2) }
		local core = ball(model, item.color2:Lerp(WHITE, 0.4))
		return function(a)
			local e = ease(a)
			for armIndex, arm in arms do
				local points = {}
				for step = 0, SEGMENTS do
					local f = step / SEGMENTS
					local angle = armIndex * math.pi + f * 4.5 + a * 3
					local radius = f * (0.5 + 4.5 * e)
					points[step + 1] = o:PointToWorldSpace(Vector3.new(math.cos(angle) * radius, 0.15, math.sin(angle) * radius))
				end
				setChain(arm, points, 0.16 * (1 - a * 0.5), 0.1 + 0.9 * a)
			end
			setBall(core, o:PointToWorldSpace(Vector3.new(0, 0.3, 0)), 1.2 * (1 - a) + 0.1, 0.2 + 0.8 * a)
		end
	end,
}

-- Pillar: a column of light shoots up off the surface with motes rising inside it.
EFFECTS.pillar = {
	duration = 0.75,
	snapshot = 0.3,
	build = function(model, o, item)
		local column = neon(model, item.color, Enum.PartType.Cylinder)
		local ring = newParts(model, 24, item.color2)
		local motes = newParts(model, 8, item.color2)
		return function(a)
			local e = ease(a)
			local height = 7 * e
			local width = 1.4 * (1 - a) + 0.2
			column.Size = Vector3.new(math.max(height, 0.05), width, width)
			column.CFrame = o * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2) -- a cylinder's axis is X; stand it up
			column.Transparency = 0.3 + 0.7 * a
			setRing(ring, o * CFrame.new(0, 0.08, 0), 0.6 + 2.2 * e, 0.14, a)
			for index, mote in motes do
				local angle = index / #motes * math.pi * 2 + a * 4
				local rise = clamp01(a * 1.3 - index * 0.03) * 6
				mote.Size = Vector3.one * 0.22
				mote.CFrame = o * CFrame.new(math.cos(angle) * 0.5, rise, math.sin(angle) * 0.5) * CFrame.Angles(a * 6, a * 5, 0)
				mote.Transparency = a
			end
		end
	end,
}

-- Supernova: a blinding core with long star rays shooting out, then two shockwaves.
EFFECTS.supernova = {
	duration = 0.85,
	snapshot = 0.3,
	build = function(model, o, item)
		local core = ball(model, WHITE)
		local glow = ball(model, item.color)
		local rays = newParts(model, 12, item.color:Lerp(WHITE, 0.3))
		local ring1 = newParts(model, 30, item.color2)
		local ring2 = newParts(model, 30, item.color)
		local dirs = directions(12, 31, true)
		return function(a)
			local e = ease(a)
			local center = o:PointToWorldSpace(Vector3.new(0, 0.8, 0))
			setBall(core, center, 1.8 * (1 - a) + 0.2, a)
			setBall(glow, center, 1 + 3.5 * e, 0.4 + 0.6 * a)
			for index, ray in rays do
				local dir = o:VectorToWorldSpace(dirs[index])
				stretch(ray, center + dir * 0.6, center + dir * (0.6 + 6 * e), 0.14 * (1 - a) + 0.03, a ^ 1.2)
			end
			setRing(ring1, o * CFrame.new(0, 0.1, 0), 0.8 + 5.5 * e, 0.2 * (1 - a) + 0.05, a)
			local late = ease(clamp01((a - 0.2) / 0.8))
			setRing(ring2, o * CFrame.new(0, 0.15, 0), 0.5 + 3.5 * late, 0.12, if late <= 0 then 1 else a)
		end
	end,
}

-- Phoenix Rise: a ring of fire ignites on the surface with flames licking upward, a
-- phoenix rises out of it - ember body, head and beak, layered wings beating three times,
-- long tail feathers rippling below - and bursts into a flash at the top, with embers
-- spiralling up the whole time.
EFFECTS.phoenix = {
	duration = 1.4,
	snapshot = 0.45,
	build = function(model, o, item)
		local DEEP = Color3.fromRGB(200, 30, 10)
		local FIRE, GOLD = item.color, item.color2
		local rng = Random.new(1717)

		-- ground fire
		local fireRing = newParts(model, 30, FIRE)
		local flames = {}
		for index = 1, 14 do
			flames[index] = {
				part = neon(model, FIRE:Lerp(GOLD, rng:NextNumber())),
				angle = index / 14 * math.pi * 2 + rng:NextNumber(-0.15, 0.15),
				height = rng:NextNumber(1, 2.2),
				phase = rng:NextNumber(0, math.pi * 2),
			}
		end

		-- the bird
		local glow = ball(model, FIRE)
		local body = ball(model, GOLD)
		local head = ball(model, GOLD:Lerp(WHITE, 0.4))
		local beak = neon(model, GOLD)
		local FEATHERS, SEGMENTS = 6, 4
		local wings = {}
		for _, side in { 1, -1 } do
			for feather = 1, FEATHERS do
				table.insert(wings, {
					side = side,
					feather = feather,
					parts = newParts(model, SEGMENTS, DEEP:Lerp(GOLD, feather / FEATHERS)), -- deep red at the root, gold at the tips
				})
			end
		end
		local tails = {}
		for index = 1, 3 do
			tails[index] = newParts(model, 6, FIRE:Lerp(DEEP, 0.3 * (index - 1)))
		end

		local burst = ball(model, WHITE:Lerp(GOLD, 0.3))
		local embers = {}
		for index = 1, 26 do
			embers[index] = {
				part = neon(model, FIRE:Lerp(GOLD, rng:NextNumber())),
				angle = rng:NextNumber(0, math.pi * 2),
				radius = rng:NextNumber(0.4, 2),
				phase = rng:NextNumber(),
			}
		end

		return function(a)
			-- ground fire: the ring flares out, flame tongues lick up, then it all dies down
			local ignite = ease(clamp01(a / 0.2))
			local dieDown = clamp01((a - 0.55) / 0.45)
			local ringRadius = 0.6 + 2.8 * ignite
			setRing(fireRing, o * CFrame.new(0, 0.08, 0), ringRadius, 0.25 * (1 - dieDown) + 0.05, 0.1 + 0.9 * dieDown)
			for _, flame in flames do
				local lick = (0.6 + 0.4 * math.sin(a * 30 + flame.phase)) * flame.height * ignite * (1 - dieDown)
				local base = Vector3.new(math.cos(flame.angle) * ringRadius, 0.05, math.sin(flame.angle) * ringRadius)
				local tip = base + Vector3.new(0, lick, 0) + base.Unit * 0.1 * lick
				stretch(flame.part, o:PointToWorldSpace(base), o:PointToWorldSpace(tip), 0.24 * (1 - dieDown) + 0.04, if lick > 0.05 then 0.15 + 0.6 * dieDown else 1)
			end

			-- the phoenix rises, beats its wings three times and bursts at the top
			local rise = ease(clamp01((a - 0.08) / 0.75))
			local burstT = clamp01((a - 0.8) / 0.2)
			local alive = a >= 0.08 and burstT < 1
			local birdFade = if alive then burstT else 1
			local center = o:PointToWorldSpace(Vector3.new(0, 0.8 + 6.5 * rise, 0))
			setBall(glow, center, 2.4 + 0.3 * math.sin(a * 20), 0.55 + 0.45 * birdFade)
			setBall(body, center, 0.9, 0.05 + 0.95 * birdFade)
			local headPos = center + o:VectorToWorldSpace(Vector3.new(0, 0.75, -0.25))
			setBall(head, headPos, 0.5, 0.05 + 0.95 * birdFade)
			stretch(beak, headPos, headPos + o:VectorToWorldSpace(Vector3.new(0, 0.12, -0.45)), 0.12, 0.05 + 0.95 * birdFade)

			local flap = math.sin(a * math.pi * 6) -- three beats over the effect
			local open = ease(clamp01((a - 0.08) / 0.15))
			for _, wing in wings do
				-- a real wing shape: the leading feathers angle up, the trailing ones down, and
				-- the whole wing beats up and down around that
				local spread = 0.5 - wing.feather * 0.14 + flap * 0.5
				local reach = (2.2 + wing.feather * 0.5) * open
				local points = { center }
				for step = 1, SEGMENTS do
					local f = step / SEGMENTS
					-- each feather sweeps out and up, its tip curling down
					local offset = Vector3.new(wing.side * math.cos(spread) * reach * f, math.sin(spread) * reach * f - 0.5 * f * f, 0.15 * f)
					points[step + 1] = center + o:VectorToWorldSpace(offset)
				end
				setChain(wing.parts, points, 0.2, 0.1 + 0.9 * birdFade)
			end
			for index, tail in tails do
				local points = { center }
				for step = 1, 6 do
					local f = step / 6
					local sway = math.sin(a * 12 + step * 0.8 + index) * 0.35 * f
					local offset = Vector3.new((index - 2) * 0.5 * f + sway, -2.6 * f * (0.6 + 0.4 * rise), 0.3 * f)
					points[step + 1] = center + o:VectorToWorldSpace(offset)
				end
				setChain(tail, points, 0.18 * (1 - 0.5 * a), 0.1 + 0.9 * birdFade)
			end

			setBall(burst, center, if burstT > 0 then 1 + 3.5 * ease(burstT) else 0.05, if burstT > 0 then 0.35 + 0.65 * burstT else 1)

			-- embers spiral up through everything
			for _, ember in embers do
				local life = (a * 1.5 + ember.phase) % 1
				local angle = ember.angle + a * 5
				local radius = ember.radius * (1 + life)
				ember.part.Size = Vector3.one * (0.18 * (1 - life) + 0.05)
				ember.part.CFrame = o * CFrame.new(math.cos(angle) * radius, life * 8, math.sin(angle) * radius) * CFrame.Angles(a * 8, a * 6, 0)
				ember.part.Transparency = 1 - ignite * (1 - life) * 0.85
			end
		end
	end,
}

-- More tag looks --------------------------------------------------------------------------

-- Confetti: a burst of tumbling paper squares that arcs out and drifts down.
EFFECTS.confetti = {
	duration = 0.95,
	snapshot = 0.3,
	build = function(model, o, item)
		local palette = { item.color, item.color2, WHITE, item.color:Lerp(item.color2, 0.5) }
		local dirs = directions(30, 41, false)
		local pieces = {}
		for index = 1, #dirs do
			pieces[index] = neon(model, palette[(index - 1) % #palette + 1])
		end
		local flash = ball(model, WHITE:Lerp(item.color, 0.3))
		return function(a)
			local e = ease(a)
			setBall(flash, o.Position, 2.5 * (1 - e) + 0.2, 0.3 + 0.7 * a)
			for index, piece in pieces do
				local offset = (dirs[index] + Vector3.new(0, 0.6, 0)) * 5 * e + Vector3.new(0, -5 * a * a, 0)
				piece.Size = Vector3.new(0.28, 0.04, 0.28)
				piece.CFrame = CFrame.new(o:PointToWorldSpace(offset)) * CFrame.Angles(a * 9 + index, a * 7, index)
				piece.Transparency = a ^ 2
			end
		end
	end,
}

-- Bubbles: bubbles balloon out of the body, float up and pop one after another.
EFFECTS.bubbles = {
	duration = 1,
	snapshot = 0.35,
	build = function(model, o, item)
		local dirs = directions(14, 53, false)
		local bubbles = {}
		for index = 1, #dirs do
			bubbles[index] = { skin = ball(model, if index % 2 == 0 then item.color else item.color2), shine = ball(model, WHITE) }
		end
		return function(a)
			for index, bubble in bubbles do
				local life = clamp01(a / (0.55 + (index % 5) * 0.09)) -- each bubble pops at its own moment
				local popped = life >= 1
				local size = 0.3 + 0.8 * ease(life)
				local position = o:PointToWorldSpace(dirs[index] * (0.6 + 2.8 * ease(life)) + Vector3.new(0, 2.5 * life, 0))
				setBall(bubble.skin, position, size, if popped then 1 else 0.45 + 0.3 * life)
				setBall(bubble.shine, position + Vector3.new(-0.15, 0.15, -0.15) * size, size * 0.25, if popped then 1 else 0.2)
			end
		end
	end,
}

-- Vortex: three spinning rings swirl in around the body and lift away.
EFFECTS.vortex = {
	duration = 0.9,
	snapshot = 0.4,
	build = function(model, o, item)
		local rings = {}
		for index = 1, 3 do
			rings[index] = newParts(model, 26, item.color:Lerp(item.color2, (index - 1) / 2))
		end
		local streaks = newParts(model, 8, item.color2)
		return function(a)
			local e = ease(a)
			for index, ring in rings do
				local frame = o * CFrame.new(0, -2.4 + index * 1.4 + 1.5 * e, 0) * CFrame.Angles(0, a * (6 + index * 2), math.rad(8 * (index - 2)))
				setRing(ring, frame, 4 * (1 - e) + 0.9, 0.16, 0.1 + 0.9 * a)
			end
			for index, streak in streaks do
				local angle = index / #streaks * math.pi * 2 + a * 8
				local radius = 3.5 * (1 - e) + 1
				local base = o:PointToWorldSpace(Vector3.new(math.cos(angle) * radius, -2 + 2 * e, math.sin(angle) * radius))
				stretch(streak, base, base + o:VectorToWorldSpace(Vector3.new(0, 1.6, 0)), 0.08, 0.2 + 0.8 * a)
			end
		end
	end,
}

-- Freeze: ice spikes punch up out of the ground around the target, then shatter.
EFFECTS.freeze = {
	duration = 0.95,
	snapshot = 0.35,
	build = function(model, o, item)
		local rng = Random.new(61)
		local spikes = {}
		for index = 1, 12 do
			spikes[index] = {
				part = neon(model, item.color:Lerp(item.color2, rng:NextNumber())),
				angle = index / 12 * math.pi * 2 + rng:NextNumber(-0.2, 0.2),
				radius = rng:NextNumber(0.9, 1.8),
				height = rng:NextNumber(1.6, 3.2),
				lean = rng:NextNumber(0.25, 0.6),
			}
		end
		local ring = newParts(model, 28, item.color)
		local mist = ball(model, item.color2)
		return function(a)
			local grow = ease(clamp01(a / 0.35))
			local shatter = clamp01((a - 0.6) / 0.4)
			for _, spike in spikes do
				local base = o:PointToWorldSpace(Vector3.new(math.cos(spike.angle) * spike.radius, -2.9, math.sin(spike.angle) * spike.radius))
				local outward = o:VectorToWorldSpace(Vector3.new(math.cos(spike.angle) * spike.lean, 1, math.sin(spike.angle) * spike.lean)).Unit
				stretch(spike.part, base, base + outward * spike.height * grow, 0.35 * (1 - shatter) + 0.05, 0.15 + 0.85 * shatter)
			end
			setRing(ring, o * CFrame.new(0, -2.9, 0), 1 + 3.5 * ease(a), 0.18, a)
			setBall(mist, o.Position, 3.2 * grow + 0.1, 0.6 + 0.4 * a)
		end
	end,
}

-- Meteor Strike: a flaming meteor streaks down from the sky and slams into the target.
EFFECTS.meteor = {
	duration = 1,
	snapshot = 0.32,
	build = function(model, o, item)
		local rock = ball(model, item.color)
		local tail = newParts(model, 6, item.color2)
		local blast = ball(model, item.color2)
		local core = ball(model, WHITE)
		local ring = newParts(model, 32, item.color)
		local dirs = directions(10, 71, true)
		local debris = {}
		for index = 1, #dirs do
			debris[index] = ball(model, item.color:Lerp(item.color2, index / #dirs))
		end
		local START = Vector3.new(9, 22, 6)
		local IMPACT = 0.35 -- share of the effect spent falling
		return function(a)
			local falling = a < IMPACT
			local after = clamp01((a - IMPACT) / (1 - IMPACT))
			local e = ease(after)
			local position = START:Lerp(Vector3.zero, clamp01(a / IMPACT) ^ 1.6)
			setBall(rock, o:PointToWorldSpace(position), 1.3, if falling then 0 else 1)
			local points = {}
			for step = 0, 6 do
				points[step + 1] = o:PointToWorldSpace(position + START.Unit * step * 0.9)
			end
			setChain(tail, points, 0.7, if falling then 0.3 else 1)
			setBall(blast, o.Position, if falling then 0.05 else 1 + 6 * e, if falling then 1 else 0.2 + 0.8 * after)
			setBall(core, o.Position, if falling then 0.05 else 3 * (1 - e) + 0.2, if falling then 1 else after)
			setRing(ring, o * CFrame.new(0, -2.9, 0), 1 + 6 * e, 0.3 * (1 - after) + 0.06, if falling then 1 else after)
			for index, chunk in debris do
				local offset = dirs[index] * (0.5 + 5 * e) + Vector3.new(0, -2.5 - 4 * after * after + 3 * e, 0)
				setBall(chunk, o:PointToWorldSpace(offset), 0.4 * (1 - after) + 0.08, if falling then 1 else after ^ 1.5)
			end
		end
	end,
}

-- Celestial Judgment: a golden sigil opens under the target, a pillar of heaven-light slams
-- down through descending halos, wings of light unfold behind them, and on impact a
-- star flash, twin shockwaves, drifting feathers and rising motes.
EFFECTS.judgment = {
	duration = 1.6,
	snapshot = 0.42,
	build = function(model, o, item)
		local GOLD, SKY = item.color, item.color2
		local FLOOR = -2.9
		local IMPACT = 0.27 -- when the beam hits the ground

		-- sigil: two rings, a hexagram (two triangles) and rune marks
		local sigilOuter = newParts(model, 40, GOLD)
		local sigilInner = newParts(model, 30, GOLD:Lerp(WHITE, 0.3))
		local triangleA = newParts(model, 3, GOLD)
		local triangleB = newParts(model, 3, GOLD)
		local runes = newParts(model, 12, SKY)

		-- the beam: soft sky-blue rim, golden body, white-hot core, and side shafts
		local beamRim = neon(model, SKY, Enum.PartType.Cylinder)
		local beam = neon(model, GOLD, Enum.PartType.Cylinder)
		local beamCore = neon(model, WHITE, Enum.PartType.Cylinder)
		local shafts = newParts(model, 6, GOLD:Lerp(WHITE, 0.5))
		local halos = {}
		for index = 1, 3 do
			halos[index] = newParts(model, 32, GOLD:Lerp(SKY, (index - 1) / 2))
		end

		-- wings of light behind the target
		local FEATHERS, SEGMENTS = 6, 3
		local wings = {}
		for side = 1, 2 do
			for feather = 1, FEATHERS do
				table.insert(wings, {
					side = if side == 1 then 1 else -1,
					feather = feather,
					parts = newParts(model, SEGMENTS, WHITE:Lerp(GOLD, feather / FEATHERS)),
				})
			end
		end

		-- impact
		local flash = ball(model, WHITE)
		local star = newParts(model, 8, WHITE)
		local shockGold = newParts(model, 40, GOLD)
		local shockSky = newParts(model, 40, SKY)
		local rng = Random.new(777)
		local feathers = {}
		for index = 1, 14 do
			feathers[index] = {
				part = neon(model, WHITE:Lerp(GOLD, rng:NextNumber(0, 0.6))),
				dir = Vector3.new(math.cos(index / 14 * math.pi * 2), rng:NextNumber(0.2, 0.9), math.sin(index / 14 * math.pi * 2)),
				speed = rng:NextNumber(3, 5),
				rock = rng:NextNumber(0, math.pi * 2),
			}
		end
		local motes = {}
		for index = 1, 16 do
			motes[index] = { part = neon(model, GOLD:Lerp(WHITE, 0.4)), angle = rng:NextNumber(0, math.pi * 2), radius = rng:NextNumber(0.6, 2.4), phase = rng:NextNumber() }
		end

		return function(a)
			-- sigil opens fast, turns slowly, fades at the end
			local open = ease(clamp01(a / 0.2))
			local sigilFade = 0.1 + 0.9 * clamp01((a - 0.75) / 0.25)
			local floorFrame = o * CFrame.new(0, FLOOR, 0)
			setRing(sigilOuter, floorFrame * CFrame.Angles(0, a * 2, 0), 3.6 * open + 0.05, 0.16, sigilFade)
			setRing(sigilInner, floorFrame * CFrame.Angles(0, -a * 3, 0), 2.8 * open + 0.05, 0.1, sigilFade)
			setRing(triangleA, floorFrame * CFrame.Angles(0, a * 2.5, 0), 2.8 * open + 0.05, 0.12, sigilFade)
			setRing(triangleB, floorFrame * CFrame.Angles(0, a * 2.5 + math.pi / 3, 0), 2.8 * open + 0.05, 0.12, sigilFade)
			local runeFlicker = math.floor(a * 12)
			for index, rune in runes do
				local angle = index / #runes * math.pi * 2 - a * 2
				local radius = 3.2 * open + 0.05
				local p0 = floorFrame:PointToWorldSpace(Vector3.new(math.cos(angle - 0.08) * radius, 0, math.sin(angle - 0.08) * radius))
				local p1 = floorFrame:PointToWorldSpace(Vector3.new(math.cos(angle + 0.08) * radius, 0, math.sin(angle + 0.08) * radius))
				stretch(rune, p0, p1, 0.14, if (index + runeFlicker) % 3 == 0 then 0.6 else sigilFade)
			end

			-- beam slams down from the sky, holds, then thins away
			local drop = ease(clamp01((a - 0.12) / (IMPACT - 0.12)))
			local hold = 1 - clamp01((a - 0.55) / 0.4) ^ 2
			local width = 2.6 * hold -- narrow enough that the target stays visible inside the light
			local top, bottom = 45, 45 + (FLOOR - 45) * drop
			local length = math.max(top - bottom, 0.05)
			local beamFrame = o * CFrame.new(0, (top + bottom) / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
			local visible = a >= 0.12 and hold > 0
			beamRim.Size = Vector3.new(length, width * 1.5 + 0.05, width * 1.5 + 0.05)
			beamRim.CFrame = beamFrame
			beamRim.Transparency = if visible then 0.78 else 1
			beam.Size = Vector3.new(length, width + 0.05, width + 0.05)
			beam.CFrame = beamFrame
			beam.Transparency = if visible then 0.55 + 0.4 * (1 - hold) else 1
			beamCore.Size = Vector3.new(length, width * 0.3 + 0.05, width * 0.3 + 0.05)
			beamCore.CFrame = beamFrame
			beamCore.Transparency = if visible then 0.3 + 0.65 * (1 - hold) else 1
			for index, shaft in shafts do
				local angle = index / #shafts * math.pi * 2 + a
				local offset = Vector3.new(math.cos(angle) * 3.4, 0, math.sin(angle) * 3.4)
				local flicker = if (index + math.floor(a * 20)) % 2 == 0 then 0.3 else 0.55
				stretch(shaft, o:PointToWorldSpace(offset + Vector3.new(0, top, 0)), o:PointToWorldSpace(offset + Vector3.new(0, bottom, 0)), 0.12, if visible then flicker + 0.45 * (1 - hold) else 1)
			end

			-- halos spin down the beam and settle around the target
			for index, halo in halos do
				local t = clamp01((a - 0.05 - (index - 1) * 0.07) / 0.45)
				local height = 12 - (12 - (index - 2) * 1.6) * ease(t)
				local fade = clamp01((a - 0.7) / 0.3)
				local frame = o * CFrame.new(0, height, 0) * CFrame.Angles(0, a * (4 + index), 0)
				setRing(halo, frame, 2.4 - (index - 1) * 0.35, 0.14, if t <= 0 then 1 else 0.1 + 0.9 * fade)
			end

			-- wings of light unfold behind, beat once, fold away
			local spreadIn = ease(clamp01((a - 0.3) / 0.25)) * (1 - clamp01((a - 0.82) / 0.18))
			local beat = math.sin(clamp01((a - 0.45) / 0.35) * math.pi) * 0.3
			local shoulders = o:PointToWorldSpace(Vector3.new(0, 1.2, 0.9))
			for _, wing in wings do
				local spread = (0.25 + wing.feather * 0.2) * spreadIn - beat
				local reach = (1.6 + wing.feather * 0.55) * spreadIn
				local points = { shoulders }
				for step = 1, SEGMENTS do
					local f = step / SEGMENTS
					local offset = Vector3.new(wing.side * math.cos(spread) * reach * f, math.sin(spread) * reach * f - 0.5 * f * f, 0.5 * f)
					points[step + 1] = shoulders + o:VectorToWorldSpace(offset)
				end
				setChain(wing.parts, points, 0.18 * spreadIn + 0.02, if spreadIn <= 0.01 then 1 else 0.15 + 0.6 * (1 - spreadIn))
			end

			-- impact: star flash, white burst, twin shockwaves
			local hit = clamp01((a - IMPACT) / (1 - IMPACT))
			local struck = a >= IMPACT
			local chest = o:PointToWorldSpace(Vector3.new(0, 0.6, 0))
			setBall(flash, chest, if struck then 4 * (1 - ease(hit)) + 0.1 else 0.05, if struck then 0.1 + 0.9 * hit else 1)
			local reach = if struck then 5 * math.sin(math.pi * clamp01(hit / 0.35)) else 0
			for index, arm in star do
				local angle = (index - 1) / #star * math.pi * 2
				local length = if index % 2 == 1 then reach else reach * 0.5 -- long and short points
				local dir = o:VectorToWorldSpace(Vector3.new(math.cos(angle), math.sin(angle), 0))
				stretch(arm, chest, chest + dir * length, 0.16, if struck and reach > 0.05 then 0.05 else 1)
			end
			setRing(shockGold, floorFrame, 1 + 9 * ease(hit), 0.3 * (1 - hit) + 0.05, if struck then hit else 1)
			local late = clamp01((a - IMPACT - 0.08) / (1 - IMPACT - 0.08))
			setRing(shockSky, floorFrame * CFrame.new(0, 0.05, 0), 1 + 6 * ease(late), 0.2 * (1 - late) + 0.05, if late > 0 then late else 1)

			-- feathers burst from the chest, then rock gently as they drift down
			for _, feather in feathers do
				local position = chest + o:VectorToWorldSpace(feather.dir * feather.speed * ease(hit) + Vector3.new(0, -2.5 * hit * hit, 0))
				feather.part.Size = Vector3.new(0.14, 0.75, 0.04)
				feather.part.CFrame = CFrame.new(position) * CFrame.Angles(math.sin(a * 9 + feather.rock) * 0.6, feather.rock, math.cos(a * 7 + feather.rock) * 0.6)
				feather.part.Transparency = if struck then 0.1 + 0.9 * hit ^ 1.5 else 1
			end

			-- motes float up the beam
			for _, mote in motes do
				local rise = ((a - IMPACT) * 1.6 + mote.phase) % 1
				local angle = mote.angle + a * 3
				mote.part.Size = Vector3.one * 0.2
				mote.part.CFrame = o * CFrame.new(math.cos(angle) * mote.radius, FLOOR + rise * 9, math.sin(angle) * mote.radius) * CFrame.Angles(a * 6, a * 4, 0)
				mote.part.Transparency = if struck then 0.2 + 0.8 * math.max(rise, hit ^ 2) else 1
			end
		end
	end,
}

-- Thunderclap: a storm cloud gathers overhead, crackling and raining, then a thunderclap
-- boom - a white flash, shockwave rings bursting out in every plane, and electric arcs
-- crawling across the ground.
EFFECTS.thunderclap = {
	duration = 1.2,
	snapshot = 0.42,
	build = function(model, o, item)
		local FLOOR = -2.9
		local CLAP = 0.35 -- when the boom goes off
		local storm = Color3.fromRGB(45, 40, 65):Lerp(item.color, 0.15)
		local rng = Random.new(919)

		local cloud = {}
		for index = 1, 9 do
			local puff = ball(model, storm)
			puff.Material = Enum.Material.SmoothPlastic
			cloud[index] = {
				part = puff,
				offset = Vector3.new(rng:NextNumber(-2, 2), 6 + rng:NextNumber(-0.4, 0.5), rng:NextNumber(-1.4, 1.4)),
				size = rng:NextNumber(1.6, 2.6),
			}
		end
		local crackles = {}
		for index = 1, 3 do
			crackles[index] = newParts(model, 4, item.color)
		end
		local rain = newParts(model, 16, item.color2:Lerp(storm, 0.4))
		local rainSpots = {}
		for index = 1, #rain do
			rainSpots[index] = { x = rng:NextNumber(-1.8, 1.8), z = rng:NextNumber(-1.2, 1.2), phase = rng:NextNumber() }
		end

		local flash = ball(model, WHITE)
		local ringFlat = newParts(model, 36, item.color)
		local ringUpright = newParts(model, 36, item.color2)
		local ringCross = newParts(model, 36, item.color)
		local ARCS, SEGMENTS = 6, 5
		local arcs = {}
		for index = 1, ARCS do
			arcs[index] = newParts(model, SEGMENTS, item.color:Lerp(WHITE, 0.3))
		end

		return function(a)
			-- the cloud gathers, hangs through the boom, then thins out
			local gather = smoothstep(a / 0.3) * (1 - smoothstep((a - 0.8) / 0.2))
			local tick = math.floor(a * 18)
			for _, puff in cloud do
				local wobble = Vector3.new(math.sin(a * 4 + puff.size) * 0.15, 0, 0)
				setBall(puff.part, o:PointToWorldSpace(puff.offset + wobble), puff.size * (0.4 + 0.6 * gather), 0.15 + 0.85 * (1 - gather))
			end
			-- purple crackles flicker between the puffs
			for index, chain in crackles do
				local crack = Random.new(tick * 37 + index)
				local from = cloud[crack:NextInteger(1, #cloud)].offset
				local to = cloud[crack:NextInteger(1, #cloud)].offset
				local points = {}
				for step = 0, 4 do
					local jitter = if step > 0 and step < 4 then Vector3.new(crack:NextNumber(-0.4, 0.4), crack:NextNumber(-0.4, 0.4), crack:NextNumber(-0.3, 0.3)) else Vector3.zero
					points[step + 1] = o:PointToWorldSpace(from:Lerp(to, step / 4) + jitter - Vector3.new(0, 0.6, 0))
				end
				setChain(chain, points, 0.08, if gather > 0.3 and (tick + index) % 2 == 0 then 0.1 else 1)
			end
			-- rain streaks falling from the cloud
			for index, drop in rain do
				local spot = rainSpots[index]
				local fall = (a * 3 + spot.phase) % 1
				local y = 5 - fall * 8
				stretch(drop, o:PointToWorldSpace(Vector3.new(spot.x, y, spot.z)), o:PointToWorldSpace(Vector3.new(spot.x, y - 0.8, spot.z)), 0.05, if a > 0.15 then 0.4 + 0.6 * (1 - gather) else 1)
			end

			-- the clap: flash, rings in three planes, arcs across the ground
			local boom = clamp01((a - CLAP) / 0.5)
			local struck = a >= CLAP
			local e = ease(boom)
			local chest = o * CFrame.new(0, 0.3, 0)
			setBall(flash, chest.Position, if struck then 4 * (1 - e) + 0.2 else 0.05, if struck then boom else 1)
			local thickness = 0.3 * (1 - boom) + 0.05
			local fade = if struck then boom else 1
			setRing(ringFlat, chest, 0.8 + 7 * e, thickness, fade)
			setRing(ringUpright, chest * CFrame.Angles(0, 0, math.pi / 2), 0.6 + 5.5 * e, thickness, fade)
			setRing(ringCross, chest * CFrame.Angles(math.pi / 2, 0, 0), 0.6 + 5.5 * e, thickness, fade)
			for index, arc in arcs do
				local crack = Random.new(math.floor(a * 16) * 53 + index)
				local angle = index / ARCS * math.pi * 2 + 0.4
				local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local side = Vector3.new(-dir.Z, 0, dir.X)
				local length = 1 + 6 * e
				local points = { o:PointToWorldSpace(Vector3.new(0, FLOOR + 0.1, 0)) }
				for step = 1, SEGMENTS do
					local offset = dir * (length * step / SEGMENTS) + side * crack:NextNumber(-0.5, 0.5) + Vector3.new(0, FLOOR + 0.1, 0)
					points[step + 1] = o:PointToWorldSpace(offset)
				end
				setChain(arc, points, 0.1, if struck then boom ^ 1.2 else 1)
			end
		end
	end,
}

-- Prism Shatter: a rainbow crystal shell grows around the target with a diamond forming at
-- their chest, then it shatters - panels fly out spinning, a fan of rainbow light bursts
-- out like light through a prism, and fragments scatter in a flash.
EFFECTS.prism = {
	duration = 1.15,
	snapshot = 0.42,
	build = function(model, o, item)
		local SHATTER = 0.35
		local FLOOR = -2.9
		local rng = Random.new(2323)
		local function hue(index: number, count: number, shift: number): Color3
			return Color3.fromHSV((index / count + shift) % 1, 0.7, 1)
		end

		local shards = {}
		for index = 1, 10 do
			local angle = index / 10 * math.pi * 2
			shards[index] = {
				part = neon(model, hue(index, 10, 0)),
				angle = angle,
				height = rng:NextNumber(3.2, 4.4),
				lean = rng:NextNumber(-0.15, 0.15),
				dir = Vector3.new(math.cos(angle), rng:NextNumber(0.1, 0.7), math.sin(angle)),
				spin = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)),
			}
		end
		local fragments = {}
		for index = 1, 24 do
			local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.2, 1), rng:NextNumber(-1, 1))
			fragments[index] = {
				part = neon(model, hue(index, 24, 0)),
				dir = if dir.Magnitude > 0.01 then dir.Unit else Vector3.yAxis,
				speed = rng:NextNumber(3, 6.5),
			}
		end
		local rays = newParts(model, 7, WHITE)
		local diamond = neon(model, WHITE)
		local flash = ball(model, WHITE)
		local ring = newParts(model, 36, item.color)

		return function(a)
			local form = ease(clamp01(a / 0.3)) -- the shell grows up around the body
			local broken = a >= SHATTER
			local s = clamp01((a - SHATTER) / (1 - SHATTER))
			local e = ease(s)
			local chest = o:PointToWorldSpace(Vector3.new(0, 0.4, 0))

			for index, shard in shards do
				local radial = Vector3.new(math.cos(shard.angle), 0, math.sin(shard.angle))
				local base = radial * 1.4 + Vector3.new(0, FLOOR, 0)
				local part = shard.part
				part.Color = hue(index, 10, a * 0.6) -- colors shimmer through the spectrum
				if not broken then
					local height = math.max(shard.height * form, 0.05)
					local center = o:PointToWorldSpace(base + Vector3.new(0, height / 2, 0))
					part.Size = Vector3.new(0.6, height, 0.12)
					-- a panel facing outward, leaning slightly
					part.CFrame = CFrame.lookAt(center, center + o:VectorToWorldSpace(radial), o.UpVector) * CFrame.Angles(0, 0, shard.lean)
					part.Transparency = 0.35 + 0.3 * (1 - form)
				else
					local start = o:PointToWorldSpace(base + Vector3.new(0, shard.height / 2, 0))
					local position = start + o:VectorToWorldSpace(shard.dir * 7 * e + Vector3.new(0, -4 * s * s, 0))
					part.Size = Vector3.new(0.6, shard.height * (1 - 0.5 * s), 0.12)
					part.CFrame = CFrame.new(position) * CFrame.Angles(shard.spin.X * s * 6, shard.spin.Y * s * 6, shard.spin.Z * s * 6)
					part.Transparency = 0.3 + 0.7 * s ^ 1.3
				end
			end

			-- the diamond grows and spins at the chest until the shell breaks
			local gem = 0.3 + 0.9 * form
			diamond.Size = Vector3.one * gem
			diamond.CFrame = CFrame.new(chest) * CFrame.Angles(math.pi / 4, a * 8, math.pi / 4)
			diamond.Transparency = if broken then 1 else 0.05
			diamond.Color = hue(1, 1, a * 1.5):Lerp(WHITE, 0.5)

			setBall(flash, chest, if broken then 4.5 * (1 - e) + 0.1 else 0.05, if broken then 0.1 + 0.9 * s else 1)

			-- a fan of rainbow light, like light split by a prism
			local reach = if broken then 7 * math.sin(math.pi * clamp01(s / 0.7)) else 0
			for index, ray in rays do
				local angle = math.rad(-40 + (index - 1) * (80 / 6)) + a * 1.5
				local dir = o:VectorToWorldSpace(Vector3.new(math.cos(angle), 0.25, math.sin(angle)).Unit)
				ray.Color = hue(index, 7, 0)
				stretch(ray, chest, chest + dir * reach, 0.24, if reach > 0.05 then 0.15 + 0.5 * s else 1)
			end

			for index, fragment in fragments do
				local part = fragment.part
				part.Color = hue(index, 24, a)
				part.Size = Vector3.new(0.3, 0.05, 0.22) * (1 - 0.6 * s) + Vector3.new(0.05, 0.02, 0.05)
				part.CFrame = CFrame.new(chest + o:VectorToWorldSpace(fragment.dir * fragment.speed * e + Vector3.new(0, -3.5 * s * s, 0))) * CFrame.Angles(s * 9 + index, s * 7, index)
				part.Transparency = if broken then s ^ 1.5 else 1
			end

			setRing(ring, o * CFrame.new(0, FLOOR + 0.05, 0), 1 + 6 * e, 0.2 * (1 - s) + 0.05, if broken then s else 1, hue(0, 1, a))
		end
	end,
}

-- Firework: a rocket launches off the target with a sparkling tail, bursts overhead into
-- streaking stars that droop as they fall, a second shell pops a beat later, and the
-- streak tips crackle as they fade.
EFFECTS.firework = {
	duration = 1.4,
	snapshot = 0.5,
	build = function(model, o, item)
		local FLOOR = -2.9
		local LAUNCH_END = 0.28 -- the first shell bursts here
		local rng = Random.new(4040)

		local rocket = ball(model, WHITE)
		local sparkTrail = newParts(model, 6, item.color:Lerp(WHITE, 0.5))
		local launchRing = newParts(model, 24, item.color)

		local shells = {
			{ center = Vector3.new(0, 5.5, 0), start = LAUNCH_END, color = item.color, color2 = item.color2, count = 22, speed = 4.2 },
			{ center = Vector3.new(2.4, 4.2, 1.6), start = LAUNCH_END + 0.14, color = item.color2, color2 = WHITE, count = 14, speed = 2.8 },
		}
		for _, shell in shells do
			shell.flash = ball(model, shell.color:Lerp(WHITE, 0.6))
			shell.streaks = {}
			for index = 1, shell.count do
				-- even spread over a sphere (golden-angle spiral) so the burst is round
				local y = 1 - 2 * (index - 0.5) / shell.count
				local ring = math.sqrt(1 - y * y)
				local angle = index * 2.39996
				shell.streaks[index] = {
					dir = Vector3.new(math.cos(angle) * ring, y, math.sin(angle) * ring),
					tail = neon(model, shell.color),
					head = ball(model, WHITE),
					crackle = neon(model, WHITE:Lerp(shell.color2, 0.4)),
					jitter = Vector3.new(rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.3, 0.3)),
				}
			end
		end

		return function(a)
			-- launch: the rocket climbs with a slight wobble and a sparkling tail
			local fly = clamp01(a / LAUNCH_END)
			local launching = a < LAUNCH_END
			local rocketPos = Vector3.new(math.sin(fly * 9) * 0.15, FLOOR + (shells[1].center.Y - FLOOR) * ease(fly), 0)
			setBall(rocket, o:PointToWorldSpace(rocketPos), 0.4, if launching then 0 else 1)
			local sparkle = math.floor(a * 30)
			local points = {}
			for step = 0, 6 do
				local crack = Random.new(sparkle * 13 + step)
				local back = math.min(step * 0.55, (rocketPos.Y - FLOOR))
				points[step + 1] = o:PointToWorldSpace(rocketPos - Vector3.new(crack:NextNumber(-0.15, 0.15), back, crack:NextNumber(-0.15, 0.15)))
			end
			setChain(sparkTrail, points, 0.12, if launching then 0.2 else 1)
			local kick = clamp01(a / 0.25)
			setRing(launchRing, o * CFrame.new(0, FLOOR + 0.05, 0), 0.4 + 2.2 * ease(kick), 0.16 * (1 - kick) + 0.04, kick)

			-- the shells
			for _, shell in shells do
				local t = clamp01((a - shell.start) / (1 - shell.start))
				local burst = a >= shell.start
				local e = ease(t)
				local center = o:PointToWorldSpace(shell.center)
				setBall(shell.flash, center, if burst then 3 * (1 - e) + 0.1 else 0.05, if burst then 0.15 + 0.85 * t else 1)
				local crackleOn = t > 0.5 and t < 0.95
				for index, streak in shell.streaks do
					local droop = Vector3.new(0, -2.5 * t * t, 0)
					local head = center + o:VectorToWorldSpace(streak.dir * shell.speed * e + droop)
					local tailStart = center + o:VectorToWorldSpace(streak.dir * shell.speed * math.max(e - 0.3, 0) + droop * 0.6)
					streak.tail.Color = shell.color:Lerp(shell.color2, t)
					stretch(streak.tail, tailStart, head, 0.12 * (1 - t) + 0.03, if burst then 0.1 + 0.9 * t ^ 1.5 else 1)
					setBall(streak.head, head, 0.3 * (1 - t) + 0.06, if burst then 0.05 + 0.95 * t ^ 2 else 1)
					-- crackle: tiny twinkling pops around each tip near the end
					local pop = crackleOn and (index + math.floor(a * 24)) % 3 == 0
					streak.crackle.Size = Vector3.one * 0.16
					streak.crackle.CFrame = CFrame.new(head + streak.jitter) * CFrame.Angles(a * 9, a * 7, 0)
					streak.crackle.Transparency = if pop then 0.1 else 1
				end
			end
		end
	end,
}

-- Exclusive rank rewards -----------------------------------------------------------------

-- Orbital (Orbiter, LV 20): three tilted orbits open around a core, a moon racing along each.
EFFECTS.orbit = {
	duration = 0.85,
	snapshot = 0.4,
	build = function(model, o, item)
		local tilts = {
			CFrame.Angles(math.rad(20), 0, 0),
			CFrame.Angles(math.rad(-25), 0, math.rad(50)),
			CFrame.Angles(math.rad(70), 0, math.rad(-30)),
		}
		local rings, moons = {}, {}
		for index = 1, 3 do
			rings[index] = newParts(model, 28, item.color:Lerp(item.color2, (index - 1) / 2))
			moons[index] = ball(model, item.color2:Lerp(WHITE, 0.3))
		end
		local core = ball(model, item.color2)
		local ripple = newParts(model, 30, item.color)
		return function(a)
			local e = ease(a)
			local fade = clamp01((a - 0.55) / 0.45)
			local center = o * CFrame.new(0, 1.2, 0)
			local radius = 0.6 + 2 * e
			for index, ring in rings do
				local frame = center * tilts[index] * CFrame.Angles(0, a * (2 + index), 0)
				setRing(ring, frame, radius, 0.08, 0.2 + 0.8 * fade)
				local angle = a * math.pi * (3 + index) + index * 2
				local moon = frame:PointToWorldSpace(Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius))
				setBall(moons[index], moon, 0.45 * (1 - fade) + 0.05, fade)
			end
			setBall(core, center.Position, 0.9 * (1 - a) + 0.2, 0.2 + 0.8 * a)
			setRing(ripple, o * CFrame.new(0, 0.08, 0), 0.5 + 3.5 * e, 0.14, a)
		end
	end,
}

-- Gravity Well (Gravity Bender, LV 35): rings and debris spiral into a dark core around the
-- target, faster and faster, then it bursts out in a flash and a shockwave.
EFFECTS.gravitywell = {
	duration = 1,
	snapshot = 0.45,
	build = function(model, o, item)
		local COLLAPSE = 0.55 -- when the well bursts
		local FLOOR = -2.9
		local core = ball(model, BLACK)
		local rim = ball(model, item.color)
		local rings = {}
		for index = 1, 3 do
			rings[index] = newParts(model, 30, item.color:Lerp(item.color2, (index - 1) / 2))
		end
		local rng = Random.new(3535)
		local debris = {}
		for index = 1, 18 do
			debris[index] = {
				part = neon(model, item.color:Lerp(item.color2, rng:NextNumber())),
				angle = rng:NextNumber(0, math.pi * 2),
				radius = rng:NextNumber(3, 6),
				height = rng:NextNumber(-2.5, 2.5),
				size = rng:NextNumber(0.15, 0.32),
			}
		end
		local flash = ball(model, item.color2)
		local shock = newParts(model, 36, item.color2)
		return function(a)
			local pull = clamp01(a / COLLAPSE)
			local p = pull * pull -- accelerates as it's pulled in
			local burst = clamp01((a - COLLAPSE) / (1 - COLLAPSE))
			local burstOn = a >= COLLAPSE
			local center = o.Position
			setBall(core, center, if burstOn then 0.05 else 0.5 + 1.6 * p, if burstOn then 1 else 0)
			setBall(rim, center, if burstOn then 0.05 else 0.8 + 2 * p, if burstOn then 1 else 0.6)
			for index, ring in rings do
				local frame = o * CFrame.new(0, (index - 2) * 1.1 * (1 - p), 0) * CFrame.Angles(0, a * (6 + index * 3), 0)
				setRing(ring, frame, 5.2 * (1 - p) + 0.4, 0.12, if burstOn then 1 else 0.15 + 0.3 * (1 - pull))
			end
			for _, chunk in debris do
				local radius, height, angle
				if burstOn then
					local e = ease(burst)
					radius = 0.3 + 7 * e
					height = chunk.height * 0.5 * e
					angle = chunk.angle + 6
				else
					radius = chunk.radius * (1 - p) + 0.3
					height = chunk.height * (1 - p)
					angle = chunk.angle + p * 6
				end
				chunk.part.Size = Vector3.one * chunk.size
				chunk.part.CFrame = o * CFrame.new(math.cos(angle) * radius, height, math.sin(angle) * radius) * CFrame.Angles(a * 7, a * 5, 0)
				chunk.part.Transparency = if burstOn then burst ^ 1.3 else 0.1
			end
			setBall(flash, center, if burstOn then 4.5 * (1 - ease(burst)) + 0.1 else 0.05, if burstOn then 0.1 + 0.9 * burst else 1)
			setRing(shock, o * CFrame.new(0, FLOOR + 0.05, 0), 1 + 8 * ease(burst), 0.25 * (1 - burst) + 0.05, if burstOn then burst else 1)
		end
	end,
}

-- Public API ---------------------------------------------------------------------------

local function definition(item)
	return EFFECTS[item.fx or item.id]
		or (if item.category == "TagEffects" then EFFECTS.tag_standard else EFFECTS.gfx_standard)
end

-- Builds the effect's parts into `parent`. Returns update(alpha), its duration in
-- seconds, and the alpha that makes the best still frame (for card art).
function CosmeticFX.build(item, parent: Instance, origin: CFrame): ((number) -> (), number, number)
	local effect = definition(item)
	return effect.build(parent, origin, item), effect.duration, effect.snapshot
end

-- A frame on a surface: Y along the surface normal.
function CosmeticFX.surfaceFrame(position: Vector3, normal: Vector3): CFrame
	local perpendicular = normal:Cross(if math.abs(normal.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis).Unit
	return CFrame.fromMatrix(position + normal * 0.05, perpendicular, normal)
end

-- Plays an effect once in the world (client only), then cleans it up.
function CosmeticFX.play(item, origin: CFrame)
	if not item then
		return
	end
	local model = Instance.new("Model")
	model.Name = "GT_FX_" .. item.id
	local update, duration = CosmeticFX.build(item, model, origin)
	update(0)
	model.Parent = SurfaceQuery.getEffectsFolder()
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local alpha = (os.clock() - start) / duration
		if alpha >= 1 then
			connection:Disconnect()
			model:Destroy()
			return
		end
		update(alpha)
	end)
end

return CosmeticFX
