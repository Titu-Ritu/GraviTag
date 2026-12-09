--[[
	MatchUI
	Classic Tag screens, drawn above the menu:

	  * Role spin: a reel of every player's name that lands on the tagger, then
	    reveals your own role (TAGGER or RUNNER).
	  * Round HUD: timer, your role, who is IT, and the tagger release countdown.
	  * Side board: every player's time as the tagger, ranked least first, with
	    the GraviCoins each place is currently worth.
	  * Tag and round-over banners.
	  * A FREE PRACTICE label while in a solo practice arena.
	  * Round rewards: GraviCoins and XP with their bonuses, an XP bar that fills up,
	    and level-ups (from the server's "Rewards" message).

	Reopens the main menu once the server sends you back to the lobby.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UIKit = require(script.Parent.UIKit)
local Progression = require(game:GetService("ReplicatedStorage"):WaitForChild("GraviTag").Config.ProgressionConfig)

local C = UIKit.Colors
local player = Players.LocalPlayer

local DESIGN_SIZE = Vector2.new(1280, 720)
local ROW = 64 -- reel row height
local REEL_CYCLES = 7 -- how many times the name list scrolls past before landing
local REVEAL_TIME = 2.4 -- seconds of the spin budget kept for the role reveal

local MatchUI = {}
MatchUI.__index = MatchUI

function MatchUI.new(ctx, profile, menu)
	local self = setmetatable({}, MatchUI)
	self.ctx = ctx
	self.profile = profile
	self.menu = menu
	self.round = nil -- Start payload while a round is running
	self.isTagger = false
	self.spinToken = 0
	self.bannerToken = 0
	return self
end

local function percent(multiplier: number): number
	return math.round((multiplier - 1) * 100)
end

-- "<lv> " in the player's rank color, put in front of their name; "" if unknown.
local function levelTag(userId: number, size: number): string
	local other = Players:GetPlayerByUserId(userId)
	local level = other and other:GetAttribute("Level")
	if not level then
		return ""
	end
	return ('<font color="#%s" size="%d">LV%d</font>  '):format(Progression.rankFor(level).color:ToHex(), size, level)
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function formatElapsed(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function ordinal(place: number): string
	local suffix = if place == 1 then "ST" elseif place == 2 then "ND" elseif place == 3 then "RD" else "TH"
	return place .. suffix
end

-- Same ranking as the server: least time first, times tied to the tenth share a place.
local function rank(entries, timeOf: (any) -> number)
	local function tenths(entry)
		return math.floor(timeOf(entry) * 10)
	end
	table.sort(entries, function(a, b)
		return tenths(a) < tenths(b)
	end)
	local place = 0
	for index, entry in entries do
		if index == 1 or tenths(entry) > tenths(entries[index - 1]) then
			place = index
		end
		entry.rank = place
	end
end

-- Build -------------------------------------------------------------------------------

function MatchUI:Start()
	local gui = UIKit.new("ScreenGui", {
		Name = "GraviTagMatch",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 30, -- above the menu
		Parent = player:WaitForChild("PlayerGui"),
	})
	self.gui = gui

	self:_buildSpin()

	-- 1280x720 design canvas for the in-round HUD, scaled to fit any screen
	self.hudRoot = UIKit.new("Frame", {
		Name = "Round",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(DESIGN_SIZE.X, DESIGN_SIZE.Y),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	self.hudScale = UIKit.new("UIScale", { Parent = self.hudRoot })
	self:_buildRoundHUD()
	self:_buildPracticePill()
	self:_buildBoard()
	self:_buildBanner()
	self:_buildRewards()

	local function rescale()
		local viewport = Workspace.CurrentCamera.ViewportSize
		local scale = math.min(viewport.X / DESIGN_SIZE.X, viewport.Y / DESIGN_SIZE.Y)
		self.hudScale.Scale = math.clamp(scale, 0.4, 2)
		self.spinScale.Scale = math.clamp(scale, 0.4, 2)
	end
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	self.profile.MatchEvent:Connect(function(kind, data)
		if kind == "Queue" then
			self:_setPracticeQueue(("IN QUEUE %d/%d"):format(data.count, data.size))
		elseif kind == "QueueLeft" then
			self:_setPracticeQueue(nil)
		end
		if kind == "Spin" then
			self:_setPracticeQueue(nil)
			self:_playSpin(data)
		elseif kind == "Start" then
			self:_startRound(data)
		elseif kind == "Tagged" then
			self:_onTagged(data)
		elseif kind == "Board" and self.round then
			self.taggerSince = data.taggerSince
			self:_setBoard(data.board)
		elseif kind == "Rewards" then
			self.pendingRewards = data -- arrives just before "End"
		elseif kind == "End" then
			self:_endRound(data)
		elseif kind == "Cancelled" then
			self:_reset()
			self.menu:Toast(data.message, "warning")
		end
	end)

	-- back in the lobby (round over, left, or cancelled): show the menu again
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		self.practicePill.Visible = player:GetAttribute("InMatch") == true
			and player:GetAttribute("MatchMode") == "Practice"
		if player:GetAttribute("InMatch") ~= true then
			-- keep the spin: a filled queue pulls you out of practice just before it
			self:_reset(true)
			if not self.menu.isOpen then
				self.menu:Open("Main")
			end
		end
	end)

	RunService.RenderStepped:Connect(function()
		self:_update()
	end)
end

function MatchUI:_buildSpin()
	-- full-screen button so clicks can't reach the menu underneath
	local overlay = UIKit.new("TextButton", {
		Name = "Spin",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Background,
		BackgroundTransparency = 0.15,
		Visible = false,
		Parent = self.gui,
	})
	self.spin = overlay
	local canvas = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(DESIGN_SIZE.X, DESIGN_SIZE.Y),
		BackgroundTransparency = 1,
		Parent = overlay,
	})
	self.spinScale = UIKit.new("UIScale", { Parent = canvas })

	self.spinTitle = UIKit.label({
		Text = "CHOOSING THE TAGGER",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 44,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(900, 52),
		Position = UDim2.fromOffset(190, 110),
		Parent = canvas,
	})
	self.spinInfo = UIKit.label({
		Text = "",
		TextSize = 16,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(900, 22),
		Position = UDim2.fromOffset(190, 166),
		Parent = canvas,
	})

	-- three visible rows; the middle one is the pick
	local window = UIKit.new("Frame", {
		Name = "Reel",
		Size = UDim2.fromOffset(440, ROW * 3),
		Position = UDim2.fromOffset(420, 220),
		BackgroundColor3 = C.Panel,
		ClipsDescendants = true,
		Parent = canvas,
	}, {
		UIKit.corner(16),
		UIKit.stroke(C.Cyan, 0.6, 1.5),
		-- fade the top and bottom rows
		UIKit.new("Frame", {
			Name = "Fade",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.Panel,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, {
			UIKit.new("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.1),
					NumberSequenceKeypoint.new(0.3, 1),
					NumberSequenceKeypoint.new(0.7, 1),
					NumberSequenceKeypoint.new(1, 0.1),
				}),
			}),
		}),
	})
	self.reelMarker = UIKit.new("Frame", {
		Name = "Marker",
		Size = UDim2.new(1, -16, 0, ROW - 8),
		Position = UDim2.fromOffset(8, ROW + 4),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = window,
	}, { UIKit.corner(10) })
	self.reelMarkerStroke = UIKit.stroke(C.Cyan, 0, 2)
	self.reelMarkerStroke.Parent = self.reelMarker
	self.reelList = UIKit.new("Frame", {
		Name = "List",
		Size = UDim2.new(1, 0, 0, ROW),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = window,
	})

	-- your role, revealed after the reel stops
	local result = UIKit.new("Frame", {
		Name = "Result",
		Size = UDim2.fromOffset(900, 130),
		Position = UDim2.fromOffset(190, 440),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = canvas,
	})
	self.resultScale = UIKit.new("UIScale", { Parent = result })
	self.result = result
	self.resultTitle = UIKit.label({
		Text = "",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 60,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(900, 70),
		Parent = result,
	})
	self.resultInfo = UIKit.label({
		Text = "",
		FontFace = UIKit.Fonts.Medium,
		TextSize = 18,
		TextColor3 = C.Text,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(900, 24),
		Position = UDim2.fromOffset(0, 80),
		Parent = result,
	})
end

function MatchUI:_buildRoundHUD()
	local panel = UIKit.new("Frame", {
		Name = "RoundInfo",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 18),
		Size = UDim2.fromOffset(330, 62),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = self.hudRoot,
	}, { UIKit.corner(14) })
	self.roundPanel = panel
	self.roundStroke = UIKit.stroke(C.Cyan, 0.3, 1.5)
	self.roundStroke.Parent = panel
	self.roleLabel = UIKit.label({
		Text = "RUNNER",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 24,
		Size = UDim2.fromOffset(180, 30),
		Position = UDim2.fromOffset(18, 8),
		Parent = panel,
	})
	self.itLabel = UIKit.label({
		Text = "",
		TextSize = 13,
		TextColor3 = C.Muted,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromOffset(190, 18),
		Position = UDim2.fromOffset(18, 38),
		Parent = panel,
	})
	self.timerLabel = UIKit.label({
		Text = "3:00",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 34,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(110, 46),
		Position = UDim2.new(1, -128, 0, 8),
		Parent = panel,
	})
