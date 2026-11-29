local ADDON, ns = ...

local options = {
	refreshers = {},
}
ns.options = options

local COLUMN_WIDTH = 276

local function AttachTooltip(widget, titleText, bodyText)
	if not bodyText then
		return
	end
	if type(widget.HookScript) ~= "function" then
		return
	end
	widget:HookScript("OnEnter", function(self)
		local tip = _G.GameTooltip
		if not tip then
			return
		end
		tip:SetOwner(self, "ANCHOR_RIGHT")
		if titleText then
			tip:AddLine(titleText, 1, 1, 1)
		end
		tip:AddLine(bodyText, nil, nil, nil, true)
		tip:Show()
	end)
	widget:HookScript("OnLeave", function()
		local tip = _G.GameTooltip
		if tip then
			tip:Hide()
		end
	end)
end

local function AddHeading(parent, x, y, text)
	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	label:SetText(text)
	local line = parent:CreateTexture(nil, "ARTWORK")
	if type(line.SetColorTexture) == "function" then
		line:SetColorTexture(1, 0.82, 0, 0.25)
	else
		line:SetTexture("Interface\\Buttons\\WHITE8X8")
		line:SetVertexColor(1, 0.82, 0, 0.25)
	end
	line:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
	line:SetSize(COLUMN_WIDTH, 1)
	return label
end

