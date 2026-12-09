--[[
	MenuScene
	The menu backdrop: your own avatar on a lit neon platform in the plaza
	(Workspace.MenuScene), playing its idle animation. A long-lens camera frames
	it on the right of the screen (the menu sidebar sits on the left) and sways
	slowly; depth of field softens the plaza behind it. Drag on the open part of
	the screen to turn the avatar.

	Everything here is client-only. Lighting effects the scene changes are put
	back exactly as they were when the menu closes.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")

local CYAN = Color3.fromRGB(0, 210, 255)
local ORANGE = Color3.fromRGB(255, 80, 40)

local STAGE_OFFSET = Vector3.new(0, 0, 40) -- platform position from the plaza's spire
-- the plaza's spire, on the plaza's surface; used until (or if) the plaza has
-- streamed in on this client
local FALLBACK_CENTER = Vector3.new(-400, 0.7, 0)
local PLATFORM_HEIGHT = 1.2
local PLATFORM_SIZE = 9
-- camera, relative to the platform: a long lens from in front, aimed left of the
-- avatar so it sits in the right part of the frame
local CAMERA_OFFSET = Vector3.new(3, 4.6, 22)
local AIM_OFFSET = Vector3.new(-5.8, 3.3, 0)
local FOV = 38
local SWAY = 0.05 -- radians the camera drifts around the avatar
local FACING = math.rad(-18) -- avatar turned slightly toward the open side
local DRAG_SPEED = 0.012 -- radians of turn per pixel dragged
local FADE = 0.6

local MenuScene = {}
MenuScene.__index = MenuScene

function MenuScene.new()
	local self = setmetatable({}, MenuScene)
	self.running = false
	self.time = 0
	self.yaw = 0
	self.connections = {}
	self.saved = {}
	return self
end

local function part(props): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		p[key] = value
	end
	return p
end

-- Flat disc lying on the ground (cylinders run along X, so stand it up).
local function disc(name: string, diameter: number, height: number, y: number, color: Color3, material: Enum.Material, parent: Instance)
	return part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material,
		Parent = parent,
	})
end

-- Platform, ring lights and stage lighting, built around the origin and moved
-- into place afterwards.
function MenuScene:_buildStage(): Model
	local stage = Instance.new("Model")
	stage.Name = "Stage"
	disc("Base", PLATFORM_SIZE + 1.2, 0.3, 0.15, Color3.fromRGB(10, 14, 26), Enum.Material.SmoothPlastic, stage)
	disc("BaseGlow", PLATFORM_SIZE + 1.5, 0.08, 0.04, ORANGE, Enum.Material.Neon, stage).Transparency = 0.35
	disc("Platform", PLATFORM_SIZE, PLATFORM_HEIGHT, PLATFORM_HEIGHT / 2, Color3.fromRGB(16, 22, 40), Enum.Material.SmoothPlastic, stage)
	disc("Rim", PLATFORM_SIZE + 0.15, 0.12, PLATFORM_HEIGHT - 0.02, CYAN, Enum.Material.Neon, stage)
	disc("Top", PLATFORM_SIZE - 0.5, 0.06, PLATFORM_HEIGHT + 0.03, Color3.fromRGB(20, 28, 50), Enum.Material.SmoothPlastic, stage)
	disc("InnerRing", PLATFORM_SIZE - 2.2, 0.03, PLATFORM_HEIGHT + 0.06, CYAN, Enum.Material.Neon, stage).Transparency = 0.6
	disc("InnerTop", PLATFORM_SIZE - 2.5, 0.03, PLATFORM_HEIGHT + 0.08, Color3.fromRGB(20, 28, 50), Enum.Material.SmoothPlastic, stage)

	-- key light from above-front, cool fill from the rim, warm back light
	local key = part({ Name = "KeyLight", Size = Vector3.one, Transparency = 1, CFrame = CFrame.lookAt(Vector3.new(3, 14, 8), Vector3.new(0, 3, 0)), Parent = stage })
	local spot = Instance.new("SpotLight")
	spot.Brightness = 10
	spot.Range = 30
	spot.Angle = 40
	spot.Color = Color3.fromRGB(225, 240, 255)
	spot.Face = Enum.NormalId.Front
	spot.Shadows = true
	spot.Parent = key
	local fill = Instance.new("PointLight")
	fill.Color = CYAN
	fill.Brightness = 1.6
	fill.Range = 10
	fill.Parent = stage:FindFirstChild("Rim")
	-- soft front fill so the avatar's face isn't lost in the dark
	local front = part({ Name = "FrontLight", Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(1, 4, 9), Parent = stage })
	local soft = Instance.new("PointLight")
	soft.Color = Color3.fromRGB(210, 225, 255)
	soft.Brightness = 2.5
	soft.Range = 16
	soft.Parent = front
	local back = part({ Name = "BackLight", Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(-1.5, 5, -4.5), Parent = stage })
	local rim = Instance.new("PointLight")
	rim.Color = ORANGE
	rim.Brightness = 2.2
	rim.Range = 9
	rim.Parent = back

	-- pivot at the origin, unrotated (the discs themselves are turned on their side)
	stage.WorldPivot = CFrame.identity
	return stage
