--[[
	Settings
	Client preferences. Each value can be overridden by a player attribute named
	"Setting_<Name>" (the future Settings UI / data service writes these).
]]

local Settings = {}
Settings.__index = Settings

local DEFAULTS = {
	MouseSensitivity = 1,
	GamepadSensitivity = 1,
	TouchSensitivity = 1,
	InvertY = false,
	ReducedMotion = false,
}

function Settings.new(player: Player)
	local self = setmetatable({}, Settings)
	for name, default in DEFAULTS do
		local attribute = "Setting_" .. name
		local function read()
			local value = player:GetAttribute(attribute)
			if typeof(value) == typeof(default) then
				self[name] = value
			else
				self[name] = default
			end
		end
		read()
		player:GetAttributeChangedSignal(attribute):Connect(read)
	end
	return self
end

return Settings
