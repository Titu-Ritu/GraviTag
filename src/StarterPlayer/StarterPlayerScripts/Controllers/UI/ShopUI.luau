--[[
	ShopUI
	Two clearly separated sections:
	  GRAVICOIN SHOP - cosmetics bought with earned GraviCoins, by category
	  ROBUX STORE    - game passes, GraviCoin packs and boosts (official prompts)

	Robux prices come from MarketplaceService when the product id is configured;
	unconfigured products (id = 0) show COMING SOON and can't be bought.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local Cosmetics = require(GraviTag.Config.CosmeticDefinitions)
local EconomyConfig = require(GraviTag.Config.EconomyConfig)

local UIKit = require(script.Parent.UIKit)
local ItemCard = require(script.Parent.ItemCard)

local C = UIKit.Colors
local player = Players.LocalPlayer

local ShopUI = {}
ShopUI.__index = ShopUI

function ShopUI.new(menu, parent: Instance)
	local self = setmetatable({}, ShopUI)
	self.menu = menu
	self.profile = menu.profile
	self.section = "Coins"
	self.category = Cosmetics.Categories[1].id
	self.priceCache = {}

	self.screen = UIKit.screen("Shop", parent)
	UIKit.header(self.screen, "SHOP", "Everything here is cosmetic. No pay-to-win, ever.", function()
		menu:Show("Main")
	end)

	self:_buildSectionTabs()
	self:_buildCoinSection()
	self:_buildRobuxSection()
	self:_selectSection("Coins")

	self.profile.Changed:Connect(function()
		self:Refresh()
	end)
	return self
end

-- Section switcher ----------------------------------------------------------------

function ShopUI:_buildSectionTabs()
	local tabs = UIKit.new("Frame", {
		Name = "SectionTabs",
		Size = UDim2.fromOffset(520, 46),
		Position = UDim2.fromOffset(56, 176),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.1,
		Parent = self.screen,
	}, { UIKit.corner(12), UIKit.hairline(), UIKit.padding(4) })
	UIKit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), Parent = tabs })

	self.sectionButtons = {}
	for index, entry in { { "Coins", "GraviCoin Shop" }, { "Robux", "Robux Store" } } do
		local button = UIKit.button({
			name = entry[1],
			text = entry[2],
			size = UDim2.fromOffset(254, 38),
			font = UIKit.Fonts.Bold,
			textSize = 15,
			radius = 9,
			layoutOrder = index,
			parent = tabs,
		})
		button:FindFirstChildOfClass("UIStroke").Enabled = false
		UIKit.onClick(button, function()
			self:_selectSection(entry[1])
		end)
		self.sectionButtons[entry[1]] = button
	end
end

function ShopUI:_selectSection(section: string)
	self.section = section
	for key, button in self.sectionButtons do
		UIKit.setSelected(button, key == section, if key == "Robux" then C.Gold else C.Cyan)
	end
	self.coinSection.Visible = section == "Coins"
	self.robuxSection.Visible = section == "Robux"
	self:Refresh()
end

-- GraviCoin section ---------------------------------------------------------------

