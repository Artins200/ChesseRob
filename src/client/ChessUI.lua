-- ChessUI.lua — весь интерфейс игры: меню, выбор бота, друзья, доска, часы.
local Theme = require(script.Parent:WaitForChild("Theme"))
local Util = require(script.Parent:WaitForChild("Util"))
local BotData = require(script.Parent:WaitForChild("BotData"))
local Chess = require(script.Parent:WaitForChild("Chess"))

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = {}

UI.api = nil
UI.client = nil

local BOARD = 560
local SQ = BOARD / 8

local S = {} -- экраны и панели
local board = {
	squares = {},
	pieces = {},
	coords = {},
}
local selection = { sq = -1, targets = {} }
local lastHighlights = {}

----------------------------------------------------------------
-- Инициализация
----------------------------------------------------------------

-- Каждый блок интерфейса строится отдельно: ошибка в одном не должна
-- оставлять игрока без меню. Текст ошибки печатается в Output.
local function build(name, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("[ChesseRob UI] ошибка в блоке '" .. name .. "': " .. tostring(err))
	end
	return ok
end

function UI.init(api, client)
	UI.api = api
	UI.client = client
	if not build("каркас", UI.buildRoot) then
		return
	end
	build("главное меню", UI.buildMainMenu)
	build("выбор бота", UI.buildBotScreen)
	build("друзья", UI.buildFriendsScreen)
	build("партия", UI.buildGameScreen)
	build("помощь", UI.buildHelp)
	build("уведомления", UI.buildToasts)
	build("масштаб", UI.fitScale)
	UI.showMain()
end

-- экраны (большие панели) отдельно от прочих элементов в S,
-- чтобы переключение экранов не трогало подписи и списки
local screens = {}

local function screen(name, parent, size)
	local f = Theme.frame(parent, size, UDim2.fromScale(0.5, 0.5), Theme.Colors.panel, 20)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Visible = false -- показывается через showOnly, не все сразу
	Theme.stroke(f, Theme.Colors.panelStroke, 2, 0)
	S[name] = f
	screens[name] = f
	return f
end

function UI.buildRoot()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ChessRobGui"
	gui.ResetOnSpawn = true
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	UI.gui = gui

	local container = Instance.new("Frame")
	container.Name = "Container"
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundTransparency = 1
	container.Parent = gui
	UI.container = container

	local scale = Instance.new("UIScale")
	scale.Name = "UIScale"
	scale.Scale = 1
	scale.Parent = container
	UI.scale = scale

	-- фон
	local bg = Instance.new("Frame")
	bg.Name = "Background"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromHex(Theme.Colors.bgTop)
	bg.BorderSizePixel = 0
	bg.Parent = container
	Theme.gradient(bg, Theme.Colors.bgTop, Theme.Colors.bgBottom, 90)
	-- мультяшные облачка-пятна
	local blobs = {
		{ "#FFD93D", 120, 0.12, 0.18, 0.35 },
		{ "#FF8A5C", 90, 0.85, 0.12, 0.28 },
		{ "#3EC9BE", 110, 0.75, 0.85, 0.3 },
		{ "#9B5DE5", 80, 0.2, 0.9, 0.25 },
	}
	for _, b in ipairs(blobs) do
		local f = Instance.new("Frame")
		f.Size = UDim2.fromOffset(b[2], b[2])
		f.Position = UDim2.fromScale(b[3], b[4])
		f.BackgroundColor3 = Color3.fromHex(b[1])
		f.BackgroundTransparency = 0.82
		f.BorderSizePixel = 0
		f.Parent = bg
		Theme.corner(f, math.floor(b[2] / 2))
	end
end

function UI.fitScale()
	local gui = UI.gui
	local function update()
		local abs = gui.AbsoluteSize
		local s = math.min((abs.X - 20) / 980, (abs.Y - 20) / 740)
		s = Util.clamp(s, 0.5, 1.15)
		UI.scale.Scale = s
	end
	update()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
end

local function showOnly(name)
	for key, f in pairs(screens) do
		f.Visible = (key == name)
	end
end

function UI.showMain()
	showOnly("main")
end

function UI.showBots()
	UI.refreshBotList(UI.client.tier or "all")
	showOnly("bots")
end

function UI.showFriends()
	UI.refreshFriends()
	showOnly("friends")
end

function UI.showGame()
	showOnly("game")
end

function UI.isFriendsVisible()
	return S.friends ~= nil and S.friends.Visible
end

function UI.setGamePlayers(white, black, myColor)
	local opp = myColor == "w" and black or white
	local me = myColor == "w" and white or black
	if opp then
		S.topName.Text = opp.name or "Соперник"
		S.topElo.Text = "Эло " .. tostring(opp.elo or 1200) .. (opp.isBot and " • бот" or "")
		local l = S.topAvatar:FindFirstChildWhichIsA("TextLabel", true)
		if l then
			l.Text = string.sub(opp.name or "?", 1, 1)
		end
	end
	if me then
		S.bottomName.Text = me.name or "Вы"
		S.bottomElo.Text = "Эло " .. tostring(me.elo or 1200)
		local l = S.bottomAvatar:FindFirstChildWhichIsA("TextLabel", true)
		if l then
			l.Text = string.sub(me.name or "?", 1, 1)
		end
	end
end

----------------------------------------------------------------
-- Главное меню
----------------------------------------------------------------

function UI.buildMainMenu()
	local m = screen("main", UI.container, UDim2.fromOffset(480, 560))

	local title = Theme.label(m, "ШАХМАТЫ", UDim2.new(1, 0, 0, 52), UDim2.new(0, 0, 0, 18), nil, Theme.Fonts.Title)
	title.TextColor3 = Color3.fromHex(Theme.Colors.text)
	Theme.gradient(title, Theme.Colors.accent, Theme.Colors.purple, 0)
	local sub = Theme.label(m, "ChessRob • боты • друзья • рейтинг", UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0, 78), nil, Theme.Fonts.BodySoft)
	sub.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)

	-- карточка игрока
	local card = Theme.frame(m, UDim2.new(1, -40, 0, 84), UDim2.new(0, 20, 0, 112), "#FFFFFF", 16)
	Theme.stroke(card, Theme.Colors.panelStroke, 1.5, 0.2)
	S.playerAvatar = Theme.avatar(card, Theme.Colors.teal, "?", 52)
	S.playerAvatar.Position = UDim2.fromOffset(14, 16)
	S.playerName = Theme.label(card, "...", UDim2.fromOffset(220, 24), UDim2.fromOffset(78, 10), nil, Theme.Fonts.Body)
	S.playerName.TextColor3 = Color3.fromHex(Theme.Colors.text)
	S.playerElo = Theme.label(card, "Эло: 1200", UDim2.fromOffset(220, 20), UDim2.fromOffset(78, 34), nil, Theme.Fonts.BodySoft)
	S.playerElo.TextColor3 = Color3.fromHex(Theme.Colors.accentDark)
	S.playerStats = Theme.label(card, "0 • 0 • 0", UDim2.fromOffset(220, 20), UDim2.fromOffset(78, 54), nil, Theme.Fonts.BodySoft)
	S.playerStats.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)

	-- контроль времени
	local tcLabel = Theme.label(m, "Контроль времени", UDim2.new(1, -40, 0, 18), UDim2.new(0, 20, 0, 208), nil, Theme.Fonts.BodySoft)
	tcLabel.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)
	S.tcChips = {}
	local chipRow = Instance.new("Frame")
	chipRow.Size = UDim2.new(1, -40, 0, 34)
	chipRow.Position = UDim2.fromOffset(20, 230)
	chipRow.BackgroundTransparency = 1
	chipRow.Parent = m
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = chipRow
	for i, tc in ipairs(Util.TimeControls) do
		local chip = Theme.button(chipRow, tc.label, UDim2.fromOffset(66, 34), UDim2.fromScale(0, 0), {
			color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 14, radius = 10,
			strokeColor = Theme.Colors.panelStroke,
		})
		chip.LayoutOrder = i
		chip.MouseButton1Click:Connect(function()
			UI.client.tc = tc.id
			UI.refreshTcChips()
			Theme.playSound("Notify", 1.4)
		end)
		S.tcChips[tc.id] = chip
	end

	-- второстепенные кнопки (меньше, чтобы не перегружать экран)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -40, 0, 46)
	row.Position = UDim2.fromOffset(20, 392)
	row.BackgroundTransparency = 1
	row.Parent = m
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.Padding = UDim.new(0, 10)
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Parent = row

	local botsBtn = Theme.button(row, "Выбрать бота", UDim2.new(0.5, -5, 1, 0), UDim2.fromScale(0, 0), {
		color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 16, radius = 14, strokeColor = Theme.Colors.panelStroke,
	})
	botsBtn.LayoutOrder = 1
	botsBtn.MouseButton1Click:Connect(function()
		Theme.playSound("Notify", 1)
		UI.showBots()
	end)

	local friendsBtn = Theme.button(row, "Друзья", UDim2.new(0.5, -5, 1, 0), UDim2.fromScale(0, 0), {
		color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 16, radius = 14, strokeColor = Theme.Colors.panelStroke,
	})
	friendsBtn.LayoutOrder = 2
	friendsBtn.MouseButton1Click:Connect(function()
		Theme.playSound("Notify", 1)
		UI.showFriends()
	end)

	local help = Theme.button(m, "Как играть", UDim2.new(1, -40, 0, 40), UDim2.fromOffset(20, 450), {
		color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 16, radius = 12,
		strokeColor = Theme.Colors.panelStroke,
	})
	help.MouseButton1Click:Connect(function()
		Theme.playSound("Notify", 1.2)
		S.help.Visible = true
	end)

	local hint = Theme.label(m, "27 ботов: от гроссмейстеров до смешных", UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 0, 502), nil, Theme.Fonts.BodySoft)
	hint.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)
	hint.TextXAlignment = Enum.TextXAlignment.Center

	-- главная кнопка «ИГРАТЬ» — в конце, отдельно защищена
	if not build("кнопка ИГРАТЬ", UI.buildHeroPlay, m, UDim2.new(1, -40, 0, 84), UDim2.fromOffset(20, 290)) then
		-- запасная простая кнопка, чтобы игру всегда можно было начать
		local fallback = Theme.button(m, "ИГРАТЬ", UDim2.new(1, -40, 0, 84), UDim2.fromOffset(20, 290), {
			color = "#2EBE4B", textSize = 36, radius = 24,
		})
		fallback.MouseButton1Click:Connect(function()
			UI.api.onQuickPlay()
		end)
	end
