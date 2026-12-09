--[[
	InputController
	Collects player intent for every platform and exposes it as buffered actions.

	PC:       WASD move, Shift sprint (hold), Space jump, C / Ctrl slide, E gravity, mouse look
	Gamepad:  Left stick move, L3 sprint (toggle), A jump, B slide, RB / X gravity, right stick look
	Touch:    Thumbstick move, SPRINT (toggle) / SLIDE / GRAV buttons, Roblox jump button, drag to look

	While the server holds the player (GT_Held attribute: the tagger before the round
	starts), every action is ignored - move, sprint, jump, slide, gravity - but the
	camera can still look around.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("GraviTag"):WaitForChild("Config"):WaitForChild("MovementConfig"))

local InputController = {}
InputController.__index = InputController

local ACTIONS = {
	Sprint = {
		name = "GT_Sprint",
		title = "SPRINT",
		keys = { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL3 },
	},
	Slide = {
		name = "GT_Slide",
		title = "SLIDE",
		keys = { Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB },
	},
	Gravity = {
		name = "GT_Gravity",
		title = "GRAV",
		keys = { Enum.KeyCode.E, Enum.KeyCode.ButtonR1, Enum.KeyCode.ButtonX },
	},
}

function InputController.new()
	local self = setmetatable({}, InputController)
	self.enabled = true
	self.sprintHeld = false
	self.sprintToggled = false
	self.pressedAt = { Slide = -math.huge, Gravity = -math.huge, Jump = -math.huge }
	self.lastJumpRequest = -math.huge
	self.mouseDelta = Vector2.zero
	self.touchDelta = Vector2.zero
	self.gamepadLook = Vector2.zero
	self.lookTouches = {}

	self:_findMoveSource()
	self:_bindActions()
	self:_bindLook()

	local player = Players.LocalPlayer
	local function updateHeld()
		self.held = player:GetAttribute("GT_Held") == true
		if self.held then
			-- drop anything pressed during the hold so nothing fires on release
			self.sprintToggled = false
			for action in self.pressedAt do
				self.pressedAt[action] = -math.huge
			end
		end
		self:_updateMoveContext()
	end
	player:GetAttributeChangedSignal("GT_Held"):Connect(updateHeld)
	updateHeld()
	return self
end

-- Actions (not looking) are allowed: input is on and the server isn't holding us.
function InputController:_canAct(): boolean
	return self.enabled and not self.held
end

-- Move input comes from the default PlayerModule so every platform (WASD, sticks,
-- touch thumbsticks) is covered. Newer PlayerModules live in StarterPlayer and
-- expose InputActions; older ones live in PlayerScripts and expose GetControls().
function InputController:_findMoveSource()
	local newModule = StarterPlayer:WaitForChild("PlayerModule", 5)
	if newModule then
		local context = newModule:WaitForChild("InputContexts"):WaitForChild("CharacterContext")
		self.moveAction = context:WaitForChild("MoveAction") :: InputAction
		self.jumpAction = context:FindFirstChild("JumpAction") :: InputAction?
		return
	end
	local playerScripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
	local legacyModule = playerScripts:WaitForChild("PlayerModule", 5)
	if legacyModule then
		local ok, module = pcall(require, legacyModule)
		if ok and module.GetControls then
			self.controls = module:GetControls()
			return
		end
	end
	warn("[GraviTag] No PlayerModule move source found; falling back to raw keyboard/gamepad input")
end

local function rawMoveVector(): Vector3
	local x, z = 0, 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then z -= 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then z += 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then x -= 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then x += 1 end
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == Enum.KeyCode.Thumbstick1 and input.Position.Magnitude > 0.15 then
			x, z = input.Position.X, -input.Position.Y
		end
	end
	local v = Vector3.new(x, 0, z)
	return if v.Magnitude > 1 then v.Unit else v
end

function InputController:_onJumpPressed()
	local now = os.clock()
	if now - self.lastJumpRequest > 0.12 and self:_canAct() then
		self.pressedAt.Jump = now
	end
	self.lastJumpRequest = now
end

function InputController:_bindContextActions()
	ContextActionService:BindAction(ACTIONS.Sprint.name, function(_, state, input)
		if input.UserInputType == Enum.UserInputType.Keyboard then
			self.sprintHeld = state == Enum.UserInputState.Begin
		elseif state == Enum.UserInputState.Begin and not self.held then
			self.sprintToggled = not self.sprintToggled
		end
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(ACTIONS.Sprint.keys))

	for _, actionName in { "Slide", "Gravity" } do
		local action = ACTIONS[actionName]
		ContextActionService:BindAction(action.name, function(_, state)
			if state == Enum.UserInputState.Begin and self:_canAct() then
				self.pressedAt[actionName] = os.clock()
			end
			return Enum.ContextActionResult.Sink
		end, true, table.unpack(action.keys))
	end

	for _, action in ACTIONS do
		ContextActionService:SetTitle(action.name, action.title)
	end
end

function InputController:_unbindContextActions()
	for _, action in ACTIONS do
		ContextActionService:UnbindAction(action.name)
	end
end

function InputController:_bindActions()
	self:_bindContextActions()

	-- Jump presses (keyboard, gamepad, touch button). Holding jump can fire
	-- repeatedly, so only a fresh press counts as a new jump.
	if self.jumpAction then
		self.jumpAction.Pressed:Connect(function()
			self:_onJumpPressed()
		end)
	else
		UserInputService.JumpRequest:Connect(function()
			self:_onJumpPressed()
		end)
	end
end

function InputController:_bindLook()
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.Touch and not processed then
			self.lookTouches[input] = true
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			self.lookTouches[input] = nil
		elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
			self.gamepadLook = Vector2.zero
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		local inputType = input.UserInputType
		if inputType == Enum.UserInputType.MouseMovement then
			self.mouseDelta += Vector2.new(input.Delta.X, input.Delta.Y)
		elseif inputType == Enum.UserInputType.Touch then
			if self.lookTouches[input] then
				self.touchDelta += Vector2.new(input.Delta.X, input.Delta.Y)
			end
		elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
			local stick = Vector2.new(input.Position.X, -input.Position.Y)
			if stick.Magnitude < Config.Camera.GamepadDeadzone then
				stick = Vector2.zero
			end
			self.gamepadLook = stick
		end
	end)
