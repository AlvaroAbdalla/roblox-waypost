local Check = require("../src/Check")

return function(test, expect)
	local function accepts(check, good, bad)
		for _, value in good do
			expect.equal(check(value), true)
		end
		for _, value in bad do
			expect.equal(check(value), false)
		end
	end

	test("refuses numbers that break maths", function()
		accepts(Check.number(), { 0, -1.5 }, { 0 / 0, math.huge, -math.huge, "1" })
		accepts(Check.number(1, 3), { 1, 3 }, { 0.9, 3.1 })
		accepts(Check.integer(0, 10), { 0, 10 }, { 1.5, -1, 0 / 0, true })
	end)

	test("limits the size and encoding of text", function()
		accepts(Check.string(3), { "", "abc" }, { "abcd", 5, "\255" })
		expect.equal(Check.string()(string.rep("a", 201)), false)
	end)

	test("refuses lists with gaps, names or too many items", function()
		accepts(
			Check.list(Check.boolean, 2),
			{ {}, { true, false } },
			{ { true, true, true }, { 1 }, { a = true }, { [2] = true }, "x" }
		)
	end)

	test("refuses tables with missing or unknown fields", function()
		local check = Check.shape({ id = Check.string(), count = Check.optional(Check.integer()) })
		accepts(
			check,
			{ { id = "a" }, { id = "a", count = 2 } },
			{ {}, { id = "a", other = 1 }, 5 }
		)
	end)

	test("accepts only the listed values", function()
		accepts(Check.oneOf("red", "blue"), { "red" }, { "green", 1 })
		expect.equal(Check.oneOf("red")(nil), false)
	end)

	test("refuses things that only look like engine values", function()
		accepts(Check.vector3, {}, { { X = 1, Y = 1, Z = 1 }, 5 })
		accepts(Check.instance("Part"), {}, { { ClassName = "Part" }, "Part" })
	end)
end
