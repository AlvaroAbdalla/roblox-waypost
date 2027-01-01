--!strict
-- Requires the ModuleScripts in your folders, then runs them in an order that
-- respects what each one needs.

local env = require("./internal/env")

export type Options = {
	-- Seconds before a module that is still loading gets a warning. Default 5.
	slowAfter: number?,
}

export type Loaded = {
	-- Module names in the order they ran.
	order: { string },
	-- The value a module returned. Errors when there is no such module.
	get: (name: string) -> any,
}

type Entry = { name: string, path: string, value: any, needs: { string } }

local Loader = {}

-- Modules inside another ModuleScript belong to that module, so they are skipped.
local function collect(parent: any, found: { any })
	for _, child in parent:GetChildren() do
		if child:IsA("ModuleScript") then
			table.insert(found, child)
		else
			collect(child, found)
		end
	end
end

local function withTrace(err: any): string
	return `{err}\n{debug.traceback(nil, 2)}`
end

local function watched(action: string, path: string, slowAfter: number, work: () -> any): any
	local timer = env.delay(slowAfter, function()
		env.warn(`[Waypost] {path} has spent {slowAfter} seconds in {action}`)
	end)
	local ok, result = xpcall(work, withTrace)
	env.cancel(timer)
	if not ok then
		error(`[Waypost] {path} failed in {action}: {result}`, 0)
	end
	return result
end

local function readNeeds(path: string, value: any): { string }
	local needs: any = if type(value) == "table" then rawget(value, "needs") else nil
	if needs == nil then
		return {}
	end
	if type(needs) ~= "table" then
		error(`[Waypost] {path}: "needs" must be a list of module names`, 0)
	end
	for _, name in needs do
		if type(name) ~= "string" then
			error(`[Waypost] {path}: "needs" must be a list of module names`, 0)
		end
	end
	return needs
end

local function sort(entries: { Entry }, byName: { [string]: Entry }): { Entry }
	local sorted: { Entry } = {}
	local state: { [Entry]: "visiting" | "done" } = {}
	local trail: { string } = {}

	local function visit(entry: Entry)
		if state[entry] == "done" then
			return
		end
		table.insert(trail, entry.name)
		if state[entry] == "visiting" then
			local first = table.find(trail, entry.name) or 1
			error(
				`[Waypost] modules need each other in a circle: {table.concat(trail, " -> ", first)}`,
				0
			)
		end
		state[entry] = "visiting"
		for _, name in entry.needs do
			local needed = byName[name]
			if not needed then
				error(`[Waypost] {entry.path} needs "{name}", which was not loaded`, 0)
			end
			visit(needed)
		end
		state[entry] = "done"
		table.remove(trail)
		table.insert(sorted, entry)
	end

	for _, entry in entries do
		visit(entry)
	end
	return sorted
end

-- Loads every ModuleScript under the given folders. When a module returns a
-- table, these optional fields are used:
--   needs   names of modules that must run first
--   init    runs one module at a time, in order; the next one waits for it
--   start   runs after every init has finished, all at the same time
-- A problem while loading or in init stops startup with an error that names the
-- module. A problem in start is a warning, so the other modules keep running.
function Loader.start(folders: { Instance }, options: Options?): Loaded
	local slowAfter = if options and options.slowAfter then options.slowAfter else 5

	local scripts: { any } = {}
	for _, folder in folders do
		collect(folder, scripts)
	end
	table.sort(scripts, function(a, b)
		if a.Name == b.Name then
			return a:GetFullName() < b:GetFullName()
		end
		return a.Name < b.Name
	end)

	local entries: { Entry } = {}
	local byName: { [string]: Entry } = {}
	for _, module in scripts do
		local name, path = module.Name, module:GetFullName()
		if byName[name] then
			error(`[Waypost] two modules are named "{name}": {byName[name].path} and {path}`, 0)
		end
		local value = watched("require", path, slowAfter, function()
			return env.load(module)
		end)
		local entry: Entry =
			{ name = name, path = path, value = value, needs = readNeeds(path, value) }
		byName[name] = entry
		table.insert(entries, entry)
	end

	local sorted = sort(entries, byName)
	local order: { string } = {}
	for _, entry in sorted do
		table.insert(order, entry.name)
		local init: any = if type(entry.value) == "table" then rawget(entry.value, "init") else nil
		if type(init) == "function" then
			watched("init", entry.path, slowAfter, function()
				return (init :: any)(entry.value)
			end)
		end
	end

	for _, entry in sorted do
		local start: any = if type(entry.value) == "table"
			then rawget(entry.value, "start")
			else nil
		if type(start) == "function" then
			env.spawn(function()
				local ok, err = xpcall(start :: any, withTrace, entry.value)
				if not ok then
					env.warn(`[Waypost] {entry.path} failed in start: {err}`)
				end
			end)
		end
	end

	return {
		order = order,
		get = function(name: string): any
			local entry = byName[name]
			if not entry then
				error(`[Waypost] no module named "{name}" was loaded`, 2)
			end
			return entry.value
		end,
	}
end

return Loader
