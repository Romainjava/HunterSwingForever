local ADDON, ns = ...

local SPELL_AUTO_SHOT = 75
local SPELL_WING_CLIP = 2974
local SPELL_HUNTERS_MARK = 1130
local SPELL_SNIPER_SHOT = 1310785
local MELEE_FALLBACK_ITEM = 16114
local POLL_INTERVAL = 0.05
local TARGET_SETTLE = 0.3
local SNIPER_USES = 3
local SNIPER_DURATION = 10
local CVAR_AUTO_RANGED = "autoRangedCombat"
local BUILD = (type(GetBuildInfo) == "function" and select(2, GetBuildInfo())) or "?"

local range = {
	state = nil,
	band = nil,
	held = nil,
	pending = nil,
	pendingSince = 0,
	last = 0,
	lastError = nil,
	lo = nil,
	hi = nil,
	distance = nil,
	targetAt = 0,
	fresh = false,
	asking = false,
	amLast = nil,
	amBlocked = false,
	report = {},
}
ns.range = range

local sniper = {
	uses = 0,
	untilT = 0,
	castAt = -10,
}
ns.sniper = sniper

local RANGE_WORDS = {
	["in"] = "In range",
	close = "Too close",
	far = "Out of range",
}
ns.RANGE_WORDS = RANGE_WORDS

local RANGE_COLOURS = {
	["in"] = { 0.22, 0.72, 0.38 },
	close = { 0.85, 0.22, 0.16 },
	far = { 0.50, 0.18, 0.18 },
}
ns.RANGE_COLOURS = RANGE_COLOURS

local RANGE_BANDS = {
	MELEE = { label = "MELEE", short = "MELEE", state = "close", color = { 0.85, 0.54, 0.12 }, pct = 0.12, yd = "0-5 yd", lo = 0, hi = 5 },
	DEAD = { label = "DEAD ZONE", short = "DEAD", state = "close", color = { 0.85, 0.22, 0.16 }, pct = 0.19, yd = "5-8 yd", lo = 5, hi = 8 },
	Y10 = { label = "8-10 yd", short = "8-10", state = "in", color = { 0.20, 0.72, 0.36 }, pct = 0.26, yd = "8-10 yd", lo = 8, hi = 10 },
	Y15 = { label = "10-15 yd", short = "10-15", state = "in", color = { 0.18, 0.66, 0.34 }, pct = 0.36, yd = "10-15 yd", lo = 10, hi = 15 },
	Y20 = { label = "15-20 yd", short = "15-20", state = "in", color = { 0.18, 0.66, 0.34 }, pct = 0.48, yd = "15-20 yd", lo = 15, hi = 20 },
	Y25 = { label = "20-25 yd", short = "20-25", state = "in", color = { 0.17, 0.63, 0.42 }, pct = 0.60, yd = "20-25 yd", lo = 20, hi = 25 },
	Y30 = { label = "25-30 yd", short = "25-30", state = "in", color = { 0.16, 0.62, 0.47 }, pct = 0.73, yd = "25-30 yd", lo = 25, hi = 30 },
	Y35 = { label = "30-35 yd", short = "30-35", state = "in", color = { 0.16, 0.62, 0.47 }, pct = 0.85, yd = "30-35 yd", lo = 30, hi = 35 },
	MAX = { label = "MAX RANGE", short = "MAX", state = "in", color = { 0.17, 0.51, 0.79 }, pct = 0.96, yd = "35-41 yd", lo = 35, hi = 41 },
	SNIPER = { label = "SNIPER", short = "SNIPER", state = "far", color = { 0.56, 0.31, 0.83 }, pct = 1.00, yd = "41-45 yd", lo = 41, hi = 45 },
	MARK = { label = "HUNTER'S MARK", short = "MARK", state = "far", color = { 0.66, 0.40, 0.14 }, pct = 1.00, yd = "41-100 yd", lo = 41, hi = 100 },
	OOR = { label = "OUT OF RANGE", short = "OOR", state = "far", color = { 0.42, 0.15, 0.15 }, pct = 1.00, yd = "41+ yd", lo = 41, hi = nil },
}
ns.RANGE_BANDS = RANGE_BANDS

local DISTANCE_STEPS = {
	{ 5, { MELEE_FALLBACK_ITEM }, "MELEE" },
	{ 10, { 17626, 10699, 17689 }, "Y10" },
	{ 15, { 4559 }, "Y15" },
	{ 20, { 10645, 1191, 4388 }, "Y20" },
	{ 25, { 13289 }, "Y25" },
	{ 30, { 7734, 17202, 835, 2091 }, "Y30" },
	{ 35, { 18904, 1399, 1402 }, "Y35" },
}
ns.DISTANCE_STEPS = DISTANCE_STEPS