end

-- Большая мультяшная зелёная кнопка: тень, объём, блик, обводка, подпись с контуром.
function UI.buildHeroPlay(parent, size, pos)
	local SHADOW, TOP, BOTTOM, RIM = "#16612B", "#8CF57A", "#2EBE4B", "#11541F"

	-- тёмная «подложка» под кнопкой (даёт объём)
	local shadow = Theme.frame(parent, size, pos + UDim2.fromOffset(0, 7), SHADOW, 24)

	-- сама кнопка: градиент сверху вниз и толстая обводка
	local body = Instance.new("TextButton")
	body.Size = size
	body.Position = pos
	body.BackgroundColor3 = Color3.fromHex(BOTTOM)
	body.Text = ""
	body.AutoButtonColor = false
	body.BorderSizePixel = 0
	body.ZIndex = 2
	body.Parent = parent
	Theme.corner(body, 24)
	Theme.gradient(body, TOP, BOTTOM, 90)
	Theme.stroke(body, RIM, 4, 0)

	-- блик сверху (глянец в мультяшном стиле)
	local gloss = Theme.frame(body, UDim2.new(1, -28, 0.42, 0), UDim2.fromOffset(14, 9), "#FFFFFF", 18)
	gloss.BackgroundTransparency = 0.6
	gloss.ZIndex = 3

	-- подпись
	local label = Theme.label(body, "ИГРАТЬ", UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 14), nil, Theme.Fonts.Title)
	label.TextSize = 38
	label.TextColor3 = Color3.fromHex("#FFFFFF")
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.ZIndex = 4
	local labelStroke = Instance.new("UIStroke")
	labelStroke.Color = Color3.fromHex(RIM)
	labelStroke.Thickness = 3
	labelStroke.Parent = label

	local sub = Theme.label(body, "быстрая партия с ботом по вашему уровню", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 56), nil, Theme.Fonts.Body)
	sub.TextSize = 14
	sub.TextColor3 = Color3.fromHex("#EFFFE9")
	sub.TextXAlignment = Enum.TextXAlignment.Center
	sub.ZIndex = 4

	-- анимации: лёгкий подъём при наведении, «вдавливание» при нажатии
	body.MouseEnter:Connect(function()
		Theme.tween(body, { Position = pos - UDim2.fromOffset(0, 3) }, 0.12)
		Theme.tween(shadow, { Position = pos + UDim2.fromOffset(0, 10) }, 0.12)
	end)
	body.MouseLeave:Connect(function()
		Theme.tween(body, { Position = pos }, 0.12)
		Theme.tween(shadow, { Position = pos + UDim2.fromOffset(0, 7) }, 0.12)
	end)
	body.MouseButton1Down:Connect(function()
		Theme.tween(body, { Position = pos + UDim2.fromOffset(0, 6) }, 0.06)
		Theme.tween(shadow, { Position = pos + UDim2.fromOffset(0, 8) }, 0.06)
	end)
	body.MouseButton1Up:Connect(function()
		Theme.tween(body, { Position = pos }, 0.08)
		Theme.tween(shadow, { Position = pos + UDim2.fromOffset(0, 7) }, 0.08)
	end)
	body.MouseButton1Click:Connect(function()
		Theme.playSound("Notify", 1.3)
		UI.api.onQuickPlay()
	end)

	UI.heroPlay = body
	return body
end

function UI.refreshTcChips()
	for id, chip in pairs(S.tcChips or {}) do
		local active = (UI.client.tc == id)
		chip.BackgroundColor3 = Color3.fromHex(active and Theme.Colors.accent or "#FFFFFF")
		chip.TextColor3 = Color3.fromHex(active and "#FFFFFF" or Theme.Colors.text)
	end
