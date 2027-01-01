-- Runs every check a pull request has to pass. Use: lune run check

local process = require("@lune/process")

local CHECKS = {
	{ "Format", "stylua", { "--check", "src", "tests", "lune", "examples" } },
	{ "Mistakes", "selene", { "src", "examples" } },
	{ "Tests", "lune", { "run", "test" } },
	{ "Build", "lune", { "run", "build" } },
}

local failed = false
for _, check in CHECKS do
	local name, program, arguments = check[1], check[2], check[3]
	local result = process.exec(program, arguments)
	print(`{if result.ok then "ok  " else "FAIL"} {name}`)
	if not result.ok then
		failed = true
		print(result.stdout .. result.stderr)
	end
end

if failed then
	process.exit(1)
end