local NONE = {}
local itemMemo = {}
local spellMemo = {}
local spellNames = {}
local shotSpellCache = {}
local blockedLocal = {}
local sniperKnownCache = nil

local function ClearMemo(tbl)
	if type(wipe) == "function" then
		wipe(tbl)
	else
		for k in pairs(tbl) do
			tbl[k] = nil
		end
	end
end

local function LookupSpellName(spellID)
	if C_Spell and type(C_Spell.GetSpellName) == "function" then
		local ok, name = pcall(C_Spell.GetSpellName, spellID)
		if ok and type(name) == "string" and not ns.IsSecret(name) and name ~= "" then
			return name
		end
	end
	if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
		local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
		if ok and type(info) == "table" and not ns.IsSecret(info) then
			local name = info.name
			if type(name) == "string" and not ns.IsSecret(name) and name ~= "" then
				return name
			end
		end
	end
	if type(_G.GetSpellInfo) == "function" then
		local ok, name = pcall(_G.GetSpellInfo, spellID)
		if ok and type(name) == "string" and not ns.IsSecret(name) and name ~= "" then
			return name
		end
	end
	return nil
end

function ns.CacheRangeSpells()
	spellNames[SPELL_AUTO_SHOT] = LookupSpellName(SPELL_AUTO_SHOT) or "Auto Shot"
	spellNames[SPELL_WING_CLIP] = LookupSpellName(SPELL_WING_CLIP)
	spellNames[SPELL_HUNTERS_MARK] = LookupSpellName(SPELL_HUNTERS_MARK)
	spellNames[SPELL_SNIPER_SHOT] = LookupSpellName(SPELL_SNIPER_SHOT)
	sniperKnownCache = nil
end

function ns.OnSpellsChanged()
	ClearMemo(spellNames)
	ClearMemo(shotSpellCache)
	ns.CacheRangeSpells()
end

function ns.InCombat()
	local ok, value = ns.SafeCall(UnitAffectingCombat, "player")
	if not ok then
		return false
	end
	return ns.PlainTrue(value) == true
end

local function InCombatLock()
	if type(InCombatLockdown) == "function" then
		local ok, v = pcall(InCombatLockdown)
		if ok and not ns.IsSecret(v) then
			return v == true
		end
	end
	return ns.InCombat()
end

local function IsBlocked(kind)
	if not InCombatLock() then
		return false
	end
	if blockedLocal[kind] then
		return true
	end
	local saved = ns.db and ns.db.rangeBlocked
	return type(saved) == "table" and saved[kind] == BUILD
end

function ns.OnActionBlocked(who, fn)
	if who ~= ADDON or type(fn) ~= "string" then
		return
	end
	if fn:find("SetCVar", 1, true) then
		range.amBlocked = true
		return
	end
	if not range.asking then
		return
	end
	local kind
	if fn:find("IsItemInRange", 1, true) then
		kind = "items"
	elseif fn:find("CheckInteractDistance", 1, true) then
		kind = "interact"
	end
	if not kind then
		return
	end
	blockedLocal[kind] = true
	if ns.db then
		if type(ns.db.rangeBlocked) ~= "table" then
			ns.db.rangeBlocked = {}
		end
		ns.db.rangeBlocked[kind] = BUILD
	end
end

local function AskGuarded(func, a, b)
	if type(func) ~= "function" then
		return nil
	end
	range.asking = true
	local ok, value = pcall(func, a, b)
	range.asking = false
	if not ok then
		range.lastError = tostring(value)
		return nil
	end
	if value == nil or ns.IsSecret(value) then
		return nil
	end
	return value
end

local function NormalizeBool(value)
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

function ns.RequestDistanceItems()
	ns.CacheRangeSpells()
	local loader = C_Item and C_Item.RequestLoadItemDataByID
	if type(loader) ~= "function" then
		return
	end
	for _, step in ipairs(DISTANCE_STEPS) do
		for _, itemID in ipairs(step[2]) do
			pcall(loader, itemID)
		end
	end
end

local function ItemInRange(itemID)
	if IsBlocked("items") then
		return nil
	end
	local cached = itemMemo[itemID]
	if cached == NONE then
		return nil
	end
	if cached ~= nil then
		return cached
	end
	local func = (C_Item and C_Item.IsItemInRange) or _G.IsItemInRange
	local value = NormalizeBool(AskGuarded(func, itemID, "target"))
	itemMemo[itemID] = value == nil and NONE or value
	return value