function ShopUI:_buildCoinSection()
	local section = UIKit.new("Frame", {
		Name = "CoinSection",
		Size = UDim2.fromOffset(1168, 450),
		Position = UDim2.fromOffset(56, 238),
		BackgroundTransparency = 1,
		Parent = self.screen,
	})
	self.coinSection = section

	local sidebar = UIKit.panel({ Name = "Categories", Size = UDim2.fromOffset(214, 450), Parent = section })
	UIKit.padding(10).Parent = sidebar
	UIKit.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sidebar })
	UIKit.label({
		Text = "CATEGORIES",
		TextColor3 = C.Muted,
		TextTransparency = 0.3,
		TextSize = 11,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = 0,
		Parent = sidebar,
	})
	self.categoryButtons = {}
	for index, category in Cosmetics.Categories do
		local button = UIKit.button({
			name = category.id,
			text = category.name,
			size = UDim2.new(1, 0, 0, 42),
			font = UIKit.Fonts.Bold,
			textSize = 15,
			radius = 8,
			layoutOrder = index,
			parent = sidebar,
		})
		button:FindFirstChildOfClass("UIStroke").Enabled = false
		button.TextXAlignment = Enum.TextXAlignment.Left
		UIKit.padding(14, 0).Parent = button
		-- how many items this category has for sale
		local count = 0
		for _, item in Cosmetics.itemsInCategory(category.id) do
			if item.price or item.unlockLevel then
				count += 1
			end
		end
		UIKit.new("Frame", {
			Name = "Count",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.Background,
			BackgroundTransparency = 0.4,
			Parent = button,
		}, {
			UIKit.corner(10),
			UIKit.padding(8, 0),
			UIKit.label({
				Text = tostring(count),
				TextSize = 11,
				TextColor3 = C.Muted,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
			}),
		})
		UIKit.onClick(button, function()
			self.category = category.id
			self:Refresh()
		end)
		self.categoryButtons[category.id] = button
	end

	local grid = UIKit.new("ScrollingFrame", {
		Name = "Grid",
		Size = UDim2.fromOffset(940, 450),
		Position = UDim2.fromOffset(228, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.Muted,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = section,
	}, { UIKit.padding(4) })
	UIKit.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(196, 240),
		CellPadding = UDim2.fromOffset(14, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	self.coinGrid = grid
end

function ShopUI:_confirmPurchase(item)
	self.menu:Confirm(
		("Buy %s for %s GraviCoins?"):format(item.name, UIKit.formatNumber(item.price)),
		"BUY",
		function()
			local result = self.profile:Purchase(item.id)
			self.menu:Toast(result.message, if result.ok then "success" else "error")
		end
	)
end

function ShopUI:_refreshCoinSection()
	for id, button in self.categoryButtons do
		UIKit.setSelected(button, id == self.category, C.Cyan, true)
	end
	for _, child in self.coinGrid:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	-- everything sold for GraviCoins, then the Exclusive rank rewards (earned, never sold)
	local items = {}
	for _, item in Cosmetics.itemsInCategory(self.category) do
		if item.price or item.unlockLevel then
			table.insert(items, item)
		end
	end
	table.sort(items, function(a, b)
		local aKey = a.price or (1e6 + a.unlockLevel)
		local bKey = b.price or (1e6 + b.unlockLevel)
		if aKey ~= bKey then
			return aKey < bKey
		end
		return a.order < b.order
	end)

	local coins = self.profile:Coins()
	for index, item in items do
		if item.unlockLevel then
			local owned = self.profile:Owns(item.id)
			ItemCard.new(item, {
				layoutOrder = index,
				actionText = if owned then "UNLOCKED" else ("REACH LV %d"):format(item.unlockLevel),
				actionStyle = "disabled",
			}).Parent = self.coinGrid
			continue
		end
		local owned = self.profile:Owns(item.id)
		local affordable = coins >= item.price
		local card = ItemCard.new(item, {
			layoutOrder = index,
			price = item.price,
			priceColor = if owned or affordable then C.Gold else C.Danger,
			actionText = if owned then "OWNED" elseif affordable then "BUY" else "NEED MORE COINS",
			actionStyle = if owned or not affordable then "disabled" else "primary",
			onAction = function()
				self:_confirmPurchase(item)
			end,
		})
		card.Parent = self.coinGrid
	end
end

-- Robux section -------------------------------------------------------------------

local CATEGORY_NAMES = {
	Trails = "Trail",
	GravityEffects = "Gravity Effect",
	TagEffects = "Tag Effect",
	Emotes = "Emote",
	Titles = "Title",
}

-- Bold section title with a one-line explanation underneath.
local function sectionHeader(title: string, subtitle: string, order: number, parent: Instance)
	local header = UIKit.new("Frame", {
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	})
	UIKit.label({
		Text = title,
		FontFace = UIKit.Fonts.Heavy,
		TextColor3 = C.Gold,
		TextSize = 17,
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(2, 2),
		Parent = header,
	})
	UIKit.label({
		Text = subtitle,
		FontFace = UIKit.Fonts.Medium,
		TextColor3 = C.Muted,
		TextSize = 13,
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.fromOffset(2, 24),
		Parent = header,
	})
	return header
end

local function gridSection(name: string, cellSize: UDim2, order: number, parent: Instance)
	local frame = UIKit.new("Frame", {
		Name = name,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	})
	UIKit.new("UIGridLayout", {
		CellSize = cellSize,
		CellPadding = UDim2.fromOffset(14, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = frame,
	})
	return frame
end

-- Small rounded tag: "PERMANENT", "+48% BONUS", "BEST VALUE"...
local function chip(text: string, color: Color3, textColor: Color3, parent: Instance, position: UDim2, anchor: Vector2?)
	return UIKit.new("Frame", {
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = position,
		AnchorPoint = anchor or Vector2.zero,
		BackgroundColor3 = color,
		Parent = parent,
	}, {
		UIKit.corner(6),
		UIKit.padding(8, 0),
		UIKit.label({
			Text = text,
			TextSize = 11,
			FontFace = UIKit.Fonts.Heavy,
			TextColor3 = textColor,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})
end

function ShopUI:_buildRobuxSection()
	local scroll = UIKit.new("ScrollingFrame", {
		Name = "RobuxSection",
		Size = UDim2.fromOffset(1168, 450),
		Position = UDim2.fromOffset(56, 238),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.Muted,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = self.screen,
	}, { UIKit.padding(4) })
	UIKit.new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	self.robuxSection = scroll
	self.robuxButtons = {} -- [product] = { button, infoType, kind }

	sectionHeader("GRAVICOIN PACKS", "Bigger packs give more GraviCoins for every Robux.", 1, scroll)
	self.packGrid = gridSection("Packs", UDim2.fromOffset(218, 214), 2, scroll)
	sectionHeader("GAME PASSES", "Buy once, keep forever. Cosmetic items are added to your inventory.", 3, scroll)
	self.passGrid = gridSection("Passes", UDim2.fromOffset(372, 214), 4, scroll)
	sectionHeader("BOOSTS", "Double your match rewards for 30 minutes of match time. Buying again adds more time.", 5, scroll)
	self.boostGrid = gridSection("Boosts", UDim2.fromOffset(372, 170), 6, scroll)

	-- bonus is measured against the smallest pack's GraviCoins per Robux
	local base = EconomyConfig.CoinPacks[1]
	local baseRate = base.amount / base.price
	for index, pack in EconomyConfig.CoinPacks do
		self:_packCard(index, pack, math.round((pack.amount / pack.price / baseRate - 1) * 100))
	end
	for index, pass in EconomyConfig.GamePasses do
		self:_passCard(index, pass)
	end
	for index, boost in EconomyConfig.Boosts do
		self:_boostCard(index, boost)
	end
end

-- Card body shared by every Robux product; `highlight` gives it a gold glow.
function ShopUI:_robuxCardFrame(grid: Instance, order: number, name: string, highlight: boolean)
	local card = UIKit.new("Frame", {
		Name = name,
		BackgroundColor3 = if highlight then C.PanelLight:Lerp(C.Gold, 0.07) else C.PanelLight,
		BackgroundTransparency = 0.08,
		LayoutOrder = order,
		Parent = grid,
	}, { UIKit.corner(12), UIKit.depth() })
	local stroke = if highlight then UIKit.stroke(C.Gold, 0.35, 1) else UIKit.hairline()
	stroke.Parent = card
	UIKit.hoverLift(card, stroke, C.Gold)
	-- warm glow rising from the bottom, stronger on the featured packs
	UIKit.new("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.6),
		BackgroundColor3 = C.Gold,
		BorderSizePixel = 0,
		Parent = card,
	}, {
		UIKit.corner(12),
		UIKit.new("UIGradient", {
			Rotation = -90,
			Transparency = NumberSequence.new(if highlight then 0.82 else 0.92, 1),
		}),
	})
	return card
end

-- One full-width button per card showing the price: "R$ 199", "OWNED" or "COMING SOON".
function ShopUI:_priceButton(card: Frame, product, infoType: Enum.InfoType, kind: string)
	local button = UIKit.button({
		name = "Buy",
		text = "R$ " .. product.price,
		size = UDim2.new(1, -28, 0, 38),
		position = UDim2.new(0, 14, 1, -50),
		color = C.Gold,
		textColor = C.Background,
		textSize = 17,
		radius = 9,
		parent = card,
	})
	if product.id == 0 then
		button.Text = "COMING SOON"
		button:SetAttribute("Disabled", true)
	else
		-- authoritative price (handles regional pricing / later price changes)
		task.spawn(function()
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, product.id, infoType)
			if ok and info and info.PriceInRobux then
				product.livePrice = info.PriceInRobux
				self:_refreshRobuxSection()
			end
		end)
		UIKit.onClick(button, function()
			if infoType == Enum.InfoType.GamePass then
				MarketplaceService:PromptGamePassPurchase(player, product.id)
			else
				MarketplaceService:PromptProductPurchase(player, product.id)
			end
		end)
	end
	self.robuxButtons[product] = { button = button, kind = kind }
	return button
end

function ShopUI:_packCard(order: number, pack, bonus: number)
	local card = self:_robuxCardFrame(self.packGrid, order, pack.key, pack.tag ~= nil)
	if bonus > 0 then
		chip(("+%d%% BONUS"):format(bonus), C.Success, C.Background, card, UDim2.fromOffset(12, 12))
	else
		chip("STARTER", C.PanelLight:Lerp(C.Muted, 0.4), C.Text, card, UDim2.fromOffset(12, 12))
	end
	if pack.tag then
		chip(pack.tag, C.Orange, C.Text, card, UDim2.new(1, -12, 0, 12), Vector2.new(1, 0))
	end
	-- a pile of coins that grows with the pack
	local coins = math.clamp(order, 1, 5)
	local pile = UIKit.new("Frame", {
		Size = UDim2.fromOffset(coins * 18 + 14, 34),
		Position = UDim2.new(0.5, 0, 0, 44),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = card,
	})
	for index = 1, coins do
		local icon = UIKit.coinIcon(30)
		icon.Position = UDim2.fromOffset((index - 1) * 18, if index % 2 == 0 then 4 else 0)
		icon.ZIndex = index
		icon.Parent = pile
	end
	UIKit.label({
		Text = UIKit.formatNumber(pack.amount),
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 30,
		TextColor3 = C.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.fromOffset(0, 86),
		Parent = card,
	})
	UIKit.label({
		Text = "GRAVICOINS",
		TextColor3 = C.Muted,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.fromOffset(0, 120),
		Parent = card,
	})
	self:_priceButton(card, pack, Enum.InfoType.Product, "product")
end

function ShopUI:_passCard(order: number, pass)
	local card = self:_robuxCardFrame(self.passGrid, order, pass.key, false)
	UIKit.label({
		Text = string.upper(pass.name),
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 19,
		Size = UDim2.fromOffset(240, 24),
		Position = UDim2.fromOffset(16, 14),
		Parent = card,
	})
	chip("PERMANENT", C.Gold, C.Background, card, UDim2.new(1, -14, 0, 15), Vector2.new(1, 0))
	UIKit.label({
		Text = pass.description,
		FontFace = UIKit.Fonts.Medium,
		TextColor3 = C.Muted,
		TextSize = 13,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -32, 0, 34),
		Position = UDim2.fromOffset(16, 42),
		Parent = card,
	})
	-- the cosmetics this pass unlocks, in their rarity colors
	local includes = {}
	for _, item in Cosmetics.Items do
		if item.pass == pass.key then
			table.insert(includes, item)
		end
	end
	if #includes > 0 then
		UIKit.label({
			Text = "INCLUDES",
			FontFace = UIKit.Fonts.Heavy,
			TextColor3 = C.Gold,
			TextSize = 11,
			Size = UDim2.fromOffset(200, 14),
			Position = UDim2.fromOffset(16, 82),
			Parent = card,
		})
		for index, item in includes do
			local rarityColor = Cosmetics.RarityColors[item.rarity] or C.Text
			UIKit.label({
				RichText = true,
				Text = ('<font color="#%s">-</font>  %s  <font color="#%s" size="11">%s %s</font>'):format(
					rarityColor:ToHex(),
					item.name,
					rarityColor:ToHex(),
					string.upper(item.rarity),
					string.upper(CATEGORY_NAMES[item.category] or "")
				),
				FontFace = UIKit.Fonts.Bold,
				TextColor3 = C.Text,
				TextSize = 14,
				Size = UDim2.new(1, -32, 0, 18),
				Position = UDim2.fromOffset(16, 82 + index * 18),
				Parent = card,
			})
		end
	end
	self:_priceButton(card, pass, Enum.InfoType.GamePass, "pass")
end

function ShopUI:_boostCard(order: number, boost)
	local card = self:_robuxCardFrame(self.boostGrid, order, boost.key, false)
	UIKit.label({
		Text = string.upper(boost.name),
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 19,
		Size = UDim2.fromOffset(200, 24),
		Position = UDim2.fromOffset(16, 14),
		Parent = card,
	})
	chip(boost.minutes .. " MIN", C.Cyan, C.Background, card, UDim2.new(1, -94, 0, 15), Vector2.new(1, 0))
	chip("STACKS", C.PanelLight:Lerp(C.Muted, 0.4), C.Text, card, UDim2.new(1, -14, 0, 15), Vector2.new(1, 0))
	UIKit.label({
		Text = boost.description,
		FontFace = UIKit.Fonts.Medium,
		TextColor3 = C.Muted,
		TextSize = 13,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -32, 0, 34),
		Position = UDim2.fromOffset(16, 44),
		Parent = card,
	})
	-- how much boosted match time this player has left (filled in by _refreshRobuxSection)
	self.boostStatus = self.boostStatus or {}
	self.boostStatus[boost] = UIKit.label({
		Text = "",
		FontFace = UIKit.Fonts.Heavy,
		TextColor3 = C.Success,
		TextSize = 12,
		Size = UDim2.new(1, -32, 0, 16),
		Position = UDim2.fromOffset(16, 82),
		Parent = card,
	})
	self:_priceButton(card, boost, Enum.InfoType.Product, "product")
end

function ShopUI:_refreshRobuxSection()
	local boosts = self.profile.data and self.profile.data.boosts or {}
	for boost, label in self.boostStatus or {} do
		local seconds = boosts[boost.boost .. "Seconds"] or 0
		label.Text = if seconds > 0
			then ("ACTIVE  -  %d:%02d OF MATCH TIME LEFT"):format(seconds // 60, seconds % 60)
			else ""
	end
	for product, entry in self.robuxButtons or {} do
		local button = entry.button
		if product.id == 0 then
			continue -- stays "COMING SOON"
		end
		if entry.kind == "pass" and self.profile:OwnsPass(product.key) then
			button.Text = "OWNED"
			button:SetAttribute("Disabled", true)
		else
			button.Text = "R$ " .. (product.livePrice or product.price)
			button:SetAttribute("Disabled", false)
		end
	end
end

function ShopUI:Refresh()
	if not self.profile.data then
		return
	end
	if self.section == "Coins" then
		self:_refreshCoinSection()
	else
		self:_refreshRobuxSection()
	end
end

return ShopUI
