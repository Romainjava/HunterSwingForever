local ADDON, ns = ...

local GAP = 4
local GREY = { 0.42, 0.43, 0.46, 0.8 }
local MUTED = { 0.62, 0.64, 0.67, 1 }

local BORDER_WIDTH = { fine = 1, outline = 3, shadow = 3, blocks = 4 }
-- fine must stay GAP so the default look is untouched
local BORDER_GAP = { fine = GAP, outline = 6, shadow = 8, blocks = 7 }
local BLOCK_GAP = 5
local SHADOW_OFFSET = 4
local BORDER_MIN, BORDER_MAX = 1, 8
local IDLE_DEFAULT = 40
local MELEE_DEMO_CYCLE = 2.6
local MELEE_DEMO_OFFHAND = 1.9
local MELEE_DIM_ALPHA = 0.4
local MELEE_OFFHAND_THICK = 3
local MELEE_MIN_HEIGHT = 3
local MELEE_MAX_HEIGHT = 40
local MELEE_GLOW_FRAME_LEVEL = 8
local MELEE_GLOW_MIN, MELEE_GLOW_MAX = 0.5, 3
local MELEE_READY_DEMO = 0.4
-- Pinned snapshots (Customize strip): fixed, demo-like inputs, drawn once per
-- setting change. PREVIEW_DT is a fade step that snaps fades to their end.
local PREVIEW_MARGIN = 8
local PREVIEW_DT = 1
local PREVIEW_VALUE = 0.6
local PREVIEW_ZONE = 0.26
local PREVIEW_MELEE_VALUE = 0.7
local PREVIEW_BAND = "Y20"

-- borderSize / shadowOffset: 0 means "the style's own value", so an install
-- that never touched them draws exactly what it drew before they existed.
local function BorderWidth(style)
	local size = ns.PlainNumber(ns.db and ns.db.borderSize) or 0
	if size > 0 then
		if size < BORDER_MIN then
			size = BORDER_MIN
		elseif size > BORDER_MAX then
			size = BORDER_MAX
		end
		return size
	end
	return BORDER_WIDTH[style] or 1
end

local function ShadowOffset()
	local offset = ns.PlainNumber(ns.db and ns.db.shadowOffset) or 0
	if offset > 0 then
		if offset < BORDER_MIN then
			offset = BORDER_MIN
		elseif offset > BORDER_MAX then
			offset = BORDER_MAX
		end
		return offset
	end
	return SHADOW_OFFSET
end

-- A custom border thickness widens the gaps by the same amount, so the outline
-- never sits on top of the text or the neighbouring part.
local function BorderGap(style)
	local base = BORDER_GAP[style] or GAP
	local size = ns.PlainNumber(ns.db and ns.db.borderSize) or 0
	if size <= 0 then
		return base
	end
	return base + (BorderWidth(style) - (BORDER_WIDTH[style] or 1))
end

local function IdleAlpha()
	local value = ns.PlainNumber(ns.db and ns.db.idleOpacity)
	if value == nil then
		value = IDLE_DEFAULT
	end
	if value < 0 then
		value = 0
	elseif value > 100 then
		value = 100
	end
	return value / 100
end

-- One bar = one instance. The real bar is `bar` (built by ns.BuildBar); the
-- pinned previews build their own, independent instances with the same code.
-- Every method lives on BarMethods, shared through the instance metatable.
local BarMethods = {}

local function NewInstance(isPreview)
	return setmetatable({
		mode = "auto",
		locked = true,
		flashAlpha = 0,
		isPreview = isPreview and true or false,
		parts = {
			timer = { alpha = 0, target = 0, arrived = true },
			range = { alpha = 0, target = 0, arrived = true },
		},
	}, { __index = BarMethods })
end

local bar = NewInstance(false)
ns.bar = bar

local function Colour(key)
	local r, g, b, a = ns.Colour(key)
	return { r, g, b, a }
end

local function Smooth(t)
	return t * t * (3 - 2 * t)
end

local function Solid(parent, layer, subLevel)
	local texture
	if subLevel then
		texture = parent:CreateTexture(nil, layer, nil, subLevel)
	else
		texture = parent:CreateTexture(nil, layer)
	end
	if type(texture.SetColorTexture) == "function" then
		texture:SetColorTexture(1, 1, 1, 1)
	else
		texture:SetTexture("Interface\\Buttons\\WHITE8X8")
	end
	return texture
end

local function Tint(texture, r, g, b, a)
	if type(texture.SetVertexColor) ~= "function" then
		return
	end
	r, g, b, a = r or 1, g or 1, b or 1, a or 1
	if texture.hsfR == r and texture.hsfG == g and texture.hsfB == b and texture.hsfA == a then
		return
	end
	texture.hsfR, texture.hsfG, texture.hsfB, texture.hsfA = r, g, b, a
	texture:SetVertexColor(r, g, b, a)
end

local function SetText(fontString, text)
	if fontString.hsfText ~= text then
		fontString.hsfText = text
		fontString:SetText(text or "")
	end
end

local function SetTextAlpha(fontString, alpha)
	if fontString.hsfAlpha ~= alpha then
		fontString.hsfAlpha = alpha
		fontString:SetAlpha(alpha)
	end
end

local function SetTextColour(fontString, r, g, b, a)
	a = a or 1
	if fontString.hsfR ~= r or fontString.hsfG ~= g or fontString.hsfB ~= b or fontString.hsfA ~= a then
		fontString.hsfR, fontString.hsfG, fontString.hsfB, fontString.hsfA = r, g, b, a
		fontString:SetTextColor(r, g, b, a)
	end
end

local DEMO_BANDS = { "Y20", "DEAD", "MELEE", "MAX", "SNIPER", "OOR" }
local SNIPER_GOLD = { 1.00, 0.82, 0.25 }

local function ApplyFont(fontString, size, forceOutline)
	local db = ns.db
	local path = ns.FontPath(db.font)
	local outline = db.outline or ""
	if forceOutline and outline == "" then
		outline = "OUTLINE"
	end
	local ok, applied = pcall(fontString.SetFont, fontString, path, size, outline)
	if not ok or applied == false then
		-- The client says the file is missing (addon disabled, font deleted):
		-- never leave the text blank.
		pcall(fontString.SetFont, fontString, ns.FALLBACK_FONT, size, outline)
	end
	if type(fontString.SetWordWrap) == "function" then
		fontString:SetWordWrap(false)
	end
end

local function LookupSpellIcon(spellID)
	if C_Spell and type(C_Spell.GetSpellTexture) == "function" then
		local ok, tex = pcall(C_Spell.GetSpellTexture, spellID)
		if ok and tex and not ns.IsSecret(tex) then
			return tex
		end
	end
	if type(_G.GetSpellTexture) == "function" then
		local ok, tex = pcall(_G.GetSpellTexture, spellID)
		if ok and tex and not ns.IsSecret(tex) then
			return tex
		end
	end
	return nil
end

local function ResolveBarIconTexture(mode, melee)
	if melee then
		if type(GetInventoryItemTexture) == "function" then
			local ok, tex = pcall(GetInventoryItemTexture, "player", 16)
			if ok and tex and not ns.IsSecret(tex) then
				return tex
			end
		end
		return "Interface\\Icons\\INV_Sword_04"
	end
	if mode == "aimed" then
		return LookupSpellIcon(19434) or "Interface\\Icons\\INV_Spear_07"
	end
	if type(GetInventoryItemTexture) == "function" then
		local ok, tex = pcall(GetInventoryItemTexture, "player", 18)
		if ok and tex and not ns.IsSecret(tex) then
			return tex
		end
	end
	return LookupSpellIcon(75) or "Interface\\Icons\\INV_Weapon_Bow_07"
end

-- `target` is the instance to paint: the real bar by default, a preview
-- instance when one asks. Previews reuse the real bar's resolved textures so a
-- snapshot shows exactly the icon the game would draw.
function ns.RefreshBarIcon(target)
	local self = target or bar
	if not self.iconTex or not ns.db then
		return
	end
	if self.isPreview and bar.meleeWeaponTex then
		self.meleeWeaponTex = bar.meleeWeaponTex
	else
		self.meleeWeaponTex = ResolveBarIconTexture("off", true)
	end
	local mode = ns.db.barIcon or "off"
	if self.isPreview and bar.rangedIconTex then
		self.rangedIconTex = bar.rangedIconTex
		self.meleeIconTex = bar.meleeIconTex
	else
		if mode == "off" then
			return
		end
		self.rangedIconTex = ResolveBarIconTexture(mode, false)
		self.meleeIconTex = ResolveBarIconTexture(mode, true)
	end
	local tex = (self.mode == "melee") and self.meleeIconTex or self.rangedIconTex
	if tex and self.iconTexPath ~= tex then
		self.iconTexPath = tex
		self.iconTex:SetTexture(tex)
		self.iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
end

local function ApplyModeBarIcon(self, mode)
	if not self.iconTex or not ns.db or (ns.db.barIcon or "off") == "off" then
		return
	end
	local tex = (mode == "melee") and self.meleeIconTex or self.rangedIconTex
	if tex and self.iconTexPath ~= tex then
		self.iconTexPath = tex
		self.iconTex:SetTexture(tex)
		self.iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
end

local function UpdateFade(part, show, dt, maxAlpha)
	local frame = part.frame
	if not frame then
		return 0
	end
	local cap = maxAlpha or 1
	local target = show and 1 or 0
	if part.arrived and part.target == target and part.cap == cap then
		return part.alpha
	end
	local rate = math.min(1, (dt or 0) * 14)
	local alpha = (part.alpha or 0) + (target - (part.alpha or 0)) * rate
	if target == 1 and alpha > 0.98 then
		alpha = 1
	elseif target == 0 and alpha < 0.02 then
		alpha = 0
	end
	part.alpha = alpha
	part.target = target
	part.cap = cap
	part.arrived = (alpha == 1 and target == 1) or (alpha == 0 and target == 0)
	if alpha > 0 then
		frame:Show()
		frame:SetAlpha(alpha * cap)
	else
		frame:SetAlpha(0)
		frame:Hide()
	end
	return alpha
end

local function CreateBorders(parent)
	local set = {}
	set.top = Solid(parent, "OVERLAY", 5)
	set.bottom = Solid(parent, "OVERLAY", 5)
	set.left = Solid(parent, "OVERLAY", 5)
	set.right = Solid(parent, "OVERLAY", 5)
	set.shadow = Solid(parent, "BACKGROUND", -8)
	Tint(set.top, 0, 0, 0, 1)
	Tint(set.bottom, 0, 0, 0, 1)
	Tint(set.left, 0, 0, 0, 1)
	Tint(set.right, 0, 0, 0, 1)
	Tint(set.shadow, 0, 0, 0, 1)
	set.top:Hide()
	set.bottom:Hide()
	set.left:Hide()
	set.right:Hide()
	set.shadow:Hide()
	return set
end

local function AnchorBorders(set, frame, width, extend)
	local reach = extend and width or 0
	local shadowOffset = ShadowOffset()
	set.top:ClearAllPoints()
	set.top:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -width, 0)
	set.top:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", width, 0)
	set.top:SetHeight(width)
	set.bottom:ClearAllPoints()
	set.bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -width, 0)
	set.bottom:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", width, 0)
	set.bottom:SetHeight(width)
	set.left:ClearAllPoints()
	set.left:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, reach)
	set.left:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, -reach)
	set.left:SetWidth(width)
	set.right:ClearAllPoints()
	set.right:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, reach)
	set.right:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, -reach)
	set.right:SetWidth(width)
	set.shadow:ClearAllPoints()
	set.shadow:SetPoint("TOPLEFT", frame, "TOPLEFT", shadowOffset, -shadowOffset)
	set.shadow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", shadowOffset, -shadowOffset)
end

local function StyleBorders(set, frame, style, shown)
	if not set or not frame then
		return
	end
	AnchorBorders(set, frame, BorderWidth(style), style ~= "fine")
	set.top:SetShown(shown and true or false)
	set.bottom:SetShown(shown and true or false)
	set.left:SetShown(shown and true or false)
	set.right:SetShown(shown and true or false)
	set.shadow:SetShown((shown and style == "shadow") and true or false)
end

local function LayoutDivider(divider, iconFrame, width, shown)
	if not shown then
		divider:Hide()
		return
	end
	divider:ClearAllPoints()
	divider:SetPoint("TOPRIGHT", iconFrame, "TOPRIGHT", 0, 0)
	divider:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", 0, 0)
	divider:SetWidth(width)
	divider:Show()
end

local function SetMeleeFill(melee, r, g, b, a)
	local statusBar = melee.statusBar
	if melee.fillR == r and melee.fillG == g and melee.fillB == b and melee.fillA == a then
		return
	end
	melee.fillR, melee.fillG, melee.fillB, melee.fillA = r, g, b, a
	if type(statusBar.SetStatusBarColor) == "function" then
		pcall(statusBar.SetStatusBarColor, statusBar, r, g, b, a)
	end
end

local function SetMeleeOffHand(melee, progress, vertical)
	local line = melee.offhand
	local length = vertical and (melee.trackH or 0) or (melee.trackLen or 0)
	local pixels = progress and math.floor(length * progress + 0.5) or 0
	if pixels < 1 then
		if melee.ohShown ~= false then
			melee.ohShown = false
			melee.ohLen = nil
			line:Hide()
		end
		return
	end
	if melee.ohShown ~= true or melee.ohVertical ~= vertical or melee.ohLen ~= pixels then
		if melee.ohVertical ~= vertical then
			melee.ohVertical = vertical
			line:ClearAllPoints()
			line:SetPoint("BOTTOMLEFT", melee.statusBar, "BOTTOMLEFT", 0, 0)
		end
		if vertical then
			line:SetSize(MELEE_OFFHAND_THICK, pixels)
		else
			line:SetSize(pixels, MELEE_OFFHAND_THICK)
		end
		melee.ohShown = true
		melee.ohLen = pixels
		line:Show()
	end
end

-- Melee glow: our own original 128x128 half-sun textures (Media\Glow), animated
-- by an AnimationGroup built once per side and restarted on each trigger.
-- Strictly bounded in height to the target element (MELEE READY text or melee
-- bar) and clipped within the main box so it never encroaches on the Auto Shot bar.
local GLOW_DIR = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Glow\\"

-- Style -> texture, and whether the disc spins during the glow (degrees).
-- "Double pulse" is the only bar-capable style left: the six ready-area effects
-- and the two word styles all fall back to it when the words are not on screen.
local SUN_TEXTURES = {
	sunpulse = { file = GLOW_DIR .. "SunRing.tga", spin = 0 },
}

-- ===== Ready-area styles: everything drawn on / around the MELEE READY words =====
-- Eight styles that live on the words themselves instead of beside them, so they
-- only exist in the two-bar "While I swing, then MELEE READY" setup. All of them
-- are bounded to the ready text (never to the bar or the parent box), play once
-- and never loop. Letter glow and Text aura peak at 6% of meleeGlowDuration and
-- fade to zero over the rest of it; the six animated ones keep the length of
-- their approved mockup, expressed as a fraction of that same 1 s setting.
local GLOW_WORD_STYLES = { letterglow = true, textaura = true }
local GLOW_FX_STYLES = {
	soulburst = true,
	arcanereveal = true,
	impact = true,
	twinblades = true,
	ascension = true,
	celestial = true,
}
local GLOW_TEXT_HALO = GLOW_DIR .. "SoftHalo.tga"
local GLOW_TEXT_STAR = GLOW_DIR .. "Star4.tga"
local GLOW_TEXT_PEAK_AT = 0.06
local GLOW_TEXT_LETTER_STEP = 2
local GLOW_TEXT_LETTER_ALPHA = 0.35
local GLOW_TEXT_AURA_ALPHA = 0.65
local GLOW_READY_TEXT = "MELEE READY"
-- Eight copies around the real glyphs: each one draws the same text in white,
-- so the outline follows every letter instead of the text box.
local GLOW_TEXT_OFFSETS = {
	{ -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 },
	{ -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 },
}
local GLOW_FX_FRAME_LEVEL = 6

-- Every animated style gets its regions from this fixed pool, created once at
-- build time and reused on every trigger: no CreateTexture, no table, no string
-- ever allocated while a glow plays.
local GLOW_FX_POOL = {
	{ name = "burst", file = "SunSoft.tga", r = 1.00, g = 0.82, b = 0.34 },
	{ name = "rays", file = "SunRays.tga", r = 1.00, g = 0.78, b = 0.30 },
	{ name = "wave", file = "SunRing.tga", r = 1.00, g = 0.84, b = 0.42 },
	{ name = "sweep", file = "SoftHalo.tga", r = 0.56, g = 0.78, b = 1.00 },
	{ name = "bladeLeft", file = "SunSoft.tga", r = 1.00, g = 0.96, b = 0.84 },
	{ name = "bladeRight", file = "SunSoft.tga", r = 1.00, g = 0.96, b = 0.84 },
	{ name = "flash", file = "SoftHalo.tga", r = 1.00, g = 0.90, b = 0.55 },
	{ name = "particle1", file = "SunSoft.tga", r = 1.00, g = 0.86, b = 0.44 },
	{ name = "particle2", file = "SunSoft.tga", r = 1.00, g = 0.86, b = 0.44 },
	{ name = "particle3", file = "SunSoft.tga", r = 1.00, g = 0.86, b = 0.44 },
	{ name = "particle4", file = "SunSoft.tga", r = 1.00, g = 0.86, b = 0.44 },
	{ name = "particle5", file = "SunSoft.tga", r = 1.00, g = 0.86, b = 0.44 },
	{ name = "star1", file = "Star4.tga", r = 0.86, g = 0.92, b = 1.00 },
	{ name = "star2", file = "Star4.tga", r = 0.86, g = 0.92, b = 1.00 },
	{ name = "star3", file = "Star4.tga", r = 0.86, g = 0.92, b = 1.00 },
	{ name = "star4", file = "Star4.tga", r = 0.86, g = 0.92, b = 1.00 },
}

-- Fixed offsets, in fractions of the text box: nothing is computed per frame
-- except the progress itself.
local FX_PARTICLE_X = { -0.34, -0.17, 0.02, 0.19, 0.36 }
local FX_PARTICLE_DELAY = { 0.00, 0.12, 0.05, 0.18, 0.09 }
local FX_STAR_X = { -0.33, -0.12, 0.10, 0.31 }
local FX_STAR_Y = { 0.14, -0.10, 0.06, -0.16 }
local FX_STAR_DELAY = { 0.00, 0.38, 0.19, 0.58 }

-- Timelines as fractions of meleeGlowDuration: { from, to, start, length }.
-- Peak scale is capped at 1.0 so the glow never grows taller than its element.
local SUN_TIMELINES = {
	sunpulse = {
		alpha = {
			{ 0.25, 1, 0, 0.12 },
			{ 1, 0.35, 0.12, 0.28 },
			{ 0.35, 1, 0.40, 0.16 },
			{ 1, 0, 0.56, 0.44 },
		},
		scale = {
			{ 0.55, 0.95, 0, 0.12 },
			{ 0.95, 0.80, 0.12, 0.28 },
			{ 0.80, 1.0, 0.40, 0.16 },
			{ 1.0, 1.0, 0.56, 0.44 },
		},
	},
}

local function SunTimeline(style)
	return SUN_TIMELINES[style] or SUN_TIMELINES.sunpulse
end

local function IsSunStyle(style)
	return SUN_TEXTURES[style] ~= nil
end

local function IsTextStyle(style)
	return GLOW_WORD_STYLES[style] == true or GLOW_FX_STYLES[style] == true
end

-- Anything unknown, including the removed "half suns" values, lands on the one
-- remaining bar-capable style: Double pulse.
local function MeleeGlowStyle()
	local style = ns.db and ns.db.meleeGlowStyle
	if IsSunStyle(style) or IsTextStyle(style) then
		return style
	end
	return "sunpulse"
end

local function MeleeGlowSeconds()
	local seconds = ns.PlainNumber(ns.db and ns.db.meleeGlowDuration) or 1
	if seconds < MELEE_GLOW_MIN then
		seconds = MELEE_GLOW_MIN
	elseif seconds > MELEE_GLOW_MAX then
		seconds = MELEE_GLOW_MAX
	end
	return seconds
end

-- ===== The half-suns: our own textures, clipped strictly to the element =====
-- Each side sits inside a clip frame whose height equals the target element's
-- height (MELEE READY text or melee bar). The holder is parented to `root`
-- rather than `meleeFrame`, so the glow stays visible when `meleeFrame` is
-- hidden in "MELEE READY" mode.