local function AddCheckbox(parent, x, y, labelText, key, tooltip)
	local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	check:SetSize(24, 24)
	check:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	if check.Text then
		check.Text:SetText("")
	end
	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("LEFT", check, "RIGHT", 2, 0)
	label:SetText(labelText)

	check:SetScript("OnClick", function(self)
		ns.db[key] = self:GetChecked() and true or false
		ns.OnSettingChanged()
	end)
	check.Refresh = function()
		check:SetChecked(ns.db[key] and true or false)
	end
	options.refreshers[#options.refreshers + 1] = check.Refresh
	AttachTooltip(check, labelText, tooltip)
	return check
end

local function AddSlider(parent, x, y, labelText, key, minValue, maxValue, step, suffix)
	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	label:SetText(labelText)

	local function Format(value)
		return tostring(math.floor(value + 0.5)) .. (suffix or "")
	end

	local function Apply(value)
		local snapped = math.floor(value / step + 0.5) * step
		if ns.db[key] ~= snapped then
			ns.db[key] = snapped
			ns.OnSettingChanged()
		end
		return snapped
	end

	local okModern, modern = pcall(CreateFrame, "Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
	if okModern and modern and type(modern.Init) == "function" and _G.MinimalSliderWithSteppersMixin then
		local mixin = _G.MinimalSliderWithSteppersMixin
		modern:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 4, y - 14)
		modern:SetSize(COLUMN_WIDTH - 44, 20)
		local initial = type(ns.db[key]) == "number" and ns.db[key] or minValue
		local formatters = mixin.Label and mixin.Label.Right and { [mixin.Label.Right] = Format } or nil
		modern:Init(initial, minValue, maxValue, (maxValue - minValue) / step, formatters)
		if type(modern.RegisterCallback) == "function" and mixin.Event and mixin.Event.OnValueChanged then
			modern:RegisterCallback(mixin.Event.OnValueChanged, function(_, value)
				if modern.hsfUpdating then
					return
				end
				Apply(value)
			end, modern)
		end
		modern.Refresh = function()
			local value = type(ns.db[key]) == "number" and ns.db[key] or minValue
			modern.hsfUpdating = true
			modern:SetValue(value)
			modern.hsfUpdating = false
		end
		options.refreshers[#options.refreshers + 1] = modern.Refresh
		return modern
	end
	if okModern and modern and type(modern.Hide) == "function" then
		modern:Hide()
	end

	local valueText = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	valueText:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + COLUMN_WIDTH - 4, y)
	valueText:SetJustifyH("RIGHT")

	local okClassic, slider = pcall(CreateFrame, "Slider", nil, parent, "OptionsSliderTemplate")
	if not (okClassic and slider) then
		slider = CreateFrame("Slider", nil, parent)
	end
	slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 2, y - 16)
	slider:SetSize(COLUMN_WIDTH - 8, 16)
	slider:SetOrientation("HORIZONTAL")
	if slider.Low then
		slider.Low:SetText("")
	end
	if slider.High then
		slider.High:SetText("")
	end
	if slider.Text then
		slider.Text:SetText("")
	end

	slider:SetMinMaxValues(minValue, maxValue)
	if type(slider.SetValueStep) == "function" then
		slider:SetValueStep(step)
	end
	if type(slider.SetObeyStepOnDrag) == "function" then
		slider:SetObeyStepOnDrag(true)
	end

	slider:SetScript("OnValueChanged", function(self, value)
		if self.hsfUpdating then
			return
		end
		local snapped = Apply(value)
		valueText:SetText(Format(snapped))
	end)

	slider.Refresh = function()
		local value = type(ns.db[key]) == "number" and ns.db[key] or minValue
		slider.hsfUpdating = true
		slider:SetValue(value)
		slider.hsfUpdating = false
		valueText:SetText(Format(value))
	end
	options.refreshers[#options.refreshers + 1] = slider.Refresh
	return slider
end

local function AddStepper(parent, x, y, labelText, key, list)
	if labelText then
		local title = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
		title:SetText(labelText)
	end

	local prev = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	prev:SetSize(28, 22)
	prev:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 15)
	prev:SetText("<")

	local next = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	next:SetSize(28, 22)
	next:SetPoint("TOPLEFT", parent, "TOPLEFT", x + COLUMN_WIDTH - 28, y - 15)
	next:SetText(">")

	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("TOP", parent, "TOPLEFT", x + COLUMN_WIDTH / 2, y - 20)
	label:SetWidth(COLUMN_WIDTH - 64)
	label:SetJustifyH("CENTER")

	local function Show()
		label:SetText(ns.ChoiceLabel(list, ns.db[key]))
	end

	local function Step(direction)
		local value = ns.NextChoice(list, ns.db[key], direction)
		ns.db[key] = value
		Show()
		ns.OnSettingChanged()
	end

	prev:SetScript("OnClick", function()
		Step(-1)
	end)
	next:SetScript("OnClick", function()
		Step(1)
	end)

	local refresh = function()
		Show()
	end
	options.refreshers[#options.refreshers + 1] = refresh
	Show()
	return label
end

local function AddChoice(parent, x, y, labelText, key, list, tooltip)
	local dropdown
	local ok, created = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	if ok and created then
		dropdown = created
	end
	if not dropdown then
		AddStepper(parent, x, y, labelText, key, list)
		return
	end

	if labelText then
		local title = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
		title:SetText(labelText)
	end

	dropdown:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 15)
	dropdown:SetSize(COLUMN_WIDTH - 6, 26)

	local function Show()
		dropdown:SetText(ns.ChoiceLabel(list, ns.db[key]), nil, 1, 1, 1)
	end

	if type(dropdown.SetupMenu) == "function" then
		pcall(dropdown.SetupMenu, dropdown, function(_, root)
			for _, entry in ipairs(list) do
				local value = entry.value
				root:CreateRadio(entry.label, function()
					return ns.db[key] == value
				end, function()
					ns.db[key] = value
					Show()
					ns.OnSettingChanged()
				end)
			end
		end)
	end

	local refresh = function()
		Show()
	end
	options.refreshers[#options.refreshers + 1] = refresh
	Show()
	AttachTooltip(dropdown, labelText, tooltip)
	return dropdown
end

local function OpenColourPicker(swatch, key, withAlpha)
	local picker = _G.ColorPickerFrame
	if not picker then
		return
	end
	local colour = ns.db.colors[key]
	local r, g, b = colour[1], colour[2], colour[3]
	local a = colour[4] or 1

	local function Apply()
		local nr, ng, nb = picker:GetColorRGB()
		local na = a
		if withAlpha and type(picker.GetColorAlpha) == "function" then
			na = picker:GetColorAlpha() or a
		end
		ns.db.colors[key] = { nr, ng, nb, withAlpha and na or a }
		swatch.Refresh()
		ns.OnSettingChanged()
	end

	if type(picker.SetupColorPickerAndShow) == "function" then
		picker:SetupColorPickerAndShow({
			r = r,
			g = g,
			b = b,
			opacity = a,
			hasOpacity = withAlpha,
			swatchFunc = Apply,
			opacityFunc = Apply,
			cancelFunc = function()
				ns.db.colors[key] = { r, g, b, a }
				swatch.Refresh()
				ns.OnSettingChanged()
			end,
		})
	elseif type(picker.SetColorRGB) == "function" then
		picker:SetColorRGB(r, g, b)
		if withAlpha and type(picker.SetColorAlpha) == "function" then
			picker:SetColorAlpha(a)
		end
		picker.swatchFunc = Apply
		picker.opacityFunc = Apply
		picker.cancelFunc = function()
			ns.db.colors[key] = { r, g, b, a }
			swatch.Refresh()
			ns.OnSettingChanged()
		end
		picker:Show()
	end
end

local function AddSwatch(parent, x, y, labelText, key, withAlpha)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(18, 18)
	button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

	local border = button:CreateTexture(nil, "BACKGROUND")
	if type(border.SetColorTexture) == "function" then
		border:SetColorTexture(0.6, 0.6, 0.6, 1)
	else
		border:SetTexture("Interface\\Buttons\\WHITE8X8")
		border:SetVertexColor(0.6, 0.6, 0.6, 1)
	end
	border:SetAllPoints(button)

	local fill = button:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)

	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("LEFT", button, "RIGHT", 6, 0)
	label:SetText(labelText)

	button.Refresh = function()
		local colour = ns.db.colors[key]
		if type(colour) == "table" then
			if type(fill.SetColorTexture) == "function" then
				fill:SetColorTexture(colour[1], colour[2], colour[3], 1)
			else
				fill:SetTexture("Interface\\Buttons\\WHITE8X8")
				fill:SetVertexColor(colour[1], colour[2], colour[3], 1)
			end
		end
	end
	button:SetScript("OnClick", function()
		OpenColourPicker(button, key, withAlpha)
	end)
	options.refreshers[#options.refreshers + 1] = button.Refresh
	button.Refresh()
	return button
end

local function TryCreateFrame(templates)
	for _, template in ipairs(templates) do
		local ok, frame = pcall(CreateFrame, "Frame", "HunterSwingForeverOptions", UIParent, template)
		if ok and frame then
			return frame
		end
	end
	return CreateFrame("Frame", "HunterSwingForeverOptions", UIParent)
end

local function SolidBox(parent, layer, r, g, b, a)
	local tex = parent:CreateTexture(nil, layer)
	if type(tex.SetColorTexture) == "function" then
		tex:SetColorTexture(r, g, b, a or 1)
	else
		tex:SetTexture("Interface\\Buttons\\WHITE8X8")
		tex:SetVertexColor(r, g, b, a or 1)
	end
	return tex
end

local function SetBoxTint(tex, r, g, b, a)
	if type(tex.SetColorTexture) == "function" then
		tex:SetColorTexture(r, g, b, a or 1)
	else
		tex:SetVertexColor(r, g, b, a or 1)
	end
end

local function FrameOutline(parent, r, g, b, a)
	local edges = {}
	local top = SolidBox(parent, "BORDER", r, g, b, a)
	top:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
	top:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
	top:SetHeight(1)
	edges[1] = top
	local bottom = SolidBox(parent, "BORDER", r, g, b, a)
	bottom:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
	bottom:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
	bottom:SetHeight(1)
	edges[2] = bottom
	local left = SolidBox(parent, "BORDER", r, g, b, a)
	left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
	left:SetWidth(1)
	edges[3] = left
	local right = SolidBox(parent, "BORDER", r, g, b, a)
	right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
	right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
	right:SetWidth(1)
	edges[4] = right
	return edges
end

local function PreviewIconTexture()
	if type(GetInventoryItemTexture) == "function" then
		local ok, tex = pcall(GetInventoryItemTexture, "player", 18)
		if ok and tex and not ns.IsSecret(tex) then
			return tex
		end
	end
	if C_Spell and type(C_Spell.GetSpellTexture) == "function" then
		local ok, tex = pcall(C_Spell.GetSpellTexture, 75)
		if ok and tex and not ns.IsSecret(tex) then
			return tex
		end
	end
	return "Interface\\Icons\\INV_Weapon_Bow_07"
end

local function AddCustomCheckbox(parent, x, y, label, getter, setter, tooltip)
	local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	check:SetSize(22, 22)
	check:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	local text = check.Text or check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	if not check.Text then
		text:SetPoint("LEFT", check, "RIGHT", 4, 0)
		check.Text = text
	end
	text:SetText(label)
	check:SetScript("OnClick", function(self)
		setter(self:GetChecked() and true or false)
		if options.frame and options.frame.Refresh then
			options.frame:Refresh()
		else
			ns.OnSettingChanged()
		end
	end)
	if tooltip then
		AttachTooltip(check, label, tooltip)
	end
	options.refreshers[#options.refreshers + 1] = function()
		check:SetChecked(getter() and true or false)
	end
	return check
end

local function DrawMiniCleanBar(stage, yOff, barW, barH, showAmmo, showTimer, iconList)
	local b = CreateFrame("Frame", nil, stage)
	b:SetSize(barW, barH)
	b:SetPoint("CENTER", stage, "CENTER", 0, yOff)
	local trk = SolidBox(b, "BACKGROUND", 0.07, 0.07, 0.08, 1)
	trk:SetAllPoints(b)
	local ic = b:CreateTexture(nil, "ARTWORK")
	ic:SetSize(barH, barH)
	ic:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
	ic:SetTexture(PreviewIconTexture())
	ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	if iconList then
		iconList[#iconList + 1] = ic
	end
	local div = SolidBox(b, "OVERLAY", 0, 0, 0, 1)
	div:SetPoint("TOPLEFT", b, "TOPLEFT", barH, 0)
	div:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", barH, 0)
	div:SetWidth(1)
	local trackW = barW - barH - 1
	local zn = SolidBox(b, "BACKGROUND", 0.48, 0.11, 0.08, 0.95)
	zn:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
	zn:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	zn:SetWidth(math.floor(trackW * 0.26))
	local fl = SolidBox(b, "ARTWORK", 0.36, 0.82, 0.47, 1)
	fl:SetPoint("TOPLEFT", b, "TOPLEFT", barH + 1, 0)
	fl:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", barH + 1, 0)
	fl:SetWidth(math.floor(trackW * 0.58))
	FrameOutline(b, 0, 0, 0, 1)
	if showAmmo then
		local am = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		am:SetPoint("LEFT", b, "LEFT", barH + 5, 0)
		am:SetText("|cffd6f5dd84%|r")
	end
	if showTimer then
		local tm = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		tm:SetPoint("RIGHT", b, "RIGHT", -4, 0)
		tm:SetText("1.1")
	end
	return b
end

local function DrawMiniClassicBar(stage, yOff)
	local b = CreateFrame("Frame", nil, stage)
	b:SetSize(166, 9)
	b:SetPoint("CENTER", stage, "CENTER", 0, yOff)
	local trk = SolidBox(b, "BACKGROUND", 0.07, 0.07, 0.08, 1)
	trk:SetAllPoints(b)
	local zn = SolidBox(b, "BACKGROUND", 0.42, 0.11, 0.08, 0.95)
	zn:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
	zn:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	zn:SetWidth(40)
	local fl = SolidBox(b, "ARTWORK", 0.36, 0.82, 0.47, 1)
	fl:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
	fl:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
	fl:SetWidth(98)
	FrameOutline(b, 0, 0, 0, 1)
	local st = stage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	st:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 2)
	st:SetText("|cff5cd178MOVE|r")
	local tm = stage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	tm:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, 2)
	tm:SetText("|cff63d47b84%|r 1.1")
	local sb = CreateFrame("Frame", nil, stage)
	sb:SetSize(166, 3)
	sb:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -3)
	local sbf = SolidBox(sb, "ARTWORK", 0.36, 0.82, 0.47, 1)
	sbf:SetAllPoints(sb)
	FrameOutline(sb, 0, 0, 0, 1)
	local inf = stage:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	inf:SetPoint("TOPLEFT", sb, "BOTTOMLEFT", 0, -3)
	inf:SetText("2.90s  ~4 shots")
	return b
