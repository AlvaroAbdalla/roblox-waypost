-- Script in ServerScriptService.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Waypost = require(ReplicatedStorage.Waypost)

Waypost.Loader.start({ ServerScriptService.Systems })
