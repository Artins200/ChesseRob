-- BotEngine.lua — «мозг» ботов: поиск с альфа-бетой, дебютная книга,
-- адаптация под стиль игрока и особые характеры.
local Chess = require(script.Parent:WaitForChild("Chess"))
local BotData = require(script.Parent:WaitForChild("BotData"))

local BotEngine = {}

local MATE = 100000
local INF = 1000000

local VAL = { p = 100, n = 320, b = 330, r = 500, q = 900, k = 0 }

----------------------------------------------------------------
-- Позиционные таблицы (a8..h1, как в индексации доски)
----------------------------------------------------------------

local PST_PAWN = {
	0, 0, 0, 0, 0, 0, 0, 0,
	50, 50, 50, 50, 50, 50, 50, 50,
	10, 10, 20, 30, 30, 20, 10, 10,
	5, 5, 10, 25, 25, 10, 5, 5,
	0, 0, 0, 20, 20, 0, 0, 0,
	5, -5, -10, 0, 0, -10, -5, 5,
	5, 10, 10, -20, -20, 10, 10, 5,
	0, 0, 0, 0, 0, 0, 0, 0,
}

local PST_KNIGHT = {
	-50, -40, -30, -30, -30, -30, -40, -50,
	-40, -20, 0, 0, 0, 0, -20, -40,
	-30, 0, 10, 15, 15, 10, 0, -30,
	-30, 5, 15, 20, 20, 15, 5, -30,
	-30, 0, 15, 20, 20, 15, 0, -30,
	-30, 5, 10, 15, 15, 10, 5, -30,
	-40, -20, 0, 5, 5, 0, -20, -40,
	-50, -40, -30, -30, -30, -30, -40, -50,
}

local PST_BISHOP = {
	-20, -10, -10, -10, -10, -10, -10, -20,
	-10, 0, 0, 0, 0, 0, 0, -10,
	-10, 0, 5, 10, 10, 5, 0, -10,
	-10, 5, 5, 10, 10, 5, 5, -10,
	-10, 0, 10, 10, 10, 10, 0, -10,
	-10, 10, 10, 10, 10, 10, 10, -10,
	-10, 5, 0, 0, 0, 0, 5, -10,
	-20, -10, -10, -10, -10, -10, -10, -20,
}

local PST_ROOK = {
	0, 0, 0, 0, 0, 0, 0, 0,
	5, 10, 10, 10, 10, 10, 10, 5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	0, 0, 0, 5, 5, 0, 0, 0,
}

local PST_QUEEN = {
	-20, -10, -10, -5, -5, -10, -10, -20,
	-10, 0, 0, 0, 0, 0, 0, -10,
	-10, 0, 5, 5, 5, 5, 0, -10,
	-5, 0, 5, 5, 5, 5, 0, -5,
	0, 0, 5, 5, 5, 5, 0, -5,
	-10, 5, 5, 5, 5, 5, 0, -10,
	-10, 0, 5, 0, 0, 0, 0, -10,
	-20, -10, -10, -5, -5, -10, -10, -20,
}

local PST_KING_MID = {
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-20, -30, -30, -40, -40, -30, -30, -20,
	-10, -20, -20, -20, -20, -20, -20, -10,
	20, 20, 0, 0, 0, 0, 20, 20,
	20, 30, 10, 0, 0, 10, 30, 20,
}

local PST_KING_END = {
	-50, -40, -30, -20, -20, -30, -40, -50,
	-30, -20, -10, 0, 0, -10, -20, -30,
	-30, -10, 20, 30, 30, 20, -10, -30,
	-30, -10, 30, 40, 40, 30, -10, -30,
	-30, -10, 30, 40, 40, 30, -10, -30,
	-30, -10, 20, 30, 30, 20, -10, -30,
	-30, -30, 0, 0, 0, 0, -30, -30,
	-50, -30, -30, -30, -30, -30, -30, -50,
}

local PST = { p = PST_PAWN, n = PST_KNIGHT, b = PST_BISHOP, r = PST_ROOK, q = PST_QUEEN }