local function CreateSunHalf(holder, side)
	local clip = CreateFrame("Frame", nil, holder)
	if type(clip.SetClipsChildren) == "function" then
		clip:SetClipsChildren(true)
	end
	clip:Hide()
	local texture = clip:CreateTexture(nil, "ARTWORK")
	texture:Hide()
	if type(texture.SetBlendMode) == "function" then
		pcall(texture.SetBlendMode, texture, "ADD")
	end
	return { side = side, clip = clip, texture = texture, groups = {}, current = nil }
end

local function CreateSunGlow(root)
	if type(root.CreateTexture) ~= "function" then
		return nil
	end
	local holder = CreateFrame("Frame", nil, root)
	if type(holder.SetClipsChildren) == "function" then
		holder:SetClipsChildren(true)
	end
	if type(root.GetFrameLevel) == "function" and type(holder.SetFrameLevel) == "function" then
		holder:SetFrameLevel(root:GetFrameLevel() + MELEE_GLOW_FRAME_LEVEL)
	end
	holder:Hide()
	local left = CreateSunHalf(holder, "left")
	local right = CreateSunHalf(holder, "right")
	return {
		frame = holder,
		left = left,
		right = right,
		sides = { left, right },
		playing = false,
		size = 0,
	}
end

-- Built once per side and per style, then reused: no allocation per trigger,
-- none per frame. The lengths below are fractions of the duration; the real
-- seconds and scale origin are applied on each play.
local function BuildSunGroup(part, style)
	local group = part.texture:CreateAnimationGroup()
	local timeline = SunTimeline(style)
	local built = { group = group, side = part.side, alpha = {}, scale = {}, spin = nil }
	for index = 1, #timeline.alpha do
		local segment = timeline.alpha[index]
		local anim = group:CreateAnimation("Alpha")
		anim:SetFromAlpha(segment[1])
		anim:SetToAlpha(segment[2])
		anim:SetDuration(1)
		anim:SetStartDelay(0)
		built.alpha[index] = { anim = anim, start = segment[3], length = segment[4] }
	end
	for index = 1, #timeline.scale do
		local segment = timeline.scale[index]
		local anim = group:CreateAnimation("Scale")
		anim:SetScaleFrom(segment[1], segment[1])
		anim:SetScaleTo(segment[2], segment[2])
		anim:SetDuration(1)
		anim:SetStartDelay(0)
		built.scale[index] = { anim = anim, start = segment[3], length = segment[4] }
	end
	local spin = SUN_TEXTURES[style] and SUN_TEXTURES[style].spin or 0
	if spin ~= 0 then
		local anim = group:CreateAnimation("Rotation")
		-- Opposite signs: the two half-suns turn away from each other on screen.
		anim:SetDegrees(part.side == "left" and spin or -spin)
		if type(anim.SetOrigin) == "function" then
			pcall(anim.SetOrigin, anim, "CENTER", 0, 0)
		end
		anim:SetDuration(1)
		anim:SetStartDelay(0)
		built.spin = { anim = anim }
	end
	if type(group.SetLooping) == "function" then
		pcall(group.SetLooping, group, "NONE")
	end
	-- Defensive: the elapsed timer below is what normally hides them, but a
	-- finished group must never leave a texture on screen.
	if type(group.SetScript) == "function" then
		pcall(group.SetScript, group, "OnFinished", function()
			part.texture:Hide()
			part.clip:Hide()
			part.current = nil
		end)
	end
	part.groups[style] = built
	return built
end

local function ConfigureSunGroup(built, seconds, origin)
	for _, segment in ipairs(built.alpha) do
		segment.anim:SetDuration(segment.length * seconds)
		segment.anim:SetStartDelay(segment.start * seconds)
	end
	for _, segment in ipairs(built.scale) do
		segment.anim:SetDuration(segment.length * seconds)
		segment.anim:SetStartDelay(segment.start * seconds)
		if type(segment.anim.SetOrigin) == "function" then
			pcall(segment.anim.SetOrigin, segment.anim, origin, 0, 0)
		end
	end
	if built.spin then
		built.spin.anim:SetDuration(seconds)
		built.spin.anim:SetStartDelay(0)
	end
end

-- Configure one side's clip box and texture. `outward` means the half-sun
-- bulges away from the element (flanking MELEE READY); `inward` means it sits
-- inside the bar's left/right edge and blooms inward across the bar.
local function PlaceSunTexture(part, sunW, targetH, outward)
	local tex = part.texture
	local clip = part.clip
	local flatEdge
	if part.side == "left" then
		flatEdge = outward and "RIGHT" or "LEFT"
	else
		flatEdge = outward and "LEFT" or "RIGHT"
	end
	tex:ClearAllPoints()
	if flatEdge == "RIGHT" then
		tex:SetTexCoord(0, 0.5, 0, 1)
		tex:SetPoint("RIGHT", clip, "RIGHT", 0, 0)
	else
		tex:SetTexCoord(0.5, 1, 0, 1)
		tex:SetPoint("LEFT", clip, "LEFT", 0, 0)
	end
	tex:SetSize(sunW, targetH)
	part.origin = flatEdge
end

-- Sizes and anchors the glow strictly inside the main box and no taller than
-- the target element ("ready" = MELEE READY text height, "bar" = melee bar height).
local function LayoutSunGlow(self, target)
	local m = self and self.melee
	local sun = m and m.glow and m.glow.sun
	local frame = m and m.frame
	if not sun or not frame then
		return
	end
	local db = ns.db
	local holder = sun.frame

	if target == "ready" then
		local sfs = ns.PlainNumber(db and db.smallFontSize) or 10
		local readyFs = math.max(9, sfs + 1)
		local textH = readyFs
		local textW = math.ceil(readyFs * 7.2)
		local slot = db.meleeBar == "off" and self.meleeReadyText or self.meleeReadySlot
		if slot then
			if type(slot.GetStringHeight) == "function" then
				local ok, h = pcall(slot.GetStringHeight, slot)
				if ok and ns.PlainNumber(h) and h > 0 then
					textH = math.ceil(h)
				end
			end
			if type(slot.GetStringWidth) == "function" then
				local ok, w = pcall(slot.GetStringWidth, slot)
				if ok and ns.PlainNumber(w) and w > 0 then
					textW = math.ceil(w)
				end
			end
		end
		-- Never taller than the MELEE READY text, and never reaching the Auto Shot bar.
		local maxSlotH = math.max(8, (self.meleeH or 14) + 2)
		local targetH = math.max(8, math.min(textH, maxSlotH))
		local boxW = math.max(20, self.meleeLen or (db and db.width) or 220)
		if self.vertical then
			boxW = math.max(boxW, textW + targetH * 2 + 12)
		end
		holder:ClearAllPoints()
		holder:SetPoint("CENTER", slot, "CENTER", 0, 0)
		holder:SetSize(boxW, targetH)

		local pad = 4
		local availSide = math.floor((boxW - textW) / 2 - pad)
		local wantW = math.max(6, math.floor(targetH * 1.15 + 0.5))
		sun.size = targetH

		sun.left.clip:ClearAllPoints()
		sun.right.clip:ClearAllPoints()
		if availSide >= 4 then
			local sunW = math.min(availSide, wantW)
			local halfText = math.floor(textW / 2) + pad
			sun.left.clip:SetSize(sunW, targetH)
			sun.left.clip:SetPoint("RIGHT", holder, "CENTER", -halfText, 0)
			sun.right.clip:SetSize(sunW, targetH)
			sun.right.clip:SetPoint("LEFT", holder, "CENTER", halfText, 0)
			PlaceSunTexture(sun.left, sunW, targetH, true)
			PlaceSunTexture(sun.right, sunW, targetH, true)
		else
			-- Very narrow bar: keep the glow strictly inside the box edges.
			local sunW = math.max(4, math.min(math.floor(boxW / 3), wantW))
			sun.left.clip:SetSize(sunW, targetH)
			sun.left.clip:SetPoint("LEFT", holder, "LEFT", 0, 0)
			sun.right.clip:SetSize(sunW, targetH)
			sun.right.clip:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
			PlaceSunTexture(sun.left, sunW, targetH, false)
			PlaceSunTexture(sun.right, sunW, targetH, false)
		end
		return
	end

	-- Bar target ("swing", "range", "combat", "always"): strictly inside the melee bar.
	local barW = self.vertical and (self.meleeH or 14) or (self.meleeLen or (db and db.width) or 220)
	local barH = self.vertical and (self.meleeLen or (db and db.width) or 220) or (self.meleeH or 14)
	if type(frame.GetWidth) == "function" then
		local ok, value = pcall(frame.GetWidth, frame)
		if ok and ns.PlainNumber(value) and value > 0 then
			barW = value
		end
	end
	if type(frame.GetHeight) == "function" then
		local ok, value = pcall(frame.GetHeight, frame)
		if ok and ns.PlainNumber(value) and value > 0 then
			barH = value
		end
	end
	holder:ClearAllPoints()
	holder:SetAllPoints(frame)

	local targetH = self.vertical and math.min(barH, math.max(8, barW * 2)) or math.max(6, barH)
	local availSide = math.max(4, math.floor(barW / 2))
	local wantW = math.max(6, math.floor(targetH * 1.15 + 0.5))
	local sunW = math.min(availSide, wantW)
	sun.size = targetH

	sun.left.clip:ClearAllPoints()
	sun.left.clip:SetSize(sunW, targetH)
	sun.left.clip:SetPoint("LEFT", holder, "LEFT", 0, 0)
	sun.right.clip:ClearAllPoints()
	sun.right.clip:SetSize(sunW, targetH)
	sun.right.clip:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
	PlaceSunTexture(sun.left, sunW, targetH, false)
	PlaceSunTexture(sun.right, sunW, targetH, false)
end

local function StopSunGlow(m)
	local sun = m and m.glow and m.glow.sun
	if not sun or not sun.playing then
		return
	end
	sun.playing = false
	sun.frame:Hide()
	for index = 1, #sun.sides do
		local part = sun.sides[index]
		local built = part.current
		part.current = nil
		part.texture:Hide()
		part.clip:Hide()
		if built and type(built.group.Stop) == "function" then
			pcall(built.group.Stop, built.group)
		end
	end
end

local function PlaySunGlow(self, style, target)
	local m = self and self.melee
	local sun = m and m.glow and m.glow.sun
	if not sun then
		return false
	end
	local info = SUN_TEXTURES[style]
	if not info then
		return false
	end
	local seconds = MeleeGlowSeconds()
	local r, g, b = ns.Colour("meleeReady")
	LayoutSunGlow(self, target)
	sun.playing = true
	sun.frame:Show()
	for index = 1, #sun.sides do
		local part = sun.sides[index]
		local texture = part.texture
		if part.path ~= info.file then
			part.path = info.file
			texture:SetTexture(info.file)
		end
		if type(texture.SetVertexColor) == "function" then
			pcall(texture.SetVertexColor, texture, r, g, b, 1)
		end
		local built = part.groups[style] or BuildSunGroup(part, style)
		ConfigureSunGroup(built, seconds, part.origin or "CENTER")
		-- Restart, never stack: a stop leaves the region where the last frame
		-- put it, so the animated values go back by hand first.
		local ok = pcall(function()
			built.group:Stop()
			texture:SetAlpha(0.25)
			texture:SetScale(1)
			if type(texture.SetRotation) == "function" then
				pcall(texture.SetRotation, texture, 0)
			end
			part.clip:Show()
			texture:Show()
			built.group:Play()
		end)
		if not ok then
			-- Whatever played already must not stay on screen.
			StopSunGlow(m)
			return false
		end
		part.current = built
	end
	return true
end

-- ===== Ready-area styles: white/drawn on and around the MELEE READY words =====
-- The regions are created in BuildInstance before the real MELEE READY
-- FontString, on a lower OVERLAY sub-level, so the client always draws the
-- letter copies behind it: the gold text keeps its exact font and colour and
-- only what surrounds it changes. The animated styles use a small clip frame
-- anchored on the same words, so nothing can ever spill onto the Auto Shot bar.

local function CreateTextGlow(root)
	if type(root.CreateFontString) ~= "function" then
		return nil
	end
	local aura = root:CreateTexture(nil, "ARTWORK")
	aura:SetTexture(GLOW_TEXT_HALO)
	aura:SetAlpha(0)
	aura:Hide()
	if type(aura.SetBlendMode) == "function" then
		pcall(aura.SetBlendMode, aura, "ADD")
	end
	local copies = {}
	for index = 1, #GLOW_TEXT_OFFSETS do
		local copy = root:CreateFontString(nil, "OVERLAY")
		-- Bottom of the OVERLAY layer: even if the real text is re-parented or
		-- re-created later, the white copies stay strictly behind it.
		if type(copy.SetDrawLayer) == "function" then
			pcall(copy.SetDrawLayer, copy, "OVERLAY", -8)
		end
		copy:SetJustifyH("CENTER")
		copy:SetAlpha(0)
		copy:Hide()
		copies[index] = copy
	end

	-- One clip frame for every animated style, above the words but clipped to
	-- the ready area: the effect can never reach another bar.
	local fx = CreateFrame("Frame", nil, root)
	if type(fx.SetClipsChildren) == "function" then
		pcall(fx.SetClipsChildren, fx, true)
	end
	if type(root.GetFrameLevel) == "function" and type(fx.SetFrameLevel) == "function" then
		fx:SetFrameLevel(root:GetFrameLevel() + GLOW_FX_FRAME_LEVEL)
	end
	fx:Hide()

	local pool, particles, stars = {}, {}, {}
	for index = 1, #GLOW_FX_POOL do
		local entry = GLOW_FX_POOL[index]
		local texture = fx:CreateTexture(nil, "ARTWORK")
		texture:SetTexture(GLOW_DIR .. entry.file)
		if type(texture.SetBlendMode) == "function" then
			pcall(texture.SetBlendMode, texture, "ADD")
		end
		if type(texture.SetVertexColor) == "function" then
			pcall(texture.SetVertexColor, texture, entry.r, entry.g, entry.b, 1)
		end
		texture:SetAlpha(0)
		texture:Hide()
		local name = entry.name
		pool[name] = texture
		-- "particle2" -> particles[2], "star3" -> stars[3]: the two looping
		-- groups are read straight from arrays while the glow plays.
		if name:sub(1, 8) == "particle" then
			particles[tonumber(name:sub(9)) or 1] = texture
		elseif name:sub(1, 4) == "star" then
			stars[tonumber(name:sub(5)) or 1] = texture
		end
	end

	return {
		aura = aura,
		copies = copies,
		fx = fx,
		pool = pool,
		particles = particles,
		stars = stars,
		shown = nil,
		peak = 0,
		alpha = 0,
		w = 0,
		h = 0,
		areaW = 0,
		areaH = 0,
	}
end

-- The copies use the very same font and size as the real MELEE READY text (so
-- every glyph lands on its counterpart) but never its outline: the outline
-- would paint a black ring exactly where the white is meant to show.
local function ApplyGlowFont(fontString, size)
	local path = ns.FontPath(ns.db and ns.db.font)
	local ok, applied = pcall(fontString.SetFont, fontString, path, size, "")
	if not ok or applied == false then
		pcall(fontString.SetFont, fontString, ns.FALLBACK_FONT, size, "")
	end
	if type(fontString.SetWordWrap) == "function" then
		fontString:SetWordWrap(false)
	end
end

