--!strict
-- Describes remotes in one shared module. The server creates them, checks every
-- argument and limits how often each player may call.

local Check = require("./Check")
local env = require("./internal/env")

export type Options = {
	-- Calls per second allowed for each player. Short bursts up to the same
	-- number are fine. Default 20.
	limit: number?,
}

type Kind = "request" | "toServer" | "toClient"
type Definition = { kind: Kind, checks: { Check.Check }, limit: number }

local ROOT_NAME = "WaypostRoutes"
local WAIT_SECONDS = 10
local DEFAULT_LIMIT = 20

local Router = {}

local defined: { [string]: boolean } = {}

local function describe(kind: Kind, checks: { Check.Check }?, options: Options?): Definition
	local limit = if options and options.limit then options.limit else DEFAULT_LIMIT
	if limit < 1 then
		error("[Waypost] limit must be at least 1", 3)
	end
	return { kind = kind, checks = checks or {}, limit = limit }
end

-- A client asks and waits for the server's answer.
function Router.request(checks: { Check.Check }?, options: Options?): any
	return describe("request", checks, options)
end

-- A client tells the server something and does not wait.
function Router.toServer(checks: { Check.Check }?, options: Options?): any
	return describe("toServer", checks, options)
end

-- The server tells one client, or all of them.
function Router.toClient(): any
	return describe("toClient")
end

-- Refuses extra arguments too, so a handler never sees something unchecked.
local function accepts(checks: { Check.Check }, arguments: any): boolean
	if arguments.n > #checks then
		return false
	end
	for index, check in checks do
		if not check(arguments[index]) then
			return false
		end
	end
	return true
end

local function limiter(limit: number): (player: any) -> boolean
	local buckets: { [any]: { tokens: number, at: number } } = {}
	env.service("Players").PlayerRemoving:Connect(function(player: any)
		buckets[player] = nil
	end)
	return function(player)
		local now = env.clock()
		local bucket = buckets[player] or { tokens = limit, at = now }
		buckets[player] = bucket
		bucket.tokens = math.min(limit, bucket.tokens + (now - bucket.at) * limit)
		bucket.at = now
		if bucket.tokens < 1 then
			return false
		end
		bucket.tokens -= 1
		return true
	end
end

local function serverRoute(path: string, definition: Definition, remote: any): any
	local route = {}
	local kind, checks = definition.kind, definition.checks

	if kind == "toClient" then
		function route.send(_self: any, player: Player, ...: any)
			remote:FireClient(player, ...)
		end
		function route.sendAll(_self: any, ...: any)
			remote:FireAllClients(...)
		end
		return route
	end

	local handler: ((...any) -> ...any)? = nil
	local allow = limiter(definition.limit)

	local function run(player: any, ...: any): ...any
		if not allow(player) then
			return false, "limited"
		end
		if not accepts(checks, table.pack(...)) then
			return false, "invalid"
		end
		if not handler then
			return false, "unhandled"
		end
		local results = table.pack(xpcall(handler, function(err)
			env.warn(`[Waypost] {path} failed: {err}\n{debug.traceback(nil, 2)}`)
		end, player, ...))
		if not results[1] then
			return false, "failed"
		end
		return table.unpack(results, 1, results.n)
	end

	if kind == "request" then
		remote.OnServerInvoke = run
	end

	function route.handle(_self: any, callback: (player: Player, ...any) -> ...any)
		if handler then
			error(`[Waypost] {path} already has a handler`, 2)
		end
		handler = callback
		if kind == "toServer" then
			remote.OnServerEvent:Connect(run)
		end
	end
	return route
end

local function clientRoute(kind: Kind, find: () -> any): any
	local route = {}
	if kind == "request" then
		-- Returns true and the handler's results, or false and a reason:
		-- "invalid", "limited", "unhandled" or "failed".
		function route.call(_self: any, ...: any): ...any
			return find():InvokeServer(...)
		end
	elseif kind == "toServer" then
		function route.send(_self: any, ...: any)
			find():FireServer(...)
		end
	else
		-- Returns a function that stops listening.
		function route.observe(_self: any, callback: (...any) -> ()): () -> ()
			local connection = find().OnClientEvent:Connect(callback)
			return function()
				connection:Disconnect()
			end
		end
	end
	return route
end

-- Turns a missing method into a message that says what to do instead.
local function guard(path: string, side: string, route: any): any
	return setmetatable(route, {
		__index = function(_, method)
			error(`[Waypost] {path} has no "{tostring(method)}" on the {side}`, 2)
		end,
	})
end

-- Call this once per namespace, in a ModuleScript both sides can require. The
-- server has to require it too, because that is what creates the remotes.
function Router.define(namespace: string, definitions: { [string]: any }): any
	local isServer = env.isServer()
	if isServer and defined[namespace] then
		error(`[Waypost] routes named "{namespace}" are already defined`, 2)
	end
	defined[namespace] = true

	local storage = env.service("ReplicatedStorage")
	local routes: any = {}

	if isServer then
		local root = storage:FindFirstChild(ROOT_NAME) or env.create("Folder", ROOT_NAME, storage)
		local folder = env.create("Folder", namespace, root)
		for name, definition in definitions do
			local className = if definition.kind == "request"
				then "RemoteFunction"
				else "RemoteEvent"
			local path = `{namespace}.{name}`
			local remote = env.create(className, name, folder)
			routes[name] = guard(path, "server", serverRoute(path, definition, remote))
		end
	else
		for name, definition in definitions do
			local path = `{namespace}.{name}`
			local remote: any = nil
			local function find(): any
				if not remote then
					local current = storage
					for _, child in { ROOT_NAME, namespace, name } do
						current = current:WaitForChild(child, WAIT_SECONDS)
						if not current then
							error(
								`[Waypost] {path} was not found. Does a server script require the module that defines it?`,
								3
							)
						end
					end
					remote = current
				end
				return remote
			end
			routes[name] = guard(path, "client", clientRoute(definition.kind, find))
		end
	end

	return setmetatable(routes, {
		__index = function(_, name)
			error(`[Waypost] "{namespace}" has no route named "{tostring(name)}"`, 2)
		end,
	})
end

return Router
