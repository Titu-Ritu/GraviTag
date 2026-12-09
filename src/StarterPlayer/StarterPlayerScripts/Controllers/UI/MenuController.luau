--[[
	MenuController
	The intro / main menu: a dark sidebar on the left (logo, PLAY, Inventory /
	Shop / Progress, player card) over the avatar showcase (MenuScene) on the
	right. Sub-screens darken the whole screen instead. Owns screen switching, toasts, the confirm
	dialog, and the in-match LEAVE MATCH button.

	While the menu is open, movement input is disabled, the mouse is free and the
	gameplay camera is overridden by the MenuScene.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UIKit = require(script.Parent.UIKit)
local Progression = require(game:GetService("ReplicatedStorage"):WaitForChild("GraviTag").Config.ProgressionConfig)
local MenuScene = require(script.Parent.MenuScene)
local PlayUI = require(script.Parent.PlayUI)
local ShopUI = require(script.Parent.ShopUI)
local InventoryUI = require(script.Parent.InventoryUI)
local ProgressUI = require(script.Parent.ProgressUI)

local C = UIKit.Colors
local player = Players.LocalPlayer

local DESIGN_SIZE = Vector2.new(1280, 720)
local SIDEBAR_WIDTH = 432 -- design pixels from the canvas's left edge to the sidebar's edge

local TOAST_COLORS = {
	success = C.Success,
	error = C.Danger,
	warning = C.Gold,
	info = C.Cyan,
}

local MenuController = {}
MenuController.__index = MenuController

function MenuController.new(ctx, profile)
	local self = setmetatable({}, MenuController)
	self.ctx = ctx
	self.profile = profile
	self.isOpen = false
	self.current = nil
	self.screens = {}
	self.scene = MenuScene.new()
	return self
end

-- Build -----------------------------------------------------------------------------

function MenuController:Start()
	local gui = UIKit.new("ScreenGui", {
		Name = "GraviTagMenu",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 20,
		Parent = player:WaitForChild("PlayerGui"),
	})
	self.gui = gui

	-- behind the UI: a full-screen shade for sub-screens, and the main screen's
	-- sidebar (edge to edge on any aspect ratio; its width follows the UI scale)
	self.backdrop = UIKit.new("CanvasGroup", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	self.shade = UIKit.new("Frame", {
		Name = "Shade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Background,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = self.backdrop,
	}, {
		UIKit.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.08),
				NumberSequenceKeypoint.new(0.6, 0.2),
				NumberSequenceKeypoint.new(1, 0.3),
			}),
		}),
	})
	self.sidebar = UIKit.new("Frame", {
		Name = "Sidebar",
		Size = UDim2.new(0, 420, 1, 0),
		BackgroundColor3 = C.Background,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Parent = self.backdrop,
	}, {
		-- subtle vertical sheen so the panel isn't flat
		UIKit.new("UIGradient", {
			Color = ColorSequence.new(Color3.fromRGB(205, 220, 245), Color3.new(1, 1, 1)),
			Rotation = 90,
		}),
		UIKit.new("Frame", {
			Name = "Edge",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.new(0, 1, 1, 0),
			BackgroundColor3 = C.Text,
			BackgroundTransparency = 0.9,
			BorderSizePixel = 0,
		}),
	})
	-- soft falloff past the sidebar edge into the scene
	UIKit.new("Frame", {
		Name = "Falloff",
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 160, 1, 0),
		BackgroundColor3 = C.Background,
		BorderSizePixel = 0,
		Parent = self.sidebar,
	}, {
		UIKit.new("UIGradient", {
			Transparency = NumberSequence.new(0.55, 1),
		}),
	})

	-- 1280x720 design canvas, scaled to fit any screen
	self.root = UIKit.new("CanvasGroup", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(DESIGN_SIZE.X, DESIGN_SIZE.Y),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	self.uiScale = UIKit.new("UIScale", { Parent = self.root })
	self.screenHost = UIKit.new("Frame", {
		Name = "Screens",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = self.root,
	})

	self:_buildTopBar()
	self:_buildMainScreen()
	self.screens.Play = PlayUI.new(self, self.screenHost).screen
	self.screens.Shop = ShopUI.new(self, self.screenHost).screen
	self.screens.Inventory = InventoryUI.new(self, self.screenHost).screen
	self.screens.Progress = ProgressUI.new(self, self.screenHost).screen
	self:_buildNav()
	self:_buildInGameBar()
	self:_buildToasts()
	self:_buildConfirm()

	local function rescale()
		local viewport = Workspace.CurrentCamera.ViewportSize
		local scale = math.min(viewport.X / DESIGN_SIZE.X, viewport.Y / DESIGN_SIZE.Y)
		self.uiScale.Scale = math.clamp(scale, 0.4, 2)
		self.smallScale.Scale = math.clamp(scale, 0.7, 1.4)
		-- the sidebar reaches the screen's left edge and ends just past the menu column
		local margin = (viewport.X - DESIGN_SIZE.X * self.uiScale.Scale) / 2
		self.sidebar.Size = UDim2.new(0, margin + SIDEBAR_WIDTH * self.uiScale.Scale, 1, 0)
	end
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	self.profile.Changed:Connect(function(data)
		self.coinLabel.Text = UIKit.formatNumber(data.coins)
		local rank = Progression.rankFor(data.level)
		self.levelLabel.Text = ('LV %d  <font color="#%s">%s</font>'):format(data.level, rank.color:ToHex(), string.upper(rank.name))
		local need = Progression.xpToNext(data.level)
		local fraction = if data.level >= Progression.MaxLevel then 1 else math.clamp((data.xp or 0) / need, 0, 1)
		UIKit.tween(self.xpFill, 0.4, { Size = UDim2.fromScale(fraction, 1) })
		-- player card on the main screen
		self.cardLevel.Text = ('LV %d  <font color="#%s">%s</font>'):format(data.level, rank.color:ToHex(), string.upper(rank.name))
		self.cardXP.Text = if data.level >= Progression.MaxLevel
			then "MAX"
			else ("%s / %s XP"):format(UIKit.formatNumber(data.xp or 0), UIKit.formatNumber(need))
		UIKit.tween(self.cardXPFill, 0.4, { Size = UDim2.fromScale(fraction, 1), BackgroundColor3 = rank.color })
	end)
	self.profile.Notified:Connect(function(message, kind)
		self:Toast(message, kind)
	end)

	self:Open("Main")
end

local function pill(parent: Instance, order: number, width: number?, className: string?)
	return UIKit.new(className or "Frame", {
		Size = UDim2.fromOffset(width or 0, 44),
		AutomaticSize = if width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.1,
		LayoutOrder = order,
		Parent = parent,
	}, {
		UIKit.corner(22),
		UIKit.hairline(),
		UIKit.padding(14, 0),
		UIKit.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

function MenuController:_buildTopBar()
	local bar = UIKit.new("Frame", {
		Name = "TopBar",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -56, 0, 36),
		Size = UDim2.fromOffset(600, 44),
		BackgroundTransparency = 1,
		Parent = self.root,
	}, {
		UIKit.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	-- the level pill is a button: it opens the progression timeline
	local level = pill(bar, 1, nil, "TextButton")
	level.Name = "Level"
	self.levelPill = level -- hidden on the main screen, where the player card shows it
	level.Text = ""
	level.AutoButtonColor = false
	level.Activated:Connect(function()
		self:Show("Progress")
	end)
	local levelStroke = level:FindFirstChildOfClass("UIStroke")
	level.MouseEnter:Connect(function()
		UIKit.tween(levelStroke, 0.15, { Color = C.Cyan, Transparency = 0.2 })
	end)
	level.MouseLeave:Connect(function()
		UIKit.tween(levelStroke, 0.15, { Color = C.Text, Transparency = UIKit.HAIRLINE })
	end)
	self.levelLabel = UIKit.label({
		RichText = true,
		Text = "LV 1",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 17,
		TextColor3 = C.Cyan,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 24),
		LayoutOrder = 1,
		Parent = level,
	})
	-- slim XP bar: progress into the current level
	local track = UIKit.new("Frame", {
		Name = "XP",
		Size = UDim2.fromOffset(64, 6),
		BackgroundColor3 = C.Background,
		LayoutOrder = 2,
		Parent = level,
	}, { UIKit.corner(3) })
	self.xpFill = UIKit.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = C.Cyan,
		Parent = track,
	}, { UIKit.corner(3) })

	local coins = pill(bar, 2)
	UIKit.coinIcon(24).Parent = coins
	self.coinLabel = UIKit.label({
		Text = "...",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 18,
		TextColor3 = C.Gold,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 24),
		LayoutOrder = 2,
		Parent = coins,
	})