-- Sizes and anchors every style on the words themselves: the eight copies sit
-- exactly where the real text is (same font, same anchor, a couple of pixels
-- apart, past the text's own 1px outline), the halo is the text box plus that
-- outline width, and the clip frame is the ready area (text plus the same
-- 2 px allowance the half-suns get), never the bar or its parent.
local function LayoutTextGlow(self)
	local m = self and self.melee
	local text = m and m.glow and m.glow.text
	local frame = m and m.frame
	local slot = self and (ns.db.meleeBar == "off" and self.meleeReadyText or self.meleeReadySlot)
	if not text or not frame then
		return false
	end
	local size = math.max(9, (ns.PlainNumber(ns.db and ns.db.smallFontSize) or 10) + 1)
	local textW = math.ceil(size * 7.2)
	local textH = size
	if slot then
		if type(slot.GetStringWidth) == "function" then
			local ok, value = pcall(slot.GetStringWidth, slot)
			if ok and ns.PlainNumber(value) and value > 0 then
				textW = math.ceil(value)
			end
		end
		if type(slot.GetStringHeight) == "function" then
			local ok, value = pcall(slot.GetStringHeight, slot)
			if ok and ns.PlainNumber(value) and value > 0 then
				textH = math.ceil(value)
			end
		end
	end
	text.w, text.h = textW, textH
	local barW = math.max(20, self.meleeLen or (ns.db and ns.db.width) or 220)
	local maxH = math.max(8, (self.meleeH or 14) + 2)
	text.areaW = math.min(barW, textW + math.floor(textH * 4))
	text.areaH = math.min(maxH, textH + 2)

	local pad = GLOW_TEXT_LETTER_STEP
	-- Anchored on the MELEE READY FontString itself: the white always lands on
	-- the words, whatever the layout does with them.
	local anchor = slot or frame
	text.aura:ClearAllPoints()
	text.aura:SetPoint("CENTER", anchor, "CENTER", 0, 0)
	text.aura:SetSize(math.min(text.areaW, textW + pad * 6), text.areaH)
	text.fx:ClearAllPoints()
	text.fx:SetPoint("CENTER", anchor, "CENTER", 0, 0)
	text.fx:SetSize(text.areaW, text.areaH)
	for index = 1, #text.copies do
		local copy = text.copies[index]
		local step = GLOW_TEXT_OFFSETS[index]
		copy:ClearAllPoints()
		copy:SetPoint("CENTER", anchor, "CENTER", step[1] * GLOW_TEXT_LETTER_STEP, step[2] * GLOW_TEXT_LETTER_STEP)
		copy:SetJustifyH("CENTER")
		-- Font first, text second: the client throws on SetText without a font.
		ApplyGlowFont(copy, size)
		SetText(copy, GLOW_READY_TEXT)
		SetTextColour(copy, 1, 1, 1, 1)
	end
	return true
end

-- 0 at the start, full at 6% of the duration, then one smooth fade to zero.
local function TextGlowRamp(elapsed, seconds)
	if not seconds or seconds <= 0 then
		return 0
	end
	local t = elapsed / seconds
	if t <= 0 or t >= 1 then
		return 0
	end
	if t < GLOW_TEXT_PEAK_AT then
		return Smooth(t / GLOW_TEXT_PEAK_AT)
	end
	return Smooth((1 - t) / (1 - GLOW_TEXT_PEAK_AT))
end

local function EaseOut(t)
	local inv = 1 - t
	return 1 - inv * inv
end

local function Clamp01(value)
	if value < 0 then
		return 0
	elseif value > 1 then
		return 1
	end
	return value
end

local function Round(value)
	return math.floor(value + 0.5)
end

-- Thin wrappers with a memo so a still frame costs no API call at all.
local function FxAlpha(region, alpha)
	if alpha ~= alpha then
		alpha = 0
	end
	alpha = Clamp01(alpha)
	if region.hsfA == alpha then
		return
	end
	region.hsfA = alpha
	region:SetAlpha(alpha)
	if alpha > 0 then
		region:Show()
	else
		region:Hide()
	end
end

local function FxPlace(region, width, height, x, y)
	width = math.max(1, Round(width))
	height = math.max(1, Round(height))
	if region.hsfW ~= width or region.hsfH ~= height then
		region.hsfW, region.hsfH = width, height
		region:SetSize(width, height)
	end
	x = Round(x)
	y = Round(y)
	if region.hsfX ~= x or region.hsfY ~= y then
		region.hsfX, region.hsfY = x, y
		region:SetPoint("CENTER", region:GetParent(), "CENTER", x, y)
	end
end

-- ===== The six animated ready-area styles =====
-- Every style works on `u`, its own progress from 0 to 1 over the length of the
-- approved mockup (450 ms, 500 ms, ... at the 1 s setting). Sizes and offsets
-- are fractions of the ready area, so they scale with the bar and never grow
-- past the clip frame that bounds them.

-- Soul Burst: gold explosion from the words, diverging streaks with it.
local function DrawSoulBurst(text, u)
	local aw, ah = text.areaW, text.areaH
	local grow = 0.45 + 0.55 * EaseOut(u)
	local size = ah * grow
	FxPlace(text.pool.burst, aw * grow, size, 0, 0)
	FxAlpha(text.pool.burst, math.min(1, u / 0.1) * (1 - u) * 0.9)
	local streak = aw * grow
	FxPlace(text.pool.rays, streak, ah * grow, 0, 0)
	FxAlpha(text.pool.rays, math.min(1, u / 0.12) * (1 - u) * (1 - u) * 0.7)
end

-- Arcane Reveal: blue-white reflection sweeping the words left to right.
local function DrawArcaneReveal(text, u)
	local aw, ah = text.areaW, text.areaH
	local bandW = math.max(12, ah * 1.6)
	local span = aw * 0.5 + bandW
	FxPlace(text.pool.sweep, bandW, ah, -span + 2 * span * u, 0)
	local alpha = math.sin(math.pi * u)
	FxAlpha(text.pool.sweep, alpha * alpha * 0.95)
end

-- Impact: gold elliptical wave widening from the words, then gone.
local function DrawImpact(text, u)
	local aw, ah = text.areaW, text.areaH
	FxPlace(text.pool.wave, aw * (0.25 + 0.75 * u), ah * (0.35 + 0.65 * u), 0, 0)
	FxAlpha(text.pool.wave, math.min(1, u / 0.12) * (1 - u) * 0.95)
end

-- Twin Blades: two tapered streaks from the sides, centre flash at 34%.
local function DrawTwinBlades(text, u)
	local aw, ah = text.areaW, text.areaH
	local travel = (1 - EaseOut(u)) * aw * 0.35
	local bladeW = math.max(8, aw * 0.45)
	local bladeH = math.max(2, ah * 0.22)
	local alpha = math.min(1, u / 0.12) * (1 - u) * 0.95
	FxPlace(text.pool.bladeLeft, bladeW, bladeH, -travel, 0)
	FxAlpha(text.pool.bladeLeft, alpha)
	FxPlace(text.pool.bladeRight, bladeW, bladeH, travel, 0)
	FxAlpha(text.pool.bladeRight, alpha)
	local spike = math.max(0, 1 - math.abs(u - 0.34) / 0.2)
	local flash = ah * (0.7 + 0.3 * spike)
	FxPlace(text.pool.flash, flash, flash, 0, 0)
	FxAlpha(text.pool.flash, spike * spike * 0.8)
end

-- Ascension: gold particles rising from under the words.
local function DrawAscension(text, u)
	local aw, ah = text.areaW, text.areaH
	for index = 1, #text.particles do
		local v = (u - FX_PARTICLE_DELAY[index]) / 0.82
		local region = text.particles[index]
		if v <= 0 or v >= 1 then
			FxAlpha(region, 0)
		else
			local size = math.max(2, ah * (0.14 + 0.12 * v))
			FxPlace(region, size, size, FX_PARTICLE_X[index] * aw, -ah * 0.45 + v * ah * 1.0)
			FxAlpha(region, math.pow(math.sin(math.pi * v), 1.2) * 0.8)
		end
	end
end

-- Celestial: four-branch stars twinkling on the letters, one after another.
local function DrawCelestial(text, u)
	local aw, ah = text.areaW, text.areaH
	for index = 1, #text.stars do
		local v = (u - FX_STAR_DELAY[index]) / 0.42
		local region = text.stars[index]
		if v <= 0 or v >= 1 then
			FxAlpha(region, 0)
		else
			local twinkle = math.pow(math.sin(math.pi * v), 1.5)
			local size = math.max(3, ah * (0.5 + 0.3 * twinkle))
			FxPlace(region, size, size, FX_STAR_X[index] * aw, FX_STAR_Y[index] * ah)
			FxAlpha(region, twinkle * 0.95)
		end
	end
end

-- Style -> mockup length (as a fraction of meleeGlowDuration) and drawer.
local GLOW_FX_DRAW = {
	soulburst = { duration = 0.45, draw = DrawSoulBurst },
	arcanereveal = { duration = 0.5, draw = DrawArcaneReveal },
	impact = { duration = 0.3, draw = DrawImpact },
	twinblades = { duration = 0.4, draw = DrawTwinBlades },
	ascension = { duration = 0.7, draw = DrawAscension },
	celestial = { duration = 0.6, draw = DrawCelestial },
}

local function HideFx(text)
	for name, region in pairs(text.pool) do
		FxAlpha(region, 0)
		region.hsfX, region.hsfY = nil, nil
	end
	text.fx:Hide()
end

local function ApplyTextGlowAlpha(text, factor)
	local alpha = (text.peak or 0) * (factor or 0)
	if text.alpha == alpha then
		return
	end
	text.alpha = alpha
	if text.shown == "textaura" then
		text.aura:SetAlpha(alpha)
		return
	end
	for index = 1, #text.copies do
		text.copies[index]:SetAlpha(alpha)
	end
end

-- One entry point per frame, called only while a ready-area style runs.
local function UpdateTextGlow(text, elapsed, seconds)
	local fx = GLOW_FX_DRAW[text.shown]
	if not fx then
		ApplyTextGlowAlpha(text, TextGlowRamp(elapsed, seconds))
		return
	end
	local u = (elapsed / seconds) / fx.duration
	if u >= 1 then
		HideFx(text)
		return
	end
	fx.draw(text, u)
end

local function PlayTextGlow(self, style)
	local m = self and self.melee
	local text = m and m.glow and m.glow.text
	if not text or not IsTextStyle(style) or text.areaW <= 0 then
		return false
	end
	-- One effect at a time: everything from the previous run goes away first.
	text.aura:SetAlpha(0)
	text.aura:Hide()
	for index = 1, #text.copies do
		local copy = text.copies[index]
		copy:SetAlpha(0)
		copy:Hide()
	end
	HideFx(text)
	text.shown = style
	if GLOW_WORD_STYLES[style] then
		local halo = style == "textaura"
		text.peak = halo and GLOW_TEXT_AURA_ALPHA or GLOW_TEXT_LETTER_ALPHA
		text.alpha = nil
		text.aura:SetShown(halo)
		for index = 1, #text.copies do
			text.copies[index]:SetShown(not halo)
		end
		ApplyTextGlowAlpha(text, 0)
		return true
	end
	text.peak, text.alpha = 0, 0
	text.fx:Show()
	return true
end

local function StopTextGlow(m)
	local text = m and m.glow and m.glow.text
	if not text or not text.shown then
		return
	end
	text.shown = nil
	text.alpha = 0
	text.peak = 0
	text.aura:SetAlpha(0)
	text.aura:Hide()
	for index = 1, #text.copies do
		local copy = text.copies[index]
		copy:SetAlpha(0)
		copy:Hide()
	end
	HideFx(text)
end

local function StopMeleeGlow(m)
	local glow = m and m.glow
	if not glow then
		return
	end
	glow.running, glow.style, glow.target, glow.testing, glow.elapsed = false, nil, nil, false, 0
	StopSunGlow(m)
	StopTextGlow(m)
end

local function StartMeleeGlow(self, testing)
	local m = self and self.melee
	local glow = m and m.glow
	local frame = m and m.frame
	if not glow or not frame or not ns.UsesMeleeReadyText() or not ns.db.meleeBarGlow then
		return false
	end
	-- One effect at a time: a new trigger restarts cleanly instead of stacking.
	StopMeleeGlow(m)
	local style = MeleeGlowStyle()
	local drawn
	if IsTextStyle(style) then
		drawn = PlayTextGlow(self, style)
	else
		drawn = PlaySunGlow(self, style, "ready")
	end
	if not drawn then
		return false
	end
	glow.running = true
	glow.style = style
	glow.target = "ready"
	glow.testing = testing and true or false
	glow.elapsed = 0
	return true
end

local function UpdateMeleeGlow(m, dt)
	local glow = m and m.glow
	if not glow or not glow.running then
		return
	end
	local seconds = MeleeGlowSeconds()
	glow.elapsed = glow.elapsed + (dt or 0)
	local fx = GLOW_FX_DRAW[glow.style]
	if glow.elapsed >= seconds * (fx and fx.duration or 1) then
		StopMeleeGlow(m)
		return
	end
	-- Double pulse animates itself; the ready-area styles are driven from here,
	-- on resources created once at build: no allocation per frame.
	if glow.text and IsTextStyle(glow.style) then
		UpdateTextGlow(glow.text, glow.elapsed, seconds)
	end
end

-- BuildInstance(obj, parent, isPreview): every frame of one bar is created into
-- `obj`. The real bar keeps its named frames and every script (drag, OnUpdate,
-- saving); a preview instance is unnamed, has no OnUpdate and no mouse, and
-- never touches a saved position.
function BuildInstance(obj, parent, isPreview)
	local root = CreateFrame("Frame", (not isPreview) and "HunterSwingForeverBar" or nil, parent)
	obj.frame = root
	if not isPreview then
		root:SetFrameStrata("MEDIUM")
	end
	-- A preview keeps its parent's strata (the options window's DIALOG), so the
	-- picture is drawn inside the strip, never behind the window.
	root:SetSize(220, 47)
	if not isPreview then
		root:SetClampedToScreen(true)
		root:SetMovable(true)
		root:EnableMouse(false)
		root:RegisterForDrag("LeftButton")
		root:SetScript("OnDragStart", function(self)
			if obj.locked then
				return
			end
			self:StartMoving()
		end)
		root:SetScript("OnDragStop", function(self)
			self:StopMovingOrSizing()
			ns.SavePosition()
		end)
		root:SetScript("OnUpdate", function(_, elapsed)
			ns.BarOnUpdate(elapsed)
		end)
	end

	local timerPart = CreateFrame("Frame", nil, root)
	timerPart:SetAllPoints(root)
	timerPart:SetAlpha(0)
	timerPart:Hide()
	obj.parts.timer.frame = timerPart

	-- A preview never owns the detached (free) range badge: the badge lives
	-- inside the instance root, so the whole picture scales as one.
	local rangePart = CreateFrame("Frame", (not isPreview) and "HunterSwingForeverRange" or nil,
		isPreview and root or UIParent)
	if not isPreview then
		rangePart:SetFrameStrata("MEDIUM")
	end
	rangePart:SetSize(112, 20)
	if not isPreview then
		rangePart:SetClampedToScreen(true)
		rangePart:SetMovable(true)
		rangePart:EnableMouse(false)
		rangePart:RegisterForDrag("LeftButton")
		rangePart:SetScript("OnDragStart", function(self)
			if obj.locked or not (ns.db and ns.db.rangePosition == "free") then
				return
			end
			self:StartMoving()
		end)
		rangePart:SetScript("OnDragStop", function(self)
			self:StopMovingOrSizing()
			if ns.db and ns.db.rangePosition == "free" then
				ns.SaveRangePosition()
			end
		end)
	end
	rangePart:SetAlpha(0)
	rangePart:Hide()
	obj.parts.range.frame = rangePart

	local barShell = CreateFrame("Frame", nil, timerPart)
	obj.barShell = barShell

	local iconFrame = CreateFrame("Frame", nil, barShell)
	obj.iconFrame = iconFrame
	local iconBg = Solid(iconFrame, "BACKGROUND")
	iconBg:SetAllPoints(iconFrame)
	Tint(iconBg, 0.08, 0.09, 0.10, 0.95)
	obj.iconBg = iconBg

	local iconTex = iconFrame:CreateTexture(nil, "ARTWORK")
	iconTex:SetAllPoints(iconFrame)
	iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	obj.iconTex = iconTex

	local iconDivider = Solid(iconFrame, "OVERLAY")
	Tint(iconDivider, 0, 0, 0, 1)
	iconDivider:SetPoint("TOPRIGHT", iconFrame, "TOPRIGHT", 0, 0)
	iconDivider:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", 0, 0)
	iconDivider:SetWidth(1)
	obj.iconDivider = iconDivider

	local statusBar = CreateFrame("StatusBar", nil, barShell)
	statusBar:SetMinMaxValues(0, 1)
	statusBar:SetValue(0)
	obj.statusBar = statusBar

	local track = Solid(barShell, "BACKGROUND")
	track:SetPoint("TOPLEFT", statusBar, "TOPLEFT", 0, 0)
	track:SetPoint("BOTTOMRIGHT", statusBar, "BOTTOMRIGHT", 0, 0)
	obj.track = track

	local zone = Solid(barShell, "BACKGROUND", 1)
	obj.zone = zone

	local divider = Solid(statusBar, "OVERLAY")
	divider:SetAlpha(0.55)
	obj.divider = divider

	local sheen = Solid(statusBar, "OVERLAY")
	sheen:SetAlpha(0.10)
	obj.sheen = sheen

	local spark = statusBar:CreateTexture(nil, "OVERLAY", nil, 2)
	spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
	if type(spark.SetBlendMode) == "function" then
		spark:SetBlendMode("ADD")
	end
	spark:SetVertexColor(1, 1, 1, 0.9)
	obj.spark = spark

	local flash = Solid(statusBar, "OVERLAY", 3)
	if type(flash.SetBlendMode) == "function" then
		flash:SetBlendMode("ADD")
	end
	flash:SetAllPoints(statusBar)
	flash:SetAlpha(0)
	obj.flash = flash

	local textLayer = CreateFrame("Frame", nil, statusBar)
	textLayer:SetAllPoints(statusBar)
	if type(statusBar.GetFrameLevel) == "function" and type(textLayer.SetFrameLevel) == "function" then
		textLayer:SetFrameLevel(statusBar:GetFrameLevel() + 4)
	end
	obj.textLayer = textLayer

	obj.borders = CreateBorders(barShell)
	obj.iconBorders = CreateBorders(iconFrame)
	obj.trackBorders = CreateBorders(statusBar)

	local standBar = CreateFrame("StatusBar", nil, timerPart)
	standBar:SetMinMaxValues(0, 1)
	standBar:SetValue(0)
	obj.standBar = standBar

	local standTrack = Solid(standBar, "BACKGROUND")
	standTrack:SetPoint("TOPLEFT", standBar, "TOPLEFT", 0, 0)
	standTrack:SetPoint("BOTTOMRIGHT", standBar, "BOTTOMRIGHT", 0, 0)
	obj.standTrack = standTrack

	local standOutline = Solid(timerPart, "BACKGROUND", -1)
	obj.standOutline = standOutline

	local status = timerPart:CreateFontString(nil, "OVERLAY")
	status:SetJustifyH("LEFT")
	obj.statusText = status

	local countdown = timerPart:CreateFontString(nil, "OVERLAY")
	countdown:SetJustifyH("RIGHT")
	obj.countdownText = countdown

	local info = timerPart:CreateFontString(nil, "OVERLAY")
	info:SetJustifyH("LEFT")
	obj.infoText = info

	local meleeReady = root:CreateFontString(nil, "OVERLAY")
	meleeReady:SetJustifyH("CENTER")
	meleeReady:Hide()
	obj.meleeReadyText = meleeReady
	obj.meleeReady = { alpha = 0, target = 0, arrived = true, frame = meleeReady }

	local ammoIcon = timerPart:CreateTexture(nil, "OVERLAY")
	ammoIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	obj.ammoIcon = ammoIcon

	local ammoText = timerPart:CreateFontString(nil, "OVERLAY")
	ammoText:SetJustifyH("LEFT")
	obj.ammoText = ammoText

	local rangeBg = Solid(rangePart, "BACKGROUND")
	rangeBg:SetAllPoints(rangePart)
	obj.rangeBg = rangeBg

	local rangeGaugeDz = Solid(rangePart, "BACKGROUND", 1)
	Tint(rangeGaugeDz, 0.85, 0.24, 0.16, 0.28)
	rangeGaugeDz:Hide()
	obj.rangeGaugeDz = rangeGaugeDz

	local rangeGaugeFill = Solid(rangePart, "ARTWORK")
	rangeGaugeFill:SetPoint("TOPLEFT", rangePart, "TOPLEFT", 0, 0)
	rangeGaugeFill:SetPoint("BOTTOMLEFT", rangePart, "BOTTOMLEFT", 0, 0)
	rangeGaugeFill:SetWidth(1)
	rangeGaugeFill:Hide()
	obj.rangeGaugeFill = rangeGaugeFill

	local rangeSheen = Solid(rangePart, "ARTWORK", 2)
	rangeSheen:SetPoint("TOPLEFT", rangePart, "TOPLEFT", 0, 0)
	rangeSheen:SetPoint("TOPRIGHT", rangePart, "TOPRIGHT", 0, 0)
	rangeSheen:SetHeight(1)
	Tint(rangeSheen, 1, 1, 1, 0.20)
	obj.rangeSheen = rangeSheen

	local rangeBorders = CreateBorders(rangePart)
	obj.rangeBorders = rangeBorders

	local rangeTextLayer = CreateFrame("Frame", nil, rangePart)
	rangeTextLayer:SetAllPoints(rangePart)
	if type(rangePart.GetFrameLevel) == "function" and type(rangeTextLayer.SetFrameLevel) == "function" then
		rangeTextLayer:SetFrameLevel(rangePart:GetFrameLevel() + 3)
	end
	obj.rangeTextLayer = rangeTextLayer

	local rangeText = rangeTextLayer:CreateFontString(nil, "OVERLAY")
	rangeText:SetJustifyH("CENTER")
	obj.rangeText = rangeText

	local rangeSubText = rangeTextLayer:CreateFontString(nil, "OVERLAY")
	rangeSubText:SetJustifyH("RIGHT")
	rangeSubText:Hide()
	obj.rangeSubText = rangeSubText

	local rangeDot = rangeTextLayer:CreateTexture(nil, "OVERLAY")
	if type(rangeDot.SetColorTexture) == "function" then
		rangeDot:SetColorTexture(1, 1, 1, 1)
	else
		rangeDot:SetTexture("Interface\\Buttons\\WHITE8X8")
	end
	obj.rangeDot = rangeDot

	local sniperFrame = CreateFrame("Frame", nil, rangePart)
	if type(rangePart.GetFrameLevel) == "function" and type(sniperFrame.SetFrameLevel) == "function" then
		sniperFrame:SetFrameLevel(rangePart:GetFrameLevel() + 3)
	end
	sniperFrame:Hide()
	obj.sniperFrame = sniperFrame
	local sniperCells = {}
	for i = 1, 3 do
		local back = Solid(sniperFrame, "BACKGROUND")
		Tint(back, 0, 0, 0, 0.95)
		local fill = Solid(sniperFrame, "ARTWORK")
		fill:SetPoint("TOPLEFT", back, "TOPLEFT", 1, -1)
		fill:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT", -1, 1)
		sniperCells[i] = { back = back, fill = fill }
	end
	obj.sniperCells = sniperCells

	local melee = { part = { alpha = 0, target = 0, arrived = true } }
	obj.melee = melee

	local meleeFrame = CreateFrame("Frame", nil, root)
	melee.frame = meleeFrame
	melee.part.frame = meleeFrame
	meleeFrame:SetAlpha(0)
	meleeFrame:Hide()

	local meleeIconFrame = CreateFrame("Frame", nil, meleeFrame)
	melee.iconFrame = meleeIconFrame
	local meleeIconBg = Solid(meleeIconFrame, "BACKGROUND")
	meleeIconBg:SetAllPoints(meleeIconFrame)
	Tint(meleeIconBg, 0.08, 0.09, 0.10, 0.95)

	local meleeIconTex = meleeIconFrame:CreateTexture(nil, "ARTWORK")
	meleeIconTex:SetAllPoints(meleeIconFrame)
	meleeIconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	melee.iconTex = meleeIconTex

	local meleeDivider = Solid(meleeIconFrame, "OVERLAY")
	Tint(meleeDivider, 0, 0, 0, 1)
	melee.divider = meleeDivider

	local meleeStatusBar = CreateFrame("StatusBar", nil, meleeFrame)
	meleeStatusBar:SetMinMaxValues(0, 1)
	meleeStatusBar:SetValue(0)
	melee.statusBar = meleeStatusBar

	local meleeTrack = Solid(meleeFrame, "BACKGROUND")
	meleeTrack:SetPoint("TOPLEFT", meleeStatusBar, "TOPLEFT", 0, 0)
	meleeTrack:SetPoint("BOTTOMRIGHT", meleeStatusBar, "BOTTOMRIGHT", 0, 0)
	melee.track = meleeTrack

	local meleeOffHand = Solid(meleeStatusBar, "OVERLAY", 4)
	Tint(meleeOffHand, ns.Colour("offhand"))
	meleeOffHand:Hide()
	melee.offhand = meleeOffHand

	local meleeCountdown = meleeFrame:CreateFontString(nil, "OVERLAY")
	meleeCountdown:SetJustifyH("RIGHT")
	melee.countdown = meleeCountdown

	melee.borders = CreateBorders(meleeFrame)
	melee.iconBorders = CreateBorders(meleeIconFrame)
	melee.trackBorders = CreateBorders(meleeStatusBar)

	-- The half-sun glow is parented to `root` (not meleeFrame), so it stays
	-- visible when meleeFrame hides in "MELEE READY" mode. Never built on snapshots.
	melee.glow = { running = false, style = nil, target = nil, testing = false, elapsed = 0 }
	if not isPreview then
		melee.glow.sun = CreateSunGlow(root)
		-- Built before the MELEE READY FontString below, so the white copies of
		-- the word styles always draw behind the real text.
		melee.glow.text = CreateTextGlow(root)
	end

	-- Stacked "ready" mode: the text sits on the melee bar's slot, on its own
	-- frame, so it stays readable while the bar itself has faded out.
	local meleeSlot = root:CreateFontString(nil, "OVERLAY")
	meleeSlot:SetJustifyH("CENTER")
	meleeSlot:Hide()
	obj.meleeReadySlot = meleeSlot
	melee.readyPart = { alpha = 0, target = 0, arrived = true, frame = meleeSlot }
