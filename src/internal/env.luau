--!nonstrict
-- Every engine call the library makes goes through this table, so tests can
-- replace it with fakes and run outside Roblox. Not part of the public API.

local env = {}

env.clock = os.clock

function env.spawn(work, ...)
	return task.spawn(work, ...)
end

function env.delay(seconds: number, callback)
	return task.delay(seconds, callback)
end

function env.cancel(thread)
	task.cancel(thread)
end

function env.warn(message: string)
	warn(message)
end

function env.print(message: string)
	print(message)
end

function env.load(module: any): any
	return (require :: any)(module)
end

function env.service(name: string): any
	return game:GetService(name)
end

function env.game(): any
	return game
end

function env.isServer(): boolean
	return game:GetService("RunService"):IsServer()
end

function env.create(className: string, name: string, parent: any): any
	local instance = Instance.new(className :: any)
	instance.Name = name
	instance.Parent = parent
	return instance
end

return env
