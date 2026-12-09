--[[
	GraviTagClient
	Client entry point. Builds the shared movement context and wires the
	controllers together. Each controller lives in ./Controllers.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Config = require(GraviTag.Config.MovementConfig)
local Signal = require(GraviTag.Shared.Signal)

local Controllers = script.Parent:WaitForChild("Controllers")
local Settings = require(Controllers:WaitForChild("Settings"))
local InputController = require(Controllers:WaitForChild("InputController"))
local Stamina = require(Controllers:WaitForChild("Stamina"))
local MovementController = require(Controllers:WaitForChild("MovementController"))
local CameraController = require(Controllers:WaitForChild("CameraController"))
local EffectsController = require(Controllers:WaitForChild("EffectsController"))
local HUDController = require(Controllers:WaitForChild("HUDController"))
local ProfileClient = require(Controllers:WaitForChild("ProfileClient"))
local TrailFX = require(Controllers:WaitForChild("TrailFX"))
local EmoteController = require(Controllers:WaitForChild("EmoteController"))
local MenuController = require(Controllers:WaitForChild("UI"):WaitForChild("MenuController"))
local MatchUI = require(Controllers:WaitForChild("UI"):WaitForChild("MatchUI"))

local ctx = {
	player = player,
	uiCaptured = false, -- menus set this to free the mouse
	cameraOverride = false, -- the menu scene owns the camera while true
	menuOpen = false,
	events = {
		StateChanged = Signal.new(), -- (newState, oldState)
		Landed = Signal.new(), -- (impact 0..1)
		WallJump = Signal.new(), -- (wallNormal)
		GravityShift = Signal.new(), -- (position, normal, attached)
		GravityFailed = Signal.new(), -- (reason)
		SurfaceChanged = Signal.new(), -- (position, normal) while attached
		Teleported = Signal.new(), -- (delta) body moved by an edge wrap
	},
}
ctx.settings = Settings.new(player)
ctx.input = InputController.new()
ctx.stamina = Stamina.new(Config.Stamina)

local movement = MovementController.new(ctx)
local camera = CameraController.new(ctx)
local effects = EffectsController.new(ctx)
local hud = HUDController.new(ctx)
local profile = ProfileClient.new()
local menu = MenuController.new(ctx, profile)
local match = MatchUI.new(ctx, profile, menu)
local emotes = EmoteController.new(ctx, profile)

local function onCharacterAdded(character: Model)
	movement:BindCharacter(character)
	camera:BindCharacter(character)
	effects:BindCharacter(character)
end

player.CharacterAdded:Connect(onCharacterAdded)
if player.Character then
	task.spawn(onCharacterAdded, player.Character)
end

camera:Start()
movement:Start()
TrailFX.Start()
profile:Start()
task.spawn(function()
	hud:Start()
end)
menu:Start() -- opens the intro menu
match:Start()
emotes:Start()