local function mirror(sq)
	return (7 - math.floor(sq / 8)) * 8 + (sq % 8)
end

local function isEndgame(state)
	local queens, rooks, minors = 0, 0, 0
	for i = 0, 63 do
		local pl = string.lower(state.board[i])
		if pl == "q" then
			queens = queens + 1
		elseif pl == "r" then
			rooks = rooks + 1
		elseif pl == "b" or pl == "n" then
			minors = minors + 1
		end
	end
	if queens == 0 then
		return true
	end
	if queens == 2 and rooks == 0 and minors <= 2 then
		return true
	end
	return false
end

-- Оценка позиции в центипешках (плюс — преимущество белых).
function BotEngine.evaluate(state, bot)
	local score = 0
	local bishopsW, bishopsB = 0, 0
	local endgame = isEndgame(state)
	for i = 0, 63 do
		local p = state.board[i]
		if p ~= "" then
			local pl = string.lower(p)
			local white = Chess.colorOf(p) == "w"
			local sign = white and 1 or -1
			local idx = white and (i + 1) or (mirror(i) + 1)
			local v
			if pl == "k" then
				v = endgame and PST_KING_END[idx] or PST_KING_MID[idx]
			else
				v = (VAL[pl] or 0) + PST[pl][idx]
			end
			score = score + sign * v
			if pl == "b" then
				if white then
					bishopsW = bishopsW + 1
				else
					bishopsB = bishopsB + 1
				end
			end
		end
	end
	if bishopsW >= 2 then
		score = score + 25
	end
	if bishopsB >= 2 then
		score = score - 25
	end
	-- пешечный щит короля
	score = score + BotEngine.shield(state, "w", bot) - BotEngine.shield(state, "b", bot)
	-- атмосфера вокруг короля соперника (для атакующих ботов)
	if bot and bot.personality == "aggressive" then
		score = score + BotEngine.kingZoneAttack(state, bot, "w") - BotEngine.kingZoneAttack(state, bot, "b")
	end
	return score
end

function BotEngine.shield(state, color, bot)
	local ksq = Chess.findKing(state.board, color)
	if ksq < 0 then
		return 0
	end
	local dir = color == "w" and 1 or -1 -- в какую сторону смотрят защитные пешки
	local weight = 8
	if bot and bot.defensiveness then
		weight = 8 + 6 * bot.defensiveness
	end
	local total = 0
	local f = Chess.fileOf(ksq)
	local r = Chess.rankOf(ksq)
	for df = -1, 1 do
		for dr = 1, 2 do
			local nf, nr = f + df, r + dir * dr
			if nf >= 0 and nf <= 7 and nr >= 1 and nr <= 8 then
				local p = state.board[(8 - nr) * 8 + nf]
				if p ~= "" and Chess.colorOf(p) == color and string.lower(p) == "p" then
					total = total + weight
				end
			end
		end
	end
	return math.min(total, 24 + 8 * (bot and bot.defensiveness or 0.5))
end

function BotEngine.kingZoneAttack(state, bot, byColor)
	local enemyKing = Chess.findKing(state.board, byColor == "w" and "b" or "w")
	if enemyKing < 0 then
		return 0
	end
	local f = Chess.fileOf(enemyKing)
	local r = Chess.rankOf(enemyKing)
	local count = 0
	for df = -1, 1 do
		for dr = -1, 1 do
			if df ~= 0 or dr ~= 0 then
				local nf, nr = f + df, r + dr
				if nf >= 0 and nf <= 7 and nr >= 1 and nr <= 8 then
					if Chess.isAttacked(state.board, (8 - nr) * 8 + nf, byColor) then
						count = count + 1
					end
				end
			end
		end
	end
	local sign = byColor == "w" and 1 or -1
	return sign * count * 6 * ((bot and bot.aggression) or 0.5)
end

local function evaluateFor(state, stm, bot)
	local s = BotEngine.evaluate(state, bot)
	return stm == "w" and s or -s
end

----------------------------------------------------------------
-- Поиск
----------------------------------------------------------------

local function moveKey(from, to, promo)
	local pv = 0
	if promo and promo ~= "" then
		pv = string.byte(promo)
	end
	return from * 100000 + to * 1000 + pv
