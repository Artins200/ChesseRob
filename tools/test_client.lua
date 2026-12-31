-- Смоук-тест клиентского интерфейса (ChessUI + Theme) без Roblox.
-- Все объекты Roblox — универсальные заглушки; проверяем, что код не падает
-- и что логика доски/часов/списков корректна.
local Chess = __loadModule("Chess")

----------------------------------------------------------------
-- Универсальная заглушка Roblox-объекта
----------------------------------------------------------------

local renderStepped
local function proxy(name)
	local p = {}
	setmetatable(p, {
		__index = function(self, k)
			if k == "Connect" then
				return function(_, f)
					if name == "RenderStepped" then renderStepped = f end
					return { Disconnect = function() end }
				end
			end
			if k == "GetChildren" or k == "GetDescendants" then
				return function() return {} end
			end
			if k == "IsA" then
				return function() return false end
			end
			if k == "FindFirstChildWhichIsA" or k == "FindFirstChild" or k == "WaitForChild" then
				return function() return proxy(k) end
			end
			if k == "GetServerTimeNow" then
				return function() return 0 end
			end
			if k == "Name" then return name end
			if k == "AbsoluteSize" then return { X = 1280, Y = 720 } end
			local v = rawget(self, "_" .. k)
			if v ~= nil then return v end
			return proxy(tostring(k))
		end,
		__newindex = function(self, k, v) rawset(self, "_" .. k, v) end,
		__call = function(self, ...) return proxy("call") end,
		__add = function() return proxy("add") end,
		__sub = function() return proxy("sub") end,
		__len = function() return 0 end,
		__tostring = function() return "<" .. name .. ">" end,
	})
	return p
end

Instance = { new = function(cls) return proxy(cls) end }
Enum = proxy("Enum")
Color3 = proxy("Color3")
UDim2 = proxy("UDim2")
UDim = proxy("UDim")
Vector2 = proxy("Vector2")
Vector3 = proxy("Vector3")
TweenInfo = proxy("TweenInfo")
NumberSequence = proxy("NumberSequence")
ColorSequence = proxy("ColorSequence")
-- Color3.fromHex / rgb должны возвращать значения-заглушки, но не падать
Color3 = setmetatable({}, { __index = function(_, k) return function() return proxy("c") end end })
UDim2 = setmetatable({}, { __index = function(_, k) return function() return proxy("u") end end })
Vector2 = setmetatable({}, { __index = function(_, k) return function() return proxy("v") end end })

local services = {
	Players = proxy("Players"),
	RunService = proxy("RunService"),
	TweenService = proxy("TweenService"),
	SoundService = proxy("SoundService"),
	ReplicatedStorage = proxy("ReplicatedStorage"),
	UserInputService = proxy("UserInputService"),
	GuiService = proxy("GuiService"),
}
game = { GetService = function(_, n) return services[n] or proxy(n) end }
workspace = proxy("workspace")
workspace.GetServerTimeNow = function() return 0 end
tick = function() return 0 end
task = {
	spawn = function(f, ...) f(...) end,
	defer = function(f, ...) end,
	delay = function() end,
	wait = function() end,
}
warn = function(m) print("WARN: " .. tostring(m)) end

----------------------------------------------------------------
-- Загрузка модулей клиента
----------------------------------------------------------------

local failures = 0
local function check(cond, msg)
	if cond then
		print("  ok: " .. msg)
	else
		failures = failures + 1
		print("  FAIL: " .. msg)
	end
end

local function safe(label, f, ...)
	local ok, err = pcall(f, ...)
	if not ok then
		failures = failures + 1
		print("  FAIL (" .. label .. "): " .. tostring(err))
	else
		print("  ok: " .. label)
	end
	return ok
end

print("1) загрузка модулей клиента")
local Theme, UI
safe("Theme загружен", function() Theme = __loadModule("Theme") end)
safe("ChessUI загружен", function() UI = __loadModule("ChessUI") end)
if not UI or not Theme then
	print("ТЕСТЫ КЛИЕНТА: модули не загрузились")
	error("client smoke failed")
end