end

function MatchUI:_buildPracticePill()
	self.practicePill = UIKit.new("Frame", {
		Name = "Practice",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 18),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = self.hudRoot,
	}, {
		UIKit.corner(12),
		UIKit.stroke(C.Cyan, 0.3, 1.5),
		UIKit.padding(18, 0),
	})
	self.practiceLabel = UIKit.label({
		RichText = true,
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 16,
		TextColor3 = C.Cyan,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		Parent = self.practicePill,
	})
	self:_setPracticeQueue(nil)
end

-- Shows the queue you're waiting in (if any) while practicing.
function MatchUI:_setPracticeQueue(queueText: string?)
	local queue = if queueText then ('   <font color="#FFC43C">%s</font>'):format(queueText) else ""
	self.practiceLabel.Text = 'FREE PRACTICE' .. queue .. '   <font color="#8798BA">PRESS M TO LEAVE</font>'
end

function MatchUI:_buildBoard()
	self.boardPanel = UIKit.new("Frame", {
		Name = "TaggerTimes",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 120),
		Size = UDim2.fromOffset(250, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = self.hudRoot,
	}, {
		UIKit.corner(12),
		UIKit.stroke(C.Cyan, 0.6, 1),
		UIKit.padding(10, 10),
		UIKit.new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
		UIKit.label({
			Text = "TIME AS TAGGER",
			TextSize = 13,
			TextColor3 = C.Cyan,
			Size = UDim2.new(1, 0, 0, 16),
			LayoutOrder = -2,
		}),
		UIKit.label({
			Text = "Least time wins the most GraviCoins",
			FontFace = UIKit.Fonts.Medium,
			TextSize = 11,
			TextColor3 = C.Muted,
			Size = UDim2.new(1, 0, 0, 18),
			LayoutOrder = -1,
		}),
	})
	self.board = {}