end

local function AnyItemInRange(items)
	local sawFalse = false
	for i = 1, #items do
		local v = ItemInRange(items[i])
		if v == true then
			return true
		end
		if v == false then
			sawFalse = true
		end
	end
	if sawFalse then
		return false
	end
	return nil
end

local function SpellInRange(spellID)
	local cached = spellMemo[spellID]
	if cached == NONE then
		return nil
	end
	if cached ~= nil then
		return cached
	end
	local result
	local name = spellNames[spellID]
	if name and type(_G.IsSpellInRange) == "function" then
		local ok, v = pcall(_G.IsSpellInRange, name, "target")
		if ok then
			result = NormalizeBool(v)
		end
	end
	if result == nil and C_Spell and type(C_Spell.IsSpellInRange) == "function" then
		local ok, v = pcall(C_Spell.IsSpellInRange, spellID, "target")
		if ok then
			result = NormalizeBool(v)
		end
		if result == nil and name then
			ok, v = pcall(C_Spell.IsSpellInRange, name, "target")
			if ok then
				result = NormalizeBool(v)
			end
		end
	end
	spellMemo[spellID] = result == nil and NONE or result
	return result
end

local function CombatSafeRanged()
	local api = C_SwingTimer
	local func = api and api.IsTargetWithinSwingRange
	if type(func) ~= "function" then
		return nil
	end
	local types = Enum and Enum.PlayerSwingType
	local ranged = types and types.Ranged
	if ranged == nil then
		return nil
	end
	local ok, value = pcall(func, ranged)
	if not ok then
		return nil
	end
	return NormalizeBool(value)
end

local function SniperKnown()
	if sniperKnownCache ~= nil then
		return sniperKnownCache
	end
	local fn = _G.IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown)
	if type(fn) ~= "function" then
		return true
	end
	local ok, v = pcall(fn, SPELL_SNIPER_SHOT)
	if not ok or ns.IsSecret(v) then
		return true
	end
	sniperKnownCache = (v == true)
	return sniperKnownCache
end

local function CheckMelee(autoAnswer)
	local wing = SpellInRange(SPELL_WING_CLIP)
	if wing == nil then
		local item = ItemInRange(MELEE_FALLBACK_ITEM)
		if item ~= nil then
			if item == true and autoAnswer == true then
				return false
			end
			return item
		end
		if not IsBlocked("interact") then
			local interact = NormalizeBool(AskGuarded(_G.CheckInteractDistance, "target", 3))
			if interact == true and autoAnswer == false then
				return true
			end
		end
		return nil
	end
	if wing == false and ItemInRange(MELEE_FALLBACK_ITEM) ~= true then
		return false
	end
	if autoAnswer == nil then
		autoAnswer = SpellInRange(SPELL_AUTO_SHOT)
	end
	if autoAnswer == nil then
		return wing == true
	end
	return wing == true and autoAnswer == false
end

local function ReadAutoRangedCVar()
	if type(GetCVar) ~= "function" then
		return nil
	end
	local ok, v = pcall(GetCVar, CVAR_AUTO_RANGED)
	if not ok or ns.IsSecret(v) then
		return nil
	end
	return v
end

local function WriteAutoRangedCVar(want)
	if type(SetCVar) ~= "function" or range.amBlocked then
		return false
	end
	local current = ReadAutoRangedCVar()
	if current == nil then return false end
	if current ~= want then
		local ok = pcall(SetCVar, CVAR_AUTO_RANGED, want)
		if not ok then return false end
		-- An unreadable result after a write must not erase a restore obligation.
		if want == "0" and ns.db then ns.db.rangeAutoMeleeZero = true end
		if ReadAutoRangedCVar() ~= want then return false end
	end
	if ns.db then
		ns.db.rangeAutoMeleeZero = (want == "0")
	end
	return true
end

function ns.RestoreAutoMelee()
	if range.amLast == "0" or (ns.db and ns.db.rangeAutoMeleeZero) then
		if not WriteAutoRangedCVar("1") then return end
	end
	range.amLast, range.amRetryAt = nil, nil
end

function ns.SyncAutoMelee()
	if not (ns.isHunter and ns.db and ns.db.rangeAutoMeleeStop) then
		ns.RestoreAutoMelee()
	end
end