end

local function orderMoves(moves, ttMove, killer)
	local scored = {}
	for i, m in ipairs(moves) do
		local s = 0
		if ttMove and m.from == ttMove.from and m.to == ttMove.to and m.promo == ttMove.promo then
			s = 10000000
		elseif m.captured ~= "" or m.ep then
			s = 100000 + VAL[string.lower(m.captured)] * 10 - VAL[string.lower(m.piece)]
		end
		if m.promo ~= "" then
			s = s + 90000
		end
		if killer and killer.from == m.from and killer.to == m.to then
			s = s + 50000
		end
		scored[i] = { m, s }
	end
	table.sort(scored, function(a, b)
		return a[2] > b[2]
	end)
	for i = 1, #scored do
		moves[i] = scored[i][1]
	end
	return moves
end

local function quiesce(bot, state, alpha, beta, ply, ctx, qdepth)
	ctx.nodes = ctx.nodes + 1
	if ctx.nodes % 512 == 0 and os.clock() > ctx.deadline then
		ctx.aborted = true
		return 0
	end
	if ctx.aborted then
		return 0
	end
	local stm = state.turn
	local inChk = Chess.inCheck(state, stm)
	if not inChk then
		local stand = evaluateFor(state, stm, bot)
		if stand >= beta then
			return stand
		end
		if stand > alpha then
			alpha = stand
		end
	end
	if qdepth >= (bot.qdepth or 0) and not inChk then
		return evaluateFor(state, stm, bot)
	end
	local moves = Chess.legalMoves(state)
	if #moves == 0 then
		if inChk then
			return -MATE + ply
		end
		return 0
	end
	orderMoves(moves, nil, nil)
	local best = alpha
	for _, m in ipairs(moves) do
		if not inChk and m.captured == "" and not m.ep and m.promo == "" then
			break -- остальные тоже тихие (упорядочено)
		end
		local ns = Chess.makeMove(state, m)
		local score = -quiesce(bot, ns, -beta, -alpha, ply + 1, ctx, qdepth + 1)
		if ctx.aborted then
			return 0
		end
		if score > best then
			best = score
		end
		if score > alpha then
			alpha = score
		end
		if alpha >= beta then
			break
		end
	end
	return best
end

local function search(bot, state, depth, alpha, beta, ply, ctx)
	if ctx.aborted then
		return 0
	end
	ctx.nodes = ctx.nodes + 1
	if ctx.nodes % 512 == 0 and os.clock() > ctx.deadline then
		ctx.aborted = true
		return 0
	end
	local stm = state.turn
	if state.halfmove >= 100 then
		return 0
	end
	local inChk = Chess.inCheck(state, stm)
	if depth <= 0 then
		return quiesce(bot, state, alpha, beta, ply, ctx, 0)
	end
	-- таблица транспозиций
	local key = state.key
	local tt = ctx.tt[key]
	local ttMove = nil
	if tt and tt.depth >= depth and ply > 0 then
		if tt.flag == 0 then
			return tt.score
		elseif tt.flag == 1 and tt.score > alpha then
			alpha = tt.score
		elseif tt.flag == 2 and tt.score < beta then
			beta = tt.score
		end
		if alpha >= beta then
			return tt.score
		end
	end
	if tt then
		ttMove = tt.best
	end
	local moves = Chess.legalMoves(state)
	if #moves == 0 then
		if inChk then
			return -MATE + ply
		end
		return 0
	end
	orderMoves(moves, ttMove, ctx.killer[ply])
	local best = -INF
	local bestMove = nil
	local origAlpha = alpha
	for _, m in ipairs(moves) do
		local ns = Chess.makeMove(state, m)
		local score = -search(bot, ns, depth - 1, -beta, -alpha, ply + 1, ctx)
		if ctx.aborted then
			return 0
		end
		if score > best then
			best = score
			bestMove = m
		end
		if score > alpha then
			alpha = score
		end
		if alpha >= beta then
			ctx.killer[ply] = m
			break
		end
	end
	local flag = 0
	if best <= origAlpha then
		flag = 2
	elseif best >= beta then
		flag = 1
	end
	ctx.tt[key] = { depth = depth, score = best, flag = flag, best = bestMove }
	return best