end

function ns.BuildBar()
	if bar.frame then
		return
	end
	BuildInstance(bar, UIParent, false)
	ns.ApplyPosition()
	ns.RefreshBarIcon()
	bar:SetLocked(true)
	bar:Layout()
end

function ns.ApplyPosition()
	local frame = bar.frame
	if not frame then
		return
	end
	frame:ClearAllPoints()
	local point = ns.db and ns.db.point
	if type(point) == "table" and type(point.point) == "string" and type(point.relativePoint) == "string" then
		frame:SetPoint(point.point, UIParent, point.relativePoint, tonumber(point.x) or 0, tonumber(point.y) or 0)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
	end
end

function ns.SavePosition()
	local frame = bar.frame
	if not frame then
		return
	end
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	if not point then
		return
	end
	ns.db.point = {
		point = point,
		relativePoint = relativePoint or point,
		x = x or 0,
		y = y or 0,
	}
	if not ns.demoActive and type(ns.SaveActiveProfile) == "function" then
		ns.SaveActiveProfile()
	elseif type(ns.OnOptionsSettingChanged) == "function" then
		ns.OnOptionsSettingChanged()
	end
end

function ns.SaveRangePosition()
	local frame = bar.parts.range.frame
	if not frame then
		return
	end
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	if not point then
		return
	end
	ns.db.rangePoint = {
		point = point,
		relativePoint = relativePoint or point,
		x = x or 0,
		y = y or 0,
	}
	if not ns.demoActive and type(ns.SaveActiveProfile) == "function" then
		ns.SaveActiveProfile()
	elseif type(ns.OnOptionsSettingChanged) == "function" then
		ns.OnOptionsSettingChanged()
	end
end

function BarMethods:SetLocked(locked)
	if self.isPreview then
		-- A snapshot never drags: it has no mouse and no saved position.
		return
	end
	self.locked = locked and true or false
	if self.frame then
		self.frame:EnableMouse(not self.locked)
		self.frame:SetMovable(true)
	end
	local rangeFrame = self.parts.range.frame
	if rangeFrame then
		local free = ns.db and ns.db.rangePosition == "free"
		rangeFrame:EnableMouse(not self.locked and free)
		rangeFrame:SetMovable(true)
	end
end

function BarMethods:ClearCache()
	self.fillR, self.fillG, self.fillB, self.fillA = nil, nil, nil, nil
	local list = { self.statusText, self.countdownText, self.infoText, self.ammoText, self.rangeText, self.rangeSubText }
	for _, fontString in pairs(list) do
		if fontString then
			fontString.hsfText = nil
			fontString.hsfR, fontString.hsfG, fontString.hsfB, fontString.hsfA = nil, nil, nil, nil
			fontString.hsfAlpha = nil
		end
	end
	self.shownStatus = nil
	self.shownCountdown = nil
	self.rangeAnchorKey = nil
	self.rangeWidth = nil
	self.sniperLit = nil
	self.infoWidth = nil
	self.zonePixels = nil
	if self.melee then
		self.melee.fillR, self.melee.fillG, self.melee.fillB, self.melee.fillA = nil, nil, nil, nil
		self.melee.countdown.hsfText = nil
		self.melee.countdown.hsfShown = nil
		self.melee.leftTenths = nil
		self.melee.ohLen = nil
	end
end

-- ===== Pinned previews: a second, independent instance of the same bar, drawn
-- once with a frozen state inside a small host of the Options window. It is
-- scaled down to fit the exact visual bounding box (Auto Shot bar + borders +
-- melee bar + range badge) and shifted so the visual centre lands on host CENTER.
local function FitPreview(self)
	local host = self.previewHost
	local root = self.frame
	if not host or not root then
		return
	end
	local hostW, hostH = 1, 1
	if type(host.GetWidth) == "function" then
		local ok, w = pcall(host.GetWidth, host)
		hostW = (ok and ns.PlainNumber(w)) or 1
	end
	if type(host.GetHeight) == "function" then
		local ok, h = pcall(host.GetHeight, host)
		hostH = (ok and ns.PlainNumber(h)) or 1
	end
	local minX = self.boundsMinX or 0
	local maxX = self.boundsMaxX or (self.stackW or 1)
	local minY = self.boundsMinY or -(self.stackH or 1)
	local maxY = self.boundsMaxY or 0
	local fullW = math.max(1, maxX - minX)
	local fullH = math.max(1, maxY - minY)
	local scale = math.min(1, (hostW - PREVIEW_MARGIN) / fullW, (hostH - PREVIEW_MARGIN) / fullH)
	if scale < 0.1 then
		scale = 0.1
	end
	self.previewScale = scale
	if type(root.SetScale) == "function" then
		root:SetScale(scale)
	end
	local rootCenterX = (self.frameW or fullW) / 2
	local rootCenterY = -(self.frameH or fullH) / 2
	local visCenterX = (minX + maxX) / 2
	local visCenterY = (minY + maxY) / 2
	local dx = rootCenterX - visCenterX
	local dy = rootCenterY - visCenterY
	root:ClearAllPoints()
	root:SetPoint("CENTER", host, "CENTER", dx, dy)
	root:Show()
end

local function LayoutSniperPips(self, style, boxH)
	local sf = self.sniperFrame
	local cells = self.sniperCells
	if not sf or not cells then
		return
	end
	local rangePart = self.parts.range.frame
	local stacked = style ~= "strip" and boxH >= 18
	local each = stacked and math.max(4, math.floor((boxH - 4) / 3)) or 6
	local gap = 2
	local run = each * 3 + gap * 2
	sf:ClearAllPoints()
	if style == "strip" then
		sf:SetPoint("RIGHT", rangePart, "RIGHT", -5, 0)
		sf:SetSize(run, each)
	elseif stacked then
		sf:SetPoint("LEFT", rangePart, "RIGHT", 3, 0)
		sf:SetSize(each, run)
	else
		sf:SetPoint("LEFT", rangePart, "RIGHT", 3, 0)
		sf:SetSize(run, each)
	end
	for i = 1, 3 do
		local c = cells[i]
		local off = (i - 1) * (each + gap)
		c.back:ClearAllPoints()
		if stacked then
			c.back:SetPoint("TOPLEFT", sf, "TOPLEFT", 0, -off)
		else
			c.back:SetPoint("TOPLEFT", sf, "TOPLEFT", off, 0)
		end
		c.back:SetSize(each, each)
	end
end

function BarMethods:Layout()
	local db = ns.db
	if not db or not self.frame then
		return
	end
	local root = self.frame
	local width = db.width
	local thickness = db.barHeight
	local fs = db.fontSize
	local sfs = db.smallFontSize
	local layout = db.layout or "standard"
	local isClean = layout == "clean"
	local vertical = layout == "vertical"
	local rangeStyle = db.rangeStyle or "text"
	local rangePos = db.rangePosition or "belowRight"
	local ammoOn = db.ammoDisplay ~= "off"
	-- Clean layout: the countdown and ammo text live inside the bar, so the chosen
	-- font sizes set the minimum thickness. Bigger text grows the bar, never the reverse.
	if isClean then
		if db.showCountdown then
			thickness = math.max(thickness, fs + 4)
		end
		if ammoOn then
			thickness = math.max(thickness, sfs + 5)
		end
	end
	local iconOn = (not vertical) and (db.barIcon ~= nil and db.barIcon ~= "off")
	local iconW = iconOn and thickness or 0

	local showStand = db.showStandBar and not isClean
	local showStatus = db.showStatus and not isClean
	local infoShown = (db.showSpeed or db.showShots) and not isClean
	local standH = math.max(3, math.floor(thickness * 0.4 + 0.5))
	local standExtra = showStand and (standH + 3) or 0
	local statusW = math.ceil(fs * 6)
	local countW = math.ceil(fs * 2.8)
	local ammoTextW = math.ceil(sfs * 3.8)
	local ammoW = sfs + 3 + ammoTextW
	local dotSize = math.max(4, math.floor(sfs * 0.5))
	local countSlot = db.showCountdown and (countW + 8) or 0
	local ammoSlot = ammoOn and (ammoW + 8) or 0
	local rangeBelow = db.rangeEnabled and rangeStyle == "text" and (rangePos == "belowRight" or rangePos == "belowLeft")

	local style = db.borderStyle or "fine"
	if not BORDER_WIDTH[style] then
		style = "fine"
	end
	local gap = BorderGap(style)
	local gapExtra = gap - GAP
	local borderOn = (style ~= "fine") or (db.showBorder and true or false)
	local blockGap = (style == "blocks" and iconOn) and BLOCK_GAP or 0
	local meleeOn = db.meleeBar == "stack"
	local meleeH = ns.PlainNumber(db.meleeBarHeight) or 14
	if meleeH < MELEE_MIN_HEIGHT then
		meleeH = MELEE_MIN_HEIGHT
	elseif meleeH > MELEE_MAX_HEIGHT then
		meleeH = MELEE_MAX_HEIGHT
	end
	-- The melee countdown uses its own size, so the bar grows to hug it.
	local meleeTimerSize = math.max(8, (ns.PlainNumber(fs) or 12) - 2)
	if db.meleeBarCountdown then
		meleeH = math.max(meleeH, meleeTimerSize + 4)
	end
	self.meleeH = meleeH
	self.meleeTimerSize = meleeTimerSize
	self.borderStyle = style

	self.isClean = isClean
	self.rangeStyle = rangeStyle
	self.rangePos = rangePos
	self.standH = standH
	self.standExtra = standExtra
	self.dotSize = dotSize
	self.ammoTextW = ammoTextW
	self.statusW = statusW
	self.countW = countW
	self.ammoW = ammoW
	self.vertical = vertical
	self.layout = layout
	self.rangeBelow = rangeBelow
	self.fillR, self.fillG, self.fillB, self.fillA = nil, nil, nil, nil

	local barShell = self.barShell
	local iconFrame = self.iconFrame
	local statusBar = self.statusBar
	local standBar = self.standBar
	local bottomH = (infoShown or rangeBelow) and (sfs + gap) or 0

	local barX, barY, barLength, barThick
	local frameWidth, frameHeight
	local textW = math.max(statusW, math.ceil(sfs * 11))

	if vertical then
		barX, barY = 0, 0
		barLength, barThick = width, thickness
		frameWidth = thickness + 6 + standExtra + textW
		frameHeight = width
		if meleeOn then
			self.meleeX = frameWidth + gap
			frameWidth = frameWidth + gap + meleeH
		end
	elseif isClean then
		barX, barY = 0, 0
		barLength, barThick = math.max(20, width - iconW - blockGap), thickness
		frameWidth = width
		frameHeight = thickness
	else
		barLength, barThick = math.max(20, width - iconW - blockGap), thickness
		frameWidth = width
		local topH
		local left, right, rowH
		if layout == "row" then
			left = showStatus and (statusW + 6) or 0
			right = (db.showCountdown and (countW + 6) or 0) + (ammoOn and (ammoW + 6) or 0)
			rowH = math.max(thickness, fs + 2)
			frameWidth = left + width + right
			barX = left
			barY = -math.floor((rowH - thickness) / 2)
			frameHeight = rowH + standExtra + bottomH
		else
			topH = ((showStatus or db.showCountdown or ammoOn) and (math.max(fs, sfs) + gap)) or 0
			barX = 0
			barY = -topH
			frameHeight = topH + thickness + standExtra + bottomH
		end
	end

	self.barLength = barLength
	self.barThick = barThick
	self.barX = barX
	self.barY = barY
	self.frameW = frameWidth
	self.frameH = frameHeight
	self.shellW = vertical and thickness or width
	self.shellH = vertical and width or thickness
	self.gap = gap
	self.gapExtra = gapExtra
	self.borderOn = borderOn
	self.iconW = iconW
	self.textW = textW
	root:SetSize(frameWidth, frameHeight)
	root:SetAlpha((db.opacity or 100) / 100)

	barShell:ClearAllPoints()
	barShell:SetPoint("TOPLEFT", root, "TOPLEFT", barX, barY)
	if vertical then
		barShell:SetSize(thickness, width)
	else
		barShell:SetSize(width, thickness)
	end

	iconFrame:ClearAllPoints()
	if iconOn then
		iconFrame:SetPoint("TOPLEFT", barShell, "TOPLEFT", 0, 0)
		iconFrame:SetSize(iconW, thickness)
		iconFrame:Show()
		ns.RefreshBarIcon(self)
	else
		iconFrame:Hide()
	end

	statusBar:ClearAllPoints()
	if vertical then
		statusBar:SetPoint("TOPLEFT", barShell, "TOPLEFT", 0, 0)
		statusBar:SetSize(thickness, width)
		statusBar:SetOrientation("VERTICAL")
	else
		statusBar:SetPoint("TOPLEFT", barShell, "TOPLEFT", iconW + blockGap, 0)
		statusBar:SetSize(barLength, thickness)
		statusBar:SetOrientation("HORIZONTAL")
	end
	if type(statusBar.SetStatusBarTexture) == "function" then
		pcall(statusBar.SetStatusBarTexture, statusBar, db.texture)
	end
	self.fillR, self.fillG, self.fillB, self.fillA = nil, nil, nil, nil

	self.track:ClearAllPoints()
	self.track:SetPoint("TOPLEFT", statusBar, "TOPLEFT", 0, 0)
	self.track:SetPoint("BOTTOMRIGHT", statusBar, "BOTTOMRIGHT", 0, 0)
	Tint(self.track, ns.Colour("track"))

	self.zone:ClearAllPoints()
	self.divider:ClearAllPoints()
	if vertical then
		self.zone:SetPoint("TOPLEFT", statusBar, "TOPLEFT", 0, 0)
		self.zone:SetPoint("TOPRIGHT", statusBar, "TOPRIGHT", 0, 0)
		self.divider:SetPoint("TOPLEFT", self.zone, "BOTTOMLEFT", 0, 0)
		self.divider:SetPoint("TOPRIGHT", self.zone, "BOTTOMRIGHT", 0, 0)
		self.divider:SetHeight(1)
		self.sheen:ClearAllPoints()
		self.sheen:SetPoint("TOPLEFT", statusBar, "TOPLEFT", 0, 0)
		self.sheen:SetPoint("BOTTOMLEFT", statusBar, "BOTTOMLEFT", 0, 0)
		self.sheen:SetWidth(1)
		self.spark:SetSize(thickness * 2.4, math.max(6, thickness * 1.2))
		if type(self.spark.SetRotation) == "function" then
			self.spark:SetRotation(math.pi / 2)
		end
	else
		self.zone:SetPoint("TOPRIGHT", statusBar, "TOPRIGHT", 0, 0)
		self.zone:SetPoint("BOTTOMRIGHT", statusBar, "BOTTOMRIGHT", 0, 0)
		self.divider:SetPoint("TOPLEFT", self.zone, "TOPLEFT", 0, 0)
		self.divider:SetPoint("BOTTOMLEFT", self.zone, "BOTTOMLEFT", 0, 0)
		self.divider:SetWidth(1)
		self.sheen:ClearAllPoints()
		self.sheen:SetPoint("TOPLEFT", statusBar, "TOPLEFT", 0, 0)
		self.sheen:SetPoint("TOPRIGHT", statusBar, "TOPRIGHT", 0, 0)
		self.sheen:SetHeight(1)
		self.spark:SetSize(math.max(6, thickness * 0.9), thickness * 1.9)
		if type(self.spark.SetRotation) == "function" then
			self.spark:SetRotation(0)
		end
	end
	Tint(self.zone, ns.Colour("zone"))
	self.zone:SetAlpha(1)

	standBar:ClearAllPoints()
	self.standTrack:ClearAllPoints()
	self.standTrack:SetPoint("TOPLEFT", standBar, "TOPLEFT", 0, 0)
	self.standTrack:SetPoint("BOTTOMRIGHT", standBar, "BOTTOMRIGHT", 0, 0)
	Tint(self.standTrack, ns.Colour("track"))
	if type(standBar.SetStatusBarTexture) == "function" then
		pcall(standBar.SetStatusBarTexture, standBar, db.texture)
	end
	self.standOutline:ClearAllPoints()
	self.standOutline:SetPoint("TOPLEFT", standBar, "TOPLEFT", -1, 1)
	self.standOutline:SetPoint("BOTTOMRIGHT", standBar, "BOTTOMRIGHT", 1, -1)
	Tint(self.standOutline, 0, 0, 0, 1)
	if vertical then
		standBar:SetPoint("TOPLEFT", barShell, "TOPRIGHT", 3, 0)
		standBar:SetSize(standH, width)
		standBar:SetOrientation("VERTICAL")
	else
		standBar:SetPoint("TOPLEFT", barShell, "BOTTOMLEFT", 0, -3)
		standBar:SetSize(width, standH)
		standBar:SetOrientation("HORIZONTAL")
	end
	standBar:SetShown(showStand)
	self.standOutline:SetShown(showStand)

	StyleBorders(self.borders, barShell, style, borderOn)
	StyleBorders(self.iconBorders, iconFrame, style, style == "blocks" and iconOn)
	StyleBorders(self.trackBorders, statusBar, style, style == "blocks")
	LayoutDivider(self.iconDivider, iconFrame, (style == "outline" or style == "shadow") and BorderWidth(style) or 1, iconOn and style ~= "blocks")

	self.spark:SetShown(db.showSpark and true or false)

	local cleanTimerSize = math.max(9, fs)
	local cleanAmmoSize = math.max(8, sfs)
	local wingMainFs = math.max(8, sfs - 1)
	local wingSubFs = math.max(7, sfs - 2)
	ApplyFont(self.statusText, fs)
	ApplyFont(self.countdownText, isClean and cleanTimerSize or fs, isClean)
	ApplyFont(self.infoText, sfs)
	ApplyFont(self.ammoText, isClean and cleanAmmoSize or sfs, isClean)
	ApplyFont(self.rangeText, rangeStyle == "wing" and wingMainFs or math.max(9, sfs + 1), rangeStyle ~= "text")
	ApplyFont(self.rangeSubText, rangeStyle == "wing" and wingSubFs or math.max(8, sfs), true)
	SetTextColour(self.infoText, MUTED[1], MUTED[2], MUTED[3], MUTED[4])

	local timerPart = self.parts.timer.frame
	local textLayer = self.textLayer
	local status, countdown, info, ammoIcon, ammoText = self.statusText, self.countdownText, self.infoText, self.ammoIcon, self.ammoText
	local textParent = isClean and textLayer or timerPart
	if type(countdown.SetParent) == "function" then
		countdown:SetParent(textParent)
		ammoText:SetParent(textParent)
		ammoIcon:SetParent(textParent)
	end
	status:ClearAllPoints()
	countdown:ClearAllPoints()
	info:ClearAllPoints()
	ammoIcon:ClearAllPoints()
	ammoText:ClearAllPoints()

	if isClean then
		status:Hide()
		info:Hide()
		local iconSize = math.max(8, math.min(cleanAmmoSize, thickness - 6))
		ammoIcon:SetSize(iconSize, iconSize)
		ammoIcon:SetPoint("LEFT", statusBar, "LEFT", 5, 0)
		ammoText:SetPoint("LEFT", ammoIcon, "RIGHT", 3, 0)
		ammoText:SetWidth(math.max(60, ammoTextW + 24))
		ammoText:SetJustifyH("LEFT")
		countdown:SetPoint("RIGHT", statusBar, "RIGHT", -5, 0)
		countdown:SetWidth(math.max(48, countW + 20))
		countdown:SetJustifyH("RIGHT")
		if not db.showCountdown then
			countdown:Hide()
			countdown.hsfShown = false
		end
		self.rangeRowY = nil
	elseif vertical then
		ammoIcon:SetSize(sfs, sfs)
		local x = thickness + 6 + standExtra
		local rowY = 0
		if showStatus then
			status:SetPoint("TOPLEFT", root, "TOPLEFT", x, rowY)
			status:SetWidth(textW)
			status:SetJustifyH("LEFT")
			rowY = rowY - (fs + 3)
		end
		if db.showCountdown then
			countdown:SetPoint("TOPLEFT", root, "TOPLEFT", x, rowY)
			countdown:SetWidth(textW)
			countdown:SetJustifyH("LEFT")
			rowY = rowY - (fs + 3)
		end
		if ammoOn then
			ammoIcon:SetPoint("TOPLEFT", root, "TOPLEFT", x, rowY)
			ammoText:SetPoint("LEFT", ammoIcon, "RIGHT", 3, 0)
			ammoText:SetWidth(ammoTextW)
			ammoText:SetJustifyH("LEFT")
			rowY = rowY - (sfs + 3)
		end
		info:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", x, 0)
		info:SetWidth(textW)
		info:SetJustifyH("LEFT")
		self.rangeRowY = rowY + 3
	elseif layout == "row" then
		ammoIcon:SetSize(sfs, sfs)
		status:SetPoint("RIGHT", barShell, "LEFT", -6, 0)
		status:SetWidth(statusW)
		status:SetJustifyH("RIGHT")
		countdown:SetPoint("LEFT", barShell, "RIGHT", 6, 0)
		countdown:SetWidth(countW)
		countdown:SetJustifyH("LEFT")
		local ammoOffset = 6 + (db.showCountdown and (countW + 6) or 0)
		ammoIcon:SetPoint("LEFT", barShell, "RIGHT", ammoOffset, 0)
		ammoText:SetPoint("LEFT", ammoIcon, "RIGHT", 3, 0)
		ammoText:SetWidth(ammoTextW)
		ammoText:SetJustifyH("LEFT")
		info:SetPoint("TOPLEFT", barShell, "BOTTOMLEFT", 0, -(gap + standExtra))
		info:SetWidth(width)
		info:SetJustifyH("LEFT")
		if rangePos == "belowLeft" then
			info:ClearAllPoints()
			info:SetPoint("TOPRIGHT", barShell, "BOTTOMRIGHT", 0, -(gap + standExtra))
			info:SetJustifyH("RIGHT")
		end
		self.rangeRowY = nil
	else
		ammoIcon:SetSize(sfs, sfs)
		status:SetPoint("BOTTOMLEFT", barShell, "TOPLEFT", 0, gap)
		status:SetWidth(math.max(1, width - countSlot - ammoSlot))
		status:SetJustifyH("LEFT")
		countdown:SetPoint("BOTTOMRIGHT", barShell, "TOPRIGHT", 0, gap)
		countdown:SetWidth(math.max(38, countW + 8))
		countdown:SetJustifyH("RIGHT")
		ammoIcon:SetPoint("BOTTOMLEFT", barShell, "TOPRIGHT", -(countSlot + ammoW), gap)
		ammoText:SetPoint("LEFT", ammoIcon, "RIGHT", 3, 0)
		ammoText:SetWidth(math.max(42, ammoTextW + 8))
		ammoText:SetJustifyH("LEFT")
		info:SetPoint("TOPLEFT", barShell, "BOTTOMLEFT", 0, -(gap + standExtra))
		info:SetWidth(width)
		info:SetJustifyH("LEFT")
		if rangePos == "belowLeft" then
			info:ClearAllPoints()
			info:SetPoint("TOPRIGHT", barShell, "BOTTOMRIGHT", 0, -(gap + standExtra))
			info:SetJustifyH("RIGHT")
		end
		self.rangeRowY = nil
	end

	local meleeReady = self.meleeReadyText
	if meleeReady then
		meleeReady:ClearAllPoints()
		if vertical then
			meleeReady:SetPoint("TOP", root, "BOTTOM", 0, -3)
		else
			meleeReady:SetPoint("TOP", barShell, "BOTTOM", 0, -(gap + standExtra))
		end
		meleeReady:SetJustifyH("CENTER")
		ApplyFont(meleeReady, math.max(9, (ns.PlainNumber(sfs) or 10) + 1), true)
		-- the text goes after ApplyFont: SetText on a font-less FontString errors in the client
		meleeReady:SetText("MELEE READY")
		SetTextColour(meleeReady, ns.Colour("meleeReady"))
	end

	local readySlot = self.meleeReadySlot
	if readySlot and self.melee and self.melee.frame then
		readySlot:SetParent(root)
		readySlot:ClearAllPoints()
		readySlot:SetPoint("CENTER", self.melee.frame, "CENTER", 0, 0)
		readySlot:SetJustifyH("CENTER")
		ApplyFont(readySlot, math.max(9, (ns.PlainNumber(sfs) or 10) + 1), true)
		-- font first, text second: the client throws on SetText without a font
		SetText(readySlot, "MELEE READY")
		SetTextColour(readySlot, ns.Colour("meleeReady"))
	end

	local rangePart = self.parts.range.frame
	local rangeBg = self.rangeBg
	local rangeSheen = self.rangeSheen
	local rangeGaugeDz = self.rangeGaugeDz
	local rangeGaugeFill = self.rangeGaugeFill
	local rangeText = self.rangeText
	local rangeSubText = self.rangeSubText
	local dot = self.rangeDot
	dot:SetSize(dotSize, dotSize)

	local isBox = rangeStyle ~= "text"
	rangeBg:SetShown(isBox)
	rangeSheen:SetShown(isBox and rangeStyle ~= "gauge")
	rangeGaugeDz:SetShown(rangeStyle == "gauge")
	rangeGaugeFill:SetShown(rangeStyle == "gauge")
	dot:SetShown(not isBox)
	StyleBorders(self.rangeBorders, rangePart, style, isBox)

	local wingTwoLine = (db.rangeDistance ~= "yards" and db.rangeDistance ~= "off")
	local boxW, boxH
	if rangeStyle == "pill" then
		boxW = math.min(width, math.max(108, math.ceil(sfs * 11)))
		boxH = math.max(19, sfs + 10)
	elseif rangeStyle == "strip" then
		boxW = width
		boxH = math.max(17, sfs + 7)
	elseif rangeStyle == "wing" then
		boxW = math.max(62, math.ceil(wingMainFs * 7.2))
		boxH = wingTwoLine and math.max(thickness, wingMainFs + wingSubFs + 9) or math.max(thickness, wingMainFs + 8)
	elseif rangeStyle == "gauge" then
		boxW = math.min(width, 160)
		boxH = math.max(19, sfs + 9)
		rangeGaugeDz:ClearAllPoints()
		rangeGaugeDz:SetPoint("TOPLEFT", rangePart, "TOPLEFT", math.floor(boxW * 0.12), 0)
		rangeGaugeDz:SetPoint("BOTTOMLEFT", rangePart, "BOTTOMLEFT", math.floor(boxW * 0.12), 0)
		rangeGaugeDz:SetWidth(math.max(4, math.floor(boxW * 0.08)))
	else
		boxW = 1
		boxH = sfs
	end
	self.rangeBoxW = boxW
	self.rangeBoxH = boxH
	rangePart:SetSize(boxW, boxH)
	rangePart:SetAlpha((db.opacity or 100) / 100)

	rangeText:ClearAllPoints()
	rangeSubText:ClearAllPoints()
	if rangeStyle == "pill" or rangeStyle == "gauge" then
		rangeText:SetPoint("CENTER", rangePart, "CENTER", 0, 0)
		rangeText:SetJustifyH("CENTER")
		rangeSubText:Hide()
	elseif rangeStyle == "strip" then
		rangeText:SetPoint("LEFT", rangePart, "LEFT", 6, 0)
		rangeText:SetJustifyH("LEFT")
		rangeSubText:SetPoint("RIGHT", rangePart, "RIGHT", -6, 0)
		rangeSubText:SetJustifyH("RIGHT")
		rangeSubText:Show()
	elseif rangeStyle == "wing" then
		if wingTwoLine then
			rangeText:SetPoint("TOP", rangePart, "TOP", 0, -2)
			rangeText:SetJustifyH("CENTER")
			rangeSubText:SetPoint("BOTTOM", rangePart, "BOTTOM", 0, 2)
			rangeSubText:SetJustifyH("CENTER")
			rangeSubText:Show()
		else
			rangeText:SetPoint("CENTER", rangePart, "CENTER", 0, 0)
			rangeText:SetJustifyH("CENTER")
			rangeSubText:Hide()
		end
	else
		rangeSubText:Hide()
	end

	LayoutSniperPips(self, rangeStyle, boxH)

	rangePart:ClearAllPoints()
	self.rangeSide = "right"
	self.rangePush = 6
	if rangePos == "free" then
		local rp = db.rangePoint
		if self.isPreview then
			-- A snapshot has no dragged badge of its own: it goes back next to
			-- the bar, inside the instance, so the whole picture scales as one.
			rangePart:SetPoint("BOTTOM", root, "TOP", 0, 7 + gapExtra)
		elseif type(rp) == "table" and type(rp.point) == "string" and type(rp.relativePoint) == "string" then
			rangePart:SetPoint(rp.point, UIParent, rp.relativePoint, tonumber(rp.x) or 0, tonumber(rp.y) or 0)
		else
			rangePart:SetPoint("BOTTOM", root, "TOP", 0, 7 + gapExtra)
		end
	elseif vertical and rangeStyle == "text" then
		rangePart:SetPoint("TOPLEFT", root, "TOPLEFT", thickness + 6 + standExtra, self.rangeRowY)
		self.rangeSide = "left"
	elseif rangePos == "above" then
		rangePart:SetPoint("BOTTOM", root, "TOP", 0, 7 + gapExtra)
	elseif rangePos == "below" then
		rangePart:SetPoint("TOP", root, "BOTTOM", 0, -(6 + gapExtra))
	elseif rangePos == "left" then
		local push = (layout == "row" and not isClean) and (6 + (showStatus and (statusW + 6) or 0)) or 6
		self.rangePush = push
		rangePart:SetPoint("RIGHT", barShell, "LEFT", -push - gapExtra, 0)
	elseif rangePos == "right" then
		local push = (layout == "row" and not isClean) and (6 + (db.showCountdown and (countW + 6) or 0) + (ammoOn and (ammoW + 6) or 0)) or 6
		self.rangePush = push
		rangePart:SetPoint("LEFT", barShell, "RIGHT", push + gapExtra, 0)
		self.rangeSide = "left"
	elseif rangePos == "belowLeft" then
		rangePart:SetPoint("TOPLEFT", barShell, "BOTTOMLEFT", 0, -(gap + standExtra))
		self.rangeSide = "left"
	else
		rangePart:SetPoint("TOPRIGHT", barShell, "BOTTOMRIGHT", 0, -(gap + standExtra))
	end

	local belowStack = standExtra + bottomH
	if isBox and (rangePos == "belowLeft" or rangePos == "belowRight") and (gap + boxH) > bottomH then
		belowStack = standExtra + gap + boxH
	end
	self:LayoutMelee(gap, gapExtra, -barY, belowStack)
	self:ComputePreviewBounds()
	if self.isPreview and self.previewHost then
		FitPreview(self)
	end

	self:SetLocked(self.locked)
	self.reserved = self.reserved or 0
	self.lastInfoWidth = nil
	self:ClearCache()
