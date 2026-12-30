-- Theme.lua — палитра, шрифты и фабрика виджетов в мультяшном стиле.
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local Util = require(script.Parent:WaitForChild("Util"))

local Theme = {}

Theme.Colors = {
	bgTop = "#FFE9D2",
	bgBottom = "#CDE7DB",
	panel = "#FFF9F0",
	panelStroke = "#EAD9C2",
	accent = "#FF8A5C",
	accentDark = "#E56B3F",
	teal = "#3EC9BE",
	tealDark = "#2AA79E",
	purple = "#9B5DE5",
	sunny = "#FFC94D",
	red = "#EF476F",
	green = "#06D6A0",
	text = "#4A4036",
	textSoft = "#9C8B78",
	white = "#FFFFFF",
	boardLight = "#F7E3C1",
	boardDark = "#DEA368",
	boardStroke = "#B9834F",
	highlightMove = "#FFD166",
	pieceWhiteBg = "#FFFDF7",
	pieceWhiteStroke = "#E8D5B7",
	pieceWhiteText = "#7A5C3E",
	pieceBlackBg = "#5B5470",
	pieceBlackStroke = "#463F57",
	pieceBlackText = "#FFF6E8",
	clockActive = "#3EC9BE",
}

-- Все шрифты с поддержкой кириллицы: Gotham в Roblox = Montserrat.
Theme.Fonts = {
	Title = Enum.Font.GothamBlack,
	Header = Enum.Font.GothamBold,
	Body = Enum.Font.GothamBold,
	BodySoft = Enum.Font.Gotham,
}

local function tween(inst, props, duration, style, direction)
	local info = TweenInfo.new(duration or 0.18, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local tw = TweenService:Create(inst, info, props)
	tw:Play()
	return tw
end

Theme.tween = tween

local function corner(inst, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = inst
	return c
end

local function stroke(inst, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromHex(color or Theme.Colors.panelStroke)
	s.Thickness = thickness or 1.5
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function gradient(inst, color1, color2, rotation)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.fromHex(color1), Color3.fromHex(color2))
	g.Rotation = rotation or 90
	g.Parent = inst
	return g
end

Theme.corner = corner
Theme.stroke = stroke
Theme.gradient = gradient

function Theme.frame(parent, size, pos, color, radius)
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos or UDim2.fromScale(0, 0)
	f.BackgroundColor3 = Color3.fromHex(color or Theme.Colors.panel)
	f.BorderSizePixel = 0
	f.Parent = parent
	corner(f, radius or 12)
	return f
end

function Theme.label(parent, text, size, pos, color, font, radius)
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = pos or UDim2.fromScale(0, 0)
	l.BackgroundColor3 = Color3.fromHex(color or Theme.Colors.panel)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = Color3.fromHex(Theme.Colors.text)
	l.Font = font or Theme.Fonts.Body
	l.TextScaled = false
	l.BorderSizePixel = 0
	l.Parent = parent
	if radius then
		l.TextXAlignment = Enum.TextXAlignment.Left
	end
	return l
end

function Theme.button(parent, text, size, pos, opts)
	opts = opts or {}
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos or UDim2.fromScale(0, 0)
	b.BackgroundColor3 = Color3.fromHex(opts.color or Theme.Colors.accent)
	b.Text = text
	b.Font = opts.font or Theme.Fonts.Body
	b.TextSize = opts.textSize or 18
	b.TextColor3 = Color3.fromHex(opts.textColor or "#FFFFFF")
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Parent = parent
	corner(b, opts.radius or 12)
	stroke(b, opts.stroke or "#00000000", 0, 1)
	if opts.strokeColor then
		stroke(b, opts.strokeColor, 2, 0.15)
	end
	local base = b.Size
	b.MouseEnter:Connect(function()
		tween(b, { Size = base + UDim2.fromOffset(2, 2) }, 0.12)
	end)
	b.MouseLeave:Connect(function()
		tween(b, { Size = base }, 0.12)
	end)
	b.MouseButton1Down:Connect(function()
		tween(b, { Size = base - UDim2.fromOffset(2, 2) }, 0.08)
	end)
	b.MouseButton1Up:Connect(function()
		tween(b, { Size = base }, 0.08)
	end)
	return b
end

function Theme.pill(parent, text, color, size)
	local p = Instance.new("Frame")
	p.Size = size or UDim2.fromOffset(0, 22)
	p.BackgroundColor3 = Color3.fromHex(color or Theme.Colors.teal)
	p.BorderSizePixel = 0
	p.Parent = parent
	corner(p, 11)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = text
	l.Font = Theme.Fonts.Body
	l.TextSize = 12
	l.TextColor3 = Color3.fromHex("#FFFFFF")
	l.BorderSizePixel = 0
	l.Parent = p
	return p
end

-- Круглый аватар с буквой
function Theme.avatar(parent, colorHex, text, size)
	local s = size or 44
	local a = Instance.new("Frame")
	a.Size = UDim2.fromOffset(s, s)
	a.BackgroundColor3 = Color3.fromHex(colorHex or Theme.Colors.accent)
	a.BorderSizePixel = 0
	a.Parent = parent
	corner(a, math.floor(s / 2))
	stroke(a, "#FFFFFF", 2, 0.2)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = text
	l.Font = Theme.Fonts.Header
	l.TextSize = math.floor(s * 0.5)
	l.TextColor3 = Color3.fromHex("#FFFFFF")
	l.BorderSizePixel = 0
	l.Parent = a
	return a
end

-- Звук через SoundService (встроенные звуки Roblox)
local soundCache = {}
function Theme.playSound(name, pitch)
	local id = Util.Sounds[name]
	if not id then
		return
	end
	local snd = soundCache[name]
	if not snd then
		snd = Instance.new("Sound")
		snd.SoundId = id
		snd.Name = "ThemeSound_" .. name
		snd.Parent = SoundService
		soundCache[name] = snd
	end
	local clone = snd:Clone()
	clone.PlaybackSpeed = pitch or 1
	clone.Volume = 0.5
	clone.Parent = SoundService
	clone:Play()
	task.delay(3, function()
		if clone then
			clone:Destroy()
		end
	end)
end

function Theme.winJingle()
	Theme.playSound("Win", 1)
	task.delay(0.15, function()
		Theme.playSound("Win", 1.25)
	end)
	task.delay(0.3, function()
		Theme.playSound("Win", 1.5)
	end)
end

return Theme
