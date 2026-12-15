local ADDON, ns = ...

ns.addonName = ADDON
ns.fontDir = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Fonts\\"

ns.WHATS_NEW_VERSION = 1

local DEFAULTS = {
	width = 220,
	barHeight = 18,
	fontSize = 14,
	smallFontSize = 12,
	font = "Fonts\\2002B.ttf",
	outline = "THICKOUTLINE",
	layout = "clean",
	barIcon = "autoshot",
	texture = "Interface\\Buttons\\WHITE8X8",
	gradient = true,
	opacity = 100,
	idleOpacity = 40,
	barShow = "active",
	windowExtra = 0,
	addPing = true,
	showStatus = true,
	showCountdown = true,
	showSpeed = true,
	showSpark = true,
	showFlash = true,
	showBorder = true,
	showShots = true,
	showMelee = true,
	meleeBar = "stack",
	meleeBarPosition = "below",
	meleeBarShow = "ready",
	meleeBarHeight = 14,
	meleeBarWidth = 0,
	meleeBarCountdown = true,
	meleeBarIcon = true,
	meleeBarOffHand = true,
	meleeBarRaptor = true,
	meleeBarDim = true,
	meleeBarGlow = true,
	meleeGlowStyle = "twinblades",
	meleeGlowDuration = 1,
	borderStyle = "fine",
	borderSize = 0,
	shadowOffset = 0,
	meleeBarOffered = false,
	showStandBar = true,
	ammoDisplay = "percent",
	rangeEnabled = true,
	rangeStyle = "pill",
	rangeText = true,
	rangeCombatOnly = false,
	rangeWhenIdle = true,
	rangePosition = "above",
	rangeDistance = "bracket",
	rangeSniperPips = true,
	rangeAutoMeleeStop = false,
	rangeAutoMeleeZero = false,
	rangeBlocked = {},
	whatsNewSeen = 0,
	retryModel = true,
	meleeResetsRanged = true,
	hasteWindup = true,
	feignResetsRanged = true,
	vendorPins = true,
	vendorMinimap = true,
	vendorContinent = true,
	vendorNeutral = true,
	vendorOtherFaction = false,
	vendorAmmo = "weapon",
	colors = {
		move = { 0.36, 0.82, 0.47, 1 },
		stand = { 0.96, 0.40, 0.29, 1 },
		zone = { 0.42, 0.11, 0.08, 0.9 },
		track = { 0.07, 0.07, 0.08, 0.88 },
		text = { 0.95, 0.95, 0.95, 1 },
		melee = { 1.00, 0.78, 0.30, 1 },
		raptor = { 1.00, 0.54, 0.24, 1 },
		offhand = { 0.85, 0.70, 0.35, 1 },
		meleeReady = { 1.00, 0.83, 0.35, 1 },
	},
	configVersion = 10,
	calib = { stand = {}, early = {}, missed = {} },
	shotLog = {},
	recording = false,
	recordLog = {},
}
ns.DEFAULTS = DEFAULTS

local MEASURE_MAX = 9
local LOG_MAX = 40

local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, inner in pairs(value) do
		out[key] = Copy(inner)
	end
	return out
end
ns.Copy = Copy

function ns.IsSecret(value)
	local checker = rawget(_G, "issecretvalue")
	if type(checker) ~= "function" then
		return false
	end
	return checker(value) == true
end

function ns.PlainNumber(value)
	if value == nil or ns.IsSecret(value) then
		return nil
	end
	if type(value) ~= "number" then
		return nil
	end
	if value ~= value then
		return nil
	end
	return value
end

function ns.PlainTrue(value)
	if value == nil or ns.IsSecret(value) then
		return nil
	end
	if value == true or value == 1 then
		return true
	end
	if value == false or value == 0 then
		return false
	end
	return nil
end

function ns.SafeCall(func, ...)
	if type(func) ~= "function" then
		return false, nil
	end
	return pcall(func, ...)
end

function ns.Describe(value, ok, ...)
	if not ok then
		return "error: " .. tostring(value)
	end
	if value == nil then
		return "missing"
	end
	if ns.IsSecret(value) then
		return "secret"
	end
	return tostring(value)
end

function ns.DescribeCall(func, ...)
	if type(func) ~= "function" then
		return "missing"
	end
	local ok, first = pcall(func, ...)
	return ns.Describe(first, ok)
end

local CHAT_PREFIX = "|cffabd473Hunter Swing Forever|r "

function ns.Print(message)
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. tostring(message))
	end
end

function ns.PrintLine(message)
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage("  " .. tostring(message))
	end
