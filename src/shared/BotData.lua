-- BotData.lua — все боты, дебютная книга и контрсистемы.
local BotData = {}

----------------------------------------------------------------
-- Категории
----------------------------------------------------------------

BotData.Tiers = {
	{ id = "all", name = "Все" },
	{ id = "gm", name = "Гроссмейстеры" },
	{ id = "master", name = "Мастера" },
	{ id = "expert", name = "Эксперты" },
	{ id = "club", name = "Клубные" },
	{ id = "casual", name = "Любители" },
	{ id = "beginner", name = "Новички" },
	{ id = "silly", name = "Смешные" },
}

----------------------------------------------------------------
-- Боты
----------------------------------------------------------------
-- depth      — обычная глубина поиска
-- maxDepth   — максимальная глубина (итеративное углубление до бюджета времени)
-- budget     — секунды на ход
-- qdepth     — глубина поиска спокойной позиции (quiescence)
-- noise      — случайный шум в оценке (центипешки) — для слабых ботов
-- blunder    — вероятность ошибиться и сыграть не лучший ход
-- book       — сколько полуходов играть по дебютной книге
-- adapt      — насколько бот подстраивается под стиль игрока (0..1)
-- special    — особое поведение ("random", "pawn", "capture", "pacifist", "mirror", "trapper", "gambit", "giveaway")

