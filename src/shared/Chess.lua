-- Chess.lua — полноценный шахматный движок на чистом Lua.
-- Не использует API Roblox, поэтому работает и на сервере, и на клиенте,
-- а также в обычном Lua-интерпретаторе (удобно тестировать).
--
-- Доска: массив из 64 клеток с индексами 0..63.
-- Индекс 0 = a8 (левый верхний угол), 63 = h1 (правый нижний).
-- Белые ходят "вверх" (индекс уменьшается), чёрные — "вниз".
-- Фигуры: "P","N","B","R","Q","K" — белые, "p","n","b","r","q","k" — чёрные, "" — пусто.

local Chess = {}

Chess.VERSION = "1.0"

----------------------------------------------------------------
-- Базовые утилиты
----------------------------------------------------------------

local KNIGHT_DELTAS = { { 1, 2 }, { 2, 1 }, { 2, -1 }, { 1, -2 }, { -1, -2 }, { -2, -1 }, { -2, 1 }, { -1, 2 } }
local KING_DELTAS = { { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 }, { 0, -1 }, { 1, -1 } }
local BISHOP_DIRS = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local ROOK_DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local FILE_NAMES = "abcdefgh"

local function fileOf(sq)
	return sq % 8
end

local function rankOf(sq) -- 1..8
	return 8 - math.floor(sq / 8)
end

local function sqOf(file, rank)
	return (8 - rank) * 8 + file
end

local function squareName(sq)
	return string.format("%c%d", string.byte(FILE_NAMES, fileOf(sq) + 1), rankOf(sq))
end

local function parseSquare(name)
	if type(name) ~= "string" or #name < 2 then
		return -1
	end
	local f = string.find(FILE_NAMES, string.sub(name, 1, 1), 1, true)
	if not f then
		return -1
	end
	local r = tonumber(string.sub(name, 2))
	if not r then
		return -1
	end
	return (8 - r) * 8 + (f - 1)
end

local function colorOf(piece)
	if piece == nil or piece == "" then
		return ""
	end
	if piece == string.upper(piece) then
		return "w"
	end
	return "b"
end

local function cloneBoard(board)
	local nb = {}
	for i = 0, 63 do
		nb[i] = board[i]
	end
	return nb
end

local function enemyOf(color)
	return color == "w" and "b" or "w"
end

local function pieceValue(piece)
	local v = { p = 100, n = 320, b = 330, r = 500, q = 900, k = 0 }
	return v[string.lower(piece)] or 0
end

Chess.fileOf = fileOf
Chess.rankOf = rankOf
Chess.squareName = squareName
Chess.parseSquare = parseSquare
Chess.colorOf = colorOf
Chess.pieceValue = pieceValue

----------------------------------------------------------------
-- Состояние игры
----------------------------------------------------------------

function Chess.new()
	return {
		board = {},
		turn = "w",
		castling = { K = true, Q = true, k = true, q = true },
		ep = -1,
		halfmove = 0,
		fullmove = 1,
		key = "",
	}
end

function Chess.startpos()
	local s = Chess.new()
	local back = { "r", "n", "b", "q", "k", "b", "n", "r" }
	for file = 0, 7 do
		s.board[sqOf(file, 8)] = back[file + 1]
		s.board[sqOf(file, 7)] = "p"
		s.board[sqOf(file, 6)] = ""
		s.board[sqOf(file, 5)] = ""
		s.board[sqOf(file, 4)] = ""
		s.board[sqOf(file, 3)] = ""
		s.board[sqOf(file, 2)] = "P"
		s.board[sqOf(file, 1)] = string.upper(back[file + 1])
	end
	s.key = Chess.computeKey(s)
	return s
end

