--[[
	ItemCard
	Cosmetic card shared by the Shop and Inventory:
	preview (a character showing the trail / gravity effect / tag effect / emote,
	a swatch otherwise), rarity, name, optional GraviCoin price and an action area.
	Clicking one of those previews opens it large (TrailPreview.zoom).

	options:
	  price        number?   show a coin price row
	  priceColor   Color3?
	  actionText   string
	  actionStyle  "primary" | "secondary" | "equipped" | "disabled"
	  onAction     function?
	  highlight    boolean   cyan outline (equipped)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage:WaitForChild("GraviTag").Config.CosmeticDefinitions)
local UIKit = require(script.Parent.UIKit)
local TrailPreview = require(script.Parent.TrailPreview)
local EffectPreview = require(script.Parent.EffectPreview)
local EmotePreview = require(script.Parent.EmotePreview)

-- categories whose cards show a 3D scene that can be clicked to zoom
local SCENE_CATEGORIES = { Trails = true, GravityEffects = true, TagEffects = true, Emotes = true }

local C = UIKit.Colors

local CATEGORY_LABELS = {
	Trails = "TRAIL",
	GravityEffects = "GRAVITY FX",
	TagEffects = "TAG FX",
	Emotes = "EMOTE",
	Titles = "TITLE",
}

local ItemCard = {}

local function buildPreview(item, parent)
	local preview = UIKit.new("Frame", {
		Name = "Preview",
		Size = UDim2.fromOffset(172, 100),
		Position = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		Parent = parent,
	}, { UIKit.corner(10) })

	if item.category == "Titles" then
		preview.BackgroundColor3 = C.Background
		-- same color -> color2 gradient as the title above the player
		local title = UIKit.label({
			Size = UDim2.fromScale(1, 1),
			Text = string.upper(item.name),
			TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			FontFace = UIKit.Fonts.Heavy,
			TextSize = 18,
			TextWrapped = true,
			Parent = preview,
		})
		UIKit.new("UIGradient", { Color = ColorSequence.new(item.color, item.color2), Parent = title })
		UIKit.stroke(item.color, 0.6, 1).Parent = preview
	elseif SCENE_CATEGORIES[item.category] then
		TrailPreview.stage(item, preview)
		if item.category == "Trails" then
			TrailPreview.build(item, preview)
		elseif item.category == "Emotes" then
			EmotePreview.build(item, preview)
		else
			EffectPreview.build(item, preview)
		end

		-- the whole preview is a button that opens the zoom view
		local zoomButton = UIKit.new("TextButton", {
			Name = "Zoom",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = preview,
		})
		-- only shown on hover, so the grid stays quiet
		local hint = UIKit.label({
			Text = "CLICK TO ZOOM",
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
			Size = UDim2.fromOffset(100, 14),
			Position = UDim2.new(1, -106, 0, 6),
			Parent = preview,
		})
		local edge = UIKit.stroke(item.color, 1, 1.5)
		edge.Parent = preview
		zoomButton.MouseEnter:Connect(function()
			UIKit.tween(hint, 0.15, { TextTransparency = 0, TextStrokeTransparency = 0.7 })
			UIKit.tween(edge, 0.15, { Transparency = 0.2 })
		end)
		zoomButton.MouseLeave:Connect(function()
			UIKit.tween(hint, 0.15, { TextTransparency = 1, TextStrokeTransparency = 1 })
			UIKit.tween(edge, 0.15, { Transparency = 1 })
		end)
		zoomButton.Activated:Connect(function()
			TrailPreview.zoom(item)
		end)
	else
		UIKit.new("UIGradient", {
			Color = ColorSequence.new(item.color, item.color2),
			Rotation = 35,
			Parent = preview,
		})
		-- diagonal light streak so swatches read as "energy" rather than flat paint
		UIKit.new("Frame", {
			Size = UDim2.new(0, 26, 2, 0),
			Position = UDim2.new(0.62, 0, -0.5, 0),
			Rotation = 25,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.8,
			BorderSizePixel = 0,
			Parent = preview,
		})
	end

	-- thin rarity-coloured strip along the bottom of the preview
	UIKit.new("Frame", {
		Name = "RarityStrip",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 3),
		BackgroundColor3 = Cosmetics.RarityColors[item.rarity] or C.Muted,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = preview,
	})
	UIKit.label({
		Text = CATEGORY_LABELS[item.category] or "",
		Size = UDim2.fromOffset(120, 16),
		Position = UDim2.fromOffset(8, 78),
		TextSize = 11,
		TextColor3 = Color3.new(1, 1, 1),
		TextTransparency = 0.15,
		TextStrokeTransparency = 0.6,
		Parent = preview,
	})
	return preview