end

ns.FONTS = {
	{ label = "2002 Bold", value = "Fonts\\2002B.ttf" },
	{ label = "2002", value = "Fonts\\2002.TTF" },
	{ label = "Arial Narrow", value = "Fonts\\ARIALN.TTF" },
	{ label = "Friz Quadrata", value = "Fonts\\FRIZQT__.TTF" },
	{ label = "Skurri", value = "Fonts\\skurri.ttf" },
	{ label = "Nimrod", value = "Fonts\\NIM_____.ttf" },
	{ label = "Morpheus", value = "Fonts\\MORPHEUS.TTF" },
	{ label = "Barlow Condensed", value = ns.fontDir .. "BarlowCondensed-SemiBold.ttf" },
	{ label = "Barlow Condensed Bold", value = ns.fontDir .. "BarlowCondensed-Bold.ttf" },
	{ label = "Bebas Neue", value = ns.fontDir .. "BebasNeue-Regular.ttf" },
	{ label = "Chakra Petch", value = ns.fontDir .. "ChakraPetch-Bold.ttf" },
	{ label = "Rajdhani", value = ns.fontDir .. "Rajdhani-Bold.ttf" },
	{ label = "Russo One", value = ns.fontDir .. "RussoOne-Regular.ttf" },
	{ label = "Saira Condensed", value = ns.fontDir .. "SairaCondensed-Bold.ttf" },
	{ label = "Share Tech Mono", value = ns.fontDir .. "ShareTechMono-Regular.ttf" },
	{ label = "Titillium Web", value = ns.fontDir .. "TitilliumWeb-Bold.ttf" },
}

ns.FALLBACK_FONT = type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT ~= ""
	and STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- ===== Fonts offered in the options: ours, then any font another addon
-- registered in LibSharedMedia. We never embed LibSharedMedia: its list is only
-- read when something else already loaded it, and the entry disappears with it.
local fontChoices, fontChoicesDirty = nil, true
local watchedMedia
local fontProbe
local verifiedFonts = {}

local function FontKey(path)
	return (path:gsub("/", "\\"):lower())
end

local function CanLoadFont(path)
	local key = FontKey(path)
	if verifiedFonts[key] or type(CreateFont) ~= "function" then
		return true
	end
	fontProbe = fontProbe or _G.HunterSwingForeverFontProbe or CreateFont("HunterSwingForeverFontProbe")
	local ok, loaded = pcall(fontProbe.SetFont, fontProbe, path, 12, "")
	if not ok or loaded == false then
		return false
	end
	if loaded ~= true then
		local current = fontProbe:GetFont()
		if type(current) ~= "string" or FontKey(current) ~= key then
			return false
		end
	end
	verifiedFonts[key] = true
	return true
end

-- LibSharedMedia fires ("LibSharedMedia_Registered", mediatype, key).
local function OnSharedMediaRegistered(_, mediatype, name)
	if mediatype ~= "font" then
		return
	end
	fontChoicesDirty = true
	if watchedMedia and ns.db and type(ns.db.font) == "string" and ns.RefreshBarFont then
		local ok, path = pcall(watchedMedia.Fetch, watchedMedia, "font", name, true)
		if ok and type(path) == "string" and FontKey(path) == FontKey(ns.db.font) then
			ns.RefreshBarFont()
		end
	end
	if type(ns.OnFontListChanged) == "function" then
		pcall(ns.OnFontListChanged)
	end
end

local function SharedMedia()
	local stub = rawget(_G, "LibStub")
	if type(stub) ~= "function" and type(stub) ~= "table" then
		return nil
	end
	local ok, lib = pcall(stub, "LibSharedMedia-3.0", true)
	if not ok or type(lib) ~= "table" or type(lib.List) ~= "function" or type(lib.Fetch) ~= "function" then
		return nil
	end
	if not watchedMedia and type(lib.RegisterCallback) == "function" then
		-- Another addon may load the library after us, hence the retry at login.
		if pcall(lib.RegisterCallback, ns, "LibSharedMedia_Registered", OnSharedMediaRegistered) then
			watchedMedia = lib
		end
	end
	return lib
end

