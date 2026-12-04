local ADDON, ns = ...

local GAP = 4
local GREY = { 0.42, 0.43, 0.46, 0.8 }
local MUTED = { 0.62, 0.64, 0.67, 1 }

local bar = {
	mode = "auto",
	locked = true,
	flashAlpha = 0,
	parts = {
		timer = { alpha = 0, target = 0, arrived = true },
		range = { alpha = 0, target = 0, arrived = true },
	},
}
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
	local ok = pcall(fontString.SetFont, fontString, path, size, outline)
	if not ok then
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

function ns.RefreshBarIcon()
	if not bar.iconTex or not ns.db then
		return
	end
	local mode = ns.db.barIcon or "off"
	if mode == "off" then
		return
	end
	bar.rangedIconTex = ResolveBarIconTexture(mode, false)
	bar.meleeIconTex = ResolveBarIconTexture(mode, true)
	local tex = (bar.mode == "melee") and bar.meleeIconTex or bar.rangedIconTex
	if tex and bar.iconTexPath ~= tex then
		bar.iconTexPath = tex
		bar.iconTex:SetTexture(tex)
		bar.iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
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

function ns.BuildBar()
	if bar.frame then
		return
	end

	local root = CreateFrame("Frame", "HunterSwingForeverBar", UIParent)
	bar.frame = root
	root:SetFrameStrata("MEDIUM")
	root:SetSize(220, 47)
	root:SetClampedToScreen(true)
	root:SetMovable(true)
	root:EnableMouse(false)
	root:RegisterForDrag("LeftButton")
	root:SetScript("OnDragStart", function(self)
		if bar.locked then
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

	local timerPart = CreateFrame("Frame", nil, root)
	timerPart:SetAllPoints(root)
	timerPart:SetAlpha(0)
	timerPart:Hide()
	bar.parts.timer.frame = timerPart

	local rangePart = CreateFrame("Frame", "HunterSwingForeverRange", UIParent)
	rangePart:SetFrameStrata("MEDIUM")
	rangePart:SetSize(112, 20)
	rangePart:SetClampedToScreen(true)
	rangePart:SetMovable(true)
	rangePart:EnableMouse(false)
	rangePart:RegisterForDrag("LeftButton")
	rangePart:SetScript("OnDragStart", function(self)
		if bar.locked or not (ns.db and ns.db.rangePosition == "free") then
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
	rangePart:SetAlpha(0)
	rangePart:Hide()
	bar.parts.range.frame = rangePart

	local barShell = CreateFrame("Frame", nil, timerPart)
	bar.barShell = barShell

	local iconFrame = CreateFrame("Frame", nil, barShell)
	bar.iconFrame = iconFrame
	local iconBg = Solid(iconFrame, "BACKGROUND")
	iconBg:SetAllPoints(iconFrame)
	Tint(iconBg, 0.08, 0.09, 0.10, 0.95)
	bar.iconBg = iconBg

	local iconTex = iconFrame:CreateTexture(nil, "ARTWORK")
	iconTex:SetAllPoints(iconFrame)
	iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	bar.iconTex = iconTex

	local iconDivider = Solid(iconFrame, "OVERLAY")
	Tint(iconDivider, 0, 0, 0, 1)
	iconDivider:SetPoint("TOPRIGHT", iconFrame, "TOPRIGHT", 0, 0)
	iconDivider:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", 0, 0)
	iconDivider:SetWidth(1)
	bar.iconDivider = iconDivider

	local statusBar = CreateFrame("StatusBar", nil, barShell)
	statusBar:SetMinMaxValues(0, 1)
	statusBar:SetValue(0)
	bar.statusBar = statusBar

	local track = Solid(barShell, "BACKGROUND")
	track:SetPoint("TOPLEFT", statusBar, "TOPLEFT", 0, 0)
	track:SetPoint("BOTTOMRIGHT", statusBar, "BOTTOMRIGHT", 0, 0)
	bar.track = track

	local zone = Solid(barShell, "BACKGROUND", 1)
	bar.zone = zone

	local divider = Solid(statusBar, "OVERLAY")
	divider:SetAlpha(0.55)
	bar.divider = divider

	local sheen = Solid(statusBar, "OVERLAY")
	sheen:SetAlpha(0.10)
	bar.sheen = sheen

	local spark = statusBar:CreateTexture(nil, "OVERLAY", nil, 2)
	spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
	if type(spark.SetBlendMode) == "function" then
		spark:SetBlendMode("ADD")
	end
	spark:SetVertexColor(1, 1, 1, 0.9)
	bar.spark = spark

	local flash = Solid(statusBar, "OVERLAY", 3)
	if type(flash.SetBlendMode) == "function" then
		flash:SetBlendMode("ADD")
	end
	flash:SetAllPoints(statusBar)
	flash:SetAlpha(0)
	bar.flash = flash

	local textLayer = CreateFrame("Frame", nil, statusBar)
	textLayer:SetAllPoints(statusBar)
	if type(statusBar.GetFrameLevel) == "function" and type(textLayer.SetFrameLevel) == "function" then
		textLayer:SetFrameLevel(statusBar:GetFrameLevel() + 4)
	end
	bar.textLayer = textLayer

	local borders = {}
	local function Border()
		local texture = Solid(barShell, "OVERLAY", 5)
		borders[#borders + 1] = texture
		return texture
	end
	borders.top = Border()
	borders.bottom = Border()
	borders.left = Border()
	borders.right = Border()
	borders.top:SetPoint("BOTTOMLEFT", barShell, "TOPLEFT", -1, 0)
	borders.top:SetPoint("BOTTOMRIGHT", barShell, "TOPRIGHT", 1, 0)
	borders.top:SetHeight(1)
	borders.bottom:SetPoint("TOPLEFT", barShell, "BOTTOMLEFT", -1, 0)
	borders.bottom:SetPoint("TOPRIGHT", barShell, "BOTTOMRIGHT", 1, 0)
	borders.bottom:SetHeight(1)
	borders.left:SetPoint("TOPRIGHT", barShell, "TOPLEFT", 0, 0)
	borders.left:SetPoint("BOTTOMRIGHT", barShell, "BOTTOMLEFT", 0, 0)
	borders.left:SetWidth(1)
	borders.right:SetPoint("TOPLEFT", barShell, "TOPRIGHT", 0, 0)
	borders.right:SetPoint("BOTTOMLEFT", barShell, "BOTTOMRIGHT", 0, 0)
	borders.right:SetWidth(1)
	bar.borders = borders

	local standBar = CreateFrame("StatusBar", nil, timerPart)
	standBar:SetMinMaxValues(0, 1)
	standBar:SetValue(0)
	bar.standBar = standBar

	local standTrack = Solid(standBar, "BACKGROUND")
	standTrack:SetPoint("TOPLEFT", standBar, "TOPLEFT", 0, 0)
	standTrack:SetPoint("BOTTOMRIGHT", standBar, "BOTTOMRIGHT", 0, 0)
	bar.standTrack = standTrack

	local standOutline = Solid(timerPart, "BACKGROUND", -1)
	bar.standOutline = standOutline

	local status = timerPart:CreateFontString(nil, "OVERLAY")
	status:SetJustifyH("LEFT")
	bar.statusText = status

	local countdown = timerPart:CreateFontString(nil, "OVERLAY")
	countdown:SetJustifyH("RIGHT")
	bar.countdownText = countdown

	local info = timerPart:CreateFontString(nil, "OVERLAY")
	info:SetJustifyH("LEFT")
	bar.infoText = info

	local ammoIcon = timerPart:CreateTexture(nil, "OVERLAY")
	ammoIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	bar.ammoIcon = ammoIcon

	local ammoText = timerPart:CreateFontString(nil, "OVERLAY")
	ammoText:SetJustifyH("LEFT")
	bar.ammoText = ammoText

	local rangeBg = Solid(rangePart, "BACKGROUND")
	rangeBg:SetAllPoints(rangePart)
	bar.rangeBg = rangeBg

	local rangeGaugeDz = Solid(rangePart, "BACKGROUND", 1)
	Tint(rangeGaugeDz, 0.85, 0.24, 0.16, 0.28)
	rangeGaugeDz:Hide()
	bar.rangeGaugeDz = rangeGaugeDz

	local rangeGaugeFill = Solid(rangePart, "ARTWORK")
	rangeGaugeFill:SetPoint("TOPLEFT", rangePart, "TOPLEFT", 0, 0)
	rangeGaugeFill:SetPoint("BOTTOMLEFT", rangePart, "BOTTOMLEFT", 0, 0)
	rangeGaugeFill:SetWidth(1)
	rangeGaugeFill:Hide()
	bar.rangeGaugeFill = rangeGaugeFill

	local rangeSheen = Solid(rangePart, "ARTWORK", 2)
	rangeSheen:SetPoint("TOPLEFT", rangePart, "TOPLEFT", 0, 0)
	rangeSheen:SetPoint("TOPRIGHT", rangePart, "TOPRIGHT", 0, 0)
	rangeSheen:SetHeight(1)
	Tint(rangeSheen, 1, 1, 1, 0.20)
	bar.rangeSheen = rangeSheen

	local rangeBorders = {}
	local function RangeBorder()
		local texture = Solid(rangePart, "OVERLAY", 5)
		Tint(texture, 0, 0, 0, 1)
		rangeBorders[#rangeBorders + 1] = texture
		return texture
	end
	rangeBorders.top = RangeBorder()
	rangeBorders.bottom = RangeBorder()
	rangeBorders.left = RangeBorder()
	rangeBorders.right = RangeBorder()
	rangeBorders.top:SetPoint("BOTTOMLEFT", rangePart, "TOPLEFT", -1, 0)
	rangeBorders.top:SetPoint("BOTTOMRIGHT", rangePart, "TOPRIGHT", 1, 0)
	rangeBorders.top:SetHeight(1)
	rangeBorders.bottom:SetPoint("TOPLEFT", rangePart, "BOTTOMLEFT", -1, 0)
	rangeBorders.bottom:SetPoint("TOPRIGHT", rangePart, "BOTTOMRIGHT", 1, 0)
	rangeBorders.bottom:SetHeight(1)
	rangeBorders.left:SetPoint("TOPRIGHT", rangePart, "TOPLEFT", 0, 0)
	rangeBorders.left:SetPoint("BOTTOMRIGHT", rangePart, "BOTTOMLEFT", 0, 0)
	rangeBorders.left:SetWidth(1)
	rangeBorders.right:SetPoint("TOPLEFT", rangePart, "TOPRIGHT", 0, 0)
	rangeBorders.right:SetPoint("BOTTOMLEFT", rangePart, "BOTTOMRIGHT", 0, 0)
	rangeBorders.right:SetWidth(1)
	bar.rangeBorders = rangeBorders

	local rangeTextLayer = CreateFrame("Frame", nil, rangePart)
	rangeTextLayer:SetAllPoints(rangePart)
	if type(rangePart.GetFrameLevel) == "function" and type(rangeTextLayer.SetFrameLevel) == "function" then
		rangeTextLayer:SetFrameLevel(rangePart:GetFrameLevel() + 3)
	end
	bar.rangeTextLayer = rangeTextLayer

	local rangeText = rangeTextLayer:CreateFontString(nil, "OVERLAY")
	rangeText:SetJustifyH("CENTER")
	bar.rangeText = rangeText

	local rangeSubText = rangeTextLayer:CreateFontString(nil, "OVERLAY")
	rangeSubText:SetJustifyH("RIGHT")
	rangeSubText:Hide()
	bar.rangeSubText = rangeSubText

	local rangeDot = rangeTextLayer:CreateTexture(nil, "OVERLAY")
	if type(rangeDot.SetColorTexture) == "function" then
		rangeDot:SetColorTexture(1, 1, 1, 1)
	else
		rangeDot:SetTexture("Interface\\Buttons\\WHITE8X8")
	end
	bar.rangeDot = rangeDot

	local sniperFrame = CreateFrame("Frame", nil, rangePart)
	if type(rangePart.GetFrameLevel) == "function" and type(sniperFrame.SetFrameLevel) == "function" then
		sniperFrame:SetFrameLevel(rangePart:GetFrameLevel() + 3)
	end
	sniperFrame:Hide()
	bar.sniperFrame = sniperFrame
	local sniperCells = {}
	for i = 1, 3 do
		local back = Solid(sniperFrame, "BACKGROUND")
		Tint(back, 0, 0, 0, 0.95)
		local fill = Solid(sniperFrame, "ARTWORK")
		fill:SetPoint("TOPLEFT", back, "TOPLEFT", 1, -1)
		fill:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT", -1, 1)
		sniperCells[i] = { back = back, fill = fill }
	end
	bar.sniperCells = sniperCells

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
end

function bar:SetLocked(locked)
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

function bar:ClearCache()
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

function bar:Layout()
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
	local iconOn = (not vertical) and (db.barIcon ~= nil and db.barIcon ~= "off")
	local iconW = iconOn and thickness or 0

	local showStand = db.showStandBar and not isClean
	local showStatus = db.showStatus and not isClean
	local infoShown = (db.showSpeed or db.showShots) and not isClean
	local standH = math.max(3, math.floor(thickness * 0.4 + 0.5))
	local standExtra = showStand and (standH + 3) or 0
	local statusW = math.ceil(fs * 6)
	local countW = math.ceil(fs * 2.2)
	local ammoTextW = math.ceil(sfs * 3)
	local ammoW = sfs + 3 + ammoTextW
	local dotSize = math.max(4, math.floor(sfs * 0.5))
	local ammoOn = db.ammoDisplay ~= "off"
	local countSlot = db.showCountdown and (countW + 8) or 0
	local ammoSlot = ammoOn and (ammoW + 8) or 0
	local rangeBelow = db.rangeEnabled and rangeStyle == "text" and (rangePos == "belowRight" or rangePos == "belowLeft")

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
	local bottomH = (infoShown or rangeBelow) and (sfs + GAP) or 0

	local barX, barY, barLength, barThick
	local frameWidth, frameHeight
	local textW = math.max(statusW, math.ceil(sfs * 11))

	if vertical then
		barX, barY = 0, 0
		barLength, barThick = width, thickness
		frameWidth = thickness + 6 + standExtra + textW
		frameHeight = width
	elseif isClean then
		barX, barY = 0, 0
		barLength, barThick = math.max(20, width - iconW), thickness
		frameWidth = width
		frameHeight = thickness
	else
		barLength, barThick = math.max(20, width - iconW), thickness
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
			topH = ((showStatus or db.showCountdown or ammoOn) and (math.max(fs, sfs) + GAP)) or 0
			barX = 0
			barY = -topH
			frameHeight = topH + thickness + standExtra + bottomH
		end
	end

	self.barLength = barLength
	self.barThick = barThick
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
		ns.RefreshBarIcon()
	else
		iconFrame:Hide()
	end

	statusBar:ClearAllPoints()
	if vertical then
		statusBar:SetPoint("TOPLEFT", barShell, "TOPLEFT", 0, 0)
		statusBar:SetSize(thickness, width)
		statusBar:SetOrientation("VERTICAL")
	else
		statusBar:SetPoint("TOPLEFT", barShell, "TOPLEFT", iconW, 0)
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

	for _, texture in pairs(self.borders) do
		texture:SetShown(db.showBorder and true or false)
	end
	Tint(self.borders.top, 0, 0, 0, 1)
	Tint(self.borders.bottom, 0, 0, 0, 1)
	Tint(self.borders.left, 0, 0, 0, 1)
	Tint(self.borders.right, 0, 0, 0, 1)

	self.spark:SetShown(db.showSpark and true or false)

	local cleanTimerSize = math.max(9, math.min(fs, thickness - 4))
	local cleanAmmoSize = math.max(8, math.min(sfs, thickness - 5))
	ApplyFont(self.statusText, fs)
	ApplyFont(self.countdownText, isClean and cleanTimerSize or fs, isClean)
	ApplyFont(self.infoText, sfs)
	ApplyFont(self.ammoText, isClean and cleanAmmoSize or sfs, isClean)
	ApplyFont(self.rangeText, rangeStyle == "wing" and math.max(8, sfs) or math.max(9, sfs + 1), rangeStyle ~= "text")
	ApplyFont(self.rangeSubText, math.max(8, sfs), true)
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
		ammoText:SetWidth(ammoTextW + 14)
		ammoText:SetJustifyH("LEFT")
		countdown:SetPoint("RIGHT", statusBar, "RIGHT", -5, 0)
		countdown:SetWidth(countW + 10)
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
		info:SetPoint("TOPLEFT", barShell, "BOTTOMLEFT", 0, -(GAP + standExtra))
		info:SetWidth(width)
		info:SetJustifyH("LEFT")
		if rangePos == "belowLeft" then
			info:ClearAllPoints()
			info:SetPoint("TOPRIGHT", barShell, "BOTTOMRIGHT", 0, -(GAP + standExtra))
			info:SetJustifyH("RIGHT")
		end
		self.rangeRowY = nil
	else
		ammoIcon:SetSize(sfs, sfs)
		status:SetPoint("BOTTOMLEFT", barShell, "TOPLEFT", 0, GAP)
		status:SetWidth(math.max(1, width - countSlot - ammoSlot))
		status:SetJustifyH("LEFT")
		countdown:SetPoint("BOTTOMRIGHT", barShell, "TOPRIGHT", 0, GAP)
		countdown:SetWidth(countW)
		countdown:SetJustifyH("RIGHT")
		ammoIcon:SetPoint("BOTTOMLEFT", barShell, "TOPRIGHT", -(countSlot + ammoW), GAP)
		ammoText:SetPoint("LEFT", ammoIcon, "RIGHT", 3, 0)
		ammoText:SetWidth(ammoTextW)
		ammoText:SetJustifyH("LEFT")
		info:SetPoint("TOPLEFT", barShell, "BOTTOMLEFT", 0, -(GAP + standExtra))
		info:SetWidth(width)
		info:SetJustifyH("LEFT")
		if rangePos == "belowLeft" then
			info:ClearAllPoints()
			info:SetPoint("TOPRIGHT", barShell, "BOTTOMRIGHT", 0, -(GAP + standExtra))
			info:SetJustifyH("RIGHT")
		end
		self.rangeRowY = nil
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
	for _, border in pairs(self.rangeBorders) do
		border:SetShown(isBox)
	end

	local boxW, boxH
	if rangeStyle == "pill" then
		boxW = math.min(width, math.max(108, math.ceil(sfs * 11)))
		boxH = math.max(19, sfs + 10)
	elseif rangeStyle == "strip" then
		boxW = width
		boxH = math.max(17, sfs + 7)
	elseif rangeStyle == "wing" then
		boxW = math.max(60, math.ceil(sfs * 6.4))
		boxH = math.max(22, thickness + 2)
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
		rangeText:SetPoint("TOP", rangePart, "TOP", 0, -2)
		rangeText:SetJustifyH("CENTER")
		rangeSubText:SetPoint("BOTTOM", rangePart, "BOTTOM", 0, 2)
		rangeSubText:SetJustifyH("CENTER")
		rangeSubText:Show()
	else
		rangeSubText:Hide()
	end

	LayoutSniperPips(self, rangeStyle, boxH)

	rangePart:ClearAllPoints()
	self.rangeSide = "right"
	if rangePos == "free" then
		local rp = db.rangePoint
		if type(rp) == "table" and type(rp.point) == "string" and type(rp.relativePoint) == "string" then
			rangePart:SetPoint(rp.point, UIParent, rp.relativePoint, tonumber(rp.x) or 0, tonumber(rp.y) or 0)
		else
			rangePart:SetPoint("BOTTOM", root, "TOP", 0, 7)
		end
	elseif vertical and rangeStyle == "text" then
		rangePart:SetPoint("TOPLEFT", root, "TOPLEFT", thickness + 6 + standExtra, self.rangeRowY)
		self.rangeSide = "left"
	elseif rangePos == "above" then
		rangePart:SetPoint("BOTTOM", root, "TOP", 0, 7)
	elseif rangePos == "below" then
		rangePart:SetPoint("TOP", root, "BOTTOM", 0, -6)
	elseif rangePos == "left" then
		local push = (layout == "row" and not isClean) and (6 + (showStatus and (statusW + 6) or 0)) or 6
		rangePart:SetPoint("RIGHT", barShell, "LEFT", -push, 0)
	elseif rangePos == "right" then
		local push = (layout == "row" and not isClean) and (6 + (db.showCountdown and (countW + 6) or 0) + (ammoOn and (ammoW + 6) or 0)) or 6
		rangePart:SetPoint("LEFT", barShell, "RIGHT", push, 0)
		self.rangeSide = "left"
	elseif rangePos == "belowLeft" then
		rangePart:SetPoint("TOPLEFT", barShell, "BOTTOMLEFT", 0, -(GAP + standExtra))
		self.rangeSide = "left"
	else
		rangePart:SetPoint("TOPRIGHT", barShell, "BOTTOMRIGHT", 0, -(GAP + standExtra))
	end

	self:SetLocked(self.locked)
	self.reserved = self.reserved or 0
	self.lastInfoWidth = nil
	self:ClearCache()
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

function bar:ResolveMode(now, demo)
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

function bar:ComputeState(mode, now, demo)
	if mode == "melee" then
		return MeleeState(now)
	elseif mode == "tooClose" then
		return TooCloseState()
	end
	return AutoState(now, demo)
end

function bar:SetFill(r, g, b, a)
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
			local dark = { r * 0.72, g * 0.72, b * 0.72, a }
			local light = { r, g, b, a }
			local ok = pcall(statusBar.SetGradient, statusBar, orientation, dark, light)
			if ok then
				return
			end
		else
			pcall(statusBar.SetGradient, statusBar, orientation, { r, g, b, a }, { r, g, b, a })
		end
	end
end

function bar:UpdateZone(fraction)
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

function bar:UpdateSpark(value, pulse, now)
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

function bar:UpdateFlash(dt)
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

function bar:ApplyView(view, now, dt)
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

function bar:UpdateStandBar(view, now)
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

function bar:TransitionState(state, dt)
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

function bar:BeginTransition(state)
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

function bar:UpdateInfo(mode, demo)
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

function bar:UpdateAmmoSlot(demo, barMode)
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
			coloured = "|cffa6d96a60%|r"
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

function bar:UpdateSniperPips(now, demo, band)
	local sf = self.sniperFrame
	local cells = self.sniperCells
	local db = ns.db
	if not sf or not cells or not db then
		return
	end
	if not db.rangeSniperPips or self.rangeStyle == "text" then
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

function bar:UpdateRangePart(now, demo, timerAlpha, dt)
	local db = ns.db
	local part = self.parts.range
	local band
	local distance
	local mode = db.rangeDistance or "bracket"

	if demo then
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

function bar:TimerVisible(mode, state, demo)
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

function bar:Update(now, dt)
	local db = ns.db
	if not db then
		return
	end
	local demo = ns.demoActive and true or false
	local active = ns.isHunter or demo
	if not active then
		UpdateFade(self.parts.timer, false, dt)
		UpdateFade(self.parts.range, false, dt)
		return
	end

	local mode = self:ResolveMode(now, demo)
	local state = self:ComputeState(mode, now, demo)
	if not state then
		if self.parts.timer.alpha > 0.02 then
			self.statusBar:SetValue(0)
		end
		UpdateFade(self.parts.timer, false, dt)
		self:UpdateRangePart(now, demo, 0, dt)
		return
	end

	local visible = self:TimerVisible(mode, state, demo)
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

function ns.SetDemo(open)
	ns.demoActive = open and true or false
	bar:SetLocked(not ns.demoActive)
	if ns.demoActive and bar.frame then
		bar.frame:Show()
	end
end

function ns.OnSettingChanged()
	if bar.frame then
		bar.iconTexPath = nil
		bar:Layout()
		ns.RefreshBarIcon()
	end
	if ns.SyncAutoMelee then
		ns.SyncAutoMelee()
	end
	ns.RefreshPins()
end

function ns.ResetPosition()
	ns.db.point = nil
	ns.db.rangePoint = nil
	ns.ApplyPosition()
	if bar.frame then
		bar:Layout()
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
		ns.RequestDistanceItems()
		ns.RefreshBarIcon()
		ns.SyncAutoMelee()
		ns.MarkAmmoDirty()
		ns.UpdateAmmo(now)
	elseif event == "PLAYER_ENTERING_WORLD" then
		ns.isHunter = IsHunter()
		ns.ResetMovement(now)
		ns.RefreshBarIcon()
		ns.SyncAutoMelee()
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
			ns.OnMeleeSwing(duration)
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
		if slot == 18 or slot == 0 then
			ns.RefreshPins()
		end
		if slot == 18 or slot == 16 then
			bar.iconTexPath = nil
			ns.RefreshBarIcon()
		end
		ns.ammo.last = 0
		ns.MarkAmmoDirty()
		ns.UpdateAmmo(now)
	elseif event == "ZONE_CHANGED_NEW_AREA" then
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
