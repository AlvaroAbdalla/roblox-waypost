# Add Waypost to an existing game

This walkthrough adds Waypost one small step at a time. Keep a copy of the
place before you move scripts or remotes, and test in Studio after each step.

## 1. Install and inspect the current place

Download `Waypost.rbxm` from the
[latest release](https://github.com/AlvaroAbdalla/roblox-waypost/releases/latest)
and drag it into `ReplicatedStorage`. Then run Doctor from Studio's command bar:

```lua
require(game.ReplicatedStorage.Waypost).Doctor.report()
```

Doctor does not change the place. Fix any `missing` or `circle` findings before
continuing. A clean report is useful feedback, not a guarantee about modules
created dynamically at runtime.

## 2. Move one server script to a loader module

Create `ServerScriptService.Systems` and add a `ModuleScript` named
`Welcome`. Move one small, self-contained startup action from an existing
`Script` into the module and return a table with `start`:

```lua
local Welcome = {}

function Welcome:start()
	print("server is ready")
end

return Welcome
```

Add one loader script in `ServerScriptService`:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Waypost = require(ReplicatedStorage.Waypost)

Waypost.Loader.start({ ServerScriptService.Systems })
```

Run the game. The loader requires every module in `Systems` and calls its
`start` function after loading. Move more startup scripts only after this first
module works.

## 3. Move one RemoteEvent to a route

Choose one RemoteEvent and replace its direct server/client calls with a route
module in `ReplicatedStorage`:

```lua
local Waypost = require(game:GetService("ReplicatedStorage").Waypost)
local Check, Router = Waypost.Check, Waypost.Router

return Router.define("Shop", {
	Notice = Router.toClient(),
})
```

Require this routes module on the server so the remote is created, then send
from the server:

```lua
ShopRoutes.Notice:sendAll("The shop is open")
```

On the client, observe the message:

```lua
local stop = ShopRoutes.Notice:observe(print)
```

For values sent by a client, use `Router.request` or `Router.toServer` with
checks and keep authorization in the handler. Checks validate shape and do not
replace ownership, price, or distance checks.

After each move, test the original flow in Studio and remove the old script or
RemoteEvent only when the replacement behaves the same way.
