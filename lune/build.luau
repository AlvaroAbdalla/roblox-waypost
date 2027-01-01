-- Builds build/Waypost.rbxm from src, without Rojo. Use: lune run build

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local function module(name, path)
	local script = roblox.Instance.new("ModuleScript")
	script.Name = name
	script.Source = fs.readFile(path)
	return script
end

local function fill(parent, directory)
	local files = fs.readDir(directory)
	table.sort(files)
	for _, file in files do
		local path = `{directory}/{file}`
		if fs.isDir(path) then
			local folder = roblox.Instance.new("Folder")
			folder.Name = file
			fill(folder, path)
			folder.Parent = parent
		elseif file ~= "init.luau" then
			module((string.gsub(file, "%.luau$", "")), path).Parent = parent
		end
	end
end

local library = module("Waypost", "src/init.luau")
fill(library, "src")
if not fs.isDir("build") then
	fs.writeDir("build")
end
fs.writeFile("build/Waypost.rbxm", roblox.serializeModel({ library }))
print("built build/Waypost.rbxm")