end

-- One row per player, in the order given.
function MatchUI:_setBoard(board)
	for _, entry in self.board do
		entry.row:Destroy()
	end
	self.board = {}
	for _, item in board do
		local row = UIKit.new("Frame", {
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundTransparency = 1,
			Parent = self.boardPanel,
		})
		table.insert(self.board, {
			userId = item.userId,
			time = item.time,
			credit = item.credit or 0, -- final results arrive with it already applied
			row = row,
			place = UIKit.label({
				Text = "",
				FontFace = UIKit.Fonts.Heavy,
				TextSize = 15,
				TextColor3 = C.Muted,
				Size = UDim2.fromOffset(22, 26),
				Parent = row,
			}),
			nameLabel = UIKit.label({
				RichText = true,
				Text = levelTag(item.userId, 11) .. item.name,
				TextSize = 15,
				TextColor3 = if item.userId == player.UserId then C.Cyan else C.Text,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Size = UDim2.fromOffset(110, 26),
				Position = UDim2.fromOffset(24, 0),
				Parent = row,
			}),
			reward = UIKit.label({
				Text = "",
				TextSize = 13,
				TextColor3 = C.Gold,
				TextXAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.fromOffset(34, 26),
				Position = UDim2.fromOffset(136, 0),
				Parent = row,
			}),
			timeLabel = UIKit.label({
				Text = "0:00",
				FontFace = UIKit.Fonts.Heavy,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.fromOffset(56, 26),
				Position = UDim2.new(1, -56, 0, 0),
				Parent = row,
			}),
		})
	end
	self.nextBoardRefresh = 0
