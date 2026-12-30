-- Util.lua — общие утилиты (время, цвета, строки, контроль времени).
local Util = {}

----------------------------------------------------------------
-- Контроль времени
----------------------------------------------------------------

Util.TimeControls = {
	{ id = "b1", label = "1+0", name = "Пуля", base = 60 * 1000, inc = 0 },
	{ id = "b3", label = "3+2", name = "Блиц", base = 3 * 60 * 1000, inc = 2000 },
	{ id = "b5", label = "5+0", name = "Блиц", base = 5 * 60 * 1000, inc = 0 },
	{ id = "r10", label = "10+0", name = "Рапид", base = 10 * 60 * 1000, inc = 0 },
	{ id = "r15", label = "15+10", name = "Рапид", base = 15 * 60 * 1000, inc = 10 * 1000 },
	{ id = "c30", label = "30+0", name = "Классика", base = 30 * 60 * 1000, inc = 0 },
}

function Util.timeControl(id)
	for _, tc in ipairs(Util.TimeControls) do
		if tc.id == id then
			return tc
		end
	end
	return Util.TimeControls[2]
end

-- Миллисекунды -> "5:00" или "0:07.3"
function Util.formatClock(ms)
	if ms < 0 then
		ms = 0
	end
	local totalSeconds = ms / 1000
	local minutes = math.floor(totalSeconds / 60)
	local seconds = totalSeconds - minutes * 60
	if minutes >= 10 then
		return string.format("%d:%02d", minutes, math.floor(seconds))
	end
	return string.format("%d:%04.1f", minutes, seconds)
end

----------------------------------------------------------------
-- Цвета
----------------------------------------------------------------

function Util.hex(colorHex)
	colorHex = string.gsub(colorHex or "FF8A80", "#", "")
	local r = tonumber(string.sub(colorHex, 1, 2), 16) or 255
	local g = tonumber(string.sub(colorHex, 3, 4), 16) or 138
	local b = tonumber(string.sub(colorHex, 5, 6), 16) or 128
	return { r = r / 255, g = g / 255, b = b / 255, hex = "#" .. string.upper(colorHex) }
end

function Util.rgb(t)
	return string.format("#%02X%02X%02X", math.floor(t.r * 255 + 0.5), math.floor(t.g * 255 + 0.5), math.floor(t.b * 255 + 0.5))
end

----------------------------------------------------------------
-- Строки и таблицы
----------------------------------------------------------------

function Util.split(str, sep)
	local out = {}
	for part in string.gmatch(str, "([^" .. sep .. "]+)") do
		out[#out + 1] = part
	end
	return out
end

function Util.trim(str)
	return string.gsub(string.gsub(str or "", "^%s+", ""), "%s+$", "")
end

function Util.capitalize(str)
	if not str or str == "" then
		return str
	end
	return string.upper(string.sub(str, 1, 1)) .. string.sub(str, 2)
end

function Util.copy(tbl)
	local out = {}
	for k, v in pairs(tbl) do
		out[k] = v
	end
	return out
end

function Util.copyDeep(tbl)
	local out = {}
	for k, v in pairs(tbl) do
		if type(v) == "table" then
			out[k] = Util.copyDeep(v)
		else
			out[k] = v
		end
	end
	return out
end

function Util.keys(tbl)
	local out = {}
	for k in pairs(tbl) do
		out[#out + 1] = k
	end
	return out
end

function Util.length(tbl)
	local n = 0
	for _ in pairs(tbl) do
		n = n + 1
	end
	return n
end

function Util.clamp(v, lo, hi)
	return v < lo and lo or (v > hi and hi or v)
end

function Util.round(v)
	return math.floor(v + 0.5)
end

----------------------------------------------------------------
-- Имена удалённых событий (общая contract-таблица)
----------------------------------------------------------------

Util.Remotes = {
	-- клиент -> сервер
	StartBotMatch = "StartBotMatch",
	ChallengePlayer = "ChallengePlayer",
	AnswerChallenge = "AnswerChallenge",
	AddFriend = "AddFriend",
	AnswerFriend = "AnswerFriend",
	RemoveFriend = "RemoveFriend",
	MakeMove = "MakeMove",
	Resign = "Resign",
	OfferDraw = "OfferDraw",
	AnswerDraw = "AnswerDraw",
	LeaveMatch = "LeaveMatch",
	Ready = "Ready",
	-- сервер -> клиент
	Init = "Init",
	Roster = "Roster",
	Toast = "Toast",
	ChallengeReceived = "ChallengeReceived",
	ChallengeResolved = "ChallengeResolved",
	FriendRequest = "FriendRequest",
	FriendList = "FriendList",
	MatchStart = "MatchStart",
	GameUpdate = "GameUpdate",
	DrawOffer = "DrawOffer",
	DrawDeclined = "DrawDeclined",
	EloUpdate = "EloUpdate",
	Error = "Error",
}

----------------------------------------------------------------
-- Звуки (встроенные звуки Roblox, без внешних ассетов)
----------------------------------------------------------------

Util.Sounds = {
	Move = "rbxasset://sounds/electronicpingshort.wav",
	Capture = "rbxasset://sounds/electronicpingshort.wav",
	Notify = "rbxasset://sounds/electronicpingshort.wav",
	Lose = "rbxasset://sounds/uuhhh.mp3",
	Win = "rbxasset://sounds/electronicpingshort.wav",
}

return Util
