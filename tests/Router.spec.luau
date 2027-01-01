local Check = require("../src/Check")
local Router = require("../src/Router")

local count = 0

return function(test, expect)
	-- Defines the same routes on both sides, under a name no other test used.
	local function both(world, definitions)
		count += 1
		local name = `Test{count}`
		local server = Router.define(name, definitions)
		world.isServer = false
		local client = Router.define(name, definitions)
		world.isServer = true
		return server, client
	end

	test("answers a request with every result", function(world)
		local server, client =
			both(world, { Add = Router.request({ Check.number(), Check.number() }) })
		server.Add:handle(function(player, a, b)
			return a + b, player.Name
		end)
		expect.list({ client.Add:call(2, 3) }, { true, 5, "Player1" })
	end)

	test("keeps empty results in place", function(world)
		local server, client = both(world, { Find = Router.request() })
		server.Find:handle(function()
			return nil, "why", nil
		end)
		expect.equal(select("#", client.Find:call()), 4)
	end)

	test("refuses wrong and extra arguments before the handler runs", function(world)
		local ran = false
		local server, client = both(world, { Buy = Router.request({ Check.string() }) })
		server.Buy:handle(function()
			ran = true
		end)
		expect.list({ client.Buy:call(5) }, { false, "invalid" })
		expect.list({ client.Buy:call() }, { false, "invalid" })
		expect.list({ client.Buy:call("sword", "extra") }, { false, "invalid" })
		expect.equal(ran, false)
	end)

	test("hides error details from the client and warns the server", function(world)
		local server, client = both(world, { Buy = Router.request() })
		server.Buy:handle(function()
			error("secret key")
		end)
		expect.list({ client.Buy:call() }, { false, "failed" })
		expect.equal(string.find(world.warnings[1], "secret key", 1, true) ~= nil, true)
	end)

	test("says when the server has no handler yet", function(world)
		local _, client = both(world, { Buy = Router.request() })
		expect.list({ client.Buy:call() }, { false, "unhandled" })
	end)

	test("limits each player separately and recovers over time", function(world)
		local server, client = both(world, { Hit = Router.request(nil, { limit = 2 }) })
		server.Hit:handle(function() end)
		local first = world.player
		expect.list({ client.Hit:call() }, { true })
		expect.list({ client.Hit:call() }, { true })
		expect.list({ client.Hit:call() }, { false, "limited" })
		world.player = { Name = "Player2" }
		expect.list({ client.Hit:call() }, { true })
		world.player = first
		world.advance(0.5)
		expect.list({ client.Hit:call() }, { true })
		expect.list({ client.Hit:call() }, { false, "limited" })
	end)

	test("counts invalid calls toward the limit", function(world)
		local _, client = both(world, { Hit = Router.request(nil, { limit = 1 }) })
		expect.list({ client.Hit:call("extra") }, { false, "invalid" })
		expect.list({ client.Hit:call() }, { false, "limited" })
	end)

	test("checks events to the server too", function(world)
		local got = {}
		local server, client = both(world, { Say = Router.toServer({ Check.string(5) }) })
		server.Say:handle(function(_, message)
			table.insert(got, message)
		end)
		client.Say:send("hello")
		client.Say:send("much too long")
		expect.list(got, { "hello" })
	end)

	test("sends to clients until they stop listening", function(world)
		local got = {}
		local server, client = both(world, { Notice = Router.toClient() })
		local stop = client.Notice:observe(function(message)
			table.insert(got, message)
		end)
		server.Notice:send(world.player, "one")
		server.Notice:sendAll("two")
		stop()
		server.Notice:sendAll("three")
		expect.list(got, { "one", "two" })
	end)

	test("explains mistakes in how routes are used", function(world)
		local server, client = both(world, { Buy = Router.request() })
		server.Buy:handle(function() end)
		expect.throws(function()
			server.Buy:handle(function() end)
		end, "already has a handler")
		expect.throws(function()
			client.Buy:handle(function() end)
		end, 'has no "handle" on the client')
		expect.throws(function()
			return server.Sell
		end, 'no route named "Sell"')
		expect.throws(function()
			Router.define(`Test{count}`, {})
		end, "already defined")
		expect.throws(function()
			Router.request(nil, { limit = 0 })
		end, "at least 1")
	end)

	test("tells the client when the server never defined the routes", function(world)
		world.isServer = false
		local routes = Router.define("Forgotten", { Buy = Router.request() })
		expect.throws(function()
			routes.Buy:call()
		end, "Does a server script require")
	end)
end