end

local function BuildWindow()
	if options.frame then
		return options.frame
	end

	local frame = TryCreateFrame({ "DefaultPanelFlatTemplate", "BasicFrameTemplateWithInset" })
	if not (frame.NineSlice or frame.Bg or frame.Inset) then
		frame = CreateFrame("Frame", "HunterSwingForeverOptions", UIParent)
	end
	options.frame = frame
	options.previewIcons = {}

	frame:SetSize(916, 704)
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 110)
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		self:StartMoving()
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
	end)

	if not (frame.NineSlice or frame.Bg or frame.Inset) then
		local background = frame:CreateTexture(nil, "BACKGROUND")
		background:SetAllPoints(frame)
		if type(background.SetColorTexture) == "function" then
			background:SetColorTexture(0.05, 0.05, 0.06, 0.94)
		else
			background:SetTexture("Interface\\Buttons\\WHITE8X8")
			background:SetVertexColor(0.05, 0.05, 0.06, 0.94)
		end
	end

	local title = "Hunter Swing Forever"
	if type(frame.SetTitle) == "function" then
		frame:SetTitle(title)
	elseif frame.TitleContainer and frame.TitleContainer.TitleText then
		frame.TitleContainer.TitleText:SetText(title)
	elseif frame.TitleText then
		frame.TitleText:SetText(title)
	else
		local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		fs:SetPoint("TOP", frame, "TOP", 0, -5)
		fs:SetText(title)
	end

	if not frame.CloseButton then
		local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	end

	local escapeList = _G.UISpecialFrames
	if type(escapeList) == "table" and type(tinsert) == "function" then
		tinsert(escapeList, "HunterSwingForeverOptions")
	end

	frame:SetScript("OnHide", function()
		ns.SetDemo(false)
	end)

	local quickPane = CreateFrame("Frame", nil, frame)
	quickPane:SetAllPoints(frame)
	local customPane = CreateFrame("Frame", nil, frame)
	customPane:SetAllPoints(frame)
	customPane:Hide()

	local tabQuick = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	tabQuick:SetSize(130, 24)
	tabQuick:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -32)
	tabQuick:SetText("Quick Setup")

	local tabCustom = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	tabCustom:SetSize(130, 24)
	tabCustom:SetPoint("LEFT", tabQuick, "RIGHT", 6, 0)
	tabCustom:SetText("Customize")

	local tabLine = SolidBox(frame, "ARTWORK", 0.35, 0.32, 0.26, 0.7)
	tabLine:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -60)
	tabLine:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -60)
	tabLine:SetHeight(1)

	local function SelectTab(which)
		options.activeTab = which
		local isQuick = which == "quick"
		quickPane:SetShown(isQuick)
		customPane:SetShown(not isQuick)
		tabQuick:SetAlpha(isQuick and 1 or 0.65)
		tabCustom:SetAlpha(isQuick and 0.65 or 1)
	end
	tabQuick:SetScript("OnClick", function()
		SelectTab("quick")
	end)
	tabCustom:SetScript("OnClick", function()
		SelectTab("custom")
	end)

	local function MakePresetCard(parent, x, y, w, h, titleText, descText, isActive, onPick)
		local card = CreateFrame("Button", nil, parent)
		card:SetSize(w, h)
		card:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
		local bg = SolidBox(card, "BACKGROUND", 0.08, 0.08, 0.10, 0.92)
		bg:SetAllPoints(card)
		local edges = FrameOutline(card, 0.28, 0.30, 0.34, 0.95)

		local check = CreateFrame("CheckButton", nil, card, "UICheckButtonTemplate")
		check:SetSize(20, 20)
		check:SetPoint("TOPLEFT", card, "TOPLEFT", 7, -6)
		check:EnableMouse(false)

		local ct = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		ct:SetPoint("LEFT", check, "RIGHT", 2, 0)
		ct:SetText(titleText)

		local stage = CreateFrame("Frame", nil, card)
		stage:SetSize(w - 16, 72)
		stage:SetPoint("TOP", card, "TOP", 0, -30)
		local sbg = SolidBox(stage, "BACKGROUND", 0.12, 0.11, 0.10, 1)
		sbg:SetAllPoints(stage)
		FrameOutline(stage, 0.22, 0.22, 0.24, 1)

		local desc = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		desc:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 2, -6)
		desc:SetWidth(w - 20)
		desc:SetJustifyH("LEFT")
		desc:SetText(descText)

		card:SetScript("OnClick", function()
			onPick()
			if frame.Refresh then
				frame:Refresh()
			else
				ns.OnSettingChanged()
			end
		end)
		card:SetScript("OnEnter", function()
			SetBoxTint(bg, 0.12, 0.12, 0.15, 0.96)
		end)
		card:SetScript("OnLeave", function()
			local active = isActive()
			if active then
				SetBoxTint(bg, 0.09, 0.13, 0.10, 0.96)
			else
				SetBoxTint(bg, 0.08, 0.08, 0.10, 0.92)
			end
		end)

		options.refreshers[#options.refreshers + 1] = function()
			local active = isActive() and true or false
			check:SetChecked(active)
			if active then
				SetBoxTint(bg, 0.09, 0.13, 0.10, 0.96)
				for _, e in ipairs(edges) do
					SetBoxTint(e, 0.36, 0.82, 0.47, 1)
				end
			else
				SetBoxTint(bg, 0.08, 0.08, 0.10, 0.92)
				for _, e in ipairs(edges) do
					SetBoxTint(e, 0.28, 0.30, 0.34, 0.95)
				end
			end
		end
		return card, stage
	end

	AddHeading(quickPane, 18, -72, "1. Bar style — click a setup to apply")
	local cw, gap = 211, 12
	local x1 = 18
	local x2 = x1 + cw + gap
	local x3 = x2 + cw + gap
	local x4 = x3 + cw + gap

	local _, sClean3 = MakePresetCard(quickPane, x1, -98, cw, 152, "Clean + Ammo & Timer",
		"Single bar with weapon icon, inside ammo % and countdown.",
		function()
			return ns.db.layout == "clean" and ns.db.ammoDisplay ~= "off" and ns.db.showCountdown
		end,
		function()
			ns.db.layout = "clean"
			if ns.db.barHeight < 14 then
				ns.db.barHeight = 18
			end
			if ns.db.barIcon == "off" then
				ns.db.barIcon = "autoshot"
			end
			if ns.db.ammoDisplay == "off" then
				ns.db.ammoDisplay = "percent"
			end
			ns.db.showCountdown = true
		end)
	DrawMiniCleanBar(sClean3, 0, 174, 18, true, true, options.previewIcons)

	local _, sClean2 = MakePresetCard(quickPane, x2, -98, cw, 152, "Clean + Timer",
		"Single bar with weapon icon and countdown only.",
		function()
			return ns.db.layout == "clean" and ns.db.ammoDisplay == "off" and ns.db.showCountdown
		end,
		function()
			ns.db.layout = "clean"
			if ns.db.barHeight < 14 then
				ns.db.barHeight = 18
			end
			if ns.db.barIcon == "off" then
				ns.db.barIcon = "autoshot"
			end
			ns.db.ammoDisplay = "off"
			ns.db.showCountdown = true
		end)
	DrawMiniCleanBar(sClean2, 0, 174, 18, false, true, options.previewIcons)

	local _, sClean1 = MakePresetCard(quickPane, x3, -98, cw, 152, "Clean Pure",
		"Ultra-minimal: weapon icon + green-to-red bar, zero text.",
		function()
			return ns.db.layout == "clean" and ns.db.ammoDisplay == "off" and not ns.db.showCountdown
		end,
		function()
			ns.db.layout = "clean"
			if ns.db.barHeight < 14 then
				ns.db.barHeight = 18
			end
			if ns.db.barIcon == "off" then
				ns.db.barIcon = "autoshot"
			end
			ns.db.ammoDisplay = "off"
			ns.db.showCountdown = false
		end)
	DrawMiniCleanBar(sClean1, 0, 174, 18, false, false, options.previewIcons)

	local _, sClassic = MakePresetCard(quickPane, x4, -98, cw, 152, "Classic HSF",
		"Status text above, slim stand-still bar & shots-to-kill below.",
		function()
			return ns.db.layout == "standard"
		end,
		function()
			ns.db.layout = "standard"
			ns.db.barHeight = 10
			ns.db.barIcon = "off"
			ns.db.showStandBar = true
			ns.db.showStatus = true
			ns.db.showCountdown = true
			ns.db.showSpeed = true
			ns.db.showShots = true
		end)
	DrawMiniClassicBar(sClassic, 4)

	AddHeading(quickPane, 18, -264, "2. Range indicator style (20 Hz Forever bands)")

	local _, sPill = MakePresetCard(quickPane, x1, -290, cw, 158, "A. Pill badge",
		"Colored floating badge centered above the bar.",
		function()
			return ns.db.rangeEnabled and ns.db.rangeStyle == "pill"
		end,
		function()
			ns.db.rangeEnabled = true
			ns.db.rangeStyle = "pill"
			if ns.db.rangePosition == "belowRight" or ns.db.rangePosition == "belowLeft" then
				ns.db.rangePosition = "above"
			end
		end)
	local pA = CreateFrame("Frame", nil, sPill)
	pA:SetSize(112, 18)
	pA:SetPoint("CENTER", sPill, "CENTER", 0, 15)
	SolidBox(pA, "BACKGROUND", 0.85, 0.22, 0.16, 0.96):SetAllPoints(pA)
	FrameOutline(pA, 0, 0, 0, 1)
	local pAT = pA:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	pAT:SetPoint("CENTER", pA, "CENTER", 0, 0)
	pAT:SetText("DEAD ZONE 5-8")
	DrawMiniCleanBar(sPill, -13, 168, 15, false, true, options.previewIcons)

	local _, sStrip = MakePresetCard(quickPane, x2, -290, cw, 158, "B. Full strip",
		"Same width as the bar: band left, yards right.",
		function()
			return ns.db.rangeEnabled and ns.db.rangeStyle == "strip"
		end,
		function()
			ns.db.rangeEnabled = true
			ns.db.rangeStyle = "strip"
			if ns.db.rangePosition == "belowRight" or ns.db.rangePosition == "belowLeft" or ns.db.rangePosition == "left" or ns.db.rangePosition == "right" then
				ns.db.rangePosition = "above"
			end
		end)
	local pB = CreateFrame("Frame", nil, sStrip)
	pB:SetSize(168, 15)
	pB:SetPoint("CENTER", sStrip, "CENTER", 0, 14)
	SolidBox(pB, "BACKGROUND", 0.85, 0.22, 0.16, 0.96):SetAllPoints(pB)
	FrameOutline(pB, 0, 0, 0, 1)
	local pBL = pB:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	pBL:SetPoint("LEFT", pB, "LEFT", 4, 0)
	pBL:SetText("DEAD ZONE")
	local pBR = pB:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	pBR:SetPoint("RIGHT", pB, "RIGHT", -4, 0)
	pBR:SetText("5-8 yd")
	DrawMiniCleanBar(sStrip, -11, 168, 15, false, true, options.previewIcons)

	local _, sWing = MakePresetCard(quickPane, x3, -290, cw, 158, "C. Side wing",
		"Compact side tag next to the bar (0 px vertical height).",
		function()
			return ns.db.rangeEnabled and ns.db.rangeStyle == "wing"
		end,
		function()
			ns.db.rangeEnabled = true
			ns.db.rangeStyle = "wing"
			if ns.db.rangePosition ~= "left" and ns.db.rangePosition ~= "right" and ns.db.rangePosition ~= "free" then
				ns.db.rangePosition = "left"
			end
		end)
	local pC = CreateFrame("Frame", nil, sWing)
	pC:SetSize(46, 22)
	pC:SetPoint("CENTER", sWing, "CENTER", -64, 0)
	SolidBox(pC, "BACKGROUND", 0.85, 0.22, 0.16, 0.96):SetAllPoints(pC)
	FrameOutline(pC, 0, 0, 0, 1)
	local pCT = pC:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	pCT:SetPoint("CENTER", pC, "CENTER", 0, 0)
	pCT:SetText("DEAD")
	local wBar = DrawMiniCleanBar(sWing, 0, 122, 16, false, true, options.previewIcons)
	wBar:ClearAllPoints()
	wBar:SetPoint("LEFT", pC, "RIGHT", 4, 0)

	local _, sGauge = MakePresetCard(quickPane, x4, -290, cw, 158, "D. Mini gauge",
		"Proportional 0-41 yd fill bar with dead-zone mark.",
		function()
			return ns.db.rangeEnabled and ns.db.rangeStyle == "gauge"
		end,
		function()
			ns.db.rangeEnabled = true
			ns.db.rangeStyle = "gauge"
			if ns.db.rangePosition == "belowRight" or ns.db.rangePosition == "belowLeft" then
				ns.db.rangePosition = "above"
			end
		end)
	local pD = CreateFrame("Frame", nil, sGauge)
	pD:SetSize(136, 17)
	pD:SetPoint("CENTER", sGauge, "CENTER", 0, 15)
	SolidBox(pD, "BACKGROUND", 0.06, 0.06, 0.08, 0.95):SetAllPoints(pD)
	local pDF = SolidBox(pD, "ARTWORK", 0.85, 0.22, 0.16, 0.95)
	pDF:SetPoint("TOPLEFT", pD, "TOPLEFT", 0, 0)
	pDF:SetPoint("BOTTOMLEFT", pD, "BOTTOMLEFT", 0, 0)
	pDF:SetWidth(28)
	FrameOutline(pD, 0, 0, 0, 1)
	local pDT = pD:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	pDT:SetPoint("CENTER", pD, "CENTER", 0, 0)
	pDT:SetText("DEAD ZONE")
	DrawMiniCleanBar(sGauge, -13, 168, 15, false, true, options.previewIcons)

	AddHeading(quickPane, 18, -462, "3. Quick options")
	local qBox = CreateFrame("Frame", nil, quickPane)
	qBox:SetSize(880, 134)
	qBox:SetPoint("TOPLEFT", quickPane, "TOPLEFT", 18, -488)
	SolidBox(qBox, "BACKGROUND", 0.07, 0.07, 0.09, 0.85):SetAllPoints(qBox)
	FrameOutline(qBox, 0.24, 0.26, 0.30, 0.9)

	AddCheckbox(qBox, 14, -12, "Range check enabled", "rangeEnabled", "Show reactive Forever range bands (Melee, Dead Zone, 8-35 yd, Max, Sniper, Out of Range).")
	AddCheckbox(qBox, 306, -12, "Sniper Shot 3 pips", "rangeSniperPips", "Show 3 gold charge pips beside the range indicator when Sniper Shot is active.")
	AddCheckbox(qBox, 598, -12, "Stop melee in Dead Zone", "rangeAutoMeleeStop", "Sets autoRangedCombat to 0 in Melee/Dead Zone and back to 1 outside.")

	AddCheckbox(qBox, 14, -42, "Show range when idle", "rangeWhenIdle", "Keep the range indicator visible before pulling.")
	AddCustomCheckbox(qBox, 306, -42, "Detach & drag range badge",
		function()
			return ns.db.rangePosition == "free"
		end,
		function(on)
			ns.db.rangePosition = on and "free" or "above"
		end,
		"Drag the range badge anywhere independently of the swing bar.")
	AddCustomCheckbox(qBox, 598, -42, "Classic text range style",
		function()
			return ns.db.rangeStyle == "text"
		end,
		function(on)
			ns.db.rangeStyle = on and "text" or "pill"
			if on then
				ns.db.rangePosition = "belowRight"
			elseif ns.db.rangePosition == "belowRight" or ns.db.rangePosition == "belowLeft" then
				ns.db.rangePosition = "above"
			end
		end,
		"Use the original small dot + text range readout instead of a framed badge.")

	AddCheckbox(qBox, 14, -72, "World map ammo vendors", "vendorPins", "Show arrow & bullet vendors on the world map.")
	AddCheckbox(qBox, 306, -72, "Minimap ammo vendors", "vendorMinimap", "Show nearby ammo vendors on the minimap (hidden in combat).")
	AddCustomCheckbox(qBox, 598, -72, "Use Aimed Shot icon",
		function()
			return ns.db.barIcon == "aimed"
		end,
		function(on)
			ns.db.barIcon = on and "aimed" or "autoshot"
		end,
		"Checked: Aimed Shot crosshair icon. Unchecked: equipped ranged weapon / Auto Shot icon.")

	local qHint = qBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	qHint:SetPoint("BOTTOMLEFT", qBox, "BOTTOMLEFT", 16, 12)
	qHint:SetText("Want exact bar size, fonts, colors, or timing options? Open the Customize tab above.")

	local resetPosition = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	resetPosition:SetSize(120, 22)
	resetPosition:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 14)
	resetPosition:SetText("Reset position")
	resetPosition:SetScript("OnClick", function()
		ns.ResetPosition()
		ns.OnSettingChanged()
	end)

	local resetAll = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	resetAll:SetSize(140, 22)
	resetAll:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 146, 14)
	resetAll:SetText("Reset all settings")
	resetAll:SetScript("OnClick", function()
		ns.ResetSaved()
		if frame.Refresh then
			frame:Refresh()
		end
		ns.OnSettingChanged()
	end)

	local styleGuide = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	styleGuide:SetSize(110, 22)
	styleGuide:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 294, 14)
	styleGuide:SetText("Style chooser")
	styleGuide:SetScript("OnClick", function()
		if ns.ShowUpdatePopup then
			ns.ShowUpdatePopup(true)
		end
	end)

	local done = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	done:SetSize(90, 22)
	done:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 14)
	done:SetText("Done")
	done:SetScript("OnClick", function()
		frame:Hide()
	end)

	local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	hint:SetPoint("BOTTOM", frame, "BOTTOM", 0, 42)
	hint:SetText("Drag the bar (or range badge when Detached) while this window is open.")

	local function NewColumn(x)
		return { frame = customPane, x = x, y = -70 }
	end

	local function Space(column, amount)
		column.y = column.y - amount
	end

	local function Heading(column, text)
		AddHeading(column.frame, column.x, column.y, text)
		column.y = column.y - 26
	end

	local function CheckRow(column, firstKey, firstLabel, firstTip, secondKey, secondLabel, secondTip)
		AddCheckbox(column.frame, column.x, column.y, firstLabel, firstKey, firstTip)
		if secondKey then
			AddCheckbox(column.frame, column.x + 140, column.y, secondLabel, secondKey, secondTip)
		end
		column.y = column.y - 24
	end

	local function Slider(column, key, label, minValue, maxValue, step, suffix)
		AddSlider(column.frame, column.x, column.y, label, key, minValue, maxValue, step, suffix)
		column.y = column.y - 40
	end

	local function Choice(column, label, key, list, tooltip)
		AddChoice(column.frame, column.x, column.y, label, key, list, tooltip)
		column.y = column.y - 46
	end

	local function Swatches(column, firstKey, firstLabel, firstAlpha, secondKey, secondLabel, secondAlpha)
		AddSwatch(column.frame, column.x, column.y, firstLabel, firstKey, firstAlpha)
		if secondKey then
			AddSwatch(column.frame, column.x + 140, column.y, secondLabel, secondKey, secondAlpha)
		end
		column.y = column.y - 26
	end

	local left = NewColumn(18)
	Heading(left, "Layout & size")
	Choice(left, "Layout", "layout", ns.LAYOUTS, "Clean shows only the main green-to-red bar with embedded icon, timer and ammo. Standard keeps the status line and stand-still bar.")
	Choice(left, "Bar icon", "barIcon", ns.BAR_ICONS, "Icon inside the left edge of the bar (equipped ranged weapon / Auto Shot, Aimed Shot crosshair, or off).")
	Slider(left, "width", "Length", 100, 500, 5)
	Slider(left, "barHeight", "Thickness", 4, 40, 1)
	Slider(left, "opacity", "Opacity", 20, 100, 5, "%")
	Slider(left, "windowExtra", "Stand-still window adjust", -200, 300, 10, " ms")
	Space(left, 4)
	Heading(left, "Timing")
	CheckRow(left, "addPing", "Add my ping to the window", "Your 'stopped moving' reaches the server one ping later, so the red window grows by your world latency. Used until the addon has measured your real stand-still time on a few shots.")
	CheckRow(left, "retryModel", "0.5 s retry", "A shot refused because you were still moving is tried again 0.5 s later: the bar waits for that retry instead of predicting a shot you cannot make.",
		"hasteWindup", "Haste wind-up", "Rapid Fire and Quick Shots shorten the 0.5 s wind-up, so the red window and the learned stand-still time shrink with it.")
	CheckRow(left, "meleeResetsRanged", "Melee restarts the timer", "A main-hand or off-hand swing starts a new Auto Shot swing, so the bar counts from that swing instead of waiting on a late shot.")
	CheckRow(left, "feignResetsRanged", "Feign Death restarts the timer", "Casting Feign Death restarts the Auto Shot swing.")
	Space(left, 4)
	Heading(left, "Ammo vendors on the map")
	CheckRow(left, "vendorPins", "World map", "Every NPC that sells arrows or bullets, coloured by faction. Hover for what they sell, click for a waypoint.",
		"vendorMinimap", "Minimap", "The same vendors on the minimap when they are near you. Hidden in combat. Click one for a waypoint.")
	CheckRow(left, "vendorContinent", "Continent maps", "Also show them, smaller, on Kalimdor and the Eastern Kingdoms.",
		"vendorNeutral", "|cffffd140Neutral|r", "Goblin towns, Argent Dawn, Cenarion Circle and the like: open to both sides.")
	CheckRow(left, "vendorOtherFaction", "Other faction", "Also show the other side's vendors. They will not sell to you. Your own side is always shown.")
	Space(left, 2)
	Choice(left, "Ammo type", "vendorAmmo", ns.VENDOR_AMMO_MODES)

	local middle = NewColumn(320)
	Heading(middle, "Text")
	Choice(middle, "Font", "font", ns.FONTS)
	Choice(middle, "Style", "outline", ns.OUTLINES)
	Slider(middle, "fontSize", "Font size", 8, 28, 1)
	Slider(middle, "smallFontSize", "Small font size (info, range)", 6, 20, 1)
	Space(middle, 10)
	Heading(middle, "Colors")
	Swatches(middle, "move", "Move", false, "stand", "Stand still", false)
	Swatches(middle, "zone", "Window", true, "track", "Background", true)
	Swatches(middle, "text", "Countdown", false, "melee", "Melee", false)
	Space(middle, 8)
	Choice(middle, "Bar texture", "texture", ns.TEXTURES)

	local right = NewColumn(622)
	Heading(right, "Show")
	CheckRow(right, "showStatus", "Status text", "MOVE / STAND STILL / STOP.", "showCountdown", "Countdown", "Seconds left in the current phase.")
	CheckRow(right, "showSpeed", "Weapon speed", "Your ranged speed from the last shot, haste included.",
		"showShots", "Shots to kill", "Estimated Auto Shots to kill your target: its health divided by your average shot (armor and crits left out). Shown only when the game lets addons read the target's health; /hsf probe tells you.")
	CheckRow(right, "showSpark", "Spark", nil, "showFlash", "Flash on shot", nil)
	CheckRow(right, "showBorder", "Border", nil, "gradient", "Gradient fill", nil)
	CheckRow(right, "showMelee", "Melee & too close", "In melee range the bar stays up: while you swing it times your melee swings (MELEE, handy for Raptor Strike); otherwise it tells you to back off (TOO CLOSE).",
		"showStandBar", "Stand-still bar", "A slim second bar under the main one. Red: stand still; it fills from the moment you must stand (or the moment you stop, if you stop late) and is full as the arrow or bullet leaves. Then it turns solid green: the shot is away, move. Grey once you are moving. The time is measured on your own shots; /hsf timing shows it. Colours follow Move and Stand still.")
	Space(right, 6)
	Choice(right, "Ammo", "ammoDisplay", ns.AMMO_MODES)
	Space(right, 10)
	Heading(right, "Range check")
	CheckRow(right, "rangeEnabled", "Enabled", "Reactive Forever range bands: Melee, Dead Zone, 10-35 yd, Max Range, Sniper Shot, Hunter's Mark, Out of Range.",
		"rangeText", "Show band label", "Show MELEE / DEAD ZONE / MAX RANGE / OUT OF RANGE. Off: yards only.")
	CheckRow(right, "rangeCombatOnly", "Only in combat", nil,
		"rangeWhenIdle", "When idle", "Also show it while Auto Shot is off, so you can check range before you pull.")
	CheckRow(right, "rangeSniperPips", "Sniper Shot pips", "Show 3 gold pips beside the range indicator for Sniper Shot charges (3 shots or 10 s).",
		"rangeAutoMeleeStop", "Stop melee in DZ", "Sets autoRangedCombat to 0 in Melee or Dead Zone and back to 1 outside, preventing accidental melee auto-swap.")
	Space(right, 6)
	Choice(right, "Style", "rangeStyle", ns.RANGE_STYLES)
	Choice(right, "Position", "rangePosition", ns.RANGE_POSITIONS)
	Choice(right, "Display", "rangeDistance", ns.DISTANCE_MODES)

	SelectTab("quick")

	function frame:Refresh()
		local iconTex = PreviewIconTexture()
		for _, ic in ipairs(options.previewIcons) do
			ic:SetTexture(iconTex)
			ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
		for _, refresh in ipairs(options.refreshers) do
			pcall(refresh)
		end
		ns.OnSettingChanged()
	end

	return frame
