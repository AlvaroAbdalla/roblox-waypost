# Contributing

Thank you for helping. Comment on an [open issue](https://github.com/AlvaroAbdalla/roblox-waypost/issues) to take it. You do not need to ask first for a fix or a better explanation. For a new feature, open an issue so we can agree on the shape before you spend time on it.

## Without any tools

You can edit a file on GitHub, or change the modules in Studio and paste them back. Say in the pull request how you tried it, and someone can run the tests for you.

## With the tests

Install [Lune](https://github.com/lune-org/lune), [StyLua](https://github.com/JohnnyMorganz/StyLua) and [Selene](https://github.com/Kampfkarren/selene), then:

- `lune run test` runs the tests, and `lune run test Router` runs one file.
- `stylua src tests lune examples` formats the code.
- `lune run check` runs everything and builds `build/Waypost.rbxm`.

## Where things are

- `src/<Part>.luau`: the public parts.
- `src/internal/env.luau`: engine calls, so tests can replace them.
- `src/internal/requires.luau`: how Doctor reads source.
- `tests/fakes.luau`: a pretend game, with a clock that moves only when a test says so.

## What makes a good change

- It works in plain Studio, with no dependency.
- It has a test that fails without the change.
- Doctor stays quiet when it is unsure. A wrong warning costs more trust than a missed one.
- Anything a client sends is treated as untrusted.

You can use AI tools, but understand and test what you send.
