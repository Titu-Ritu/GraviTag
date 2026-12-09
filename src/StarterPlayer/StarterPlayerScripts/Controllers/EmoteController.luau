--[[
	EmoteController
	Plays emotes (EmoteAnimations) on characters by writing their R15 joint
	Transforms each frame, after the default animations have run. Works with both
	joint types Roblox rigs use: Motor6D and the newer AnimationConstraint.

	  * B (keyboard), D-pad up (gamepad) or the EMOTE touch button plays your
	    equipped emote: in the lobby, in practice, or once a round is over - not
	    during a live round, and only while standing still on the ground or on a
	    wall / ceiling you're attached to (the pose follows your body, whichever
	    way is up).
	  * While yours plays, ctx.emote tells the camera to pull back to third person
	    (CameraController) and back in again. You can still look around: the
	    camera orbits you while your body keeps facing the way it was when the
	    emote started.
	  * Moving cancels it: walking, jumping, sliding or a gravity attach/release
	    (anything that moves you or changes your movement state) stops the emote
	    and the camera eases back into first person.
	  * The server relays your emote (and an early stop); other players' emotes
	    arrive here and play on their characters the same way.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local EmoteAnimations = require(GraviTag.Shared.EmoteAnimations)

local emoteRemote: RemoteEvent = GraviTag:WaitForChild("Remotes"):WaitForChild("Emote")

local MAX_START_SPEED = 6 -- studs/s; you have to (nearly) stand still to emote
local CANCEL_MOVE_INPUT = 0.1 -- move-stick / WASD magnitude that counts as "trying to move"

-- R15 joint name -> the part that holds that Motor6D
local JOINT_PARTS = {
	Root = "LowerTorso",
	Waist = "UpperTorso",
	Neck = "Head",
	LeftShoulder = "LeftUpperArm",
	RightShoulder = "RightUpperArm",
	LeftElbow = "LeftLowerArm",
	RightElbow = "RightLowerArm",
	LeftWrist = "LeftHand",
	RightWrist = "RightHand",
	LeftHip = "LeftUpperLeg",
	RightHip = "RightUpperLeg",
	LeftKnee = "LeftLowerLeg",
	RightKnee = "RightLowerLeg",
}

local EmoteController = {}
EmoteController.__index = EmoteController

-- [jointName] = Motor6D or AnimationConstraint (both expose .Transform)
local function findJoints(character: Model): { [string]: Instance }
	local joints = {}
	for jointName, partName in JOINT_PARTS do
		local part = character:FindFirstChild(partName)
		local joint = part and part:FindFirstChild(jointName)
		if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
			joints[jointName] = joint
		end
	end
	return joints
end

function EmoteController.new(ctx, profile)
	local self = setmetatable({}, EmoteController)
	self.ctx = ctx
	self.profile = profile
	self.playing = {} -- [character] = { id, start, joints }
	return self
end

function EmoteController:Start()
	ContextActionService:BindAction("GT_Emote", function(_, state)
		if state == Enum.UserInputState.Begin then
			self:TryEmote()
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.B, Enum.KeyCode.DPadUp)
	ContextActionService:SetTitle("GT_Emote", "EMOTE")
	ContextActionService:SetPosition("GT_Emote", UDim2.new(1, -95, 0, 20))

	emoteRemote.OnClientEvent:Connect(function(player, emoteId)
		if typeof(player) == "Instance" and player:IsA("Player") and player ~= self.ctx.player and player.Character then
			if emoteId == false then
				self:_stop(player.Character) -- they moved and cancelled it
			else
				self:_play(player.Character, emoteId)
			end
		end
	end)

	-- after the Animator has posed everyone this frame, override the emoting joints
	RunService.PreSimulation:Connect(function()
		self:_step()
	end)
end

function EmoteController:_canEmote(): (boolean, string?)
	local ctx = self.ctx
	local player = ctx.player
	if ctx.menuOpen or ctx.uiCaptured or ctx.emote then
		return false, nil
	end
	if player:GetAttribute("InMatch") == true
		and player:GetAttribute("MatchMode") ~= "Practice"
		and player:GetAttribute("RoundOver") ~= true then
		return false, "Emotes are for the lobby and after the round"
	end
	local root = ctx.root
	local grounded = ctx.state == "Ground" or ctx.state == "Gravity" -- floor, wall or ceiling
	if not root or not grounded or root.AssemblyLinearVelocity.Magnitude > MAX_START_SPEED then
		return false, "Stand still to emote"
	end
	return true, nil
end

function EmoteController:TryEmote()
	local ctx = self.ctx
	local emoteId = ctx.player:GetAttribute("Equipped_Emotes")
	local emote = emoteId and EmoteAnimations.get(emoteId)
	local character = ctx.player.Character
	if not emote or not character then
		return
	end
	local ok, reason = self:_canEmote()
	if not ok then
		if reason then
			self.profile.Notified:Fire(reason, "warning")
		end
		return
	end

	-- input stays on: moving is how you cancel (see _step)
	ctx.emote = { id = emoteId, start = os.clock(), duration = emote.duration, state = ctx.state }
	self:_play(character, emoteId)
	emoteRemote:FireServer(emoteId)
end

function EmoteController:_play(character: Model, emoteId: string)
	if not EmoteAnimations.get(emoteId) then
		return
	end
	self.playing[character] = { id = emoteId, start = os.clock(), joints = findJoints(character) }
end

function EmoteController:_finishLocal()
	self.ctx.emote = nil
end

-- Ends a character's emote early and hands the joints back to the Animator.
function EmoteController:_stop(character: Model)
	local state = self.playing[character]
	if not state then
		return
	end
	self.playing[character] = nil
	for _, joint in state.joints do
		joint.Transform = CFrame.identity
	end
end

-- True once you try to move: move input, or your movement state changed
-- (jumped, slid, attached to / released a surface).
function EmoteController:_wantsToMove(): boolean
	local ctx = self.ctx
	return ctx.input:GetMoveVector().Magnitude > CANCEL_MOVE_INPUT or ctx.state ~= ctx.emote.state
end

function EmoteController:_step()
	local now = os.clock()
	local localCharacter = self.ctx.player.Character
	if self.ctx.emote and localCharacter and self.playing[localCharacter] and self:_wantsToMove() then
		self:_stop(localCharacter)
		self:_finishLocal()
		emoteRemote:FireServer(false)
	end
	for character, state in self.playing do
		local emote = EmoteAnimations.get(state.id)
		local t = now - state.start
		if t >= emote.duration or not character.Parent then
			self.playing[character] = nil
			for _, joint in state.joints do
				joint.Transform = CFrame.identity -- the Animator takes back over next frame
			end
			if character == localCharacter then
				self:_finishLocal()
			end
			continue
		end
		for jointName, transform in EmoteAnimations.pose(state.id, t) do
			local joint = state.joints[jointName]
			if joint then
				joint.Transform = transform
			end
		end
	end
	-- respawned mid-emote: the old character is gone, give control back
	if self.ctx.emote and (not localCharacter or not self.playing[localCharacter]) then
		self:_finishLocal()
	end
end

return EmoteController