end

local MAIN_X = 56 -- left edge of the sidebar's content column
local MAIN_WIDTH = 320

-- Sidebar nav entry: title, one-line description and a chevron on a clear
-- background. Hover fills it in, lights a thin cyan accent on the left and
-- nudges the chevron. Returns the TextButton.
local function menuRow(parent: Instance, name: string, title: string, description: string, y: number)
	local row = UIKit.new("TextButton", {
		Name = name,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(MAIN_WIDTH, 56),
		Position = UDim2.fromOffset(MAIN_X, y),
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = 1,
		Parent = parent,
	}, { UIKit.corner(10) })
	local stroke = UIKit.stroke(C.Text, 1, 1)
	stroke.Parent = row
	local accent = UIKit.new("Frame", {
		Name = "Accent",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(3, 0),
		BackgroundColor3 = C.Cyan,
		BorderSizePixel = 0,
		Parent = row,
	}, { UIKit.corner(2) })
	UIKit.label({
		Text = title,
		FontFace = UIKit.Fonts.Bold,
		TextSize = 17,
		Size = UDim2.fromOffset(240, 22),
		Position = UDim2.fromOffset(18, 9),
		Parent = row,
	})
	UIKit.label({
		Text = description,
		FontFace = UIKit.Fonts.Medium,
		TextSize = 12,
		TextColor3 = C.Muted,
		Size = UDim2.fromOffset(240, 16),
		Position = UDim2.fromOffset(18, 31),
		Parent = row,
	})
	local chevron = UIKit.label({
		Text = ">",
		FontFace = UIKit.Fonts.Bold,
		TextSize = 16,
		TextColor3 = C.Muted,
		TextTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(20, 56),
		Position = UDim2.new(1, -40, 0, 0),
		Parent = row,
	})

	local function setHover(on: boolean)
		UIKit.tween(row, 0.18, { BackgroundTransparency = if on then 0.35 else 1 })
		UIKit.tween(stroke, 0.18, { Transparency = if on then 0.85 else 1 })
		UIKit.tween(accent, 0.18, { Size = UDim2.fromOffset(3, if on then 26 else 0) })
		UIKit.tween(chevron, 0.18, {
			Position = UDim2.new(1, if on then -34 else -40, 0, 0),
			TextColor3 = if on then C.Cyan else C.Muted,
			TextTransparency = if on then 0 else 0.4,
		})
	end
	row.MouseEnter:Connect(function()
		setHover(true)
	end)
	row.MouseLeave:Connect(function()
		setHover(false)
	end)
	row.SelectionGained:Connect(function()
		setHover(true)
	end)
	row.SelectionLost:Connect(function()
		setHover(false)
	end)
	return row