local function UpdateAutoMelee(band, settling)
	if not (ns.isHunter and ns.db and ns.db.rangeAutoMeleeStop) or range.amBlocked then
		return
	end
	local want
	if not band then
		if settling then
			return
		end
		want = "1"
	elseif band == "MELEE" or band == "DEAD" then
		want = "0"
	else
		want = "1"
	end
	if want ~= range.amLast and (not range.amRetryAt or range.last >= range.amRetryAt) then
		if WriteAutoRangedCVar(want) then
			range.amLast, range.amRetryAt = want, nil
		else
			range.amLast, range.amRetryAt = nil, range.last + 1
		end
	end
end

local function ReadSniperBuff()
	if ns.InCombat() then
		return
	end
	local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
	if type(get) ~= "function" then
		return
	end
	local ok, aura = pcall(get, SPELL_SNIPER_SHOT)
	if not ok or ns.IsSecret(aura) then
		return
	end
	if type(issecrettable) == "function" and issecrettable(aura) then
		return
	end
	if aura == nil then
		if sniper.uses > 0 and GetTime() - sniper.castAt > 0.5 then
			sniper.uses = 0
		end
		return
	end
	local exp = ns.PlainNumber(aura.expirationTime)
	if exp and exp > 0 then
		sniper.untilT = exp
	end
end

local function IsShotSpell(spellID)
	if spellID == SPELL_AUTO_SHOT then
		return true
	end
	local cached = shotSpellCache[spellID]
	if cached ~= nil then
		return cached
	end
	local name = LookupSpellName(spellID)
	local isShot = name ~= nil and name:find("Shot") ~= nil
	if name then
		shotSpellCache[spellID] = isShot
	end
	return isShot
end

function ns.OnSniperSpell(spellID, now)
	local id = ns.PlainNumber(spellID)
	if not id then
		return
	end
	if id == SPELL_SNIPER_SHOT then
		sniper.uses = SNIPER_USES
		sniper.untilT = now + SNIPER_DURATION
		sniper.castAt = now
		ReadSniperBuff()
	elseif sniper.uses > 0 and IsShotSpell(id) then
		sniper.uses = sniper.uses - 1
	end
end

function ns.OnSniperAura(now)
	if sniper.uses > 0 then
		if now >= sniper.untilT then
			sniper.uses = 0
		else
			ReadSniperBuff()
		end
	end
end

function ns.SniperUses(now)
	if sniper.uses <= 0 or (now or GetTime()) >= sniper.untilT then
		return 0
	end
	return sniper.uses
end

local function ClearRangeState()
	range.band, range.state, range.held = nil, nil, nil
	range.pending, range.pendingSince = nil, 0
	range.lo, range.hi, range.distance = nil, nil, nil
end

function ns.OnTargetChanged(now)
	ClearRangeState()
	range.targetAt = now or GetTime()
	range.fresh = false
	range.last = 0
	ClearMemo(itemMemo)
	ClearMemo(spellMemo)
end

function ns.ComputeBracket(state)
	local lo, hi = 0, nil
	for _, step in ipairs(DISTANCE_STEPS) do
		local yards = step[1]
		local answer = AnyItemInRange(step[2])
		if answer == true and hi == nil then
			hi = yards
		end
		if answer == false and (hi == nil or yards < hi) and yards > lo then
			lo = yards
		end
	end
	if state == "close" then
		hi = 8
		lo = math.min(lo, 5)
	elseif state == "in" then
		lo = math.max(lo, 8)
		if hi and hi <= 8 then
			hi = 10
		end
	end
	if lo == 0 and hi == nil then
		return nil, nil
	end
	if hi and lo >= hi then
		lo = math.max(0, hi - 5)
	end
	return lo, hi
end

function ns.FormatDistance(state, lo, hi, mode)
	local activeMode = mode or (ns.db and ns.db.rangeDistance) or "bracket"
	if activeMode == "off" or not lo then
		return nil
	end
	if not hi then
		return string.format("%d+ yd", lo)
	end
	if activeMode == "estimate" or activeMode == "yards" then
		return string.format("~%d yd", math.floor((lo + hi) / 2 + 0.5))
	end
	return string.format("%d-%d yd", lo, hi)
end

