-- ModuleScript in ServerScriptService.Systems. Waypost.Loader runs it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ShopRoutes = require(ReplicatedStorage.ShopRoutes)

local PRICES = { Sword = 50, Shield = 75 }

local Shop = {}

function Shop:init()
	ShopRoutes.Buy:handle(function(player, item, amount)
		local price = PRICES[item]
		if not price then
			return "unknown item"
		end
		-- Take the coins and give the item here.
		ShopRoutes.Notice:send(player, `You bought {amount} x {item}`)
		return "bought", price * amount
	end)
end

return Shop