end

function UI.setPlayerCard(data)
	local name = data.name or "Игрок"
	if S.playerAvatar then
		local letter = string.sub(name, 1, 1)
		local l = S.playerAvatar:FindFirstChildWhichIsA("TextLabel", true)
		if l then
			l.Text = letter
		end
	end
	if S.playerName then
		S.playerName.Text = name
	end
	if S.playerElo then
		S.playerElo.Text = "Эло: " .. tostring(data.elo or 1200)
	end
	if S.playerStats then
		S.playerStats.Text = string.format("Победы %d • Ничьи %d • Поражения %d",
			data.wins or 0, data.draws or 0, data.losses or 0)
	end
end

----------------------------------------------------------------
-- Экран выбора бота
----------------------------------------------------------------

function UI.buildBotScreen()
	local b = screen("bots", UI.container, UDim2.fromOffset(780, 600))
	local back = Theme.button(b, "← Меню", UDim2.fromOffset(110, 36), UDim2.fromOffset(16, 14), {
		color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 15, radius = 10, strokeColor = Theme.Colors.panelStroke,
	})
	back.MouseButton1Click:Connect(function()
		Theme.playSound("Notify", 1)
		UI.showMain()
	end)
	local title = Theme.label(b, "Выбери бота", UDim2.fromOffset(300, 30), UDim2.fromOffset(140, 14), nil, Theme.Fonts.Header)
	title.TextColor3 = Color3.fromHex(Theme.Colors.text)
	S.botTc = Theme.label(b, "", UDim2.fromOffset(200, 20), UDim2.fromOffset(600, 20), nil, Theme.Fonts.BodySoft)
	S.botTc.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)

	-- вкладки категорий
	S.tierTabs = {}
	local tabRow = Instance.new("Frame")
	tabRow.Size = UDim2.new(1, -32, 0, 34)
	tabRow.Position = UDim2.fromOffset(16, 52)
	tabRow.BackgroundTransparency = 1
	tabRow.Parent = b
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabRow
	for i, tier in ipairs(BotData.Tiers) do
		local tab = Theme.button(tabRow, tier.name, UDim2.fromOffset(0, 32), UDim2.fromScale(0, 0), {
			color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 13, radius = 10, strokeColor = Theme.Colors.panelStroke,
		})
		tab.LayoutOrder = i
		tab.Size = UDim2.fromOffset(0, 32)
		tab.MouseButton1Click:Connect(function()
			UI.client.tier = tier.id
			UI.refreshBotList(tier.id)
			Theme.playSound("Notify", 1.2)
		end)
		S.tierTabs[tier.id] = tab
	end

	-- сетка карточек
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -32, 1, -100)
	scroll.Position = UDim2.fromOffset(16, 94)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = Color3.fromHex(Theme.Colors.accent)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.Parent = b
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(240, 210)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	S.botGrid = scroll
end

function UI.refreshBotList(tier)
	for _, child in ipairs(S.botGrid:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for id, tab in pairs(S.tierTabs or {}) do
		local active = (id == tier)
		tab.BackgroundColor3 = Color3.fromHex(active and Theme.Colors.accent or "#FFFFFF")
		tab.TextColor3 = Color3.fromHex(active and "#FFFFFF" or Theme.Colors.text)
	end
	local tc = Util.timeControl(UI.client.tc)
	if S.botTc then
		S.botTc.Text = "Контроль: " .. tc.label .. " (" .. tc.name .. ")"
	end
	local order = 0
	for _, bot in ipairs(BotData.Bots) do
		if tier == "all" or bot.tier == tier then
			order = order + 1
			UI.makeBotCard(S.botGrid, bot, order)
		end
	end
end

function UI.makeBotCard(parent, bot, order)
	local card = Theme.frame(parent, UDim2.fromOffset(240, 210), UDim2.fromScale(0, 0), "#FFFFFF", 16)
	card.LayoutOrder = order
	Theme.stroke(card, Theme.Colors.panelStroke, 1.5, 0.2)
	local av = Theme.avatar(card, bot.color, string.sub(bot.name, 1, 1), 50)
	av.Position = UDim2.fromOffset(12, 12)
	local name = Theme.label(card, bot.name, UDim2.fromOffset(160, 22), UDim2.fromOffset(72, 10), nil, Theme.Fonts.Header)
	name.TextColor3 = Color3.fromHex(Theme.Colors.text)
	local elo = Theme.label(card, "Эло " .. tostring(bot.elo), UDim2.fromOffset(160, 18), UDim2.fromOffset(72, 32), nil, Theme.Fonts.BodySoft)
	elo.TextColor3 = Color3.fromHex(Theme.Colors.accentDark)
	local tag = Theme.pill(card, bot.tag or "", bot.color, UDim2.fromOffset(0, 22))
	tag.Position = UDim2.fromOffset(72, 54)
	local desc = Theme.label(card, bot.desc or "", UDim2.fromOffset(216, 54), UDim2.fromOffset(12, 70), nil, Theme.Fonts.BodySoft)
	desc.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)
	desc.TextWrapped = true
	desc.TextSize = 13
	local btn = Theme.button(card, "В игру", UDim2.new(1, -24, 0, 38), UDim2.fromOffset(12, 150), {
		color = bot.color, textSize = 16, radius = 12,
	})
	btn.MouseButton1Click:Connect(function()
		Theme.playSound("Notify", 1)
		UI.api.onPlayBot(bot.id)
	end)
end

----------------------------------------------------------------
-- Экран друзей
----------------------------------------------------------------