end

function ns.OpenOptions()
	if not ns.db then
		return
	end
	local frame = BuildWindow()
	ns.SetDemo(true)
	frame:Refresh()
	frame:Show()
	if type(frame.Raise) == "function" then
		frame:Raise()
	end
end

function ns.CloseOptions()
	if options.frame then
		options.frame:Hide()
	end
end

function ns.ToggleOptions()
	if options.frame and type(options.frame.IsShown) == "function" and options.frame:IsShown() then
		ns.CloseOptions()
	else
		ns.OpenOptions()
	end
end

local function BuildUpdatePopup()
	if options.welcome then
		return options.welcome
	end

	local frame
	for _, template in ipairs({ "DefaultPanelFlatTemplate", "BasicFrameTemplateWithInset" }) do
		local ok, created = pcall(CreateFrame, "Frame", "HunterSwingForeverWelcome", UIParent, template)
		if ok and created then
			frame = created
			break
		end
	end
	if not frame or not (frame.NineSlice or frame.Bg or frame.Inset) then
		frame = CreateFrame("Frame", "HunterSwingForeverWelcome", UIParent)
		local bg = SolidBox(frame, "BACKGROUND", 0.06, 0.06, 0.07, 0.96)
		bg:SetAllPoints(frame)
	end
	options.welcome = frame

	frame:SetSize(580, 412)
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		self:StartMoving()
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
	end)

	local title = "Hunter Swing Forever — What's New"
	if type(frame.SetTitle) == "function" then
		frame:SetTitle(title)
	elseif frame.TitleContainer and frame.TitleContainer.TitleText then
		frame.TitleContainer.TitleText:SetText(title)
	elseif frame.TitleText then
		frame.TitleText:SetText(title)
	else
		local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		fs:SetPoint("TOP", frame, "TOP", 0, -6)
		fs:SetText(title)
	end

	if not frame.CloseButton then
		local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	end

	local escapeList = _G.UISpecialFrames
	if type(escapeList) == "table" and type(tinsert) == "function" then
		tinsert(escapeList, "HunterSwingForeverWelcome")
	end

	frame:SetScript("OnHide", function()
		if ns.db then
			ns.db.whatsNewSeen = ns.WHATS_NEW_VERSION
		end
	end)

	local heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", frame, "TOPLEFT", 22, -38)
	heading:SetText("New Clean HUD & Reactive Forever Range Check")

	local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	subtitle:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6)
	subtitle:SetWidth(536)
	subtitle:SetJustifyH("LEFT")
	subtitle:SetText("Faster 20 Hz Forever range bands (Melee, Dead Zone, 8-35 yd, Max, Sniper + 3 pips, Out of Range) are now live. Your current Classic setup is untouched — pick the layout you prefer:")

	local function MakeCard(x, titleText, badgeText, borderR, borderG, borderB)
		local card = CreateFrame("Frame", nil, frame)
		card:SetSize(262, 224)
		card:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -104)
		local bg = SolidBox(card, "BACKGROUND", 0.08, 0.08, 0.10, 0.92)
		bg:SetAllPoints(card)
		FrameOutline(card, borderR, borderG, borderB, 0.9)

		local ct = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		ct:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -10)
		ct:SetText(titleText)

		if badgeText then
			local badge = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			badge:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -11)
			badge:SetText("|cff5cd178" .. badgeText .. "|r")
		end

		local stage = CreateFrame("Frame", nil, card)
		stage:SetSize(238, 86)
		stage:SetPoint("TOP", card, "TOP", 0, -32)
		local sbg = SolidBox(stage, "BACKGROUND", 0.12, 0.11, 0.10, 1)
		sbg:SetAllPoints(stage)
		FrameOutline(stage, 0.22, 0.22, 0.24, 1)

		local desc = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		desc:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 2, -10)
		desc:SetWidth(234)
		desc:SetJustifyH("LEFT")
		return card, stage, desc
	end

	local classicCard, classicStage, classicDesc = MakeCard(20, "Classic HUD", "Current", 0.30, 0.32, 0.36)
	classicDesc:SetText("Keeps the original HSF look: status text above, slim stand-still bar below, weapon speed, shots-to-kill, and classic range text.")

	local cBar = CreateFrame("Frame", nil, classicStage)
	cBar:SetSize(188, 10)
	cBar:SetPoint("CENTER", classicStage, "CENTER", 0, 2)
	local cTrack = SolidBox(cBar, "BACKGROUND", 0.07, 0.07, 0.08, 1)
	cTrack:SetAllPoints(cBar)
	local cZone = SolidBox(cBar, "BACKGROUND", 0.42, 0.11, 0.08, 0.95)
	cZone:SetPoint("TOPRIGHT", cBar, "TOPRIGHT", 0, 0)
	cZone:SetPoint("BOTTOMRIGHT", cBar, "BOTTOMRIGHT", 0, 0)
	cZone:SetWidth(46)
	local cFill = SolidBox(cBar, "ARTWORK", 0.36, 0.82, 0.47, 1)
	cFill:SetPoint("TOPLEFT", cBar, "TOPLEFT", 0, 0)
	cFill:SetPoint("BOTTOMLEFT", cBar, "BOTTOMLEFT", 0, 0)
	cFill:SetWidth(114)
	FrameOutline(cBar, 0, 0, 0, 1)

	local cStatus = classicStage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	cStatus:SetPoint("BOTTOMLEFT", cBar, "TOPLEFT", 0, 3)
	cStatus:SetText("|cff5cd178MOVE|r")
	local cTimer = classicStage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	cTimer:SetPoint("BOTTOMRIGHT", cBar, "TOPRIGHT", 0, 3)
	cTimer:SetText("|cff63d47b84%|r  1.1")

	local cStand = CreateFrame("Frame", nil, classicStage)
	cStand:SetSize(188, 4)
	cStand:SetPoint("TOPLEFT", cBar, "BOTTOMLEFT", 0, -3)
	local cStandFill = SolidBox(cStand, "ARTWORK", 0.36, 0.82, 0.47, 1)
	cStandFill:SetAllPoints(cStand)
	FrameOutline(cStand, 0, 0, 0, 1)

	local cInfo = classicStage:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	cInfo:SetPoint("TOPLEFT", cStand, "BOTTOMLEFT", 0, -4)
	cInfo:SetText("2.90s  ~4 shots")
	local cRange = classicStage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	cRange:SetPoint("TOPRIGHT", cStand, "BOTTOMRIGHT", 0, -4)
	cRange:SetText("|cffffaa33Too close 5-8 yd|r")

	local keepBtn = CreateFrame("Button", nil, classicCard, "UIPanelButtonTemplate")
	keepBtn:SetSize(166, 24)
	keepBtn:SetPoint("BOTTOM", classicCard, "BOTTOM", 0, 12)
	keepBtn:SetText("Keep Classic")
	keepBtn:SetScript("OnClick", function()
		if ns.db then
			ns.db.whatsNewSeen = ns.WHATS_NEW_VERSION
		end
		frame:Hide()
	end)

	local cleanCard, cleanStage, cleanDesc = MakeCard(298, "Clean + Range Pill", "NEW", 0.36, 0.82, 0.47)
	cleanDesc:SetText("Single sleek bar with your weapon / Auto Shot icon, inside ammo & timer, no bottom clutter, and a high-visibility range pill above.")

	local nPill = CreateFrame("Frame", nil, cleanStage)
	nPill:SetSize(124, 19)
	nPill:SetPoint("CENTER", cleanStage, "CENTER", 0, 15)
	local nPillBg = SolidBox(nPill, "BACKGROUND", 0.85, 0.22, 0.16, 0.96)
	nPillBg:SetAllPoints(nPill)
	FrameOutline(nPill, 0, 0, 0, 1)
	local nPillText = nPill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	nPillText:SetPoint("CENTER", nPill, "CENTER", 0, 0)
	nPillText:SetText("DEAD ZONE  5-8 yd")

	local nBar = CreateFrame("Frame", nil, cleanStage)
	nBar:SetSize(192, 18)
	nBar:SetPoint("CENTER", cleanStage, "CENTER", 0, -14)
	local nTrack = SolidBox(nBar, "BACKGROUND", 0.07, 0.07, 0.08, 1)
	nTrack:SetAllPoints(nBar)
	local nIcon = nBar:CreateTexture(nil, "ARTWORK")
	nIcon:SetSize(18, 18)
	nIcon:SetPoint("TOPLEFT", nBar, "TOPLEFT", 0, 0)
	nIcon:SetTexture(PreviewIconTexture())
	nIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	frame.cleanPreviewIcon = nIcon
	local nIconDiv = SolidBox(nBar, "OVERLAY", 0, 0, 0, 1)
	nIconDiv:SetPoint("TOPLEFT", nBar, "TOPLEFT", 18, 0)
	nIconDiv:SetPoint("BOTTOMLEFT", nBar, "BOTTOMLEFT", 18, 0)
	nIconDiv:SetWidth(1)
	local nZone = SolidBox(nBar, "BACKGROUND", 0.48, 0.11, 0.08, 0.95)
	nZone:SetPoint("TOPRIGHT", nBar, "TOPRIGHT", 0, 0)
	nZone:SetPoint("BOTTOMRIGHT", nBar, "BOTTOMRIGHT", 0, 0)
	nZone:SetWidth(44)
	local nFill = SolidBox(nBar, "ARTWORK", 0.36, 0.82, 0.47, 1)
	nFill:SetPoint("TOPLEFT", nBar, "TOPLEFT", 19, 0)
	nFill:SetPoint("BOTTOMLEFT", nBar, "BOTTOMLEFT", 19, 0)
	nFill:SetWidth(100)
	FrameOutline(nBar, 0, 0, 0, 1)
	local nAmmo = nBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	nAmmo:SetPoint("LEFT", nBar, "LEFT", 24, 0)
	nAmmo:SetText("|cffd6f5dd84%|r")
	local nTimer = nBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	nTimer:SetPoint("RIGHT", nBar, "RIGHT", -5, 0)
	nTimer:SetText("1.1")

	local cleanBtn = CreateFrame("Button", nil, cleanCard, "UIPanelButtonTemplate")
	cleanBtn:SetSize(182, 24)
	cleanBtn:SetPoint("BOTTOM", cleanCard, "BOTTOM", 0, 12)
	cleanBtn:SetText("Switch to Clean + Pill")
	cleanBtn:SetScript("OnClick", function()
		ns.ApplyCleanPreset()
		if ns.db then
			ns.db.whatsNewSeen = ns.WHATS_NEW_VERSION
		end
		if options.frame and options.frame.Refresh then
			options.frame:Refresh()
		else
			ns.OnSettingChanged()
		end
		frame:Hide()
		ns.Print("Clean + Range Pill layout enabled. Customize anytime with /hsf.")
	end)

	local footer = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 22, 48)
	footer:SetWidth(536)
	footer:SetJustifyH("LEFT")
	footer:SetText("Tip: You can pick any range style (Pill, Strip, Wing, Gauge, Classic text), detach and drag the range badge, or toggle ammo/timer anytime in /hsf.")

	local openOpts = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	openOpts:SetSize(120, 22)
	openOpts:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 14)
	openOpts:SetText("Customize (/hsf)")
	openOpts:SetScript("OnClick", function()
		if ns.db then
			ns.db.whatsNewSeen = ns.WHATS_NEW_VERSION
		end
		frame:Hide()
		ns.OpenOptions()
	end)

	return frame
