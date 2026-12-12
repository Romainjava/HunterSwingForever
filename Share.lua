local ADDON, ns = ...

-- ===== Share: settings as a copy-paste string =====
-- Format: "!HSF1!" .. checksum (8 hex, Adler-32 of the payload) .. "!" .. base64
-- The base64 body holds one "path=value" record per line, keys sorted, so the
-- same settings always give the same string. Values are booleans (true/false),
-- numbers (shortest %g that round-trips a double), quoted strings (escaped) and
-- number arrays ([1,2,3]). Nothing is ever evaluated: decoding is a hand-written
-- parser with no chunk loader anywhere, and every value is checked against
-- ns.DEFAULTS before it is kept, because a hand-edited or truncated string must
-- never move a player's bar around silently.

local FORMAT_VERSION = 1
local MAX_INPUT = 20000
local MAX_PAYLOAD = 8192
local MAX_RECORDS = 500
local MAX_TEXT = 64
local MAX_ARRAY = 8
local DEFAULT_LIMIT = 10000

ns.SHARE_VERSION = FORMAT_VERSION

-- Slider bounds from Options.lua: an imported number outside them is clamped,
-- not refused, so an older or hand-typed string still lands on a usable value.
local BOUNDS = {
	width = { 100, 500 },
	barHeight = { 4, 40 },
	fontSize = { 10, 18 },
	smallFontSize = { 8, 16 },
	opacity = { 20, 100 },
	windowExtra = { -200, 300 },
	meleeBarHeight = { 8, 30 },
	meleeBarWidth = { 0, 400 },
	meleeGlowDuration = { 0.5, 3 },
	idleOpacity = { 0, 100 },
	borderSize = { 0, 8 },
	shadowOffset = { 0, 8 },
}

-- Keys whose value must be one of a known list (the same lists Options.lua shows).
local ENUM_LISTS = {
	outline = "OUTLINES",
	barShow = "BAR_SHOW",
	layout = "LAYOUTS",
	barIcon = "BAR_ICONS",
	texture = "TEXTURES",
	rangeStyle = "RANGE_STYLES",
	rangePosition = "RANGE_POSITIONS",
	rangeDistance = "DISTANCE_MODES",
	ammoDisplay = "AMMO_MODES",
	vendorAmmo = "VENDOR_AMMO_MODES",
	meleeBar = "MELEE_BAR_MODES",
	meleeBarPosition = "MELEE_BAR_POSITIONS",
	meleeBarShow = "MELEE_BAR_SHOW",
	meleeGlowStyle = "MELEE_GLOW_STYLES",
	borderStyle = "BORDER_STYLES",
}

local ENUM_SETS = {}

-- Values the addon no longer offers land on their replacement instead of being
-- refused, so an old shared string still imports: the two removed half-sun
-- styles now play as Double pulse.
local ENUM_ALIASES = {
	meleeGlowStyle = {
		sun = "sunpulse",
		sunrays = "sunpulse",
		button = "sunpulse",
		proc = "sunpulse",
		pixel = "sunpulse",
		autocast = "sunpulse",
	},
}

-- Built on first use: the lists live in Defaults.lua, and a lookup that runs
-- before them (or after a future move) must not silently accept anything.
local function EnumSet(key)
	local cached = ENUM_SETS[key]
	if cached then
		return cached
	end
	local listName = ENUM_LISTS[key]
	local list = listName and ns[listName]
	if type(list) ~= "table" then
		return nil
	end
	local set = {}
	for _, entry in ipairs(list) do
		if type(entry) == "table" and type(entry.value) == "string" then
			set[entry.value] = true
		end
	end
	ENUM_SETS[key] = set
	return set
end

-- Fonts may come from LibSharedMedia (any addon), so a font is accepted by its
-- path shape; a missing file falls back to the default font at draw time.
local function AcceptString(key, value)
	if key == "font" then
		local lower = value:lower()
		return (lower:find("^fonts\\") or lower:find("^interface\\addons\\"))
			and (lower:find("%.ttf$") or lower:find("%.otf$")) and true or false
	end
	local set = EnumSet(key)
	if not set or set[value] == true then
		return true
	end
	-- A removed value is replaced by the one that took its place.
	local aliases = ENUM_ALIASES[key]
	local replacement = aliases and aliases[value]
	return replacement ~= nil and set[replacement] == true
end

-- The value to store: the imported one, or its replacement when the style no
-- longer exists.
local function ResolveString(key, value)
	local aliases = ENUM_ALIASES[key]
	return aliases and aliases[value] or value
end

local function IsSecret(value)
	local checker = ns.IsSecret
	return type(checker) == "function" and checker(value) == true
end

