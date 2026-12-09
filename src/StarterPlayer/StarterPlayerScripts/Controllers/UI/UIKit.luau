--[[
	UIKit
	Shared look and behaviour for every GraviTag menu: palette, fonts, element
	factories, animated buttons and screen transitions. Designed at 1280x720 and
	scaled with a UIScale by the menu controller.
]]

local TweenService = game:GetService("TweenService")

local UIKit = {}

local GOTHAM = "rbxasset://fonts/families/GothamSSm.json"

UIKit.Colors = {
	Background = Color3.fromRGB(6, 9, 18),
	Panel = Color3.fromRGB(11, 17, 32),
	PanelLight = Color3.fromRGB(18, 27, 50),
	Navy = Color3.fromRGB(14, 24, 48),
	Cyan = Color3.fromRGB(0, 210, 255),
	CyanDim = Color3.fromRGB(0, 120, 165),
	Orange = Color3.fromRGB(255, 80, 40),
	Gold = Color3.fromRGB(255, 196, 60),
	Text = Color3.fromRGB(236, 243, 255),
	Muted = Color3.fromRGB(135, 152, 186),
	Locked = Color3.fromRGB(70, 80, 105),
	Success = Color3.fromRGB(60, 230, 140),
	Danger = Color3.fromRGB(255, 85, 70),
}

-- Quiet white outline used on panels, cards and secondary buttons; cyan is kept
-- for the primary action and whatever is selected.
UIKit.HAIRLINE = 0.88

UIKit.Fonts = {
	Heavy = Font.new(GOTHAM, Enum.FontWeight.Heavy),
	Bold = Font.new(GOTHAM, Enum.FontWeight.Bold),
	Medium = Font.new(GOTHAM, Enum.FontWeight.Medium),
}

