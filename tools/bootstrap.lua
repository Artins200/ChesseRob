-- Заглушка окружения Roblox для локальных тестов (lupa).
local moduleCache = {}
function __loadModule(name)
	if not moduleCache[name] then
		local chunk = loadfile("src/shared/" .. name .. ".lua") or loadfile("src/client/" .. name .. ".lua")
		assert(chunk, "нет модуля " .. name)
		moduleCache[name] = chunk()
	end
	return moduleCache[name]
end
function require(inst)
	return __loadModule(inst.Name)
end
script = { Parent = { WaitForChild = function(self, n)
	return { Name = n }
end } }