end

-- Live standings: the current tagger's clock keeps running since taggerSince.
function MatchUI:_refreshBoard(now: number)
	for _, entry in self.board do
		entry.live = entry.time
		if entry.userId == self.taggerUserId and self.taggerSince and now > self.taggerSince then
			entry.live += now - self.taggerSince
		end
		entry.live = math.max(0, entry.live - entry.credit)
	end
	rank(self.board, function(entry)
		return entry.live
	end)
	for index, entry in self.board do
		-- what this place would pay if the round ended now (place reward + finishing bonus)
		local coins = (self.placeRewards[entry.rank] or 0) + self.finishReward
		entry.row.LayoutOrder = index
		entry.place.Text = tostring(entry.rank)
		entry.reward.Text = if coins > 0 then "+" .. coins else ""
		entry.timeLabel.Text = formatElapsed(entry.live)
		entry.timeLabel.TextColor3 = if entry.userId == self.taggerUserId then C.Orange else C.Text
	end
end

function MatchUI:_buildBanner()
	self.banner = UIKit.label({
		Name = "Banner",
		Text = "",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 64,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		TextStrokeColor3 = C.Background,
		Size = UDim2.fromOffset(1000, 76),
		Position = UDim2.fromOffset(140, 200),
		Visible = false,
		Parent = self.hudRoot,
	})
	self.bannerScale = UIKit.new("UIScale", { Parent = self.banner })
	self.subBanner = UIKit.label({
		Name = "SubBanner",
		Text = "",
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		TextStrokeColor3 = C.Background,
		Size = UDim2.fromOffset(1000, 30),
		Position = UDim2.fromOffset(140, 280),
		Visible = false,
		Parent = self.hudRoot,
	})
end

-- Spin --------------------------------------------------------------------------------