end

-- Exact visual bounding box in root-local coordinates (root TOPLEFT = (0, 0),
-- Y increases upward). Used by FitPreview so asymmetric elements (Side wing,
-- range above, melee below, hard shadows) always centre cleanly inside the host.
function BarMethods:ComputePreviewBounds()
	local db = ns.db
	if not db then
		return
	end
	local frameWidth = self.frameW or 220
	local frameHeight = self.frameH or 18
	local barX = self.barX or 0
	local barY = self.barY or 0
	local shellW = self.shellW or frameWidth
	local shellH = self.shellH or frameHeight
	local style = self.borderStyle or "fine"
	local borderOn = self.borderOn and true or false
	local bw = borderOn and BorderWidth(style) or 0
	local shadow = (borderOn and style == "shadow") and ShadowOffset() or 0
	local padL, padT = bw, bw
	local padR, padB = math.max(bw, shadow), math.max(bw, shadow)

	local minX, maxX = 0, frameWidth
	local minY, maxY = -frameHeight, 0
	local function Expand(x1, x2, y1, y2)
		if x1 < minX then minX = x1 end
		if x2 > maxX then maxX = x2 end
		if y1 < minY then minY = y1 end
		if y2 > maxY then maxY = y2 end
	end

	Expand(barX - padL, barX + shellW + padR, barY - shellH - padB, barY + padT)

	local gap = self.gap or GAP
	local gapExtra = self.gapExtra or 0
	local rangeStyle = self.rangeStyle or "text"
	local rangePos = self.rangePos or "belowRight"
	local isBox = rangeStyle ~= "text"
	local showRange = db.rangeEnabled and (not self.isPreview or self.frozenBand ~= nil)
	if showRange then
		local sfs = ns.PlainNumber(db.smallFontSize) or 10
		local rW = isBox and (self.rangeWidth or self.rangeBoxW or 60) or math.ceil(sfs * 7)
		local rH = self.rangeBoxH or sfs
		local rBw = isBox and BorderWidth(style) or 0
		local rShadow = (isBox and style == "shadow") and ShadowOffset() or 0
		local rPadL, rPadT = rBw, rBw
		local rPadR, rPadB = math.max(rBw, rShadow), math.max(rBw, rShadow)
		local rx1, rx2, ry1, ry2
		if rangePos == "free" or rangePos == "above" then
			local cx = frameWidth / 2
			rx1, rx2 = cx - rW / 2, cx + rW / 2
			ry1, ry2 = 7 + gapExtra, 7 + gapExtra + rH
		elseif rangePos == "below" then
			local cx = frameWidth / 2
			rx1, rx2 = cx - rW / 2, cx + rW / 2
			ry1, ry2 = -frameHeight - (6 + gapExtra) - rH, -frameHeight - (6 + gapExtra)
		elseif rangePos == "left" then
			local push = self.rangePush or 6
			rx2 = barX - push - gapExtra
			rx1 = rx2 - rW
			local cy = barY - shellH / 2
			ry1, ry2 = cy - rH / 2, cy + rH / 2
		elseif rangePos == "right" then
			local push = self.rangePush or 6
			rx1 = barX + shellW + push + gapExtra
			rx2 = rx1 + rW
			local cy = barY - shellH / 2
			ry1, ry2 = cy - rH / 2, cy + rH / 2
		elseif rangePos == "belowLeft" then
			rx1, rx2 = barX, barX + rW
			ry2 = barY - shellH - (gap + (self.standExtra or 0))
			ry1 = ry2 - rH
		else
			rx2 = barX + shellW
			rx1 = rx2 - rW
			ry2 = barY - shellH - (gap + (self.standExtra or 0))
			ry1 = ry2 - rH
		end
		Expand(rx1 - rPadL, rx2 + rPadR, ry1 - rPadB, ry2 + rPadT)
	end

	if db.meleeBar == "stack" then
		local mh = self.meleeH or 14
		local meleeLen = self.meleeLen or (ns.PlainNumber(db.width) or 220)
		local mx1, mx2, my1, my2
		if self.vertical then
			mx1 = self.meleeX or 0
			mx2 = mx1 + mh
			my1, my2 = -meleeLen, 0
		else
			if self.meleeCentered then
				local cx = barX + shellW / 2
				mx1, mx2 = cx - meleeLen / 2, cx + meleeLen / 2
			else
				mx1, mx2 = barX, barX + meleeLen
			end
			local meleeY = self.meleeY or -(gap + (self.standExtra or 0))
			if db.meleeBarPosition == "above" then
				my1 = barY + meleeY
				my2 = my1 + mh
			else
				my2 = barY - shellH + meleeY
				my1 = my2 - mh
			end
		end
		Expand(mx1 - padL, mx2 + padR, my1 - padB, my2 + padT)
	elseif self.isPreview and self.frozen == "ready" then
		local sfs = ns.PlainNumber(db.smallFontSize) or 10
		local readyFs = math.max(9, sfs + 1)
		local readyW = math.ceil(readyFs * 7.5)
		local cx = self.vertical and (frameWidth / 2) or (barX + shellW / 2)
		local ry2 = self.vertical and (-frameHeight - 3) or (barY - shellH - (gap + (self.standExtra or 0)))
		Expand(cx - readyW / 2, cx + readyW / 2, ry2 - (readyFs + 4), ry2)
	end

	self.boundsMinX, self.boundsMaxX = minX, maxX
	self.boundsMinY, self.boundsMaxY = minY, maxY
	self.stackW = math.max(1, maxX - minX)
	self.stackH = math.max(1, maxY - minY)
end

function BarMethods:LayoutMelee(gap, gapExtra, aboveInner, belowStack)
	local db = ns.db
	local m = self.melee
	if not m or not db then
		return
	end
	local frame = m.frame
	local iconFrame = m.iconFrame
	local statusBar = m.statusBar
	local countdown = m.countdown
	local style = self.borderStyle or "fine"
	if not BORDER_WIDTH[style] then
		style = "fine"
	end
	local borderOn = (style ~= "fine") or (db.showBorder and true or false)

	if db.meleeBar ~= "stack" then
		m.part.alpha, m.part.target, m.part.arrived, m.part.cap = 0, 0, true, nil
		m.ohShown, m.ohLen, m.ohVertical = nil, nil, nil
		m.countdown.hsfText, m.countdown.hsfShown = nil, nil
		m.swingLive, m.demoAt, m.demoInReady = false, nil, nil
		StopMeleeGlow(m)
		if m.readyPart then
			m.readyPart.alpha, m.readyPart.target, m.readyPart.arrived = 0, 0, true
			m.readyPart.frame:SetAlpha(0)
			m.readyPart.frame:Hide()
		end
		self.meleeLen = nil
		LayoutTextGlow(self)
		self.meleeY = nil
		self.meleeCentered = nil
		frame:SetAlpha(0)
		frame:Hide()
		return
	end

	local mh = self.meleeH or 14
	local timerSize = self.meleeTimerSize or math.max(8, (ns.PlainNumber(db.fontSize) or 12) - 2)
	local iconOn = db.meleeBarIcon and true or false
	local blockGap = (style == "blocks" and iconOn) and BLOCK_GAP or 0
	local iconW = iconOn and mh or 0
	local vertical = self.vertical
	local autoWidth = math.max(20, ns.PlainNumber(db.width) or 220)
	local wantWidth = ns.PlainNumber(db.meleeBarWidth) or 0
	local length
	if wantWidth > 0 then
		length = math.max(40, math.min(600, wantWidth))
	else
		length = autoWidth
	end
	self.meleeLen = length
	local centered = length ~= autoWidth
	self.meleeCentered = centered
	local trackLen, trackH = math.max(10, length - iconW - blockGap), mh

	frame:ClearAllPoints()
	iconFrame:ClearAllPoints()
	statusBar:ClearAllPoints()
	countdown:ClearAllPoints()

	if vertical then
		self.meleeY = 0
		frame:SetPoint("TOPLEFT", self.frame, "TOPLEFT", self.meleeX or 0, 0)
		frame:SetSize(mh, length)
		iconFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		iconFrame:SetSize(mh, mh)
		trackH = math.max(10, length - iconW - blockGap)
		statusBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(iconW + blockGap))
		statusBar:SetSize(mh, trackH)
		statusBar:SetOrientation("VERTICAL")
		countdown:SetPoint("TOP", frame, "BOTTOM", 0, -3)
		countdown:SetWidth(math.max(mh, math.ceil(timerSize * 3.5)))
		countdown:SetJustifyH("CENTER")
	else
		trackLen = math.max(10, length - iconW - blockGap)
		local above = db.meleeBarPosition == "above"
		local rangeH = self.rangeBoxH or 0
		local rangeAbove = self.rangePos == "above" or (self.isPreview and self.rangePos == "free")
		local y
		if above then
			y = aboveInner + gap
			if db.rangeEnabled and rangeAbove then
				y = aboveInner + 7 + gapExtra + rangeH + gap
			end
		else
			y = -(gap + belowStack)
			if db.rangeEnabled and self.rangePos == "below" then
				y = -(belowStack + 6 + gapExtra + rangeH + gap)
			end
		end
		self.meleeY = y
		if centered then
			-- Different length than the Auto Shot bar: keep it centred on that bar.
			if above then
				frame:SetPoint("BOTTOM", self.barShell, "TOP", 0, y)
			else
				frame:SetPoint("TOP", self.barShell, "BOTTOM", 0, y)
			end
		elseif above then
			frame:SetPoint("BOTTOMLEFT", self.barShell, "TOPLEFT", 0, y)
		else
			frame:SetPoint("TOPLEFT", self.barShell, "BOTTOMLEFT", 0, y)
		end
		frame:SetSize(length, mh)
		iconFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		iconFrame:SetSize(mh, mh)
		statusBar:SetPoint("TOPLEFT", frame, "TOPLEFT", iconW + blockGap, 0)
		statusBar:SetSize(trackLen, mh)
		statusBar:SetOrientation("HORIZONTAL")
		countdown:SetPoint("RIGHT", frame, "RIGHT", -4, 0)
		countdown:SetWidth(math.max(46, math.ceil(timerSize * 4.2)))
		countdown:SetJustifyH("RIGHT")
	end

	iconFrame:SetShown(iconOn)
	m.trackLen, m.trackH = trackLen, trackH
	m.ohVertical, m.ohLen = nil, nil
	LayoutDivider(m.divider, iconFrame, (style == "outline" or style == "shadow") and BorderWidth(style) or 1, iconOn and style ~= "blocks")

	m.track:ClearAllPoints()
	m.track:SetPoint("TOPLEFT", statusBar, "TOPLEFT", 0, 0)
	m.track:SetPoint("BOTTOMRIGHT", statusBar, "BOTTOMRIGHT", 0, 0)
	Tint(m.track, ns.Colour("track"))
	Tint(m.offhand, ns.Colour("offhand"))
	if type(statusBar.SetStatusBarTexture) == "function" then
		pcall(statusBar.SetStatusBarTexture, statusBar, db.texture)
	end
	m.fillR, m.fillG, m.fillB, m.fillA = nil, nil, nil, nil

	StyleBorders(m.borders, frame, style, borderOn)
	StyleBorders(m.iconBorders, iconFrame, style, style == "blocks" and iconOn)
	StyleBorders(m.trackBorders, statusBar, style, style == "blocks")

	-- A layout or style change stops a running glow: the next trigger restarts it
	-- cleanly, with the new size and the new offsets.
	StopMeleeGlow(m)
	if ns.UsesMeleeReadyText() then
		LayoutTextGlow(self)
	end

	ApplyFont(countdown, timerSize)
	countdown.hsfText, countdown.hsfShown = nil, nil
	m.leftTenths, m.countdownText = nil, nil
	-- Layout may land mid-fade: keep the cap (idle/dim) the last frame reached.
	frame:SetAlpha((m.part.alpha or 0) * (m.part.cap or 1))
	frame:Show()
