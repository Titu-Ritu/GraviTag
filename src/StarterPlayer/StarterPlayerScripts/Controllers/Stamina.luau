--[[
	Stamina
	Shared budget for sprinting, sliding, wall-running and gravity attachment.
	Once fully drained the player is "exhausted" and can't sprint again until
	stamina recovers past ExhaustedRecoverThreshold (prevents stutter-sprinting).
]]

local Stamina = {}
Stamina.__index = Stamina

function Stamina.new(config)
	local self = setmetatable({}, Stamina)
	self.config = config
	self.value = config.Max
	self.exhausted = false
	self.lastUse = -math.huge
	return self
end

function Stamina:Reset()
	self.value = self.config.Max
	self.exhausted = false
	self.lastUse = -math.huge
end

function Stamina:Drain(amount: number)
	self.value = math.max(0, self.value - amount)
	self.lastUse = os.clock()
	if self.value <= 0 then
		self.exhausted = true
	end
end

function Stamina:TrySpend(cost: number): boolean
	if self.exhausted or self.value < cost then
		return false
	end
	self:Drain(cost)
	return true
end

function Stamina:CanSprint(): boolean
	return not self.exhausted and self.value > 0
end

function Stamina:Update(dt: number)
	local config = self.config
	if os.clock() - self.lastUse >= config.RegenDelay then
		self.value = math.min(config.Max, self.value + config.RegenPerSecond * dt)
	end
	if self.exhausted and self.value >= config.ExhaustedRecoverThreshold * config.Max then
		self.exhausted = false
	end
end

function Stamina:GetFraction(): number
	return self.value / self.config.Max
end

function Stamina:GetStatus(): string
	local fraction = self:GetFraction()
	if self.exhausted or fraction <= self.config.TiredThreshold then
		return "TIRED"
	elseif fraction <= self.config.LowThreshold then
		return "LOW STAMINA"
	end
	return "STAMINA"
end

return Stamina
