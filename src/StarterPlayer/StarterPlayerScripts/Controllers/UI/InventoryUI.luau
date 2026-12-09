--[[
	InventoryUI
	Classic inventory: one tab per cosmetic category, a grid of the items you
	own, and a loadout panel. The equipped item in each category shows EQUIPPED.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage:WaitForChild("GraviTag").Config.CosmeticDefinitions)

local UIKit = require(script.Parent.UIKit)
local ItemCard = require(script.Parent.ItemCard)

local C = UIKit.Colors

local InventoryUI = {}
InventoryUI.__index = InventoryUI

function InventoryUI.new(menu, parent: Instance)
	local self = setmetatable({}, InventoryUI)
	self.menu = menu
	self.profile = menu.profile
	self.category = Cosmetics.Categories[1].id

	self.screen = UIKit.screen("Inventory", parent)
	UIKit.header(self.screen, "INVENTORY", "Everything you own, by category. Pick one to equip it.", function()
		menu:Show("Main")
	end)

	self:_buildTabs()
	self:_buildGrid()
	self:_buildLoadout()

	self.profile.Changed:Connect(function()
		self:Refresh()
	end)
	return self
end

function InventoryUI:_buildTabs()
	local tabs = UIKit.new("Frame", {
		Name = "Tabs",
		Size = UDim2.fromOffset(840, 44),
		Position = UDim2.fromOffset(56, 176),
		BackgroundTransparency = 1,
		Parent = self.screen,
	})
	UIKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = tabs,
	})
	self.tabButtons = {}
	for index, category in Cosmetics.Categories do
		local button = UIKit.button({
			name = category.id,
			text = category.name,
			size = UDim2.fromOffset(160, 40),
			font = UIKit.Fonts.Bold,
			textSize = 14,
			radius = 8,
			layoutOrder = index,
			parent = tabs,
		})
		UIKit.onClick(button, function()
			self.category = category.id
			self:Refresh()
		end)
		self.tabButtons[category.id] = button
	end
end

function InventoryUI:_buildGrid()
	self.countLabel = UIKit.label({
		Name = "Count",
		TextColor3 = C.Muted,
		TextTransparency = 0.2,
		TextSize = 12,
		Size = UDim2.fromOffset(400, 18),
		Position = UDim2.fromOffset(58, 228),
		Parent = self.screen,
	})
	local grid = UIKit.new("ScrollingFrame", {
		Name = "Grid",
		Size = UDim2.fromOffset(840, 432),
		Position = UDim2.fromOffset(52, 252),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.Muted,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = self.screen,
	}, { UIKit.padding(4) })
	UIKit.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(196, 240),
		CellPadding = UDim2.fromOffset(14, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	self.grid = grid
end

function InventoryUI:_buildLoadout()
	local panel = UIKit.panel({
		Name = "Loadout",
		Size = UDim2.fromOffset(312, 452),
		Position = UDim2.fromOffset(912, 232),
		Parent = self.screen,
	})
	UIKit.padding(18).Parent = panel
	UIKit.new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = panel })
	UIKit.label({
		Text = "Loadout",
		FontFace = UIKit.Fonts.Bold,
		TextSize = 18,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 0,
		Parent = panel,
	})
	self.loadoutRows = {}
	for index, category in Cosmetics.Categories do
		local row = UIKit.new("Frame", {
			Name = category.id,
			Size = UDim2.new(1, 0, 0, 60),
			BackgroundColor3 = C.PanelLight,
			BackgroundTransparency = 0.4,
			LayoutOrder = index,
			Parent = panel,
		}, { UIKit.corner(8) })
		-- colour tile in the equipped item's colours (filled in by Refresh)
		local swatch = UIKit.new("Frame", {
			Name = "Swatch",
			Size = UDim2.fromOffset(36, 36),
			Position = UDim2.fromOffset(12, 12),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = row,
		}, { UIKit.corner(8), UIKit.stroke(C.Text, 0.85, 1) })
		local swatchGradient = UIKit.new("UIGradient", { Rotation = 35, Parent = swatch })
		UIKit.label({
			Text = string.upper(category.name),
			TextColor3 = C.Muted,
			TextTransparency = 0.2,
			TextSize = 11,
			Size = UDim2.fromOffset(200, 14),
			Position = UDim2.fromOffset(60, 12),
			Parent = row,
		})
		local name = UIKit.label({
			Name = "ItemName",
			Text = "-",
			TextSize = 16,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.fromOffset(200, 20),
			Position = UDim2.fromOffset(60, 28),
			Parent = row,
		})
		self.loadoutRows[category.id] = { swatch = swatchGradient, name = name }
	end
end

-- Last tile in the grid while there's more to collect: a shortcut to the Shop.
function InventoryUI:_shopCard(order: number)
	local card = UIKit.new("TextButton", {
		Name = "FindMore",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.15,
		LayoutOrder = order,
		Parent = self.grid,
	}, { UIKit.corner(12) })
	local stroke = UIKit.stroke(C.Cyan, 0.7, 1)
	stroke.Parent = card
	UIKit.hoverLift(card, stroke, C.Cyan)
	UIKit.label({
		Text = "+",
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 44,
		TextColor3 = C.Cyan,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 50),
		Position = UDim2.fromOffset(0, 70),
		Parent = card,
	})
	UIKit.label({
		Text = "Find more in the Shop",
		FontFace = UIKit.Fonts.Bold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.fromOffset(0, 126),
		Parent = card,
	})
	UIKit.label({
		Text = "New items every update",
		FontFace = UIKit.Fonts.Medium,
		TextSize = 12,
		TextColor3 = C.Muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.fromOffset(0, 148),
		Parent = card,
	})
	UIKit.onClick(card, function()
		self.menu:Show("Shop")
	end)
end

function InventoryUI:_equip(item)
	local result = self.profile:Equip(item.id)
	if not result.ok then
		self.menu:Toast(result.message, "error")
	end
end

function InventoryUI:Refresh()
	local data = self.profile.data
	if not data then
		return
	end

	for id, button in self.tabButtons do
		UIKit.setSelected(button, id == self.category)
	end

	for _, child in self.grid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local owned = {}
	local total = 0
	for _, item in Cosmetics.itemsInCategory(self.category) do
		total += 1
		if data.owned[item.id] then
			table.insert(owned, item)
		end
	end
	table.sort(owned, function(a, b)
		local aEquipped, bEquipped = data.equipped[a.category] == a.id, data.equipped[b.category] == b.id
		if aEquipped ~= bEquipped then
			return aEquipped
		end
		local ra, rb = Cosmetics.RarityOrder[a.rarity], Cosmetics.RarityOrder[b.rarity]
		if ra ~= rb then
			return ra > rb
		end
		return a.order < b.order
	end)
	self.countLabel.Text = ("%d / %d COLLECTED"):format(#owned, total)

	for index, item in owned do
		local equipped = data.equipped[item.category] == item.id
		local card = ItemCard.new(item, {
			layoutOrder = index,
			highlight = equipped,
			actionText = if equipped then "EQUIPPED" else "EQUIP",
			actionStyle = if equipped then "equipped" else "secondary",
			onAction = function()
				self:_equip(item)
			end,
		})
		card.Parent = self.grid
	end
	if #owned < total then
		self:_shopCard(#owned + 1)
	end

	for categoryId, row in self.loadoutRows do
		local item = Cosmetics.ById[data.equipped[categoryId]]
		row.name.Text = if item then item.name else "None"
		row.swatch.Color = if item
			then ColorSequence.new(item.color, item.color2 or item.color)
			else ColorSequence.new(C.Locked)
	end
end

return InventoryUI