function UI.buildFriendsScreen()
	local f = screen("friends", UI.container, UDim2.fromOffset(780, 600))
	local back = Theme.button(f, "← Меню", UDim2.fromOffset(110, 36), UDim2.fromOffset(16, 14), {
		color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 15, radius = 10, strokeColor = Theme.Colors.panelStroke,
	})
	back.MouseButton1Click:Connect(function()
		Theme.playSound("Notify", 1)
		UI.showMain()
	end)
	local title = Theme.label(f, "Друзья и игроки", UDim2.fromOffset(400, 30), UDim2.fromOffset(140, 14), nil, Theme.Fonts.Header)
	title.TextColor3 = Color3.fromHex(Theme.Colors.text)

	local tc = Util.timeControl(UI.client.tc)
	S.friendsTc = Theme.label(f, "Контроль: " .. tc.label, UDim2.fromOffset(220, 20), UDim2.fromOffset(580, 20), nil, Theme.Fonts.BodySoft)
	S.friendsTc.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)

	-- добавление друга
	local input = Instance.new("TextBox")
	input.Size = UDim2.fromOffset(240, 38)
	input.Position = UDim2.fromOffset(16, 56)
	input.BackgroundColor3 = Color3.fromHex("#FFFFFF")
	input.Text = ""
	input.PlaceholderText = "Имя игрока в Roblox"
	input.Font = Theme.Fonts.Body
	input.TextSize = 15
	input.TextColor3 = Color3.fromHex(Theme.Colors.text)
	input.PlaceholderColor3 = Color3.fromHex(Theme.Colors.textSoft)
	input.BorderSizePixel = 0
	input.ClearTextOnFocus = false
	input.Parent = f
	Theme.corner(input, 10)
	Theme.stroke(input, Theme.Colors.panelStroke, 1.5, 0)
	local add = Theme.button(f, "Добавить", UDim2.fromOffset(110, 38), UDim2.fromOffset(266, 56), {
		color = Theme.Colors.teal, textSize = 15, radius = 10,
	})
	add.MouseButton1Click:Connect(function()
		local name = Util.trim(input.Text)
		if name ~= "" then
			UI.api.onAddFriend(name)
			input.Text = ""
		end
	end)

	-- два списка
	local leftTitle = Theme.label(f, "Мои друзья", UDim2.fromOffset(340, 22), UDim2.fromOffset(16, 106), nil, Theme.Fonts.Body)
	leftTitle.TextColor3 = Color3.fromHex(Theme.Colors.text)
	local rightTitle = Theme.label(f, "Игроки на сервере", UDim2.fromOffset(360, 22), UDim2.fromOffset(410, 106), nil, Theme.Fonts.Body)
	rightTitle.TextColor3 = Color3.fromHex(Theme.Colors.text)

	local left = Instance.new("ScrollingFrame")
	left.Size = UDim2.fromOffset(360, 420)
	left.Position = UDim2.fromOffset(16, 132)
	left.BackgroundColor3 = Color3.fromHex("#FFFFFF")
	left.BackgroundTransparency = 0.05
	left.BorderSizePixel = 0
	left.ScrollBarThickness = 8
	left.AutomaticCanvasSize = Enum.AutomaticSize.Y
	left.CanvasSize = UDim2.fromScale(0, 0)
	left.Parent = f
	Theme.corner(left, 14)
	Theme.stroke(left, Theme.Colors.panelStroke, 1.5, 0.2)
	local leftLayout = Instance.new("UIListLayout")
	leftLayout.Padding = UDim.new(0, 6)
	leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	leftLayout.Parent = left
	S.friendsList = left

	local right = Instance.new("ScrollingFrame")
	right.Size = UDim2.fromOffset(360, 420)
	right.Position = UDim2.fromOffset(404, 132)
	right.BackgroundColor3 = Color3.fromHex("#FFFFFF")
	right.BackgroundTransparency = 0.05
	right.BorderSizePixel = 0
	right.ScrollBarThickness = 8
	right.AutomaticCanvasSize = Enum.AutomaticSize.Y
	right.CanvasSize = UDim2.fromScale(0, 0)
	right.Parent = f
	Theme.corner(right, 14)
	Theme.stroke(right, Theme.Colors.panelStroke, 1.5, 0.2)
	local rightLayout = Instance.new("UIListLayout")
	rightLayout.Padding = UDim.new(0, 6)
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Parent = right
	S.playersList = right
end

local function isOnline(uid)
	for _, p in ipairs(UI.client.players or {}) do
		if p.uid == uid then
			return p
		end
	end
	return nil
end

