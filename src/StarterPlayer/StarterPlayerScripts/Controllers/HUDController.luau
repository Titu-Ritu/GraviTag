--[[
	HUDController
	Drives StarterGui.GameplayHUD: the always-visible stamina bar (no numbers;
	the bar shrinks and shifts cyan -> amber -> orange-red, and the label reads
	STAMINA / LOW STAMINA / TIRED), the gravity surface prompt, and a debug readout.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Config = require(GraviTag.Config.MovementConfig)
local MathUtil = require(GraviTag.Shared.MathUtil)
local GravityController = require(script.Parent.GravityController)

local CYAN = Color3.fromRGB(0, 210, 255)
local AMBER = Color3.fromRGB(255, 176, 40)
local RED = Color3.fromRGB(255, 70, 40)
local LABEL = Color3.fromRGB(225, 235, 255)

local HUDController = {}
HUDController.__index = HUDController

local function staminaColor(fraction: number, cfg): Color3
	if fraction >= 0.6 then
		return CYAN
	elseif fraction >= cfg.LowThreshold then
		return AMBER:Lerp(CYAN, (fraction - cfg.LowThreshold) / (0.6 - cfg.LowThreshold))
	elseif fraction >= cfg.TiredThreshold then
		return RED:Lerp(AMBER, (fraction - cfg.TiredThreshold) / (cfg.LowThreshold - cfg.TiredThreshold))
	end
	return RED
end

local function keyLabel(action: string): string
	local inputType = UserInputService:GetLastInputType()
	if inputType.Name:match("^Gamepad") then
		return if action == "Gravity" then "[RB]" else "[A]"
	elseif inputType == Enum.UserInputType.Touch then
		return if action == "Gravity" then "GRAV" else "JUMP"
	end
	return if action == "Gravity" then "[E]" else "[SPACE]"
end

function HUDController.new(ctx)
	local self = setmetatable({}, HUDController)
	self.ctx = ctx
	self.shown = 1
	self.nextProbe = 0
	self.surfaceNear = false
	self.failUntil = 0
	self.failReason = nil
	self.nextAttributeWrite = 0
	return self
end

function HUDController:Start()
	local ctx = self.ctx
	local gui = ctx.player:WaitForChild("PlayerGui"):WaitForChild("GameplayHUD")
	local root = gui:WaitForChild("Root")
	local stamina = root:WaitForChild("Stamina")
	-- each element scales around its own anchor; a UIScale on the full-screen
	-- Root would grow it from the top-left and push the bar off-screen
	self.scales = {}
	for _, name in { "Stamina", "SurfacePrompt", "Crosshair", "Debug" } do
		table.insert(self.scales, root:WaitForChild(name):WaitForChild("UIScale"))
	end
	self.staminaLabel = stamina:WaitForChild("Status")
	self.fill = stamina:WaitForChild("Track"):WaitForChild("Fill")
	self.stroke = stamina:FindFirstChildOfClass("UIStroke")
	self.prompt = root:WaitForChild("SurfacePrompt")
	self.promptLabel = self.prompt:WaitForChild("Label")
	self.debug = root:WaitForChild("Debug")
	self.debug.Visible = Config.ShowDebug

	ctx.events.GravityFailed:Connect(function(reason)
		self.failReason = reason
		self.failUntil = os.clock() + 0.8
	end)

	RunService.RenderStepped:Connect(function(dt)
		self:Update(dt)
	end)
end

function HUDController:Update(dt: number)
	local ctx = self.ctx
	local stamina = ctx.stamina
	local fraction = stamina:GetFraction()

	-- Stamina bar
	self.shown = MathUtil.lerp(self.shown, fraction, MathUtil.expAlpha(14, dt))
	self.fill.Size = UDim2.fromScale(math.clamp(self.shown, 0, 1), 1)
	local color = if stamina.exhausted then RED else staminaColor(self.shown, stamina.config)
	self.fill.BackgroundColor3 = color
	if self.stroke then
		self.stroke.Color = color
	end
	local status = stamina:GetStatus()
	self.staminaLabel.Text = status
	self.staminaLabel.TextColor3 = if status == "STAMINA" then LABEL else color
	self.staminaLabel.TextTransparency = if status == "TIRED" then 0.25 + 0.25 * math.sin(os.clock() * 8) else 0

	-- Responsive scale
	local camera = Workspace.CurrentCamera
	if camera then
		local viewport = camera.ViewportSize
		local scale = math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), 0.75, 1.25)
		for _, uiScale in self.scales do
			uiScale.Scale = scale
		end
	end

	-- Gravity prompt
	local now = os.clock()
	local text, textColor = nil, CYAN
	if now < self.failUntil then
		text = if self.failReason == "stamina" then "TOO TIRED TO ATTACH" else "NO SURFACE IN RANGE"
		textColor = RED
	elseif ctx.state == "Gravity" then
		text = keyLabel("Gravity") .. " RELEASE    " .. keyLabel("Jump") .. " LAUNCH"
	elseif ctx.state ~= "Dead" and ctx.root then
		if now >= self.nextProbe then
			self.nextProbe = now + 0.1
			self.surfaceNear = GravityController.FindSurface(ctx) ~= nil
		end
		if self.surfaceNear then
			text = keyLabel("Gravity") .. " GRAVITY ATTACH"
		end
	end
	self.prompt.Visible = text ~= nil
	if text then
		self.promptLabel.Text = text
		self.promptLabel.TextColor3 = textColor
	end

	-- Debug readout (also mirrored to attributes for automated playtests)
	if Config.ShowDebug and ctx.root then
		local speed = ctx.root.AssemblyLinearVelocity.Magnitude
		self.debug.Text = string.format(
			"STATE  %s\nSPEED  %.1f\nSTAMINA  %.2f%s",
			ctx.state,
			speed,
			stamina.value,
			if stamina.exhausted then "  (exhausted)" else ""
		)
		if now >= self.nextAttributeWrite then
			self.nextAttributeWrite = now + 0.2
			ctx.player:SetAttribute("GT_Speed", math.floor(speed * 10) / 10)
			ctx.player:SetAttribute("GT_Stamina", math.floor(stamina.value * 100) / 100)
		end
	end
end

return HUDController