BotData.Bots = {
	-- ==================== ГРОССМЕЙСТЕРЫ ====================
	{
		id = "vega", name = "Вега", elo = 2950, tier = "gm", color = "#9B5DE5",
		tag = "Чемпион", personality = "universal", aggression = 0.55, defensiveness = 0.55,
		depth = 4, maxDepth = 5, budget = 1.2, qdepth = 6, noise = 0, blunder = 0.0, book = 20, adapt = 1.0,
		desc = "Сильнейший бот на сервере. Видит на 5 ходов вперёд и помнит ваши прошлые партии.",
	},
	{
		id = "atlas", name = "Атлас", elo = 2880, tier = "gm", color = "#6C5CE7",
		tag = "Универсал", personality = "universal", aggression = 0.5, defensiveness = 0.5,
		depth = 4, maxDepth = 5, budget = 1.0, qdepth = 6, noise = 0, blunder = 0.0, book = 18, adapt = 1.0,
		desc = "Техничный гроссмейстер. Не имеет слабостей, но обожает длинные эндшпили.",
	},
	{
		id = "nova", name = "Нова", elo = 2820, tier = "gm", color = "#FF6B6B",
		tag = "Атакующая", personality = "aggressive", aggression = 0.85, defensiveness = 0.3,
		depth = 4, maxDepth = 4, budget = 0.8, qdepth = 5, noise = 0, blunder = 0.0, book = 14, adapt = 0.9,
		desc = "Жертвует пешки ради атаки на короля. Осторожнее с её ферзем!",
	},
	{
		id = "orion", name = "Орион", elo = 2760, tier = "gm", color = "#4ECDC4",
		tag = "Защитник", personality = "defensive", aggression = 0.25, defensiveness = 0.9,
		depth = 4, maxDepth = 4, budget = 0.7, qdepth = 5, noise = 0, blunder = 0.0, book = 12, adapt = 0.9,
		desc = "Крепость на доске. Отличная защита и терпеливый размен.",
	},

	-- ==================== МАСТЕРА ====================
	{
		id = "lynx", name = "Рысь", elo = 2620, tier = "master", color = "#F7B731",
		tag = "Универсал", personality = "universal", aggression = 0.5, defensiveness = 0.5,
		depth = 3, maxDepth = 4, budget = 0.7, qdepth = 4, noise = 0, blunder = 0.01, book = 12, adapt = 0.8,
		desc = "Мастер международного класса. Редко ошибается, но её можно переиграть в эндшпиле.",
	},
	{
		id = "sable", name = "Соболь", elo = 2500, tier = "master", color = "#E55039",
		tag = "Атакующая", personality = "aggressive", aggression = 0.8, defensiveness = 0.35,
		depth = 3, maxDepth = 4, budget = 0.6, qdepth = 4, noise = 0, blunder = 0.03, book = 10, adapt = 0.7,
		desc = "Острая как бритва. Обожает жертвы и неожиданные атаки.",
	},
	{
		id = "echo", name = "Эхо", elo = 2450, tier = "master", color = "#45AAF2",
		tag = "Защитник", personality = "defensive", aggression = 0.3, defensiveness = 0.85,
		depth = 3, maxDepth = 4, budget = 0.6, qdepth = 4, noise = 0, blunder = 0.04, book = 10, adapt = 0.7,
		desc = "Как эхо — отражает любые ваши идеи и ждёт ошибки.",
	},

	-- ==================== ЭКСПЕРТЫ ====================
	{
		id = "falcon", name = "Сокол", elo = 2320, tier = "expert", color = "#596275",
		tag = "Универсал", personality = "universal", aggression = 0.5, defensiveness = 0.5,
		depth = 3, maxDepth = 3, budget = 0.5, qdepth = 3, noise = 8, blunder = 0.05, book = 8, adapt = 0.6,
		desc = "Сильный эксперт. Иногда замечает не все тактические возможности.",
	},
	{
		id = "tundra", name = "Тундра", elo = 2240, tier = "expert", color = "#303952",
		tag = "Защитник", personality = "defensive", aggression = 0.3, defensiveness = 0.8,
		depth = 2, maxDepth = 3, budget = 0.5, qdepth = 3, noise = 12, blunder = 0.07, book = 6, adapt = 0.5,
		desc = "Холодная и спокойная игра. Любит закрытые позиции.",
	},

	-- ==================== КЛУБНЫЕ ====================
	{
		id = "baron", name = "Барон", elo = 2040, tier = "club", color = "#8D6E63",
		tag = "Универсал", personality = "universal", aggression = 0.5, defensiveness = 0.5,
		depth = 2, maxDepth = 3, budget = 0.45, qdepth = 2, noise = 18, blunder = 0.08, book = 6, adapt = 0.5,
		desc = "Клубный игрок со стабильной позиционной игрой.",
	},
	{
		id = "maple", name = "Клён", elo = 1960, tier = "club", color = "#E17055",
		tag = "Универсал", personality = "universal", aggression = 0.5, defensiveness = 0.5,
		depth = 2, maxDepth = 2, budget = 0.4, qdepth = 2, noise = 24, blunder = 0.10, book = 5, adapt = 0.4,
		desc = "Надёжный любитель. Может упустить двойной удар.",
	},
	{
		id = "piper", name = "Пайпер", elo = 1880, tier = "club", color = "#F8A5C2",
		tag = "Атакующая", personality = "aggressive", aggression = 0.7, defensiveness = 0.4,
		depth = 2, maxDepth = 2, budget = 0.4, qdepth = 2, noise = 28, blunder = 0.12, book = 4, adapt = 0.3,
		desc = "Любит сложные позиции и тактические вилки. Пешки идут вперёд смело.",
	},

	-- ==================== ЛЮБИТЕЛИ ====================
	{
		id = "breeze", name = "Бриз", elo = 1680, tier = "casual", color = "#78E08F",
		tag = "Универсал", personality = "universal", aggression = 0.5, defensiveness = 0.5,
		depth = 2, maxDepth = 2, budget = 0.35, qdepth = 1, noise = 35, blunder = 0.15, book = 3, adapt = 0.3,
		desc = "Играет расслабленно, иногда шёлестит фигуры. Хороший спарринг после новичков.",
	},
	{
		id = "mochi", name = "Моти", elo = 1550, tier = "casual", color = "#F6B93B",
		tag = "Защитник", personality = "defensive", aggression = 0.35, defensiveness = 0.7,
		depth = 2, maxDepth = 2, budget = 0.3, qdepth = 1, noise = 40, blunder = 0.18, book = 3, adapt = 0.2,
		desc = "Сладость и нежность, но ошибается в простых позициях.",
	},
	{
		id = "pudding", name = "Пудинг", elo = 1440, tier = "casual", color = "#D980FA",
		tag = "Универсал", personality = "universal", aggression = 0.5, defensiveness = 0.4,
		depth = 1, maxDepth = 2, budget = 0.3, qdepth = 1, noise = 55, blunder = 0.22, book = 2, adapt = 0.15,
		desc = "Мягкий и предсказуемый. Побеждается простой тактикой.",
	},

	-- ==================== НОВИЧКИ ====================
	{
		id = "sprout", name = "Росток", elo = 1320, tier = "beginner", color = "#7158E2",
		tag = "Универсал", personality = "universal", aggression = 0.4, defensiveness = 0.4,
		depth = 1, maxDepth = 2, budget = 0.25, qdepth = 0, noise = 70, blunder = 0.28, book = 2, adapt = 0.1,
		desc = "Только учится расставлять фигуры. Почти не видит угроз.",
	},
	{
		id = "boba", name = "Боба", elo = 1180, tier = "beginner", color = "#3AE374",
		tag = "Универсал", personality = "universal", aggression = 0.45, defensiveness = 0.35,
		depth = 1, maxDepth = 1, budget = 0.2, qdepth = 0, noise = 90, blunder = 0.33, book = 1, adapt = 0.1,
		desc = "Пузырьковая слабость. Забывает про защиту короля.",
	},
	{
		id = "waffle", name = "Вафля", elo = 1050, tier = "beginner", color = "#FDA7DF",
		tag = "Защитник", personality = "defensive", aggression = 0.2, defensiveness = 0.6,
		depth = 1, maxDepth = 1, budget = 0.2, qdepth = 0, noise = 110, blunder = 0.38, book = 1, adapt = 0.05,
		desc = "Хрустит только пешками. Легко проигрывает партию за 20 ходов.",
	},

	-- ==================== СМЕШНЫЕ ====================
	{
		id = "ron", name = "Рандомный Рон", elo = 700, tier = "silly", color = "#A4B0BE",
		tag = "Хаос", special = "random", depth = 1, budget = 0.15, noise = 200, blunder = 0.9, book = 0, adapt = 0,
		desc = "Ходит абсолютно случайно. Иногда выигрывает — сам не знает как.",
	},
	{
		id = "patrol", name = "Патруль", elo = 650, tier = "silly", color = "#778BEB",
		tag = "Пешки", special = "pawn", depth = 1, budget = 0.15, noise = 120, blunder = 0.5, book = 0, adapt = 0,
		desc = "Очень любит пешки и ходит только ими, пока могут.",
	},
	{
		id = "carl", name = "Захватчик Карл", elo = 800, tier = "silly", color = "#E77F67",
		tag = "Жадина", special = "capture", depth = 1, budget = 0.15, noise = 80, blunder = 0.3, book = 0, adapt = 0,
		desc = "Съесть — святое. Бросится на любую фигуру, даже в ловушку.",
	},
	{
		id = "pasha", name = "Пацифист Паша", elo = 600, tier = "silly", color = "#67E6DC",
		tag = "Мир", special = "pacifist", depth = 1, budget = 0.15, noise = 100, blunder = 0.4, book = 0, adapt = 0,
		desc = "Не хочет никого обижать и избегает взятий.",
	},
	{
		id = "mika", name = "Зеркальная Мика", elo = 550, tier = "silly", color = "#F53B57",
		tag = "Отражение", special = "mirror", depth = 1, budget = 0.2, noise = 100, blunder = 0.4, book = 0, adapt = 0,
		desc = "Повторяет ваши ходы зеркально. Попробуйте сами!",
	},
	{
		id = "tima", name = "Ловушечник Тима", elo = 900, tier = "silly", color = "#0FB9B1",
		tag = "Ловушки", special = "trapper", depth = 2, maxDepth = 2, budget = 0.3, qdepth = 2, noise = 30, blunder = 0.15, book = 0, adapt = 0.3,
		desc = "Не просто ходит — расставляет ловушки и провоцирует.",
	},
	{
		id = "greta", name = "Гамбитная Грета", elo = 850, tier = "silly", color = "#F8C291",
		tag = "Гамбиты", special = "gambit", depth = 2, maxDepth = 2, budget = 0.3, qdepth = 2, noise = 40, blunder = 0.2, book = 8, adapt = 0.2,
		desc = "Пожертвует пешку — и глазом не моргнёт. Обожает гамбиты.",
	},
	{
		id = "stepan", name = "Щедрый Степан", elo = 400, tier = "silly", color = "#C7ECEE",
		tag = "Поддавки", special = "giveaway", depth = 1, budget = 0.2, noise = 60, blunder = 0.6, book = 0, adapt = 0,
		desc = "Дарит фигуры. Постепенно. Сам того не желая.",
	},
	{
		id = "yula", name = "Юла", elo = 500, tier = "silly", color = "#F19066",
		tag = "Вихрь", personality = "aggressive", aggression = 0.9, defensiveness = 0.1,
		depth = 1, maxDepth = 1, budget = 0.15, qdepth = 0, noise = 150, blunder = 0.5, book = 0, adapt = 0,
		desc = "Крутится, вертится и надеется на лучшее.",
	},
}