function MatchUI:_playSpin(data)
	self.spinToken += 1
	local token = self.spinToken
	local names = data.names
	local isTagger = data.userIds[data.taggerIndex] == player.UserId

	self.spinTitle.Text = "CHOOSING THE TAGGER"
	local lobbyText = if data.size == 2 then "1V1" else ("%d PLAYER LOBBY"):format(data.size)
	self.spinInfo.Text = ("%s   -   THE TAGGER GETS +%d%% SPEED"):format(lobbyText, percent(data.taggerSpeed))
	self.result.Visible = false
	self.reelMarkerStroke.Color = C.Cyan

	for _, child in self.reelList:GetChildren() do
		child:Destroy()
	end
	-- one extra cycle past the landing spot so the row under the pick is never empty
	local total = #names * (REEL_CYCLES + 1)
	local labels = {}
	for index = 1, total do
		local userId = data.userIds[(index - 1) % #names + 1]
		labels[index] = UIKit.label({
			RichText = true,
			Text = levelTag(userId, 18) .. names[(index - 1) % #names + 1],
			FontFace = UIKit.Fonts.Heavy,
			TextSize = 28,
			TextColor3 = if userId == player.UserId then C.Cyan else C.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(1, -40, 0, ROW),
			Position = UDim2.fromOffset(20, (index - 1) * ROW),
			ZIndex = 2,
			Parent = self.reelList,
		})
	end
	self.reelList.Size = UDim2.new(1, 0, 0, total * ROW)
	-- entry i sits in the middle row when the list is at y = ROW - (i - 1) * ROW
	local target = #names * (REEL_CYCLES - 1) + data.taggerIndex
	self.reelList.Position = UDim2.fromOffset(0, ROW)

	self.spin.Visible = true
	local spinTime = math.max(data.duration - REVEAL_TIME, 2)
	local tween = UIKit.tween(
		self.reelList,
		spinTime,
		{ Position = UDim2.fromOffset(0, ROW - (target - 1) * ROW) },
		Enum.EasingStyle.Quint,
		Enum.EasingDirection.Out
	)
	tween.Completed:Connect(function()
		if token ~= self.spinToken or not self.spin.Visible then
			return
		end
		labels[target].TextColor3 = C.Orange
		self.reelMarkerStroke.Color = C.Orange
		self.spinTitle.Text = names[data.taggerIndex] .. " IS THE TAGGER"

		self.resultTitle.Text = if isTagger then "YOU ARE THE TAGGER" else "YOU ARE A RUNNER"
		self.resultTitle.TextColor3 = if isTagger then C.Orange else C.Cyan
		self.resultInfo.Text = if isTagger
			then ("You're %d%% faster, and your first %d seconds as tagger don't count. Tag someone!"):format(
				percent(data.taggerSpeed),
				data.firstTaggerCredit or 0
			)
			else "Run! Don't be the tagger when the timer hits zero."
		self.result.Visible = true
		self.resultScale.Scale = 0.6
		UIKit.tween(self.resultScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
end

-- Round -------------------------------------------------------------------------------

function MatchUI:_setTagger(userId: number, name: string)
	self.taggerUserId = userId
	self.isTagger = userId == player.UserId
	self.roleLabel.Text = if self.isTagger then "YOU'RE IT" else "RUNNER"
	self.roleLabel.TextColor3 = if self.isTagger then C.Orange else C.Cyan
	self.roundStroke.Color = if self.isTagger then C.Orange else C.Cyan
	self.itLabel.Text = if self.isTagger
		then ("+%d%% SPEED - TAG SOMEONE!"):format(percent(self.round.taggerSpeed))
		else "IT: " .. name
end

function MatchUI:_showBanner(text: string, color: Color3, subText: string?, duration: number?)
	self.bannerToken += 1
	local token = self.bannerToken
	self.banner.Text = text
	self.banner.TextColor3 = color
	self.banner.Visible = true
	self.bannerScale.Scale = 0.7
	UIKit.tween(self.bannerScale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	self.subBanner.Text = subText or ""
	self.subBanner.Visible = subText ~= nil
	if duration then
		task.delay(duration, function()
			if token == self.bannerToken then
				self.banner.Visible = false
				self.subBanner.Visible = false
			end
		end)
	end
end

function MatchUI:_hideBanner()
	self.bannerToken += 1
	self.banner.Visible = false
	self.subBanner.Visible = false
end

function MatchUI:_startRound(data)
	self.spinToken += 1
	self.spin.Visible = false
	self.round = data
	self.released = false
	self.placeRewards = data.placeRewards or {}
	self.finishReward = data.finishReward or 0
	self.taggerSince = data.releaseAt -- the tagger's clock starts once they're released
	self:_setTagger(data.taggerUserId, data.taggerName)
	self:_setBoard(data.board)
	self.roundPanel.Visible = true
	self.boardPanel.Visible = true
	if self.menu.isOpen then
		self.menu:Close()
	end
end

function MatchUI:_onTagged(data)
	if not self.round then
		return
	end
	self.taggerSince = data.taggerSince
	self:_setBoard(data.board)
	self:_setTagger(data.taggerUserId, data.taggerName)
	if self.isTagger then
		local sub = if data.byName
			then ("Tagged by %s - you can't tag them back for %ds"):format(data.byName, data.immunity or 0)
			else "The tagger left - it's you now"
		self:_showBanner("YOU'RE IT!", C.Orange, sub, 2)
	elseif data.byUserId == player.UserId then
		self:_showBanner(
			"TAGGED!",
			C.Cyan,
			("%s is IT now - you're safe from them for %ds"):format(data.taggerName, data.immunity or 0),
			2
		)
	else
		self:_showBanner(data.taggerName .. " IS IT", C.Text, nil, 1.5)
	end
end

function MatchUI:_endRound(data)
	if not self.round then
		return
	end
	self.round.ended = true
	self.timerLabel.Text = "0:00"

	-- final standings come from the server, already ranked
	self:_setBoard(data.results)
	local mine = nil
	for index, entry in self.board do
		local result = data.results[index]
		entry.row.LayoutOrder = index
		entry.place.Text = tostring(result.place)
		entry.reward.Text = if result.coins > 0 then "+" .. result.coins else ""
		entry.timeLabel.Text = formatElapsed(result.time)
		entry.timeLabel.TextColor3 = C.Text
		if result.userId == player.UserId then
			mine = result
		end
	end
	if mine then
		self:_showBanner(ordinal(mine.place) .. " PLACE", if mine.place <= 3 then C.Gold else C.Text, formatElapsed(mine.time) .. " as tagger")
	end
	if self.pendingRewards then
		self:_showRewards(self.pendingRewards)
		self.pendingRewards = nil
	end
end

-- Rewards panel ----------------------------------------------------------------------

function MatchUI:_buildRewards()
	local panel = UIKit.panel({
		Name = "Rewards",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 326),
		Size = UDim2.fromOffset(560, 212),
		Visible = false,
		Parent = self.hudRoot,
	})
	self.rewardsPanel = panel
	local coin = UIKit.coinIcon(26)
	coin.Position = UDim2.fromOffset(20, 18)
	coin.Parent = panel
	self.rewardCoins = UIKit.label({
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 24,
		TextColor3 = C.Gold,
		Size = UDim2.fromOffset(240, 30),
		Position = UDim2.fromOffset(54, 16),
		Parent = panel,
	})
	self.rewardXP = UIKit.label({
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 24,
		TextColor3 = C.Cyan,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(240, 30),
		Position = UDim2.new(1, -260, 0, 16),
		Parent = panel,
	})
	self.rewardCoinDetail = UIKit.label({
		FontFace = UIKit.Fonts.Medium,
		TextSize = 13,
		TextColor3 = C.Muted,
		Size = UDim2.fromOffset(260, 18),
		Position = UDim2.fromOffset(20, 50),
		Parent = panel,
	})
	self.rewardXPDetail = UIKit.label({
		FontFace = UIKit.Fonts.Medium,
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(260, 18),
		Position = UDim2.new(1, -280, 0, 50),
		Parent = panel,
	})
	self.levelText = UIKit.label({
		RichText = true,
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 17,
		Size = UDim2.fromOffset(320, 22),
		Position = UDim2.fromOffset(20, 84),
		Parent = panel,
	})
	self.xpText = UIKit.label({
		TextSize = 13,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(200, 22),
		Position = UDim2.new(1, -220, 0, 84),
		Parent = panel,
	})
	local track = UIKit.new("Frame", {
		Size = UDim2.new(1, -40, 0, 12),
		Position = UDim2.fromOffset(20, 112),
		BackgroundColor3 = C.Background,
		Parent = panel,
	}, { UIKit.corner(6) })
	self.xpFill = UIKit.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = C.Cyan,
		Parent = track,
	}, { UIKit.corner(6) })
	self.levelUpText = UIKit.label({
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 18,
		TextColor3 = C.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 26),
		Position = UDim2.fromOffset(20, 138),
		Visible = false,
		Parent = panel,
	})
	-- reaching a new rank, and the exclusive rewards it unlocked
	self.rankUpText = UIKit.label({
		RichText = true,
		FontFace = UIKit.Fonts.Heavy,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -40, 0, 24),
		Position = UDim2.fromOffset(20, 170),
		Visible = false,
		Parent = panel,
	}, nil)
	UIKit.new("UITextSizeConstraint", { MaxTextSize = 18, Parent = self.rankUpText })