end

function MenuController:_buildMainScreen()
	local screen = UIKit.screen("Main", self.screenHost)
	self.screens.Main = screen

	-- logo and season tag
	UIKit.label({
		Name = "Title",
		RichText = true,
		Text = 'GRAVI<font color="#FF5028">TAG</font>',
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 56,
		TextColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(MAIN_WIDTH + 20, 60),
		Position = UDim2.fromOffset(MAIN_X - 3, 52),
		Parent = screen,
	})
	UIKit.new("Frame", {
		Name = "Season",
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = UDim2.fromOffset(MAIN_X, 116),
		BackgroundColor3 = C.Cyan,
		BackgroundTransparency = 0.85,
		Parent = screen,
	}, {
		UIKit.corner(6),
		UIKit.padding(9, 0),
		UIKit.label({
			Text = "SEASON 1  ·  ZERO GRAVITY",
			TextSize = 11,
			TextColor3 = C.Cyan,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})

	-- primary action
	local play = UIKit.button({
		name = "Play",
		text = "",
		size = UDim2.fromOffset(MAIN_WIDTH, 68),
		position = UDim2.fromOffset(MAIN_X, 196),
		color = C.Cyan,
		strokeColor = Color3.fromRGB(150, 240, 255),
		radius = 10,
		parent = screen,
	})
	UIKit.new("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 225, 235)),
		Rotation = 90,
		Parent = play,
	})
	UIKit.label({
		Text = "PLAY",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 28,
		TextColor3 = C.Background,
		Size = UDim2.fromOffset(200, 68),
		Position = UDim2.fromOffset(24, 0),
		Parent = play,
	})
	UIKit.label({
		Text = "CLASSIC TAG  ·  PRACTICE   >",
		FontFace = UIKit.Fonts.Bold,
		TextSize = 11,
		TextColor3 = C.Background,
		TextTransparency = 0.35,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(200, 68),
		Position = UDim2.new(1, -220, 0, 0),
		Parent = play,
	})

	-- nav
	UIKit.new("Frame", {
		Name = "Divider",
		Size = UDim2.fromOffset(MAIN_WIDTH, 1),
		Position = UDim2.fromOffset(MAIN_X, 286),
		BackgroundColor3 = C.Text,
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		Parent = screen,
	})
	local inventory = menuRow(screen, "Inventory", "Inventory", "Trails, effects, emotes and titles", 300)
	local shop = menuRow(screen, "Shop", "Shop", "New cosmetics and passes", 360)
	local progress = menuRow(screen, "Progress", "Progress", "Levels, ranks and rewards", 420)

	UIKit.onClick(play, function()
		self:Show("Play")
	end)
	UIKit.onClick(inventory, function()
		self:Show("Inventory")
	end)
	UIKit.onClick(shop, function()
		self:Show("Shop")
	end)
	UIKit.onClick(progress, function()
		self:Show("Progress")
	end)

	self:_buildPlayerCard(screen)

	UIKit.label({
		Name = "Build",
		Text = "PRE-ALPHA BUILD",
		TextColor3 = C.Muted,
		TextTransparency = 0.4,
		TextSize = 10,
		Size = UDim2.fromOffset(300, 14),
		Position = UDim2.fromOffset(MAIN_X, 680),
		Parent = screen,
	})
	UIKit.label({
		Name = "RotateHint",
		Text = "DRAG TO ROTATE",
		TextColor3 = C.Muted,
		TextTransparency = 0.5,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(300, 14),
		Position = UDim2.new(1, -356, 0, 680),
		Parent = screen,
	})
end

-- Bottom of the sidebar: headshot, name, level / rank and XP. Opens Progress.
function MenuController:_buildPlayerCard(screen: Instance)
	local card = UIKit.new("TextButton", {
		Name = "PlayerCard",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(MAIN_WIDTH, 84),
		Position = UDim2.fromOffset(MAIN_X, 580),
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = 0.45,
		Parent = screen,
	}, { UIKit.corner(12) })
	local stroke = UIKit.hairline()
	stroke.Parent = card
	card.MouseEnter:Connect(function()
		UIKit.tween(card, 0.18, { BackgroundTransparency = 0.25 })
		UIKit.tween(stroke, 0.18, { Transparency = 0.7 })
	end)
	card.MouseLeave:Connect(function()
		UIKit.tween(card, 0.18, { BackgroundTransparency = 0.45 })
		UIKit.tween(stroke, 0.18, { Transparency = UIKit.HAIRLINE })
	end)
	UIKit.onClick(card, function()
		self:Show("Progress")
	end)

	local headshot = UIKit.new("ImageLabel", {
		Name = "Headshot",
		Size = UDim2.fromOffset(56, 56),
		Position = UDim2.fromOffset(14, 14),
		BackgroundColor3 = C.Panel,
		Image = "",
		Parent = card,
	}, { UIKit.new("UICorner", { CornerRadius = UDim.new(1, 0) }), UIKit.stroke(C.Cyan, 0.4, 1.5) })
	task.spawn(function()
		local ok, image = pcall(Players.GetUserThumbnailAsync, Players, player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		if ok then
			headshot.Image = image
		end
	end)

	UIKit.label({
		Name = "DisplayName",
		Text = player.DisplayName,
		FontFace = UIKit.Fonts.Bold,
		TextSize = 16,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromOffset(150, 20),
		Position = UDim2.fromOffset(84, 14),
		Parent = card,
	})
	UIKit.label({
		Name = "Username",
		Text = "@" .. player.Name,
		FontFace = UIKit.Fonts.Medium,
		TextSize = 11,
		TextColor3 = C.Muted,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromOffset(150, 14),
		Position = UDim2.fromOffset(84, 34),
		Parent = card,
	})
	self.cardLevel = UIKit.label({
		Name = "Level",
		RichText = true,
		Text = "LV 1",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 12,
		TextColor3 = C.Cyan,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(120, 16),
		Position = UDim2.new(1, -134, 0, 16),
		Parent = card,
	})
	local track = UIKit.new("Frame", {
		Name = "XP",
		Size = UDim2.new(1, -98, 0, 4),
		Position = UDim2.fromOffset(84, 58),
		BackgroundColor3 = C.Background,
		Parent = card,
	}, { UIKit.corner(2) })
	self.cardXPFill = UIKit.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = C.Cyan,
		Parent = track,
	}, { UIKit.corner(2) })
	self.cardXP = UIKit.label({
		Name = "XPText",
		Text = "",
		FontFace = UIKit.Fonts.Medium,
		TextSize = 10,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(120, 14),
		Position = UDim2.new(1, -134, 0, 40),
		Parent = card,
	})