function Chess.computeKey(state)
	local t = {}
	for i = 0, 63 do
		t[#t + 1] = state.board[i] ~= "" and state.board[i] or "."
	end
	local s = table.concat(t)
	s = s .. (state.turn == "w" and " w" or " b")
	local c = state.castling
	if c.K then
		s = s .. "K"
	end
	if c.Q then
		s = s .. "Q"
	end
	if c.k then
		s = s .. "k"
	end
	if c.q then
		s = s .. "q"
	end
	if state.ep >= 0 then
		s = s .. " " .. squareName(state.ep)
	end
	return s
end

-- Сборка состояния из частей (для синхронизации с сервером).
function Chess.stateFromParts(board, turn, castling, ep, halfmove, fullmove)
	local s = Chess.new()
	for i = 0, 63 do
		s.board[i] = (board and board[i]) or ""
	end
	s.turn = turn or "w"
	local c = castling or {}
	s.castling = { K = c.K == true, Q = c.Q == true, k = c.k == true, q = c.q == true }
	s.ep = ep or -1
	s.halfmove = halfmove or 0
	s.fullmove = fullmove or 1
	s.key = Chess.computeKey(s)
	return s
end

----------------------------------------------------------------
-- Проверка атак
----------------------------------------------------------------

local function isAttacked(board, sq, byColor)
	local f = fileOf(sq)
	-- Пешки
	if byColor == "w" then
		if f < 7 and board[sq + 9] == "P" then
			return true
		end
		if f > 0 and board[sq + 7] == "P" then
			return true
		end
	else
		-- чёрная пешка бьёт на -7 (влево) и -9 (вправо) от себя
		if f < 7 and board[sq - 7] == "p" then
			return true
		end
		if f > 0 and board[sq - 9] == "p" then
			return true
		end
	end
	-- Кони
	local target = byColor == "w" and "N" or "n"
	for _, d in ipairs(KNIGHT_DELTAS) do
		local nf = f + d[1]
		local nr = rankOf(sq) + d[2]
		if nf >= 0 and nf <= 7 and nr >= 1 and nr <= 8 and board[sqOf(nf, nr)] == target then
			return true
		end
	end
	-- Король
	target = byColor == "w" and "K" or "k"
	for _, d in ipairs(KING_DELTAS) do
		local nf = f + d[1]
		local nr = rankOf(sq) + d[2]
		if nf >= 0 and nf <= 7 and nr >= 1 and nr <= 8 and board[sqOf(nf, nr)] == target then
			return true
		end
	end
	-- Слон и ферзь (диагонали)
	local bq = byColor == "w" and { "B", "Q" } or { "b", "q" }
	for _, d in ipairs(BISHOP_DIRS) do
		local nf, nr = f + d[1], rankOf(sq) + d[2]
		while nf >= 0 and nf <= 7 and nr >= 1 and nr <= 8 do
			local p = board[sqOf(nf, nr)]
			if p ~= "" then
				if p == bq[1] or p == bq[2] then
					return true
				end
				break
			end
			nf, nr = nf + d[1], nr + d[2]
		end
	end
	-- Ладья и ферзь (линии)
	local rq = byColor == "w" and { "R", "Q" } or { "r", "q" }
	for _, d in ipairs(ROOK_DIRS) do
		local nf, nr = f + d[1], rankOf(sq) + d[2]
		while nf >= 0 and nf <= 7 and nr >= 1 and nr <= 8 do
			local p = board[sqOf(nf, nr)]
			if p ~= "" then
				if p == rq[1] or p == rq[2] then
					return true
				end
				break
			end
			nf, nr = nf + d[1], nr + d[2]
		end
	end
	return false
end

Chess.isAttacked = isAttacked

local function findKing(board, color)
	local target = color == "w" and "K" or "k"
	for i = 0, 63 do
		if board[i] == target then
			return i
		end
	end
	return -1
end

Chess.findKing = findKing

local function inCheck(state, color)
	local ksq = findKing(state.board, color)
	if ksq < 0 then
		return false
	end
	return isAttacked(state.board, ksq, enemyOf(color))
end

Chess.inCheck = inCheck

----------------------------------------------------------------
-- Генерация ходов
----------------------------------------------------------------

local function newMove(from, to, piece, captured, promo, castle, ep, double, epSq)
	return {
		from = from,
		to = to,
		piece = piece,
		captured = captured or "",
		promo = promo or "",
		castle = castle or "",
		ep = ep or false,
		double = double or false,
		epSq = epSq or -1,
	}
end

local function pseudoMoves(state)
	local board = state.board
	local color = state.turn
	local moves = {}
	local dir = color == "w" and -8 or 8
	local startRank = color == "w" and 2 or 7
	local lastRank = color == "w" and 8 or 1
	local pawnChar = color == "w" and "P" or "p"
	local promoRank = color == "w" and 8 or 1

	local function pushPawnMoves(from)
		local f = fileOf(from)
		local one = from + dir
		if one >= 0 and one <= 63 and board[one] == "" then
			if rankOf(one) == promoRank then
				moves[#moves + 1] = newMove(from, one, pawnChar, "", "q")
				moves[#moves + 1] = newMove(from, one, pawnChar, "", "r")
				moves[#moves + 1] = newMove(from, one, pawnChar, "", "b")
				moves[#moves + 1] = newMove(from, one, pawnChar, "", "n")
			else
				moves[#moves + 1] = newMove(from, one, pawnChar, "")
				if rankOf(from) == startRank then
					local two = from + dir * 2
					if board[two] == "" then
						moves[#moves + 1] = newMove(from, two, pawnChar, "", "", "", false, true)
					end
				end
			end
		end
		for _, df in ipairs({ -1, 1 }) do
			local nf = f + df
			if nf >= 0 and nf <= 7 then
				local to = from + dir + df
				if to >= 0 and to <= 63 then
					local target = board[to]
					if target ~= "" and colorOf(target) ~= color then
						if rankOf(to) == promoRank then
							moves[#moves + 1] = newMove(from, to, pawnChar, target, "q")
							moves[#moves + 1] = newMove(from, to, pawnChar, target, "r")
							moves[#moves + 1] = newMove(from, to, pawnChar, target, "b")
							moves[#moves + 1] = newMove(from, to, pawnChar, target, "n")
						else
							moves[#moves + 1] = newMove(from, to, pawnChar, target)
						end
					elseif to == state.ep and target == "" then
						local capSq = from + df
						moves[#moves + 1] = newMove(from, to, pawnChar, board[capSq], "", "", true, false, capSq)
					end
				end
			end
		end
	end

	for i = 0, 63 do
		local p = board[i]
		if p ~= "" and colorOf(p) == color then
			local pl = string.lower(p)
			local f, r = fileOf(i), rankOf(i)
			if pl == "p" then
				pushPawnMoves(i)
			elseif pl == "n" then
				for _, d in ipairs(KNIGHT_DELTAS) do
					local nf, nr = f + d[1], r + d[2]
					if nf >= 0 and nf <= 7 and nr >= 1 and nr <= 8 then
						local to = sqOf(nf, nr)
						local t = board[to]
						if t == "" or colorOf(t) ~= color then
							moves[#moves + 1] = newMove(i, to, p, t)
						end
					end
				end
			elseif pl == "k" then
				for _, d in ipairs(KING_DELTAS) do
					local nf, nr = f + d[1], r + d[2]
					if nf >= 0 and nf <= 7 and nr >= 1 and nr <= 8 then
						local to = sqOf(nf, nr)
						local t = board[to]
						if t == "" or colorOf(t) ~= color then
							moves[#moves + 1] = newMove(i, to, p, t)
						end
					end
				end
			else
				local dirs
				if pl == "b" then
					dirs = BISHOP_DIRS
				elseif pl == "r" then
					dirs = ROOK_DIRS
				else
					-- ферзь: свежая таблица, чтобы не мутировать общие списки направлений
					dirs = {}
					for _, d in ipairs(ROOK_DIRS) do
						dirs[#dirs + 1] = d
					end
					for _, d in ipairs(BISHOP_DIRS) do
						dirs[#dirs + 1] = d
					end
				end
				for _, d in ipairs(dirs) do
					local nf, nr = f + d[1], r + d[2]
					while nf >= 0 and nf <= 7 and nr >= 1 and nr <= 8 do
						local to = sqOf(nf, nr)
						local t = board[to]
						if t == "" then
							moves[#moves + 1] = newMove(i, to, p, "")
						else
							if colorOf(t) ~= color then
								moves[#moves + 1] = newMove(i, to, p, t)
							end
							break
						end
						nf, nr = nf + d[1], nr + d[2]
					end
				end
			end
		end
	end

	-- Рокировка
	if color == "w" then
		if state.castling.K and board[60] == "K" and board[63] == "R" and board[61] == "" and board[62] == ""
			and not isAttacked(board, 60, "b") and not isAttacked(board, 61, "b") and not isAttacked(board, 62, "b") then
			moves[#moves + 1] = newMove(60, 62, "K", "", "", "K")
		end
		if state.castling.Q and board[60] == "K" and board[56] == "R" and board[57] == "" and board[58] == "" and board[59] == ""
			and not isAttacked(board, 60, "b") and not isAttacked(board, 59, "b") and not isAttacked(board, 58, "b") then
			moves[#moves + 1] = newMove(60, 58, "K", "", "", "Q")
		end
	else
		if state.castling.k and board[4] == "k" and board[7] == "r" and board[5] == "" and board[6] == ""
			and not isAttacked(board, 4, "w") and not isAttacked(board, 5, "w") and not isAttacked(board, 6, "w") then
			moves[#moves + 1] = newMove(4, 6, "k", "", "", "k")
		end
		if state.castling.q and board[4] == "k" and board[0] == "r" and board[1] == "" and board[2] == "" and board[3] == ""
			and not isAttacked(board, 4, "w") and not isAttacked(board, 3, "w") and not isAttacked(board, 2, "w") then
			moves[#moves + 1] = newMove(4, 2, "k", "", "", "q")
		end
	end

	return moves
end

Chess.pseudoMoves = pseudoMoves

local function applyMove(board, move)
	local nb = cloneBoard(board)
	local piece = nb[move.from]
	nb[move.from] = ""
	if move.ep then
		nb[move.epSq] = ""
	end
	if move.promo ~= "" then
		nb[move.to] = colorOf(piece) == "w" and string.upper(move.promo) or move.promo
	else
		nb[move.to] = piece
	end
	if move.castle == "K" then
		nb[61] = "R"
		nb[63] = ""
	elseif move.castle == "Q" then
		nb[59] = "R"
		nb[56] = ""
	elseif move.castle == "k" then
		nb[5] = "r"
		nb[7] = ""
	elseif move.castle == "q" then
		nb[3] = "r"
		nb[0] = ""
	end
	return nb
end

-- skipKey: для внутренних проверок (фильтрация легальности) ключ позиции не нужен —
-- это заметно ускоряет генерацию ходов.
function Chess.makeMove(state, move, skipKey)
	local nb = applyMove(state.board, move)
	local c = state.castling
	local nc = { K = c.K, Q = c.Q, k = c.k, q = c.q }
	local piece = move.piece
	if piece == "K" then
		nc.K, nc.Q = false, false
	elseif piece == "k" then
		nc.k, nc.q = false, false
	end
	-- Ладья ушла или была съедена на своём месте
	if move.from == 56 or move.to == 56 then
		nc.Q = false
	end
	if move.from == 63 or move.to == 63 then
		nc.K = false
	end
	if move.from == 0 or move.to == 0 then
		nc.q = false
	end
	if move.from == 7 or move.to == 7 then
		nc.k = false
	end
	local ns = {
		board = nb,
		turn = enemyOf(state.turn),
		castling = nc,
		ep = -1,
		halfmove = (string.lower(piece) == "p" or move.captured ~= "" or move.ep) and 0 or state.halfmove + 1,
		fullmove = state.turn == "b" and state.fullmove + 1 or state.fullmove,
	}
	if move.double then
		ns.ep = math.floor((move.from + move.to) / 2)
	end
	ns.key = skipKey and "" or Chess.computeKey(ns)
	return ns
end

function Chess.legalMoves(state)
	local pseudo = pseudoMoves(state)
	local out = {}
	local enemy = enemyOf(state.turn)
	for _, m in ipairs(pseudo) do
		local ns = Chess.makeMove(state, m, true)
		local ksq = findKing(ns.board, state.turn)
		if ksq < 0 or not isAttacked(ns.board, ksq, enemy) then
			out[#out + 1] = m
		end
	end
	return out
end

Chess.legalMovesFrom = function(state, sq)
	local out = {}
	for _, m in ipairs(Chess.legalMoves(state)) do
		if m.from == sq then
			out[#out + 1] = m
		end
	end
	return out
end

----------------------------------------------------------------
-- Результат партии
----------------------------------------------------------------

local function isInsufficient(board)
	local minors = {}
	for i = 0, 63 do
		local p = board[i]
		local pl = string.lower(p)
		if pl == "p" or pl == "r" or pl == "q" then
			return false
		end
		if pl == "b" or pl == "n" then
			minors[#minors + 1] = { sq = i, piece = p }
		end
	end
	if #minors <= 1 then
		return true
	end
	if #minors == 2 then
		local a, b = minors[1], minors[2]
		if string.lower(a.piece) == "b" and string.lower(b.piece) == "b" and colorOf(a.piece) ~= colorOf(b.piece) then
			local ca = (fileOf(a.sq) + rankOf(a.sq)) % 2
			local cb = (fileOf(b.sq) + rankOf(b.sq)) % 2
			if ca == cb then
				return true
			end
		end
	end
	return false
end

Chess.isInsufficient = isInsufficient

-- repCounts: таблица ключей позиций (для правила троекратного повторения).
-- Возвращает status, winner ("w"/"b"/nil), reason.
function Chess.gameStatus(state, repCounts)
	local moves = Chess.legalMoves(state)
	if #moves == 0 then
		if inCheck(state, state.turn) then
			return "checkmate", enemyOf(state.turn), "checkmate"
		end
		return "stalemate", nil, "stalemate"
	end
	if state.halfmove >= 100 then
		return "draw", nil, "fifty"
	end
	if isInsufficient(state.board) then
		return "draw", nil, "material"
	end
	if repCounts and repCounts[state.key] and repCounts[state.key] >= 3 then
		return "draw", nil, "threefold"
	end
	return "ongoing", nil, ""
end

----------------------------------------------------------------
-- SAN (алгебраическая нотация)
----------------------------------------------------------------

local function moveToSAN(state, move)
	local san
	if move.castle == "K" or move.castle == "k" then
		san = "O-O"
	elseif move.castle == "Q" or move.castle == "q" then
		san = "O-O-O"
	else
		local pl = string.lower(move.piece)
		local letter = pl == "p" and "" or string.upper(move.piece)
		local capture = move.captured ~= "" or move.ep
		local dest = squareName(move.to)
		if pl == "p" then
			san = (capture and string.format("%cx", string.byte(FILE_NAMES, fileOf(move.from) + 1)) or "") .. dest
		else
			local others = {}
			for _, m in ipairs(Chess.legalMoves(state)) do
				if m.piece == move.piece and m.from ~= move.from and m.to == move.to then
					others[#others + 1] = m
				end
			end
			local dis = ""
			if #others > 0 then
				local sameFile, sameRank = false, false
				for _, m in ipairs(others) do
					if fileOf(m.from) == fileOf(move.from) then
						sameFile = true
					end
					if rankOf(m.from) == rankOf(move.from) then
						sameRank = true
					end
				end
				if not sameFile then
					dis = string.format("%c", string.byte(FILE_NAMES, fileOf(move.from) + 1))
				elseif sameRank then
					dis = tostring(rankOf(move.from))
				else
					dis = string.format("%c", string.byte(FILE_NAMES, fileOf(move.from) + 1))
				end
			end
			san = letter .. dis .. (capture and "x" or "") .. dest
		end
		if move.promo ~= "" then
			san = san .. "=" .. string.upper(move.promo)
		end
	end
	local ns = Chess.makeMove(state, move)
	local enemy = enemyOf(state.turn)
	if inCheck(ns, enemy) then
		local lm = Chess.legalMoves(ns)
		san = san .. (#lm == 0 and "#" or "+")
	end
	return san
end

Chess.moveToSAN = moveToSAN

----------------------------------------------------------------
-- FEN (для тестов и отладки)
----------------------------------------------------------------

function Chess.toFEN(state)
	local rows = {}
	for rank = 8, 1, -1 do
		local row, empty = "", 0
		for file = 0, 7 do
			local p = state.board[sqOf(file, rank)]
			if p == "" then
				empty = empty + 1
			else
				if empty > 0 then
					row = row .. tostring(empty)
					empty = 0
				end
				row = row .. p
			end
		end
		if empty > 0 then
			row = row .. tostring(empty)
		end
		rows[#rows + 1] = row
	end
	local fen = table.concat(rows, "/")
	fen = fen .. (state.turn == "w" and " w " or " b ")
	local c = state.castling
	local cs = ""
	if c.K then
		cs = cs .. "K"
	end
	if c.Q then
		cs = cs .. "Q"
	end
	if c.k then
		cs = cs .. "k"
	end
	if c.q then
		cs = cs .. "q"
	end
	fen = fen .. (cs ~= "" and cs or "-")
	fen = fen .. (state.ep >= 0 and " " .. squareName(state.ep) or " -")
	fen = fen .. " " .. tostring(state.halfmove) .. " " .. tostring(state.fullmove)
	return fen
end

function Chess.fromFEN(fen)
	local s = Chess.new()
	for i = 0, 63 do
		s.board[i] = ""
	end
	local parts = {}
	for w in string.gmatch(fen, "%S+") do
		parts[#parts + 1] = w
	end
	local placement = parts[1] or ""
	local rank = 8
	local file = 0
	for i = 1, #placement do
		local ch = string.sub(placement, i, i)
		if ch == "/" then
			rank = rank - 1
			file = 0
		elseif string.match(ch, "%d") then
			file = file + tonumber(ch)
		else
			if rank >= 1 and rank <= 8 and file >= 0 and file <= 7 then
				s.board[sqOf(file, rank)] = ch
			end
			file = file + 1
		end
	end
	s.turn = (parts[2] == "b") and "b" or "w"
	local cs = parts[3] or "-"
	s.castling = {
		K = string.find(cs, "K", 1, true) ~= nil,
		Q = string.find(cs, "Q", 1, true) ~= nil,
		k = string.find(cs, "k", 1, true) ~= nil,
		q = string.find(cs, "q", 1, true) ~= nil,
	}
	local ep = parts[4] or "-"
	s.ep = (ep ~= "-") and parseSquare(ep) or -1
	s.halfmove = tonumber(parts[5]) or 0
	s.fullmove = tonumber(parts[6]) or 1
	s.key = Chess.computeKey(s)
	return s
end

----------------------------------------------------------------
-- Тесты и отладка
----------------------------------------------------------------

function Chess.perft(state, depth)
	if depth <= 0 then
		return 1
	end
	local nodes = 0
	for _, m in ipairs(Chess.legalMoves(state)) do
		nodes = nodes + Chess.perft(Chess.makeMove(state, m), depth - 1)
	end
	return nodes
end

return Chess
