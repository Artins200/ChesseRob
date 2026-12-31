-- ChessClient.lua — локальный скрипт: связывает интерфейс и сервер.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

local Chess = require(ReplicatedStorage:WaitForChild("Chess"))
local Util = require(ReplicatedStorage:WaitForChild("Util"))
local BotData = require(ReplicatedStorage:WaitForChild("BotData"))
local Theme = require(ReplicatedStorage:WaitForChild("Theme"))
local UI = require(ReplicatedStorage:WaitForChild("ChessUI"))

----------------------------------------------------------------
-- Удалённые события
----------------------------------------------------------------

local remotesFolder = ReplicatedStorage:WaitForChild("ChessRemotes")
local R = {}
for _, name in pairs(Util.Remotes) do
	R[name] = remotesFolder:WaitForChild(name)
end

----------------------------------------------------------------
-- Состояние клиента
----------------------------------------------------------------

local client = {
	myUid = player.UserId,
	name = player.Name,
	elo = 1200,
	wins = 0,
	draws = 0,
	losses = 0,
	friends = {},
	players = {},
	tc = "b5",
	tier = "all",
	orientation = "w",
	match = nil,
	myColor = "w",
	state = nil,
	board = nil,
	lastMove = nil,
	checkSq = nil,
	clocks = nil,
	sanLog = {},
	selected = -1,
	selectedTargets = {},
	pendingPromo = nil,
}

----------------------------------------------------------------
-- Помощники
----------------------------------------------------------------

local function myEntry()
	local m = client.match
	if not m then
		return nil
	end
	return client.myColor == "w" and m.white or m.black
end

local function oppEntry()
	local m = client.match
	if not m then
		return nil
	end
	return client.myColor == "w" and m.black or m.white
end

local function isMyTurn()
	local m = client.match
	return m ~= nil and m.status == "active" and client.state ~= nil and client.state.turn == client.myColor
end

local function sendMove(from, to, promo)
	local m = client.match
	if not m then
		return
	end
	R.MakeMove:FireServer({
		matchId = m.matchId,
		from = from,
		to = to,
		promo = promo or "",
	})
	client.selected = -1
	client.selectedTargets = {}
	client.pendingPromo = nil
	UI.clearSelection()
end

----------------------------------------------------------------
-- API для интерфейса
----------------------------------------------------------------

local api = {}

