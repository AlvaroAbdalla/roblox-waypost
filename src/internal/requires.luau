--!strict
-- Finds the modules a script requires by reading its source, without running it.
-- It follows paths such as `script.Parent.Data` and string requires. Anything
-- worked out at run time is left alone rather than guessed.

export type Require = {
	-- The module, or nil when the path leads nowhere.
	target: any,
	-- The name that could not be found, when target is nil.
	missing: string?,
	line: number,
	-- True inside a function, where a circle does no harm while loading.
	lazy: boolean,
}

type Token = { kind: "name" | "string" | "symbol", text: string, line: number }

local LOOKUPS = { WaitForChild = true, FindFirstChild = true }

-- After one of these, `if` starts a value rather than a block.
local BEFORE_VALUE = {}
for symbol in string.gmatch("= ( , { [ + - * / % ^ # < > . ~ : ? | &", "%S+") do
	BEFORE_VALUE[symbol] = true
end
for _, word in { "return", "and", "or", "not", "in" } do
	BEFORE_VALUE[word] = true
end

local function tokenize(source: string): { Token }
	local tokens: { Token } = {}
	local position, line = 1, 1
	local length = #source

	local function add(kind: any, text: string, at: number)
		table.insert(tokens, { kind = kind, text = text, line = at })
	end
	local function skipTo(finish: number)
		for _ in string.gmatch(string.sub(source, position, finish), "\n") do
			line += 1
		end
		position = finish + 1
	end
	-- Where the long bracket that opens at `from` closes, if one opens there.
	local function longBracket(from: number): (number?, string?)
		local equals = string.match(source, "^%[(=*)%[", from)
		if not equals then
			return nil, nil
		end
		local open = from + #equals + 2
		local start, finish = string.find(source, `]{equals}]`, open, true)
		return finish or length, string.sub(source, open, (start or length + 1) - 1)
	end

	while position <= length do
		local char = string.sub(source, position, position)
		if string.find(char, "%s") then
			skipTo(position)
		elseif string.sub(source, position, position + 1) == "--" then
			local finish = longBracket(position + 2)
			skipTo(finish or (string.find(source, "\n", position, true) or length + 1) - 1)
		elseif string.find(char, "[%a_]") then
			local word = string.match(source, "^[%w_]+", position) :: string
			add("name", word, line)
			position += #word
		elseif string.find(char, "%d") then
			local number = string.match(source, "^[%w_%.]+", position) :: string
			add("symbol", "0", line)
			position += #number
		elseif char == '"' or char == "'" or char == "`" then
			local finish = position + 1
			while finish <= length do
				local current = string.sub(source, finish, finish)
				if current == char then
					break
				end
				finish += if current == "\\" then 2 else 1
			end
			-- Text with {values} in it cannot be known without running the script.
			local text = string.sub(source, position + 1, finish - 1)
			local known = char ~= "`" or not string.find(text, "{", 1, true)
			add(if known then "string" else "symbol", text, line)
			skipTo(math.min(finish, length))
		else
			local finish, text = longBracket(position)
			if finish and text then
				add("string", text, line)
				skipTo(finish)
			else
				add("symbol", char, line)
				position += 1
			end
		end
	end
	return tokens
end

local function child(parent: any, name: string): (any, string?)
	local found = parent:FindFirstChild(name)
	if found then
		return found, nil
	end
	return nil, `{parent:GetFullName()}.{name}`
end

local function resolveString(script: any, root: any, path: string): (any, string?)
	local current: any
	local parts = string.split(path, "/")
	if parts[1] == "@self" then
		current = script
	elseif parts[1] == "@game" then
		current = root
	elseif parts[1] == "." then
		current = script.Parent
	elseif parts[1] == ".." then
		current = script.Parent and script.Parent.Parent
	end
	for index = 2, #parts do
		if not current then
			return nil, nil
		end
		if parts[index] == ".." then
			current = current.Parent
		else
			local found, missing = child(current, parts[index])
			if not found then
				return nil, missing
			end
			current = found
		end
	end
	return current, nil
end