-- Secret values (issecretvalue) are never written, read or compared: skip them.
local function Finite(value)
	if IsSecret(value) or type(value) ~= "number" then
		return nil
	end
	if value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	return value
end

local function Clamp(value, low, high)
	if value < low then
		return low
	end
	if value > high then
		return high
	end
	return value
end

local function BoundsFor(key)
	local bounds = BOUNDS[key]
	if not bounds then
		return -DEFAULT_LIMIT, DEFAULT_LIMIT
	end
	return bounds[1], bounds[2]
end

-- ===== text escaping =====

local ESCAPES = {
	["\\"] = "\\\\",
	['"'] = '\\"',
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t",
}

local UNESCAPES = {
	["\\"] = "\\",
	['"'] = '"',
	n = "\n",
	r = "\r",
	t = "\t",
}

local function EscapeText(text)
	return (text:gsub('[%c"\\]', function(char)
		local named = ESCAPES[char]
		if named then
			return named
		end
		return string.format("\\%03d", string.byte(char))
	end))
end

local function UnescapeText(text)
	local out = {}
	local index = 1
	local length = #text
	while index <= length do
		local char = text:sub(index, index)
		if char ~= "\\" then
			out[#out + 1] = char
			index = index + 1
		else
			local nextChar = text:sub(index + 1, index + 1)
			if nextChar == "" then
				return nil
			end
			local named = UNESCAPES[nextChar]
			if named then
				out[#out + 1] = named
				index = index + 2
			elseif nextChar:match("^%d$") then
				local digits = text:sub(index + 1, index + 3)
				local byte = digits:match("^%d%d%d$") and tonumber(digits)
				if not byte or byte > 255 then
					return nil
				end
				out[#out + 1] = string.char(byte)
				index = index + 4
			else
				return nil
			end
		end
	end
	return table.concat(out)
end

-- ===== base64 (standard alphabet, own code, no library) =====

local BASE64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local BASE64_INDEX = {}
for index = 1, #BASE64 do
	BASE64_INDEX[BASE64:sub(index, index)] = index - 1
end

local function Base64Encode(text)
	local out = {}
	local length = #text
	local position = 1
	while position <= length do
		local first = text:byte(position)
		local second = text:byte(position + 1)
		local third = text:byte(position + 2)
		local a = math.floor(first / 4)
		local b = (first % 4) * 16
		local c, d
		if second then
			b = b + math.floor(second / 16)
			c = (second % 16) * 4
			if third then
				c = c + math.floor(third / 64)
				d = third % 64
			end
		end
		out[#out + 1] = BASE64:sub(a + 1, a + 1)
		out[#out + 1] = BASE64:sub(b + 1, b + 1)
		out[#out + 1] = c and BASE64:sub(c + 1, c + 1) or "="
		out[#out + 1] = d and BASE64:sub(d + 1, d + 1) or "="
		position = position + 3
	end
	return table.concat(out)
end

local function Base64Decode(text)
	if #text % 4 ~= 0 then
		return nil
	end
	local padding = 0
	if text:sub(-1) == "=" then
		padding = padding + 1
		if text:sub(-2, -2) == "=" then
			padding = padding + 1
		end
	end
	local body = text:sub(1, #text - padding)
	local values = {}
	for index = 1, #body do
		local value = BASE64_INDEX[body:sub(index, index)]
		if value == nil then
			return nil
		end
		values[index] = value
	end
	local out = {}
	local index = 1
	while index <= #values do
		local first = values[index]
		local second = values[index + 1]
		local third = values[index + 2]
		local fourth = values[index + 3]
		if first == nil or second == nil then
			return nil
		end
		out[#out + 1] = string.char(first * 4 + math.floor(second / 16))
		if third then
			out[#out + 1] = string.char((second % 16) * 16 + math.floor(third / 4))
		end
		if fourth then
			out[#out + 1] = string.char((third % 4) * 64 + fourth)
		end
		index = index + 4
	end
	return table.concat(out)
end

-- ===== checksum =====

local ADLER_MOD = 65521

local function Adler32(text)
	local low, high = 1, 0
	for index = 1, #text do
		low = (low + text:byte(index)) % ADLER_MOD
		high = (high + low) % ADLER_MOD
	end
	return high, low
end

-- Two 16-bit halves: "%08x" of a number above 2^31 prints a minus sign on some
-- hosts, and the checksum must read the same everywhere.
local function Checksum(text)
	local high, low = Adler32(text)
	return string.format("%04x%04x", high, low)
end

-- ===== encoding =====

-- Shortest %g form that still reads back as the very same double.
local function FormatNumber(value)
	local text
	for digits = 14, 17 do
		text = string.format("%." .. digits .. "g", value)
		if text:find(".", 1, true) then
			local trimmed = text:gsub("0+$", "")
			if trimmed:sub(-1) == "." then
				trimmed = trimmed:sub(1, -2)
			end
			if trimmed ~= "" and tonumber(trimmed) == value then
				text = trimmed
			end
		end
		if tonumber(text) == value then
			return text
		end
	end
	return text
end

local function EncodeValue(value)
	if IsSecret(value) then
		return nil
	end
	if value == true then
		return "true"
	end
	if value == false then
		return "false"
	end
	local number = Finite(value)
	if number then
		return FormatNumber(number)
	end
	if type(value) == "string" then
		if #value > MAX_TEXT then
			return nil
		end
		return '"' .. EscapeText(value) .. '"'
	end
	return nil
end

local function EncodeNumbers(list)
	local count = #list
	if count == 0 or count > MAX_ARRAY then
		return nil
	end
	local parts = {}
	for index = 1, count do
		local number = Finite(list[index])
		if not number then
			return nil
		end
		parts[index] = FormatNumber(number)
	end
	return "[" .. table.concat(parts, ",") .. "]"
end

-- One table level only: colors -> colour -> numbers. Anything deeper, or any
-- subkey that is not a known default, is left out instead of shipped.
local function AddTableRecords(key, value, records)
	if IsSecret(value) then
		return
	end
	local default = ns.DEFAULTS[key]
	if type(default) ~= "table" then
		return
	end
	local names = {}
	for name in pairs(value) do
		if type(name) == "string" and name:match("^[%w_]+$") then
			names[#names + 1] = name
		end
	end
	table.sort(names)
	for _, name in ipairs(names) do
		local subDefault = default[name]
		if subDefault ~= nil then
			local inner = value[name]
			local text
			if type(subDefault) == "table" then
				if type(inner) == "table" then
					text = EncodeNumbers(inner)
				end
			else
				text = EncodeValue(inner)
			end
			if text then
				records[#records + 1] = key .. "." .. name .. "=" .. text
			end
		end
	end
end

local function KeyFilter(allowedKeys)
	if type(allowedKeys) ~= "table" then
		return nil
	end
	local set = {}
	for index = 1, #allowedKeys do
		local key = allowedKeys[index]
		if type(key) == "string" then
			set[key] = true
		end
	end
	for key, wanted in pairs(allowedKeys) do
		if wanted == true and type(key) == "string" then
			set[key] = true
		end
	end
	return set
end

local function IsAllowed(filter, key)
	if type(ns.DEFAULTS) ~= "table" or ns.DEFAULTS[key] == nil then
		return false
	end
	if filter == nil then
		return true
	end
	return filter[key] == true
end

function ns.EncodeSettings(settings, allowedKeys)
	if type(settings) ~= "table" or type(ns.DEFAULTS) ~= "table" then
		return nil
	end
	local filter = KeyFilter(allowedKeys)
	local keys = {}
	for key in pairs(ns.DEFAULTS) do
		if type(key) == "string" and IsAllowed(filter, key) and settings[key] ~= nil then
			keys[#keys + 1] = key
		end
	end
	table.sort(keys)

	local records = {}
	for _, key in ipairs(keys) do
		local default = ns.DEFAULTS[key]
		local value = settings[key]
		if type(default) == "table" then
			if type(value) == "table" then
				AddTableRecords(key, value, records)
			end
		elseif type(value) == type(default) then
			-- Ship only what the decoder would keep: same type, known enum value.
			local text
			if type(default) == "string" and not AcceptString(key, value) then
				text = nil
			else
				text = EncodeValue(value)
			end
			if text then
				records[#records + 1] = key .. "=" .. text
			end
		end
	end
	if #records == 0 or #records > MAX_RECORDS then
		return nil
	end

	local payload = table.concat(records, "\n")
	if #payload > MAX_PAYLOAD then
		return nil
	end
	return "!HSF" .. tostring(FORMAT_VERSION)
		.. "!" .. Checksum(payload)
		.. "!" .. Base64Encode(payload)
end

-- ===== decoding =====

local function ParseArray(text)
	if text:sub(1, 1) ~= "[" or text:sub(-1) ~= "]" then
		return nil
	end
	local body = text:sub(2, -2)
	if body == "" then
		return nil
	end
	local values = {}
	for part in body:gmatch("[^,]+") do
		local number = Finite(tonumber(part))
		if not number then
			return nil
		end
		values[#values + 1] = number
	end
	local _, commas = body:gsub(",", "")
	if commas + 1 ~= #values or #values > MAX_ARRAY then
		return nil
	end
	return values
end

-- Second return is a success flag so a legitimate false/0 is not mistaken for a failure.
local function ParseScalar(text, expected)
	if expected == "boolean" then
		if text == "true" then
			return true, true
		end
		if text == "false" then
			return false, true
		end
		return nil, false
	elseif expected == "number" then
		local number = Finite(tonumber(text))
		if not number then
			return nil, false
		end
		return number, true
	elseif expected == "string" then
		if #text < 2 or text:sub(1, 1) ~= '"' or text:sub(-1) ~= '"' then
			return nil, false
		end
		local plain = UnescapeText(text:sub(2, -2))
		if not plain or #plain > MAX_TEXT then
			return nil, false
		end
		return plain, true
	end
	return nil, false
end

local function ParseFlat(key, raw, settings)
	local default = ns.DEFAULTS[key]
	if default == nil or type(default) == "table" then
		return false
	end
	local value, ok = ParseScalar(raw, type(default))
	if not ok then
		return false
	end
	if type(default) == "number" then
		local low, high = BoundsFor(key)
		value = Clamp(value, low, high)
	elseif type(default) == "string" then
		if not AcceptString(key, value) then
			return false
		end
		value = ResolveString(key, value)
	end
	settings[key] = value
	return true
end

local function ParseNested(key, name, raw, settings)
	local default = ns.DEFAULTS[key]
	if type(default) ~= "table" then
		return false
	end
	local subDefault = default[name]
	if subDefault == nil or IsSecret(subDefault) then
		return false
	end
	local value
	if type(subDefault) == "table" then
		-- Colours: 3 or 4 numbers clamped to 0..1, a missing alpha is opaque.
		local numbers = ParseArray(raw)
		if not numbers or #numbers < 3 then
			return false
		end
		value = {
			Clamp(numbers[1], 0, 1),
			Clamp(numbers[2], 0, 1),
			Clamp(numbers[3], 0, 1),
			Clamp(numbers[4] or 1, 0, 1),
		}
	else
		local ok
		value, ok = ParseScalar(raw, type(subDefault))
		if not ok then
			return false
		end
		if type(subDefault) == "number" then
			local low, high = BoundsFor(key)
			value = Clamp(value, low, high)
		end
	end
	local target = settings[key]
	if type(target) ~= "table" then
		target = {}
		settings[key] = target
	end
	target[name] = value
	return true
end

local function ParseRecords(payload, filter)
	local settings = {}
	local kept, dropped = 0, 0
	local count = 0
	for line in payload:gmatch("[^\n]+") do
		count = count + 1
		if count > MAX_RECORDS then
			return nil
		end
		local path, raw = line:match("^([^=]+)=(.*)$")
		if path == nil then
			return nil
		end
		local parts = {}
		local wellFormed = true
		for part in path:gmatch("[^%.]+") do
			parts[#parts + 1] = part
		end
		if #parts < 1 or #parts > 2 or table.concat(parts, ".") ~= path then
			wellFormed = false
		end
		local ok = false
		if wellFormed then
			if IsAllowed(filter, parts[1]) then
				if #parts == 1 then
					ok = ParseFlat(parts[1], raw, settings)
				else
					ok = ParseNested(parts[1], parts[2], raw, settings)
				end
			end
		end
		if ok then
			kept = kept + 1
		else
			dropped = dropped + 1
		end
	end
	return settings, { kept = kept, dropped = dropped }
end

function ns.DecodeSettings(text, allowedKeys)
	if type(text) ~= "string" then
		return nil, "Not a Hunter Swing Forever string."
	end
	local trimmed = text:match("^%s*(.-)%s*$") or ""
	if #trimmed > MAX_INPUT then
		return nil, "This string is damaged or incomplete."
	end
	local version, body = trimmed:match("^!HSF(%d+)!(.*)$")
	version = tonumber(version)
	if not version or version < 1 then
		return nil, "Not a Hunter Swing Forever string."
	end
	if version > FORMAT_VERSION then
		return nil, "This string comes from a newer version of the addon."
	end
	body = body:gsub("%s+", "")
	local checksum, encoded = body:match("^(%x%x%x%x%x%x%x%x)!?(.*)$")
	if checksum == nil then
		return nil, "This string is damaged or incomplete."
	end
	local payload = Base64Decode(encoded)
	if payload == nil or #payload > MAX_PAYLOAD then
		return nil, "This string is damaged or incomplete."
	end
	if Checksum(payload) ~= checksum:lower() then
		return nil, "This string is damaged or incomplete."
	end
	local settings, report = ParseRecords(payload, KeyFilter(allowedKeys))
	if settings == nil then
		return nil, "This string is damaged or incomplete."
	end
	return settings, nil, report
end