-- «Играть»: бот, чей рейтинг ближе всего к вашему (из трёх ближайших — случайный)
function api.onQuickPlay()
	local candidates = {}
	for _, bot in ipairs(BotData.Bots) do
		if bot.tier ~= "silly" then
			table.insert(candidates, { bot = bot, diff = math.abs(bot.elo - client.elo) })
		end
	end
	table.sort(candidates, function(a, b) return a.diff < b.diff end)
	local pick = candidates[math.random(1, math.min(3, #candidates))]
	if pick then
		R.StartBotMatch:FireServer({ botId = pick.bot.id, tc = client.tc })
	end
end

function api.onPlayBot(botId)
	R.StartBotMatch:FireServer({ botId = botId, tc = client.tc })
end

function api.onChallenge(uid)
	R.ChallengePlayer:FireServer({ targetUid = uid, tc = client.tc })
end

function api.onAddFriend(name)
	R.AddFriend:FireServer({ username = name })
end

function api.onRemoveFriend(uid)
	R.RemoveFriend:FireServer({ uid = uid })
end

function api.onAnswerChallenge(id, accept)
	R.AnswerChallenge:FireServer({ id = id, accept = accept })
end

function api.onAnswerFriend(id, accept)
	R.AnswerFriend:FireServer({ id = id, accept = accept })
end

function api.onSquare(sq)
	local m = client.match
	if not m or m.status ~= "active" then
		return
	end
	if not isMyTurn() or not client.state then
		return
	end
	if client.selected == sq then
		client.selected = -1
		client.selectedTargets = {}
		UI.clearSelection()
		return
	end
	local piece = client.board[sq]
	if piece and piece ~= "" and Chess.colorOf(piece) == client.myColor then
		local moves = Chess.legalMovesFrom(client.state, sq)
		local targets, targetMap = {}, {}
		for _, mv in ipairs(moves) do
			targets[mv.to] = true
			targetMap[mv.to] = mv
		end
		client.selected = sq
		client.selectedTargets = targetMap
		UI.setSelected(sq, targets)
		Theme.playSound("Notify", 1.7)
		return
	end
	local mv = client.selectedTargets[sq]
	if mv then
		if mv.promo ~= "" then
			client.pendingPromo = mv
			UI.showPromotion()
		else
			sendMove(mv.from, mv.to, "")
		end
	end
end

function api.onPromotion(promo)
	local mv = client.pendingPromo
	if mv then
		sendMove(mv.from, mv.to, promo)
	end
end

function api.onResign()
	local m = client.match
	if m then
		R.Resign:FireServer({ matchId = m.matchId })
	end
end

function api.onOfferDraw()
	local m = client.match
	if m then
		R.OfferDraw:FireServer({ matchId = m.matchId })
	end
end

function api.onAnswerDraw(accept)
	local m = client.match
	if m then
		R.AnswerDraw:FireServer({ matchId = m.matchId, accept = accept })
	end
end

function api.onLeave()
	local m = client.match
	if m then
		R.LeaveMatch:FireServer({ matchId = m.matchId })
	end
	client.match = nil
	client.state = nil
	client.board = nil
	client.selected = -1
	client.selectedTargets = {}
	UI.hideGameOver()
	UI.hidePromotion()
	UI.showMain()
end

function api.onRematch()
	local m = client.match
	if not m then
		return
	end
	UI.hideGameOver()
	if m.white.isBot or m.black.isBot then
		local botId = m.white.isBot and m.white.botId or m.black.botId
		R.StartBotMatch:FireServer({ botId = botId, tc = client.tc })
	else
		local opp = client.myColor == "w" and m.black or m.white
		R.ChallengePlayer:FireServer({ targetUid = opp.uid, tc = client.tc })
	end
end

function api.onFlipBoard()
	UI.flipBoard()
end

----------------------------------------------------------------
-- Обработчики сервера
----------------------------------------------------------------

local function applyMatchPayload(payload)
	client.match = {
		matchId = payload.matchId,
		status = payload.status or "active",
		white = payload.white,
		black = payload.black,
		tc = payload.tc,
		result = payload.result,
	}
	client.myColor = payload.yourColor
	client.state = Chess.stateFromParts(payload.state.board, payload.state.turn, payload.state.castling,
		payload.state.ep, payload.state.halfmove, payload.state.fullmove)
	client.board = payload.state.board
	client.lastMove = payload.lastMove
	client.sanLog = payload.sanLog or {}
	client.orientation = payload.yourColor
	client.selected = -1
	client.selectedTargets = {}
	if payload.state.turn then
		if Chess.inCheck(client.state, payload.state.turn) then
			client.checkSq = Chess.findKing(client.state.board, payload.state.turn)
		else
			client.checkSq = nil
		end
	end
	UI.setGamePlayers(payload.white, payload.black, payload.yourColor)
	UI.setClockSnapshot(payload.clocks)
	UI.refreshMoveList(client.sanLog)
	UI.hideGameOver()
	UI.showGame()
	UI.renderBoard(client.board, payload.lastMove, client.checkSq)
end

R.MatchStart.OnClientEvent:Connect(function(payload)
	applyMatchPayload(payload)
end)

R.GameUpdate.OnClientEvent:Connect(function(payload)
	if not client.match or client.match.matchId ~= payload.matchId then
		return
	end
	local prevBoard = client.board
	client.match.status = payload.status
	client.match.result = payload.result
	client.state = Chess.stateFromParts(payload.state.board, payload.state.turn, payload.state.castling,
		payload.state.ep, payload.state.halfmove, payload.state.fullmove)
	client.board = payload.state.board
	client.lastMove = payload.lastMove
	client.sanLog = payload.sanLog or client.sanLog
	if Chess.inCheck(client.state, payload.state.turn) then
		client.checkSq = Chess.findKing(client.state.board, payload.state.turn)
	else
		client.checkSq = nil
	end
	UI.setClockSnapshot(payload.clocks)
	UI.refreshMoveList(client.sanLog)
	UI.renderBoard(client.board, payload.lastMove, client.checkSq, prevBoard)
	if payload.lastMove then
		playMoveSound(payload.lastMove)
	end
	if payload.status == "finished" then
		client.selected = -1
		client.selectedTargets = {}
		UI.showGameOver(payload)
	end
end)

R.Init.OnClientEvent:Connect(function(payload)
	client.elo = payload.elo or 1200
	client.wins = payload.wins or 0
	client.draws = payload.draws or 0
	client.losses = payload.losses or 0
	client.friends = payload.friends or {}
	client.players = payload.players or {}
	UI.setPlayerCard({
		name = client.name,
		elo = client.elo,
		wins = client.wins,
		draws = client.draws,
		losses = client.losses,
	})
	UI.refreshTcChips()
	if payload.match then
		applyMatchPayload(payload.match)
	end
end)

R.Roster.OnClientEvent:Connect(function(payload)
	client.players = payload.players or {}
	if UI.isFriendsVisible and UI.isFriendsVisible() then
		UI.refreshFriends()
	end
end)

R.EloUpdate.OnClientEvent:Connect(function(payload)
	client.elo = payload.elo or client.elo
	UI.setPlayerCard({
		name = client.name,
		elo = client.elo,
		wins = client.wins,
		draws = client.draws,
		losses = client.losses,
	})
end)

R.Toast.OnClientEvent:Connect(function(payload)
	UI.toast(payload.text or "", payload.kind or "info")
end)

R.Error.OnClientEvent:Connect(function(payload)
	UI.toast(payload.text or "Ошибка", "error")
end)

R.ChallengeReceived.OnClientEvent:Connect(function(payload)
	UI.toastChallenge(payload)
end)

R.ChallengeResolved.OnClientEvent:Connect(function(payload)
	if payload.accepted then
		UI.toast(payload.byName .. " принял вызов!", "info")
	else
		UI.toast(payload.byName .. " отклонил вызов", "info")
	end
end)

R.FriendRequest.OnClientEvent:Connect(function(payload)
	UI.toastFriendRequest(payload)
end)

R.FriendList.OnClientEvent:Connect(function(payload)
	client.friends = payload.friends or {}
	if UI.isFriendsVisible and UI.isFriendsVisible() then
		UI.refreshFriends()
	end
end)

R.DrawOffer.OnClientEvent:Connect(function(payload)
	UI.toastDrawOffer(payload)
end)

R.DrawDeclined.OnClientEvent:Connect(function(payload)
	UI.toast("Соперник отклонил ничью", "info")
end)

----------------------------------------------------------------
-- Звуки ходов
----------------------------------------------------------------

local lastMoveSoundAt = 0
function playMoveSound(lastMove)
	local now = os.clock()
	if now - lastMoveSoundAt < 0.05 then
		return
	end
	lastMoveSoundAt = now
	if lastMove and lastMove.captured then
		Theme.playSound("Capture", 0.85)
	else
		Theme.playSound("Move", 1)
	end
end

----------------------------------------------------------------
-- Старт интерфейса
----------------------------------------------------------------

UI.init(api, client)

-- сообщаем серверу, что обработчики готовы
R.Ready:FireServer()
