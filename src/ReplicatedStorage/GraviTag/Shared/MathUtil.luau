-- Small vector helpers shared by movement and camera code.
local MathUtil = {}

-- Frame-rate independent smoothing factor.
function MathUtil.expAlpha(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

function MathUtil.lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function MathUtil.flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function MathUtil.projectOnPlane(v: Vector3, normal: Vector3): Vector3
	return v - normal * v:Dot(normal)
end

function MathUtil.safeUnit(v: Vector3, fallback: Vector3): Vector3
	local m = v.Magnitude
	if m > 1e-4 then
		return v / m
	end
	return fallback
end

-- Rotation that turns direction a toward direction b by `alpha` (0..1) of the full angle.
function MathUtil.rotationBetween(a: Vector3, b: Vector3, alpha: number?): CFrame
	local dot = math.clamp(a:Dot(b), -1, 1)
	if dot > 0.999999 then
		return CFrame.identity
	end
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-6 then
		local perp = if math.abs(a.X) < 0.9 then Vector3.xAxis else Vector3.zAxis
		axis = a:Cross(perp)
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(dot) * (alpha or 1))
end

function MathUtil.slerpDirection(a: Vector3, b: Vector3, alpha: number): Vector3
	return (MathUtil.rotationBetween(a, b, alpha):VectorToWorldSpace(a)).Unit
end

-- Rotate direction a toward b by at most maxAngle radians.
function MathUtil.rotateTowards(a: Vector3, b: Vector3, maxAngle: number): Vector3
	local angle = math.acos(math.clamp(a:Dot(b), -1, 1))
	if angle < 1e-4 then
		return b
	end
	return MathUtil.slerpDirection(a, b, math.min(1, maxAngle / angle))
end

return MathUtil
