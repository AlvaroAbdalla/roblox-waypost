--!strict
-- Reads the scripts in a place and lists structure problems. It changes nothing.
-- Run it from Studio's command bar, because running games cannot read source.

local env = require("./internal/env")
local requires = require("./internal/requires")

export type Finding = {
	kind: "circle" | "missing" | "server-only" | "same-name",
	-- The script to look at, and the line when there is one.
	script: Instance,
	line: number?,
	message: string,
}

local SERVICES = {
	"ReplicatedFirst",
	"ReplicatedStorage",
	"ServerScriptService",
	"ServerStorage",
	"StarterGui",
	"StarterPack",
	"StarterPlayer",
}
local SERVER_ONLY = { "ServerScriptService", "ServerStorage" }

local Doctor = {}

local function isServerOnly(instance: any): boolean
	for _, name in SERVER_ONLY do
		local service = env.service(name)
		if instance == service or instance:IsDescendantOf(service) then
			return true
		end
	end
	return false
end

local function readSource(script: any): string
	local ok, source = pcall(function()
		return script.Source
	end)
	if not ok then
		error("[Waypost] Doctor cannot read scripts here. Run it from Studio's command bar.", 0)
	end
	return source
end

-- A server Script may sit anywhere, so only code that clients run or share counts.
local function reachesClients(script: any): boolean
	if isServerOnly(script) then
		return false
	end
	if script:IsA("LocalScript") or script:IsA("ModuleScript") then
		return true
	end
	return script.RunContext == Enum.RunContext.Client
end

-- Looks through the usual script services, or only the roots you pass.
function Doctor.scan(roots: { Instance }?): { Finding }
	local places: { any } = roots or {}
	if not roots then
		for _, name in SERVICES do
			table.insert(places, env.service(name))
		end
	end

	local scripts: { any } = {}
	for _, place in places do
		for _, instance in place:GetDescendants() do
			if instance:IsA("LuaSourceContainer") then
				table.insert(scripts, instance)
			end
		end
	end

	local findings: { Finding } = {}
	local function report(kind: any, script: any, line: number?, message: string)
		table.insert(findings, { kind = kind, script = script, line = line, message = message })
	end

	local seen: { [any]: { [string]: boolean } } = {}
	local links: { [any]: { requires.Require } } = {}

	for _, script in scripts do
		if script:IsA("ModuleScript") and script.Parent then
			local names = seen[script.Parent] or {}
			seen[script.Parent] = names
			if names[script.Name] then
				report(
					"same-name",
					script,
					nil,
					`{script.Parent:GetFullName()} holds more than one module named "{script.Name}", so a path to it may find either one`
				)
			end
			names[script.Name] = true
		end

		links[script] = requires.find(script, readSource(script), env.game())
		for _, link in links[script] do
			if link.missing then
				report("missing", script, link.line, `requires {link.missing}, which is not there`)
			elseif reachesClients(script) and isServerOnly(link.target) then
				report(
					"server-only",
					script,
					link.line,
					`requires {link.target:GetFullName()}, which clients cannot see`
				)
			end
		end
	end

	local state: { [any]: "visiting" | "done" } = {}
	local trail: { any } = {}
	local function visit(script: any)
		state[script] = "visiting"
		table.insert(trail, script)
		for _, link in links[script] or {} do
			if link.target and not link.lazy then
				if state[link.target] == "visiting" then
					local names = {}
					for index = table.find(trail, link.target) or 1, #trail do
						table.insert(names, trail[index].Name)
					end
					table.insert(names, link.target.Name)
					report(
						"circle",
						script,
						link.line,
						`modules require each other in a circle: {table.concat(names, " -> ")}`
					)
				elseif not state[link.target] then
					visit(link.target)
				end
			end
		end
		table.remove(trail)
		state[script] = "done"
	end
	for _, script in scripts do
		if not state[script] then
			visit(script)
		end
	end

	return findings
end

-- Scans and prints what it found in the Output window.
function Doctor.report(roots: { Instance }?)
	local findings = Doctor.scan(roots)
	for _, finding in findings do
		local line = if finding.line then `:{finding.line}` else ""
		env.warn(`[{finding.kind}] {finding.script:GetFullName()}{line} {finding.message}`)
	end
	env.print(`[Waypost] {#findings} problem{if #findings == 1 then "" else "s"} found`)
end

return Doctor
