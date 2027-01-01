# Waypost for Roblox

Waypost keeps a growing Roblox game organized. It starts your ModuleScripts in the right order, routes remotes through one checked place, and finds structure problems in a project you already have.

It works in plain Roblox Studio. You do not need Rojo, Wally or any other tool, and it has no dependencies.

## Install

Download `Waypost.rbxm` from the [latest release](https://github.com/AlvaroAbdalla/roblox-waypost/releases/latest) and drag it into `ReplicatedStorage`.

Each part works alone, so you can start with one.

| Part | Use it to |
|---|---|
| [`Doctor`](#doctor) | Find structure problems in your place |
| [`Loader`](#loader) | Start ModuleScripts in the right order |
| [`Router`](#router) | Define remotes once, with checks and limits |
| [`Check`](#check) | Describe what an argument must look like |

## Doctor

Paste this in Studio's command bar. It reads your scripts and changes nothing.

```lua
require(game.ReplicatedStorage.Waypost).Doctor.report()
```

| Problem | Meaning |
|---|---|
| `circle` | Modules require each other while loading, which Roblox refuses |
| `missing` | A `require` points to a module that was moved, renamed or deleted |
| `server-only` | Code that clients run requires something in `ServerStorage` or `ServerScriptService` |
| `same-name` | Two modules in one folder share a name, so a path may find either one |

`Doctor.scan(roots)` returns the same findings as a list. Without `roots` it looks through the usual script services, but not `Workspace`.

Doctor follows paths such as `script.Parent.Data`, `ReplicatedStorage:WaitForChild("Data")` and `"./Data"`. It skips paths worked out while the game runs, so a clean report is a good sign rather than a guarantee. It may report a module as missing when your game creates that module at run time.

## Loader

```lua
-- Script in ServerScriptService
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Waypost = require(ReplicatedStorage.Waypost)

Waypost.Loader.start({ ServerScriptService.Systems })
```

Every ModuleScript in those folders is required. A module that returns a table can have these fields, and all are optional:

```lua
local Inventory = { needs = { "PlayerData" } }

function Inventory:init() end -- one at a time; PlayerData:init has finished
function Inventory:start() end -- after every init, all at the same time

return Inventory
```

- A failure while loading or in `init` stops startup, with an error that names the module. A failure in `start` is a warning, and the rest keep running.
- A module that takes over 5 seconds gets a warning. Change that with `{ slowAfter = 10 }` as the second argument.
- ModuleScripts inside another ModuleScript are left for that module to require.
- `Loader.start` returns `order`, a list of names, and `get(name)`.

## Router

Describe your remotes in one ModuleScript in `ReplicatedStorage`:

```lua
local Waypost = require(game:GetService("ReplicatedStorage").Waypost)
local Check, Router = Waypost.Check, Waypost.Router

return Router.define("Shop", {
	Buy = Router.request({ Check.string(40), Check.integer(1, 99) }, { limit = 5 }),
	Notice = Router.toClient(),
})
```

```lua
-- Server
ShopRoutes.Buy:handle(function(player, item, amount)
	return "bought"
end)
ShopRoutes.Notice:sendAll("The shop is open")

-- Client
local ok, result = ShopRoutes.Buy:call("Sword", 2)
local stop = ShopRoutes.Notice:observe(print)
```

| Route | Server | Client |
|---|---|---|
| `Router.request(checks, options)` | `:handle(callback)` | `:call(...)` waits for an answer |
| `Router.toServer(checks, options)` | `:handle(callback)` | `:send(...)` |
| `Router.toClient()` | `:send(player, ...)`, `:sendAll(...)` | `:observe(callback)` |

- The server must require the routes module too, because that creates the remotes.
- Arguments that fail a check never reach your handler. Extra arguments are refused.
- `limit` is calls per second for each player, 20 by default.
- `:call` returns `true` and your results, or `false` and a reason: `"invalid"`, `"limited"`, `"unhandled"` or `"failed"`. Error details stay on the server.
- `:call` waits as long as your handler does.

Checks confirm the shape of a value, not whether the player is allowed to do something. Your handler still has to check prices, distance and ownership.

## Check

`boolean`, `number(min, max)`, `integer(min, max)`, `string(maxBytes)`, `vector3`, `instance(className, ancestor)`, `oneOf(...)`, `optional(check)`, `list(check, maxLength)` and `shape({ field = check })`.

Numbers refuse NaN and infinity. A check is a function that returns `true` or `false`, so you can write your own.

## Example

[examples/shop](examples/shop) is a small shop that uses the loader and the router. The first line of each file says where it goes.

## Is this for you?

Waypost is small on purpose. For a complete framework with a large package collection, look at [Nevermore](https://github.com/Quenty/NevermoreEngine). Waypost's routes do not autocomplete argument types, and it does not compress network traffic.

Waypost was written with help from AI tools. It has automated tests and was tried in Roblox Studio, but it is new, so please [report problems](https://github.com/AlvaroAbdalla/roblox-waypost/issues).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Waypost uses the [MIT license](LICENSE).
