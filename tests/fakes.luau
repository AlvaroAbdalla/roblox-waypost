-- Stand-ins for the parts of Roblox the library uses, with a clock that only
-- moves when a test tells it to.

local env = require("../src/internal/env")

local fakes = {}

function fakes.signal()
	local signal = { handlers = {} }
	function signal:Connect(handler)
		local connection = {}
		function connection:Disconnect()
			signal.handlers[connection] = nil
		end
		signal.handlers[connection] = handler
		return connection
	end
	function signal:Fire(...)
		for _, handler in table.clone(signal.handlers) do
			handler(...)
		end
	end
	return signal
end

local Instance = {}
Instance.__index = Instance

function fakes.new(className, name, parent, fields)
	local instance = setmetatable(fields or {}, Instance)
	instance.ClassName = className
	instance.Name = name
	instance.children = {}
	instance.Parent = parent
	if parent then
		table.insert(parent.children, instance)
	end
	return instance
end

function Instance:GetChildren()
	return table.clone(self.children)
end

function Instance:GetDescendants()
	local all = {}
	for _, child in self.children do
		table.insert(all, child)
		table.move(child:GetDescendants(), 1, #child:GetDescendants(), #all + 1, all)
	end
	return all
end

function Instance:FindFirstChild(name)
	for _, child in self.children do
		if child.Name == name then
			return child
		end
	end
	return nil
end
Instance.FindService = Instance.FindFirstChild

function Instance:WaitForChild(name)
	return self:FindFirstChild(name)
end

function Instance:IsDescendantOf(ancestor)
	local current = self.Parent
	while current do
		if current == ancestor then
			return true
		end
		current = current.Parent
	end
	return false
end

function Instance:IsA(className)
	return self.ClassName == className
		or className == "LuaSourceContainer" and string.find(self.ClassName, "Script$") ~= nil
end

function Instance:GetFullName()
	if self.Parent and self.Parent.ClassName ~= "DataModel" then
		return `{self.Parent:GetFullName()}.{self.Name}`
	end
	return self.Name
end

-- Starts a test with an empty game, on the server.
function fakes.reset()
	local world = { now = 0, warnings = {}, prints = {}, isServer = true }
	local timers = {}
	world.game = fakes.new("DataModel", "Game")
	for _, name in
		{
			"Players",
			"ReplicatedFirst",
			"ReplicatedStorage",
			"ServerScriptService",
			"ServerStorage",
			"StarterGui",
			"StarterPack",
			"StarterPlayer",
		}
	do
		world[name] = fakes.new(name, name, world.game)
	end
	world.Players.PlayerRemoving = fakes.signal()

	function world.advance(seconds)
		world.now += seconds
		for timer in table.clone(timers) do
			if timer.at <= world.now then
				timers[timer] = nil
				timer.callback()
			end
		end
	end

	env.clock = function()
		return world.now
	end
	env.spawn = function(work, ...)
		local thread = coroutine.create(work)
		assert(coroutine.resume(thread, ...))
		return thread
	end
	env.delay = function(seconds, callback)
		local timer = { at = world.now + seconds, callback = callback }
		timers[timer] = true
		return timer
	end
	env.cancel = function(timer)
		timers[timer] = nil
	end
	env.warn = function(message)
		table.insert(world.warnings, message)
	end
	env.print = function(message)
		table.insert(world.prints, message)
	end
	env.load = function(module)
		return module.load()
	end
	env.service = function(name)
		return world[name]
	end
	env.game = function()
		return world.game
	end
	env.isServer = function()
		return world.isServer
	end
	env.create = function(className, name, parent)
		local remote = fakes.new(className, name, parent)
		if className == "RemoteEvent" then
			remote.OnServerEvent = fakes.signal()
			remote.OnClientEvent = fakes.signal()
			function remote:FireServer(...)
				remote.OnServerEvent:Fire(world.player, ...)
			end
			function remote:FireClient(player, ...)
				remote.sentTo = player
				remote.OnClientEvent:Fire(...)
			end
			function remote:FireAllClients(...)
				remote.OnClientEvent:Fire(...)
			end
		elseif className == "RemoteFunction" then
			function remote:InvokeServer(...)
				return remote.OnServerInvoke(world.player, ...)
			end
		end
		return remote
	end
	world.player = { Name = "Player1" }
	return world
end

return fakes
