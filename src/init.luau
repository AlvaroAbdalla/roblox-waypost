--!strict
-- Waypost: organize ModuleScripts, route remotes and check a project's structure.

local Check = require("@self/Check")
local Doctor = require("@self/Doctor")
local Loader = require("@self/Loader")
local Router = require("@self/Router")

export type Check = Check.Check
export type Finding = Doctor.Finding
export type Loaded = Loader.Loaded

return {
	Check = Check,
	Doctor = Doctor,
	Loader = Loader,
	Router = Router,
}
