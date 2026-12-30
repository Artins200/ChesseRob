-- Elo.lua — рейтинг Эло.
local Elo = {}

-- Ожидаемый результат (0..1) для игрока с рейтингом eloA против eloB.
function Elo.expected(eloA, eloB)
	return 1 / (1 + 10 ^ ((eloB - eloA) / 400))
end

-- K-фактор: чем больше сыграно партий, тем стабильнее рейтинг.
function Elo.kFactor(gamesPlayed)
	if gamesPlayed < 10 then
		return 40
	elseif gamesPlayed < 30 then
		return 32
	end
	return 24
end

-- score: 1 — победа, 0.5 — ничья, 0 — поражение.
-- Возвращает новый рейтинг (целое).
function Elo.update(elo, opponentElo, score, gamesPlayed)
	local k = Elo.kFactor(gamesPlayed or 0)
	local expected = Elo.expected(elo, opponentElo)
	return math.floor(elo + k * (score - expected) + 0.5)
end

function Elo.delta(elo, opponentElo, score, gamesPlayed)
	return Elo.update(elo, opponentElo, score, gamesPlayed) - elo
end

return Elo