end

-- "60 base  -  VIP +25%  -  2x Coin Boost"
local function rewardDetail(base: number, unit: string, bonuses: { string }): string
	local parts = { base .. " " .. unit }
	for _, label in bonuses do
		table.insert(parts, label)
	end
	return table.concat(parts, "  -  ")
end

function MatchUI:_setLevelLine(level: number, xpInto: number): number
	local rank = Progression.rankFor(level)
	self.levelText.Text = ('LV %d   <font color="#%s">%s</font>'):format(level, rank.color:ToHex(), string.upper(rank.name))
	local need = Progression.xpToNext(level)
	self.xpText.Text = if level >= Progression.MaxLevel then "MAX LEVEL" else ("%d / %d XP"):format(xpInto, need)
	return need
end

function MatchUI:_showRewards(rewards)
	self.rewardCoins.Text = "+" .. UIKit.formatNumber(rewards.coins) .. " GRAVICOINS"
	self.rewardCoinDetail.Text = rewardDetail(rewards.baseCoins, "base", rewards.coinBonuses)
	self.rewardXP.Text = "+" .. UIKit.formatNumber(rewards.xp) .. " XP"
	self.rewardXPDetail.Text = rewardDetail(rewards.baseXP, "base", rewards.xpBonuses)
	self.levelUpText.Visible = false
	self.rankUpText.Visible = false
	self.rewardsPanel.Visible = true

	-- fill the XP bar from where it was, through any level-ups, to where it is now
	self.rewardToken = (self.rewardToken or 0) + 1
	local token = self.rewardToken
	task.spawn(function()
		local level = rewards.startLevel
		local need = self:_setLevelLine(level, rewards.startXP)
		self.xpFill.Size = UDim2.fromScale(math.clamp(rewards.startXP / need, 0, 1), 1)
		task.wait(0.5)
		while level < rewards.level do
			UIKit.tween(self.xpFill, 0.45, { Size = UDim2.fromScale(1, 1) }).Completed:Wait()
			if token ~= self.rewardToken then
				return
			end
			level += 1
			self:_setLevelLine(level, 0)
			self.xpFill.Size = UDim2.fromScale(0, 1)
			self.levelUpText.Text = ("LEVEL UP!   LV %d   -   +%s GRAVICOINS%s"):format(
				rewards.level,
				UIKit.formatNumber(rewards.levelCoins),
				if rewards.premium then "  (PREMIUM)" else ""
			)
			self.levelUpText.Visible = true
		end
		if token ~= self.rewardToken then
			return
		end
		if rewards.rankUp then
			local rank = Progression.rankFor(rewards.level)
			local unlocked = if rewards.unlocked and #rewards.unlocked > 0
				then "   -   UNLOCKED: " .. string.upper(table.concat(rewards.unlocked, ", "))
				else ""
			self.rankUpText.Text = ('<font color="#%s">NEW RANK: %s!</font><font color="#00FFC8">%s</font>'):format(
				rank.color:ToHex(),
				string.upper(rank.name),
				unlocked
			)
			self.rankUpText.Visible = true
		end
		local finalNeed = self:_setLevelLine(rewards.level, rewards.xpInto)
		UIKit.tween(self.xpFill, 0.6, { Size = UDim2.fromScale(math.clamp(rewards.xpInto / finalNeed, 0, 1), 1) })
	end)