end

function ItemCard.new(item, options)
	local rarityColor = Cosmetics.RarityColors[item.rarity] or C.Muted
	local card = UIKit.new("Frame", {
		Name = item.id,
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = 0.08,
		LayoutOrder = options.layoutOrder or item.order,
	}, { UIKit.corner(12), UIKit.depth() })
	-- hairline normally; cyan when equipped. Hovering lights it in the rarity colour.
	local outline = if options.highlight then UIKit.stroke(C.Cyan, 0.2, 1.5) else UIKit.hairline()
	outline.Parent = card
	UIKit.hoverLift(card, outline, if options.highlight then C.Cyan else rarityColor)
	-- faint rarity glow rising from the bottom of the card
	UIKit.new("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.6),
		BackgroundColor3 = rarityColor,
		BorderSizePixel = 0,
		Parent = card,
	}, {
		UIKit.corner(12),
		UIKit.new("UIGradient", {
			Rotation = -90,
			Transparency = NumberSequence.new(0.86, 1),
		}),
	})

	buildPreview(item, card)

	UIKit.label({
		Name = "Rarity",
		Text = string.upper(item.rarity),
		TextColor3 = rarityColor,
		TextSize = 11,
		Size = UDim2.fromOffset(172, 14),
		Position = UDim2.fromOffset(12, 120),
		Parent = card,
	})
	UIKit.label({
		Name = "ItemName",
		Text = item.name,
		TextSize = 16,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromOffset(172, 22),
		Position = UDim2.fromOffset(12, 136),
		Parent = card,
	})

	if options.price then
		local row = UIKit.new("Frame", {
			Name = "Price",
			Size = UDim2.fromOffset(172, 22),
			Position = UDim2.fromOffset(12, 164),
			BackgroundTransparency = 1,
			Parent = card,
		}, {
			UIKit.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
			}),
		})
		UIKit.coinIcon(18).Parent = row
		UIKit.label({
			Text = UIKit.formatNumber(options.price),
			TextColor3 = options.priceColor or C.Gold,
			TextSize = 17,
			FontFace = UIKit.Fonts.Heavy,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 20),
			LayoutOrder = 2,
			Parent = row,
		})
	end

	local style = options.actionStyle or "primary"
	if style == "equipped" then
		UIKit.new("Frame", {
			Name = "Action",
			Size = UDim2.fromOffset(172, 32),
			Position = UDim2.fromOffset(12, 196),
			BackgroundColor3 = C.Cyan,
			BackgroundTransparency = 0.85,
			Parent = card,
		}, {
			UIKit.corner(8),
			UIKit.label({
				Size = UDim2.fromScale(1, 1),
				Text = options.actionText or "EQUIPPED",
				TextXAlignment = Enum.TextXAlignment.Center,
				TextColor3 = C.Cyan,
				FontFace = UIKit.Fonts.Bold,
				TextSize = 14,
			}),
		})
	else
		local button = UIKit.button({
			name = "Action",
			text = options.actionText or "",
			-- quiet button; a cyan label marks the one you can act on (BUY)
			size = UDim2.fromOffset(172, 32),
			position = UDim2.fromOffset(12, 196),
			color = C.PanelLight,
			textColor = if style == "primary" then C.Cyan else C.Text,
			font = UIKit.Fonts.Bold,
			textSize = 14,
			radius = 8,
			parent = card,
		})
		if style == "disabled" then
			button:SetAttribute("Disabled", true)
		end
		if options.onAction then
			UIKit.onClick(button, options.onAction)
		end
	end
	return card
end

return ItemCard