BotData.BotById = {}
for _, bot in ipairs(BotData.Bots) do
	BotData.BotById[bot.id] = bot
end

----------------------------------------------------------------
-- Дебютная книга: ключ — последовательность ходов "e2e4 e7e5 ...",
-- значение — список {ход, вес}.
----------------------------------------------------------------

BotData.book = {
	[""] = { { "e2e4", 4 }, { "d2d4", 4 }, { "c2c4", 2 }, { "g1f3", 2 }, { "b1c3", 1 } },

	["e2e4"] = { { "e7e5", 4 }, { "c7c5", 4 }, { "e7e6", 2 }, { "c7c6", 2 }, { "g8f6", 1 }, { "d7d5", 1 } },
	["e2e4 e7e5"] = { { "g1f3", 5 }, { "f1c4", 3 }, { "b1c3", 2 }, { "d2d4", 2 }, { "f2f4", 1 }, { "f1b5", 1 } },
	["e2e4 e7e5 g1f3"] = { { "b8c6", 5 }, { "g8f6", 2 }, { "f8c5", 1 }, { "d7d6", 1 } },
	["e2e4 e7e5 g1f3 b8c6"] = { { "f1b5", 3 }, { "f1c4", 3 }, { "d2d4", 2 }, { "g2g3", 1 }, { "c2c3", 1 } },
	["e2e4 e7e5 g1f3 b8c6 f1b5"] = { { "a7a6", 3 }, { "g8f6", 2 }, { "b8e7", 1 } },
	["e2e4 e7e5 g1f3 b8c6 f1c4"] = { { "f8c5", 2 }, { "g8f6", 2 }, { "d7d6", 1 } },
	["e2e4 e7e5 g1f3 g8f6"] = { { "d2d4", 2 }, { "b1c3", 2 }, { "f3e5", 1 } },
	["e2e4 e7e5 f1c4"] = { { "g8f6", 2 }, { "b8c6", 2 }, { "d7d6", 1 } },
	["e2e4 e7e5 f2f4"] = { { "e5f4", 3 }, { "d7d5", 1 } },
	["e2e4 e7e5 d2d4"] = { { "e5d4", 2 } },

	["e2e4 c7c5"] = { { "g1f3", 4 }, { "b1c3", 2 }, { "d2d4", 2 }, { "f1e2", 1 } },
	["e2e4 c7c5 g1f3"] = { { "b8c6", 3 }, { "d7d6", 3 }, { "g8f6", 2 }, { "e7e6", 1 } },
	["e2e4 c7c5 g1f3 b8c6"] = { { "f1b5", 3 }, { "f1c4", 2 }, { "d2d4", 2 }, { "g2g3", 1 } },
	["e2e4 c7c5 g1f3 d7d6"] = { { "d2d4", 3 }, { "b1c3", 1 } },
	["e2e4 c7c5 g1f3 d7d6 d2d4"] = { { "c5d4", 3 } },
	["e2e4 c7c5 g1f3 d7d6 d2d4 c5d4"] = { { "f3d4", 3 } },

	["e2e4 e7e6"] = { { "d2d4", 4 }, { "b1c3", 2 }, { "g1f3", 2 } },
	["e2e4 e7e6 d2d4"] = { { "d7d5", 5 } },
	["e2e4 e7e6 d2d4 d7d5"] = { { "e4e5", 2 }, { "b1c3", 2 }, { "g1f3", 1 } },
	["e2e4 e7e6 d2d4 d7d5 e4e5"] = { { "c7c5", 3 } },

	["e2e4 c7c6"] = { { "d2d4", 4 }, { "d2d3", 1 } },
	["e2e4 c7c6 d2d4"] = { { "d7d5", 4 } },
	["e2e4 c7c6 d2d4 d7d5"] = { { "e4d5", 2 }, { "b1c3", 2 } },

	["e2e4 g8f6"] = { { "e4e5", 3 } },
	["e2e4 d7d5"] = { { "e4d5", 3 }, { "b1c3", 1 } },

	["d2d4"] = { { "d7d5", 4 }, { "g8f6", 4 }, { "e7e6", 2 }, { "c7c5", 1 } },
	["d2d4 d7d5"] = { { "c2c4", 4 }, { "g1f3", 3 }, { "b1c3", 2 } },
	["d2d4 d7d5 c2c4"] = { { "e7e6", 3 }, { "b8c6", 2 }, { "d5c4", 2 }, { "c7c6", 1 } },
	["d2d4 d7d5 c2c4 e7e6"] = { { "b1c3", 3 }, { "g1f3", 2 } },
	["d2d4 d7d5 c2c4 b8c6"] = { { "g1f3", 1 }, { "c4d5", 1 } },
	["d2d4 d7d5 c2c4 d5c4"] = { { "e2e3", 2 }, { "g1f3", 1 } },
	["d2d4 d7d5 g1f3"] = { { "g8f6", 3 }, { "e7e6", 2 } },
	["d2d4 g8f6"] = { { "c2c4", 4 }, { "g1f3", 2 } },
	["d2d4 g8f6 c2c4"] = { { "e7e6", 3 }, { "g7g6", 2 } },
	["d2d4 g8f6 c2c4 e7e6"] = { { "b1c3", 2 }, { "g1f3", 2 } },
	["d2d4 g8f6 c2c4 g7g6"] = { { "b1c3", 2 }, { "c4d5", 1 } },
	["d2d4 e7e6"] = { { "c2c4", 3 }, { "g1f3", 2 } },
	["d2d4 c7c5"] = { { "d4d5", 2 }, { "c2c4", 1 } },

	["c2c4"] = { { "e7e5", 3 }, { "e7e6", 2 }, { "g8f6", 2 }, { "c7c6", 1 } },
	["c2c4 e7e5"] = { { "b1c3", 3 }, { "g2g3", 1 } },
	["c2c4 e7e5 b1c3"] = { { "g8f6", 2 }, { "b8c6", 2 } },
	["c2c4 e7e6"] = { { "b1c3", 2 }, { "g1f3", 2 } },
	["c2c4 g8f6"] = { { "b1c3", 2 }, { "d2d4", 1 } },
	["c2c4 c7c6"] = { { "g1f3", 2 }, { "d2d4", 1 } },

	["g1f3"] = { { "d7d5", 3 }, { "g8f6", 3 }, { "c7c5", 2 }, { "e7e6", 1 } },
	["g1f3 d7d5"] = { { "d2d4", 2 }, { "c2c4", 2 } },
	["g1f3 g8f6"] = { { "c2c4", 2 }, { "d2d4", 2 } },
	["g1f3 c7c5"] = { { "c2c4", 2 } },
	["g1f3 e7e6"] = { { "d2d4", 2 } },

	["b1c3"] = { { "c7c5", 2 }, { "e7e5", 2 }, { "d7d5", 1 } },
	["b1c3 c7c5"] = { { "g1f3", 2 } },
	["b1c3 e7e5"] = { { "g1f3", 2 } },
	["b1c3 d7d5"] = { { "d2d4", 2 } },
}

