-- ServerScript.lua — серверная логика ChesseRob (ServerScriptService).
-- Авторитетное состояние партий, часы, Эло, друзья, вызовы и боты.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

local Chess = require(ReplicatedStorage:WaitForChild("Chess"))
local Util = require(ReplicatedStorage:WaitForChild("Util"))
local Elo = require(ReplicatedStorage:WaitForChild("Elo"))
local BotData = require(ReplicatedStorage:WaitForChild("BotData"))
local BotEngine = require(ReplicatedStorage:WaitForChild("BotEngine"))

math.randomseed(os.time())

----------------------------------------------------------------
-- Удалённые события
----------------------------------------------------------------

local folder = ReplicatedStorage:FindFirstChild("ChessRemotes")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "ChessRemotes"
	folder.Parent = ReplicatedStorage
end

local remotes = {}
for _, name in pairs(Util.Remotes) do
	local ev = folder:FindFirstChild(name)
	if not ev then
		ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = folder
	end
	remotes[name] = ev
end

local function send(player, name, payload)
	if player and player.Parent then
		remotes[name]:FireClient(player, payload)
	end
end

local function toast(player, text, kind)
	send(player, "Toast", { text = text, kind = kind or "info" })
end

local function fail(player, text)
	send(player, "Error", { text = text })
end

----------------------------------------------------------------
-- Хранилище данных игроков
----------------------------------------------------------------

local store
do
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore("ChesseRobPlayers_v1")
	end)
	if ok then
		store = res
	else
		warn("[ChesseRob] DataStore недоступен, данные не сохранятся: " .. tostring(res))
	end
end

local function defaultData()
	return { elo = 1200, wins = 0, draws = 0, losses = 0, friends = {} }
end

local function loadData(player)
	local data = defaultData()
	if store then
		local ok, saved = pcall(function()
			return store:GetAsync("u_" .. player.UserId)
		end)
		if ok and type(saved) == "table" then
			for k, v in pairs(saved) do
				data[k] = v
			end
		elseif not ok then
			warn("[ChesseRob] не удалось загрузить данные: " .. tostring(saved))
		end
	end
	data.friends = data.friends or {}
	return data
end

local function saveData(rec)
	if store and rec then
		pcall(function()
			store:SetAsync("u_" .. rec.uid, rec.data)
		end)
	end
end

----------------------------------------------------------------
-- Состояние сервера
----------------------------------------------------------------

local online = {}      -- uid -> rec { uid, name, player, data, match }
local matches = {}     -- matchId -> match
local challenges = {}  -- id -> { id, from, to, tc }
local friendReqs = {}  -- id -> { id, from, to }
local memory = {}      -- uid -> { dest = {sq=n}, lost = {sq=n}, openings = {uci=n} } (на сессию)
local nextId = 0

local function newId()
	nextId = nextId + 1
	return nextId
end

local function roster()
	local list = {}
	for _, rec in pairs(online) do
		list[#list + 1] = {
			uid = rec.uid,
			name = rec.name,
			elo = rec.data.elo,
			busy = rec.match ~= nil,
		}
	end
	return list
end

local function broadcastRoster()
	local list = roster()
	for _, rec in pairs(online) do
		send(rec.player, "Roster", { players = list })
	end
end

local function publicEntry(e)
	return {
		uid = e.uid,
		name = e.name,
		elo = e.elo,
		isBot = e.isBot,
		botId = e.botId,
		eloDelta = e.eloDelta or 0,
	}
end

local function otherColor(c)
	return c == "w" and "b" or "w"
end

local function entryOf(m, color)
	return color == "w" and m.white or m.black
end

local function snapshotClocks(m)
	local now = tick()
	local turn = m.state.turn
	local c = { w = m.clocks.w, b = m.clocks.b, turn = turn, serverTime = workspace:GetServerTimeNow() }
	c[turn] = m.clocks[turn] - (now - m.turnStart) * 1000
	return c
end

local function statePayload(m)
	local board = {}
	for i = 0, 63 do
		board[i] = m.state.board[i] or ""
	end
	return {
		board = board,
		turn = m.state.turn,
		castling = m.state.castling,
		ep = m.state.ep,
		halfmove = m.state.halfmove,
		fullmove = m.state.fullmove,
	}
end

local function lastMovePayload(mv)
	if not mv then
		return nil
	end
	return {
		from = mv.from,
		to = mv.to,
		piece = mv.piece,
		captured = mv.captured,
		promo = mv.promo,
	}
end