end

local function rootSearch(bot, state, depth, ctx)
	local moves = Chess.legalMoves(state)
	if #moves == 0 then
		return nil
	end
	orderMoves(moves, nil, ctx.killer[1])
	local best = -INF
	local bestMove = moves[1]
	local alpha = -INF
	local scores = {}
	for _, m in ipairs(moves) do
		local ns = Chess.makeMove(state, m)
		local score = -search(bot, ns, depth - 1, -INF, -alpha, 1, ctx)
		if ctx.aborted then
			return nil
		end
		scores[m] = score
		if score > best then
			best = score
			bestMove = m
		end
		if score > alpha then
			alpha = score
		end
	end
	return { move = bestMove, score = best, scores = scores }
end

-- Итеративное углубление с бюджетом времени.
function BotEngine.think(bot, state, budget)
	local deadline = os.clock() + (budget or 0.5)
	local ctx = { nodes = 0, aborted = false, deadline = deadline, tt = {}, killer = {} }
	local moves = Chess.legalMoves(state)
	if #moves == 0 then
		return nil, 0, nil
	end
	if #moves == 1 then
		return moves[1], 0, { [moves[1]] = 0 }
	end
	local best = moves[1]
	local bestScore = -INF
	local lastScores = nil
	for depth = 1, (bot.maxDepth or 2) do
		if depth > 1 and os.clock() > deadline then
			break
		end
		local res = rootSearch(bot, state, depth, ctx)
		if not res then
			break
		end
		best = res.move
		bestScore = res.score
		lastScores = res.scores
		if bestScore > MATE - 200 then
			break
		end
		if os.clock() > deadline then
			break
		end
	end
	return best, bestScore, lastScores
end

----------------------------------------------------------------
-- Дебютная книга
----------------------------------------------------------------

local function coordToMoveKey(coord)
	local from = Chess.parseSquare(string.sub(coord, 1, 2))
	local to = Chess.parseSquare(string.sub(coord, 3, 4))
	if from < 0 or to < 0 then
		return -1
	end
	return moveKey(from, to, "")
end

function BotEngine.bookMove(bot, state, history, profile)
	local maxBook = bot.book or 0
	if maxBook <= 0 or #history >= maxBook then
		return nil
	end
	local key = table.concat(history, " ")
	local node = BotData.book[key]
	if not node and bot.special == "gambit" then
		node = BotData.gambitBook[key]
	end
	if not node then
		return nil
	end
	local legal = {}
	for _, m in ipairs(Chess.legalMoves(state)) do
		legal[moveKey(m.from, m.to, m.promo)] = m
	end
	local counterSet = nil
	if profile and (bot.adapt or 0) > 0 and profile.topOpening and BotData.counters[profile.topOpening] then
		counterSet = {}
		for _, mv in ipairs(BotData.counters[profile.topOpening]) do
			counterSet[mv] = true
		end
	end
	local candidates = {}
	for _, entry in ipairs(node) do
		local coord, w = entry[1], entry[2]
		local m = legal[coordToMoveKey(coord)]
		if m then
			if counterSet and not counterSet[coord] then
				w = w * 0.25
			end
			candidates[#candidates + 1] = { m = m, w = w }
		end
	end
	if #candidates == 0 then
		return nil
	end
	local total = 0
	for _, c in ipairs(candidates) do
		total = total + c.w
	end
	local roll = math.random() * total
	for _, c in ipairs(candidates) do
		roll = roll - c.w
		if roll <= 0 then
			return c.m
		end
	end
	return candidates[#candidates].m
end

----------------------------------------------------------------
-- Адаптация под игрока
----------------------------------------------------------------

-- profile: { hotSquares = {sq=true}, weakSquares = {sq=true}, topOpening = "e2e4", ... }
function BotEngine.applyProfile(bot, state, profile, scores, moves)
	if not scores then
		return
	end
	local botColor = state.turn
	local enemy = botColor == "w" and "b" or "w"
	local hot = profile.hotSquares or {}
	local weak = profile.weakSquares or {}
	local adapt = bot.adapt or 0
	for _, m in ipairs(moves) do
		local s = scores[m]
		if s then
			local adj = 0
			local ns = Chess.makeMove(state, m)
			-- 1) наша фигура окажется под боем и без защиты — осторожничаем
			if Chess.isAttacked(ns.board, m.to, enemy) and not Chess.isAttacked(ns.board, m.to, botColor) then
				adj = adj - 25 * adapt * (Chess.pieceValue(m.piece) / 100)
			end
			-- 2) давим клетки, где у игрока часто гибнут фигуры
			if weak[m.to] then
				adj = adj + 12 * adapt
			end
			-- 3) не суём фигуры на клетки, где игрок любит бить
			if hot[m.to] then
				adj = adj - 10 * adapt
			end
			-- 4) шах приветствуется
			if Chess.inCheck(ns, enemy) then
				adj = adj + 8 * adapt
			end
			scores[m] = s + adj
		end
	end