-- Гамбиты (для Греты)
BotData.gambitBook = {
	[""] = { { "e2e4", 3 }, { "d2d4", 2 } },
	["e2e4"] = { { "e7e5", 4 }, { "c7c5", 2 } },
	["e2e4 e7e5"] = { { "f2f4", 4 }, { "g1f3", 2 }, { "d2d4", 2 } },
	["e2e4 e7e5 f2f4"] = { { "e5f4", 3 }, { "d7d5", 2 } },
	["e2e4 e7e5 f2f4 e5f4"] = { { "g1f3", 2 }, { "d2d4", 2 } },
	["e2e4 e7e5 g1f3"] = { { "b8c6", 3 } },
	["e2e4 e7e5 g1f3 b8c6"] = { { "d2d4", 3 }, { "f1c4", 1 } },
	["e2e4 e7e5 g1f3 b8c6 d2d4"] = { { "e5d4", 3 } },
	["e2e4 c7c5"] = { { "f2f4", 2 }, { "g1f3", 2 } },
	["d2d4"] = { { "d7d5", 3 }, { "g8f6", 2 } },
	["d2d4 d7d5"] = { { "c2c4", 4 } },
	["d2d4 d7d5 c2c4"] = { { "d5c4", 3 }, { "e7e6", 1 } },
	["d2d4 d7d5 c2c4 d5c4"] = { { "e2e4", 2 }, { "e2e3", 2 } },
}

-- Контрсистемы: ключ — первый ход игрока, значение — желанные ответы бота.
BotData.counters = {
	e2e4 = { "e7e5", "c7c5", "e7e6", "c7c6" },
	d2d4 = { "d7d5", "g8f6", "e7e6", "c7c5" },
	c2c4 = { "e7e5", "e7e6", "g8f6", "c7c6" },
	g1f3 = { "d7d5", "g8f6", "c7c5", "e7e6" },
	b1c3 = { "c7c5", "e7e5", "g8f6", "d7d5" },
	e7e5 = { "e2e4", "d2d4", "g1f3" },
	c7c5 = { "e2e4", "d2d4", "g1f3" },
	d7d5 = { "d2d4", "c2c4", "g1f3" },
	g8f6 = { "d2d4", "c2c4", "e2e4" },
	e7e6 = { "d2d4", "e2e4", "c2c4" },
	c7c6 = { "e2e4", "d2d4", "g1f3" },
}

return BotData