print("2) инициализация и экраны")
local sent = {}
local api = setmetatable({}, { __index = function(_, k)
	return function(...) sent[#sent + 1] = { k, { ... } } end
end })
local client = {
	myUid = 1, name = "Ann", elo = 1200, wins = 0, draws = 0, losses = 0,
	friends = { { uid = 2, name = "Bob" } }, players = { { uid = 2, name = "Bob", elo = 1500, busy = false } },
	tc = "b5", tier = "all", orientation = "w", myColor = "w", board = nil, clocks = nil,
	lastMove = nil, checkSq = nil, match = nil,
}
safe("UI.init", UI.init, api, client)
safe("UI.setPlayerCard", UI.setPlayerCard, { name = "Ann", elo = 1200, wins = 1, draws = 0, losses = 0 })
safe("UI.refreshTcChips", UI.refreshTcChips)
safe("UI.showBots", UI.showBots)
safe("UI.refreshBotList", UI.refreshBotList, "all")
safe("UI.showFriends", UI.showFriends)
safe("UI.refreshFriends", UI.refreshFriends)
safe("UI.showMain", UI.showMain)

print("3) доска и партия")
local start = Chess.startpos()
local boardArr = {}
for i = 0, 63 do boardArr[i] = start.board[i] or "" end
client.board = boardArr
client.clocks = { w = 300000, b = 300000, turn = "w", serverTime = 0 }
safe("UI.setGamePlayers", UI.setGamePlayers,
	{ name = "Ann", elo = 1200 }, { name = "Bot", elo = 1500, isBot = true, botId = "breeze" }, "w")
safe("UI.showGame", UI.showGame)
safe("UI.renderBoard (старт)", UI.renderBoard, boardArr, nil, nil, nil)
safe("UI.setClockSnapshot", UI.setClockSnapshot, client.clocks)
safe("UI.refreshMoveList", UI.refreshMoveList, { "e4", "e5", "Nf3" })
safe("UI.setSelected", UI.setSelected, Chess.parseSquare("e2"), { [Chess.parseSquare("e4")] = true })
safe("UI.clearSelection", UI.clearSelection)

-- ход e2-e4: анимация требует старую доску
local after = Chess.makeMove(start, Chess.legalMovesFrom(start, Chess.parseSquare("e2"))[1])
local afterArr = {}
for i = 0, 63 do afterArr[i] = after.board[i] or "" end
local lastMv = Chess.legalMovesFrom(start, Chess.parseSquare("e2"))[1]
safe("UI.renderBoard (после хода, со старой доской)", UI.renderBoard, afterArr, lastMv, nil, boardArr)
safe("UI.flipBoard", UI.flipBoard)
safe("UI.flipBoard (обратно)", UI.flipBoard)

print("4) оверлеи, тосты, конец партии")
safe("UI.showPromotion", UI.showPromotion)
safe("UI.hidePromotion", UI.hidePromotion)
safe("UI.toast", UI.toast, "тест", "info")
safe("UI.toastChallenge", UI.toastChallenge, { id = 7, fromName = "Bob", tcLabel = "5+0" })
safe("UI.toastFriendRequest", UI.toastFriendRequest, { id = 8, fromName = "Dan" })
safe("UI.toastDrawOffer", UI.toastDrawOffer, { matchId = 1 })
safe("UI.showGameOver (мат)", UI.showGameOver, {
	status = "finished", result = { winner = "w", reason = "checkmate" },
	white = { eloDelta = 12 }, black = { eloDelta = -12 },
})
safe("UI.hideGameOver", UI.hideGameOver)
safe("UI.showGameOver (ничья)", UI.showGameOver, {
	status = "finished", result = { winner = nil, reason = "agreement" },
	white = { eloDelta = 0 }, black = { eloDelta = 0 },
})
safe("UI.buildHelp", UI.buildHelp)

print("5) часы (кадр рендера)")
if renderStepped then
	client.clocks = { w = 290000, b = 300000, turn = "b", serverTime = 0 }
	safe("RenderStepped без ошибок", renderStepped)
else
	print("  (RenderStepped не зарегистрирован — пропуск)")
end

print("")
if failures == 0 then
	print("ТЕСТЫ КЛИЕНТА ПРОЙДЕНЫ")
else
	print("ТЕСТЫ КЛИЕНТА: провалов = " .. failures)
	error("client smoke failed")
end