end

----------------------------------------------------------------
-- Особые характеры
----------------------------------------------------------------

local function rot180(sq)
	local f = Chess.fileOf(sq)
	local r = Chess.rankOf(sq)
	return (r - 1) * 8 + (7 - f)
end

local function countAttackedEnemies(state, moves)
	-- для ловушечника: сколько фигур соперника будет под боем после нашего хода
	local results = {}
	for _, m in ipairs(moves) do
		local ns = Chess.makeMove(state, m)
		local enemy = Chess.colorOf(m.piece) == "w" and "b" or "w"
		local count = 0
		for i = 0, 63 do
			local p = ns.board[i]
			if p ~= "" and Chess.colorOf(p) == enemy then
				if Chess.isAttacked(ns.board, i, Chess.colorOf(m.piece)) then
					count = count + 1
				end
			end
		end
		results[m] = count
	end
	return results
end

local function findHangingMove(state, moves)
	-- для щедрого Степана: ход, после которого наша фигура остаётся висеть
	local best, bestVal = nil, 0
	for _, m in ipairs(moves) do
		local ns = Chess.makeMove(state, m)
		local color = Chess.colorOf(m.piece)
		local enemy = color == "w" and "b" or "w"
		if Chess.isAttacked(ns.board, m.to, enemy) and not Chess.isAttacked(ns.board, m.to, color) then
			local v = Chess.pieceValue(m.piece)
			if v > bestVal then
				bestVal = v
				best = m
			end
		end
	end
	return best
end

