--[[
	ProgressUI
	The progression screen, opened by clicking your level in the top bar:

	  * a status panel - level, rank, XP to the next level, the next rank, and
	    whether the Season 1 Premium Pass track is active
	  * a scrolling timeline from LV 1 to the level cap with a node every 5 levels:
	    milestone GraviCoins (and the premium bonus), new ranks and the Exclusive
	    rewards they unlock. Reached nodes are CLAIMED, the next one glows, the rest
	    are dimmed, and a YOU ARE HERE marker shows your exact progress.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Progression = require(GraviTag.Config.ProgressionConfig)
local Cosmetics = require(GraviTag.Config.CosmeticDefinitions)

local UIKit = require(script.Parent.UIKit)

local C = UIKit.Colors
local EXCLUSIVE = Cosmetics.RarityColors.Exclusive

local NODE_SPACING = 210
local NODE_SIZE = 46
local TRACK_Y = 46
local CARD_WIDTH = 186

local CATEGORY_NAMES = {
	Trails = "Trail",
	GravityEffects = "Gravity Effect",
	TagEffects = "Tag Effect",
	Emotes = "Emote",
	Titles = "Title",
}

local ProgressUI = {}
ProgressUI.__index = ProgressUI

-- Timeline stops: LV 1, then every 5 levels up to the cap.
local function stops(): { number }
	local list = { 1 }
	for level = Progression.MilestoneEvery, Progression.MaxLevel, Progression.MilestoneEvery do
		table.insert(list, level)
	end
	return list
end

local function rankStartingAt(level: number)
	for _, rank in Progression.Ranks do
		if rank.level == level then
			return rank
		end
	end
	return nil
end

local function exclusivesAt(level: number)
	local list = {}
	for _, item in Cosmetics.Items do
		if item.unlockLevel == level then
			table.insert(list, item)
		end
	end
	return list
end

function ProgressUI.new(menu, parent: Instance)
	local self = setmetatable({}, ProgressUI)
	self.menu = menu
	self.profile = menu.profile
	self.stops = stops()
	self.nodes = {}

	self.screen = UIKit.screen("Progress", parent)
	UIKit.header(self.screen, "PROGRESSION", "Season 1: Zero Gravity  -  level up by finishing Classic Tag rounds.", function()
		menu:Show("Main")
	end)
	self:_buildStatus()
	self:_buildTimeline()

	self.profile.Changed:Connect(function()
		self:Refresh()
	end)
	-- jump to where you are every time the screen opens
	self.screen:GetPropertyChangedSignal("Visible"):Connect(function()
		if self.screen.Visible then
			self:Refresh()
			self:_scrollToCurrent()
		end
	end)
	self:Refresh()
	return self
end

-- Status panel ---------------------------------------------------------------------------

function ProgressUI:_buildStatus()
	local panel = UIKit.panel({
		Name = "Status",
		Size = UDim2.fromOffset(1168, 112),
		Position = UDim2.fromOffset(56, 186),
		Parent = self.screen,
	})
	self.levelBig = UIKit.label({
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 46,
		Size = UDim2.fromOffset(220, 50),
		Position = UDim2.fromOffset(24, 14),
		Parent = panel,
	})
	self.rankName = UIKit.label({
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 22,
		Size = UDim2.fromOffset(260, 28),
		Position = UDim2.fromOffset(26, 66),
		Parent = panel,
	})

	self.xpCaption = UIKit.label({
		TextSize = 14,
		TextColor3 = C.Muted,
		Size = UDim2.fromOffset(500, 18),
		Position = UDim2.fromOffset(300, 24),
		Parent = panel,
	})
	local track = UIKit.new("Frame", {
		Size = UDim2.fromOffset(500, 16),
		Position = UDim2.fromOffset(300, 48),
		BackgroundColor3 = C.Background,
		Parent = panel,
	}, { UIKit.corner(8) })
	self.xpFill = UIKit.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = C.Cyan,
		Parent = track,
	}, { UIKit.corner(8) })
	self.perLevel = UIKit.label({
		FontFace = UIKit.Fonts.Medium,
		TextSize = 13,
		TextColor3 = C.Muted,
		Size = UDim2.fromOffset(500, 18),
		Position = UDim2.fromOffset(300, 74),
		Parent = panel,
	})

	self.nextRank = UIKit.label({
		RichText = true,
		FontFace = UIKit.Fonts.Bold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(330, 40),
		TextWrapped = true,
		Position = UDim2.new(1, -354, 0, 18),
		Parent = panel,
	})
	self.premiumChip = UIKit.new("Frame", {
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 70),
		Parent = panel,
	}, { UIKit.corner(6), UIKit.padding(10, 0) })
	self.premiumText = UIKit.label({
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 12,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		Parent = self.premiumChip,
	})