function UI.refreshFriends()
	if not S.friendsList then
		return
	end
	for _, c in ipairs(S.friendsList:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for _, c in ipairs(S.playersList:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local tc = Util.timeControl(UI.client.tc)
	if S.friendsTc then
		S.friendsTc.Text = "Контроль: " .. tc.label
	end

	local order = 0
	for _, fr in ipairs(UI.client.friends or {}) do
		order = order + 1
		local row = Theme.frame(S.friendsList, UDim2.new(1, -12, 0, 52), UDim2.fromScale(0, 0), "#FFF9F0", 12)
		row.LayoutOrder = order
		Theme.stroke(row, Theme.Colors.panelStroke, 1, 0.3)
		local online = isOnline(fr.uid)
		local av = Theme.avatar(row, online and Theme.Colors.teal or "#B9B0A5", string.sub(fr.name or "?", 1, 1), 36)
		av.Position = UDim2.fromOffset(8, 8)
		local nm = Theme.label(row, fr.name or "?", UDim2.fromOffset(180, 20), UDim2.fromOffset(52, 4), nil, Theme.Fonts.Body)
		nm.TextColor3 = Color3.fromHex(Theme.Colors.text)
		local st = Theme.label(row, online and "в сети" or "не в сети", UDim2.fromOffset(180, 16), UDim2.fromOffset(52, 24), nil, Theme.Fonts.BodySoft)
		st.TextColor3 = Color3.fromHex(online and Theme.Colors.green or Theme.Colors.textSoft)
		if online then
			local ch = Theme.button(row, "Вызвать", UDim2.fromOffset(80, 30), UDim2.fromOffset(236, 11), {
				color = online.busy and "#D8CDBF" or Theme.Colors.accent, textSize = 13, radius = 9,
			})
			ch.MouseButton1Click:Connect(function()
				if not online.busy then
					UI.api.onChallenge(fr.uid)
				end
			end)
		end
		local rm = Theme.button(row, "✕", UDim2.fromOffset(30, 30), UDim2.fromOffset(318, 11), {
			color = "#FFFFFF", textColor = Theme.Colors.red, textSize = 14, radius = 9, strokeColor = Theme.Colors.panelStroke,
		})
		rm.MouseButton1Click:Connect(function()
			UI.api.onRemoveFriend(fr.uid)
		end)
	end

	order = 0
	for _, p in ipairs(UI.client.players or {}) do
		if p.uid ~= UI.client.myUid then
			order = order + 1
			local row = Theme.frame(S.playersList, UDim2.new(1, -12, 0, 52), UDim2.fromScale(0, 0), "#FFF9F0", 12)
			row.LayoutOrder = order
			Theme.stroke(row, Theme.Colors.panelStroke, 1, 0.3)
			local av = Theme.avatar(row, Theme.Colors.purple, string.sub(p.name or "?", 1, 1), 36)
			av.Position = UDim2.fromOffset(8, 8)
			local nm = Theme.label(row, p.name or "?", UDim2.fromOffset(200, 20), UDim2.fromOffset(52, 4), nil, Theme.Fonts.Body)
			nm.TextColor3 = Color3.fromHex(Theme.Colors.text)
			local st = Theme.label(row, p.busy and "в партии" or ("эло " .. tostring(p.elo or 1200)), UDim2.fromOffset(200, 16), UDim2.fromOffset(52, 24), nil, Theme.Fonts.BodySoft)
			st.TextColor3 = Color3.fromHex(p.busy and Theme.Colors.textSoft or Theme.Colors.accentDark)
			local ch = Theme.button(row, "Вызвать", UDim2.fromOffset(92, 30), UDim2.fromOffset(254, 11), {
				color = p.busy and "#D8CDBF" or Theme.Colors.teal, textSize = 13, radius = 9,
			})
			ch.MouseButton1Click:Connect(function()
				if not p.busy then
					UI.api.onChallenge(p.uid)
				end
			end)
		end
	end
end

----------------------------------------------------------------
-- Игровой экран
----------------------------------------------------------------

function UI.buildGameScreen()
	local g = screen("game", UI.container, UDim2.fromOffset(940, 730))

	-- верхняя панель (соперник)
	S.topCard = Theme.frame(g, UDim2.new(1, -24, 0, 56), UDim2.fromOffset(12, 10), "#FFFFFF", 14)
	Theme.stroke(S.topCard, Theme.Colors.panelStroke, 1.5, 0.2)
	S.topAvatar = Theme.avatar(S.topCard, Theme.Colors.red, "?", 40)
	S.topAvatar.Position = UDim2.fromOffset(10, 8)
	S.topName = Theme.label(S.topCard, "Соперник", UDim2.fromOffset(300, 22), UDim2.fromOffset(60, 6), nil, Theme.Fonts.Body)
	S.topName.TextColor3 = Color3.fromHex(Theme.Colors.text)
	S.topElo = Theme.label(S.topCard, "", UDim2.fromOffset(300, 18), UDim2.fromOffset(60, 28), nil, Theme.Fonts.BodySoft)
	S.topElo.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)
	S.topClock = Theme.label(S.topCard, "0:00.0", UDim2.fromOffset(140, 34), UDim2.new(1, -150, 0, 11), nil, Theme.Fonts.Header)
	S.topClock.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)
	S.topClock.TextXAlignment = Enum.TextXAlignment.Right

	-- доска
	local boardFrame = Theme.frame(g, UDim2.fromOffset(604, 604), UDim2.fromOffset(12, 74), "#B9834F", 18)
	Theme.stroke(boardFrame, Theme.Colors.boardStroke, 3, 0)
	S.boardFrame = boardFrame
	local squaresLayer = Instance.new("Frame")
	squaresLayer.Size = UDim2.fromOffset(BOARD, BOARD)
	squaresLayer.Position = UDim2.fromOffset(22, 22)
	squaresLayer.BackgroundTransparency = 1
	squaresLayer.Parent = boardFrame
	S.squaresLayer = squaresLayer
	local hlLayer = Instance.new("Frame")
	hlLayer.Size = UDim2.fromOffset(BOARD, BOARD)
	hlLayer.Position = UDim2.fromOffset(22, 22)
	hlLayer.BackgroundTransparency = 1
	hlLayer.ZIndex = 2
	hlLayer.Parent = boardFrame
	S.hlLayer = hlLayer
	local pieceLayer = Instance.new("Frame")
	pieceLayer.Size = UDim2.fromOffset(BOARD, BOARD)
	pieceLayer.Position = UDim2.fromOffset(22, 22)
	pieceLayer.BackgroundTransparency = 1
	pieceLayer.ZIndex = 3
	pieceLayer.Parent = boardFrame
	S.pieceLayer = pieceLayer

	-- клетки
	for sq = 0, 63 do
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(SQ, SQ)
		btn.BackgroundColor3 = Color3.fromHex(Theme.Colors.boardLight)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.Parent = squaresLayer
		btn.MouseButton1Click:Connect(function()
			UI.api.onSquare(sq)
		end)
		btn.MouseEnter:Connect(function()
			if selection.sq < 0 then
				btn.BackgroundTransparency = 0.15
			end
		end)
		btn.MouseLeave:Connect(function()
			btn.BackgroundTransparency = 0
		end)
		board.squares[sq] = btn
	end
	UI.applyOrientation()

	-- координаты
	board.coords = {}
	for i = 0, 7 do
		local file = Theme.label(boardFrame, "", UDim2.fromOffset(20, 16), UDim2.fromScale(0, 0), nil, Theme.Fonts.BodySoft)
		file.TextColor3 = Color3.fromHex("#FFF3E0")
		file.TextXAlignment = Enum.TextXAlignment.Center
		local rank = Theme.label(boardFrame, "", UDim2.fromOffset(16, 20), UDim2.fromScale(0, 0), nil, Theme.Fonts.BodySoft)
		rank.TextColor3 = Color3.fromHex("#FFF3E0")
		rank.TextXAlignment = Enum.TextXAlignment.Center
		board.coords[i] = { file = file, rank = rank }
	end
	UI.updateCoords()

	-- правая панель
	local panel = Theme.frame(g, UDim2.fromOffset(300, 604), UDim2.fromOffset(632, 74), "#FFFFFF", 16)
	Theme.stroke(panel, Theme.Colors.panelStroke, 1.5, 0.2)

	local moveTitle = Theme.label(panel, "Ходы", UDim2.fromOffset(100, 22), UDim2.fromOffset(12, 8), nil, Theme.Fonts.Body)
	moveTitle.TextColor3 = Color3.fromHex(Theme.Colors.text)
	local moves = Instance.new("ScrollingFrame")
	moves.Size = UDim2.new(1, -24, 1, -220)
	moves.Position = UDim2.fromOffset(12, 34)
	moves.BackgroundColor3 = Color3.fromHex("#FFF9F0")
	moves.BorderSizePixel = 0
	moves.ScrollBarThickness = 6
	moves.AutomaticCanvasSize = Enum.AutomaticSize.Y
	moves.CanvasSize = UDim2.fromScale(0, 0)
	moves.Parent = panel
	Theme.corner(moves, 10)
	Theme.stroke(moves, Theme.Colors.panelStroke, 1, 0.3)
	local movesLayout = Instance.new("UIListLayout")
	movesLayout.Padding = UDim.new(0, 2)
	movesLayout.SortOrder = Enum.SortOrder.LayoutOrder
	movesLayout.Parent = moves
	S.movesList = moves

	local btnResign = Theme.button(panel, "Сдаться", UDim2.new(1, -24, 0, 40), UDim2.fromOffset(12, 408), {
		color = Theme.Colors.red, textSize = 16, radius = 12,
	})
	btnResign.MouseButton1Click:Connect(function()
		UI.api.onResign()
	end)
	local btnDraw = Theme.button(panel, "Предложить ничью", UDim2.new(1, -24, 0, 40), UDim2.fromOffset(12, 456), {
		color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 15, radius = 12, strokeColor = Theme.Colors.panelStroke,
	})
	btnDraw.MouseButton1Click:Connect(function()
		UI.api.onOfferDraw()
	end)
	local btnFlip = Theme.button(panel, "Перевернуть доску", UDim2.new(1, -24, 0, 40), UDim2.fromOffset(12, 504), {
		color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 15, radius = 12, strokeColor = Theme.Colors.panelStroke,
	})
	btnFlip.MouseButton1Click:Connect(function()
		UI.api.onFlipBoard()
	end)
	local btnMenu = Theme.button(panel, "В меню", UDim2.new(1, -24, 0, 40), UDim2.fromOffset(12, 552), {
		color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 15, radius = 12, strokeColor = Theme.Colors.panelStroke,
	})
	btnMenu.MouseButton1Click:Connect(function()
		UI.api.onLeave()
	end)

	-- нижняя панель (игрок)
	S.bottomCard = Theme.frame(g, UDim2.new(1, -24, 0, 56), UDim2.fromOffset(12, 664), "#FFFFFF", 14)
	Theme.stroke(S.bottomCard, Theme.Colors.panelStroke, 1.5, 0.2)
	S.bottomAvatar = Theme.avatar(S.bottomCard, Theme.Colors.teal, "?", 40)
	S.bottomAvatar.Position = UDim2.fromOffset(10, 8)
	S.bottomName = Theme.label(S.bottomCard, "Вы", UDim2.fromOffset(300, 22), UDim2.fromOffset(60, 6), nil, Theme.Fonts.Body)
	S.bottomName.TextColor3 = Color3.fromHex(Theme.Colors.text)
	S.bottomElo = Theme.label(S.bottomCard, "", UDim2.fromOffset(300, 18), UDim2.fromOffset(60, 28), nil, Theme.Fonts.BodySoft)
	S.bottomElo.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)
	S.bottomClock = Theme.label(S.bottomCard, "0:00.0", UDim2.fromOffset(140, 34), UDim2.new(1, -150, 0, 11), nil, Theme.Fonts.Header)
	S.bottomClock.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)
	S.bottomClock.TextXAlignment = Enum.TextXAlignment.Right

	-- оверлей превращения пешки
	local promo = Theme.frame(g, UDim2.fromOffset(320, 84), UDim2.fromScale(0.5, 0.5), "#FFFFFF", 16)
	promo.AnchorPoint = Vector2.new(0.5, 0.5)
	promo.Visible = false
	promo.ZIndex = 10
	Theme.stroke(promo, Theme.Colors.panelStroke, 2, 0)
	S.promo = promo
	local promoTitle = Theme.label(promo, "Пешка дошла! Выбери фигуру", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 8), nil, Theme.Fonts.Body)
	promoTitle.TextXAlignment = Enum.TextXAlignment.Center
	promoTitle.TextColor3 = Color3.fromHex(Theme.Colors.text)
	S.promoButtons = {}
	local promoPieces = { { "q", "Ферзь" }, { "r", "Ладья" }, { "b", "Слон" }, { "n", "Конь" } }
	for i, pp in ipairs(promoPieces) do
		local b = Theme.button(promo, pp[2], UDim2.fromOffset(68, 40), UDim2.fromOffset(14 + (i - 1) * 76, 38), {
			color = Theme.Colors.purple, textSize = 14, radius = 10,
		})
		b.ZIndex = 11
		b.MouseButton1Click:Connect(function()
			UI.hidePromotion()
			UI.api.onPromotion(pp[1])
		end)
		S.promoButtons[pp[1]] = b
	end

	-- модальное окно результата
	local over = Theme.frame(g, UDim2.fromOffset(380, 260), UDim2.fromScale(0.5, 0.5), "#FFFFFF", 20)
	over.AnchorPoint = Vector2.new(0.5, 0.5)
	over.Visible = false
	over.ZIndex = 12
	Theme.stroke(over, Theme.Colors.panelStroke, 2, 0)
	S.over = over
	S.overTitle = Theme.label(over, "Победа!", UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 30), nil, Theme.Fonts.Title)
	S.overTitle.TextXAlignment = Enum.TextXAlignment.Center
	S.overTitle.TextColor3 = Color3.fromHex(Theme.Colors.green)
	S.overReason = Theme.label(over, "", UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 82), nil, Theme.Fonts.BodySoft)
	S.overReason.TextXAlignment = Enum.TextXAlignment.Center
	S.overReason.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)
	S.overElo = Theme.label(over, "", UDim2.new(1, 0, 0, 26), UDim2.fromOffset(0, 106), nil, Theme.Fonts.Header)
	S.overElo.TextXAlignment = Enum.TextXAlignment.Center
	local rematch = Theme.button(over, "Реванш", UDim2.fromOffset(160, 44), UDim2.fromOffset(24, 150), {
		color = Theme.Colors.accent, textSize = 18, radius = 12,
	})
	rematch.ZIndex = 13
	rematch.MouseButton1Click:Connect(function()
		UI.api.onRematch()
	end)
	local toMenu = Theme.button(over, "В меню", UDim2.fromOffset(160, 44), UDim2.fromOffset(196, 150), {
		color = "#FFFFFF", textColor = Theme.Colors.text, textSize = 18, radius = 12, strokeColor = Theme.Colors.panelStroke,
	})
	toMenu.ZIndex = 13
	toMenu.MouseButton1Click:Connect(function()
		UI.api.onLeave()
	end)

	-- часы: цикл обновления
	UI.startClockLoop()
