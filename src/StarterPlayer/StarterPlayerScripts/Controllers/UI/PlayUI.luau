--[[
	PlayUI
	Mode select. The first available mode is featured with one JOIN button per
	lobby size (1v1 / 4 / 6 / 8 players); joining shows the queue until it fills, then
	MatchUI takes over with the role spin. The right-hand grid holds FREE
	PRACTICE (solo arena) followed by every other mode, locked as COMING SOON with
	its name and description blurred out so upcoming updates stay a surprise.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModeConfig = require(ReplicatedStorage:WaitForChild("GraviTag").Config.ModeConfig)

local UIKit = require(script.Parent.UIKit)

local C = UIKit.Colors

local PlayUI = {}
PlayUI.__index = PlayUI

function PlayUI.new(menu, parent: Instance)
	local self = setmetatable({}, PlayUI)
	self.menu = menu
	self.profile = menu.profile

	self.screen = UIKit.screen("Play", parent)
	UIKit.header(self.screen, "PLAY", "Pick a mode. More unlock in future updates.", function()
		menu:Show("Main")
	end)

	local grid = {}
	for _, mode in ModeConfig.Modes do
		if mode.practice then
			table.insert(grid, 1, mode)
		elseif mode.available and not self.featured then
			self.featured = mode
		else
			table.insert(grid, mode)
		end
	end
	self:_buildFeatured(self.featured)
	for index, mode in grid do
		if mode.practice and mode.available then
			self:_buildPractice(mode, index)
		else
			self:_buildLocked(mode, index)
		end
	end

	self.profile.MatchEvent:Connect(function(kind, data)
		if kind == "Queue" then
			self:_showQueue(data)
		elseif kind == "QueueLeft" or kind == "Spin" or kind == "Cancelled" then
			self:_hideQueue()
		end
	end)
	return self
end

local function chip(text: string, order: number, parent: Instance)
	return UIKit.new("Frame", {
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.PanelLight,
		LayoutOrder = order,
		Parent = parent,
	}, {
		UIKit.corner(8),
		UIKit.hairline(),
		UIKit.padding(10, 0),
		UIKit.label({
			Text = text,
			TextSize = 12,
			TextColor3 = C.Muted,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})
end

function PlayUI:_buildFeatured(mode)
	local card = UIKit.new("Frame", {
		Name = "Featured",
		Size = UDim2.fromOffset(520, 470),
		Position = UDim2.fromOffset(56, 200),
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = 0.08,
		ClipsDescendants = true,
		Parent = self.screen,
	}, { UIKit.corner(14), UIKit.depth() })
	UIKit.hairline().Parent = card

	-- banner art: the mode's screenshot (ModeConfig banner), darkened toward the
	-- bottom-left so the title reads; neon chase stripes if there's no image
	local banner = UIKit.new("ImageLabel", {
		Name = "Banner",
		Size = UDim2.new(1, 0, 0, 190),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Image = mode.banner or "",
		ScaleType = Enum.ScaleType.Crop,
		ClipsDescendants = true,
		Parent = card,
	}, { UIKit.corner(14) })
	if mode.banner then
		banner.BackgroundColor3 = C.Background
		local rect = mode.bannerRect
		if rect then
			banner.ScaleType = Enum.ScaleType.Stretch
			banner.ImageRectOffset = Vector2.new(rect[1], rect[2])
			banner.ImageRectSize = Vector2.new(rect[3], rect[4])
		end
		UIKit.new("Frame", {
			Name = "Shade",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.Background,
			BorderSizePixel = 0,
			Parent = banner,
		}, {
			UIKit.corner(14),
			UIKit.new("UIGradient", {
				Rotation = -60,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.05),
					NumberSequenceKeypoint.new(0.45, 0.65),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	else
		UIKit.new("UIGradient", {
			Color = ColorSequence.new(Color3.fromRGB(0, 70, 120), Color3.fromRGB(10, 14, 30)),
			Rotation = 120,
			Parent = banner,
		})
		for index, color in { C.Cyan, C.Orange } do
			UIKit.new("Frame", {
				Size = UDim2.new(0, 34, 2, 0),
				Position = UDim2.new(0.55 + index * 0.13, 0, -0.5, 0),
				Rotation = 28,
				BackgroundColor3 = color,
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
				Parent = banner,
			})
		end
	end
	UIKit.new("Frame", {
		Name = "Live",
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = UDim2.fromOffset(24, 22),
		BackgroundColor3 = C.Background,
		BackgroundTransparency = 0.25,
		Parent = banner,
	}, {
		UIKit.stroke(C.Success, 0.5, 1),
		UIKit.corner(6),
		UIKit.padding(10, 0),
		UIKit.label({
			Text = "AVAILABLE NOW",
			TextSize = 12,
			FontFace = UIKit.Fonts.Bold,
			TextColor3 = C.Success,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})
	UIKit.label({
		Text = mode.name,
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 46,
		TextStrokeColor3 = C.Background,
		TextStrokeTransparency = 0.6,
		Size = UDim2.fromOffset(470, 54),
		Position = UDim2.fromOffset(24, 116),
		Parent = banner,
	})

	UIKit.label({
		Text = mode.description,
		FontFace = UIKit.Fonts.Medium,
		TextColor3 = C.Muted,
		TextSize = 17,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromOffset(470, 70),
		Position = UDim2.fromOffset(24, 210),
		Parent = card,
	})

	local chips = UIKit.new("Frame", {
		Size = UDim2.fromOffset(470, 28),
		Position = UDim2.fromOffset(24, 292),
		BackgroundTransparency = 1,
		Parent = card,
	}, {
		UIKit.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	chip(mode.players, 1, chips)
	chip("MAP: " .. mode.mapName, 2, chips)
	chip(mode.length, 3, chips)

	-- one JOIN per lobby size
	self.lobbyRow = UIKit.new("Frame", {
		Name = "Lobbies",
		Size = UDim2.fromOffset(472, 72),
		Position = UDim2.fromOffset(24, 374),
		BackgroundTransparency = 1,
		Parent = card,
	}, {
		UIKit.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 11),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	self.joinButtons = {}
	local width = math.floor((472 - 11 * (#mode.lobbies - 1)) / #mode.lobbies)
	for index, lobby in mode.lobbies do
		local button = UIKit.button({
			name = "Join" .. lobby.size,
			text = lobby.label or (lobby.size .. " PLAYERS"),
			size = UDim2.fromOffset(width, 72),
			color = C.Cyan,
			textColor = C.Background,
			textSize = if #mode.lobbies > 3 then 18 else 22, -- four buttons are narrower
			radius = 12,
			layoutOrder = index,
			parent = self.lobbyRow,
		})
		UIKit.onClick(button, function()
			self:_join(mode, lobby.size)
		end)
		table.insert(self.joinButtons, button)
	end

	-- queue status, shown in place of the lobby buttons while waiting
	local queue = UIKit.new("Frame", {
		Name = "Queue",
		Size = UDim2.fromOffset(472, 72),
		Position = UDim2.fromOffset(24, 374),
		BackgroundColor3 = C.PanelLight,
		Visible = false,
		Parent = card,
	}, { UIKit.corner(12), UIKit.stroke(C.Cyan, 0.5, 1) })
	self.queueFrame = queue
	self.queueStatus = UIKit.label({
		Text = "FINDING PLAYERS",
		TextSize = 13,
		TextColor3 = C.Cyan,
		Size = UDim2.fromOffset(300, 18),
		Position = UDim2.fromOffset(18, 12),
		Parent = queue,
	})
	self.queueCount = UIKit.label({
		Text = "1 / 4",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 28,
		Size = UDim2.fromOffset(300, 32),
		Position = UDim2.fromOffset(18, 30),
		Parent = queue,
	})
	local cancel = UIKit.button({
		name = "Cancel",
		text = "CANCEL",
		size = UDim2.fromOffset(120, 46),
		position = UDim2.new(1, -14, 0.5, 0),
		anchor = Vector2.new(1, 0.5),
		textSize = 15,
		parent = queue,
	})
	UIKit.onClick(cancel, function()
		cancel:SetAttribute("Disabled", true)
		local result = self.profile:LeaveQueue()
		cancel:SetAttribute("Disabled", false)
		if not result.ok then
			self.menu:Toast(result.message, "error")
		end
		self:_hideQueue()
	end)
end

-- Right-hand grid: 2 columns x 3 rows of compact cards.
function PlayUI:_gridCard(mode, index: number, strokeColor: Color3, strokeTransparency: number)
	local column = (index - 1) % 2
	local row = math.floor((index - 1) / 2)
	return UIKit.new("Frame", {
		Name = mode.id,
		Size = UDim2.fromOffset(306, 148),
		Position = UDim2.fromOffset(592 + column * 320, 200 + row * 161),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.2,
		ClipsDescendants = true,
		Parent = self.screen,
	}, { UIKit.corner(12), UIKit.stroke(strokeColor, strokeTransparency, 1) })
end

function PlayUI:_buildPractice(mode, index: number)
	local card = self:_gridCard(mode, index, C.Text, UIKit.HAIRLINE)
	card.BackgroundColor3 = C.PanelLight
	card.BackgroundTransparency = 0.08
	UIKit.depth().Parent = card
	UIKit.hoverLift(card, card:FindFirstChildOfClass("UIStroke"), C.Cyan)
	-- a faint pair of cyan "speed" stripes in the corner, echoing the Classic banner
	for offset = 0, 1 do
		UIKit.new("Frame", {
			Size = UDim2.new(0, 12, 0, 52),
			Position = UDim2.new(1, -46 + offset * 22, 0, -20),
			Rotation = 28,
			BackgroundColor3 = C.Cyan,
			BackgroundTransparency = 0.8 + offset * 0.08,
			BorderSizePixel = 0,
			Parent = card,
		})
	end
	UIKit.label({
		Text = mode.name,
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 22,
		Size = UDim2.fromOffset(270, 28),
		Position = UDim2.fromOffset(18, 14),
		Parent = card,
	})
	UIKit.label({
		Text = mode.description,
		FontFace = UIKit.Fonts.Medium,
		TextColor3 = C.Muted,
		TextSize = 13,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromOffset(270, 36),
		Position = UDim2.fromOffset(18, 44),
		Parent = card,
	})
	local button = UIKit.button({
		name = "Practice",
		text = "PRACTICE",
		size = UDim2.fromOffset(270, 42),
		position = UDim2.fromOffset(18, 92),
		textColor = C.Cyan,
		textSize = 16,
		parent = card,
	})
	UIKit.onClick(button, function()
		button:SetAttribute("Disabled", true)
		local result = self.profile:StartPractice()
		button:SetAttribute("Disabled", false)
		if result.ok then
			self.menu:Close() -- any queue you're in stays active while you practice
			self.menu:Toast(result.message, "info")
		else
			self.menu:Toast(result.message, "error")
		end
	end)
end

local GLYPHS = "ABCDEFGHJKLMNOPQRSTUVWXYZ"

-- Random letters with the odd space: stands in for text we don't want to reveal.
local function gibberish(rng: Random, length: number): string
	local chars = {}
	for index = 1, length do
		if index > 1 and chars[index - 1] ~= " " and rng:NextNumber() < 0.16 then
			chars[index] = " "
		else
			local pick = rng:NextInteger(1, #GLYPHS)
			chars[index] = GLYPHS:sub(pick, pick)
		end
	end
	return table.concat(chars)
end

-- GUI text can't be blurred, so fake it: placeholder text stacked at small offsets,
-- each copy faint, reads as a soft smudge. The real text is never put on screen.
local BLUR_OFFSETS = {
	Vector2.new(0, 0),
	Vector2.new(-2, 0),
	Vector2.new(2, 0),
	Vector2.new(0, -2),
	Vector2.new(0, 2),
	Vector2.new(-1, -1),
	Vector2.new(1, 1),
	Vector2.new(-3, 1),
	Vector2.new(3, -1),
}

local function blurredLabel(props, spread: number)
	for _, offset in BLUR_OFFSETS do
		local copy = table.clone(props)
		copy.Position = props.Position + UDim2.fromOffset(math.round(offset.X * spread), math.round(offset.Y * spread))
		copy.TextTransparency = 0.84
		UIKit.label(copy)
	end
end

function PlayUI:_buildLocked(mode, index: number)
	local card = self:_gridCard(mode, index, C.Text, 0.94)
	card.Name = "Locked" .. index -- not the mode id, which would give the name away
	local rng = Random.new(index * 7919) -- same smudge every time the menu opens

	UIKit.new("Frame", {
		Name = "Lock",
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = UDim2.fromOffset(18, 14),
		BackgroundColor3 = C.PanelLight,
		Parent = card,
	}, {
		UIKit.corner(7),
		UIKit.stroke(C.Locked, 0, 1),
		UIKit.padding(10, 0),
		UIKit.label({
			Text = "LOCKED  -  COMING SOON",
			TextSize = 11,
			TextColor3 = C.Muted,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})
	blurredLabel({
		Text = gibberish(rng, rng:NextInteger(8, 12)),
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 22,
		TextColor3 = Color3.fromRGB(150, 160, 185),
		Size = UDim2.fromOffset(276, 28),
		Position = UDim2.fromOffset(18, 48),
		Parent = card,
	}, 2)
	blurredLabel({
		Text = string.lower(gibberish(rng, 60)),
		FontFace = UIKit.Fonts.Medium,
		TextColor3 = C.Locked:Lerp(C.Muted, 0.5),
		TextSize = 13,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromOffset(276, 52),
		Position = UDim2.fromOffset(18, 82),
		Parent = card,
	}, 1.3)
end

-- The queue panel itself is driven by MatchEvent ("Queue"), which can arrive
-- before this call returns.
function PlayUI:_join(mode, lobbySize: number)
	for _, button in self.joinButtons do
		button:SetAttribute("Disabled", true)
	end
	local result = self.profile:JoinMode(mode.id, lobbySize)
	for _, button in self.joinButtons do
		button:SetAttribute("Disabled", false)
	end
	if not result.ok then
		self.menu:Toast(result.message, "error")
	end
end

function PlayUI:_showQueue(data)
	self.lobbyRow.Visible = false
	self.queueFrame.Visible = true
	self.queueCount.Text = if data.size == 2
		then ("1V1  -  %d / 2"):format(data.count)
		else ("%d / %d PLAYERS"):format(data.count, data.size)
	self.queueStatus.Text = if data.studioStartsAt
		then "FINDING PLAYERS  -  STUDIO TEST STARTS SOON"
		else "FINDING PLAYERS..."
end

function PlayUI:_hideQueue()
	self.queueFrame.Visible = false
	self.lobbyRow.Visible = true
end

return PlayUI
