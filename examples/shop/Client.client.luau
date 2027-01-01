-- LocalScript in StarterPlayer.StarterPlayerScripts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ShopRoutes = require(ReplicatedStorage:WaitForChild("ShopRoutes"))

ShopRoutes.Notice:observe(function(message)
	print(message)
end)

local ok, result, cost = ShopRoutes.Buy:call("Sword", 2)
if ok then
	print(result, cost)
else
	warn(`The shop said no: {result}`)
end