local function find(script: any, source: string, root: any): { Require }
	local tokens = tokenize(source)
	local found: { Require } = {}
	local known: { [string]: any } = { script = script, game = root }
	local missingFrom: { [string]: string } = {}

	local function text(index: number): string
		local token = tokens[index]
		return if token and token.kind ~= "string" then token.text else ""
	end
	local function stringAt(index: number): string?
		local token = tokens[index]
		return if token and token.kind == "string" then token.text else nil
	end

	-- Follows a path that begins at `index`. Returns what it leads to, the name
	-- that was missing, and the index after the path.
	local function follow(index: number): (any, string?, number)
		local name = text(index)
		local current, missing = known[name], missingFrom[name]
		index += 1
		while true do
			local symbol = text(index)
			local nextName: string? = nil
			if symbol == "." and tokens[index + 1] and tokens[index + 1].kind == "name" then
				nextName = text(index + 1)
				index += 2
				if nextName == "Parent" then
					current = current and current.Parent
					nextName = nil
				end
			elseif symbol == "[" and stringAt(index + 1) and text(index + 2) == "]" then
				nextName = stringAt(index + 1)
				index += 3
			elseif symbol == ":" and text(index + 2) == "(" and stringAt(index + 3) then
				local method = text(index + 1)
				nextName = stringAt(index + 3)
				if method == "GetService" and current == root then
					current = root:FindService(nextName)
					nextName = nil
				elseif not LOOKUPS[method] then
					current = nil
				end
				index += 4
				while tokens[index] and text(index) ~= ")" do
					index += 1
				end
				index += 1
			elseif symbol == "(" or symbol == "[" or symbol == ":" then
				return nil, nil, index
			else
				return current, missing, index
			end
			if nextName and current then
				current, missing = child(current, nextName)
			end
		end
	end

	-- Open blocks, innermost last. `pending` counts `if` values waiting for `else`.
	local blocks: { { isFunction: boolean, pending: number } } =
		{ { isFunction = false, pending = 0 } }
	local functions = 0
	local valueFollows = false

	for index, token in tokens do
		if token.kind ~= "name" then
			valueFollows = BEFORE_VALUE[token.text] == true and token.kind == "symbol"
			continue
		end
		local word = token.text
		local previous = text(index - 1)
		local block = blocks[#blocks]
		local isValue = valueFollows
		valueFollows = BEFORE_VALUE[word] == true

		if previous == "." or previous == ":" and word ~= "if" then
			continue
		elseif word == "function" then
			functions += 1
			table.insert(blocks, { isFunction = true, pending = 0 })
		elseif word == "if" then
			if isValue then
				block.pending += 1
			else
				table.insert(blocks, { isFunction = false, pending = 0 })
			end
		elseif word == "then" then
			valueFollows = block.pending > 0
		elseif word == "else" then
			valueFollows = block.pending > 0
			block.pending = math.max(0, block.pending - 1)
		elseif word == "do" or word == "repeat" then
			table.insert(blocks, { isFunction = false, pending = 0 })
		elseif word == "end" or word == "until" then
			if #blocks > 1 then
				table.remove(blocks)
				functions -= if block.isFunction then 1 else 0
			end
		elseif word == "local" and tokens[index + 1] and tokens[index + 1].kind == "name" then
			local name = text(index + 1)
			if name ~= "function" and text(index + 2) == "=" then
				local value, missing = follow(index + 3)
				known[name] = value
				missingFrom[name] = missing :: any
			else
				known[name] = nil
				missingFrom[name] = nil :: any
			end
		elseif word == "require" then
			local open = text(index + 1) == "("
			local path = stringAt(if open then index + 2 else index + 1)
			local target, missing
			if path then
				target, missing = resolveString(script, root, path)
			elseif open then
				local after
				target, missing, after = follow(index + 2)
				if text(after) ~= ")" and text(after) ~= ":" then
					target, missing = nil, nil
				end
			end
			if target or missing then
				table.insert(found, {
					target = target,
					missing = missing,
					line = token.line,
					lazy = functions > 0,
				})
			end
		end
	end
	return found
end

return { find = find }
