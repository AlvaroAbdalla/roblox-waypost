local Loader = require("../src/Loader")
local fakes = require("./fakes")

return function(test, expect)
	local function module(parent, name, value)
		return fakes.new("ModuleScript", name, parent, {
			load = function()
				return value
			end,
		})
	end

	test("runs init in the order modules need, then every start", function(world)
		local log = {}
		local function part(name, needs)
			module(world.ServerStorage, name, {
				needs = needs,
				init = function()
					table.insert(log, `init {name}`)
				end,
				start = function()
					table.insert(log, `start {name}`)
				end,
			})
		end
		part("Apples", { "Data" })
		part("Data")
		local loaded = Loader.start({ world.ServerStorage })
		expect.list(log, { "init Data", "init Apples", "start Data", "start Apples" })
		expect.list(loaded.order, { "Data", "Apples" })
	end)

	test("passes the module itself to init and start", function(world)
		local value = {}
		function value:init()
			self.ready = true
		end
		module(world.ServerStorage, "Data", value)
		expect.equal(Loader.start({ world.ServerStorage }).get("Data").ready, true)
	end)

	test("looks inside folders but not inside other modules", function(world)
		local folder = fakes.new("Folder", "Systems", world.ServerStorage)
		local outer = module(folder, "Outer", {})
		module(outer, "Private", {})
		expect.list(Loader.start({ world.ServerStorage }).order, { "Outer" })
	end)

	test("accepts modules that return a function", function(world)
		module(world.ServerStorage, "Add", function() end)
		expect.equal(type(Loader.start({ world.ServerStorage }).get("Add")), "function")
	end)

	test("names every module in a circle", function(world)
		module(world.ServerStorage, "A", { needs = { "B" } })
		module(world.ServerStorage, "B", { needs = { "A" } })
		expect.throws(function()
			Loader.start({ world.ServerStorage })
		end, "A -> B -> A")
	end)

	test("names a module that is needed but not there", function(world)
		module(world.ServerStorage, "A", { needs = { "Ghost" } })
		expect.throws(function()
			Loader.start({ world.ServerStorage })
		end, 'ServerStorage.A needs "Ghost"')
	end)

	test("refuses a needs field that is not a list of names", function(world)
		module(world.ServerStorage, "A", { needs = "Data" })
		expect.throws(function()
			Loader.start({ world.ServerStorage })
		end, "must be a list of module names")
	end)

	test("refuses two modules with one name", function(world)
		module(world.ServerStorage, "Data", {})
		module(world.ReplicatedStorage, "Data", {})
		expect.throws(function()
			Loader.start({ world.ServerStorage, world.ReplicatedStorage })
		end, 'two modules are named "Data"')
	end)

	test("says which module failed in init and does not run start", function(world)
		local started = false
		module(world.ServerStorage, "Bad", {
			init = function()
				error("no data")
			end,
			start = function()
				started = true
			end,
		})
		expect.throws(function()
			Loader.start({ world.ServerStorage })
		end, "ServerStorage.Bad failed in init")
		expect.equal(started, false)
	end)

	test("keeps going when one start fails", function(world)
		local started = false
		module(world.ServerStorage, "A", {
			start = function()
				error("oops")
			end,
		})
		module(world.ServerStorage, "B", {
			start = function()
				started = true
			end,
		})
		Loader.start({ world.ServerStorage })
		expect.equal(started, true)
		expect.equal(#world.warnings, 1)
	end)

	test("warns about a slow module only while it is slow", function(world)
		module(world.ServerStorage, "Slow", {
			init = function()
				world.advance(3)
			end,
		})
		Loader.start({ world.ServerStorage }, { slowAfter = 2 })
		expect.equal(#world.warnings, 1)
		world.advance(100)
		expect.equal(#world.warnings, 1)
	end)

	test("explains a name that was never loaded", function(world)
		expect.throws(function()
			Loader.start({ world.ServerStorage }).get("Ghost")
		end, 'no module named "Ghost"')
	end)
end