end

-- Returns true (once) if the action was pressed within `buffer` seconds.
function InputController:Consume(actionName: string, buffer: number): boolean
	if self:_canAct() and os.clock() - self.pressedAt[actionName] <= buffer then
		self.pressedAt[actionName] = -math.huge
		return true
	end
	return false
end

function InputController:IsBuffered(actionName: string, buffer: number): boolean
	return self:_canAct() and os.clock() - self.pressedAt[actionName] <= buffer
end

function InputController:IsSprinting(): boolean
	return self:_canAct() and (self.sprintHeld or self.sprintToggled)
end

function InputController:CancelSprintToggle()
	self.sprintToggled = false
end

function InputController:GetMoveVector(): Vector3
	if not self:_canAct() then
		return Vector3.zero
	end
	if self.moveAction then
		local state = self.moveAction:GetState() :: Vector2
		local v = Vector3.new(state.X, 0, -state.Y)
		return if v.Magnitude > 1 then v.Unit else v
	elseif self.controls then
		return self.controls:GetMoveVector()
	end
	return rawMoveVector()
end

-- Returns accumulated mouse delta, touch delta (pixels) and the current gamepad stick.
function InputController:ConsumeLook(): (Vector2, Vector2, Vector2)
	local mouse, touch = self.mouseDelta, self.touchDelta
	self.mouseDelta = Vector2.zero
	self.touchDelta = Vector2.zero
	if not self.enabled then
		return Vector2.zero, Vector2.zero, Vector2.zero
	end
	return mouse, touch, self.gamepadLook
end

-- Disabled while menus are open: removes the mobile action buttons and pauses the
-- default character controls so the character can't walk or jump behind the menu.
function InputController:SetEnabled(enabled: boolean)
	if self.enabled == enabled then
		return
	end
	self.enabled = enabled
	if enabled then
		self:_bindContextActions()
	else
		self.sprintHeld = false
		self.sprintToggled = false
		self:_unbindContextActions()
	end
	self:_updateMoveContext()
end

-- The default character controls (PlayerModule) move and jump the Humanoid on
-- their own, so they're switched off whenever actions aren't allowed.
function InputController:_updateMoveContext()
	if self.moveAction then
		pcall(function()
			(self.moveAction.Parent :: InputContext).Enabled = self:_canAct()
		end)
	end
end

return InputController
