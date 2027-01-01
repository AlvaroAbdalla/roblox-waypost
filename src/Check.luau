--!strict
-- Small checks for values that arrive from a client. Each check is a function
-- that returns true when the value is acceptable, so you can write your own.

export type Check = (value: any) -> boolean

local Check = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

function Check.boolean(value: any): boolean
	return type(value) == "boolean"
end

-- A number that is not NaN or infinite, optionally within a range.
function Check.number(min: number?, max: number?): Check
	return function(value)
		return isFinite(value) and value >= (min or -math.huge) and value <= (max or math.huge)
	end
end

-- A whole number, optionally within a range.
function Check.integer(min: number?, max: number?): Check
	local inRange = Check.number(min, max)
	return function(value)
		return inRange(value) and value % 1 == 0
	end
end

-- Valid UTF-8 text of at most `maxBytes` bytes (200 by default).
function Check.string(maxBytes: number?): Check
	local limit = maxBytes or 200
	return function(value)
		return type(value) == "string" and #value <= limit and utf8.len(value) ~= nil
	end
end

-- A Vector3 without NaN or infinite parts.
function Check.vector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFinite(value.X)
		and isFinite(value.Y)
		and isFinite(value.Z)
end

-- An Instance of a class, and inside `ancestor` when you give one.
function Check.instance(className: string, ancestor: Instance?): Check
	return function(value)
		return typeof(value) == "Instance"
			and value:IsA(className)
			and (ancestor == nil or value:IsDescendantOf(ancestor))
	end
end

-- One of the listed values.
function Check.oneOf(...: any): Check
	local allowed = { ... }
	return function(value)
		return table.find(allowed, value) ~= nil
	end
end

-- Nothing, or a value that passes the check.
function Check.optional(check: Check): Check
	return function(value)
		return value == nil or check(value)
	end
end

-- A list without gaps, of at most `maxLength` items (100 by default).
function Check.list(check: Check, maxLength: number?): Check
	local limit = maxLength or 100
	return function(value)
		if type(value) ~= "table" then
			return false
		end
		local count = 0
		for key, item in value do
			count += 1
			if count > limit or key ~= count or not check(item) then
				return false
			end
		end
		return true
	end
end

-- A table with exactly these fields. Unknown fields are refused.
function Check.shape(fields: { [string]: Check }): Check
	return function(value)
		if type(value) ~= "table" then
			return false
		end
		for key in value do
			if fields[key] == nil then
				return false
			end
		end
		for key, check in fields do
			if not check(value[key]) then
				return false
			end
		end
		return true
	end
end

return Check