local function DetectBand(now)
	local auto = SpellInRange(SPELL_AUTO_SHOT)
	local swingRanged = CombatSafeRanged()
	if auto == nil and swingRanged ~= nil then
		auto = swingRanged
	end

	local melee = CheckMelee(auto)
	if melee == true then
		range.fresh = true
		return "MELEE", 0, 5
	end

	local prevYards = 8
	for i = 2, #DISTANCE_STEPS do
		local step = DISTANCE_STEPS[i]
		local yards = step[1]
		if AnyItemInRange(step[2]) == true then
			range.fresh = true
			if auto == false and melee ~= true and i <= 4 then
				return "DEAD", 5, 8
			end
			return step[3], prevYards, yards
		end
		prevYards = yards
	end

	if not range.fresh and now - range.targetAt < TARGET_SETTLE then
		return false, nil, nil
	end

	if auto == true or swingRanged == true then
		return "MAX", 35, 41
	end

	if SniperKnown() and SpellInRange(SPELL_SNIPER_SHOT) == true then
		return "SNIPER", 41, 45
	end

	if SpellInRange(SPELL_HUNTERS_MARK) == true then
		return "MARK", 41, 100
	end

	if auto == false or swingRanged == false then
		if not IsBlocked("interact") then
			local interact = NormalizeBool(AskGuarded(_G.CheckInteractDistance, "target", 3))
			if interact == true then
				return "DEAD", 5, 8
			end
		end
		return "OOR", 41, nil
	end

	return nil, nil, nil
end

function ns.UpdateRange(now)
	local db = ns.db
	if not db then
		return
	end
	if now - range.last < POLL_INTERVAL then
		return
	end
	range.last = now

	if not ns.isHunter then
		ClearRangeState()
		return
	end

	local wantVisual = db.rangeEnabled and (not db.rangeCombatOnly or ns.InCombat())
	local wantAutoMelee = db.rangeAutoMeleeStop and not range.amBlocked
	if not wantVisual and not wantAutoMelee then
		ClearRangeState()
		return
	end

	ClearMemo(itemMemo)
	ClearMemo(spellMemo)

	local report = range.report
	local okExists, exists = ns.SafeCall(UnitExists, "target")
	report.exists = ns.Describe(exists, okExists)
	local okDead, dead = ns.SafeCall(UnitIsDeadOrGhost, "target")
	report.dead = ns.Describe(dead, okDead)
	local okAttack, canAttack = ns.SafeCall(UnitCanAttack, "player", "target")
	report.canAttack = ns.Describe(canAttack, okAttack)

	if ns.IsSecret(exists) or exists ~= true then
		ClearRangeState()
		UpdateAutoMelee(nil, false)
		return
	end
	if ns.IsSecret(dead) or dead ~= false then
		ClearRangeState()
		UpdateAutoMelee(nil, false)
		return
	end
	if not okAttack then
		ClearRangeState()
		UpdateAutoMelee(nil, false)
		return
	end
	if not ns.IsSecret(canAttack) and canAttack ~= true and canAttack ~= 1 then
		ClearRangeState()
		UpdateAutoMelee(nil, false)
		return
	end

	local band, lo, hi = DetectBand(now)
	if band == false then
		UpdateAutoMelee(nil, true)
		return
	end

	UpdateAutoMelee(band, false)

	if not wantVisual or not band then
		ClearRangeState()
		return
	end

	local meta = RANGE_BANDS[band]
	local state = meta and meta.state or nil

	range.band = band
	range.state = state
	range.lo = lo
	range.hi = hi
	range.distance = ns.FormatDistance(state, lo, hi, db.rangeDistance)

	if state == "close" or state == "far" then
		ns.timing.heldUp = true
	end

	if range.held == state then
		range.pending = state
		range.pendingSince = now
	elseif range.pending ~= state then
		range.pending = state
		range.pendingSince = now
	elseif now - range.pendingSince >= 0.15 then
		range.held = state
	end
end

function ns.ReportRange()
	ns.Print("Range check:")

	local report = range.report or {}
	ns.PrintLine("target exists = " .. (report.exists or "missing"))
	ns.PrintLine("target dead = " .. (report.dead or "missing"))
	ns.PrintLine("can attack = " .. (report.canAttack or "missing"))
	ns.PrintLine("Auto Shot = " .. tostring(SpellInRange(SPELL_AUTO_SHOT)))
	ns.PrintLine("Wing Clip = " .. tostring(SpellInRange(SPELL_WING_CLIP)))
	ns.PrintLine("Sniper Shot = " .. tostring(SpellInRange(SPELL_SNIPER_SHOT)) .. " (uses=" .. tostring(ns.SniperUses(GetTime())) .. ")")
	ns.PrintLine("Hunter's Mark = " .. tostring(SpellInRange(SPELL_HUNTERS_MARK)))
	ns.PrintLine("band = " .. tostring(range.band) .. " state = " .. tostring(range.state) .. " dist = " .. tostring(range.distance))
	if range.lastError then
		ns.PrintLine("last error = " .. range.lastError)
	end
end