end

local NAV_TABS = { { "Play", "Play" }, { "Inventory", "Inventory" }, { "Shop", "Shop" }, { "Progress", "Progress" } }

-- Tabs beside the Back button on every sub-screen, so you can jump between
-- them without going back to the main screen.
function MenuController:_buildNav()
	local nav = UIKit.new("Frame", {
		Name = "Nav",
		Size = UDim2.fromOffset(4 * 108 + 3 * 6, 34),
		Position = UDim2.fromOffset(170, 44),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = self.root,
	}, {
		UIKit.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	self.nav = nav
	self.navButtons = {}
	for index, entry in NAV_TABS do
		local button = UIKit.button({
			name = entry[1],
			text = entry[2],
			size = UDim2.fromOffset(108, 34),
			font = UIKit.Fonts.Bold,
			textSize = 14,
			radius = 8,
			layoutOrder = index,
			parent = nav,
		})
		button:FindFirstChildOfClass("UIStroke").Enabled = false
		UIKit.onClick(button, function()
			self:Show(entry[1])
		end)
		self.navButtons[entry[1]] = button
	end
end

-- Small LEAVE MATCH button shown during gameplay (top-right, outside the menu canvas).
function MenuController:_buildInGameBar()
	local holder = UIKit.new("Frame", {
		Name = "InGame",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 60),
		Size = UDim2.fromOffset(170, 40),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = self.gui,
	})
	self.smallScale = UIKit.new("UIScale", { Parent = holder })
	local leave = UIKit.button({
		name = "Leave",
		text = "LEAVE MATCH  [M]",
		size = UDim2.fromScale(1, 1),
		textSize = 14,
		parent = holder,
	})
	local function promptLeave()
		if self.isOpen or self.confirm.Visible or player:GetAttribute("InMatch") ~= true then
			return
		end
		self:Confirm("Leave the match and return to the lobby?", "LEAVE", function()
			local result = self.profile:ReturnToLobby()
			if result.ok then
				if not self.isOpen then -- MatchUI may already have reopened it
					self:Open("Main")
				end
			else
				self:Toast(result.message, "error")
			end
		end)
	end
	UIKit.onClick(leave, promptLeave)
	-- the mouse is locked in first person, so the prompt also has a key (M / gamepad Select)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.M or input.KeyCode == Enum.KeyCode.ButtonSelect then
			promptLeave()
		end
	end)
	holder.Size = UDim2.fromOffset(200, 40)
	self.inGame = holder