end

function ns.ShowUpdatePopup(force)
	if not ns.db then
		return
	end
	if not force then
		if not ns.isHunter then
			return
		end
		if (tonumber(ns.db.whatsNewSeen) or 0) >= ns.WHATS_NEW_VERSION then
			return
		end
	end
	if type(InCombatLockdown) == "function" then
		local ok, locked = pcall(InCombatLockdown)
		if ok and locked == true then
			options.pendingPopup = true
			return
		end
	end
	options.pendingPopup = false
	local frame = BuildUpdatePopup()
	if frame.cleanPreviewIcon then
		frame.cleanPreviewIcon:SetTexture(PreviewIconTexture())
		frame.cleanPreviewIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	frame:Show()
	if type(frame.Raise) == "function" then
		frame:Raise()
	end
end

function ns.TryPendingUpdatePopup()
	if options.pendingPopup then
		ns.ShowUpdatePopup(false)
	end
end

function ns.ScheduleUpdatePopup()
	if options.welcomeScheduled or not ns.db or not ns.isHunter then
		return
	end
	if (tonumber(ns.db.whatsNewSeen) or 0) >= ns.WHATS_NEW_VERSION then
		return
	end
	options.welcomeScheduled = true
	if C_Timer and type(C_Timer.After) == "function" then
		C_Timer.After(1.5, function()
			ns.ShowUpdatePopup(false)
		end)
	else
		ns.ShowUpdatePopup(false)
	end
end

local function BuildBlizzardPage()
	if options.page then
		return options.page
	end
	local supported = type(_G.Settings) == "table"
		and type(Settings.RegisterCanvasLayoutCategory) == "function"
		and type(Settings.RegisterAddOnCategory) == "function"
	if not supported then
		return nil
	end

	local page = CreateFrame("Frame", nil, UIParent)
	page.name = "Hunter Swing Forever"
	options.page = page

	local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -16)
	title:SetText("Hunter Swing Forever")

	local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
	button:SetSize(160, 24)
	button:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
	button:SetText("Open settings")
	button:SetScript("OnClick", function()
		ns.OpenOptions()
	end)

	local hint = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -8)
	hint:SetText("Size, fonts, colours and the range check. Also: /hsf")

	local category = Settings.RegisterCanvasLayoutCategory(page, "Hunter Swing Forever")
	Settings.RegisterAddOnCategory(category)
	options.category = category
	return page
end

local okPage = pcall(BuildBlizzardPage)
if not okPage then
	options.page = nil
end