end

local function CountdownText(left, decimals)
	if not left then
		return nil
	end
	if decimals and decimals >= 2 then
		return string.format("%.2f", math.floor(left * 100 + 0.5) / 100)
	end
	return string.format("%.1f", math.floor(left * 10 + 0.5) / 10)
end

local function AutoState(now, demo)
	local db = ns.db
	local phase = ns.Phase(now, demo)
	if not phase then
		return nil
	end
	local moveColour = Colour("move")
	local standColour = Colour("stand")

	local state = {
		mode = "auto",
		demo = demo,
		phase = phase.phase,
		value = phase.fill,
		zoneFraction = phase.stand / phase.cycle,
		cycle = phase.cycle,
		need = phase.need,
		pulse = false,
	}
	local colour = phase.phase == "move" and moveColour or standColour
	state.r, state.g, state.b, state.a = colour[1], colour[2], colour[3], colour[4]

	if demo then
		state.status = phase.phase == "move" and "MOVE" or "STAND STILL"
		state.countdown = CountdownText(phase.left, 1)
		state.standProgress = phase.phase == "stand"
			and ((phase.elapsed - phase.moveUntil) / math.max(phase.stand, 0.001))
			or 1
		state.standColour = phase.phase == "move" and moveColour or standColour
		state.blinkStand = false
		return state
	end

	local shotTime, standStart, standLeft, progress, retryWait, grace = ns.StandStill(now, phase.cycle, phase.need)
	state.shotTime, state.standStart, state.standLeft, state.standProgress = shotTime, standStart, standLeft, progress
	state.moving = ns.move.moving and not grace
	state.known = ns.move.known
	state.held = ns.range.held

	if phase.phase == "move" then
		state.status = "MOVE"
		state.countdown = CountdownText(phase.left, 1)
	elseif phase.phase == "stand" then
		state.status = "STAND STILL"
		state.countdown = CountdownText((retryWait and standLeft) or phase.left, 1)
	else
		if state.held == "close" then
			state.status = "TOO CLOSE"
			state.pulse = true
			state.heldUp = true
		elseif state.held == "far" then
			state.status = "OUT OF RANGE"
			state.pulse = true
			state.heldUp = true
		elseif state.known and state.moving then
			state.status = "STOP"
			state.pulse = true
		elseif state.known then
			state.status = "STAND STILL"
			if standLeft and standLeft > 0 then
				state.countdown = CountdownText(standLeft, 2)
			else
				state.pulse = true
			end
		else
			state.status = "STAND STILL"
			state.pulse = true
		end
	end

	if phase.phase == "late" then
		if state.heldUp then
			state.standProgress = 1
			state.standColour = standColour
			state.blinkStand = false
		elseif state.moving then
			state.standProgress = 0
			state.standColour = standColour
			state.blinkStand = false
		elseif state.known then
			if shotTime and standLeft and standLeft > 0 then
				state.standProgress = progress or 0
				state.standColour = standColour
				state.blinkStand = false
			else
				state.standProgress = 1
				state.standColour = standColour
				state.blinkStand = true
			end
		else
			state.standProgress = 0
			state.standColour = standColour
			state.blinkStand = false
		end
	elseif phase.phase == "move" then
		state.standProgress = 1
		if state.known and state.moving then
			state.standColour = { GREY[1], GREY[2], GREY[3], GREY[4] }
		else
			state.standColour = moveColour
		end
		state.blinkStand = false
	else
		state.standProgress = progress or 0
		state.standColour = standColour
		state.blinkStand = false
	end

	return state
end

local function MeleeState(now)
	local db = ns.db
	local timing = ns.timing
	local cycle = timing.meleeSpeed or 2
	local elapsed = now - (timing.lastMelee or now)
	if elapsed < 0 then
		elapsed = 0
	end
	local left = math.max(0, cycle - elapsed)
	local colour = Colour("melee")
	return {
		mode = "melee",
		phase = "melee",
		value = math.min(1, elapsed / cycle),
		zoneFraction = 0,
		cycle = cycle,
		status = "MELEE",
		countdown = CountdownText(left, 1),
		r = colour[1],
		g = colour[2],
		b = colour[3],
		a = colour[4],
		pulse = false,
		standProgress = 0,
		standColour = Colour("stand"),
		blinkStand = false,
	}
end

local function TooCloseState()
	local standColour = Colour("stand")
	local speed = ns.timing.speed
	local need = ns.Need()
	return {
		mode = "tooClose",
		phase = "tooClose",
		value = 0,
		zoneFraction = speed and (math.min(need, speed) / speed) or 0,
		status = "TOO CLOSE",
		countdown = nil,
		r = standColour[1],
		g = standColour[2],
		b = standColour[3],
		a = standColour[4],
		pulse = false,
		standProgress = 0,
		standColour = standColour,
		blinkStand = false,
	}
end

function BarMethods:ResolveMode(now, demo)
	if demo then
		return "auto"
	end
	local db = ns.db
	if ns.MeleeActive(now) then
		return "melee"
	end
	if not self.isClean and db.showMelee and ns.range.held == "close" and ns.InCombat() and not ns.timing.autoRepeat then
		return "tooClose"
	end
	return "auto"
end

function BarMethods:ComputeState(mode, now, demo)
	if mode == "melee" then
		return MeleeState(now)
	elseif mode == "tooClose" then
		return TooCloseState()
	end
	return AutoState(now, demo)
end

-- SetGradient wants colour objects on the modern client, plain tables on older
-- ones: build the object when the API exists, keep the table otherwise.
local function ColourArg(r, g, b, a)
	if type(CreateColor) == "function" then
		local ok, colour = pcall(CreateColor, r, g, b, a)
		if ok and colour then
			return colour
		end
	end
	return { r, g, b, a }
end

function BarMethods:SetFill(r, g, b, a)
	local statusBar = self.statusBar
	local db = ns.db
	a = a or 1
	if self.fillR == r and self.fillG == g and self.fillB == b and self.fillA == a then
		return
	end
	self.fillR, self.fillG, self.fillB, self.fillA = r, g, b, a

	if type(statusBar.SetStatusBarColor) == "function" then
		pcall(statusBar.SetStatusBarColor, statusBar, r, g, b, a)
	end
	if type(statusBar.SetGradient) == "function" then
		local orientation = self.vertical and "VERTICAL" or "HORIZONTAL"
		if db.gradient then
			local dark = ColourArg(r * 0.72, g * 0.72, b * 0.72, a)
			local light = ColourArg(r, g, b, a)
			if pcall(statusBar.SetGradient, statusBar, orientation, dark, light) then
				return
			end
		else
			pcall(statusBar.SetGradient, statusBar, orientation, ColourArg(r, g, b, a), ColourArg(r, g, b, a))
		end
	end
end

function BarMethods:UpdateZone(fraction)
	local length = self.barLength or 0
	local thick = self.barThick or 0
	local pixels = length * (fraction or 0)
	local show = pixels >= 0.5 and (fraction or 0) > 0
	local zonePixels = math.floor(pixels * 100 + 0.5)
	if self.zoneShow ~= show or self.zonePixels ~= zonePixels then
		self.zoneShow = show
		self.zonePixels = zonePixels
		if show and self.vertical then
			self.zone:SetWidth(thick)
			self.zone:SetHeight(pixels)
		elseif show then
			self.zone:SetHeight(thick)
			self.zone:SetWidth(pixels)
		end
		self.zone:SetShown(show)
		self.divider:SetShown(show)
	end
	Tint(self.zone, ns.Colour("zone"))
end

function BarMethods:UpdateSpark(value, pulse, now)
	local db = ns.db
	if not db.showSpark then
		if self.sparkShown ~= false then
			self.sparkShown = false
			self.spark:Hide()
		end
		return
	end
	local alpha = pulse and (0.45 + 0.45 * math.sin(now * 9)) or 0.9
	self.spark:SetAlpha(alpha)
	self.spark:ClearAllPoints()
	local offset = (self.barLength or 0) * (value or 0)
	if self.vertical then
		self.spark:SetPoint("CENTER", self.statusBar, "BOTTOM", 0, offset)
	else
		self.spark:SetPoint("CENTER", self.statusBar, "LEFT", offset, 0)
	end
	if self.sparkShown ~= true then
		self.sparkShown = true
		self.spark:Show()
	end
end

function BarMethods:UpdateFlash(dt)
	local db = ns.db
	if not db.showFlash then
		self.flashAlpha = 0
	elseif self.flashAlpha and self.flashAlpha > 0 then
		self.flashAlpha = math.max(0, self.flashAlpha - 2.2 * (dt or 0))
	end
	self.flash:SetAlpha(self.flashAlpha or 0)
end

function ns.RequestFlash(alpha)
	bar.flashAlpha = math.max(bar.flashAlpha or 0, alpha or 0)
end

function BarMethods:ApplyView(view, now, dt)
	local db = ns.db
	local status = self.statusText
	local countdown = self.countdownText

	self.statusBar:SetValue(math.max(0, math.min(1, view.value or 0)))
	self:SetFill(view.r or 1, view.g or 1, view.b or 1, view.a or 1)
	self:UpdateZone(view.zoneFraction)

	self.drawValue = view.value
	self.drawR, self.drawG, self.drawB = view.r, view.g, view.b

	if not self.isClean and db.showStatus and view.status then
		SetText(status, view.status)
		SetTextColour(status, view.r or 1, view.g or 1, view.b or 1, 1)
		SetTextAlpha(status, view.statusAlpha or 1)
		if status.hsfShown ~= true then
			status.hsfShown = true
			status:Show()
		end
		self.shownStatus = view.status
	else
		if status.hsfShown ~= false then
			status.hsfShown = false
			status:Hide()
		end
		self.shownStatus = nil
	end

	if db.showCountdown and view.countdown then
		SetText(countdown, view.countdown)
		local r, g, b, a = ns.Colour("text")
		SetTextColour(countdown, r, g, b, a)
		SetTextAlpha(countdown, view.countdownAlpha or 1)
		if countdown.hsfShown ~= true then
			countdown.hsfShown = true
			countdown:Show()
		end
		self.shownCountdown = view.countdown
	else
		if countdown.hsfShown ~= false then
			countdown.hsfShown = false
			countdown:Hide()
		end
		self.shownCountdown = nil
	end

	self:UpdateStandBar(view, now)
	self:UpdateSpark(view.value, view.pulse, now)
	self:UpdateFlash(dt)
end

function BarMethods:UpdateStandBar(view, now)
	local db = ns.db
	local standBar = self.standBar
	if self.isClean or not db.showStandBar then
		if self.standShown ~= false then
			self.standShown = false
			standBar:Hide()
			self.standOutline:Hide()
		end
		return
	end
	if self.standShown ~= true then
		self.standShown = true
		standBar:Show()
		self.standOutline:Show()
	end

	standBar:SetValue(math.max(0, math.min(1, view.standProgress or 0)))
	local colour = view.standColour or Colour("stand")
	if type(standBar.SetStatusBarColor) == "function" then
		standBar:SetStatusBarColor(colour[1], colour[2], colour[3], colour[4] or 1)
	end
	if view.blinkStand then
		standBar:SetAlpha(0.35 + 0.65 * (0.5 + 0.5 * math.cos(now * 10)))
	else
		standBar:SetAlpha(1)
	end
end

function BarMethods:TransitionState(state, dt)
	local trans = self.trans
	trans.t = trans.t + (dt or 0) / 0.2
	local b = math.min(1, trans.t)
	local s = Smooth(b)
	local value = trans.value + ((state.value or 0) - trans.value) * s
	local zone = trans.zone + ((state.zoneFraction or 0) - trans.zone) * s
	local r = trans.r + ((state.r or 1) - trans.r) * s
	local g = trans.g + ((state.g or 1) - trans.g) * s
	local bcol = trans.b + ((state.b or 1) - trans.b) * s
	local a = trans.a + ((state.a or 1) - trans.a) * s

	local view = {
		value = value,
		zoneFraction = zone,
		r = r,
		g = g,
		b = bcol,
		a = a,
		pulse = state.pulse,
		standProgress = state.standProgress,
		standColour = state.standColour,
		blinkStand = state.blinkStand,
		status = state.status,
		countdown = state.countdown,
		statusAlpha = 1,
		countdownAlpha = 1,
	}

	local sameLabel = trans.oldStatus and state.status and trans.oldStatus == state.status
	if not sameLabel then
		local alpha = math.abs(1 - 2 * b)
		if b >= 0.5 then
			view.status = state.status
		else
			view.status = trans.oldStatus
		end
		view.statusAlpha = alpha
	end
	local sameCountdown = trans.oldCountdown == state.countdown
	if not sameCountdown then
		local alpha = math.abs(1 - 2 * b)
		if b >= 0.5 then
			view.countdown = state.countdown
		else
			view.countdown = trans.oldCountdown
		end
		view.countdownAlpha = alpha
	end

	if b >= 1 then
		self.trans = nil
		view.status = state.status
		view.countdown = state.countdown
		view.statusAlpha = 1
		view.countdownAlpha = 1
		self:ClearCache()
	end
	return view
end

function BarMethods:BeginTransition(state)
	self.trans = {
		t = 0,
		value = self.drawValue or 0,
		r = self.drawR or 1,
		g = self.drawG or 1,
		b = self.drawB or 1,
		a = 1,
		zone = self.drawZone or 0,
		oldStatus = self.shownStatus,
		oldCountdown = self.shownCountdown,
	}
end

local infoMode, infoDemo, infoShowSpeed, infoShowShots, infoMeleeSpeed, infoSpeed, infoShots, infoCycle
local infoValue

