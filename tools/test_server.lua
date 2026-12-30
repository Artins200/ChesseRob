-- Интеграционный тест серверной логики ChesseRob без Roblox:
-- стабы сервисов, управляемые часы NOW и планировщик корутин.
-- Запуск: см. tools/run_tests.py.
local Chess = __loadModule("Chess")

----------------------------------------------------------------
-- Время и планировщик
----------------------------------------------------------------

NOW = 1000
tick = function() return NOW end
workspace = { GetServerTimeNow = function() return NOW end }
warn = function(msg) print("WARN: " .. tostring(msg)) end

local jobs = {}
local loading = false

-- task.spawn: корутина, готова сразу. task.wait(): уступает до следующего раунда.
-- task.delay(t): корутина, готова когда NOW >= wake.
task = {
	spawn = function(f, ...)
		local job = { co = coroutine.create(f), args = { ... }, wake = NOW, persistent = loading }
		jobs[#jobs + 1] = job
	end,
	delay = function(t, f)
		jobs[#jobs + 1] = { co = coroutine.create(f), args = {}, wake = NOW + t }
	end,
	wait = function(t)
		coroutine.yield()
	end,
}

-- один раунд: каждая готовая задача делает шаг
local function round()
	local progressed = false
	local i = 1
	while i <= #jobs do
		local job = jobs[i]
		if job.wake <= NOW and coroutine.status(job.co) ~= "dead" then
			local ok, err
			if job.args then
				ok, err = coroutine.resume(job.co, table.unpack(job.args))
				job.args = nil
			else
				ok, err = coroutine.resume(job.co)
			end
			if not ok then
				error("ошибка в задаче сервера: " .. tostring(err))
			end
			progressed = true
		end
		if coroutine.status(job.co) == "dead" and not job.persistent then
			table.remove(jobs, i)
		else
			i = i + 1
		end
	end
	return progressed
end

-- выполнить раунды, пока есть непостоянные задачи (бот думает и т.п.)
local function settle()
	for _ = 1, 50 do
		round() -- постоянные задачи (цикл флажков) тоже получают шаг
		local pending = false
		for _, job in ipairs(jobs) do
			if not job.persistent and coroutine.status(job.co) ~= "dead" and job.wake <= NOW then
				pending = true
			end
		end
		if not pending then return end
	end
end

----------------------------------------------------------------
-- Стабы Roblox
----------------------------------------------------------------

local outbox = {}
local handlers = {}

local function deepCopy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = deepCopy(x) end
	return out
end

local function mkInstance(class, name)
	local obj = { ClassName = class, Name = name or class, _children = {} }
	obj.FindFirstChild = function(self, n) return self._children[n] end
	obj.WaitForChild = function(self, n) return self._children[n] or { Name = n } end
	obj.GetChildren = function() return {} end
	if class == "RemoteEvent" then
		obj.OnServerEvent = {
			Connect = function(_, fn) handlers[obj.Name] = fn end,
		}
		obj.FireClient = function(self, player, payload)
			-- как в Roblox: аргументы сериализуются в момент отправки
			outbox[#outbox + 1] = { to = player.UserId, name = self.Name, payload = deepCopy(payload) }
		end
	end
	return obj
end

Instance = { new = function(class) return mkInstance(class) end }

local RS = mkInstance("ReplicatedStorage")
local playerAddedCb, playerRemovingCb
local services = {
	ReplicatedStorage = RS,
	Players = {
		PlayerAdded = { Connect = function(_, f) playerAddedCb = f end },
		PlayerRemoving = { Connect = function(_, f) playerRemovingCb = f end },
		GetPlayers = function() return {} end,
	},
	DataStoreService = {
		GetDataStore = function() error("нет DataStore в тесте") end,
	},
}
game = { GetService = function(_, n) return services[n] end }

-- Сервер создаёт папку ChessRemotes сам; RS хранит её как ребёнка.
RS.FindFirstChild = function(self, n) return self._children[n] end
RS.WaitForChild = function(self, n) return self._children[n] or { Name = n } end

loading = true
do
	local src = assert(io.open("src/server/ServerScript.lua")):read("a")
	local chunk = assert(load(src, "@ServerScript.lua"))
	chunk()
end
loading = false

----------------------------------------------------------------
-- Помощники сценария
----------------------------------------------------------------

local function fire(name, player, args)
	assert(handlers[name], "нет обработчика " .. name)
	handlers[name](player, args)
	settle()
end

local function join(uid, name)
	local p = { UserId = uid, Name = name, Parent = true }
	playerAddedCb(p)
	fire("Ready", p)
	return p
end

local function lastMsg(uid, name)
	for i = #outbox, 1, -1 do
		local m = outbox[i]
		if m.to == uid and (name == nil or m.name == name) then
			return m.payload
		end
	end
	return nil
end

-- последнее GameUpdate игроку uid, удовлетворяющее предикату
local function findUpdate(uid, pred)
	for i = #outbox, 1, -1 do
		local m = outbox[i]
		if m.to == uid and m.name == "GameUpdate" and pred(m.payload) then
			return m.payload
		end
	end
	return nil
end

local function countMsgs(uid, name)
	local n = 0
	for _, m in ipairs(outbox) do
		if m.to == uid and m.name == name then n = n + 1 end
	end
	return n
end

local failures = 0
local function check(cond, msg)
	if cond then
		print("  ok: " .. msg)
	else
		failures = failures + 1
		print("  FAIL: " .. msg)
	end
end

local function stateOf(st)
	return Chess.stateFromParts(st.board, st.turn, st.castling, st.ep, st.halfmove, st.fullmove)
end

-- детерминированный выбор цвета: math.random < 0.5 => человек белыми
local realRandom = math.random
local function humanWhite() math.random = function() return 0.1 end end
local function restoreRandom() math.random = realRandom end

----------------------------------------------------------------
print("1) рукопожатие и Init")
local ann = join(1, "Ann")
local bob = join(2, "Bob")
local init = lastMsg(1, "Init")
check(init ~= nil and init.elo == 1200, "Init получен с Эло 1200")
check(init ~= nil and type(init.players) == "table", "в Init есть список игроков")

----------------------------------------------------------------
print("2) партия с ботом: ходы игрока, ответы бота, часы")
humanWhite()
fire("StartBotMatch", ann, { botId = "breeze", tc = "b5" })
restoreRandom()
local start = lastMsg(1, "MatchStart")
check(start ~= nil and start.yourColor == "w", "MatchStart: игрок белыми (детерминированный жребий)")
check(start and start.white.isBot == false and start.black.isBot == true, "соперник — бот Бриз")
check(start and start.clocks.w == 300000 and start.clocks.b == 300000, "оба таймера 5:00")
local matchId = start.matchId

-- ход игрока: 3 секунды на раздумье
NOW = NOW + 3
local st0 = stateOf(start.state)
local mv1 = Chess.legalMoves(st0)[1]
fire("MakeMove", ann, { matchId = matchId, from = mv1.from, to = mv1.to, promo = "" })
-- снимок сразу после хода игрока (ещё до ответа бота)
local u1 = findUpdate(1, function(p) return #p.sanLog == 1 end)
check(u1 ~= nil and u1.lastMove ~= nil, "ход игрока принят")
check(u1 and u1.clocks.w == 297000, "время игрока списано за его ход (297с): " .. tostring(u1 and u1.clocks.w))
check(u1 and u1.clocks.turn == "b", "после хода игрока время идёт у бота")

-- бот отвечает (после settle в fire)
local u2 = lastMsg(1, "GameUpdate")
check(u2 and #u2.sanLog == 2, "бот ответил, в журнале 2 хода")
check(u2 and u2.clocks.w == 297000, "время игрока не тикает, пока ходит бот")
check(u2 and u2.clocks.turn == "w", "после ответа бота время снова у игрока")

-- игрок делает ещё несколько ходов
for i = 1, 4 do
	NOW = NOW + 2
	local u = lastMsg(1, "GameUpdate")
	if u.status ~= "active" then break end
	local st = stateOf(u.state)
	local mv = Chess.legalMoves(st)[1]
	fire("MakeMove", ann, { matchId = matchId, from = mv.from, to = mv.to, promo = "" })
end
local u3 = lastMsg(1, "GameUpdate")
check(u3 and #u3.sanLog >= 6, "несколько ходов сыграно, журнал: " .. tostring(u3 and #u3.sanLog))
check(u3 and u3.clocks.w == 297000 - 4 * 2000 + 0, "время игрока учитывает все его ходы: " .. tostring(u3 and u3.clocks.w))

fire("Resign", ann, {})
check(lastMsg(1, "GameUpdate").result.reason == "resignation", "сдача завершает партию")
check(lastMsg(1, "GameUpdate").result.winner == "b", "при сдаче победил соперник")
check(lastMsg(1, "EloUpdate") ~= nil, "Эло обновлено после партии")

----------------------------------------------------------------
print("3) флажок: время игрока вышло")
humanWhite()
fire("StartBotMatch", ann, { botId = "tundra", tc = "b1" })
restoreRandom()
local s2 = lastMsg(1, "MatchStart")
check(s2 and s2.yourColor == "w", "игрок белыми, пуля 1+0")
NOW = NOW + 61
settle()
local f = lastMsg(1, "GameUpdate")
check(f and f.status == "finished", "флажок опустил партию")
check(f and f.result.reason == "timeout", "причина: timeout")
check(f and f.result.winner == "b", "при флажке победил соперник")

----------------------------------------------------------------
print("4) вызов игрока и принятие")
local cara = join(3, "Cara")
fire("ChallengePlayer", bob, { targetUid = 1, tc = "r10" })
local chal = lastMsg(1, "ChallengeReceived")
check(chal ~= nil and chal.fromName == "Bob", "Ann получила вызов от Bob")
fire("AnswerChallenge", ann, { id = chal.id, accept = true })
check(lastMsg(2, "MatchStart") ~= nil, "Bob получил MatchStart")
check(lastMsg(1, "MatchStart") ~= nil, "Ann получила MatchStart")
local pvp = lastMsg(2, "MatchStart")
check(pvp and pvp.black.isBot == false and pvp.white.isBot == false, "партия игрок против игрока")
check(pvp and pvp.tc == "r10", "контроль времени 10+0")

-- ходы в PvP: Bob может ходить только в свою очередь
local stP = stateOf(pvp.state)
local mvP = Chess.legalMoves(stP)[1]
-- ход делает тот, чей сейчас цвет; Bob имеет цвет pvp.yourColor
local mover = (pvp.yourColor == stP.turn) and bob or ann
local other = mover == bob and ann or bob
local before0 = countMsgs(1, "GameUpdate") + countMsgs(2, "GameUpdate")
fire("MakeMove", other, { matchId = pvp.matchId, from = mvP.from, to = mvP.to, promo = "" })
check(countMsgs(1, "GameUpdate") + countMsgs(2, "GameUpdate") == before0, "ход не в свою очередь в PvP отклонён")
fire("MakeMove", mover, { matchId = pvp.matchId, from = mvP.from, to = mvP.to, promo = "" })
local pu = lastMsg(2, "GameUpdate")
check(pu and #pu.sanLog == 1, "ход в PvP принят в свою очередь")

-- отвечаем: кто-то должен отменить партию (выход)
fire("LeaveMatch", bob, {})
check(lastMsg(1, "GameUpdate").result.reason == "abandonment", "выход соперника — победа по abandonment")

----------------------------------------------------------------
print("5) друзья: запрос и принятие")
fire("AddFriend", bob, { username = "Cara" })
local req = lastMsg(3, "FriendRequest")
check(req ~= nil and req.fromName == "Bob", "Cara получила запрос в друзья от Bob")
fire("AnswerFriend", cara, { id = req.id, accept = true })
local fl = lastMsg(2, "FriendList")
check(fl ~= nil and #fl.friends == 1 and fl.friends[1].name == "Cara", "Bob видит Cara в списке друзей")

----------------------------------------------------------------
print("")
if failures == 0 then
	print("ТЕСТЫ СЕРВЕРА ПРОЙДЕНЫ")
else
	print("ТЕСТЫ СЕРВЕРА: провалов = " .. failures)
	error("server tests failed")
end