end

-- A copy of the local player's character, scripts removed, or the bundled
-- runner rig if the character isn't available. Returns the model and the idle
-- animation to play on it.
local function buildAvatar(): (Model?, Animation?)
	local localPlayer = Players.LocalPlayer
	local character = localPlayer.Character
	if not character then
		local added = localPlayer.CharacterAdded:Wait()
		character = added
	end
	character:WaitForChild("HumanoidRootPart", 5)
	local animate = character:FindFirstChild("Animate")
	local idleFolder = animate and animate:FindFirstChild("idle")
	local idle = idleFolder and idleFolder:FindFirstChildOfClass("Animation")

	local wasArchivable = character.Archivable
	character.Archivable = true
	local ok, copy = pcall(character.Clone, character)
	character.Archivable = wasArchivable
	if not ok or not copy then
		local rigs = GraviTag:FindFirstChild("MenuRigs")
		local fallback = rigs and rigs:FindFirstChild("Runner")
		copy = fallback and fallback:Clone()
	end
	if not copy then
		return nil, nil
	end
	copy.Name = "ShowcaseAvatar"
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("Sound") or descendant:IsA("ForceField") or descendant:IsA("Highlight") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = 0
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.Anchored = false
		elseif descendant:IsA("Decal") then
			descendant.LocalTransparencyModifier = 0
		end
	end
	local humanoid = copy:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.WalkSpeed = 0
	end
	local root = copy:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = true
	end
	return copy, idle
end

function MenuScene:_saveAndSet(instance: Instance, props)
	local saved = self.saved[instance] or {}
	for key, value in props do
		if saved[key] == nil then
			saved[key] = (instance :: any)[key]
		end
		(instance :: any)[key] = value
	end
	self.saved[instance] = saved
end

function MenuScene:_restoreLighting()
	for instance, props in self.saved do
		if instance.Parent then
			for key, value in props do
				(instance :: any)[key] = value
			end
		end
	end
	self.saved = {}
end

