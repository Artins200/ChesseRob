-- Тест perft: проверка корректности генерации ходов движка.
-- Запуск: python3 -c "import lupa; L=lupa.LuaRuntime(); L.execute(open('tools/perft.lua').read())"
local Chess = dofile("src/shared/Chess.lua")

local cases = {
	{
		name = "startpos",
		fen = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
		expected = { 20, 400, 8902, 197281, 4865609, 119060324 },
	},
	{
		name = "kiwipete",
		fen = "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
		expected = { 48, 2039, 97862, 4085603, 193690690 },
	},
	{
		name = "pos3",
		fen = "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
		expected = { 14, 191, 2812, 43238, 674624, 11030083 },
	},
	{
		name = "pos4",
		fen = "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1",
		expected = { 6, 264, 9467, 422333, 15833292 },
	},
	{
		name = "pos4mirror",
		fen = "r2q1rk1/pP1p2pp/Q4n2/bbp1p3/Np6/1B3NBn/pPPP1PPP/R3K2R b KQ - 0 1",
		expected = { 6, 264, 9467, 422333, 15833292 },
	},
	{
		name = "pos5",
		fen = "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8",
		expected = { 44, 1486, 62379, 2103487, 89941194 },
	},
	{
		name = "pos6",
		fen = "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10",
		expected = { 46, 2079, 89890, 3894594, 164075551 },
	},
}

local maxDepth = tonumber(os.getenv("PERFT_DEPTH") or "3") or 3
local only = os.getenv("PERFT_ONLY")

local failures = 0
for _, case in ipairs(cases) do
	if not only or string.find(case.name, only, 1, true) then
		local state = Chess.fromFEN(case.fen)
		for d = 1, math.min(maxDepth, #case.expected) do
			local t0 = os.clock()
			local got = Chess.perft(state, d)
			local dt = os.clock() - t0
			local want = case.expected[d]
			local ok = got == want
			if not ok then
				failures = failures + 1
			end
			print(string.format("%-12s perft(%d) = %d (ожидалось %d) %s  [%.2fs]",
				case.name, d, got, want, ok and "OK" or "FAIL", dt))
		end
	end
end

-- Тесты SAN
local sanCases = {
	{ "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "e2", "e4", "e4" },
	{ "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", "e1", "g1", "O-O" },
	{ "rnbqkbnr/ppp1pppp/8/3p4/4P3/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 2", "e4", "d5", "exd5" },
	{ "rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 3", "e5", "d6", "exd6" },
}
for _, tc in ipairs(sanCases) do
	local st = Chess.fromFEN(tc[1])
	local from, to = Chess.parseSquare(tc[2]), Chess.parseSquare(tc[3])
	local found = nil
	for _, m in ipairs(Chess.legalMoves(st)) do
		if m.from == from and m.to == to then
			found = m
			break
		end
	end
	if found then
		local san = Chess.moveToSAN(st, found)
		local ok = san == tc[4]
		if not ok then
			failures = failures + 1
		end
		print(string.format("SAN %s-%s: %s (ожидалось %s) %s", tc[2], tc[3], san, tc[4], ok and "OK" or "FAIL"))
	else
		print("SAN: ход не найден " .. tc[2] .. "-" .. tc[3])
		failures = failures + 1
	end
end

-- Тест шаха/мата
do
	local st = Chess.fromFEN("rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3")
	local status, winner, reason = Chess.gameStatus(st, {})
	local ok = status == "checkmate" and winner == "b"
	if not ok then
		failures = failures + 1
	end
	print(string.format("Fool's mate: status=%s winner=%s %s", status, tostring(winner), ok and "OK" or "FAIL"))
end

print(failures == 0 and "ВСЕ ТЕСТЫ ПРОЙДЕНЫ" or ("ПРОВАЛЕНО ТЕСТОВ: " .. failures))