end

function MatchUI:_reset(keepSpin: boolean?)
	if not keepSpin then
		self.spinToken += 1
		self.spin.Visible = false
	end
	self.round = nil
	self.roundPanel.Visible = false
	self.boardPanel.Visible = false
	self.rewardsPanel.Visible = false
	self.rewardToken = (self.rewardToken or 0) + 1
	self:_hideBanner()
end

function MatchUI:_update()
	local round = self.round
	if not round or round.ended then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now >= self.nextBoardRefresh then
		self.nextBoardRefresh = now + 0.2
		self:_refreshBoard(now)
	end
	if now < round.releaseAt then
		local left = math.ceil(round.releaseAt - now)
		self.timerLabel.Text = formatTime(round.endsAt - round.releaseAt)
		self.banner.Text = if self.isTagger then ("RELEASED IN %d"):format(left) else ("RUN! TAGGER RELEASED IN %d"):format(left)
		self.banner.TextColor3 = if self.isTagger then C.Orange else C.Cyan
		self.banner.Visible = true
		return
	end
	if not self.released then
		self.released = true
		self:_showBanner(if self.isTagger then "GO!" else "TAGGER RELEASED!", if self.isTagger then C.Orange else C.Cyan, nil, 1.2)
	end
	local remaining = round.endsAt - now
	self.timerLabel.Text = formatTime(remaining)
	self.timerLabel.TextColor3 = if remaining <= 10 then C.Danger else C.Text
end

return MatchUI
