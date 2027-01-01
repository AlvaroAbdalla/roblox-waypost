-- ModuleScript in ReplicatedStorage. Both sides require it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Waypost = require(ReplicatedStorage.Waypost)
local Check, Router = Waypost.Check, Waypost.Router

return Router.define("Shop", {
	Buy = Router.request({ Check.string(40), Check.integer(1, 99) }, { limit = 5 }),
	Notice = Router.toClient(),
})