function MenuScene:Start()
	if self.running then
		return
	end
	self.running = true
	self.time = 0
	self.yaw = 0

	local scene = Workspace:FindFirstChild("MenuScene")
	local spire = scene and scene:FindFirstChild("Spire")
	local plaza = scene and scene:FindFirstChild("Plaza")
	local ground = if plaza then plaza.Position.Y + plaza.Size.X / 2 else FALLBACK_CENTER.Y
	local center = if spire then Vector3.new(spire.Position.X, ground, spire.Position.Z) else FALLBACK_CENTER
	self.stagePosition = center + STAGE_OFFSET

	self.folder = Instance.new("Folder")
	self.folder.Name = "GT_MenuActors"
	self.folder.Parent = Workspace
	local stage = self:_buildStage()
	stage:PivotTo(CFrame.new(self.stagePosition))
	stage.Parent = self.folder

	task.spawn(function()
		local avatar, idle = buildAvatar()
		if not avatar or not self.running or not self.folder then
			if avatar then
				avatar:Destroy()
			end
			return
		end
		local humanoid = avatar:FindFirstChildOfClass("Humanoid")
		local root = avatar:FindFirstChild("HumanoidRootPart") :: BasePart
		self.avatarHeight = (if humanoid then humanoid.HipHeight else 2) + root.Size.Y / 2
		self.avatar = avatar
		self:_placeAvatar()
		avatar.Parent = self.folder
		if idle and humanoid then
			local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
			local ok, track = pcall(animator.LoadAnimation, animator, idle)
			if ok and track then
				track.Looped = true
				track:Play(0)
			end
		end
	end)

	-- soft background, a little extra glow on the neon, gentle grade
	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if not dof then
		dof = Instance.new("DepthOfFieldEffect")
		dof.Name = "GT_MenuFocus"
		dof.Enabled = false
		dof.Parent = Lighting
		self.createdDof = dof
	end
	self:_saveAndSet(dof, {
		Enabled = true,
		FocusDistance = CAMERA_OFFSET.Magnitude,
		InFocusRadius = 5,
		NearIntensity = 0,
		FarIntensity = 0,
	})
	TweenService:Create(dof, TweenInfo.new(FADE), { FarIntensity = 0.55 }):Play()
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		self:_saveAndSet(bloom, { Intensity = 1, Size = 32, Threshold = 1.1 })
	end
	-- the plaza's big floor ring cuts right behind the avatar; dim it while we're
	-- here (it may still be streaming in)
	task.spawn(function()
		local menuScene = Workspace:WaitForChild("MenuScene", 10)
		local ring = menuScene and menuScene:WaitForChild("PathRing", 10)
		if ring and self.running then
			self:_saveAndSet(ring, { Transparency = 0.75 })
		end
	end)
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "GT_MenuGrade"
	grade.Contrast = 0.08
	grade.Saturation = 0.05
	grade.TintColor = Color3.fromRGB(235, 242, 255)
	grade.Parent = Lighting
	self.grade = grade

	-- drag on empty space (not on the menu) to turn the avatar
	table.insert(self.connections, UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			self.dragging = input
		end
	end))
	table.insert(self.connections, UserInputService.InputEnded:Connect(function(input)
		if input == self.dragging or input.UserInputType == Enum.UserInputType.MouseButton1 then
			self.dragging = nil
		end
	end))
	table.insert(self.connections, UserInputService.InputChanged:Connect(function(input)
		if not self.dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input == self.dragging then
			self.yaw += input.Delta.X * DRAG_SPEED
		end
	end))

	RunService:BindToRenderStep("GraviTagMenuScene", Enum.RenderPriority.Camera.Value + 5, function(dt)
		self:_update(dt)
	end)
end

function MenuScene:_placeAvatar()
	if not self.avatar then
		return
	end
	local feet = self.stagePosition + Vector3.new(0, PLATFORM_HEIGHT + 0.1, 0)
	local toCamera = Vector3.new(CAMERA_OFFSET.X, 0, CAMERA_OFFSET.Z).Unit
	local facing = CFrame.lookAt(Vector3.zero, toCamera) * CFrame.Angles(0, FACING + self.yaw, 0)
	self.avatar:PivotTo(CFrame.new(feet + Vector3.new(0, self.avatarHeight, 0)) * facing.Rotation)
end

function MenuScene:_update(dt: number)
	self.time += dt
	self:_placeAvatar()

	-- slow drift around the platform and a slight rise and fall
	local sway = math.sin(self.time * 0.22) * SWAY
	local offset = CFrame.Angles(0, sway, 0) * CAMERA_OFFSET + Vector3.new(0, math.sin(self.time * 0.31) * 0.25, 0)
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(self.stagePosition + offset, self.stagePosition + AIM_OFFSET)
	camera.FieldOfView = FOV
end

function MenuScene:Stop()
	if not self.running then
		return
	end
	self.running = false
	self.dragging = nil
	RunService:UnbindFromRenderStep("GraviTagMenuScene")
	for _, connection in self.connections do
		connection:Disconnect()
	end
	self.connections = {}
	if self.folder then
		self.folder:Destroy()
		self.folder = nil
	end
	self.avatar = nil
	if self.grade then
		self.grade:Destroy()
		self.grade = nil
	end
	self:_restoreLighting()
	if self.createdDof then
		self.createdDof:Destroy()
		self.createdDof = nil
	end
end

return MenuScene