function UIKit.tween(instance: Instance, duration: number, goal, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	local tween = TweenService:Create(instance, TweenInfo.new(duration, style or Enum.EasingStyle.Quart, direction or Enum.EasingDirection.Out), goal)
	tween:Play()
	return tween
end

-- new("Frame", { Size = ..., Parent = ... }, { children })
function UIKit.new(className: string, props, children)
	local instance = Instance.new(className)
	local parent = nil
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		else
			instance[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function UIKit.corner(radius: number)
	return UIKit.new("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function UIKit.stroke(color: Color3, transparency: number?, thickness: number?)
	return UIKit.new("UIStroke", {
		Color = color,
		Transparency = transparency or 0,
		Thickness = thickness or 1.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function UIKit.padding(x: number, y: number?)
	return UIKit.new("UIPadding", {
		PaddingLeft = UDim.new(0, x),
		PaddingRight = UDim.new(0, x),
		PaddingTop = UDim.new(0, y or x),
		PaddingBottom = UDim.new(0, y or x),
	})
end

function UIKit.label(props)
	local defaults = {
		BackgroundTransparency = 1,
		FontFace = UIKit.Fonts.Bold,
		TextColor3 = UIKit.Colors.Text,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for key, value in props do
		defaults[key] = value
	end
	return UIKit.new("TextLabel", defaults)
end

-- Hairline outline (see HAIRLINE).
function UIKit.hairline()
	return UIKit.stroke(UIKit.Colors.Text, UIKit.HAIRLINE, 1)
end

-- Soft top-to-bottom shading so a surface doesn't read as flat paint.
function UIKit.depth(): UIGradient
	return UIKit.new("UIGradient", {
		Name = "Depth",
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 160, 180)),
		Rotation = 90,
	})
end

-- Panel with rounded corners, depth shading and a hairline edge.
function UIKit.panel(props)
	local defaults = {
		BackgroundColor3 = UIKit.Colors.PanelLight,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
	}
	for key, value in props do
		defaults[key] = value
	end
	return UIKit.new("Frame", defaults, { UIKit.corner(12), UIKit.hairline(), UIKit.depth() })
end

-- Hover feedback for a card: it grows slightly and its outline lights up in
-- `accent`. `stroke` is the card's UIStroke (restored on leave).
function UIKit.hoverLift(card: GuiObject, stroke: UIStroke, accent: Color3)
	local scale = card:FindFirstChild("HoverScale") or UIKit.new("UIScale", { Name = "HoverScale", Parent = card })
	local restColor, restTransparency = stroke.Color, stroke.Transparency
	card.MouseEnter:Connect(function()
		UIKit.tween(scale, 0.18, { Scale = 1.025 }, Enum.EasingStyle.Back)
		UIKit.tween(stroke, 0.18, { Color = accent, Transparency = 0.25 })
	end)
	card.MouseLeave:Connect(function()
		UIKit.tween(scale, 0.18, { Scale = 1 })
		UIKit.tween(stroke, 0.18, { Color = restColor, Transparency = restTransparency })
	end)
end

--[[
	Animated button. options:
	  text, size, position, anchor, color, textColor, strokeColor, textSize,
	  font, layoutOrder, parent, radius
	Returns the TextButton. Use button:SetAttribute("Disabled", true) to grey it out.
]]
function UIKit.button(options)
	local baseColor = options.color or UIKit.Colors.Navy
	local button = UIKit.new("TextButton", {
		Name = options.name or "Button",
		Text = options.text or "",
		Size = options.size or UDim2.fromOffset(200, 48),
		Position = options.position or UDim2.new(),
		AnchorPoint = options.anchor or Vector2.zero,
		BackgroundColor3 = baseColor,
		TextColor3 = options.textColor or UIKit.Colors.Text,
		FontFace = options.font or UIKit.Fonts.Heavy,
		TextSize = options.textSize or 18,
		AutoButtonColor = false,
		LayoutOrder = options.layoutOrder or 0,
		Parent = options.parent,
	}, {
		UIKit.corner(options.radius or 10),
		UIKit.new("UIScale", { Name = "PressScale" }),
	})
	-- hairline at rest, brighter on hover (or a fixed strokeColor)
	local restStroke = if options.strokeColor then 0 else UIKit.HAIRLINE
	local stroke = UIKit.stroke(options.strokeColor or UIKit.Colors.Text, restStroke, 1)
	stroke.Parent = button

	local scale = button.PressScale
	local hovered = false
	local function refresh()
		local disabled = button:GetAttribute("Disabled") == true
		local color = button:GetAttribute("BaseColor") or baseColor
		if disabled then
			UIKit.tween(button, 0.15, { BackgroundColor3 = color:Lerp(UIKit.Colors.Background, 0.45), TextTransparency = 0.45 })
			UIKit.tween(scale, 0.15, { Scale = 1 })
		else
			UIKit.tween(button, 0.15, { BackgroundColor3 = if hovered then color:Lerp(Color3.new(1, 1, 1), 0.12) else color, TextTransparency = 0 })
			UIKit.tween(scale, 0.18, { Scale = if hovered then 1.035 else 1 }, Enum.EasingStyle.Back)
			UIKit.tween(stroke, 0.15, { Transparency = if hovered then (if options.strokeColor then 0 else 0.6) else restStroke })
		end
	end
	button.MouseEnter:Connect(function()
		hovered = true
		refresh()
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		refresh()
	end)
	button.MouseButton1Down:Connect(function()
		if button:GetAttribute("Disabled") ~= true then
			UIKit.tween(scale, 0.08, { Scale = 0.96 })
		end
	end)
	button.MouseButton1Up:Connect(refresh)
	button:GetAttributeChangedSignal("Disabled"):Connect(refresh)
	button:GetAttributeChangedSignal("BaseColor"):Connect(refresh)
	return button
end

-- Connect a click that is ignored while the button is disabled.
function UIKit.onClick(button: GuiButton, callback: () -> ())
	return button.Activated:Connect(function()
		if button:GetAttribute("Disabled") ~= true then
			callback()
		end
	end)
end

-- Small round GraviCoin glyph.
function UIKit.coinIcon(size: number)
	return UIKit.new("Frame", {
		Name = "CoinIcon",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = UIKit.Colors.Gold,
	}, {
		UIKit.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.stroke(Color3.fromRGB(255, 235, 150), 0.2, 1.5),
		UIKit.label({
			Size = UDim2.fromScale(1, 1),
			Text = "G",
			TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = Color3.fromRGB(120, 70, 0),
			FontFace = UIKit.Fonts.Heavy,
			TextSize = math.floor(size * 0.6),
		}),
	})
end

function UIKit.formatNumber(value: number): string
	local text = tostring(math.floor(value))
	local formatted = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

-- Fade + slide a CanvasGroup screen in or out.
function UIKit.showScreen(screen: CanvasGroup, visible: boolean)
	if visible then
		screen.Visible = true
		screen.GroupTransparency = 1
		screen.Position = UDim2.fromOffset(0, 18)
		UIKit.tween(screen, 0.35, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
	else
		local tween = UIKit.tween(screen, 0.2, { GroupTransparency = 1, Position = UDim2.fromOffset(0, -10) }, Enum.EasingStyle.Quad)
		tween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed then
				screen.Visible = false
			end
		end)
	end
end

-- A full-size transparent CanvasGroup used as a menu screen.
function UIKit.screen(name: string, parent: Instance)
	return UIKit.new("CanvasGroup", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		GroupTransparency = 1,
		Parent = parent,
	})
end

-- Selected state for tabs and category lists: a lighter fill, accent-coloured
-- text and an accent bar (under the tab, or down the left of a list entry)
-- instead of a solid colour fill.
function UIKit.setSelected(button: GuiButton, active: boolean, accent: Color3?, vertical: boolean?)
	accent = accent or UIKit.Colors.Cyan
	local bar = button:FindFirstChild("Indicator")
	if not bar then
		-- a UIPadding on the button shifts children too; sit the bar on the real edge
		local padding = button:FindFirstChildOfClass("UIPadding")
		local edge = if padding then -padding.PaddingLeft.Offset else 0
		bar = UIKit.new("Frame", {
			Name = "Indicator",
			AnchorPoint = if vertical then Vector2.new(0, 0.5) else Vector2.new(0.5, 1),
			Position = if vertical then UDim2.new(0, edge, 0.5, 0) else UDim2.new(0.5, 0, 1, 0),
			Size = if vertical then UDim2.new(0, 3, 0.55, 0) else UDim2.new(0.4, 0, 0, 3),
			BorderSizePixel = 0,
			Parent = button,
		}, { UIKit.corner(2) })
	end
	bar.BackgroundColor3 = accent
	bar.Visible = active
	button:SetAttribute("BaseColor", if active then UIKit.Colors.PanelLight else UIKit.Colors.Panel)
	button.TextColor3 = if active then accent else UIKit.Colors.Muted
end

-- Header row: back button + big title, used by every sub-screen.
function UIKit.header(parent: Instance, title: string, subtitle: string?, onBack: () -> ())
	local back = UIKit.button({
		name = "Back",
		text = "<   Back",
		size = UDim2.fromOffset(96, 34),
		position = UDim2.fromOffset(56, 44),
		color = UIKit.Colors.Panel,
		textColor = UIKit.Colors.Muted,
		font = UIKit.Fonts.Bold,
		textSize = 14,
		radius = 8,
		parent = parent,
	})
	back.BackgroundTransparency = 0.3
	UIKit.onClick(back, onBack)
	-- cyan-to-orange accent bar beside the title (the logo's two colours)
	UIKit.new("Frame", {
		Name = "Accent",
		Size = UDim2.fromOffset(4, 62),
		Position = UDim2.fromOffset(56, 98),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = parent,
	}, {
		UIKit.corner(2),
		UIKit.new("UIGradient", {
			Color = ColorSequence.new(UIKit.Colors.Cyan, UIKit.Colors.Orange),
			Rotation = 90,
		}),
	})
	UIKit.label({
		Name = "Title",
		Text = title,
		FontFace = UIKit.Fonts.Heavy,
		TextSize = 40,
		Size = UDim2.fromOffset(700, 46),
		Position = UDim2.fromOffset(72, 94),
		Parent = parent,
	})
	if subtitle then
		UIKit.label({
			Name = "Subtitle",
			Text = subtitle,
			FontFace = UIKit.Fonts.Medium,
			TextColor3 = UIKit.Colors.Muted,
			TextSize = 15,
			Size = UDim2.fromOffset(700, 20),
			Position = UDim2.fromOffset(74, 140),
			Parent = parent,
		})
	end
	return back
end

return UIKit