end

function UI.applyOrientation()
	local o = UI.client.orientation or "w"
	for sq = 0, 63 do
		local row, col = UI.visualRC(sq)
		board.squares[sq].Position = UDim2.fromOffset(col * SQ, row * SQ)
		local light = (row + col) % 2 == 0
		board.squares[sq].BackgroundColor3 = Color3.fromHex(light and Theme.Colors.boardLight or Theme.Colors.boardDark)
	end
end

function UI.visualRC(sq)
	local o = UI.client.orientation or "w"
	local f = Chess.fileOf(sq)
	local r = Chess.rankOf(sq)
	if o == "w" then
		return 8 - r, f
	end
	return r - 1, 7 - f
end

function UI.squarePos(sq)
	local row, col = UI.visualRC(sq)
	return UDim2.fromOffset(col * SQ + SQ / 2, row * SQ + SQ / 2)
end

function UI.updateCoords()
	local o = UI.client.orientation or "w"
	for i = 0, 7 do
		local fileIdx = (o == "w") and i or (7 - i)
		local rankNum = (o == "w") and (8 - i) or (i + 1)
		local c = board.coords[i]
		c.file.Text = string.sub("abcdefgh", fileIdx + 1, fileIdx + 1)
		c.file.Position = UDim2.fromOffset(22 + i * SQ + SQ / 2 - 10, 22 + BOARD + 4)
		c.rank.Text = tostring(rankNum)
		c.rank.Position = UDim2.fromOffset(4, 22 + i * SQ + SQ / 2 - 10)
	end
end

function UI.flipBoard()
	UI.client.orientation = (UI.client.orientation == "w") and "b" or "w"
	UI.applyOrientation()
	UI.updateCoords()
	if UI.client.board then
		UI.renderBoard(UI.client.board, nil, nil)
	end
end

----------------------------------------------------------------
-- Отрисовка доски
----------------------------------------------------------------

local function pieceLetter(piece)
	return string.upper(piece)
end

local function makePiece(sq, piece, pop)
	local white = Chess.colorOf(piece) == "w"
	local f = Instance.new("Frame")
	f.Size = UDim2.fromOffset(56, 56)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UI.squarePos(sq)
	f.BackgroundColor3 = Color3.fromHex(white and Theme.Colors.pieceWhiteBg or Theme.Colors.pieceBlackBg)
	f.BorderSizePixel = 0
	f.ZIndex = 3
	Theme.corner(f, 15)
	Theme.stroke(f, white and Theme.Colors.pieceWhiteStroke or Theme.Colors.pieceBlackStroke, 2, 0)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = pieceLetter(piece)
	l.Font = Theme.Fonts.Header
	l.TextSize = 32
	l.TextColor3 = Color3.fromHex(white and Theme.Colors.pieceWhiteText or Theme.Colors.pieceBlackText)
	l.BorderSizePixel = 0
	l.Parent = f
	f.Parent = S.pieceLayer
	if pop then
		f.Size = UDim2.fromOffset(0, 0)
		Theme.tween(f, { Size = UDim2.fromOffset(56, 56) }, 0.22)
	end
	return f