local function InfoText(mode, demo)
	local db = ns.db
	local melee = mode == "melee"
	local showSpeed = db.showSpeed and true or false
	local showShots = (not melee and db.showShots) and true or false
	local meleeSpeed = ns.timing.meleeSpeed
	local speed = ns.timing.speed
	local cycle = ns.T.DEMO_CYCLE
	local shots
	if showShots then
		shots = demo and 4 or ns.ShotsToKill()
	end

	if infoMode ~= mode
		or infoDemo ~= demo
		or infoShowSpeed ~= showSpeed
		or infoShowShots ~= showShots
		or infoMeleeSpeed ~= meleeSpeed
		or infoSpeed ~= speed
		or infoShots ~= shots
		or infoCycle ~= cycle then
		infoMode, infoDemo, infoShowSpeed, infoShowShots = mode, demo, showSpeed, showShots
		infoMeleeSpeed, infoSpeed, infoShots, infoCycle = meleeSpeed, speed, shots, cycle
		local text
		if melee then
			if showSpeed then
				text = string.format("%.2fs melee", meleeSpeed or 2)
			else
				text = ""
			end
		else
			local parts = {}
			if showSpeed then
				if demo then
					parts[#parts + 1] = string.format("%.2fs", cycle)
				elseif speed then
					parts[#parts + 1] = string.format("%.2fs", speed)
				end
			end
			if showShots and shots then
				parts[#parts + 1] = (shots == 1) and "~1 shot" or string.format("~%d shots", shots)
			end
			text = table.concat(parts, "   ")
		end
		infoValue = text
	end
	return infoValue
end

function BarMethods:UpdateInfo(mode, demo)
	if self.isClean then
		self.infoText:Hide()
		return
	end
	local db = ns.db
	local text = InfoText(mode, demo)
	local info = self.infoText
	local sfs = db.smallFontSize
	local reserved = 0

	if self.rangeBelow and self.parts.range.visible and (db.showSpeed or db.showShots) then
		local rangeText = self.rangeText
		local width = 0
		if type(rangeText.GetStringWidth) == "function" then
			local ok, value = pcall(rangeText.GetStringWidth, rangeText)
			width = (ok and tonumber(value)) or 0
		end
		reserved = width + (self.dotSize or 5) + 4
		self.reserved = self.reserved or 0
		if reserved > self.reserved then
			self.reserved = reserved
		elseif reserved < self.reserved - sfs * 2 then
			self.reserved = reserved
		end
		reserved = self.reserved
	end

	local fullWidth = (self.layout == "vertical") and (self.textW or 0) or (self.barLength or 0)
	local width = fullWidth - reserved
	local hide = false
	if reserved > 0 and width < sfs * 2 then
		hide = true
	end
	width = math.max(1, width)
	if self.infoWidth ~= width then
		self.infoWidth = width
		info:SetWidth(width)
	end
	SetText(info, text)
	SetTextAlpha(info, hide and 0 or 1)
	if hide then
		info:Hide()
	else
		info:Show()
	end
end

function BarMethods:UpdateAmmoSlot(demo, barMode)
	local db = ns.db
	local mode = db.ammoDisplay
	if mode == "off" or (not demo and barMode == "melee") then
		self.ammoIcon:Hide()
		self.ammoText:Hide()
		return
	end

	local coloured
	local icon
	if demo then
		if mode == "count" then
			coloured = "|cff40d8601200|r"
		else
			-- A snapshot shows a fixed 87 %, the demo bar keeps its 60 %.
			coloured = self.isPreview and "|cffa6d96a87%|r" or "|cffa6d96a60%|r"
		end
	else
		local ammo = ns.ammo
		coloured = self.isClean and (ammo.shortText or ammo.text) or ammo.text
		icon = ammo.icon
	end

	if icon then
		if self.ammoIcon.hsfTex ~= icon then
			self.ammoIcon.hsfTex = icon
			self.ammoIcon:SetTexture(icon)
		end
		self.ammoIcon:Show()
	else
		self.ammoIcon:Hide()
	end
	if self.isClean then
		local key = icon and "icon" or "plain"
		if self.cleanAmmoKey ~= key then
			self.cleanAmmoKey = key
			self.ammoText:ClearAllPoints()
			if icon then
				self.ammoText:SetPoint("LEFT", self.ammoIcon, "RIGHT", 3, 0)
			else
				self.ammoText:SetPoint("LEFT", self.statusBar, "LEFT", 5, 0)
			end
		end
	end
	SetText(self.ammoText, coloured)
	if coloured then
		self.ammoText:Show()
	else
		self.ammoText:Hide()
	end
end

local function FormatBandCopy(band, meta, distance, mode, showLabel)
	local isYardBand = band == "Y10" or band == "Y15" or band == "Y20" or band == "Y25" or band == "Y30" or band == "Y35"
	local yd = distance or meta.yd
	if mode == "yards" then
		return yd or meta.label, nil
	end
	if not showLabel then
		return yd or meta.short, nil
	end
	if mode == "off" or isYardBand then
		if isYardBand and mode == "estimate" and yd then
			return yd, nil
		end
		return meta.label, nil
	end
	return meta.label, yd
end

function BarMethods:UpdateSniperPips(now, demo, band)
	local sf = self.sniperFrame
	local cells = self.sniperCells
	local db = ns.db
	if not sf or not cells or not db then
		return
	end
	if not db.rangeSniperPips or self.rangeStyle == "text" or self.isPreview then
		-- A snapshot cannot show a live charge count: no pips in the previews.
		if self.sniperLit ~= -1 then
			self.sniperLit = -1
			sf:Hide()
		end
		return
	end
	local uses = ns.SniperUses and ns.SniperUses(now) or 0
	if demo and band == "SNIPER" and uses == 0 then
		uses = 2
	end
	if uses <= 0 then
		if self.sniperLit ~= 0 then
			self.sniperLit = 0
			sf:Hide()
			if self.rangeStyle == "strip" then
				self.rangeSubText:ClearAllPoints()
				self.rangeSubText:SetPoint("RIGHT", self.parts.range.frame, "RIGHT", -6, 0)
			end
		end
		return
	end
	if self.sniperLit ~= uses then
		self.sniperLit = uses
		for i = 1, 3 do
			local lit = (4 - i) <= uses
			Tint(cells[i].fill, SNIPER_GOLD[1], SNIPER_GOLD[2], SNIPER_GOLD[3], lit and 1 or 0.18)
		end
		if self.rangeStyle == "strip" then
			self.rangeSubText:ClearAllPoints()
			self.rangeSubText:SetPoint("RIGHT", sf, "LEFT", -5, 0)
		end
		sf:Show()
	end
end

function BarMethods:UpdateRangePart(now, demo, timerAlpha, dt)
	local db = ns.db
	local part = self.parts.range
	local band
	local distance
	local mode = db.rangeDistance or "bracket"

	if self.frozenBand then
		-- Pinned snapshot: one fixed band ("in range" with plausible yards).
		band = self.frozenBand
		local frozenMeta = ns.RANGE_BANDS[band]
		if frozenMeta then
			distance = ns.FormatDistance(frozenMeta.state, frozenMeta.lo, frozenMeta.hi, mode)
		end
	elseif demo then
		local idx = (math.floor(now / 2.2) % #DEMO_BANDS) + 1
		band = DEMO_BANDS[idx]
		local demoMeta = ns.RANGE_BANDS[band]
		if demoMeta then
			distance = ns.FormatDistance(demoMeta.state, demoMeta.lo, demoMeta.hi, mode)
		end
	else
		band = ns.range.band
		distance = ns.range.distance
	end

	local opacity = (db.opacity or 100) / 100
	local show = band and (demo or timerAlpha > 0.02 or (db.rangeWhenIdle and ns.isHunter))
	if not show then
		part.visible = false
		self:UpdateSniperPips(now, false, nil)
		UpdateFade(part, false, dt, opacity)
		return
	end

	local meta = ns.RANGE_BANDS[band]
	if not meta then
		part.visible = false
		self:UpdateSniperPips(now, false, nil)
		UpdateFade(part, false, dt, opacity)
		return
	end

	local colour = meta.color
	local style = self.rangeStyle or "pill"
	local rangeText = self.rangeText
	local rangeSubText = self.rangeSubText
	local mainLabel, subLabel = FormatBandCopy(band, meta, distance, mode, db.rangeText)

	if style == "text" then
		local text = subLabel and (mainLabel .. "  " .. subLabel) or mainLabel
		SetText(rangeText, text or "")
		SetTextColour(rangeText, colour[1], colour[2], colour[3], 1)
		local dot = self.rangeDot
		Tint(dot, colour[1], colour[2], colour[3], 1)
		local anchorKey = string.format("%s|%s", self.rangeSide or "right", (text and text ~= "") and "text" or "empty")
		if self.rangeAnchorKey ~= anchorKey then
			self.rangeAnchorKey = anchorKey
			rangeText:SetJustifyH(self.rangeSide == "left" and "LEFT" or "RIGHT")
			rangeText:ClearAllPoints()
			dot:ClearAllPoints()
			if self.rangeSide == "left" then
				local shift = (text and text ~= "") and ((self.dotSize or 5) + 4) or 0
				rangeText:SetPoint("LEFT", part.frame, "LEFT", shift, 0)
				dot:SetPoint("LEFT", part.frame, "LEFT", 0, 0)
			else
				rangeText:SetPoint("RIGHT", part.frame, "RIGHT", 0, 0)
				if text and text ~= "" then
					dot:SetPoint("RIGHT", rangeText, "LEFT", -4, 0)
				else
					dot:SetPoint("RIGHT", part.frame, "RIGHT", 0, 0)
				end
			end
		end
	elseif style == "strip" then
		Tint(self.rangeBg, colour[1], colour[2], colour[3], 0.96)
		SetText(rangeText, mainLabel or "")
		SetTextColour(rangeText, 1, 1, 1, 1)
		local rightText = subLabel or (meta.state == "in" and "In range" or "")
		SetText(rangeSubText, rightText)
		SetTextColour(rangeSubText, 1, 1, 1, 0.92)
	elseif style == "wing" then
		Tint(self.rangeBg, colour[1], colour[2], colour[3], 0.96)
		local topText = (mode == "yards") and (distance or meta.yd or meta.short) or meta.short
		local botText = (mode == "yards" or mode == "off") and "" or (distance or meta.yd or "")
		SetText(rangeText, topText or "")
		SetTextColour(rangeText, 1, 1, 1, 1)
		SetText(rangeSubText, botText or "")
		SetTextColour(rangeSubText, 1, 1, 1, 0.90)
		local tw1, tw2 = 0, 0
		if type(rangeText.GetStringWidth) == "function" then
			local ok, w = pcall(rangeText.GetStringWidth, rangeText)
			tw1 = (ok and tonumber(w)) or 0
		end
		if botText ~= "" and type(rangeSubText.GetStringWidth) == "function" then
			local ok, w = pcall(rangeSubText.GetStringWidth, rangeSubText)
			tw2 = (ok and tonumber(w)) or 0
		end
		local wantW = math.max(self.rangeBoxW or 62, math.ceil(math.max(tw1, tw2) + 14))
		if self.rangeWidth ~= wantW then
			self.rangeWidth = wantW
			part.frame:SetWidth(wantW)
		end
	elseif style == "gauge" then
		Tint(self.rangeBg, 0.06, 0.06, 0.08, 0.94)
		Tint(self.rangeGaugeFill, colour[1], colour[2], colour[3], 0.96)
		local gw = math.max(1, math.floor((self.rangeBoxW or 156) * (meta.pct or 1) + 0.5))
		self.rangeGaugeFill:SetWidth(gw)
		local text = subLabel and (mainLabel .. " " .. subLabel) or mainLabel
		SetText(rangeText, text or "")
		SetTextColour(rangeText, 1, 1, 1, 1)
	else
		Tint(self.rangeBg, colour[1], colour[2], colour[3], 0.96)
		local text = subLabel and (mainLabel .. "  " .. subLabel) or mainLabel
		SetText(rangeText, text or "")
		SetTextColour(rangeText, 1, 1, 1, 1)
		local tw = 0
		if type(rangeText.GetStringWidth) == "function" then
			local ok, w = pcall(rangeText.GetStringWidth, rangeText)
			tw = (ok and tonumber(w)) or 0
		end
		local wantW = math.max(self.rangeBoxW or 108, math.min(db.width or 220, math.ceil(tw + 20)))
		if self.rangeWidth ~= wantW then
			self.rangeWidth = wantW
			part.frame:SetWidth(wantW)
		end
	end

	self:UpdateSniperPips(now, demo, band)
	part.visible = true
	UpdateFade(part, true, dt, opacity)
end

function BarMethods:TimerVisible(mode, state, demo)
	if demo then
		return true
	end
	if mode == "melee" or mode == "tooClose" then
		return true
	end
	if ns.timing.running then
		return true
	end
	if ns.timing.lastShot and state and state.phase ~= "late" then
		return true
	end
	return false
end

local function SnapPart(part, show, alpha)
	if not part or not part.frame then
		return
	end
	local value = show and (alpha or 1) or 0
	part.alpha = show and 1 or 0
	part.target = show and 1 or 0
	part.cap = alpha or 1
	part.arrived = true
	part.frame:SetAlpha(value)
	if show then
		part.frame:Show()
	else
		part.frame:Hide()
	end
end

function BarMethods:UpdateMelee(now, demo, dt)
	local m = self.melee
	local db = ns.db
	if not m or not db then
		return
	end
	if db.meleeBar ~= "stack" then
		UpdateFade(m.part, false, dt, 1)
		if m.readyPart then
			UpdateFade(m.readyPart, false, dt, 1)
		end
		return
	end
	if not db.meleeBarGlow and not m.glow.testing then
		-- Turning the option off mid-glow stops it on the spot.
		StopMeleeGlow(m)
	end

	local progress, left = 0, nil
	local show = false
	local readyShow = false
	local raptor = false
	local dim = false
	local offHand = nil
	local ready = false
	local idle = false
	local mode = db.meleeBarShow or "swing"
	local isReadyMode = mode == "ready"
	local testingNow = (m.glow and m.glow.testing) and true or false

	if demo then
		local elapsed = now % MELEE_DEMO_CYCLE
		local rawProgress = elapsed / MELEE_DEMO_CYCLE
		if isReadyMode then
			local readyStart = 1 - MELEE_READY_DEMO
			local inReady = rawProgress >= readyStart
			if inReady then
				if m.demoInReady == false then
					ready = true
				end
				m.demoInReady = true
				progress = 1
				left = 0
				show = false
				readyShow = true
			else
				if m.demoInReady == true and not testingNow then
					StopMeleeGlow(m)
				end
				m.demoInReady = false
				progress = rawProgress / readyStart
				left = (readyStart - rawProgress) * MELEE_DEMO_CYCLE
				show = true
				readyShow = false
				raptor = progress > 0.55 and progress < 0.8
				if db.meleeBarOffHand then
					offHand = ((now + 0.9) % MELEE_DEMO_OFFHAND) / MELEE_DEMO_OFFHAND
				end
			end
			m.demoAt = nil
		else
			progress = rawProgress
			left = MELEE_DEMO_CYCLE - elapsed
			show = true
			raptor = progress > 0.55 and progress < 0.8
			-- The glow plays at each wrap of the demo swing.
			if m.demoAt and elapsed < m.demoAt then
				ready = true
			end
			m.demoAt = elapsed
			m.demoInReady = nil
			if db.meleeBarOffHand then
				offHand = ((now + 0.9) % MELEE_DEMO_OFFHAND) / MELEE_DEMO_OFFHAND
			end
		end
	else
		local inCombat = ns.InCombat() and true or false
		local rawProgress, rawLeft = ns.MeleeSwingInfo("main", now)
		local swinging = rawProgress ~= nil and (rawLeft or 0) > 0
		if rawProgress then
			progress, left = rawProgress, rawLeft
			show = true
			if left and left <= 0 then
				-- The frame the swing completes: one glow, never twice for one swing.
				ready = m.swingLive and true or false
				m.swingLive = false
			elseif progress < 1 then
				m.swingLive = true
				-- A new swing started: the "ready" glow of the last one stops here.
				if not testingNow then
					StopMeleeGlow(m)
				end
			end
		else
			if m.swingLive then
				ready = true
				m.swingLive = false
			end
			progress = 0
			if mode == "combat" or mode == "always" then
				-- Idle bars stay where they are, dimmed: the option says so.
				show = (mode == "always") or inCombat
				idle = true
			elseif mode == "range" then
				show = ns.MeleeInRange() == true and inCombat
			end
		end
		raptor = (db.meleeBarRaptor and ns.MeleeQueued()) and true or false
		dim = (db.meleeBarDim and ns.MeleeInRange() == false) and true or false
		if db.meleeBarOffHand then
			offHand = ns.MeleeSwingInfo("off", now)
		end

		-- "ready": bar while swinging, then immediately MELEE READY + glow on MELEE READY.
		if isReadyMode then
			if not inCombat then
				show = false
				readyShow = false
				ready = false
				if not testingNow then
					StopMeleeGlow(m)
				end
			else
				readyShow = not swinging
				if readyShow then
					show = false
				end
			end
		end
	end

	-- Advance a glow that is already playing, then light a new one on the exact
	-- frame the swing becomes ready (directly on MELEE READY in "ready" mode).
	UpdateMeleeGlow(m, dt)
	if ready and readyShow and db.meleeBarGlow and not testingNow then
		StartMeleeGlow(self, false)
	end
	if isReadyMode and m.glow.testing then
		readyShow = true
		show = false
	end

	local cap = 1
	if dim then
		cap = cap * MELEE_DIM_ALPHA
	end
	if idle then
		cap = cap * IdleAlpha()
	end

	-- In "ready" mode, swap cleanly between bar and MELEE READY without ghost overlap.
	if isReadyMode then
		if readyShow then
			SnapPart(m.part, false, cap)
			SnapPart(m.readyPart, true, 1)
		elseif show then
			SnapPart(m.readyPart, false, 1)
		end
	end

	local alpha = UpdateFade(m.part, show, dt, cap)
	if m.readyPart then
		UpdateFade(m.readyPart, readyShow, dt, 1)
	end
	if alpha <= 0 or not show then
		return
	end

	local value = progress or 0
	if value < 0 then
		value = 0
	elseif value > 1 then
		value = 1
	end
	m.statusBar:SetValue(value)

	local r, g, b, a
	if raptor then
		r, g, b, a = ns.Colour("raptor")
	else
		r, g, b, a = ns.Colour("melee")
	end
	SetMeleeFill(m, r, g, b, a)

	if db.meleeBarCountdown and left then
		-- format only when the displayed tenth changes (no per-frame string)
		local tenths = math.floor(left * 10 + 0.5)
		if m.leftTenths ~= tenths then
			m.leftTenths = tenths
			m.countdownText = CountdownText(left, 1)
		end
		SetText(m.countdown, m.countdownText)
		SetTextColour(m.countdown, ns.Colour("text"))
		if m.countdown.hsfShown ~= true then
			m.countdown.hsfShown = true
			m.countdown:Show()
		end
	elseif m.countdown.hsfShown ~= false then
		m.countdown.hsfShown = false
		m.countdown:Hide()
	end

	if db.meleeBarIcon and m.iconPath ~= self.meleeWeaponTex then
		m.iconPath = self.meleeWeaponTex
		if self.meleeWeaponTex then
			m.iconTex:SetTexture(self.meleeWeaponTex)
			m.iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
	end

	SetMeleeOffHand(m, offHand, self.vertical)
end

function BarMethods:UpdateMeleeReady(now, demo, dt)
	local db = ns.db
	local part = self.meleeReady
	if not part or not db then
		return
	end
	local show = false
	if db.meleeBar ~= "stack" then
		local m = self.melee
		local becameReady
		if demo then
			show = ((now % MELEE_DEMO_CYCLE) / MELEE_DEMO_CYCLE) >= (1 - MELEE_READY_DEMO)
			becameReady = show and m.demoInReady == false
			m.demoInReady = show
		else
			local progress, left = ns.MeleeSwingInfo("main", now)
			local ready = (progress == nil) or (left and left <= 0) or false
			show = ready and ns.InCombat() or false
			becameReady = show and m.swingLive
			m.swingLive = not ready
		end
		UpdateMeleeGlow(m, dt)
		if m.glow.testing then
			show = true
		elseif not show or not db.meleeBarGlow then
			if m.glow.running then StopMeleeGlow(m) end
		elseif becameReady then
			StartMeleeGlow(self, false)
		end
	end
	if show and (part.alpha or 0) < 1 then
		-- The frame the swing becomes ready shows the text at once, full: a fade
		-- in would hide the very moment the player weaves back for.
		part.alpha, part.target, part.arrived, part.cap = 1, 1, true, 1
		part.frame:SetAlpha(1)
		part.frame:Show()
	end
	UpdateFade(part, show, dt, 1)
end

-- barShow: "active" fades the bar out when there is nothing to time (today's
-- behaviour); "combat" and "always" keep it on screen, empty and dimmed.
local IDLE_VIEW = { standProgress = 0, standColour = { 1, 1, 1, 1 }, blinkStand = false }

function BarMethods:IdleVisible(demo)
	local db = ns.db
	if demo or not db then
		return false
	end
	local show = db.barShow
	if show == "always" then
		return true
	end
	if show == "combat" then
		return ns.InCombat() and true or false
	end
	return false
end

function BarMethods:ApplyIdle(dt)
	local alpha = UpdateFade(self.parts.timer, true, dt, IdleAlpha())
	self.statusBar:SetValue(0)
	self.drawValue = 0
	self.drawZone = 0
	self:UpdateZone(0)
	if self.statusText.hsfShown ~= false then
		self.statusText.hsfShown = false
		self.statusText:Hide()
	end
	self.shownStatus = nil
	if self.countdownText.hsfShown ~= false then
		self.countdownText.hsfShown = false
		self.countdownText:Hide()
	end
	self.shownCountdown = nil
	-- one recycled view table: the idle path runs every frame, no allocation
	local view = IDLE_VIEW
	local r, g, b, a = ns.Colour("stand")
	local colour = view.standColour
	colour[1], colour[2], colour[3], colour[4] = r, g, b, a
	self:UpdateStandBar(view, GetTime())
	self:UpdateFlash(dt)
	if self.spark then
		self.spark:Hide()
		self.sparkShown = false
	end
	return alpha
end

function BarMethods:Update(now, dt)
	local db = ns.db
	if not db then
		return
	end
	local demo = ns.demoActive and true or false
	local active = ns.isHunter or demo
	if not active then
		UpdateFade(self.parts.timer, false, dt)
		UpdateFade(self.parts.range, false, dt)
		if self.melee then
			UpdateFade(self.melee.part, false, dt, 1)
			if self.melee.readyPart then
				UpdateFade(self.melee.readyPart, false, dt, 1)
			end
		end
		if self.meleeReady then
			UpdateFade(self.meleeReady, false, dt, 1)
		end
		return
	end

	local mode = self:ResolveMode(now, demo)
	local state = self:ComputeState(mode, now, demo)
	if not state then
		if self:IdleVisible(demo) then
			-- barShow: an empty bar instead of nothing, at idleOpacity.
			self.trans = nil
			self:ApplyIdle(dt)
			self:UpdateRangePart(now, demo, 1, dt)
		else
			if self.parts.timer.alpha > 0.02 then
				self.statusBar:SetValue(0)
			end
			UpdateFade(self.parts.timer, false, dt)
			self:UpdateRangePart(now, demo, 0, dt)
		end
		self:UpdateMelee(now, demo, dt)
		self:UpdateMeleeReady(now, demo, dt)
		return
	end

	local visible = self:TimerVisible(mode, state, demo)
	if not visible and self:IdleVisible(demo) then
		-- barShow also covers the idle time after shots: empty bar at idleOpacity.
		if self.trans then
			self.trans = nil
			self:ClearCache()
		end
		self:ApplyIdle(dt)
		self:UpdateRangePart(now, demo, 1, dt)
		self:UpdateMelee(now, demo, dt)
		self:UpdateMeleeReady(now, demo, dt)
		return
	end
	local selfAlpha = UpdateFade(self.parts.timer, visible, dt)

	if self.trans and not visible then
		self.trans = nil
		self:ClearCache()
	end

	if mode ~= self.mode then
		if not self.trans and self.parts.timer.alpha > 0.02 and self.everPainted then
			self:BeginTransition(state)
		end
		self.mode = mode
	end

	local view
	if self.trans then
		view = self:TransitionState(state, dt)
	else
		view = state
	end

	self:ApplyView(view, now, dt)
	self.drawZone = view.zoneFraction
	self.everPainted = true

	ApplyModeBarIcon(self, mode)
	self:UpdateRangePart(now, demo, selfAlpha, dt)
	self:UpdateInfo(mode, demo)
	self:UpdateAmmoSlot(demo, mode)
	self:UpdateMelee(now, demo, dt)
	self:UpdateMeleeReady(now, demo, dt)
end

function ns.BarOnUpdate(elapsed)
	local db = ns.db
	if not db or not bar.frame then
		return
	end
	local now = GetTime()
	local dt = elapsed or 0
	if dt > 0.25 then
		dt = 0.25
	end
	ns.UpdateLatency(now)
	ns.PollMovement(now)
	ns.UpdateRange(now)
	ns.UpdateAverageShot(now)
	ns.UpdateAmmo(now)
	bar:Update(now, dt)
end

-- ===== Pinned previews: the same bar code, painted once with a frozen state.
-- No OnUpdate, no mouse, no sound, no glow: a snapshot, redrawn on demand.
-- ONE INSTANCE PER HOST: the Customize strip keeps its two pictures and every
-- Quick Setup card keeps its own, so a card can show its preset keys on top of
-- the player's settings without touching the other pictures.
local previews = {}

-- overrides: setting keys swapped into ns.db while one snapshot lays out and
-- paints, then put back exactly as they were. __band forces the frozen range
-- band ("DEAD" draws the 5-8 yd dead zone), so a range card can show its style
-- on the same band the old mini pictures used.
local BAND_KEY = "__band"

-- A card may hand a table, or a function that builds a fresh table at paint
-- time (the clean presets follow the current bar height).
local function OverrideValues(overrides)
	if type(overrides) == "function" then
		local ok, values = pcall(overrides)
		if ok and type(values) == "table" then
			return values
		end
		return nil
	end
	return type(overrides) == "table" and overrides or nil
end

-- Swap the keys in, remembering the old value of every field (a {value = ...}
-- box keeps a nil old value distinguishable from "never touched").
local function ApplyOverrides(values)
	local db = ns.db
	if not db then
		return nil
	end
	local saved = {}
	for key, value in pairs(values) do
		if key ~= BAND_KEY then
			saved[key] = { value = db[key] }
			db[key] = value
		end
	end
	return saved
end

local function RestoreOverrides(saved)
	local db = ns.db
	if not db or not saved then
		return
	end
	for key, old in pairs(saved) do
		db[key] = old.value
	end
end

-- The frozen Auto Shot frame: demo-like inputs at 60 %, "in range" band.
local function FrozenView()
	local move = Colour("move")
	local stand = Colour("stand")
	return {
		value = PREVIEW_VALUE,
		zoneFraction = PREVIEW_ZONE,
		r = move[1],
		g = move[2],
		b = move[3],
		a = move[4],
		pulse = false,
		standProgress = 0.55,
		standColour = stand,
		blinkStand = false,
		status = "MOVE",
		countdown = "1.1",
		statusAlpha = 1,
		countdownAlpha = 1,
	}
end

function BarMethods:PaintFrozenMelee(now, ready)
	local db = ns.db
	local m = self.melee
	if not m or not db then
		return
	end
	local dt = PREVIEW_DT
	if db.meleeBar ~= "stack" then
		-- Single bar: MELEE READY appears under the Auto Shot bar at the ready
		-- moment only.
		UpdateFade(m.part, false, dt, 1)
		if m.readyPart then
			UpdateFade(m.readyPart, false, dt, 1)
		end
		if self.meleeReady then
			local showReady = ready and true or false
			UpdateFade(self.meleeReady, showReady, dt, 1)
		end
		return
	end

	local mode = db.meleeBarShow or "swing"
	-- "ready": the slot carries the text instead of the bar. Every other mode
	-- keeps the bar, full at the ready moment.
	local readyText = (ready and mode == "ready") and true or false
	local showBar = not readyText
	if self.meleeReady then
		UpdateFade(self.meleeReady, false, dt, 1)
	end
	UpdateFade(m.part, showBar, dt, 1)
	if m.readyPart then
		UpdateFade(m.readyPart, readyText, dt, 1)
	end
	if not showBar then
		return
	end

	m.statusBar:SetValue(ready and 1 or PREVIEW_MELEE_VALUE)
	SetMeleeFill(m, ns.Colour("melee"))
	if db.meleeBarCountdown then
		local text = ready and "0.0" or "0.8"
		if m.countdownText ~= text then
			m.countdownText = text
			SetText(m.countdown, text)
		end
		SetTextColour(m.countdown, ns.Colour("text"))
		if m.countdown.hsfShown ~= true then
			m.countdown.hsfShown = true
			m.countdown:Show()
		end
	elseif m.countdown.hsfShown ~= false then
		m.countdown.hsfShown = false
		m.countdown:Hide()
	end
	if db.meleeBarIcon and m.iconPath ~= self.meleeWeaponTex then
		m.iconPath = self.meleeWeaponTex
		if self.meleeWeaponTex then
			m.iconTex:SetTexture(self.meleeWeaponTex)
			m.iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
	end
	-- Off-hand: a fixed 55 % while swinging, nothing at the ready moment.
	local offHand = (db.meleeBarOffHand and not ready) and 0.55 or nil
	SetMeleeOffHand(m, offHand, self.vertical)
end

function BarMethods:PaintFrozen(now)
	local db = ns.db
	if not db or not self.frame or not self.frozen then
		return
	end
	local dt = PREVIEW_DT
	self.mode = "auto"
	UpdateFade(self.parts.timer, true, dt)
	local view = FrozenView()
	self:ApplyView(view, now, dt)
	self.drawZone = view.zoneFraction
	self.everPainted = true
	ns.RefreshBarIcon(self)
	ApplyModeBarIcon(self, "auto")
	if self.frozenBand then
		self:UpdateRangePart(now, false, 1, dt)
	else
		-- Range check off: the snapshot shows no badge, whatever the live band.
		self.parts.range.visible = false
		UpdateFade(self.parts.range, false, dt, (db.opacity or 100) / 100)
	end
	self:UpdateInfo("auto", true)
	self:UpdateAmmoSlot(true, "auto")
	self:PaintFrozenMelee(now, self.frozen == "ready")
	if self.isPreview and self.previewHost then
		-- Range text measurement (pill / wing) can widen rangePart: refit bounds.
		self:ComputePreviewBounds()
		FitPreview(self)
	end
end

-- Build (once) and paint the instance that belongs to one host. `state` is
-- "swinging" or "ready": the Customize strip and every Quick Setup card use
-- "swinging" (the frozen stand-still / countdown frame).
-- `overrides` (table or function returning a table) applies a card's preset
-- keys for that one paint only: ns.db is put back field by field afterwards,
-- even when the layout or the paint throws. ns.OnSettingChanged is never
-- called and nothing is saved.
function ns.RenderPreview(host, state, overrides)
	if type(host) ~= "table" or not state or not ns.db then
		return nil
	end
	local entry = previews[host]
	if not entry then
		local obj = NewInstance(true)
		entry = {}
		entry.state = state
		entry.instance = obj
		previews[host] = entry
		BuildInstance(obj, host, true)
	end
	local obj = entry.instance
	obj.previewHost = host
	if entry.host ~= host then
		entry.host = host
		if type(obj.frame.SetParent) == "function" then
			obj.frame:SetParent(host)
		end
	end
	entry.state = state
	entry.overrides = overrides
	obj.frozen = state
	local values = OverrideValues(overrides)
	local saved = values and ApplyOverrides(values)
	local ok = pcall(function()
		local band = values and values[BAND_KEY]
		if type(band) == "string" then
			obj.frozenBand = band
		else
			obj.frozenBand = (ns.db.rangeEnabled and PREVIEW_BAND) or nil
		end
		obj.mode = "auto"
		obj:Layout()
		obj:PaintFrozen(GetTime())
	end)
	RestoreOverrides(saved)
	if not ok then
		return nil
	end
	return obj
end

-- Redraw every pinned snapshot that is currently on screen, each host with its
-- own last state and overrides. Called after each setting change
-- (ns.OnSettingChanged) and from the options window.
function ns.RefreshPreviews()
	for host, entry in pairs(previews) do
		local shown = false
		-- IsVisible includes the parents (IsShown does not): hidden tabs are skipped.
		local isVisible = type(host) == "table" and (host.IsVisible or host.IsShown)
		if type(isVisible) == "function" then
			local ok, value = pcall(isVisible, host)
			shown = ok and value == true
		end
		if shown then
			ns.RenderPreview(host, entry.state, entry.overrides)
		end
	end
end

-- The real bar is drawn above the options window only while the Customize tab
-- is open: that page is where the player compares the live bar with the two
-- pictures. On Quick Setup it drops back under the window (MEDIUM), so the
-- cards, the labels and the footer text are never covered.
local barAboveOptions = false

local function ApplyBarStrata()
	local strata = (ns.demoActive and barAboveOptions) and "FULLSCREEN" or "MEDIUM"
	if bar.frame and type(bar.frame.SetFrameStrata) == "function" then
		bar.frame:SetFrameStrata(strata)
	end
	local rangeFrame = bar.parts.range.frame
	if rangeFrame and type(rangeFrame.SetFrameStrata) == "function" then
		rangeFrame:SetFrameStrata(strata)
	end
end

-- Called by the options window on every tab switch.
function ns.SetBarAboveOptions(above)
	barAboveOptions = above and true or false
	ApplyBarStrata()
end

function ns.SetDemo(open)
	ns.demoActive = open and true or false
	bar:SetLocked(not ns.demoActive)
	if bar.melee then
		local m = bar.melee
		StopMeleeGlow(m)
		m.demoAt, m.demoInReady = nil, nil
		m.swingLive = false
		if not ns.demoActive then
			-- Resume only a swing still in progress. Never replay a completion
			-- from the demo or a real swing that ended while options were open.
			local progress, left = ns.MeleeSwingInfo("main", GetTime())
			m.swingLive = progress ~= nil and (left or 0) > 0
		end
	end
	if not ns.demoActive then
		-- A closed window always leaves the bar under everything else, whatever
		-- tab it was closed on.
		barAboveOptions = false
	end
	-- The real bar stays where the player put it.
	ApplyBarStrata()
	if ns.demoActive and bar.frame then
		bar.frame:Show()
	end
end

-- Test the selected effect on the same text as a real swing.
function ns.TestMeleeGlow()
	return StartMeleeGlow(bar, true)
end

function ns.RefreshBarFont()
	if bar.frame then
		bar:Layout()
		ns.RefreshPreviews()
	end
end

function ns.OnSettingChanged()
	if bar.frame then
		bar.iconTexPath = nil
		bar:Layout()
		ns.RefreshBarIcon()
	end
	-- The pinned snapshots follow every option: they are redrawn here, never
	-- from an OnUpdate.
	ns.RefreshPreviews()
	if ns.SyncAutoMelee then
		ns.SyncAutoMelee()
	end
	ns.RefreshPins()
	if type(ns.OnOptionsSettingChanged) == "function" then
		ns.OnOptionsSettingChanged()
	end
end

function ns.ResetPosition()
	ns.db.point = nil
	ns.db.rangePoint = nil
	ns.ApplyPosition()
	if bar.frame then
		bar:Layout()
	end
	if not ns.demoActive and type(ns.SaveActiveProfile) == "function" then
		ns.SaveActiveProfile()
	elseif type(ns.OnOptionsSettingChanged) == "function" then
		ns.OnOptionsSettingChanged()
	end
end

local function IsHunter()
	if type(UnitClass) ~= "function" then
		return false
	end
	local ok, _, token = pcall(UnitClass, "player")
	if not ok or ns.IsSecret(token) then
		return false
	end
	return token == "HUNTER"
end
ns.IsHunter = IsHunter

local function Register(frame, event)
	pcall(frame.RegisterEvent, frame, event)
end

local events = CreateFrame("Frame", nil, UIParent)
ns.eventFrame = events

local EVENT_LIST = {
	"ADDON_LOADED",
	"PLAYER_LOGIN",
	"PLAYER_ENTERING_WORLD",
	"PLAYER_SWING",
	"START_AUTOREPEAT_SPELL",
	"STOP_AUTOREPEAT_SPELL",
	"PLAYER_ENTER_COMBAT",
	"PLAYER_LEAVE_COMBAT",
	"PLAYER_REGEN_ENABLED",
	"PLAYER_STARTED_MOVING",
	"PLAYER_STOPPED_MOVING",
	"UNIT_SPELLCAST_SENT",
	"UNIT_SPELLCAST_START",
	"UNIT_SPELLCAST_STOP",
	"UNIT_SPELLCAST_INTERRUPTED",
	"UNIT_SPELLCAST_FAILED",
	"UNIT_SPELLCAST_SUCCEEDED",
	"UNIT_SPELLCAST_CHANNEL_START",
	"UNIT_SPELLCAST_CHANNEL_STOP",
	"CURRENT_SPELL_CAST_CHANGED",
	"UNIT_AURA",
	"UI_ERROR_MESSAGE",
	"UNIT_RANGEDDAMAGE",
	"UNIT_ATTACK_SPEED",
	"BAG_UPDATE_DELAYED",
	"PLAYER_EQUIPMENT_CHANGED",
	"ZONE_CHANGED_NEW_AREA",
	"PLAYER_TARGET_CHANGED",
	"SPELLS_CHANGED",
	"PLAYER_LOGOUT",
	"ADDON_ACTION_BLOCKED",
	"ADDON_ACTION_FORBIDDEN",
}

for _, event in ipairs(EVENT_LIST) do
	Register(events, event)
end

if type(hooksecurefunc) == "function" and type(JumpOrAscendStart) == "function" then
	pcall(hooksecurefunc, "JumpOrAscendStart", function()
		if ns.db and ns.OnJump then
			ns.OnJump(GetTime())
		end
	end)
end

-- Gear/world invalidation is cancellation, not swing completion.
local function CancelMeleeSwings()
	ns.ClearMeleeSwings()
	if bar.melee then
		bar.melee.swingLive = false
		if not ns.demoActive then StopMeleeGlow(bar.melee) end
	end
end

function ns.OnEvent(event, ...)
	if event == "ADDON_LOADED" then
		local name = ...
		if name ~= ADDON then
			return
		end
		if ns.db then
			return
		end
		ns.LoadSaved()
		ns.isHunter = IsHunter()
		ns.BuildBar()
		return
	end

	if not ns.db then
		return
	end
	local now = GetTime()

	if event == "PLAYER_LOGIN" then
		ns.isHunter = IsHunter()
		ns.RestoreAutoMelee()
		ns.RequestDistanceItems()
		ns.RefreshBarIcon()
		ns.MarkAmmoDirty()
		ns.UpdateAmmo(now)
		-- Another addon may have loaded LibSharedMedia after us.
		if type(ns.RefreshFontList) == "function" then
			ns.RefreshFontList()
			ns.RefreshBarFont()
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		ns.isHunter = IsHunter()
		ns.ResetMovement(now)
		CancelMeleeSwings()
		ns.OnTargetChanged(now)
		ns.RefreshBarIcon()
		ns.RestoreAutoMelee()
		ns.MarkAmmoDirty()
		ns.UpdateAmmo(now)
		ns.SetupPins()
		ns.RefreshPins()
		if ns.ScheduleUpdatePopup then
			ns.ScheduleUpdatePopup()
		end
	elseif event == "PLAYER_TARGET_CHANGED" then
		ns.OnTargetChanged(now)
	elseif event == "SPELLS_CHANGED" then
		ns.OnSpellsChanged()
		bar.iconTexPath = nil
		ns.RefreshBarIcon()
	elseif event == "PLAYER_LOGOUT" then
		ns.RestoreAutoMelee()
	elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
		ns.OnActionBlocked(...)
	elseif event == "PLAYER_SWING" then
		local duration, swingType = ...
		swingType = ns.PlainNumber(swingType)
		local types = Enum and Enum.PlayerSwingType
		local ranged = (types and types.Ranged) or 2
		local mainHand = (types and types.MainHand) or 0
		local offHand = (types and types.OffHand) or 1
		if swingType == ranged then
			ns.OnRangedSwing(duration)
			ns.RequestFlash(0.35)
		elseif swingType == mainHand or swingType == offHand then
			ns.OnMeleeSwing(duration, swingType)
			if ns.db.showMelee then
				ns.RequestFlash(0.25)
			end
		end
	elseif event == "START_AUTOREPEAT_SPELL" then
		ns.SetAutoRepeat(true, now)
	elseif event == "STOP_AUTOREPEAT_SPELL" then
		ns.SetAutoRepeat(false, now)
	elseif event == "PLAYER_ENTER_COMBAT" then
		ns.SetMeleeAuto(true)
	elseif event == "PLAYER_LEAVE_COMBAT" or event == "PLAYER_REGEN_ENABLED" then
		ns.SetMeleeAuto(false)
		if event == "PLAYER_REGEN_ENABLED" and ns.TryPendingUpdatePopup then
			ns.TryPendingUpdatePopup()
		end
	elseif event == "PLAYER_STARTED_MOVING" then
		ns.OnMovementEvent(true, now)
	elseif event == "PLAYER_STOPPED_MOVING" then
		ns.OnMovementEvent(false, now)
	elseif event == "UNIT_SPELLCAST_SENT" then
		local unit, _, guid, spellID = ...
		if unit == "player" then
			ns.OnSpellSent(guid, spellID, now)
		end
	elseif event == "UNIT_SPELLCAST_START" then
		local unit, guid, spellID = ...
		if unit == "player" then
			ns.OnCastStart(guid, spellID, now)
		end
	elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_FAILED" then
		local unit, guid, spellID = ...
		if unit == "player" then
			ns.OnCastEnd(guid, spellID, false, now)
		end
	elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
		local unit, guid, spellID = ...
		if unit == "player" then
			ns.OnCastEnd(guid, spellID, true, now)
		end
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		local unit, guid, spellID = ...
		if unit == "player" then
			ns.OnSpellSucceeded(spellID, guid, now)
			ns.OnSniperSpell(spellID, now)
		end
	elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
		local unit = ...
		if unit == "player" then
			ns.OnChannelState(true, now)
		end
	elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
		local unit = ...
		if unit == "player" then
			ns.OnChannelState(false, now)
		end
	elseif event == "CURRENT_SPELL_CAST_CHANGED" then
		ns.OnCurrentSpellChanged()
	elseif event == "UNIT_AURA" then
		local unit, updateInfo = ...
		if unit == "player" then
			ns.OnPlayerAura(updateInfo, now)
			ns.OnSniperAura(now)
		end
	elseif event == "UI_ERROR_MESSAGE" then
		ns.OnErrorMessage(now, ...)
	elseif event == "UNIT_RANGEDDAMAGE" then
		local unit = ...
		if unit == "player" then
			ns.OnAttackSpeedChange("R")
		end
	elseif event == "UNIT_ATTACK_SPEED" then
		local unit = ...
		if unit == "player" then
			ns.OnAttackSpeedChange("A")
		end
	elseif event == "BAG_UPDATE_DELAYED" then
		ns.ammo.last = 0
		ns.MarkAmmoDirty()
		ns.UpdateAmmo(now)
	elseif event == "PLAYER_EQUIPMENT_CHANGED" then
		local slot = ...
		local slotID = ns.PlainNumber(slot)
		if slotID == 16 or slotID == 17 then
			CancelMeleeSwings()
		end
		if slotID == 18 or slotID == 0 then
			ns.InvalidateAverageShot()
			ns.RefreshPins()
		end
		if slotID == 18 or slotID == 16 then
			bar.iconTexPath = nil
			ns.RefreshBarIcon()
		end
		ns.ammo.last = 0
		ns.MarkAmmoDirty()
		ns.UpdateAmmo(now)
	elseif event == "ZONE_CHANGED_NEW_AREA" then
		ns.RestoreAutoMelee()
		ns.OnTargetChanged(now)
		ns.RefreshPins()
	end
end

events:SetScript("OnEvent", function(_, event, ...)
	ns.OnEvent(event, ...)
end)

local SLASH_COMMANDS = {
	[""] = "toggle",
	reset = "reset",
	range = "range",
	moving = "moving",
	timing = "timing",
	probe = "probe",
	lock = "lock",
	unlock = "unlock",
	move = "move",
	welcome = "welcome",
	record = "record",
	["record on"] = "record on",
	["record off"] = "record off",
	["record clear"] = "record clear",
}

local function SlashHandler(input)
	if not ns.db then
		return
	end
	local command = (input or ""):match("^%s*(.-)%s*$"):lower()

	-- /hsf 1 and /hsf 2 switch between the two saved configs; everything else
	-- keeps its command, unknown input still toggles the window.
	if command == "1" or command == "2" then
		if ns.SelectProfileCommand then
			ns.SelectProfileCommand(command)
		end
		return
	end

	local action = SLASH_COMMANDS[command] or "toggle"

	if action == "toggle" then
		if ns.ToggleOptions then
			ns.ToggleOptions()
		end
	elseif action == "welcome" then
		if ns.ShowUpdatePopup then
			ns.ShowUpdatePopup(true)
		end
	elseif action == "reset" then
		ns.ResetPosition()
		ns.Print("Position reset.")
	elseif action == "range" then
		ns.range.last = 0
		ns.UpdateRange(GetTime())
		ns.ReportRange()
	elseif action == "moving" then
		ns.ReportMovement()
	elseif action == "timing" then
		ns.ReportTiming()
	elseif action == "probe" then
		ns.ReportProbe()
	elseif action:sub(1, 6) == "record" then
		ns.Record(action:match("^record (%a+)$"))
	elseif action == "lock" then
		bar:SetLocked(true)
		ns.Print("Locked.")
	elseif action == "unlock" then
		bar:SetLocked(false)
		ns.Print("Unlocked: drag the bar where you want it. Type /hsf lock to lock.")
	elseif action == "move" then
		if bar.locked then
			bar:SetLocked(false)
			ns.Print("Unlocked: drag the bar where you want it. Type /hsf lock to lock.")
		else
			bar:SetLocked(true)
			ns.Print("Locked.")
		end
	end
end

SLASH_HUNTERSWINGFOREVER1 = "/hsf"
SLASH_HUNTERSWINGFOREVER2 = "/hunterswing"
SlashCmdList["HUNTERSWINGFOREVER"] = SlashHandler