local function humanRecs(m)
	local list = {}
	for _, e in ipairs({ m.white, m.black }) do
		if not e.isBot and e.rec then
			list[#list + 1] = e.rec
		end
	end
	return list
end

local function sendMatchStart(m)
	for _, color in ipairs({ "w", "b" }) do
		local e = entryOf(m, color)
		if e.rec then
			send(e.rec.player, "MatchStart", {
				matchId = m.id,
				status = m.status,
				white = publicEntry(m.white),
				black = publicEntry(m.black),
				tc = m.tc,
				yourColor = color,
				state = statePayload(m),
				lastMove = lastMovePayload(m.lastMove),
				sanLog = m.sanLog,
				clocks = snapshotClocks(m),
			})
		end
	end
end

local function sendUpdate(m)
	local payload = {
		matchId = m.id,
		status = m.status,
		result = m.result,
		state = statePayload(m),
		lastMove = lastMovePayload(m.lastMove),
		sanLog = m.sanLog,
		clocks = snapshotClocks(m),
		white = publicEntry(m.white),
		black = publicEntry(m.black),
	}
	for _, rec in ipairs(humanRecs(m)) do
		send(rec.player, "GameUpdate", payload)
	end
end

----------------------------------------------------------------
-- Профиль игрока для ботов
----------------------------------------------------------------

local function memFor(uid)
	local mem = memory[uid]
	if not mem then
		mem = { dest = {}, lost = {}, openings = {} }
		memory[uid] = mem
	end
	return mem
end

local function buildProfile(uid)
	local mem = memFor(uid)
	local hot, weak, topOpening, topCount = {}, {}, nil, 0
	for sq, n in pairs(mem.dest) do
		if n >= 2 then
			hot[sq] = true
		end
	end
	for sq, n in pairs(mem.lost) do
		if n >= 1 then
			weak[sq] = true
		end
	end
	for uci, n in pairs(mem.openings) do
		if n > topCount then
			topOpening, topCount = uci, n
		end
	end
	return { hotSquares = hot, weakSquares = weak, topOpening = topOpening }
end

----------------------------------------------------------------
-- Завершение партии и Эло
----------------------------------------------------------------

local function finishMatch(m, winner, reason)
	if m.status == "finished" then
		return
	end
	m.status = "finished"
	m.result = { winner = winner, reason = reason }

	local w, b = m.white, m.black
	local scoreW = winner == "w" and 1 or (winner == "b" and 0 or 0.5)

	-- Эло считаем от рейтингов до партии
	local eloW, eloB = w.elo, b.elo
	for _, pair in ipairs({ { w, eloB, scoreW, "w" }, { b, eloW, 1 - scoreW, "b" } }) do
		local e, oppElo, score = pair[1], pair[2], pair[3]
		if not e.isBot and e.rec then
			local d = e.rec.data
			local games = (d.wins or 0) + (d.draws or 0) + (d.losses or 0)
			local newElo = math.max(100, Elo.update(d.elo, oppElo, score, games))
			e.eloDelta = newElo - d.elo
			d.elo = newElo
			if score == 1 then
				d.wins = (d.wins or 0) + 1
			elseif score == 0 then
				d.losses = (d.losses or 0) + 1
			else
				d.draws = (d.draws or 0) + 1
			end
			e.elo = newElo
		end
	end

	sendUpdate(m)
	for _, rec in ipairs(humanRecs(m)) do
		rec.match = nil
		send(rec.player, "EloUpdate", { elo = rec.data.elo })
		saveData(rec)
	end
	matches[m.id] = nil
	broadcastRoster()
end

----------------------------------------------------------------
-- Ходы и часы
----------------------------------------------------------------

local function uciOf(mv)
	return Chess.squareName(mv.from) .. Chess.squareName(mv.to)
end

local scheduleBotMove

local function applyMove(m, mv)
	local now = tick()
	local mover = m.state.turn
	local remaining = m.clocks[mover] - (now - m.turnStart) * 1000
	if remaining <= 0 then
		finishMatch(m, otherColor(mover), "timeout")
		return false
	end

	-- Часы: ушедшее время списывается с ходящего, затем добавляется инкремент.
	m.clocks[mover] = remaining + (m.inc or 0)

	local san = Chess.moveToSAN(m.state, mv)
	local moverEntry = entryOf(m, mover)
	local oppEntry = entryOf(m, otherColor(mover))

	-- Память о игроке (только в партиях с ботом)
	if m.vsBot then
		local human = moverEntry.isBot and oppEntry or moverEntry
		local mem = memFor(human.uid)
		if not moverEntry.isBot then
			mem.dest[mv.to] = (mem.dest[mv.to] or 0) + 1
			if #m.history == 0 then
				local u = uciOf(mv)
				mem.openings[u] = (mem.openings[u] or 0) + 1
			end
		elseif mv.captured ~= "" then
			mem.lost[mv.to] = (mem.lost[mv.to] or 0) + 1
		end
	end

	local ns = Chess.makeMove(m.state, mv)
	m.state = ns
	m.turnStart = now
	m.history[#m.history + 1] = uciOf(mv)
	m.sanLog[#m.sanLog + 1] = san
	m.lastMove = mv
	m.repCounts[ns.key] = (m.repCounts[ns.key] or 0) + 1
	m.drawOffer = nil

	local st, winner, reason = Chess.gameStatus(ns, m.repCounts)
	if st ~= "ongoing" then
		m.state = ns
		finishMatch(m, winner, reason)
	else
		sendUpdate(m)
		scheduleBotMove(m)
	end
	return true
end

scheduleBotMove = function(m)
	if m.status ~= "active" then
		return
	end
	local color = m.state.turn
	local e = entryOf(m, color)
	if not e.isBot then
		return
	end
	task.spawn(function()
		-- короткая пауза, чтобы бот не «думал» мгновенно
		task.wait(0.6 + math.random() * 0.5)
		if m.status ~= "active" or m.state.turn ~= color then
			return
		end
		local humanUid = entryOf(m, otherColor(color)).uid
		local ok, mv = pcall(function()
			local profile = buildProfile(humanUid)
			return BotEngine.chooseMove(e.bot, m.state, {
				history = m.history,
				lastMove = m.lastMove,
				budget = e.bot.budget,
				profile = profile,
				repCounts = m.repCounts,
			})
		end)
		if not ok then
			warn("[ChesseRob] ошибка бота: " .. tostring(mv))
			return
		end
		if not mv then
			return
		end
		applyMove(m, mv)
		-- после хода бота, если партия продолжается и ход снова бота — не случится
	end)
end

-- Контроль флажка: отслеживаем, у кого закончилось время.
task.spawn(function()
	while true do
		task.wait(0.25)
		local now = tick()
		for _, m in pairs(matches) do
			if m.status == "active" then
				local turn = m.state.turn
				local remaining = m.clocks[turn] - (now - m.turnStart) * 1000
				if remaining <= 0 then
					finishMatch(m, otherColor(turn), "timeout")
				end
			end
		end
	end
end)

----------------------------------------------------------------
-- Создание партий
----------------------------------------------------------------

local function startMatch(e1, e2, tcId, vsBot)
	local tc = Util.timeControl(tcId) or Util.TimeControls[3]
	local m = {
		id = newId(),
		status = "active",
		white = e1,
		black = e2,
		tc = tc.id,
		inc = tc.inc,
		vsBot = vsBot,
		state = Chess.startpos(),
		history = {},
		sanLog = {},
		lastMove = nil,
		clocks = { w = tc.base, b = tc.base },
		turnStart = tick(),
		repCounts = {},
		result = nil,
		drawOffer = nil,
	}
	m.repCounts[m.state.key] = 1
	matches[m.id] = m
	for _, e in ipairs({ e1, e2 }) do
		if e.rec then
			e.rec.match = m
		end
	end
	sendMatchStart(m)
	broadcastRoster()
	scheduleBotMove(m)
	return m
end

local function humanEntry(rec)
	return { uid = rec.uid, name = rec.name, elo = rec.data.elo, isBot = false, rec = rec }
end

local function botEntry(bot)
	return {
		uid = "bot:" .. bot.id,
		name = bot.name,
		elo = bot.elo,
		isBot = true,
		botId = bot.id,
		bot = bot,
	}
end

local function randomColorPair(a, b)
	if math.random() < 0.5 then
		return a, b
	end
	return b, a
end

----------------------------------------------------------------
-- Обработчики клиентских событий
----------------------------------------------------------------

local function recOf(player)
	return online[player.UserId]
end

local function rejectIfBusy(rec, player)
	if rec.match then
		fail(player, "Вы уже в партии")
		return true
	end
	return false
end

remotes.StartBotMatch.OnServerEvent:Connect(function(player, args)
	local ok, err = pcall(function()
		local rec = recOf(player)
		if not rec or rejectIfBusy(rec, player) then
			return
		end
		local bot = type(args) == "table" and BotData.BotById[args.botId]
		if not bot then
			return fail(player, "Бот не найден")
		end
		local a, b = randomColorPair(humanEntry(rec), botEntry(bot))
		startMatch(a, b, args.tc, true)
	end)
	if not ok then
		warn("[ChesseRob] StartBotMatch: " .. tostring(err))
	end
end)

remotes.ChallengePlayer.OnServerEvent:Connect(function(player, args)
	local rec = recOf(player)
	if not rec or rejectIfBusy(rec, player) or type(args) ~= "table" then
		return
	end
	local target = online[args.targetUid]
	if not target then
		return fail(player, "Игрок не в сети")
	end
	if target.uid == rec.uid then
		return fail(player, "Нельзя вызвать самого себя")
	end
	if target.match then
		return fail(player, target.name .. " сейчас в партии")
	end
	local tc = Util.timeControl(args.tc) or Util.TimeControls[3]
	local id = newId()
	challenges[id] = { id = id, from = rec, to = target, tc = tc.id }
	send(target.player, "ChallengeReceived", {
		id = id,
		fromName = rec.name,
		fromUid = rec.uid,
		tcLabel = tc.label,
	})
	toast(player, "Вызов отправлен: " .. target.name, "info")
	task.delay(60, function()
		if challenges[id] then
			challenges[id] = nil
		end
	end)
end)

remotes.AnswerChallenge.OnServerEvent:Connect(function(player, args)
	local rec = recOf(player)
	if not rec or type(args) ~= "table" then
		return
	end
	local ch = challenges[args.id]
	if not ch or ch.to ~= rec then
		return
	end
	challenges[args.id] = nil
	if not args.accept then
		send(ch.from.player, "ChallengeResolved", { accepted = false, byName = rec.name })
		return
	end
	if ch.from.match or rec.match or not online[ch.from.uid] then
		return fail(player, "Вызов больше недействителен")
	end
	send(ch.from.player, "ChallengeResolved", { accepted = true, byName = rec.name })
	local a, b = randomColorPair(humanEntry(ch.from), humanEntry(rec))
	startMatch(a, b, ch.tc, false)
end)

remotes.AddFriend.OnServerEvent:Connect(function(player, args)
	local rec = recOf(player)
	if not rec or type(args) ~= "table" or type(args.username) ~= "string" then
		return
	end
	local wanted = string.lower(Util.trim(args.username))
	local target
	for _, other in pairs(online) do
		if string.lower(other.name) == wanted then
			target = other
			break
		end
	end
	if not target then
		return fail(player, "Игрок с таким ником не в сети")
	end
	if target.uid == rec.uid then
		return fail(player, "Это вы самі")
	end
	for _, f in ipairs(rec.data.friends) do
		if f.uid == target.uid then
			return toast(player, target.name .. " уже в друзьях", "info")
		end
	end
	local id = newId()
	friendReqs[id] = { id = id, from = rec, to = target }
	send(target.player, "FriendRequest", { id = id, fromName = rec.name, fromUid = rec.uid })
	toast(player, "Запрос отправлен: " .. target.name, "info")
end)

local function sendFriendList(rec)
	send(rec.player, "FriendList", { friends = rec.data.friends })
end

remotes.AnswerFriend.OnServerEvent:Connect(function(player, args)
	local rec = recOf(player)
	if not rec or type(args) ~= "table" then
		return
	end
	local req = friendReqs[args.id]
	if not req or req.to ~= rec then
		return
	end
	friendReqs[args.id] = nil
	if not args.accept then
		return
	end
	local a, b = req.from, req.to
	local function add(me, other)
		for _, f in ipairs(me.data.friends) do
			if f.uid == other.uid then
				return
			end
		end
		table.insert(me.data.friends, { uid = other.uid, name = other.name })
	end
	add(a, b)
	add(b, a)
	sendFriendList(a)
	sendFriendList(b)
	toast(a.player, b.name .. " теперь ваш друг", "info")
	toast(b.player, a.name .. " теперь ваш друг", "info")
	saveData(a)
	saveData(b)
end)

remotes.RemoveFriend.OnServerEvent:Connect(function(player, args)
	local rec = recOf(player)
	if not rec or type(args) ~= "table" then
		return
	end
	for i, f in ipairs(rec.data.friends) do
		if f.uid == args.uid then
			table.remove(rec.data.friends, i)
			break
		end
	end
	sendFriendList(rec)
	saveData(rec)
end)

remotes.MakeMove.OnServerEvent:Connect(function(player, args)
	local ok, err = pcall(function()
		local rec = recOf(player)
		if not rec or not rec.match or type(args) ~= "table" then
			return
		end
		local m = rec.match
		if m.id ~= args.matchId or m.status ~= "active" then
			return
		end
		local myColor = m.white.rec == rec and "w" or "b"
		if m.state.turn ~= myColor then
			return fail(player, "Сейчас не ваш ход")
		end
		local promo = type(args.promo) == "string" and string.lower(args.promo) or ""
		local chosen, fallback
		for _, mv in ipairs(Chess.legalMovesFrom(m.state, args.from)) do
			if mv.to == args.to then
				if mv.promo == "" or mv.promo == promo then
					chosen = mv
					break
				elseif promo == "" and mv.promo == "q" then
					fallback = mv
				end
			end
		end
		chosen = chosen or fallback
		if not chosen then
			return fail(player, "Недопустимый ход")
		end
		applyMove(m, chosen)
	end)
	if not ok then
		warn("[ChesseRob] MakeMove: " .. tostring(err))
	end
end)

remotes.Resign.OnServerEvent:Connect(function(player, args)
	local rec = recOf(player)
	if not rec or not rec.match then
		return
	end
	local m = rec.match
	local myColor = m.white.rec == rec and "w" or "b"
	finishMatch(m, otherColor(myColor), "resignation")
end)

remotes.OfferDraw.OnServerEvent:Connect(function(player, args)
	local rec = recOf(player)
	if not rec or not rec.match then
		return
	end
	local m = rec.match
	if m.status ~= "active" then
		return
	end
	local myColor = m.white.rec == rec and "w" or "b"
	local opp = entryOf(m, otherColor(myColor))
	if opp.isBot then
		-- бот принимает ничью, если позиция примерно равна
		if math.abs(BotEngine.evaluate(m.state, opp.bot)) <= 60 then
			return finishMatch(m, nil, "agreement")
		end
		return send(player, "DrawDeclined", {})
	end
	m.drawOffer = myColor
	send(opp.rec.player, "DrawOffer", { matchId = m.id })
end)

remotes.AnswerDraw.OnServerEvent:Connect(function(player, args)
	local rec = recOf(player)
	if not rec or not rec.match or type(args) ~= "table" then
		return
	end
	local m = rec.match
	local myColor = m.white.rec == rec and "w" or "b"
	if not m.drawOffer or m.drawOffer == myColor then
		return
	end
	local offerer = entryOf(m, m.drawOffer)
	if args.accept then
		finishMatch(m, nil, "agreement")
	else
		m.drawOffer = nil
		send(offerer.rec and offerer.rec.player, "DrawDeclined", {})
	end
end)

remotes.LeaveMatch.OnServerEvent:Connect(function(player, args)
	local rec = recOf(player)
	if not rec or not rec.match then
		return
	end
	local m = rec.match
	if m.status == "active" then
		local myColor = m.white.rec == rec and "w" or "b"
		finishMatch(m, otherColor(myColor), "abandonment")
	end
	rec.match = nil
	broadcastRoster()
end)

----------------------------------------------------------------
-- Подключение и отключение игроков
----------------------------------------------------------------

local function onPlayerAdded(player)
	local data = loadData(player)
	local rec = { uid = player.UserId, name = player.Name, player = player, data = data, match = nil }
	online[player.UserId] = rec
end

-- Клиент сообщает, что его обработчики готовы; только тогда шлём начальные данные.
remotes.Ready.OnServerEvent:Connect(function(player)
	local rec = recOf(player)
	if not rec then
		return
	end
	send(player, "Init", {
		elo = rec.data.elo,
		wins = rec.data.wins,
		draws = rec.data.draws,
		losses = rec.data.losses,
		friends = rec.data.friends,
		players = roster(),
	})
	broadcastRoster()
end)

local function onPlayerRemoving(player)
	local rec = online[player.UserId]
	if not rec then
		return
	end
	if rec.match and rec.match.status == "active" then
		local m = rec.match
		local myColor = m.white.rec == rec and "w" or "b"
		finishMatch(m, otherColor(myColor), "abandonment")
	end
	-- отменяем ожидающие вызовы
	for id, ch in pairs(challenges) do
		if ch.from == rec or ch.to == rec then
			challenges[id] = nil
		end
	end
	for id, req in pairs(friendReqs) do
		if req.from == rec or req.to == rec then
			friendReqs[id] = nil
		end
	end
	saveData(rec)
	online[player.UserId] = nil
	broadcastRoster()
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayerAdded(p)
end