end

local function clearHighlights()
	for _, f in ipairs(lastHighlights) do
		if f and f.Parent then
			f:Destroy()
		end
	end
	lastHighlights = {}
end

local function addHighlight(sq, color, mode)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromOffset(SQ, SQ)
	local row, col = UI.visualRC(sq)
	f.Position = UDim2.fromOffset(col * SQ, row * SQ)
	f.BorderSizePixel = 0
	f.ZIndex = 2
	if mode == "fill" then
		f.BackgroundColor3 = Color3.fromHex(color)
		f.BackgroundTransparency = 0.45
	elseif mode == "dot" then
		f.BackgroundColor3 = Color3.fromHex(color)
		f.BackgroundTransparency = 0.3
		Theme.corner(f, math.floor(SQ / 2))
		f.Size = UDim2.fromOffset(22, 22)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromOffset(col * SQ + SQ / 2, row * SQ + SQ / 2)
	elseif mode == "ring" then
		f.BackgroundTransparency = 1
		Theme.stroke(f, color, 4, 0)
	end
	f.Parent = S.hlLayer
	lastHighlights[#lastHighlights + 1] = f
	return f
end

function UI.renderBoard(newBoard, lastMove, checkSq, oldBoard)
	local old = oldBoard or {}
	clearHighlights()
	-- удалить исчезнувшие фигуры
	for sq, pf in pairs(board.pieces) do
		if newBoard[sq] ~= pf.piece then
			board.pieces[sq] = nil
			local f = pf.frame
			Theme.tween(f, { Size = UDim2.fromOffset(0, 0) }, 0.14)
			task.delay(0.15, function()
				if f then
					f:Destroy()
				end
			end)
		end
	end
	-- создать новые
	for sq = 0, 63 do
		local p = newBoard[sq]
		if p ~= "" and (not board.pieces[sq] or board.pieces[sq].piece ~= p) then
			board.pieces[sq] = { piece = p, frame = makePiece(sq, p, true) }
		end
	end
	-- анимация последнего хода
	if lastMove and board.pieces[lastMove.to] then
		local pf = board.pieces[lastMove.to]
		if old[lastMove.from] and old[lastMove.from] ~= "" then
			local samePiece = old[lastMove.from] == pf.piece
			if samePiece or lastMove.promo ~= "" then
				pf.frame.Position = UI.squarePos(lastMove.from)
				Theme.tween(pf.frame, { Position = UI.squarePos(lastMove.to) }, 0.22, Enum.EasingStyle.Quart)
			end
		end
	end
	-- подсветка последнего хода
	if lastMove then
		addHighlight(lastMove.from, Theme.Colors.highlightMove, "fill")
		addHighlight(lastMove.to, Theme.Colors.highlightMove, "fill")
	end
	-- шах
	if checkSq then
		addHighlight(checkSq, Theme.Colors.red, "fill")
	end
	-- выбранная клетка и цели
	if selection.sq >= 0 then
		addHighlight(selection.sq, Theme.Colors.green, "ring")
		for sq in pairs(selection.targets) do
			if newBoard[sq] ~= "" then
				addHighlight(sq, Theme.Colors.red, "ring")
			else
				addHighlight(sq, Theme.Colors.green, "dot")
			end
		end
	end
	UI.client.board = newBoard
end

function UI.setSelected(sq, targets)
	selection.sq = sq or -1
	selection.targets = targets or {}
	if UI.client.board then
		local checkSq = UI.client.checkSq
		UI.renderBoard(UI.client.board, UI.client.lastMove, checkSq)
	end
end

function UI.clearSelection()
	UI.setSelected(-1, {})
end

----------------------------------------------------------------
-- Часы и список ходов
----------------------------------------------------------------

function UI.startClockLoop()
	if UI.clockConnection then
		return
	end
	UI.clockConnection = RunService.RenderStepped:Connect(function()
		local c = UI.client.clocks
		if not c then
			return
		end
		local now = workspace:GetServerTimeNow()
		local elapsed = (now - (c.serverTime or now)) * 1000
		local function remaining(color)
			if c.turn == color then
				return (c[color] or 0) - elapsed
			end
			return c[color] or 0
		end
		local w = remaining("w")
		local b = remaining("b")
		local myColor = UI.client.myColor or "w"
		local topColor = myColor == "w" and "b" or "w"
		local topTime = topColor == "w" and w or b
		local myTime = myColor == "w" and w or b
		S.topClock.Text = Util.formatClock(topTime)
		S.bottomClock.Text = Util.formatClock(myTime)
		S.topClock.TextColor3 = Color3.fromHex(topColor == c.turn and Theme.Colors.clockActive or Theme.Colors.textSoft)
		S.bottomClock.TextColor3 = Color3.fromHex(myColor == c.turn and Theme.Colors.clockActive or Theme.Colors.textSoft)
		if topTime < 10000 and topColor == c.turn then
			S.topClock.TextColor3 = Color3.fromHex(Theme.Colors.red)
		end
		if myTime < 10000 and myColor == c.turn then
			S.bottomClock.TextColor3 = Color3.fromHex(Theme.Colors.red)
		end
	end)
end

function UI.setClockSnapshot(clocks)
	UI.client.clocks = clocks
end

function UI.refreshMoveList(sanLog)
	if not S.movesList then
		return
	end
	for _, c in ipairs(S.movesList:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local row = 0
	for i = 1, #sanLog, 2 do
		row = row + 1
		local num = Theme.label(S.movesList, string.format("%d.", math.floor((i + 1) / 2)), UDim2.fromOffset(30, 20), UDim2.fromScale(0, 0), nil, Theme.Fonts.BodySoft)
		num.LayoutOrder = row * 3
		num.TextColor3 = Color3.fromHex(Theme.Colors.textSoft)
		local w = Theme.label(S.movesList, sanLog[i] or "", UDim2.fromOffset(100, 20), UDim2.fromScale(0, 0), nil, Theme.Fonts.Body)
		w.LayoutOrder = row * 3 + 1
		w.TextColor3 = Color3.fromHex(Theme.Colors.text)
		local b = Theme.label(S.movesList, sanLog[i + 1] or "", UDim2.fromOffset(100, 20), UDim2.fromScale(0, 0), nil, Theme.Fonts.Body)
		b.LayoutOrder = row * 3 + 2
		b.TextColor3 = Color3.fromHex(Theme.Colors.text)
	end
	task.defer(function()
		S.movesList.CanvasPosition = Vector2.new(0, S.movesList.AbsoluteCanvasSize.Y)
	end)
end

----------------------------------------------------------------
-- Оверлеи
----------------------------------------------------------------

function UI.showPromotion()
	S.promo.Visible = true
end

function UI.hidePromotion()
	S.promo.Visible = false
end

local reasonText = {
	checkmate = "Мат",
	stalemate = "Пат",
	resignation = "Соперник сдался",
	timeout = "Время вышло",
	abandonment = "Соперник покинул игру",
	threefold = "Троекратное повторение позиции",
	fifty = "Правило пятидесяти ходов",
	material = "Недостаточно материала",
	agreement = "Ничья по соглашению",
}

function UI.showGameOver(payload)
	local myColor = UI.client.myColor
	local winner = payload.result and payload.result.winner
	local title, color
	if winner == nil then
		title, color = "Ничья", Theme.Colors.textSoft
	elseif winner == myColor then
		title, color = "Победа!", Theme.Colors.green
	else
		title, color = "Поражение", Theme.Colors.red
	end
	S.overTitle.Text = title
	S.overTitle.TextColor3 = Color3.fromHex(color)
	local reason = payload.result and payload.result.reason or ""
	S.overReason.Text = reasonText[reason] or ""
	local delta = 0
	if payload.white and payload.white.eloDelta and myColor == "w" then
		delta = payload.white.eloDelta
	end
	if payload.black and payload.black.eloDelta and myColor == "b" then
		delta = payload.black.eloDelta
	end
	if winner == nil then
		S.overElo.Text = "Эло: " .. (delta >= 0 and "+" or "") .. tostring(delta)
	elseif delta >= 0 then
		S.overElo.Text = "Эло: +" .. tostring(delta)
	else
		S.overElo.Text = "Эло: " .. tostring(delta)
	end
	S.overElo.TextColor3 = Color3.fromHex(delta >= 0 and Theme.Colors.green or Theme.Colors.red)
	S.over.Visible = true
	if winner == myColor then
		Theme.winJingle()
	else
		Theme.playSound("Lose", 1)
	end
end

function UI.hideGameOver()
	S.over.Visible = false
end

----------------------------------------------------------------
-- Помощь
----------------------------------------------------------------

function UI.buildHelp()
	local h = Theme.frame(UI.container, UDim2.fromOffset(560, 480), UDim2.fromScale(0.5, 0.5), Theme.Colors.panel, 20)
	h.AnchorPoint = Vector2.new(0.5, 0.5)
	h.Visible = false
	h.ZIndex = 20
	Theme.stroke(h, Theme.Colors.panelStroke, 2, 0)
	S.help = h
	local title = Theme.label(h, "Как играть", UDim2.new(1, 0, 0, 32), UDim2.fromOffset(0, 16), nil, Theme.Fonts.Header)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextColor3 = Color3.fromHex(Theme.Colors.text)
	local text = [[Цель — поставить мат королю соперника.

• Нажмите на фигуру, затем на подсвеченную клетку.
• Зелёная точка — обычный ход, красное кольцо — взятие.
• У каждого игрока свой таймер: время идёт, только пока ваш ход.
• Когда пешка доходит до конца доски, она превращается в фигуру.

Режимы:
• Игра с ботом — 27 ботов от гроссмейстера до смешных.
• Игра с другом — добавьте игрока в друзья и бросьте вызов.

Рейтинг Эло растёт за победы и падает за поражения.
Боты запоминают ваши ходы и подстраиваются под ваш стиль!]]
	local body = Theme.label(h, text, UDim2.new(1, -40, 1, -90), UDim2.fromOffset(20, 56), nil, Theme.Fonts.BodySoft)
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.TextWrapped = true
	body.TextColor3 = Color3.fromHex(Theme.Colors.text)
	local close = Theme.button(h, "Понятно", UDim2.fromOffset(140, 40), UDim2.fromScale(0.5, 1), UDim2.new(0, 0, 0, -50), {
		color = Theme.Colors.accent, textSize = 16, radius = 12,
	})
	close.AnchorPoint = Vector2.new(0.5, 1)
	close.MouseButton1Click:Connect(function()
		h.Visible = false
	end)
end

----------------------------------------------------------------
-- Уведомления (тосты)
----------------------------------------------------------------

function UI.buildToasts()
	local t = Instance.new("Frame")
	t.Name = "Toasts"
	t.Size = UDim2.fromOffset(320, 400)
	t.Position = UDim2.new(1, -336, 0, 12)
	t.BackgroundTransparency = 1
	t.ZIndex = 30
	t.Parent = UI.container
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Parent = t
	S.toasts = t
end

function UI.toast(text, kind, buttons)
	local t = Theme.frame(S.toasts, UDim2.new(1, 0, 0, 0), UDim2.fromScale(0, 0), "#FFFFFF", 14)
	t.Size = UDim2.new(1, 0, 0, buttons and 92 or 54)
	Theme.stroke(t, kind == "error" and Theme.Colors.red or Theme.Colors.panelStroke, 2, 0)
	local l = Theme.label(t, text, UDim2.new(1, -20, 0, 0), UDim2.fromOffset(10, 8), nil, Theme.Fonts.BodySoft)
	l.TextColor3 = Color3.fromHex(kind == "error" and Theme.Colors.red or Theme.Colors.text)
	l.TextWrapped = true
	if buttons then
		l.Size = UDim2.new(1, -20, 0, 40)
		for i, bt in ipairs(buttons) do
			local b = Theme.button(t, bt.label, UDim2.fromOffset(120, 32), UDim2.fromOffset(10 + (i - 1) * 140, 50), {
				color = bt.color or Theme.Colors.accent, textSize = 14, radius = 9,
			})
			b.MouseButton1Click:Connect(function()
				bt.onClick()
				t:Destroy()
			end)
		end
	end
	task.delay(buttons and 25 or 4, function()
		if t and t.Parent then
			Theme.tween(t, { BackgroundTransparency = 1 }, 0.3)
			task.delay(0.35, function()
				if t then
					t:Destroy()
				end
			end)
		end
	end)
end

function UI.toastChallenge(data)
	UI.toast(data.fromName .. " бросает вам вызов (" .. data.tcLabel .. ")", "info", {
		{ label = "Принять", color = Theme.Colors.green, onClick = function()
			UI.api.onAnswerChallenge(data.id, true)
		end },
		{ label = "Отклонить", color = "#D8CDBF", onClick = function()
			UI.api.onAnswerChallenge(data.id, false)
		end },
	})
	Theme.playSound("Notify", 1.1)
end

function UI.toastFriendRequest(data)
	UI.toast(data.fromName .. " хочет стать вашим другом", "info", {
		{ label = "Принять", color = Theme.Colors.green, onClick = function()
			UI.api.onAnswerFriend(data.id, true)
		end },
		{ label = "Отклонить", color = "#D8CDBF", onClick = function()
			UI.api.onAnswerFriend(data.id, false)
		end },
	})
	Theme.playSound("Notify", 1.1)
end

function UI.toastDrawOffer(data)
	UI.toast("Соперник предлагает ничью", "info", {
		{ label = "Принять", color = Theme.Colors.green, onClick = function()
			UI.api.onAnswerDraw(true)
		end },
		{ label = "Отклонить", color = "#D8CDBF", onClick = function()
			UI.api.onAnswerDraw(false)
		end },
	})
end

return UI