end

function MenuController:_buildToasts()
	self.toastHost = UIKit.new("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.fromOffset(600, 200),
		BackgroundTransparency = 1,
		Parent = self.gui,
	}, {
		UIKit.new("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	self.toastCount = 0
end

function MenuController:_buildConfirm()
	local overlay = UIKit.new("TextButton", {
		Name = "Confirm",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Visible = false,
		ZIndex = 50,
		Parent = self.gui,
	})
	local dialog = UIKit.panel({
		Name = "Dialog",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(460, 200),
		ZIndex = 51,
		Parent = overlay,
	})
	UIKit.new("UIScale", { Parent = dialog })
	self.confirmText = UIKit.label({
		Text = "",
		TextSize = 20,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(412, 90),
		Position = UDim2.fromOffset(24, 20),
		ZIndex = 52,
		Parent = dialog,
	})
	local cancel = UIKit.button({
		name = "Cancel",
		text = "CANCEL",
		size = UDim2.fromOffset(196, 50),
		position = UDim2.fromOffset(24, 128),
		textSize = 17,
		parent = dialog,
	})
	local accept = UIKit.button({
		name = "Accept",
		text = "CONFIRM",
		size = UDim2.fromOffset(196, 50),
		position = UDim2.fromOffset(240, 128),
		color = C.Cyan,
		textColor = C.Background,
		textSize = 17,
		parent = dialog,
	})
	for _, element in { cancel, accept } do
		element.ZIndex = 52
	end
	self.confirmAccept = accept
	self.confirm = overlay

	UIKit.onClick(cancel, function()
		overlay.Visible = false
		self.confirmCallback = nil
	end)
	UIKit.onClick(accept, function()
		overlay.Visible = false
		local callback = self.confirmCallback
		self.confirmCallback = nil
		if callback then
			callback()
		end
	end)
end

-- Public API ------------------------------------------------------------------------

function MenuController:Confirm(message: string, acceptText: string, callback: () -> ())
	self.confirmText.Text = message
	self.confirmAccept.Text = acceptText
	self.confirmCallback = callback
	self.confirm.Visible = true
	local scale = self.confirm.Dialog:FindFirstChildOfClass("UIScale")
	scale.Scale = 0.9 * self.smallScale.Scale
	UIKit.tween(scale, 0.25, { Scale = self.smallScale.Scale }, Enum.EasingStyle.Back)
	-- mouse must be free for the dialog even during gameplay
	self.ctx.uiCaptured = true
	task.spawn(function()
		while self.confirm.Visible do
			task.wait(0.1)
		end
		self.ctx.uiCaptured = self.isOpen
	end)
end

function MenuController:Toast(message: string, kind: string?)
	if not message or message == "" then
		return
	end
	self.toastCount += 1
	local color = TOAST_COLORS[kind or "info"] or C.Cyan
	local toast = UIKit.new("CanvasGroup", {
		Size = UDim2.fromOffset(0, 42),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.Panel,
		GroupTransparency = 1,
		LayoutOrder = self.toastCount,
		Parent = self.toastHost,
	}, {
		UIKit.corner(21),
		UIKit.stroke(color, 0.2, 1.5),
		UIKit.padding(20, 0),
		UIKit.label({
			Text = message,
			TextColor3 = color,
			TextSize = 16,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})
	UIKit.tween(toast, 0.25, { GroupTransparency = 0 })
	task.delay(2.6, function()
		UIKit.tween(toast, 0.4, { GroupTransparency = 1 }).Completed:Wait()
		toast:Destroy()
	end)
end

function MenuController:Show(name: string)
	local target = self.screens[name]
	if not target or self.current == name then
		return
	end
	if self.current then
		UIKit.showScreen(self.screens[self.current], false)
	end
	self.current = name
	UIKit.showScreen(target, true)
	-- main screen: sidebar over the avatar; sub-screens: darken everything
	local main = name == "Main"
	UIKit.tween(self.sidebar, 0.35, { BackgroundTransparency = if main then 0.12 else 1 })
	UIKit.tween(self.sidebar.Falloff, 0.35, { BackgroundTransparency = if main then 0 else 1 })
	UIKit.tween(self.sidebar.Edge, 0.35, { BackgroundTransparency = if main then 0.9 else 1 })
	UIKit.tween(self.shade, 0.35, { BackgroundTransparency = if main then 1 else 0 })
	self.levelPill.Visible = not main
	self.nav.Visible = not main
	for key, button in self.navButtons do
		UIKit.setSelected(button, key == name)
	end
	if not main then
		self.nav.Position = UDim2.fromOffset(170, 52)
		UIKit.tween(self.nav, 0.35, { Position = UDim2.fromOffset(170, 44) })
	end
end

function MenuController:_setGameplayVisible(visible: boolean)
	self.gameplayVisible = visible
	local hud = player.PlayerGui:FindFirstChild("GameplayHUD")
	if hud then
		hud.Enabled = visible
	end
	self.inGame.Visible = visible and player:GetAttribute("InMatch") == true
	-- the HUD is copied from StarterGui after the menu may already be open
	if not self.hudWatcher then
		self.hudWatcher = player.PlayerGui.ChildAdded:Connect(function(child)
			if child.Name == "GameplayHUD" and child:IsA("ScreenGui") then
				child.Enabled = self.gameplayVisible
			end
		end)
	end
end

function MenuController:Open(screenName: string?)
	local ctx = self.ctx
	self.isOpen = true
	ctx.menuOpen = true
	ctx.uiCaptured = true
	ctx.cameraOverride = true
	ctx.input:SetEnabled(false)
	self:_setGameplayVisible(false)

	self.scene:Start()
	self.backdrop.Visible = true
	self.root.Visible = true
	self.root.GroupTransparency = 1
	UIKit.tween(self.root, 0.5, { GroupTransparency = 0 })
	self.backdrop.GroupTransparency = 1
	UIKit.tween(self.backdrop, 0.5, { GroupTransparency = 0 })

	if self.current then
		self.screens[self.current].Visible = false
		self.current = nil
	end
	self:Show(screenName or "Main")
end

function MenuController:Close()
	local ctx = self.ctx
	self.isOpen = false
	self.scene:Stop()
	local fade = UIKit.tween(self.root, 0.3, { GroupTransparency = 1 })
	UIKit.tween(self.backdrop, 0.3, { GroupTransparency = 1 })
	fade.Completed:Connect(function()
		if not self.isOpen then
			self.root.Visible = false
			self.backdrop.Visible = false
		end
	end)

	ctx.menuOpen = false
	ctx.cameraOverride = false
	ctx.uiCaptured = false
	ctx.input:SetEnabled(true)
	self:_setGameplayVisible(true)
end

return MenuController
