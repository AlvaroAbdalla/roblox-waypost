-- Runs every tests/*.spec.luau file. Use: lune run test [name]

local fs = require("@lune/fs")
local process = require("@lune/process")

local fakes = require("../tests/fakes")

local expect = {}

function expect.equal(actual, expected)
	if actual ~= expected then
		error(`expected {expected}, got {actual}`, 2)
	end
end

function expect.near(actual, expected)
	if math.abs(actual - expected) > 1e-6 then
		error(`expected about {expected}, got {actual}`, 2)
	end
end

function expect.list(actual, expected, length)
	for index = 1, length or math.max(#actual, #expected) do
		if actual[index] ~= expected[index] then
			error(`item {index}: expected {expected[index]}, got {actual[index]}`, 2)
		end
	end
end

function expect.throws(callback, message)
	local ok, err = pcall(callback)
	if ok then
		error("expected an error", 2)
	elseif not string.find(tostring(err), message, 1, true) then
		error(`expected an error with "{message}", got "{err}"`, 2)
	end
end

local filter = process.args[1]
local passed, failed = 0, 0

for _, file in fs.readDir("tests") do
	local name = string.match(file, "^(.+)%.spec%.luau$")
	if name and (not filter or name == filter) then
		local spec = (require)(`../tests/{name}.spec`)
		spec(function(description, callback)
			local services = fakes.reset()
			local ok, err = xpcall(callback, debug.traceback, services)
			if ok then
				passed += 1
			else
				failed += 1
				print(`FAIL {name}: {description}\n  {err}`)
			end
		end, expect)
	end
end

print(`{passed} passed, {failed} failed`)
if failed > 0 or passed == 0 then
	process.exit(1)
end