-- Cached: the list is rebuilt only when LibSharedMedia registers a new font.
function ns.FontChoices()
	if fontChoices and not fontChoicesDirty then
		return fontChoices
	end
	fontChoicesDirty = false
	local list, seen = {}, {}
	for _, entry in ipairs(ns.FONTS) do
		local key = FontKey(entry.value)
		if not seen[key] and CanLoadFont(entry.value) then
			seen[key] = true
			list[#list + 1] = { label = entry.label, value = entry.value }
		end
	end
	local lib = SharedMedia()
	if lib then
		local ok, fonts = pcall(lib.List, lib, "font")
		if ok and type(fonts) == "table" then
			local extra = {}
			for _, name in ipairs(fonts) do
				local found, path = pcall(lib.Fetch, lib, "font", name, true)
				if found and type(name) == "string" and name ~= "" and type(path) == "string" and path ~= "" then
					path = path:gsub("/", "\\")
					local key = FontKey(path)
					if not seen[key] and CanLoadFont(path) then
						seen[key] = true
						extra[#extra + 1] = { label = name, value = path }
					end
				end
			end
			table.sort(extra, function(a, b)
				return a.label:lower() < b.label:lower()
			end)
			for index = 1, #extra do
				list[#list + 1] = extra[index]
			end
		end
	end
	fontChoices = list
	return list
end

-- Called at login: the library may have been loaded after this file ran.
function ns.RefreshFontList()
	fontChoicesDirty = true
	return ns.FontChoices()
end

ns.OUTLINES = {
	{ label = "Shadow", value = "" },
	{ label = "Outline", value = "OUTLINE" },
	{ label = "Thick outline", value = "THICKOUTLINE" },
}

ns.LAYOUTS = {
	{ label = "Clean (icon bar)", value = "clean" },
	{ label = "Standard, text above", value = "standard" },
	{ label = "Horizontal, one row", value = "row" },
	{ label = "Vertical", value = "vertical" },
}

ns.BAR_ICONS = {
	{ label = "Auto Shot / weapon", value = "autoshot" },
	{ label = "Aimed Shot", value = "aimed" },
	{ label = "Off", value = "off" },
}

ns.TEXTURES = {
	{ label = "Flat", value = "Interface\\Buttons\\WHITE8X8" },
	{ label = "Blizzard", value = "Interface\\TargetingFrame\\UI-StatusBar" },
	{ label = "Raid", value = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
}

ns.RANGE_STYLES = {
	{ label = "Pill badge", value = "pill" },
	{ label = "Full strip", value = "strip" },
	{ label = "Side wing", value = "wing" },
	{ label = "Mini gauge", value = "gauge" },
	{ label = "Classic text", value = "text" },
}

ns.RANGE_POSITIONS = {
	{ label = "Above bar", value = "above" },
	{ label = "Below bar", value = "below" },
	{ label = "Left of bar", value = "left" },
	{ label = "Right of bar", value = "right" },
	{ label = "Below, right", value = "belowRight" },
	{ label = "Below, left", value = "belowLeft" },
	{ label = "Detached (drag)", value = "free" },
}

ns.DISTANCE_MODES = {
	{ label = "Bands + yards", value = "bracket" },
	{ label = "Bands + ~yards", value = "estimate" },
	{ label = "Yards only", value = "yards" },
	{ label = "Bands only", value = "off" },
}

ns.AMMO_MODES = {
	{ label = "Off", value = "off" },
	{ label = "Percent (62%)", value = "percent" },
	{ label = "Count (1234)", value = "count" },
}

ns.VENDOR_AMMO_MODES = {
	{ label = "Match my weapon", value = "weapon" },
	{ label = "Arrows and bullets", value = "both" },
	{ label = "Arrows only", value = "arrow" },
	{ label = "Bullets only", value = "bullet" },
}

ns.MELEE_BAR_MODES = {
	{ label = "One bar", value = "off" },
	{ label = "Two bars", value = "stack" },
}

ns.MELEE_BAR_POSITIONS = {
	{ label = "Below the Auto Shot bar", value = "below" },
	{ label = "Above the Auto Shot bar", value = "above" },
}

ns.MELEE_BAR_SHOW = {
	{ label = "While I swing", value = "swing" },
	{ label = "While I swing, then MELEE READY", value = "ready" },
	{ label = "In melee range, in combat", value = "range" },
	{ label = "Always in combat", value = "combat" },
	{ label = "Always", value = "always" },
}

function ns.UsesMeleeReadyText()
	local db = ns.db
	return db and (db.meleeBar == "off" or (db.meleeBar == "stack" and db.meleeBarShow == "ready"))
end

ns.MELEE_GLOW_STYLES = {
	{ label = "Double pulse", value = "sunpulse" },
	{ label = "Letter glow", value = "letterglow" },
	{ label = "Text aura", value = "textaura" },
	{ label = "Soul Burst", value = "soulburst" },
	{ label = "Arcane Reveal", value = "arcanereveal" },
	{ label = "Impact", value = "impact" },
	{ label = "Twin Blades", value = "twinblades" },
	{ label = "Ascension", value = "ascension" },
	{ label = "Celestial", value = "celestial" },
}

ns.BAR_SHOW = {
	{ label = "While shooting", value = "active" },
	{ label = "Always in combat", value = "combat" },
	{ label = "Always", value = "always" },
}

ns.BORDER_STYLES = {
	{ label = "Fine", value = "fine" },
	{ label = "Black outline", value = "outline" },
	{ label = "Outline + hard shadow", value = "shadow" },
	{ label = "Separate blocks", value = "blocks" },
}

function ns.ChoiceLabel(list, value)
	for _, entry in ipairs(list) do
		if entry.value == value then
			return entry.label
		end
	end
	return list[1] and list[1].label or ""
end

function ns.ChoiceIndex(list, value)
	for index, entry in ipairs(list) do
		if entry.value == value then
			return index
		end
	end
	return 1
end

function ns.NextChoice(list, value, step)
	local index = ns.ChoiceIndex(list, value) + (step or 1)
	if index > #list then
		index = 1
	elseif index < 1 then
		index = #list
	end
	return list[index].value, list[index].label
end

function ns.FontPath(value)
	for _, entry in ipairs(ns.FONTS) do
		if entry.value == value then
			return entry.value
		end
	end
	-- A font from LibSharedMedia: any other addon's Media folder, by shape only.
	if type(value) == "string" then
		local lower = value:lower()
		if (lower:find("^fonts\\") or lower:find("^interface\\")) and (lower:find("%.ttf$") or lower:find("%.otf$")) then
			return value
		end
	end
	return ns.FALLBACK_FONT
end

-- On Classic "Forever" clients SetFont can return nil whether or not the file
-- loaded, and a failed SetFont leaves the FontString with no font (blank text).
-- Only GetFont() on the same object tells the truth.
local function TryFontPath(fontString, path, size, outline)
	if type(path) ~= "string" or path == "" or type(fontString.SetFont) ~= "function" or type(fontString.GetFont) ~= "function" then
		return false
	end
	local ok, applied = pcall(fontString.SetFont, fontString, path, size, outline)
	local got, current = pcall(fontString.GetFont, fontString)
	return ok and applied ~= false and got and type(current) == "string" and current ~= ""
end

-- Sets `path` on a FontString and, when the file cannot be loaded (addon
-- removed, font deleted), falls back to a readable font instead of leaving the
-- text blank. Returns true only when `path` itself was applied.
function ns.SetFontSafe(fontString, path, size, outline)
	outline = outline or ""
	if TryFontPath(fontString, path, size, outline) then
		return true
	end
	local fallbacks = {
		ns.FALLBACK_FONT,
		type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT or "",
		"Fonts\\FRIZQT__.TTF",
	}
	local tried = {}
	for _, fallback in ipairs(fallbacks) do
		if fallback ~= "" and not tried[fallback] then
			tried[fallback] = true
			if TryFontPath(fontString, fallback, size, outline) then
				return false
			end
		end
	end
	return false
end

local function IsFiniteNumber(value)
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function CleanMeasures(list)
	local out = {}
	if type(list) == "table" then
		for _, value in ipairs(list) do
			if IsFiniteNumber(value) and value > -1 and value < 2 then
				out[#out + 1] = value
			end
		end
	end
	while #out > MEASURE_MAX do
		table.remove(out, 1)
	end
	return out
end

local function CleanShotLog(list)
	local out = {}
	if type(list) == "table" then
		for _, row in ipairs(list) do
			if type(row) == "table" and IsFiniteNumber(row.t) then
				if not (IsFiniteNumber(row.failed) and row.failed >= 0) then
					row.failed = 0
				end
				if not (IsFiniteNumber(row.failedAgo) and row.failedAgo >= 0) then
					row.failedAgo = nil
				end
				if not (IsFiniteNumber(row.hasteRatio) and row.hasteRatio > 0 and row.hasteRatio < 4) then
					row.hasteRatio = nil
				end
				out[#out + 1] = row
			end
		end
	end
	while #out > LOG_MAX do
		table.remove(out, 1)
	end
	return out
end

local function Merge(saved, defaults)
	for key, def in pairs(defaults) do
		local have = saved[key]
		if type(def) == "table" then
			if type(have) == "table" then
				Merge(have, def)
			else
				saved[key] = Copy(def)
			end
		elseif type(have) ~= type(def) then
			saved[key] = def
		end
	end
end
ns.MergeDefaults = Merge

function ns.ResetMedian()
	ns.medianCache = { count = -1, newest = nil, value = nil }
end

-- ===== Configs: two switchable setups, one stored copy each =====
-- The live flat ns.db always holds the active config; every reader keeps reading
-- ns.db.<key>. A config stores the user settings only: learned timings, logs,
-- one-time flags and the profile storage itself stay shared between the two.

ns.PROFILE_COUNT = 2
local PROFILE_NAME_MAX = 24

local function DefaultProfileName(index)
	return "Config " .. tostring(index)
end
ns.DefaultProfileName = DefaultProfileName

ns.PROFILE_KEYS = {
	-- bar and font
	"width", "barHeight", "fontSize", "smallFontSize", "font", "outline",
	"layout", "barIcon", "texture", "gradient", "opacity", "barShow", "idleOpacity",
	"borderStyle", "borderSize", "shadowOffset",
	"showStatus", "showCountdown", "showSpeed", "showSpark", "showFlash",
	"showBorder", "showShots", "showStandBar", "showMelee",
	-- melee bar
	"meleeBar", "meleeBarPosition", "meleeBarShow", "meleeBarHeight",
	"meleeBarWidth", "meleeBarCountdown", "meleeBarIcon", "meleeBarOffHand",
	"meleeBarRaptor", "meleeBarDim", "meleeBarGlow", "meleeGlowStyle",
	"meleeGlowDuration",
	-- ammo
	"ammoDisplay",
	-- range check
	"rangeEnabled", "rangeStyle", "rangeText", "rangeCombatOnly", "rangeWhenIdle",
	"rangePosition", "rangeDistance", "rangeSniperPips", "rangeAutoMeleeStop",
	-- ammo vendors
	"vendorPins", "vendorMinimap", "vendorContinent", "vendorNeutral",
	"vendorOtherFaction", "vendorAmmo",
	-- timing options
	"windowExtra", "addPing", "retryModel", "meleeResetsRanged", "hasteWindup",
	"feignResetsRanged",
	-- colours and positions (tables: always deep copied)
	"colors", "point", "rangePoint",
}

-- What a shared config string may carry: the two positions are screen-specific,
-- so an imported config never moves the bar of the machine receiving it.
ns.EXPORT_KEYS = {}
for _, key in ipairs(ns.PROFILE_KEYS) do
	if key ~= "point" and key ~= "rangePoint" then
		ns.EXPORT_KEYS[#ns.EXPORT_KEYS + 1] = key
	end
end

local function CleanProfileName(value, index)
	local text = type(value) == "string" and value or ""
	-- Chat colour escapes would leak into chat and into the config buttons.
	text = text:gsub("|c%x+", "")
	text = text:gsub("|r", "")
	text = text:gsub("|", "")
	text = text:gsub("^%s+", "")
	text = text:gsub("%s+$", "")
	if #text > PROFILE_NAME_MAX then
		text = text:sub(1, PROFILE_NAME_MAX)
		text = text:gsub("%s+$", "")
	end
	if text == "" then
		return DefaultProfileName(index)
	end
	return text
end
ns.CleanProfileName = CleanProfileName

local function IsProfileIndex(index)
	return index == 1 or index == 2
end

function ns.ActiveProfile()
	local index = ns.db and tonumber(ns.db.activeProfile)
	if not IsProfileIndex(index) then
		index = 1
	end
	return index
end

function ns.ProfileName(index)
	index = tonumber(index)
	if not IsProfileIndex(index) then
		return DefaultProfileName(index or 1)
	end
	local db = ns.db
	local entry = db and type(db.profiles) == "table" and db.profiles[index]
	if type(entry) == "table" and type(entry.name) == "string" and entry.name ~= "" then
		return entry.name
	end
	return DefaultProfileName(index)
end

local function SettingsFrom(source)
	local settings = {}
	for _, key in ipairs(ns.PROFILE_KEYS) do
		local value = source and source[key]
		if value ~= nil then
			settings[key] = Copy(value)
		elseif DEFAULTS[key] ~= nil then
			settings[key] = Copy(DEFAULTS[key])
		end
	end
	return settings
end

local function NewProfileEntry(index, source)
	return {
		name = DefaultProfileName(index),
		settings = SettingsFrom(source),
	}
end

function ns.SnapshotProfile(index)
	index = tonumber(index)
	local db = ns.db
	if not IsProfileIndex(index) or not db or type(db.profiles) ~= "table" then
		return
	end
	local entry = db.profiles[index]
	if type(entry) ~= "table" then
		return
	end
	entry.settings = SettingsFrom(db)
end

-- Creates or repairs the storage. Idempotent: a fresh db copies the live setup
-- into both configs so nothing visible changes; a missing key falls back to the
-- live value (active config) or to DEFAULTS (the other one).
function ns.EnsureProfiles()
	local db = ns.db
	if not db then
		return nil
	end
	local created = type(db.profiles) ~= "table"
	local profiles = db.profiles
	if created then
		profiles = {}
		db.profiles = profiles
	end
	if not created and type(profiles[1]) ~= "table" and type(profiles[2]) ~= "table" then
		created = true
	end
	local active = tonumber(db.activeProfile)
	if not IsProfileIndex(active) then
		active = 1
	end
	db.activeProfile = active

	for index = 1, ns.PROFILE_COUNT do
		local entry = profiles[index]
		if type(entry) ~= "table" then
			profiles[index] = NewProfileEntry(index, created and db or (index == active and db or nil))
		else
			if type(entry.settings) ~= "table" then
				entry.settings = SettingsFrom(index == active and db or nil)
			end
			entry.name = CleanProfileName(entry.name, index)
			local settings = entry.settings
			for _, key in ipairs(ns.PROFILE_KEYS) do
				local preset = DEFAULTS[key]
				-- A missing position means centred, not an incomplete profile.
				-- Never copy a live drag into the saved config while repairing it.
				if settings[key] == nil and preset ~= nil then
					local value
					if index == active then value = db[key] end
					if value ~= nil then
						settings[key] = Copy(value)
					elseif preset ~= nil then
						settings[key] = Copy(preset)
					end
				elseif type(preset) == "table" and type(settings[key]) == "table" then
					-- A config made before a new colour or setting existed gains it.
					Merge(settings[key], preset)
				end
			end
		end
	end
	return profiles
end

local function ApplySettings(settings)
	local db = ns.db
	for _, key in ipairs(ns.PROFILE_KEYS) do
		local value = settings[key]
		if value ~= nil then
			db[key] = Copy(value)
		elseif DEFAULTS[key] ~= nil then
			db[key] = Copy(DEFAULTS[key])
		else
			db[key] = nil
		end
	end
end

function ns.LoadActiveProfile()
	local db = ns.db
	if not db or type(db.profiles) ~= "table" then
		return false
	end
	local entry = db.profiles[ns.ActiveProfile()]
	if type(entry) ~= "table" or type(entry.settings) ~= "table" then
		return false
	end
	ApplySettings(entry.settings)
	return true
end

local function RequestProfileRefresh()
	if type(ns.ApplyPosition) == "function" then
		ns.ApplyPosition()
	end
	if type(ns.OnSettingChanged) == "function" then
		ns.OnSettingChanged()
	end
	if type(ns.OnProfileChanged) == "function" then
		ns.OnProfileChanged()
	end
end

local function ValuesEqual(a, b)
	if a == b then
		return true
	end
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) < 0.002
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for key, value in pairs(a) do
		if not ValuesEqual(value, b[key]) then
			return false
		end
	end
	for key in pairs(b) do
		if a[key] == nil then
			return false
		end
	end
	return true
end

function ns.HasUnsavedChanges()
	local db = ns.db
	if not db or type(db.profiles) ~= "table" then
		return false
	end
	local entry = db.profiles[ns.ActiveProfile()]
	if type(entry) ~= "table" or type(entry.settings) ~= "table" then
		return false
	end
	local saved = entry.settings
	for _, key in ipairs(ns.PROFILE_KEYS) do
		if not ValuesEqual(db[key], saved[key]) then
			return true
		end
	end
	return false
end

function ns.SaveActiveProfile()
	if not ns.db then
		return false
	end
	ns.EnsureProfiles()
	ns.SnapshotProfile(ns.ActiveProfile())
	if type(ns.OnProfileChanged) == "function" then
		ns.OnProfileChanged()
	end
	return true
end

function ns.RevertActiveProfile()
	if not ns.db then
		return false
	end
	if not ns.LoadActiveProfile() then
		return false
	end
	RequestProfileRefresh()
	return true
end

-- Switches to another saved config. Only saves the leaving config when
-- `saveCurrent` is true; otherwise unsaved edits on the old config are dropped.
function ns.SwitchProfile(index, saveCurrent)
	index = tonumber(index)
	if not IsProfileIndex(index) or not ns.db then
		return false
	end
	local profiles = ns.EnsureProfiles()
	if not profiles then
		return false
	end
	local current = ns.ActiveProfile()
	-- A missing decision is never equivalent to choosing "Don't save".
	if saveCurrent == nil and ns.HasUnsavedChanges() then
		return false
	end
	if index == current then
		if saveCurrent then
			ns.SnapshotProfile(current)
		end
		return false
	end
	if saveCurrent then
		ns.SnapshotProfile(current)
	end
	local target = profiles[index]
	if type(target) ~= "table" or type(target.settings) ~= "table" then
		return false
	end
	ns.db.activeProfile = index
	ApplySettings(target.settings)
	RequestProfileRefresh()
	return true
end

-- Imported settings: a config gets the given keys, keeps its own name and its
-- own two positions (they belong to the screen the player is on).
function ns.ImportProfileSettings(index, settings)
	index = tonumber(index)
	if not IsProfileIndex(index) or type(settings) ~= "table" or not ns.db then
		return false
	end
	local profiles = ns.EnsureProfiles()
	if not profiles then
		return false
	end
	local entry = profiles[index]
	if type(entry) ~= "table" then
		return false
	end
	local active = ns.ActiveProfile()
	if type(entry.settings) ~= "table" then
		entry.settings = {}
	end
	local keptPoint = Copy(entry.settings.point)
	local keptRangePoint = Copy(entry.settings.rangePoint)
	entry.settings = SettingsFrom(settings)
	if keptPoint ~= nil then
		entry.settings.point = keptPoint
	else
		entry.settings.point = nil
	end
	if keptRangePoint ~= nil then
		entry.settings.rangePoint = keptRangePoint
	else
		entry.settings.rangePoint = nil
	end
	if active == index then
		ApplySettings(entry.settings)
		RequestProfileRefresh()
	end
	return true
end

function ns.RenameProfile(index, name)
	index = tonumber(index)
	local db = ns.db
	local profiles = db and type(db.profiles) == "table" and db.profiles
	local entry = profiles and profiles[index]
	if not IsProfileIndex(index) or type(entry) ~= "table" then
		return nil
	end
	entry.name = CleanProfileName(name, index)
	return entry.name
end

function ns.SelectProfileCommand(index)
	index = tonumber(index)
	if not IsProfileIndex(index) then
		return
	end
	local name = ns.ProfileName(index)
	local label
	if name == DefaultProfileName(index) then
		label = "Config " .. tostring(index)
	else
		label = string.format("Config %d (%s)", index, name)
	end
	if ns.ActiveProfile() == index then
		ns.Print(label .. " is already active.")
		return
	end
	if ns.RequestProfileSwitch(index) then
		ns.Print(label .. " active.")
	end
end

-- Glow styles that the code can actually play: Double pulse plus the eight
-- ready-area styles (our own textures).
local function GlowStyleKnown(style)
	for _, entry in ipairs(ns.MELEE_GLOW_STYLES) do
		if entry.value == style then
			return true
		end
	end
	return false
end

-- Repairs the melee glow style of one settings table (the live db or a stored
-- config). Removed styles ("sun", "sunrays", "button", "proc", "pixel",
-- "autocast") or anything unknown fall back to the default glow style.
local function FixGlowStyle(settings)
	if type(settings) ~= "table" then
		return
	end
	local style = settings.meleeGlowStyle
	if style == nil then
		return
	end
	if not GlowStyleKnown(style) then
		settings.meleeGlowStyle = DEFAULTS.meleeGlowStyle
	end
end

local function PatchStoredGlowStyles(db, version)
	if type(db.profiles) ~= "table" then
		return
	end
	for index = 1, ns.PROFILE_COUNT do
		local entry = db.profiles[index]
		if type(entry) == "table" and type(entry.settings) == "table" then
			FixGlowStyle(entry.settings)
			if version < 10 then
				-- The MELEE READY text is no longer an option: single-bar mode
				-- always shows it, so the stored key goes away with its UI.
				entry.settings.meleeReadyText = nil
			end
		end
	end
end

function ns.LoadSaved()
	local existing = type(HunterSwingForeverDB) == "table"
	if not existing then
		HunterSwingForeverDB = {}
	end
	local db = HunterSwingForeverDB

	local version = tonumber(db.configVersion) or 1
	local hadVersion = existing and type(db.configVersion) == "number"
	if version < 2 then
		if db.font == "Fonts\\ARIALN.TTF" then
			db.font = DEFAULTS.font
		end
	end
	if version < 3 then
		if db.ammoDisplay == "count" then
			db.ammoDisplay = "percent"
		end
	end
	if version < 4 then
		db.vendorAlliance = nil
		db.vendorHorde = nil
	end
	if version < 5 then
		if type(db.calib) == "table" then
			db.calib.stand = {}
		end
	end
	if version < 6 then
		if type(db.calib) == "table" then
			db.calib.stand = {}
		end
	end
	if version < 8 then
		-- Existing players keep the single bar until they pick the stacked one.
		if hadVersion and db.meleeBar == nil then
			db.meleeBar = "off"
		end
	end
	if version < 9 then
		-- 14 px is the new default; only players still on the old 10 px default move.
		if ns.PlainNumber(db.meleeBarHeight) == 10 then
			db.meleeBarHeight = DEFAULTS.meleeBarHeight
		end
	end
	if version < 10 then
		-- The "MELEE READY text" option is gone: the single bar always shows it.
		db.meleeReadyText = nil
	end

	Merge(db, DEFAULTS)
	if not hadVersion then
		-- Fresh installs already start with the ready-to-play Clean + Range Pill
		-- + stacked melee bar setup, so legacy upgrade popups stay silent.
		db.whatsNewSeen = ns.WHATS_NEW_VERSION
		db.meleeBarOffered = true
	end
	-- Same repair as the live keys, or LoadActiveProfile puts the old style back.
	FixGlowStyle(db)
	PatchStoredGlowStyles(db, version)
	db.configVersion = 10

	local calib = db.calib
	db.calib = {
		stand = CleanMeasures(calib.stand),
		early = CleanMeasures(calib.early),
		missed = CleanMeasures(calib.missed),
	}
	db.shotLog = CleanShotLog(db.shotLog)
	if type(db.recordLog) ~= "table" then
		db.recordLog = {}
	end
	db.recording = db.recording == true

	ns.db = db
	ns.ResetMedian()
	-- Future migrations that rewrite a config key must also patch
	-- db.profiles[i].settings, or LoadActiveProfile below undoes them.
	ns.EnsureProfiles()
	ns.LoadActiveProfile()
end

function ns.ResetSaved()
	local old = ns.db or {}
	local keepPoint = old.point
	local keepRangePoint = old.rangePoint
	local keepSeen = tonumber(old.whatsNewSeen) or 0
	local keepCalib = ns.Copy(old.calib or DEFAULTS.calib)
	local keepLog = ns.Copy(old.shotLog or {})
	local keepActive = ns.ActiveProfile()
	local keepProfiles = type(old.profiles) == "table" and Copy(old.profiles) or nil

	local db = {}
	Merge(db, DEFAULTS)
	db.configVersion = 10
	db.point = keepPoint
	db.rangePoint = keepRangePoint
	db.whatsNewSeen = keepSeen
	db.calib = { stand = CleanMeasures(keepCalib.stand), early = CleanMeasures(keepCalib.early), missed = CleanMeasures(keepCalib.missed) }
	db.shotLog = CleanShotLog(keepLog)
	db.recording = old.recording == true
	db.rangeAutoMeleeZero = old.rangeAutoMeleeZero == true
	db.recordLog = type(old.recordLog) == "table" and old.recordLog or {}

	HunterSwingForeverDB = db
	ns.db = db
	ns.ResetMedian()
	-- The saved configs stay untouched until the player clicks Save: closing
	-- without saving restores the saved config instead of losing it.
	db.activeProfile = keepActive
	if keepProfiles then
		db.profiles = keepProfiles
	end
	ns.EnsureProfiles()
end

function ns.ApplyCleanPreset()
	local db = ns.db
	if not db then
		return
	end
	db.layout = "clean"
	db.barHeight = 18
	db.barIcon = "autoshot"
	db.rangeEnabled = true
	db.rangeStyle = "pill"
	db.rangePosition = "above"
	db.rangeDistance = "bracket"
	db.rangeText = true
	db.rangeSniperPips = true
	db.ammoDisplay = "percent"
	db.showCountdown = true
end

function ns.ApplyClassicPreset()
	local db = ns.db
	if not db then
		return
	end
	db.layout = "standard"
	db.barHeight = 10
	db.barIcon = "off"
	db.rangeStyle = "text"
	db.rangePosition = "belowRight"
	db.showStandBar = true
	db.showStatus = true
	db.showSpeed = true
	db.showShots = true
end

function ns.Colour(key)
	local colour = ns.db and ns.db.colors and ns.db.colors[key]
	if type(colour) == "table" then
		return colour[1] or 1, colour[2] or 1, colour[3] or 1, colour[4] or 1
	end
	return 1, 1, 1, 1
end