function BotEngine.specialMove(bot, state, moves, lastMove)
	local special = bot.special
	if not special then
		return nil
	end
	if special == "random" then
		return moves[math.random(#moves)]
	end
	if special == "pawn" then
		local pawns = {}
		for _, m in ipairs(moves) do
			if string.lower(m.piece) == "p" then
				pawns[#pawns + 1] = m
			end
		end
		if #pawns > 0 then
			-- приоритет двойным ходам и взятиям
			local preferred = {}
			for _, m in ipairs(pawns) do
				if m.double or m.captured ~= "" then
					preferred[#preferred + 1] = m
				end
			end
			local pool = #preferred > 0 and preferred or pawns
			return pool[math.random(#pool)]
		end
		return moves[math.random(#moves)]
	end
	if special == "capture" then
		local caps = {}
		for _, m in ipairs(moves) do
			if m.captured ~= "" or m.ep then
				caps[#caps + 1] = m
			end
		end
		if #caps > 0 then
			table.sort(caps, function(a, b)
				return Chess.pieceValue(a.captured) > Chess.pieceValue(b.captured)
			end)
			return caps[1]
		end
		return moves[math.random(#moves)]
	end
	if special == "pacifist" then
		local quiet = {}
		for _, m in ipairs(moves) do
			if m.captured == "" and not m.ep and m.castle == "" then
				quiet[#quiet + 1] = m
			end
		end
		local pool = #quiet > 0 and quiet or moves
		return pool[math.random(#pool)]
	end
	if special == "mirror" and lastMove then
		local from = rot180(lastMove.from)
		local to = rot180(lastMove.to)
		local wantPiece = lastMove.piece == string.upper(lastMove.piece) and string.lower(lastMove.piece) or string.upper(lastMove.piece)
		if state.board[from] == wantPiece then
			for _, m in ipairs(moves) do
				if m.from == from and m.to == to then
					return m
				end
			end
		end
		return moves[math.random(#moves)]
	end
	if special == "trapper" then
		local counts = countAttackedEnemies(state, moves)
		local best, bestCount = nil, -1
		for _, m in ipairs(moves) do
			if counts[m] > bestCount then
				bestCount = counts[m]
				best = m
			end
		end
		return best or moves[math.random(#moves)]
	end
	if special == "giveaway" then
		local hang = findHangingMove(state, moves)
		if hang and math.random() < 0.75 then
			return hang
		end
		return moves[math.random(#moves)]
	end
	if special == "gambit" then
		-- если книга не сработала — просто наступаем пешками, предлагая размен
		local pawnMoves = {}
		for _, m in ipairs(moves) do
			if string.lower(m.piece) == "p" and m.captured == "" then
				pawnMoves[#pawnMoves + 1] = m
			end
		end
		if #pawnMoves > 0 then
			return pawnMoves[math.random(#pawnMoves)]
		end
		return moves[math.random(#moves)]
	end
	return nil
end

----------------------------------------------------------------
-- Главная точка входа
----------------------------------------------------------------

-- opts: { history = {"e2e4", ...}, profile = {...}, lastMove = move, budget = seconds }
-- Возвращает move, score.
function BotEngine.chooseMove(bot, state, opts)
	opts = opts or {}
	local history = opts.history or {}
	local profile = opts.profile
	local lastMove = opts.lastMove
	local budget = opts.budget or bot.budget or 0.5
	local moves = Chess.legalMoves(state)
	if #moves == 0 then
		return nil, 0
	end
	if #moves == 1 then
		return moves[1], 0
	end

	-- дебютная книга
	local bookMove = BotEngine.bookMove(bot, state, history, profile)
	if bookMove then
		return bookMove, 0
	end

	-- особые характеры
	if bot.special then
		local sm = BotEngine.specialMove(bot, state, moves, lastMove)
		if sm then
			return sm, 0
		end
	end

	local best, bestScore, scores = BotEngine.think(bot, state, budget)

	-- не ходим в уже встречавшиеся позиции (иначе бот может вечно «бегать»)
	if opts.repCounts and scores then
		for _, m in ipairs(moves) do
			local ns = Chess.makeMove(state, m)
			local c = opts.repCounts[ns.key]
			if c then
				scores[m] = (scores[m] or 0) - 350 * math.min(c, 2)
			end
		end
	end

	-- адаптация под стиль игрока
	if profile and (bot.adapt or 0) > 0 then
		BotEngine.applyProfile(bot, state, profile, scores, moves)
	end

	-- шум для слабых ботов
	if bot.noise and bot.noise > 0 and scores then
		for _, m in ipairs(moves) do
			scores[m] = (scores[m] or 0) + (math.random() * 2 - 1) * bot.noise
		end
	end

	local chosen, chosenScore = nil, -INF
	if scores then
		for _, m in ipairs(moves) do
			local s = scores[m] or 0
			if s > chosenScore then
				chosenScore = s
				chosen = m
			end
		end
	end
	if not chosen then
		chosen = moves[math.random(#moves)]
		chosenScore = 0
	end

	-- осечка (blunder)
	if bot.blunder and bot.blunder > 0 and scores and math.random() < bot.blunder then
		local candidates = {}
		for _, m in ipairs(moves) do
			local s = scores[m]
			if s and chosenScore - s < 250 then
				candidates[#candidates + 1] = m
			end
		end
		if #candidates > 1 then
			chosen = candidates[math.random(#candidates)]
		else
			chosen = moves[math.random(#moves)]
		end
	end

	return chosen, chosenScore
end

BotEngine.MATE = MATE
BotEngine.INF = INF

return BotEngine