end

-- Timeline -------------------------------------------------------------------------------

function ProgressUI:_buildTimeline()
	local scroll = UIKit.new("ScrollingFrame", {
		Name = "Timeline",
		Size = UDim2.fromOffset(1168, 384),
		Position = UDim2.fromOffset(56, 312),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = C.Cyan,
		CanvasSize = UDim2.fromOffset(#self.stops * NODE_SPACING + 40, 0),
		Parent = self.screen,
	})
	self.timeline = scroll

	local function nodeX(index: number): number
		return 20 + (index - 1) * NODE_SPACING + NODE_SPACING / 2
	end
	self.nodeX = nodeX

	-- the track, and how much of it you've covered
	local first, last = nodeX(1), nodeX(#self.stops)
	UIKit.new("Frame", {
		Size = UDim2.fromOffset(last - first, 6),
		Position = UDim2.fromOffset(first, TRACK_Y - 3),
		BackgroundColor3 = C.PanelLight,
		BorderSizePixel = 0,
		Parent = scroll,
	}, { UIKit.corner(3) })
	self.trackFill = UIKit.new("Frame", {
		Size = UDim2.fromOffset(0, 6),
		Position = UDim2.fromOffset(first, TRACK_Y - 3),
		BackgroundColor3 = C.Cyan,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = scroll,
	}, { UIKit.corner(3) })

	for index, level in self.stops do
		self.nodes[index] = self:_buildNode(index, level, nodeX(index))
	end

	-- YOU ARE HERE marker, riding on the track
	self.marker = UIKit.new("Frame", {
		Name = "Here",
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = C.Cyan,
		ZIndex = 6,
		Parent = scroll,
	}, {
		UIKit.corner(6),
		UIKit.padding(8, 0),
		UIKit.label({
			Text = "YOU ARE HERE",
			FontFace = UIKit.Fonts.Heavy,
			TextSize = 11,
			TextColor3 = C.Background,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			ZIndex = 6,
		}),
	})
	self.markerDot = UIKit.new("Frame", {
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.Text,
		ZIndex = 6,
		Parent = scroll,
	}, { UIKit.new("UICorner", { CornerRadius = UDim.new(1, 0) }), UIKit.stroke(C.Cyan, 0, 3) })
end

function ProgressUI:_buildNode(index: number, level: number, x: number)
	local node = {}
	local circle = UIKit.new("Frame", {
		Size = UDim2.fromOffset(NODE_SIZE, NODE_SIZE),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, TRACK_Y),
		BackgroundColor3 = C.Panel,
		ZIndex = 3,
		Parent = self.timeline,
	}, { UIKit.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	node.circleStroke = UIKit.stroke(C.Locked, 0, 2)
	node.circleStroke.Parent = circle
	node.circle = circle
	node.number = UIKit.label({
		Text = tostring(level),
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = circle,
	})

	local card = UIKit.new("Frame", {
		Size = UDim2.fromOffset(CARD_WIDTH, 290),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(x, TRACK_Y + 38),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.08,
		Parent = self.timeline,
	}, {
		UIKit.corner(12),
		UIKit.padding(12, 12),
		UIKit.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	node.cardStroke = UIKit.stroke(C.Locked, 0.4, 1)
	node.cardStroke.Parent = card
	node.card = card

	local order = 0
	local function line(props)
		order += 1
		props.LayoutOrder = order
		props.Size = props.Size or UDim2.new(1, 0, 0, 18)
		props.TextWrapped = true
		props.AutomaticSize = Enum.AutomaticSize.Y
		props.Parent = card
		return UIKit.label(props)
	end

	node.status = line({ Text = "", FontFace = UIKit.Fonts.Heavy, TextSize = 12 })
	if level == 1 then
		line({ Text = "THE START", FontFace = UIKit.Fonts.Heavy, TextSize = 17 })
	end

	local rank = rankStartingAt(level)
	if rank then
		line({ Text = "NEW RANK", FontFace = UIKit.Fonts.Bold, TextSize = 11, TextColor3 = C.Muted })
		line({ Text = string.upper(rank.name), FontFace = UIKit.Fonts.Heavy, TextSize = 19, TextColor3 = rank.color })
	end

	if level > 1 then
		local normal = Progression.levelUpCoins(level, false)
		local premiumExtra = Progression.levelUpCoins(level, true) - normal
		line({ Text = "+" .. UIKit.formatNumber(normal) .. " GRAVICOINS", FontFace = UIKit.Fonts.Heavy, TextSize = 15, TextColor3 = C.Gold })
		node.premiumLine = line({ Text = "+" .. UIKit.formatNumber(premiumExtra) .. " PREMIUM BONUS", FontFace = UIKit.Fonts.Heavy, TextSize = 12 })
	end

	local items = exclusivesAt(level)
	if #items > 0 then
		line({ Text = "EXCLUSIVE REWARD" .. (if #items > 1 then "S" else ""), FontFace = UIKit.Fonts.Bold, TextSize = 11, TextColor3 = C.Muted })
		for _, item in items do
			line({ Text = item.name, FontFace = UIKit.Fonts.Heavy, TextSize = 15, TextColor3 = EXCLUSIVE })
			line({ Text = string.upper(CATEGORY_NAMES[item.category] or ""), FontFace = UIKit.Fonts.Medium, TextSize = 11, TextColor3 = C.Muted })
		end
	end

	if level == Progression.MaxLevel then
		line({ Text = "MAX LEVEL", FontFace = UIKit.Fonts.Heavy, TextSize = 15, TextColor3 = C.Cyan })
	end
	return node
end

-- Refresh --------------------------------------------------------------------------------

-- Track position for (level, xp): between the two stops around it.
function ProgressUI:_progressX(level: number, xp: number): number
	if level >= Progression.MaxLevel then
		return self.nodeX(#self.stops)
	end
	local exact = level + xp / Progression.xpToNext(level)
	for index = 1, #self.stops - 1 do
		local from, to = self.stops[index], self.stops[index + 1]
		if exact >= from and exact <= to then
			return self.nodeX(index) + (exact - from) / (to - from) * NODE_SPACING
		end
	end
	return self.nodeX(#self.stops)
end

function ProgressUI:Refresh()
	local data = self.profile.data
	if not data then
		return
	end
	local level, xp = data.level, data.xp or 0
	local premium = data.passes and data.passes.SeasonPremium == true
	local rank = Progression.rankFor(level)

	-- status panel
	self.levelBig.Text = "LV " .. level
	self.rankName.Text = string.upper(rank.name)
	self.rankName.TextColor3 = rank.color
	local need = Progression.xpToNext(level)
	if level >= Progression.MaxLevel then
		self.xpCaption.Text = "MAX LEVEL REACHED"
		self.xpFill.Size = UDim2.fromScale(1, 1)
	else
		self.xpCaption.Text = ("%s / %s XP  -  %s XP to LV %d"):format(UIKit.formatNumber(xp), UIKit.formatNumber(need), UIKit.formatNumber(need - xp), level + 1)
		self.xpFill.Size = UDim2.fromScale(math.clamp(xp / need, 0, 1), 1)
	end
	self.perLevel.Text = if premium
		then ("Every level: +%d GraviCoins (Premium doubled)"):format(Progression.levelUpCoins(1, true))
		else ("Every level: +%d GraviCoins  -  +%d with Season 1 Premium"):format(
			Progression.levelUpCoins(1, false),
			Progression.levelUpCoins(1, true)
		)
	local nextRank = nil
	for _, candidate in Progression.Ranks do
		if candidate.level > level then
			nextRank = candidate
			break
		end
	end
	self.nextRank.Text = if nextRank
		then ('NEXT RANK: <font color="#%s">%s</font> at LV %d<br/><font color="#8798BA">%d levels to go</font>'):format(
			nextRank.color:ToHex(),
			string.upper(nextRank.name),
			nextRank.level,
			nextRank.level - level
		)
		else "TOP RANK REACHED"
	self.premiumChip.BackgroundColor3 = if premium then C.Gold else C.PanelLight
	self.premiumText.Text = if premium then "SEASON 1 PREMIUM: ACTIVE" else "SEASON 1 PREMIUM: NOT OWNED"
	self.premiumText.TextColor3 = if premium then C.Background else C.Muted

	-- timeline nodes: claimed, next up, or still to come
	local nextIndex = nil
	for index, stopLevel in self.stops do
		local node = self.nodes[index]
		local claimed = level >= stopLevel
		if not claimed and not nextIndex then
			nextIndex = index
		end
		local isNext = nextIndex == index
		local accent = if claimed then C.Cyan elseif isNext then C.Gold else C.Locked
		node.circle.BackgroundColor3 = if claimed then C.Cyan else C.Panel
		node.number.TextColor3 = if claimed then C.Background else (if isNext then C.Gold else C.Muted)
		node.circleStroke.Color = accent
		node.cardStroke.Color = accent
		node.cardStroke.Transparency = if claimed or isNext then 0.1 else 0.5
		node.card.BackgroundTransparency = if claimed or isNext then 0.05 else 0.35
		node.status.Text = if claimed then "CLAIMED" elseif isNext then ("NEXT  -  %d LEVEL%s AWAY"):format(stopLevel - level, if stopLevel - level == 1 then "" else "S") else "LV " .. stopLevel
		node.status.TextColor3 = if claimed then C.Success elseif isNext then C.Gold else C.Muted
		if node.premiumLine then
			node.premiumLine.TextColor3 = if premium then (if claimed then C.Gold else C.Gold:Lerp(C.Muted, 0.3)) else C.Locked
			node.premiumLine.Text = node.premiumLine.Text:gsub("  %(LOCKED%)", "") .. (if premium then "" else "  (LOCKED)")
		end
	end

	-- progress along the track
	local x = self:_progressX(level, xp)
	self.trackFill.Size = UDim2.fromOffset(math.max(x - self.nodeX(1), 0), 6)
	self.marker.Position = UDim2.fromOffset(x, TRACK_Y - 16)
	self.markerDot.Position = UDim2.fromOffset(x, TRACK_Y)
end

function ProgressUI:_scrollToCurrent()
	local data = self.profile.data
	if not data then
		return
	end
	local x = self:_progressX(data.level, data.xp or 0)
	local maxScroll = math.max(self.timeline.AbsoluteCanvasSize.X - self.timeline.AbsoluteWindowSize.X, 0)
	-- canvas units are design pixels; convert with the screen's current scale
	local scale = self.timeline.AbsoluteWindowSize.X / self.timeline.Size.X.Offset
	self.timeline.CanvasPosition = Vector2.new(math.clamp((x - 400) * scale, 0, maxScroll), 0)
end

return ProgressUI
