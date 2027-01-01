local Doctor = require("../src/Doctor")
local fakes = require("./fakes")

return function(test, expect)
	local function script(parent, name, source, className)
		return fakes.new(className or "ModuleScript", name, parent, { Source = source })
	end
	local function kinds()
		local list = {}
		for _, finding in Doctor.scan() do
			table.insert(list, finding.kind)
		end
		return list
	end

	test("finds nothing wrong in a tidy place", function(world)
		script(world.ReplicatedStorage, "Data", "return {}")
		script(
			world.ServerScriptService,
			"Main",
			[[
			local ReplicatedStorage = game:GetService("ReplicatedStorage")
			local Data = require(ReplicatedStorage:WaitForChild("Data", 5))
			local Again = require(ReplicatedStorage["Data"]) :: any
			local Third = require("@game/ReplicatedStorage/Data")
			]],
			"Script"
		)
		expect.list(kinds(), {})
	end)

	test("finds modules that require each other", function(world)
		script(world.ReplicatedStorage, "A", "local B = require(script.Parent.B)\nreturn {}")
		script(world.ReplicatedStorage, "B", 'local A = require("./A")\nreturn {}')
		local findings = Doctor.scan()
		expect.equal(#findings, 1)
		expect.equal(findings[1].kind, "circle")
		expect.equal(string.find(findings[1].message, "A -> B -> A", 1, true) ~= nil, true)
	end)

	test("allows a circle that only happens inside a function", function(world)
		script(world.ReplicatedStorage, "A", "local B = require(script.Parent.B)\nreturn {}")
		script(
			world.ReplicatedStorage,
			"B",
			[[
			local function get()
				local size = if x then 1 elseif y then 2 else if z then 3 else 4
				if x then print() else print() end
				for _ in {} do end
				return require(script.Parent.A)
			end
			return get
			]]
		)
		expect.list(kinds(), {})
	end)

	test("notices when a function has ended", function(world)
		script(world.ReplicatedStorage, "A", "local B = require(script.Parent.B)\nreturn {}")
		script(
			world.ReplicatedStorage,
			"B",
			[[
			local function get(a)
				local size = if a then function() return 1 end else nil
				while a do repeat a = false until true end
				return size
			end
			local A = require(script.Parent.A)
			]]
		)
		expect.list(kinds(), { "circle" })
	end)

	test("reports the line and name of a module that moved", function(world)
		script(world.ReplicatedStorage, "A", "\n\nlocal B = require(script.Parent.Gone)")
		local finding = Doctor.scan()[1]
		expect.equal(finding.kind, "missing")
		expect.equal(finding.line, 3)
		expect.equal(string.find(finding.message, "ReplicatedStorage.Gone", 1, true) ~= nil, true)
	end)

	test("reports a missing folder used through a variable", function(world)
		script(
			world.ReplicatedStorage,
			"A",
			"local Gone = script.Parent.Gone\nlocal B = require(Gone.B)"
		)
		expect.list(kinds(), { "missing" })
	end)

	test("finds shared code that requires server code", function(world)
		script(world.ServerStorage, "Secret", "return {}")
		local source = 'require(game:GetService("ServerStorage").Secret)'
		script(world.ReplicatedStorage, "A", source)
		script(world.StarterPlayer, "B", source, "LocalScript")
		script(world.ServerScriptService, "C", source, "Script")
		expect.list(kinds(), { "server-only", "server-only" })
	end)

	test("finds two modules with one name in one folder", function(world)
		script(world.ReplicatedStorage, "Data", "return 1")
		script(world.ReplicatedStorage, "Data", "return 2")
		script(world.ServerStorage, "Data", "return 3")
		expect.list(kinds(), { "same-name" })
	end)

	test("ignores requires in comments and text", function(world)
		script(
			world.ReplicatedStorage,
			"A",
			[==[
			-- require(script.Parent.Gone)
			--[[ require(script.Parent.Gone) ]]
			local a = "require(script.Parent.Gone)"
			local b = [[require(script.Parent.Gone)]]
			local c = `require(script.Parent.Gone)`
			]==]
		)
		expect.list(kinds(), {})
	end)

	test("does not guess at paths worked out at run time", function(world)
		script(
			world.ReplicatedStorage,
			"A",
			[[
			for _, module in script:GetChildren() do require(module) end
			require(script.Parent[name])
			require(getModule().Thing)
			require(script:FindFirstAncestor("X").Y)
			require(1234)
			require("@packages/Thing")
			require(if a then script.X else script.Y)
			local folder = other()
			require(folder.Thing)
			]]
		)
		expect.list(kinds(), {})
	end)

	test("prints a count, with a warning for each problem", function(world)
		script(world.ReplicatedStorage, "A", "require(script.Gone)")
		Doctor.report()
		expect.equal(#world.warnings, 1)
		expect.list(world.prints, { "[Waypost] 1 problem found" })
	end)
end
