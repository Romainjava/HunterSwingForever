local ADDON, ns = ...

local options = {
	refreshers = {},
}
ns.options = options

-- Confirmation dialogs: import, unsaved changes on close, and unsaved changes on config switch.
function ns.RegisterProfileDialogs()
	if type(StaticPopupDialogs) ~= "table" then
		return
	end
	if not StaticPopupDialogs.HSF_IMPORT_CONFIG then
		-- Confirmation for an import pasted on the Configs page. data carries the
		-- decoded settings, so the dialog itself never touches the raw string.
		StaticPopupDialogs.HSF_IMPORT_CONFIG = {
			text = "Overwrite Config %s with the imported settings?",
			button1 = _G.YES or "Yes",
			button2 = _G.NO or "No",
			OnAccept = function(_, data)
				if type(data) ~= "table" or type(data.settings) ~= "table" then
					return
				end
				if type(ns.ImportProfileSettings) ~= "function" then
					ns.Print("Import is not available in this version yet.")
					return
				end
				local index = tonumber(data.index) or 1
				if not ns.ImportProfileSettings(index, data.settings) then
					ns.Print("Import failed: those settings could not be applied.")
					return
				end
				local count = 0
				for _ in pairs(data.settings) do
					count = count + 1
				end
				local dropped = type(data.report) == "table" and tonumber(data.report.dropped) or 0
				ns.Print(string.format("Imported %d settings into Config %d (%d ignored).", count, index, dropped))
				if options.closeShare then
					options.closeShare()
				end
				if options.frame and options.frame.Refresh then
					options.frame:Refresh()
				end
			end,
			timeout = 0,
			whileDead = true,
			hideOnEscape = true,
			preferredIndex = 3,
		}
	end
	if not StaticPopupDialogs.HSF_UNSAVED_CHANGES then
		StaticPopupDialogs.HSF_UNSAVED_CHANGES = {
			text = "You have unsaved changes.\nSave them before closing?",
			button1 = "Save",
			button2 = "Don't save",
			OnAccept = function()
				if type(ns.SaveActiveProfile) == "function" then
					ns.SaveActiveProfile()
				end
				if options.finishClose then
					options.finishClose()
				end
			end,
			OnCancel = function(_, data, reason)
				if reason == "clicked" then
					if type(ns.RevertActiveProfile) == "function" then
						ns.RevertActiveProfile()
					end
					if options.finishClose then
						options.finishClose()
					end
				elseif type(data) == "table" and data.wasHidden and options.frame then
					-- Escaped out of the dialog after Escape hid the options frame:
					-- bring the options window back so edits are never stranded.
					options.frame:Show()
				end
			end,
			timeout = 0,
			whileDead = true,
			hideOnEscape = true,
			preferredIndex = 3,
		}
	end
	if not StaticPopupDialogs.HSF_UNSAVED_SWITCH then
		StaticPopupDialogs.HSF_UNSAVED_SWITCH = {
			text = "You have unsaved changes in Config %s.\nSave them before switching?",
			button1 = "Save",
			button2 = "Don't save",
			OnAccept = function(_, data)
				if type(data) ~= "table" or data.source ~= ns.ActiveProfile() then
					return
				end
				ns.SwitchProfile(data.target, true)
			end,
			OnCancel = function(_, data, reason)
				if reason ~= "clicked" or type(data) ~= "table" or data.source ~= ns.ActiveProfile() then
					return
				end
				ns.SwitchProfile(data.target, false)
			end,
			timeout = 0,
			whileDead = true,
			hideOnEscape = true,
			preferredIndex = 3,
		}
	end
end

-- Buttons and slash commands share the same decision, even before /hsf opens.
function ns.RequestProfileSwitch(index)
	local source = ns.ActiveProfile()
	if source == index then return false end
	if not ns.HasUnsavedChanges() then
		return ns.SwitchProfile(index)
	end
	ns.RegisterProfileDialogs()
	if type(StaticPopup_Show) == "function" and type(StaticPopupDialogs) == "table"
		and StaticPopupDialogs.HSF_UNSAVED_SWITCH then
		StaticPopup_Show("HSF_UNSAVED_SWITCH", tostring(source), nil, { source = source, target = index })
	else
		ns.Print("Save or discard your changes in /hsf before switching configs.")
	end
	return false
end

-- Called by ns.SwitchProfile / ns.SaveActiveProfile / ns.RevertActiveProfile: keep UI in sync.
function ns.OnProfileChanged()
	if options.refreshActiveProfile then
		options.refreshActiveProfile()
	end
	if options.refreshSaveButton then
		options.refreshSaveButton()
	end
	if options.frame and options.frame.Refresh then
		options.frame:Refresh()
	end
end

-- Called by ns.OnSettingChanged and bar drag saves while options are open.
function ns.OnOptionsSettingChanged()
	if options.refreshMeleeControls then
		options.refreshMeleeControls()
	end
	if options.refreshSaveButton then
		options.refreshSaveButton()
	end
end

local COLUMN_WIDTH = 276

-- A tooltip body may be a function, so a row can add a line that depends on
-- another setting ("Only for Outline + hard shadow" on the shadow offset).
local function TooltipText(value)
	if type(value) ~= "function" then
		return value
	end
	local ok, text = pcall(value)
	if not ok then
		return nil
	end
	return text
end

local function AttachTooltip(widget, titleText, bodyText)
	if not bodyText then
		return
	end
	if type(widget.HookScript) ~= "function" then
		return
	end
	-- Kept on the widget so the row audit (and /hsf probe style debugging) can
	-- see what each control actually explains.
	widget.hsfTooltipTitle = titleText
	widget.hsfTooltipBody = bodyText
	widget:HookScript("OnEnter", function(self)
		local tip = _G.GameTooltip
		if not tip then
			return
		end
		local body = TooltipText(bodyText)
		if not body then
			return
		end
		tip:SetOwner(self, "ANCHOR_RIGHT")
		if titleText then
			tip:AddLine(titleText, 1, 1, 1)
		end
		tip:AddLine(body, nil, nil, nil, true)
		tip:Show()
	end)
	widget:HookScript("OnLeave", function()
		local tip = _G.GameTooltip
		if tip then
			tip:Hide()
		end
	end)
end

-- A FontString takes no mouse events, so every option name gets a thin invisible
-- overlay over its text: hovering shows the tooltip, and for checkboxes clicking
-- the label also toggles the checkbox. Never placed over an already clickable button.
local function AttachLabelTooltip(parent, label, titleText, bodyText, clickTarget)
	if not bodyText or not label then
		return nil
	end
	local region
	if clickTarget and type(clickTarget.Click) == "function" then
		region = CreateFrame("Button", nil, parent)
		region:SetPoint("TOPLEFT", label, "TOPLEFT", 0, 2)
		region:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 2, -2)
		region:SetScript("OnClick", function()
			clickTarget:Click()
		end)
	else
		region = CreateFrame("Frame", nil, parent)
		region:SetPoint("TOPLEFT", label, "TOPLEFT", 0, 2)
		region:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 2, -2)
		if type(region.SetMouseMotionEnabled) == "function" and type(region.SetMouseClickEnabled) == "function" then
			region:SetMouseMotionEnabled(true)
			region:SetMouseClickEnabled(false)
		elseif type(region.EnableMouseMotion) == "function" then
			region:EnableMouseMotion(true)
		else
			region:EnableMouse(true)
		end
	end
	AttachTooltip(region, titleText, bodyText)
	return region
end

-- Keys owned by the bar side (Bar.lua / Defaults.lua). The fallbacks keep the
-- tooltips and the Default buttons honest while that side is landing, and are
-- never used once ns.DEFAULTS carries the key.
local FALLBACK_DEFAULTS = {
	borderSize = 0,
	shadowOffset = 0,
	idleOpacity = 40,
	barShow = "active",
}

local DEFAULT_PREFIX = "Default: "

local function Preset(key)
	local preset = ns.DEFAULTS and ns.DEFAULTS[key]
	if preset ~= nil then
		return preset
	end
	return FALLBACK_DEFAULTS[key]
end

-- Every option tooltip ends on its default value: "Default: 40 %".
local function WithDefault(body, defaultText)
	if defaultText == nil then
		return body
	end
	local line = DEFAULT_PREFIX .. defaultText
	if type(body) == "function" then
		return function()
			local text = TooltipText(body)
			if not text then
				return nil
			end
			return text .. "\n" .. line
		end
	end
	if not body then
		return nil
	end
	return body .. "\n" .. line
end

local function NumberDefault(value, suffix, valueFormat)
	if type(value) ~= "number" then
		return nil
	end
	if valueFormat then
		local ok, text = pcall(valueFormat, value)
		if ok and text then
			return text
		end
	end
	return tostring(math.floor(value + 0.5)) .. (suffix or "")
end

local function DefaultBooleanText(value)
	if type(value) == "boolean" then
		return value and "on" or "off"
	end
	if type(value) == "number" then
		return tostring(value)
	end
	return nil
end

-- Called by ns.FontChoices whenever the font list changes (a LibSharedMedia
-- addon loaded or removed): the dropdown label and any open list follow.
function ns.OnFontListChanged()
	if options.refreshFontList then
		options.refreshFontList()
	end
	-- A font that came or went changes the pictures too.
	if options.paintPreviews then
		options.paintPreviews()
	end
end

local function AddHeading(parent, x, y, text, width)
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
	line:SetSize(width or COLUMN_WIDTH, 1)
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
	check.hsfKey = key
	options.refreshers[#options.refreshers + 1] = check.Refresh
	AttachTooltip(check, labelText, tooltip)
	local hits = { controls = { check } }
	hits.label = AttachLabelTooltip(parent, label, labelText, tooltip, check)
	return check, label, hits
end

local function AddSlider(parent, x, y, labelText, key, minValue, maxValue, step, suffix, width, tooltip, valueFormat)
	local contentWidth = width or COLUMN_WIDTH
	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	label:SetText(labelText)

	local function Hits(control)
		local hits = { controls = { control } }
		hits.label = AttachLabelTooltip(parent, label, labelText, tooltip)
		return hits
	end

	local function Format(value)
		if valueFormat then
			return valueFormat(value)
		end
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
		modern:SetSize(contentWidth - 44, 20)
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
		modern.hsfKey = key
		AttachTooltip(modern, labelText, tooltip)
		return modern, label, Hits(modern)
	end
	if okModern and modern and type(modern.Hide) == "function" then
		modern:Hide()
	end

	local valueText = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	valueText:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + contentWidth - 4, y)
	valueText:SetJustifyH("RIGHT")

	local okClassic, slider = pcall(CreateFrame, "Slider", nil, parent, "OptionsSliderTemplate")
	if not (okClassic and slider) then
		slider = CreateFrame("Slider", nil, parent)
	end
	slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 2, y - 16)
	slider:SetSize(contentWidth - 8, 16)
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
	slider.hsfKey = key
	AttachTooltip(slider, labelText, tooltip)
	return slider, label, Hits(slider)
end

local function AddStepper(parent, x, y, labelText, key, list, width, tooltip)
	local contentWidth = width or COLUMN_WIDTH
	local title
	if labelText then
		title = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
		title:SetText(labelText)
	end

	local prev = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	prev:SetSize(28, 22)
	prev:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 15)
	prev:SetText("<")

	local next = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	next:SetSize(28, 22)
	next:SetPoint("TOPLEFT", parent, "TOPLEFT", x + contentWidth - 28, y - 15)
	next:SetText(">")

	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("TOP", parent, "TOPLEFT", x + contentWidth / 2, y - 20)
	label:SetWidth(contentWidth - 64)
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
	AttachTooltip(prev, labelText, tooltip)
	AttachTooltip(next, labelText, tooltip)
	prev.hsfKey = key
	next.hsfKey = key
	local hits = { controls = { prev, next } }
	hits.label = AttachLabelTooltip(parent, title, labelText, tooltip)
	if not hits.label then
		hits.label = AttachLabelTooltip(parent, label, labelText, tooltip)
	end
	return label, hits
end

local function AddChoice(parent, x, y, labelText, key, list, tooltip, width)
	local contentWidth = width or COLUMN_WIDTH
	local dropdown
	local ok, created = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	if ok and created then
		dropdown = created
	end
	if not dropdown then
		local label, hits = AddStepper(parent, x, y, labelText, key, list, contentWidth, tooltip)
		return label, nil, hits
	end

	local title
	if labelText then
		title = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
		title:SetText(labelText)
	end

	dropdown:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 15)
	dropdown:SetSize(contentWidth - 6, 26)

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
	dropdown.hsfKey = key
	AttachTooltip(dropdown, labelText, tooltip)
	local hits = { controls = { dropdown } }
	hits.label = AttachLabelTooltip(parent, title, labelText, tooltip)
	return dropdown, title, hits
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

local function AddSwatch(parent, x, y, labelText, key, withAlpha, tooltip)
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
	button.hsfKey = key
	options.refreshers[#options.refreshers + 1] = button.Refresh
	button.Refresh()
	AttachTooltip(button, labelText, tooltip)
	local hits = { controls = { button } }
	hits.label = AttachLabelTooltip(parent, label, labelText, tooltip)
	return button, label, hits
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
	if check.Text then
		check.Text:SetText("")
	end
	-- Own label in the same font as the plain checkbox rows: the template's
	-- small yellow text made these three rows look like a different kind of
	-- option.
	local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("LEFT", check, "RIGHT", 4, 0)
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
		AttachLabelTooltip(parent, text, label, tooltip, check)
	end
	options.refreshers[#options.refreshers + 1] = function()
		check:SetChecked(getter() and true or false)
	end
	return check
end

-- Two labelled buttons in one row, gold on the active one: the same look as the
-- Configs page selector. Every spec carries label, width, title, tooltip,
-- isActive() and onClick().
local function MakeSegmented(parent, height, specs)
	local total = 0
	for index = 1, #specs do
		total = total + specs[index].width + (index > 1 and 4 or 0)
	end
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(total, height)

	local parts = {}
	local x = 0
	for index = 1, #specs do
		local spec = specs[index]
		local button = CreateFrame("Button", nil, holder)
		button:SetSize(spec.width, height)
		button:SetPoint("TOPLEFT", holder, "TOPLEFT", x, 0)
		x = x + spec.width + 4
		local bg = SolidBox(button, "BACKGROUND", 0.07, 0.07, 0.09, 0.9)
		bg:SetAllPoints(button)
		FrameOutline(button, 0.28, 0.30, 0.34, 0.95)
		local accent = SolidBox(button, "OVERLAY", 1, 0.82, 0, 1)
		accent:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
		accent:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
		accent:SetWidth(3)
		local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("CENTER", button, "CENTER", 0, 0)
		text:SetText(spec.label)
		button:SetScript("OnClick", function()
			spec.onClick()
		end)
		AttachTooltip(button, spec.title, spec.tooltip)
		parts[#parts + 1] = { bg = bg, accent = accent, text = text }
	end

	local function Refresh()
		for index = 1, #specs do
			local part = parts[index]
			if specs[index].isActive() then
				part.text:SetTextColor(1, 0.82, 0)
				SetBoxTint(part.bg, 1, 0.82, 0, 0.10)
				part.accent:Show()
			else
				part.text:SetTextColor(0.82, 0.82, 0.82)
				SetBoxTint(part.bg, 0.07, 0.07, 0.09, 0.9)
				part.accent:Hide()
			end
		end
	end
	options.refreshers[#options.refreshers + 1] = Refresh
	Refresh()
	return holder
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

-- Border-aware mini bar used by the Customize preview strip and the picture cards.
-- Reuses the geometry and proportions of DrawMiniCleanBar, but the outline thickness
-- follows db.borderStyle instead of the fixed 1 px hairline.
local BORDER_THICKNESS = {
	fine = 1,
	outline = 3,
	shadow = 3,
	blocks = 4,
}

local LAYOUT_SHORT_NAMES = {
	clean = "Clean",
	standard = "Standard",
	row = "Horizontal",
	vertical = "Vertical",
}

-- ns.BAR_SHOW is owned by the bar side; the copy keeps this file usable if the
-- list has not landed yet (the values are the contract).
local BAR_SHOW_LIST = ns.BAR_SHOW or {
	{ label = "While active", value = "active" },
	{ label = "In combat", value = "combat" },
	{ label = "Always", value = "always" },
}

local function NewMiniBar(parent)
	local bar = { edges = {} }
	local barFrame = CreateFrame("Frame", nil, parent)
	bar.frame = barFrame
	bar.shadow = SolidBox(parent, "BACKGROUND", 0, 0, 0, 0.6)
	bar.track = SolidBox(barFrame, "BACKGROUND", 0.07, 0.07, 0.08, 1)
	bar.track:SetAllPoints(barFrame)
	bar.zone = SolidBox(barFrame, "BACKGROUND", 0.48, 0.11, 0.08, 0.95)
	bar.fill = SolidBox(barFrame, "ARTWORK", 0.36, 0.82, 0.47, 1)
	bar.icon = barFrame:CreateTexture(nil, "ARTWORK")
	bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	bar.divider = SolidBox(barFrame, "OVERLAY", 0, 0, 0, 1)
	for index = 1, 4 do
		bar.edges[index] = SolidBox(barFrame, "OVERLAY", 0, 0, 0, 1)
	end
	bar.ammo = barFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bar.timer = barFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bar.status = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bar.stand = CreateFrame("Frame", nil, parent)
	bar.standFill = SolidBox(bar.stand, "ARTWORK", 0.36, 0.82, 0.47, 1)
	bar.standFill:SetAllPoints(bar.stand)
	return bar
end

local function HideMiniBar(bar)
	bar.frame:Hide()
	bar.shadow:Hide()
	bar.status:Hide()
	bar.stand:Hide()
end

local function LayoutMiniBar(bar, stage, spec)
	local barFrame = bar.frame
	local width = spec.width or 180
	local height = spec.height or 14
	local border = spec.border or "fine"
	local thickness = BORDER_THICKNESS[border] or 1

	barFrame:ClearAllPoints()
	barFrame:SetPoint("CENTER", stage, "CENTER", spec.x or 0, spec.y or 0)
	barFrame:SetSize(width, height)
	barFrame:Show()

	local iconWidth = 0
	local gap = 0
	if spec.icon then
		iconWidth = height
		gap = (border == "blocks") and 5 or 1
	end
	if iconWidth > 0 then
		bar.icon:SetTexture(PreviewIconTexture())
		bar.icon:ClearAllPoints()
		bar.icon:SetPoint("TOPLEFT", barFrame, "TOPLEFT", 0, 0)
		bar.icon:SetSize(iconWidth, height)
		bar.icon:Show()
	else
		bar.icon:Hide()
	end
	bar.divider:ClearAllPoints()
	bar.divider:SetPoint("TOPLEFT", barFrame, "TOPLEFT", iconWidth, 0)
	bar.divider:SetSize(gap, height)
	if gap > 0 then
		bar.divider:Show()
	else
		bar.divider:Hide()
	end

	local trackWidth = math.max(8, width - iconWidth - gap)
	if spec.fill then
		SetBoxTint(bar.fill, spec.fill[1], spec.fill[2], spec.fill[3], spec.fill[4] or 1)
	else
		SetBoxTint(bar.fill, 0.36, 0.82, 0.47, 1)
	end
	if spec.vertical then
		bar.fill:ClearAllPoints()
		bar.fill:SetPoint("BOTTOMLEFT", barFrame, "BOTTOMLEFT", 0, 0)
		bar.fill:SetSize(width, math.floor(height * (spec.fillFraction or 0.58)))
		bar.zone:ClearAllPoints()
		bar.zone:SetPoint("TOPLEFT", barFrame, "TOPLEFT", 0, 0)
		bar.zone:SetSize(width, math.floor(height * 0.22))
	else
		bar.fill:ClearAllPoints()
		bar.fill:SetPoint("TOPLEFT", barFrame, "TOPLEFT", iconWidth + gap, 0)
		bar.fill:SetSize(math.max(2, math.floor(trackWidth * (spec.fillFraction or 0.58))), height)
		bar.zone:ClearAllPoints()
		bar.zone:SetPoint("TOPRIGHT", barFrame, "TOPRIGHT", 0, 0)
		bar.zone:SetSize(math.max(2, math.floor(trackWidth * 0.26)), height)
	end
	if spec.zone == false then
		bar.zone:Hide()
	else
		bar.zone:Show()
	end

	local top = bar.edges[1]
	top:ClearAllPoints()
	top:SetPoint("TOPLEFT", barFrame, "TOPLEFT", 0, 0)
	top:SetSize(width, thickness)
	local bottom = bar.edges[2]
	bottom:ClearAllPoints()
	bottom:SetPoint("BOTTOMLEFT", barFrame, "BOTTOMLEFT", 0, 0)
	bottom:SetSize(width, thickness)
	local left = bar.edges[3]
	left:ClearAllPoints()
	left:SetPoint("TOPLEFT", barFrame, "TOPLEFT", 0, 0)
	left:SetSize(thickness, height)
	local right = bar.edges[4]
	right:ClearAllPoints()
	right:SetPoint("TOPRIGHT", barFrame, "TOPRIGHT", 0, 0)
	right:SetSize(thickness, height)
	for index = 1, 4 do
		bar.edges[index]:Show()
	end

	if border == "shadow" then
		bar.shadow:ClearAllPoints()
		bar.shadow:SetPoint("TOPLEFT", barFrame, "TOPLEFT", 4, -4)
		bar.shadow:SetSize(width, height)
		bar.shadow:Show()
	else
		bar.shadow:Hide()
	end

	bar.ammo:ClearAllPoints()
	bar.ammo:SetPoint("LEFT", barFrame, "LEFT", iconWidth + gap + 4, 0)
	bar.ammo:SetText(spec.ammoText or "|cffd6f5dd84%|r")
	if spec.ammo then
		bar.ammo:Show()
	else
		bar.ammo:Hide()
	end

	bar.timer:ClearAllPoints()
	bar.timer:SetPoint("RIGHT", barFrame, "RIGHT", -4, 0)
	bar.timer:SetText(spec.timerText or "1.1")
	if spec.timer then
		bar.timer:Show()
	else
		bar.timer:Hide()
	end

	bar.status:ClearAllPoints()
	bar.status:SetPoint("BOTTOMLEFT", barFrame, "TOPLEFT", 0, 2)
	bar.status:SetText(spec.statusText or "|cff5cd178MOVE|r")
	if spec.status then
		bar.status:Show()
	else
		bar.status:Hide()
	end

	bar.stand:ClearAllPoints()
	bar.stand:SetPoint("TOPLEFT", barFrame, "BOTTOMLEFT", 0, -3)
	bar.stand:SetSize(width, 3)
	if spec.stand then
		bar.stand:Show()
	else
		bar.stand:Hide()
	end
	return barFrame
end

-- Scroll area for one Customize page: a ScrollFrame plus a thin vertical slider.
local function CreatePageScroll(parent, x, y, width, height)
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	scroll:SetSize(width, height)
	if type(scroll.EnableMouseWheel) == "function" then
		scroll:EnableMouseWheel(true)
	end
	local content = CreateFrame("Frame", nil, scroll)
	content:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
	content:SetSize(width, height)
	scroll:SetScrollChild(content)

	local track = SolidBox(parent, "BACKGROUND", 0.13, 0.13, 0.16, 0.9)
	track:SetPoint("TOPLEFT", parent, "TOPLEFT", x + width + 4, y)
	track:SetSize(6, height)

	local bar = CreateFrame("Slider", nil, parent)
	bar:SetOrientation("VERTICAL")
	bar:SetPoint("TOPLEFT", parent, "TOPLEFT", x + width + 2, y)
	bar:SetSize(10, height)
	bar:SetMinMaxValues(0, 0)
	if type(bar.SetThumbTexture) == "function" then
		local okThumb, thumb = pcall(bar.SetThumbTexture, bar, "Interface\\Buttons\\WHITE8X8")
		if okThumb and thumb and type(thumb.SetSize) == "function" then
			thumb:SetSize(8, 26)
			if type(thumb.SetVertexColor) == "function" then
				thumb:SetVertexColor(0.72, 0.72, 0.76, 1)
			end
		end
	end

	local page = { scroll = scroll, content = content, slider = bar, maximum = 0, viewHeight = height }

	function page:SetContentHeight(heightValue)
		local maxValue = math.max(0, math.floor(heightValue - self.viewHeight + 0.5))
		self.maximum = maxValue
		content:SetSize(width, math.max(self.viewHeight, heightValue))
		local offset = 0
		if scroll.GetVerticalScroll then
			offset = scroll:GetVerticalScroll() or 0
		end
		if offset > maxValue then
			offset = maxValue
			scroll:SetVerticalScroll(offset)
		end
		bar.updating = true
		bar:SetMinMaxValues(0, maxValue)
		bar:SetValue(offset)
		bar.updating = false
		if maxValue <= 0 then
			bar:Hide()
			track:Hide()
		else
			bar:Show()
			track:Show()
		end
	end

	bar:SetScript("OnValueChanged", function(self, value)
		if self.updating then
			return
		end
		local target = math.floor((value or 0) + 0.5)
		if target < 0 then
			target = 0
		elseif target > page.maximum then
			target = page.maximum
		end
		scroll:SetVerticalScroll(target)
		self.updating = true
		self:SetValue(target)
		self.updating = false
	end)

	scroll:SetScript("OnMouseWheel", function(self, delta)
		local offset = (self:GetVerticalScroll() or 0) - (delta or 0) * 44
		if offset < 0 then
			offset = 0
		elseif offset > page.maximum then
			offset = page.maximum
		end
		offset = math.floor(offset + 0.5)
		self:SetVerticalScroll(offset)
		bar.updating = true
		bar:SetValue(offset)
		bar.updating = false
	end)

	return page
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

	local function FinishClose()
		options.closingConfirmed = true
		if frame:IsShown() then
			frame:Hide()
		else
			if options.closeFontMenu then
				options.closeFontMenu()
			end
			if options.closeShare then
				options.closeShare()
			end
			ns.SetDemo(false)
		end
	end
	options.finishClose = FinishClose

	local function RequestClose()
		if type(ns.HasUnsavedChanges) == "function" and ns.HasUnsavedChanges()
			and type(StaticPopup_Show) == "function" and type(StaticPopupDialogs) == "table"
			and StaticPopupDialogs.HSF_UNSAVED_CHANGES then
			StaticPopup_Show("HSF_UNSAVED_CHANGES", nil, nil, { wasHidden = false })
			return
		end
		FinishClose()
	end
	options.requestClose = RequestClose

	if not frame.CloseButton then
		local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
		frame.CloseButton = close
	end
	if frame.CloseButton and type(frame.CloseButton.SetScript) == "function" then
		frame.CloseButton:SetScript("OnClick", RequestClose)
	end

	local escapeList = _G.UISpecialFrames
	if type(escapeList) == "table" and type(tinsert) == "function" then
		tinsert(escapeList, "HunterSwingForeverOptions")
	end

	frame:SetScript("OnHide", function()
		if not options.closingConfirmed and type(ns.HasUnsavedChanges) == "function" and ns.HasUnsavedChanges()
			and type(StaticPopup_Show) == "function" and type(StaticPopupDialogs) == "table"
			and StaticPopupDialogs.HSF_UNSAVED_CHANGES then
			-- Closed via Escape (UISpecialFrames): prompt before dropping demo or losing edits.
			StaticPopup_Show("HSF_UNSAVED_CHANGES", nil, nil, { wasHidden = true })
			return
		end
		options.closingConfirmed = false
		if options.closeFontMenu then
			options.closeFontMenu()
		end
		if options.closeShare then
			options.closeShare()
		end
		ns.SetDemo(false)
	end)
	frame:SetScript("OnShow", function()
		options.closingConfirmed = false
		-- Reopening on the Customize tab must put the real bar back above the
		-- window (closing the window always dropped it to MEDIUM).
		if ns.SetBarAboveOptions then
			ns.SetBarAboveOptions(options.activeTab == "custom")
		end
		if options.refreshSaveButton then
			options.refreshSaveButton()
		end
		if options.paintPreviews then
			options.paintPreviews()
		end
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
		if options.closeFontMenu then
			options.closeFontMenu()
		end
		-- The real bar is drawn above the window on the Customize tab only; on
		-- Quick Setup it goes back under the window so it never covers the cards.
		if ns.SetBarAboveOptions then
			ns.SetBarAboveOptions(not isQuick)
		end
		if options.paintPreviews then
			options.paintPreviews()
		end
	end
	tabQuick:SetScript("OnClick", function()
		SelectTab("quick")
	end)
	tabCustom:SetScript("OnClick", function()
		SelectTab("custom")
	end)

	local function MakePresetCard(parent, x, y, w, h, titleText, descText, isActive, onPick, tooltip)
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
		AttachTooltip(card, titleText, tooltip)
		return card, stage, ct
	end

	-- ===== Quick Setup: four blocks, top to bottom =====
	-- The picture of every card is the REAL bar code: a static snapshot drawn by
	-- ns.RenderPreview with that card's preset keys on top of the player's own
	-- settings (border, size, font, colours, melee bar, ...). Without
	-- ns.RenderPreview (older Bar.lua) the cards fall back to painted mini bars.
	local canRenderPreview = type(ns.RenderPreview) == "function"
	local quickPictures = {}

	-- One static host per card: no mouse, no scripts, fitted by FitPreview.
	local function MakeCardPicture(stage, overrides, fallback)
		if not canRenderPreview then
			-- Older Bar.lua: the card keeps its painted mini picture.
			if fallback then
				fallback(stage)
			end
			return nil
		end
		local stageW = stage.GetWidth and stage:GetWidth() or 195
		local stageH = stage.GetHeight and stage:GetHeight() or 72
		local host = CreateFrame("Frame", nil, stage)
		host:SetSize(math.max(1, stageW - 8), math.max(1, stageH - 8))
		host:SetPoint("CENTER", stage, "CENTER", 0, 0)
		if type(host.SetClipsChildren) == "function" then
			host:SetClipsChildren(true)
		end
		-- Nothing inside a snapshot reacts to clicks or drags.
		if type(host.EnableMouse) == "function" then
			host:EnableMouse(false)
		end
		quickPictures[#quickPictures + 1] = { host = host, overrides = overrides }
		return host
	end

	-- Redraw the card pictures: on tab show and after every setting change
	-- (frame:Refresh -> options.paintPreviews), never from an OnUpdate.
	local function PaintQuickPictures()
		if type(ns.RenderPreview) ~= "function" then
			return
		end
		if not (quickPane:IsShown() and frame:IsShown()) then
			return
		end
		for index = 1, #quickPictures do
			local picture = quickPictures[index]
			ns.RenderPreview(picture.host, "swinging", picture.overrides)
		end
	end

	-- The preset keys of each card, rebuilt at paint time: the picture shows the
	-- current settings with that setup on top, and the clean cards follow the
	-- same "at least 18 px" rule as their click.
	local function CleanOverride(ammoDisplay, showCountdown)
		return function()
			local values = {
				layout = "clean",
				ammoDisplay = ammoDisplay,
				showCountdown = showCountdown,
			}
			if (tonumber(ns.db.barHeight) or 0) < 14 then
				values.barHeight = 18
			end
			if ns.db.barIcon == "off" then
				values.barIcon = "autoshot"
			end
			return values
		end
	end

	local function ClassicOverride()
		return {
			layout = "standard",
			barHeight = 10,
			barIcon = "off",
			showStandBar = true,
			showStatus = true,
			showCountdown = true,
			showSpeed = true,
			showShots = true,
		}
	end

	-- Range cards: the card's style, a position that suits it, and the frozen
	-- 5-8 yd dead zone band the old mini pictures showed (Bar.lua reads __band).
	local RANGE_CARD_BAND = "DEAD"
	local function RangeOverride(style)
		return function()
			local position = ns.db.rangePosition
			if style == "wing" then
				if position ~= "left" and position ~= "right" then
					position = "left"
				end
			elseif position ~= "above" and position ~= "below" then
				position = "above"
			end
			return {
				rangeEnabled = true,
				rangeStyle = style,
				rangePosition = position,
				__band = RANGE_CARD_BAND,
			}
		end
	end

	AddHeading(quickPane, 18, -70, "1. Bar style — click a setup to apply")
	local cw, gap = 211, 12
	local x1 = 18
	local x2 = x1 + cw + gap
	local x3 = x2 + cw + gap
	local x4 = x3 + cw + gap

	local _, sClean3 = MakePresetCard(quickPane, x1, -94, cw, 144, "Clean + Ammo & Timer",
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
	MakeCardPicture(sClean3, CleanOverride("percent", true), function(stage)
		DrawMiniCleanBar(stage, 0, 174, 18, true, true, options.previewIcons)
	end)

	local _, sClean2 = MakePresetCard(quickPane, x2, -94, cw, 144, "Clean + Timer",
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
	MakeCardPicture(sClean2, CleanOverride("off", true), function(stage)
		DrawMiniCleanBar(stage, 0, 174, 18, false, true, options.previewIcons)
	end)

	local _, sClean1 = MakePresetCard(quickPane, x3, -94, cw, 144, "Clean Pure",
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
	MakeCardPicture(sClean1, CleanOverride("off", false), function(stage)
		DrawMiniCleanBar(stage, 0, 174, 18, false, false, options.previewIcons)
	end)

	local _, sClassic = MakePresetCard(quickPane, x4, -94, cw, 144, "Classic HSF",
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
	MakeCardPicture(sClassic, ClassicOverride(), function(stage)
		DrawMiniClassicBar(stage, 4)
	end)

	AddHeading(quickPane, 18, -246, "2. Range indicator style (20 Hz Forever bands)")

	local _, sPill = MakePresetCard(quickPane, x1, -268, cw, 144, "A. Pill badge",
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
	MakeCardPicture(sPill, RangeOverride("pill"), function(stage)
		local pA = CreateFrame("Frame", nil, stage)
		pA:SetSize(112, 18)
		pA:SetPoint("CENTER", stage, "CENTER", 0, 15)
		SolidBox(pA, "BACKGROUND", 0.85, 0.22, 0.16, 0.96):SetAllPoints(pA)
		FrameOutline(pA, 0, 0, 0, 1)
		local pAT = pA:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		pAT:SetPoint("CENTER", pA, "CENTER", 0, 0)
		pAT:SetText("DEAD ZONE 5-8")
		DrawMiniCleanBar(stage, -13, 168, 15, false, true, options.previewIcons)
	end)

	local _, sStrip = MakePresetCard(quickPane, x2, -268, cw, 144, "B. Full strip",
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
	MakeCardPicture(sStrip, RangeOverride("strip"), function(stage)
		local pB = CreateFrame("Frame", nil, stage)
		pB:SetSize(168, 15)
		pB:SetPoint("CENTER", stage, "CENTER", 0, 14)
		SolidBox(pB, "BACKGROUND", 0.85, 0.22, 0.16, 0.96):SetAllPoints(pB)
		FrameOutline(pB, 0, 0, 0, 1)
		local pBL = pB:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		pBL:SetPoint("LEFT", pB, "LEFT", 4, 0)
		pBL:SetText("DEAD ZONE")
		local pBR = pB:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		pBR:SetPoint("RIGHT", pB, "RIGHT", -4, 0)
		pBR:SetText("5-8 yd")
		DrawMiniCleanBar(stage, -11, 168, 15, false, true, options.previewIcons)
	end)

	local _, sWing = MakePresetCard(quickPane, x3, -268, cw, 144, "C. Side wing",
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
	MakeCardPicture(sWing, RangeOverride("wing"), function(stage)
		local pC = CreateFrame("Frame", nil, stage)
		pC:SetSize(46, 22)
		pC:SetPoint("CENTER", stage, "CENTER", -64, 0)
		SolidBox(pC, "BACKGROUND", 0.85, 0.22, 0.16, 0.96):SetAllPoints(pC)
		FrameOutline(pC, 0, 0, 0, 1)
		local pCT = pC:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		pCT:SetPoint("CENTER", pC, "CENTER", 0, 0)
		pCT:SetText("DEAD")
		local wBar = DrawMiniCleanBar(stage, 0, 122, 16, false, true, options.previewIcons)
		wBar:ClearAllPoints()
		wBar:SetPoint("LEFT", pC, "RIGHT", 4, 0)
	end)

	local _, sGauge = MakePresetCard(quickPane, x4, -268, cw, 144, "D. Mini gauge",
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
	MakeCardPicture(sGauge, RangeOverride("gauge"), function(stage)
		local pD = CreateFrame("Frame", nil, stage)
		pD:SetSize(136, 17)
		pD:SetPoint("CENTER", stage, "CENTER", 0, 15)
		SolidBox(pD, "BACKGROUND", 0.06, 0.06, 0.08, 0.95):SetAllPoints(pD)
		local pDF = SolidBox(pD, "ARTWORK", 0.85, 0.22, 0.16, 0.95)
		pDF:SetPoint("TOPLEFT", pD, "TOPLEFT", 0, 0)
		pDF:SetPoint("BOTTOMLEFT", pD, "BOTTOMLEFT", 0, 0)
		pDF:SetWidth(28)
		FrameOutline(pD, 0, 0, 0, 1)
		local pDT = pD:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		pDT:SetPoint("CENTER", pD, "CENTER", 0, 0)
		pDT:SetText("DEAD ZONE")
		DrawMiniCleanBar(stage, -13, 168, 15, false, true, options.previewIcons)
	end)

	-- 3. Melee: one line, the same two-way choice as the Melee bar page.
	AddHeading(quickPane, 18, -420, "3. Melee")
	local meleeTitle = "Melee timer"
	local meleeBody = WithDefault(
		"'One bar': the Auto Shot bar switches to MELEE while you swing and shows MELEE READY under itself when the next melee swing is ready. 'Two bars': a second timer for the melee swing, placed above or below the Auto Shot bar.",
		ns.ChoiceLabel(ns.MELEE_BAR_MODES, ns.DEFAULTS.meleeBar))

	local function SetMeleeBar(value)
		if ns.db.meleeBar == value then
			return
		end
		ns.db.meleeBar = value
		if frame.Refresh then
			frame:Refresh()
		else
			ns.OnSettingChanged()
		end
	end

	local meleeSegment = MakeSegmented(quickPane, 22, {
		{
			label = "Two bars",
			width = 110,
			title = meleeTitle,
			tooltip = meleeBody,
			isActive = function()
				return ns.db.meleeBar == "stack"
			end,
			onClick = function()
				SetMeleeBar("stack")
			end,
		},
		{
			label = "One bar — MELEE READY",
			width = 170,
			title = meleeTitle,
			tooltip = meleeBody,
			isActive = function()
				return ns.db.meleeBar ~= "stack"
			end,
			onClick = function()
				SetMeleeBar("off")
			end,
		},
	})
	meleeSegment:SetPoint("TOPLEFT", quickPane, "TOPLEFT", 116, -442)
	local meleeLabel = quickPane:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	meleeLabel:SetPoint("RIGHT", meleeSegment, "LEFT", -8, 0)
	meleeLabel:SetText("Melee timer:")
	AttachLabelTooltip(quickPane, meleeLabel, meleeTitle, meleeBody)

	AddHeading(quickPane, 18, -472, "4. Quick options")
	local qBox = CreateFrame("Frame", nil, quickPane)
	qBox:SetSize(880, 128)
	qBox:SetPoint("TOPLEFT", quickPane, "TOPLEFT", 18, -500)
	SolidBox(qBox, "BACKGROUND", 0.07, 0.07, 0.09, 0.85):SetAllPoints(qBox)
	FrameOutline(qBox, 0.24, 0.26, 0.30, 0.9)

	-- Every row explains itself and ends on its default, like the Customize rows.
	local function OptionDefault(key)
		return DefaultBooleanText(Preset(key))
	end

	AddCheckbox(qBox, 14, -8, "Range check enabled", "rangeEnabled",
		WithDefault("Show reactive Forever range bands (Melee, Dead Zone, 8-35 yd, Max, Sniper, Out of Range).", OptionDefault("rangeEnabled")))
	AddCheckbox(qBox, 306, -8, "Sniper Shot 3 pips", "rangeSniperPips",
		WithDefault("Show 3 gold charge pips beside the range indicator when Sniper Shot is active.", OptionDefault("rangeSniperPips")))
	AddCheckbox(qBox, 598, -8, "Stop melee in Dead Zone", "rangeAutoMeleeStop",
		WithDefault("Sets autoRangedCombat to 0 in Melee/Dead Zone and back to 1 outside.", OptionDefault("rangeAutoMeleeStop")))

	AddCheckbox(qBox, 14, -33, "Show range when idle", "rangeWhenIdle",
		WithDefault("Keep the range indicator visible before pulling.", OptionDefault("rangeWhenIdle")))
	AddCustomCheckbox(qBox, 306, -33, "Detach & drag range badge",
		function()
			return ns.db.rangePosition == "free"
		end,
		function(on)
			ns.db.rangePosition = on and "free" or "above"
		end,
		WithDefault("Drag the range badge anywhere independently of the swing bar.",
			DefaultBooleanText(Preset("rangePosition") == "free")))
	AddCustomCheckbox(qBox, 598, -33, "Classic text range style",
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
		WithDefault("Use the original small dot + text range readout instead of a framed badge.",
			DefaultBooleanText(Preset("rangeStyle") == "text")))

	AddCheckbox(qBox, 14, -58, "World map ammo vendors", "vendorPins",
		WithDefault("Show arrow & bullet vendors on the world map.", OptionDefault("vendorPins")))
	AddCheckbox(qBox, 306, -58, "Minimap ammo vendors", "vendorMinimap",
		WithDefault("Show nearby ammo vendors on the minimap (hidden in combat).", OptionDefault("vendorMinimap")))
	AddCustomCheckbox(qBox, 598, -58, "Use Aimed Shot icon",
		function()
			return ns.db.barIcon == "aimed"
		end,
		function(on)
			ns.db.barIcon = on and "aimed" or "autoshot"
		end,
		WithDefault("Checked: Aimed Shot crosshair icon. Unchecked: equipped ranged weapon / Auto Shot icon.",
			DefaultBooleanText(Preset("barIcon") == "aimed")))

	AddCheckbox(qBox, 14, -83, "Glow when ready", "meleeBarGlow",
		WithDefault("A glow the moment your melee swing is ready. The style and its length are on the Customize > Melee bar page.",
			OptionDefault("meleeBarGlow")))

	local qHint = qBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	qHint:SetPoint("BOTTOMLEFT", qBox, "BOTTOMLEFT", 16, 5)
	qHint:SetText("Drag the bar, or the range badge when Detached, on the Customize tab.")

	local resetPosition = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	resetPosition:SetSize(120, 22)
	resetPosition:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 14)
	resetPosition:SetText("Reset position")
	resetPosition:SetScript("OnClick", function()
		ns.ResetPosition()
		ns.OnSettingChanged()
	end)
	AttachTooltip(resetPosition, "Reset position",
		"Puts the bar and the range badge back at the centre of the screen. Everything else is kept.")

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
	AttachTooltip(resetAll, "Reset all settings",
		"Puts every option of the active config back to the addon defaults. Click Save to keep the reset, or close without saving to restore your saved config.")

	local styleGuide = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	styleGuide:SetSize(110, 22)
	styleGuide:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 294, 14)
	styleGuide:SetText("Style chooser")
	styleGuide:SetScript("OnClick", function()
		if ns.ShowUpdatePopup then
			ns.ShowUpdatePopup(true)
		end
	end)
	AttachTooltip(styleGuide, "Style chooser",
		"Opens the side-by-side Classic HUD / Clean + Range Pill cards to switch the whole look in one click.")

	local done = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	done:SetSize(90, 22)
	done:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 14)
	done:SetText("Done")
	done:SetScript("OnClick", function()
		RequestClose()
	end)
	AttachTooltip(done, "Done",
		"Closes this window. If you have unsaved changes, you will be asked whether to save or discard them.")

	local saveButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	saveButton:SetSize(100, 22)
	saveButton:SetPoint("RIGHT", done, "LEFT", -8, 0)
	saveButton:SetText("Save")
	saveButton:SetScript("OnClick", function()
		if type(ns.SaveActiveProfile) == "function" then
			ns.SaveActiveProfile()
		end
		if frame.Refresh then
			frame:Refresh()
		end
	end)
	AttachTooltip(saveButton, "Save",
		"Saves your changes into the active config. Without saving, closing lets you discard them — even after Reset all settings.")

	local unsavedBadge = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	unsavedBadge:SetPoint("RIGHT", saveButton, "LEFT", -10, 0)
	unsavedBadge:SetTextColor(1, 0.82, 0)
	unsavedBadge:SetText("Unsaved changes")
	unsavedBadge:Hide()

	local function RefreshSaveButton()
		local dirty = type(ns.HasUnsavedChanges) == "function" and ns.HasUnsavedChanges() or false
		if dirty then
			saveButton:Enable()
			saveButton:SetAlpha(1)
			unsavedBadge:Show()
		else
			saveButton:Disable()
			saveButton:SetAlpha(0.45)
			unsavedBadge:Hide()
		end
	end
	options.refreshSaveButton = RefreshSaveButton
	options.refreshers[#options.refreshers + 1] = RefreshSaveButton
	RefreshSaveButton()

	-- Footer: where the exact settings live, and which of the two configs the
	-- Quick Setup switches are changing (kept in sync with the Configs page and
	-- /hsf 1 | 2 by the shared ns.ActiveProfile refresher).
	local footerNote = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	footerNote:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 48)
	footerNote:SetText("Exact sizes, fonts, borders, colours and timing: Customize tab.")

	local function ConfigTooltip(index)
		return function()
			local label = "Config " .. tostring(index)
			local name = ns.ProfileName(index)
			if type(name) == "string" and name ~= "" and name ~= label then
				label = label .. " (" .. name .. ")"
			end
			return string.format("Load %s. If the current config has unsaved changes, you will be asked whether to save them first.", label)
		end
	end

	local SwitchConfig = ns.RequestProfileSwitch

	local configSegment = MakeSegmented(frame, 22, {
		{
			label = "1",
			width = 30,
			title = "Config 1",
			tooltip = ConfigTooltip(1),
			isActive = function()
				return ns.ActiveProfile() == 1
			end,
			onClick = function()
				SwitchConfig(1)
			end,
		},
		{
			label = "2",
			width = 30,
			title = "Config 2",
			tooltip = ConfigTooltip(2),
			isActive = function()
				return ns.ActiveProfile() == 2
			end,
			onClick = function()
				SwitchConfig(2)
			end,
		},
	})
	configSegment:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 44)
	local configLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	configLabel:SetPoint("RIGHT", configSegment, "LEFT", -6, 0)
	configLabel:SetText("Config:")
	AttachLabelTooltip(frame, configLabel, "Config",
		"Which of the two saved configs you are changing. Same as /hsf 1 and /hsf 2.")

	-- ===== Customize: sidebar, two pinned snapshots, one page at a time =====
	-- The strip holds two STATIC pictures of the real bar, both drawn by the
	-- same bar code in a second, independent instance: "Swinging" on the left,
	-- "Ready" (the melee swing is ready) on the right. Nothing ticks, nothing
	-- glows, nothing reacts to the mouse. They are redrawn on every setting
	-- change, never from an OnUpdate. Without ns.RenderPreview (older Bar.lua)
	-- the strip falls back to the painted mini bars.

	local previewStrip = CreateFrame("Frame", nil, customPane)
	previewStrip:SetPoint("TOPLEFT", customPane, "TOPLEFT", 196, -70)
	previewStrip:SetSize(676, 76)
	SolidBox(previewStrip, "BACKGROUND", 0.07, 0.07, 0.085, 0.85):SetAllPoints(previewStrip)
	FrameOutline(previewStrip, 0.24, 0.26, 0.30, 0.9)

	local previewHosts = {}
	local previewMain, previewMelee

	local function MakePreviewHost(x, caption)
		local host = CreateFrame("Frame", nil, previewStrip)
		host:SetPoint("TOPLEFT", previewStrip, "TOPLEFT", x, -11)
		host:SetSize(330, 64)
		if type(host.SetClipsChildren) == "function" then
			host:SetClipsChildren(true)
		end
		-- No mouse: nothing inside a snapshot reacts to clicks or drags.
		if type(host.EnableMouse) == "function" then
			host:EnableMouse(false)
		end
		local label = previewStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetPoint("TOPLEFT", previewStrip, "TOPLEFT", x + 4, -1)
		label:SetText(caption)
		return host
	end

	local function PaintPreviews()
		-- The Quick Setup cards first: they are on the other tab and paint
		-- nothing while it is hidden.
		PaintQuickPictures()
		if not canRenderPreview or type(ns.RenderPreview) ~= "function" then
			return
		end
		if not (customPane:IsShown() and frame:IsShown()) then
			return
		end
		ns.RenderPreview(previewHosts.swinging, "swinging")
		ns.RenderPreview(previewHosts.ready, "ready")
	end

	if canRenderPreview then
		previewHosts.swinging = MakePreviewHost(4, "Swinging")
		previewHosts.ready = MakePreviewHost(342, "Ready")
	else
		previewMain = NewMiniBar(previewStrip)
		previewMelee = NewMiniBar(previewStrip)
	end
	options.paintPreviews = PaintPreviews

	local function RefreshPreview()
		if canRenderPreview then
			-- The pinned snapshots redraw themselves from ns.OnSettingChanged.
			return
		end
		local db = ns.db
		if not db then
			return
		end
		local border = db.borderStyle or "fine"
		local spec
		local vertical = db.layout == "vertical"
		if db.layout == "clean" then
			spec = { width = 250, height = 18, border = border }
		elseif db.layout == "row" then
			spec = { width = 260, height = 13, border = border }
		elseif vertical then
			spec = { width = 18, height = 58, vertical = true, border = border }
		else
			spec = { width = 270, height = 12, border = border, status = db.showStatus, stand = db.showStandBar }
		end
		if not vertical then
			spec.icon = db.barIcon ~= "off"
			spec.ammo = db.ammoDisplay ~= "off"
			spec.timer = db.showCountdown
		end

		-- Same growth rule as the real bar: the text sets the minimum thickness.
		local previewFont = math.max(10, math.min(18, tonumber(db.fontSize) or 12))
		local previewSmall = math.max(8, math.min(16, tonumber(db.smallFontSize) or 10))
		if db.layout == "clean" then
			local grown = spec.height
			if db.showCountdown then
				grown = math.max(grown, previewFont + 4)
			end
			if db.ammoDisplay ~= "off" then
				grown = math.max(grown, previewSmall + 5)
			end
			spec.height = math.min(24, grown)
		end

		local stacked = db.meleeBar == "stack"
		local above = db.meleeBarPosition == "above"
		local meleeHeight = math.max(8, math.min(24, tonumber(db.meleeBarHeight) or ns.DEFAULTS.meleeBarHeight))
		if db.meleeBarCountdown then
			meleeHeight = math.min(24, math.max(meleeHeight, math.max(8, previewFont - 2) + 4))
		end
		local gap = 4
		local offset = (meleeHeight + gap) / 2
		if stacked then
			spec.y = above and -offset or offset
		else
			spec.y = 0
		end
		LayoutMiniBar(previewMain, previewStrip, spec)
		if stacked then
			LayoutMiniBar(previewMelee, previewStrip, {
				width = spec.width,
				height = meleeHeight,
				border = border,
				fill = { 0.85, 0.70, 0.35, 1 },
				zone = false,
				fillFraction = 0.42,
				timer = db.meleeBarCountdown,
				timerText = "1.6",
				y = above and (spec.y + spec.height / 2 + gap + meleeHeight / 2) or (spec.y - spec.height / 2 - gap - meleeHeight / 2),
			})
		else
			HideMiniBar(previewMelee)
		end
	end
	options.refreshPreview = RefreshPreview

	local categories = {}
	local ShowCategory
	local ApplySearch
	local page, content, scroll
	local ctx

	local sidebarLine = SolidBox(customPane, "ARTWORK", 0.22, 0.22, 0.26, 0.8)
	sidebarLine:SetPoint("TOPLEFT", customPane, "TOPLEFT", 189, -70)
	sidebarLine:SetSize(1, 566)

	local searchFrame = CreateFrame("Frame", nil, customPane)
	searchFrame:SetSize(170, 22)
	searchFrame:SetPoint("TOPLEFT", customPane, "TOPLEFT", 18, -70)
	SolidBox(searchFrame, "BACKGROUND", 0.05, 0.05, 0.06, 0.9):SetAllPoints(searchFrame)
	FrameOutline(searchFrame, 0.28, 0.30, 0.34, 0.95)

	local searchHint = searchFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	searchHint:SetPoint("LEFT", searchFrame, "LEFT", 8, 0)
	searchHint:SetText("Search options")

	local searchBox = CreateFrame("EditBox", nil, searchFrame)
	searchBox:SetSize(156, 18)
	searchBox:SetPoint("LEFT", searchFrame, "LEFT", 7, 0)
	searchBox:SetAutoFocus(false)
	searchBox:SetMaxLetters(30)
	if _G.GameFontHighlightSmall and type(searchBox.SetFontObject) == "function" then
		searchBox:SetFontObject(_G.GameFontHighlightSmall)
	end
	searchBox:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	searchBox:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	searchBox:SetScript("OnTextChanged", function(self)
		local text = self:GetText() or ""
		if text == "" then
			searchHint:Show()
		else
			searchHint:Hide()
		end
		if ApplySearch then
			ApplySearch(text)
		end
	end)

	-- Which config is live, kept just above the categories.
	local activeProfileLine = customPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	activeProfileLine:SetPoint("TOPLEFT", customPane, "TOPLEFT", 18, -94)
	activeProfileLine:SetTextColor(1, 0.82, 0)
	activeProfileLine:SetText("Active: " .. tostring(ns.ActiveProfile()))
	options.refreshActiveProfile = function()
		activeProfileLine:SetText("Active: " .. tostring(ns.ActiveProfile()))
	end

	local function PaintCategory(entry, selected)
		if selected then
			entry.text:SetTextColor(1, 0.82, 0)
			SetBoxTint(entry.bg, 1, 0.82, 0, 0.10)
			entry.bg:Show()
			entry.accent:Show()
		else
			entry.text:SetTextColor(0.82, 0.82, 0.82)
			entry.bg:Hide()
			entry.accent:Hide()
		end
	end

	local function AddCategory(id, label, badge, tooltip)
		local index = #categories
		local button = CreateFrame("Button", nil, customPane)
		button:SetSize(170, 26)
		button:SetPoint("TOPLEFT", customPane, "TOPLEFT", 18, -122 - index * 32)
		local bg = SolidBox(button, "BACKGROUND", 1, 0.82, 0, 0.1)
		bg:SetAllPoints(button)
		bg:Hide()
		local accent = SolidBox(button, "OVERLAY", 1, 0.82, 0, 1)
		accent:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
		accent:SetSize(3, 26)
		accent:Hide()
		local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", button, "LEFT", 12, 0)
		text:SetTextColor(0.82, 0.82, 0.82)
		text:SetText(label)
		if badge then
			local badgeText = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			badgeText:SetPoint("LEFT", text, "RIGHT", 7, 0)
			badgeText:SetText("|cff5cd178" .. badge .. "|r")
		end
		local entry = { id = id, label = label, button = button, text = text, bg = bg, accent = accent, rows = {}, keywords = "" }
		categories[#categories + 1] = entry
		button:SetScript("OnClick", function()
			ShowCategory(entry)
		end)
		button:SetScript("OnEnter", function()
			if options.category ~= entry.id then
				SetBoxTint(bg, 1, 1, 1, 0.06)
				bg:Show()
			end
		end)
		button:SetScript("OnLeave", function()
			if options.category ~= entry.id then
				bg:Hide()
			end
		end)
		if tooltip then
			AttachTooltip(button, label, tooltip)
		end
		return entry
	end

	ShowCategory = function(entry)
		if not entry then
			return
		end
		if options.closeFontMenu then
			options.closeFontMenu()
		end
		for _, other in ipairs(categories) do
			PaintCategory(other, other == entry)
			if other.page then
				if other == entry then
					other.page:Show()
				else
					other.page:Hide()
				end
			end
		end
		options.category = entry.id
	end

	local function NewCategoryPage(entry, titleText, leadText, resetKeys)
		local newPage = CreateFrame("Frame", nil, customPane)
		newPage:SetPoint("TOPLEFT", customPane, "TOPLEFT", 196, -152)
		newPage:SetSize(672, 488)
		newPage:Hide()
		entry.page = newPage
		entry.rows = {}
		-- Same table on the frame: the row audit walks the pages it can find.
		newPage.rows = entry.rows

		local title = newPage:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		title:SetPoint("TOPLEFT", newPage, "TOPLEFT", 0, 0)
		title:SetText(titleText)

		local lead = newPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		lead:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
		lead:SetWidth(500)
		lead:SetJustifyH("LEFT")
		lead:SetTextColor(0.66, 0.66, 0.66)
		lead:SetText(leadText)

		if resetKeys then
			local resetButton = CreateFrame("Button", nil, newPage, "UIPanelButtonTemplate")
			resetButton:SetSize(130, 22)
			resetButton:SetPoint("TOPRIGHT", newPage, "TOPRIGHT", -18, 0)
			resetButton:SetText("Reset this section")
			AttachTooltip(resetButton, "Reset this section",
				"Restores only this page's options to the addon defaults. Your other settings, bar position and learned timings are kept.")
			resetButton:SetScript("OnClick", function()
				for _, key in ipairs(resetKeys) do
					local defaultValue = ns.DEFAULTS[key]
					if type(defaultValue) == "table" then
						ns.db[key] = ns.Copy(defaultValue)
					else
						ns.db[key] = defaultValue
					end
				end
				if frame.Refresh then
					frame:Refresh()
				else
					ns.OnSettingChanged()
				end
			end)
		end
		local scroller = CreatePageScroll(newPage, 0, -52, 656, 436)
		return newPage, scroller.content, scroller
	end

	local function NewContentCursor(targetPage, parentFrame, contentWidth)
		return { page = targetPage, content = parentFrame, x = 0, y = -6, width = contentWidth or 316 }
	end

	local function Pad(cursor, amount)
		cursor.y = cursor.y - (amount or 8)
	end

	local function RegisterRow(targetPage, labelText, fontString, hits)
		if not fontString or not labelText then
			return
		end
		targetPage.rows[#targetPage.rows + 1] = { text = string.lower(labelText), font = fontString, hits = hits }
	end

	local function HeadText(cursor, text)
		AddHeading(cursor.content, cursor.x, cursor.y, text, cursor.width)
		cursor.y = cursor.y - 26
	end

	local function HintText(cursor, text)
		local info = cursor.content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		info:SetPoint("TOPLEFT", cursor.content, "TOPLEFT", cursor.x, cursor.y)
		info:SetWidth(cursor.width)
		info:SetJustifyH("LEFT")
		info:SetText(text)
		cursor.y = cursor.y - 18
	end

	local function CheckRow(cursor, key, labelText, tooltip)
		local body = WithDefault(tooltip, DefaultBooleanText(Preset(key)))
		local check, fontString, hits = AddCheckbox(cursor.content, cursor.x, cursor.y, labelText, key, body)
		RegisterRow(cursor.page, labelText, fontString, hits)
		cursor.y = cursor.y - 24
	end

	local function SliderRow(cursor, key, labelText, minValue, maxValue, step, suffix, tooltip, width, valueFormat)
		local body = WithDefault(tooltip, NumberDefault(Preset(key), suffix, valueFormat))
		local slider, fontString, hits = AddSlider(cursor.content, cursor.x, cursor.y, labelText, key, minValue, maxValue, step, suffix, width or cursor.width, body, valueFormat)
		RegisterRow(cursor.page, labelText, fontString, hits)
		cursor.y = cursor.y - 46
		return slider, fontString
	end

	local function ResetSetting(key)
		local defaultValue = Preset(key)
		if type(defaultValue) == "table" then
			ns.db[key] = ns.Copy(defaultValue)
		elseif defaultValue ~= nil then
			ns.db[key] = defaultValue
		else
			ns.db[key] = ns.DEFAULTS[key]
		end
		if frame.Refresh then
			frame:Refresh()
		else
			ns.OnSettingChanged()
		end
	end

	local function DefaultButton(cursor, rowY, key, labelText, valueFormat)
		local button = CreateFrame("Button", nil, cursor.content, "UIPanelButtonTemplate")
		button:SetSize(62, 18)
		button:SetPoint("TOPLEFT", cursor.content, "TOPLEFT", cursor.x + cursor.width - 62, rowY + 1)
		button:SetText("Default")
		button.hsfKey = key
		local defaultText = NumberDefault(Preset(key), nil, valueFormat)
		AttachTooltip(button, labelText,
			WithDefault("Back to the addon's default " .. string.lower(labelText) .. ".", defaultText))
		button:SetScript("OnClick", function()
			ResetSetting(key)
		end)
		options.refreshers[#options.refreshers + 1] = function()
			local current = ns.db[key]
			local preset = Preset(key)
			if type(current) == "number" and type(preset) == "number" and math.abs(current - preset) < 0.001 then
				button:Disable()
				button:SetAlpha(0.4)
			else
				button:Enable()
				button:SetAlpha(1)
			end
		end
		return button
	end

	local function SliderDefaultRow(cursor, key, labelText, minValue, maxValue, step, suffix, tooltip, valueFormat)
		local rowY = cursor.y
		local slider, label = SliderRow(cursor, key, labelText, minValue, maxValue, step, suffix, tooltip, cursor.width - 68, valueFormat)
		DefaultButton(cursor, rowY, key, labelText, valueFormat)
		return slider, label
	end

	local function MatchWidthFormat(value)
		local pixels = math.floor(value + 0.5)
		if pixels <= 0 then
			return "Match"
		end
		return tostring(pixels)
	end

	local function ChoiceRow(cursor, labelText, key, list, tooltip)
		local preset = Preset(key)
		local defaultLabel = preset ~= nil and ns.ChoiceLabel(list, preset) or nil
		local control, fontString, hits = AddChoice(cursor.content, cursor.x, cursor.y, labelText, key, list,
			WithDefault(tooltip, defaultLabel), cursor.width)
		RegisterRow(cursor.page, labelText, fontString, hits)
		cursor.y = cursor.y - 50
		return control
	end

	local function ColoursEqual(left, right)
		if type(left) ~= "table" or type(right) ~= "table" then
			return false
		end
		for index = 1, 4 do
			local a = left[index]
			local b = right[index]
			if type(a) ~= "number" or type(b) ~= "number" then
				return false
			end
			if math.abs(a - b) > 0.004 then
				return false
			end
		end
		return true
	end

	local function ResetColour(key)
		local preset = ns.DEFAULTS.colors[key]
		if not preset then
			return
		end
		ns.db.colors[key] = ns.Copy(preset)
		if frame.Refresh then
			frame:Refresh()
		else
			ns.OnSettingChanged()
		end
	end

	local function ColourDefaultText(key)
		local preset = ns.DEFAULTS.colors[key]
		if type(preset) ~= "table" then
			return nil
		end
		return string.format("#%02x%02x%02x",
			math.floor((preset[1] or 1) * 255 + 0.5),
			math.floor((preset[2] or 1) * 255 + 0.5),
			math.floor((preset[3] or 1) * 255 + 0.5))
	end

	local function ColourRow(cursor, key, labelText, withAlpha, tooltip)
		local body = WithDefault(tooltip, ColourDefaultText(key))
		local swatch, fontString, hits = AddSwatch(cursor.content, cursor.x, cursor.y, labelText, key, withAlpha, body)
		RegisterRow(cursor.page, labelText, fontString, hits)
		local defaultButton = CreateFrame("Button", nil, cursor.content, "UIPanelButtonTemplate")
		defaultButton:SetSize(62, 18)
		defaultButton:SetPoint("TOPLEFT", cursor.content, "TOPLEFT", cursor.x + cursor.width - 62, cursor.y + 1)
		defaultButton:SetText("Default")
		defaultButton.hsfKey = key
		AttachTooltip(defaultButton, labelText,
			WithDefault("Back to the addon's default colour for " .. string.lower(labelText) .. ".", ColourDefaultText(key)))
		defaultButton:SetScript("OnClick", function()
			ResetColour(key)
		end)
		options.refreshers[#options.refreshers + 1] = function()
			local current = ns.db.colors and ns.db.colors[key]
			if ColoursEqual(current, ns.DEFAULTS.colors[key]) then
				defaultButton:Disable()
				defaultButton:SetAlpha(0.4)
			else
				defaultButton:Enable()
				defaultButton:SetAlpha(1)
			end
		end
		cursor.y = cursor.y - 27
	end

	local entry = AddCategory("style", "Style", nil,
		"Layout, border, font and colours of the bar itself. They apply to every layout.")
	page, content, scroll = NewCategoryPage(entry, "Style",
		"Layout, border, font and colours of the bar itself. They apply to every layout.",
		{ "layout", "borderStyle", "borderSize", "shadowOffset", "font", "fontSize", "smallFontSize", "outline", "colors" })
	ctx = NewContentCursor(entry, content, 640)
	HeadText(ctx, "Step 1 — Layout")
	local cardWidth, cardHeight, cardGap = 150, 148, 8
	local function LayoutCard(index, titleText, descText, value, spec, tooltip)
		local card, stage, titleFont = MakePresetCard(content, ctx.x + (index - 1) * (cardWidth + cardGap), ctx.y, cardWidth, cardHeight,
			titleText, descText,
			function()
				return ns.db.layout == value
			end,
			function()
				ns.db.layout = value
			end,
			WithDefault(tooltip, ns.ChoiceLabel(ns.LAYOUTS, Preset("layout"))))
		LayoutMiniBar(NewMiniBar(stage), stage, spec)
		RegisterRow(entry, titleText, titleFont, { label = card, controls = { card } })
	end
	LayoutCard(1, "Clean", "Icon bar, timer and ammo inside.", "clean",
		{ width = 118, height = 15, icon = true, timer = true, border = "fine" },
		"Single green-to-red bar with the weapon icon inside the left edge.")
	LayoutCard(2, "Standard", "Status above, stand bar below.", "standard",
		{ width = 122, height = 10, icon = false, timer = true, status = true, stand = true, border = "fine" },
		"Classic Hunter Swing Forever: MOVE / STAND STILL above, slim stand-still bar below.")
	LayoutCard(3, "Horizontal", "Everything in one row.", "row",
		{ width = 126, height = 12, icon = true, ammo = true, timer = true, border = "fine" },
		"One compact row: icon, bar, ammo and countdown side by side.")
	LayoutCard(4, "Vertical", "Compact vertical bar.", "vertical",
		{ width = 16, height = 56, vertical = true, border = "fine", y = 2 },
		"Small vertical bar for tight UI corners.")
	ctx.y = ctx.y - (cardHeight + 12)

	local variantTop = ctx.y
	local variantRule = SolidBox(content, "ARTWORK", 1, 0.82, 0, 0.5)
	variantRule:SetPoint("TOPLEFT", content, "TOPLEFT", ctx.x + 2, variantTop + 2)
	variantRule:SetSize(2, 184)
	local variantTitle = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	variantTitle:SetPoint("TOPLEFT", content, "TOPLEFT", ctx.x + 14, variantTop)
	variantTitle:SetTextColor(1, 0.82, 0)
	local variantHint = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	variantHint:SetPoint("TOPLEFT", variantTitle, "BOTTOMLEFT", 0, -3)
	variantHint:SetText("Border around the bar and its icon. The layout stays the same.")
	options.refreshers[#options.refreshers + 1] = function()
		local name = LAYOUT_SHORT_NAMES[ns.db.layout] or "this layout"
		variantTitle:SetText("Variants of " .. name .. ": border")
	end

	local borderTop = variantTop - 34
	local function BorderCard(index, titleText, descText, value, spec)
		local card, stage, titleFont = MakePresetCard(content, ctx.x + 14 + (index - 1) * (148 + 8), borderTop, 148, 148,
			titleText, descText,
			function()
				return (ns.db.borderStyle or "fine") == value
			end,
			function()
				ns.db.borderStyle = value
			end,
			WithDefault("Border drawn around the bar and its icon: " .. string.lower(descText),
				ns.ChoiceLabel(ns.BORDER_STYLES, Preset("borderStyle"))))
		LayoutMiniBar(NewMiniBar(stage), stage, spec)
		RegisterRow(entry, titleText, titleFont, { label = card, controls = { card } })
	end
	BorderCard(1, "Fine (current)", "1 px black hairline.", "fine",
		{ width = 112, height = 16, icon = true, timer = true, border = "fine" })
	BorderCard(2, "Black outline", "3 px solid black frame.", "outline",
		{ width = 112, height = 16, icon = true, timer = true, border = "outline" })
	BorderCard(3, "Outline + hard shadow", "3 px frame, hard 4 px offset shadow.", "shadow",
		{ width = 112, height = 16, icon = true, timer = true, border = "shadow" })
	BorderCard(4, "Separate blocks", "4 px frame, 5 px gap around the icon.", "blocks",
		{ width = 112, height = 16, icon = true, timer = true, border = "blocks" })
	ctx.y = borderTop - 148 - 16

	HeadText(ctx, "Border size and shadow")
	local function AutoSizeFormat(value)
		local pixels = math.floor(value + 0.5)
		if pixels <= 0 then
			return "Auto"
		end
		return tostring(pixels) .. " px"
	end
	SliderDefaultRow(ctx, "borderSize", "Border size", 0, 8, 1, nil,
		"Thickness of the border around the bar, in pixels. Auto follows the border style picked above, which is what almost everyone wants.",
		AutoSizeFormat)
	local shadowSlider, shadowLabel = SliderDefaultRow(ctx, "shadowOffset", "Shadow offset", 0, 8, 1, nil,
		function()
			local text = "How far the hard shadow sits behind the bar, in pixels. Auto uses the offset of the Outline + hard shadow style."
			if (ns.db.borderStyle or "fine") ~= "shadow" then
				text = text .. "\nOnly for Outline + hard shadow."
			end
			return text
		end, AutoSizeFormat)
	if shadowSlider then
		options.refreshers[#options.refreshers + 1] = function()
			local active = (ns.db.borderStyle or "fine") == "shadow"
			if active then
				shadowSlider:Enable()
				shadowSlider:SetAlpha(1)
				if shadowLabel then
					shadowLabel:SetTextColor(1, 1, 1)
				end
			else
				shadowSlider:Disable()
				shadowSlider:SetAlpha(0.4)
				if shadowLabel then
					shadowLabel:SetTextColor(0.5, 0.5, 0.5)
				end
			end
		end
	end

	HeadText(ctx, "Step 2 — Font")

	-- The font list grows whenever a LibSharedMedia font is added, and the stock
	-- dropdown menu cannot scroll, so this row is a button plus its own scroll
	-- list capped at 15 visible rows.
	local FONT_ROW_HEIGHT = 18
	local FONT_VISIBLE_ROWS = 15
	local fontMenu

	local function FontList()
		if type(ns.FontChoices) == "function" then
			local ok, list = pcall(ns.FontChoices)
			if ok and type(list) == "table" and #list > 0 then
				return list
			end
		end
		return ns.FONTS
	end

	local function FontLabel(fontValue)
		for _, fontEntry in ipairs(FontList()) do
			if fontEntry.value == fontValue then
				return fontEntry.label
			end
		end
		-- The font is no longer installed (a LibSharedMedia font was removed):
		-- show the file name rather than an empty box.
		local text = tostring(fontValue or "")
		return text:match("([^\\/]+)$") or text
	end

	local function EnsureFontRows(count)
		local rows = fontMenu.rows
		while #rows < count do
			local index = #rows + 1
			local row = CreateFrame("Button", nil, fontMenu.list)
			row:SetSize(272, FONT_ROW_HEIGHT)
			row:SetPoint("TOPLEFT", fontMenu.list, "TOPLEFT", 0, -(index - 1) * FONT_ROW_HEIGHT)
			local bg = SolidBox(row, "BACKGROUND", 1, 1, 1, 0)
			bg:SetAllPoints(row)
			local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			text:SetPoint("LEFT", row, "LEFT", 8, 0)
			text:SetPoint("RIGHT", row, "RIGHT", -88, 0)
			text:SetJustifyH("LEFT")
			text:SetWordWrap(false)
			-- A shared face may only contain symbols. Never use it for the name.
			local sample = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			sample:SetPoint("RIGHT", row, "RIGHT", -8, 0)
			sample:SetWidth(74)
			sample:SetJustifyH("RIGHT")
			sample:SetWordWrap(false)
			row:SetScript("OnEnter", function()
				SetBoxTint(bg, 1, 0.82, 0, 0.18)
			end)
			row:SetScript("OnLeave", function()
				SetBoxTint(bg, 1, 1, 1, 0)
			end)
			row:SetScript("OnClick", function(self)
				if not self.hsfFontValue then
					return
				end
				ns.db.font = self.hsfFontValue
				if options.closeFontMenu then
					options.closeFontMenu()
				end
				if options.frame and options.frame.Refresh then
					options.frame:Refresh()
				else
					ns.OnSettingChanged()
				end
			end)
			rows[index] = { button = row, text = text, sample = sample }
		end
	end

	local function FillFontMenu()
		local list = FontList()
		EnsureFontRows(#list)
		for index, row in ipairs(fontMenu.rows) do
			local fontEntry = list[index]
			if fontEntry then
				row.text:SetText(fontEntry.label)
				if row.button.hsfFontValue ~= fontEntry.value then
					-- A font that cannot load falls back to a readable face
					-- instead of showing an empty sample.
					ns.SetFontSafe(row.sample, fontEntry.value, 12, "")
					row.sample:SetText("Aa 1.23")
				end
				row.button.hsfFontValue = fontEntry.value
				row.button:Show()
			else
				row.button.hsfFontValue = nil
				row.button:Hide()
			end
		end
		local visible = math.min(#list, FONT_VISIBLE_ROWS)
		local viewHeight = math.max(FONT_ROW_HEIGHT, visible * FONT_ROW_HEIGHT)
		fontMenu.list:SetSize(272, math.max(viewHeight, #list * FONT_ROW_HEIGHT))
		fontMenu.scroll:SetSize(272, viewHeight)
		fontMenu.frame:SetSize(280, viewHeight + 8)
		fontMenu.maximum = math.max(0, #list * FONT_ROW_HEIGHT - viewHeight)
		fontMenu.visibleRows = visible
		fontMenu.totalRows = #list
		fontMenu.scroll:SetVerticalScroll(0)
		-- Mirrored on the frame so /hsf debugging and the row audit can read it.
		fontMenu.frame.hsfVisibleRows = visible
		fontMenu.frame.hsfTotalRows = #list
		fontMenu.frame.hsfMaximum = fontMenu.maximum
	end

	local function BuildFontMenu()
		if fontMenu then
			return fontMenu
		end
		local menu = CreateFrame("Frame", "HunterSwingForeverFontMenu", UIParent)
		menu:SetFrameStrata("FULLSCREEN_DIALOG")
		menu:SetSize(280, FONT_VISIBLE_ROWS * FONT_ROW_HEIGHT + 8)
		menu:EnableMouse(true)
		menu:Hide()
		SolidBox(menu, "BACKGROUND", 0.05, 0.05, 0.06, 1):SetAllPoints(menu)
		FrameOutline(menu, 0.28, 0.30, 0.34, 0.95)
		local menuScroll = CreateFrame("ScrollFrame", nil, menu)
		menuScroll:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4)
		menuScroll:SetSize(272, FONT_VISIBLE_ROWS * FONT_ROW_HEIGHT)
		if type(menuScroll.EnableMouseWheel) == "function" then
			menuScroll:EnableMouseWheel(true)
		end
		local menuList = CreateFrame("Frame", nil, menuScroll)
		menuList:SetPoint("TOPLEFT", menuScroll, "TOPLEFT", 0, 0)
		menuList:SetSize(272, FONT_VISIBLE_ROWS * FONT_ROW_HEIGHT)
		menuScroll:SetScrollChild(menuList)
		fontMenu = { frame = menu, scroll = menuScroll, list = menuList, rows = {}, maximum = 0 }
		menuScroll:SetScript("OnMouseWheel", function(self, delta)
			local offset = (self:GetVerticalScroll() or 0) - (delta or 0) * FONT_ROW_HEIGHT * 2
			if offset < 0 then
				offset = 0
			elseif offset > fontMenu.maximum then
				offset = fontMenu.maximum
			end
			self:SetVerticalScroll(math.floor(offset + 0.5))
		end)
		local escapeList = _G.UISpecialFrames
		if type(escapeList) == "table" and type(tinsert) == "function" then
			tinsert(escapeList, "HunterSwingForeverFontMenu")
		end
		return fontMenu
	end

	options.closeFontMenu = function()
		if fontMenu and fontMenu.frame:IsShown() then
			fontMenu.frame:Hide()
		end
	end

	local fontTitle = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fontTitle:SetPoint("TOPLEFT", content, "TOPLEFT", ctx.x, ctx.y)
	fontTitle:SetText("Font")

	local okFontButton, fontButton = pcall(CreateFrame, "Button", nil, content, "UIPanelButtonTemplate")
	if not (okFontButton and fontButton) then
		fontButton = CreateFrame("Button", nil, content)
	end
	fontButton:SetPoint("TOPLEFT", content, "TOPLEFT", ctx.x, ctx.y - 15)
	fontButton:SetSize(ctx.width - 6, 26)
	fontButton.hsfKey = "font"

	local fontDefault = FontLabel(Preset("font"))
	local fontBody = WithDefault(
		"Typeface for the status text, countdown, timer and info line. The list scrolls with the mouse wheel and also shows fonts added by LibSharedMedia addons.",
		fontDefault)
	AttachTooltip(fontButton, "Font", fontBody)
	local fontHits = { controls = { fontButton } }
	fontHits.label = AttachLabelTooltip(content, fontTitle, "Font", fontBody)
	RegisterRow(entry, "Font", fontTitle, fontHits)
	ctx.y = ctx.y - 50

	local function ShowFontLabel()
		fontButton:SetText(FontLabel(ns.db.font))
	end
	ShowFontLabel()
	options.refreshers[#options.refreshers + 1] = ShowFontLabel
	options.refreshFontList = function()
		ShowFontLabel()
		if fontMenu and fontMenu.frame:IsShown() then
			FillFontMenu()
		end
	end

	fontButton:SetScript("OnClick", function()
		local menu = BuildFontMenu()
		if menu.frame:IsShown() then
			menu.frame:Hide()
			return
		end
		ns.RefreshFontList()
		FillFontMenu()
		menu.frame:ClearAllPoints()
		menu.frame:SetPoint("TOPLEFT", fontButton, "BOTTOMLEFT", 0, -2)
		menu.frame:Show()
		if type(menu.frame.Raise) == "function" then
			menu.frame:Raise()
		end
	end)

	SliderRow(ctx, "fontSize", "Font size", 10, 18, 1, nil, "Size of the main text (status, countdown). 10 to 18.")
	SliderRow(ctx, "smallFontSize", "Small font size", 8, 16, 1, nil, "Size of the small info text: ammo %, weapon speed, shots to kill and range. 8 to 16.")
	ChoiceRow(ctx, "Outline", "outline", ns.OUTLINES, "Text outline: Shadow, Outline or Thick outline. Outline reads better on bright backgrounds.")

	HeadText(ctx, "Step 3 — Colours")
	HintText(ctx, "Click a swatch to open the colour picker. 'Default' restores a single colour.")
	ColourRow(ctx, "move", "Move", false, "Green phase: the shot is away and you can move.")
	ColourRow(ctx, "stand", "Stand still", false, "Red phase: stop moving so the next shot is not delayed.")
	ColourRow(ctx, "zone", "Window", true, "The red 'stand still' zone drawn at the right end of the bar.")
	ColourRow(ctx, "track", "Background", true, "Empty part of the bar and the bar background.")
	ColourRow(ctx, "text", "Countdown text", false, "Countdown, timer and info text.")
	ColourRow(ctx, "melee", "Melee", false, "Single-bar MELEE mode and the melee bar in stacked mode.")
	ColourRow(ctx, "raptor", "Raptor queued", false, "Melee bar while Raptor Strike is queued and waiting for your next swing.")
	ColourRow(ctx, "offhand", "Off-hand", false, "Off-hand part of the melee bar.")
	ColourRow(ctx, "meleeReady", "Melee ready", false, "MELEE READY text and the Double pulse ready glow. The word styles on that text (Letter glow, Text aura, Soul Burst, Arcane Reveal, Impact, Twin Blades, Ascension, Celestial) keep their own colours.")
	Pad(ctx, 6)
	local allDefault = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
	allDefault:SetSize(160, 22)
	allDefault:SetPoint("TOPLEFT", content, "TOPLEFT", ctx.x, ctx.y)
	allDefault:SetText("All colours to default")
	AttachTooltip(allDefault, "All colours to default", "Restores the whole bar palette to the addon's default colours.")
	allDefault:SetScript("OnClick", function()
		for key in pairs(ns.DEFAULTS.colors) do
			ns.db.colors[key] = ns.Copy(ns.DEFAULTS.colors[key])
		end
		if frame.Refresh then
			frame:Refresh()
		else
			ns.OnSettingChanged()
		end
	end)
	ctx.y = ctx.y - 30
	scroll:SetContentHeight(-ctx.y + 12)

	entry = AddCategory("melee", "Melee bar", "new",
		"Choose how to display your melee swing and MELEE READY.")
	page, content, scroll = NewCategoryPage(entry, "Melee bar",
		"Use the Auto Shot bar for melee swings or show a separate timer.",
		{ "meleeBar", "meleeBarPosition", "meleeBarShow", "meleeBarHeight", "meleeBarWidth", "meleeBarCountdown", "meleeBarIcon", "meleeBarOffHand", "meleeBarRaptor", "meleeBarDim", "meleeBarGlow", "meleeGlowStyle", "meleeGlowDuration" })
	ctx = NewContentCursor(entry, content, 316)
	local meleeTop = ctx.y
	ctx.x, ctx.y = 0, meleeTop
	HeadText(ctx, "Layout")
	ChoiceRow(ctx, "Melee timer", "meleeBar", ns.MELEE_BAR_MODES,
		"'One bar': the Auto Shot bar switches to MELEE while you swing and shows MELEE READY under itself when the next melee swing is ready. 'Two bars': a second timer for the melee swing, placed above or below the Auto Shot bar.")
	local oneBarTop = ctx.y
	local stackedControls = CreateFrame("Frame", nil, content)
	stackedControls:SetAllPoints(content)
	ctx.content = stackedControls
	ChoiceRow(ctx, "Position", "meleeBarPosition", ns.MELEE_BAR_POSITIONS,
		"Where the second timer sits: above or below the Auto Shot bar. Only used by the two-bar setup.")
	ChoiceRow(ctx, "Show it", "meleeBarShow", ns.MELEE_BAR_SHOW,
		"When the stacked melee bar is on screen. 'While I swing': only during a melee swing. 'While I swing, then MELEE READY': switches straight to MELEE READY (with the ready glow on MELEE READY if enabled) the moment your swing is ready. 'In melee range, in combat': whenever the target is in melee reach during combat. 'Always in combat': whenever you are in combat, in melee range or not. 'Always': all the time, even out of combat. The one-bar setup always shows MELEE READY under the Auto Shot bar when your swing is ready, in combat.")
	SliderDefaultRow(ctx, "meleeBarHeight", "Height", 8, 30, 1, nil,
		"Thickness of the melee bar in pixels. 8 to 30. The bar grows automatically when the countdown text needs more room.")
	SliderDefaultRow(ctx, "meleeBarWidth", "Width", 0, 400, 2, nil,
		"Length of the melee bar in pixels. 0 (Match) follows the Auto Shot bar; anything else is centred on that bar.", MatchWidthFormat)
	local meleeLeftBottom = ctx.y
	ctx.x, ctx.y = 330, meleeTop
	HeadText(ctx, "Details")
	CheckRow(ctx, "meleeBarCountdown", "Countdown", "Show the seconds left in the melee swing on the bar.")
	CheckRow(ctx, "meleeBarIcon", "Weapon icon", "Show your melee weapon icon at the left end of the melee bar.")
	CheckRow(ctx, "meleeBarOffHand", "Off-hand swing", "Also time the off-hand swing, in the Off-hand colour.")
	CheckRow(ctx, "meleeBarRaptor", "Raptor Strike waiting", "The bar changes colour while Raptor Strike is queued and waiting for the next swing.")
	CheckRow(ctx, "meleeBarDim", "Dim out of reach", "Dim the melee bar when the target is out of melee reach.")
	local glowToggle = CreateFrame("Frame", nil, content)
	glowToggle:SetSize(ctx.width, 24)
	local glowTop, meleeScroll, meleeContent = ctx.y, scroll, content
	ctx.content, ctx.x, ctx.y = glowToggle, 0, 0
	CheckRow(ctx, "meleeBarGlow", "Glow when ready",
		"Animate MELEE READY when a swing finishes. The bar itself never glows.")
	local glowControls = CreateFrame("Frame", nil, glowToggle)
	glowControls:SetPoint("TOPLEFT", glowToggle, "BOTTOMLEFT", 0, 0)
	ctx.content, ctx.y = glowControls, 0
	Pad(ctx, 4)
	HeadText(ctx, "Glow")
	ChoiceRow(ctx, "Glow style", "meleeGlowStyle", ns.MELEE_GLOW_STYLES,
		"Choose an effect for MELEE READY. Use Test glow to preview it.")
	local function GlowSeconds(value)
		return string.format("%.1f s", value)
	end
	SliderDefaultRow(ctx, "meleeGlowDuration", "Glow duration", 0.5, 3, 0.25, nil,
		"Base duration. Double pulse, Letter glow and Text aura use the full duration. The six shorter effects use 30–70% of it.", GlowSeconds)
	local testGlow = CreateFrame("Button", nil, ctx.content, "UIPanelButtonTemplate")
	testGlow:SetSize(96, 22)
	testGlow:SetPoint("TOPLEFT", ctx.content, "TOPLEFT", ctx.x, ctx.y - 2)
	testGlow:SetText("Test glow")
	AttachTooltip(testGlow, "Test glow",
		"Previews the selected effect once. Text effects temporarily show MELEE READY without changing your combat settings.")
	testGlow:SetScript("OnClick", function()
		if ns.TestMeleeGlow then
			ns.TestMeleeGlow()
		end
	end)
	ctx.y = ctx.y - 28
	local glowHeight = -ctx.y
	glowControls:SetSize(ctx.width, glowHeight)
	local lastBottom, lastStacked
	local function RefreshMeleeControls()
		local stacked = ns.db.meleeBar == "stack"
		local available = ns.UsesMeleeReadyText()
		local enabled = available and ns.db.meleeBarGlow
		local top = stacked and glowTop or oneBarTop
		local bottom = top - (available and 24 or 0) - (enabled and glowHeight or 0)
		if bottom == lastBottom and stacked == lastStacked then return end
		if stacked ~= lastStacked then
			lastStacked = stacked
			stackedControls:SetShown(stacked)
			glowToggle:ClearAllPoints()
			glowToggle:SetPoint("TOPLEFT", meleeContent, "TOPLEFT", stacked and 330 or 0, top)
		end
		lastBottom = bottom
		glowToggle:SetShown(available)
		glowControls:SetShown(enabled)
		meleeScroll:SetContentHeight(-math.min(stacked and meleeLeftBottom or oneBarTop, bottom - 10) + 12)
	end
	options.refreshers[#options.refreshers + 1] = RefreshMeleeControls
	options.refreshMeleeControls = RefreshMeleeControls
	RefreshMeleeControls()

	entry = AddCategory("display", "Display", nil,
		"Bar size, when the bar is shown, and the text inside it.")
	page, content, scroll = NewCategoryPage(entry, "Display",
		"Size of the bar and what it shows. Works with every layout.",
		{ "width", "barHeight", "opacity", "barShow", "idleOpacity", "barIcon", "texture", "gradient", "showStatus", "showCountdown", "showSpeed", "showShots", "showSpark", "showFlash", "showBorder", "showStandBar", "ammoDisplay" })
	ctx = NewContentCursor(entry, content, 316)
	local displayTop = ctx.y
	ctx.x, ctx.y = 0, displayTop
	HeadText(ctx, "Size")
	SliderDefaultRow(ctx, "width", "Width", 100, 500, 5, nil, "Bar width in pixels. 100 to 500.")
	SliderDefaultRow(ctx, "barHeight", "Height", 4, 40, 1, nil,
		"Minimum bar thickness in pixels. 4 to 40. The Clean layout grows the bar automatically when the text needs more room, so a larger font raises the thickness.")
	SliderDefaultRow(ctx, "opacity", "Opacity", 20, 100, 5, "%", "Bar transparency. 100% is fully opaque.")
	ChoiceRow(ctx, "Bar icon", "barIcon", ns.BAR_ICONS, "Icon inside the left edge of the bar (equipped ranged weapon / Auto Shot, Aimed Shot crosshair, or off).")
	ChoiceRow(ctx, "Bar texture", "texture", ns.TEXTURES, "Fill texture: Flat (default), Blizzard or Raid.")
	CheckRow(ctx, "gradient", "Gradient fill", "Blend the fill from green to red instead of a flat green.")
	local displayLeftBottom = ctx.y
	ctx.x, ctx.y = 330, displayTop
	HeadText(ctx, "When")
	ChoiceRow(ctx, "Show the bar", "barShow", BAR_SHOW_LIST,
		"When the bar is on screen. 'While shooting': only while Auto Shot is running or the bar is timing a shot. 'Always in combat': only during combat. 'Always': all the time, so you can check ammo and range before the pull.")
	SliderDefaultRow(ctx, "idleOpacity", "Idle opacity", 0, 100, 5, "%",
		"Opacity of the Auto Shot and melee bars while they wait with nothing running (Always / Always in combat modes). 100 % keeps them fully visible.")
	Pad(ctx, 8)
	HeadText(ctx, "Show")
	CheckRow(ctx, "showStatus", "Status text", "MOVE / STAND STILL / STOP.")
	CheckRow(ctx, "showCountdown", "Countdown", "Seconds left in the current phase.")
	CheckRow(ctx, "showSpeed", "Weapon speed", "Your ranged speed from the last shot, haste included.")
	CheckRow(ctx, "showShots", "Shots to kill", "Estimated Auto Shots to kill your target: its health divided by your average shot (armor and crits left out). Shown only when the game lets addons read the target's health; /hsf probe tells you.")
	CheckRow(ctx, "showSpark", "Spark", "Moving highlight on the bar edge.")
	CheckRow(ctx, "showFlash", "Flash on shot", "Brief flash of the bar when a shot leaves.")
	CheckRow(ctx, "showBorder", "Border", "Thin border around the bar. The thickness follows the Style page.")
	CheckRow(ctx, "showStandBar", "Stand-still bar",
		"A slim second bar under the main one. Red: stand still; it fills from the moment you must stand (or the moment you stop, if you stop late) and is full as the arrow or bullet leaves. Then it turns solid green: the shot is away, move. Grey once you are moving. The time is measured on your own shots; /hsf timing shows it. Colours follow Move and Stand still.")
	ChoiceRow(ctx, "Ammo", "ammoDisplay", ns.AMMO_MODES, "Ammo shown inside the bar: off, percent or count.")
	ctx.y = math.min(displayLeftBottom, ctx.y)
	ctx.x = 0
	scroll:SetContentHeight(-ctx.y + 12)

	entry = AddCategory("range", "Range check", nil,
		"Reactive Forever range bands: Melee, Dead Zone, 8-35 yd, Max, Sniper, Out of Range.")
	page, content, scroll = NewCategoryPage(entry, "Range check",
		"Reactive Forever range bands: Melee, Dead Zone, 8-35 yd, Max, Sniper, Out of Range.",
		{ "rangeEnabled", "rangeCombatOnly", "rangeWhenIdle", "rangeSniperPips", "rangeText", "rangeAutoMeleeStop", "rangeStyle", "rangePosition", "rangeDistance" })
	ctx = NewContentCursor(entry, content, 316)
	local rangeTop = ctx.y
	ctx.x, ctx.y = 0, rangeTop
	HeadText(ctx, "Bands")
	CheckRow(ctx, "rangeEnabled", "Enabled", "Reactive Forever range bands: Melee, Dead Zone, 10-35 yd, Max Range, Sniper Shot, Hunter's Mark, Out of Range.")
	CheckRow(ctx, "rangeCombatOnly", "Only in combat", "Hide the indicator when you are not in combat.")
	CheckRow(ctx, "rangeWhenIdle", "When idle", "Also show it while Auto Shot is off, so you can check range before you pull.")
	CheckRow(ctx, "rangeSniperPips", "Sniper Shot pips", "Show 3 gold pips beside the range indicator for Sniper Shot charges (3 shots or 10 s).")
	CheckRow(ctx, "rangeText", "Show band label", "Show MELEE / DEAD ZONE / MAX RANGE / OUT OF RANGE. Off: yards only.")
	CheckRow(ctx, "rangeAutoMeleeStop", "Stop melee in DZ", "Sets autoRangedCombat to 0 in Melee or Dead Zone and back to 1 outside, preventing accidental melee auto-swap.")
	local rangeLeftBottom = ctx.y
	ctx.x, ctx.y = 330, rangeTop
	HeadText(ctx, "Look")
	ChoiceRow(ctx, "Style", "rangeStyle", ns.RANGE_STYLES, "Pill badge, full strip, side wing, mini gauge or the classic text readout.")
	ChoiceRow(ctx, "Position", "rangePosition", ns.RANGE_POSITIONS, "Where the indicator sits relative to the bar. 'Detached' lets you drag it anywhere.")
	ChoiceRow(ctx, "Display", "rangeDistance", ns.DISTANCE_MODES, "How distance is written: bands, approximate yards, yards only, or bands only.")
	ctx.y = math.min(rangeLeftBottom, ctx.y)
	ctx.x = 0
	scroll:SetContentHeight(-ctx.y + 12)

	entry = AddCategory("timing", "Timing", nil,
		"Advanced timer model. The defaults suit almost everyone.")
	page, content, scroll = NewCategoryPage(entry, "Timing",
		"Advanced: defaults suit almost everyone.",
		{ "addPing", "retryModel", "hasteWindup", "meleeResetsRanged", "feignResetsRanged", "windowExtra" })
	ctx = NewContentCursor(entry, content, 316)
	local timingTop = ctx.y
	ctx.x, ctx.y = 0, timingTop
	HeadText(ctx, "Timer model")
	CheckRow(ctx, "addPing", "Add my ping to the window", "Your 'stopped moving' reaches the server one ping later, so the red window grows by your world latency. Used until the addon has measured your real stand-still time on a few shots.")
	CheckRow(ctx, "retryModel", "0.5 s retry", "A shot refused because you were still moving is tried again 0.5 s later: the bar waits for that retry instead of predicting a shot you cannot make.")
	CheckRow(ctx, "hasteWindup", "Haste wind-up", "Rapid Fire and Quick Shots shorten the 0.5 s wind-up, so the red window and the learned stand-still time shrink with it.")
	CheckRow(ctx, "meleeResetsRanged", "Melee restarts the timer", "Forever behaviour confirmed by Blizzard (Sept 2026). Untick only if Blizzard changes it.")
	CheckRow(ctx, "feignResetsRanged", "Feign Death restarts the timer", "Casting Feign Death restarts the Auto Shot swing.")
	local timingLeftBottom = ctx.y
	ctx.x, ctx.y = 330, timingTop
	HeadText(ctx, "Fine tuning")
	SliderRow(ctx, "windowExtra", "Stand-still window adjust", -200, 300, 10, " ms", "Nudge the learned stand-still window. Positive waits longer before you may move; negative lets you move sooner.")
	HintText(ctx, "Measured on your own shots. /hsf timing shows the current values.")
	ctx.y = math.min(timingLeftBottom, ctx.y)
	ctx.x = 0
	scroll:SetContentHeight(-ctx.y + 12)

	entry = AddCategory("vendors", "Ammo vendors", nil,
		"Arrow and bullet sellers on the world map and the minimap.")
	page, content, scroll = NewCategoryPage(entry, "Ammo vendors",
		"Arrow and bullet sellers on the world map and the minimap.",
		{ "vendorPins", "vendorMinimap", "vendorContinent", "vendorNeutral", "vendorOtherFaction", "vendorAmmo" })
	ctx = NewContentCursor(entry, content, 316)
	local vendorTop = ctx.y
	ctx.x, ctx.y = 0, vendorTop
	HeadText(ctx, "Where")
	CheckRow(ctx, "vendorPins", "World map", "Every NPC that sells arrows or bullets, coloured by faction. Hover for what they sell, click for a waypoint.")
	CheckRow(ctx, "vendorMinimap", "Minimap", "The same vendors on the minimap when they are near you. Hidden in combat. Click one for a waypoint.")
	CheckRow(ctx, "vendorContinent", "Continent maps", "Also show them, smaller, on Kalimdor and the Eastern Kingdoms.")
	local vendorLeftBottom = ctx.y
	ctx.x, ctx.y = 330, vendorTop
	HeadText(ctx, "Who")
	CheckRow(ctx, "vendorNeutral", "Neutral", "Goblin towns, Argent Dawn, Cenarion Circle and the like: open to both sides.")
	CheckRow(ctx, "vendorOtherFaction", "Other faction", "Also show the other side's vendors. They will not sell to you. Your own side is always shown.")
	ChoiceRow(ctx, "Ammo type", "vendorAmmo", ns.VENDOR_AMMO_MODES, "Show vendors for your weapon type, both, arrows only or bullets only.")
	ctx.y = math.min(vendorLeftBottom, ctx.y)
	ctx.x = 0
	scroll:SetContentHeight(-ctx.y + 12)

	entry = AddCategory("configs", "Configs", nil,
		"Two saved setups, plus import and export.")
	entry.keywords = "config profile 1 2 preset slot name import export share save"
	page, content, scroll = NewCategoryPage(entry, "Configs",
		"Two saved setups. Click Save to store your changes into the active config.", nil)
	ctx = NewContentCursor(entry, content, 640)

	local configsHelp = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	configsHelp:SetPoint("TOPLEFT", content, "TOPLEFT", 0, ctx.y)
	configsHelp:SetWidth(580)
	configsHelp:SetJustifyH("LEFT")
	configsHelp:SetTextColor(0.72, 0.72, 0.72)
	configsHelp:SetText("Each config keeps style, sizes, colours, melee bar, range, timing options and bar position. Learned calibration is shared. Click Save to keep your changes; closing without saving lets you discard them. Shortcuts: /hsf 1, /hsf 2.")
	ctx.y = ctx.y - 54

	HeadText(ctx, "Active config")

	local segments = {}
	local function ShowSegments()
		local active = ns.ActiveProfile()
		for index, part in ipairs(segments) do
			part.text:SetText(string.format("Config %d \194\183 %s", index, ns.ProfileName(index)))
			if index == active then
				part.text:SetTextColor(1, 0.82, 0)
				SetBoxTint(part.bg, 1, 0.82, 0, 0.10)
				part.accent:Show()
			else
				part.text:SetTextColor(0.82, 0.82, 0.82)
				SetBoxTint(part.bg, 0.07, 0.07, 0.09, 0.9)
				part.accent:Hide()
			end
		end
	end

	local function MakeSegment(index)
		local button = CreateFrame("Button", nil, content)
		button:SetSize(300, 30)
		button:SetPoint("TOPLEFT", content, "TOPLEFT", (index - 1) * 310, ctx.y)
		local bg = SolidBox(button, "BACKGROUND", 0.07, 0.07, 0.09, 0.9)
		bg:SetAllPoints(button)
		FrameOutline(button, 0.28, 0.30, 0.34, 0.95)
		local accent = SolidBox(button, "OVERLAY", 1, 0.82, 0, 1)
		accent:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
		accent:SetSize(3, 30)
		local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", button, "LEFT", 14, 0)
		text:SetText("Config " .. tostring(index))
		button:SetScript("OnClick", function()
			SwitchConfig(index)
		end)
		AttachTooltip(button, "Config " .. tostring(index), ConfigTooltip(index))
		segments[#segments + 1] = { button = button, bg = bg, accent = accent, text = text }
	end
	MakeSegment(1)
	MakeSegment(2)
	options.refreshers[#options.refreshers + 1] = ShowSegments
	ShowSegments()
	ctx.y = ctx.y - 42

	local okBox, nameBox = pcall(CreateFrame, "EditBox", nil, content, "InputBoxTemplate")
	if not (okBox and nameBox) then
		nameBox = CreateFrame("EditBox", nil, content)
	end
	nameBox:SetSize(300, 24)
	nameBox:SetPoint("TOPLEFT", content, "TOPLEFT", 0, ctx.y - 16)
	nameBox:SetAutoFocus(false)
	nameBox:SetMaxLetters(24)
	local nameFont = _G.ChatFontNormal or _G.GameFontHighlight
	if nameFont and type(nameBox.SetFontObject) == "function" then
		nameBox:SetFontObject(nameFont)
	elseif type(nameBox.SetFont) == "function" then
		ns.SetFontSafe(nameBox, ns.FontPath(ns.db.font), 12, "")
	end
	local nameLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	nameLabel:SetPoint("TOPLEFT", content, "TOPLEFT", 0, ctx.y)
	nameLabel:SetText("Name")
	local function CommitName()
		local active = ns.ActiveProfile()
		ns.RenameProfile(active, nameBox:GetText() or "")
		if frame.Refresh then
			frame:Refresh()
		end
	end
	nameBox:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
		CommitName()
	end)
	nameBox:SetScript("OnEditFocusLost", function()
		CommitName()
	end)
	nameBox:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	options.refreshers[#options.refreshers + 1] = function()
		local active = ns.ActiveProfile()
		nameLabel:SetText("Name of Config " .. tostring(active))
		local name = ns.ProfileName(active)
		-- Never overwrite what the player is typing right now.
		local focused = type(nameBox.HasFocus) == "function" and nameBox:HasFocus()
		if not focused and nameBox:GetText() ~= name then
			nameBox:SetText(name)
		end
	end
	AttachTooltip(nameBox, "Name", "Shown in the config buttons and in the /hsf 1 and /hsf 2 messages. 24 characters at most; an empty name goes back to Config N.")
	AttachLabelTooltip(content, nameLabel, "Name",
		"Shown in the config buttons and in the /hsf 1 and /hsf 2 messages. 24 characters at most; an empty name goes back to Config N.")
	ctx.y = ctx.y - 54

	HeadText(ctx, "Share a config")
	local ShowShare
	local exportButton = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
	exportButton:SetSize(170, 24)
	exportButton:SetPoint("TOPLEFT", content, "TOPLEFT", 0, ctx.y)
	exportButton:SetText("Export")
	AttachTooltip(exportButton, "Export",
		"Shows a copy-paste string with every setting of the active config. Another hunter (or your other character) can load it with Import.")
	exportButton:SetScript("OnClick", function()
		ShowShare("export")
	end)

	local importButton = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
	importButton:SetSize(170, 24)
	importButton:SetPoint("TOPLEFT", content, "TOPLEFT", 190, ctx.y)
	importButton:SetText("Import")
	AttachTooltip(importButton, "Import",
		"Paste a string from another hunter and load it into Config 1 or Config 2. The bar position is never changed.")
	importButton:SetScript("OnClick", function()
		ShowShare("import")
	end)
	ctx.y = ctx.y - 30

	HintText(ctx, "The string leaves the bar and range badge positions out, so it never moves anyone's bar.")
	ctx.y = ctx.y - 6
	scroll:SetContentHeight(-ctx.y + 12)

	-- ===== Share popup: one small frame, export or import =====
	local share
	local function BuildSharePopup()
		if share then
			return share
		end
		local popup = CreateFrame("Frame", "HunterSwingForeverShare", UIParent)
		popup:SetSize(470, 360)
		popup:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
		popup:SetFrameStrata("DIALOG")
		popup:SetToplevel(true)
		popup:SetClampedToScreen(true)
		popup:SetMovable(true)
		popup:EnableMouse(true)
		popup:RegisterForDrag("LeftButton")
		popup:SetScript("OnDragStart", function(self)
			self:StartMoving()
		end)
		popup:SetScript("OnDragStop", function(self)
			self:StopMovingOrSizing()
		end)
		SolidBox(popup, "BACKGROUND", 0.05, 0.05, 0.06, 0.97):SetAllPoints(popup)
		FrameOutline(popup, 0.28, 0.30, 0.34, 0.95)

		local escapeList = _G.UISpecialFrames
		if type(escapeList) == "table" and type(tinsert) == "function" then
			tinsert(escapeList, "HunterSwingForeverShare")
		end

		local title = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		title:SetPoint("TOPLEFT", popup, "TOPLEFT", 16, -14)
		title:SetText("Export settings")

		local close = CreateFrame("Button", nil, popup, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -2, -2)
		AttachTooltip(close, "Close", "Closes this window. Escape works too.")

		local hint = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
		hint:SetWidth(436)
		hint:SetJustifyH("LEFT")
		hint:SetText("Ctrl+C to copy. Bar position is not included.")

		local box = CreateFrame("Frame", nil, popup)
		box:SetSize(438, 180)
		box:SetPoint("TOPLEFT", popup, "TOPLEFT", 16, -84)
		SolidBox(box, "BACKGROUND", 0.02, 0.02, 0.03, 0.9):SetAllPoints(box)
		FrameOutline(box, 0.28, 0.30, 0.34, 0.95)

		-- A font object ALWAYS comes before the first SetText: the client throws
		-- "Font not set" on an EditBox without one.
		local edit = CreateFrame("EditBox", nil, box)
		edit:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -8)
		edit:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 8)
		local editFont = _G.ChatFontNormal or _G.GameFontHighlightSmall
		if editFont and type(edit.SetFontObject) == "function" then
			edit:SetFontObject(editFont)
		elseif type(edit.SetFont) == "function" then
			ns.SetFontSafe(edit, "Fonts\\FRIZQT__.TTF", 12, "")
		end
		edit:SetMultiLine(true)
		edit:SetAutoFocus(false)
		edit:SetMaxLetters(20000)
		if type(edit.SetTextInsets) == "function" then
			edit:SetTextInsets(4, 4, 4, 4)
		end
		edit:SetScript("OnEscapePressed", function(self)
			self:ClearFocus()
			popup:Hide()
		end)

		local errorText = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		errorText:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 2, -8)
		errorText:SetWidth(436)
		errorText:SetJustifyH("LEFT")
		errorText:SetTextColor(0.95, 0.30, 0.25)
		errorText:SetText("")

		local function ImportInto(index)
			if type(ns.DecodeSettings) ~= "function" or type(ns.ImportProfileSettings) ~= "function" then
				errorText:SetText("Import is not available in this version yet.")
				return
			end
			local settings, message, report = ns.DecodeSettings(edit:GetText() or "", ns.EXPORT_KEYS)
			if type(settings) ~= "table" then
				errorText:SetText(type(message) == "string" and message or "This string is damaged or incomplete.")
				return
			end
			errorText:SetText("")
			if type(StaticPopup_Show) ~= "function" then
				errorText:SetText("Import needs the game's confirmation dialog, which is not available yet.")
				return
			end
			StaticPopup_Show("HSF_IMPORT_CONFIG", tostring(index), nil,
				{ index = index, settings = settings, report = report })
		end

		local import1 = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
		import1:SetSize(166, 22)
		import1:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 16, 14)
		import1:SetText("Import into Config 1")
		AttachTooltip(import1, "Import into Config 1",
			"Replaces everything Config 1 holds with the imported settings. You are asked to confirm first; Config 1 keeps its name.")
		import1:SetScript("OnClick", function()
			ImportInto(1)
		end)

		local import2 = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
		import2:SetSize(166, 22)
		import2:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 188, 14)
		import2:SetText("Import into Config 2")
		AttachTooltip(import2, "Import into Config 2",
			"Replaces everything Config 2 holds with the imported settings. You are asked to confirm first; Config 2 keeps its name.")
		import2:SetScript("OnClick", function()
			ImportInto(2)
		end)

		local cancel = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
		cancel:SetSize(90, 22)
		cancel:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -16, 14)
		cancel:SetText("Cancel")
		AttachTooltip(cancel, "Cancel", "Closes this window and changes nothing.")
		cancel:SetScript("OnClick", function()
			popup:Hide()
		end)

		local closeButton = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
		closeButton:SetSize(90, 22)
		closeButton:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -16, 14)
		closeButton:SetText("Close")
		AttachTooltip(closeButton, "Close", "Closes this window. Your config is already saved.")
		closeButton:SetScript("OnClick", function()
			popup:Hide()
		end)

		share = {
			frame = popup,
			title = title,
			hint = hint,
			edit = edit,
			errorText = errorText,
			import1 = import1,
			import2 = import2,
			cancel = cancel,
			close = closeButton,
		}
		return share
	end

	ShowShare = function(mode)
		local ui = BuildSharePopup()
		ui.mode = mode
		ui.errorText:SetText("")
		if mode == "import" then
			ui.title:SetText("Import settings")
			ui.hint:SetText("Paste the string with Ctrl+V, then pick the config to fill. Bar position is not changed.")
			ui.edit:SetText("")
			ui.import1:Show()
			ui.import2:Show()
			ui.cancel:Show()
			ui.close:Hide()
		else
			ui.title:SetText("Export settings")
			ui.hint:SetText("Ctrl+C to copy. Bar position is not included.")
			local encoded
			if type(ns.EncodeSettings) == "function" then
				local ok, value = pcall(ns.EncodeSettings, ns.db, ns.EXPORT_KEYS)
				if ok then
					encoded = value
				end
			end
			if encoded then
				ui.edit:SetText(encoded)
			else
				ui.edit:SetText("")
				ui.errorText:SetText("Export is not available in this version yet.")
			end
			ui.import1:Hide()
			ui.import2:Hide()
			ui.cancel:Hide()
			ui.close:Show()
		end
		ui.frame:Show()
		if type(ui.frame.Raise) == "function" then
			ui.frame:Raise()
		end
		ui.edit:SetFocus()
		if type(ui.edit.HighlightText) == "function" then
			ui.edit:HighlightText()
		end
	end
	options.closeShare = function()
		if share then
			share.frame:Hide()
		end
	end

	local function PageMatches(targetPage, needle)
		for _, row in ipairs(targetPage.rows) do
			if string.find(row.text, needle, 1, true) then
				return true
			end
		end
		return false
	end

	ApplySearch = function(text)
		local needle = string.lower(text or "")
		local firstMatch
		local current
		for _, other in ipairs(categories) do
			local matches = needle == ""
				or string.find(string.lower(other.label), needle, 1, true) ~= nil
				or string.find(other.keywords or "", needle, 1, true) ~= nil
				or PageMatches(other, needle)
			other.matches = matches
			if matches then
				other.button:Show()
				firstMatch = firstMatch or other
			else
				other.button:Hide()
			end
			for _, row in ipairs(other.rows) do
				if needle ~= "" and string.find(row.text, needle, 1, true) then
					row.font:SetTextColor(1, 0.82, 0.2)
				else
					row.font:SetTextColor(1, 1, 1)
				end
			end
			if other.id == options.category then
				current = other
			end
		end
		if needle ~= "" and current and not current.matches and firstMatch then
			ShowCategory(firstMatch)
		end
	end

	ShowCategory(categories[1])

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
		if options.refreshPreview then
			pcall(options.refreshPreview)
		end
		ns.OnSettingChanged()
		-- Snapshots follow the same refresh path as the controls.
		if options.paintPreviews then
			pcall(options.paintPreviews)
		end
	end

	return frame
end

function ns.OpenOptions()
	if not ns.db then
		return
	end
	ns.RegisterProfileDialogs()
	local frame = BuildWindow()
	ns.SetDemo(true)
	frame:Refresh()
	frame:Show()
	-- Show() runs the OnShow script in the client; call it here too so the
	-- pinned snapshots are painted from the very first frame.
	if options.paintPreviews then
		options.paintPreviews()
	end
	if type(frame.Raise) == "function" then
		frame:Raise()
	end
end

function ns.CloseOptions()
	if options.requestClose then
		options.requestClose()
	elseif options.frame then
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
		options.meleeOfferPending = false
		if ns.ScheduleMeleeBarOffer then
			ns.ScheduleMeleeBarOffer(0.8)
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
		if type(ns.SaveActiveProfile) == "function" and not (options.frame and options.frame:IsShown()) then
			ns.SaveActiveProfile()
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
	if options.meleeOfferPending then
		ns.ShowMeleeBarOffer()
	end
end

local function FinishMeleeOffer()
	if ns.db then
		ns.db.meleeBarOffered = true
	end
	if options.frame and options.frame.Refresh then
		options.frame:Refresh()
	else
		ns.OnSettingChanged()
	end
	if options.meleeOffer then
		options.meleeOffer:Hide()
	end
end

local function MeleeOfferWanted()
	local db = ns.db
	if not db or not ns.isHunter then
		return false
	end
	if db.meleeBar ~= "off" then
		return false
	end
	if db.meleeBarOffered == true then
		return false
	end
	return true
end

local function InCombatLocked()
	if type(InCombatLockdown) ~= "function" then
		return false
	end
	local ok, locked = pcall(InCombatLockdown)
	return ok and locked == true
end

local function BuildMeleeOfferPopup()
	if options.meleeOffer then
		return options.meleeOffer
	end

	local frame
	for _, template in ipairs({ "DefaultPanelFlatTemplate", "BasicFrameTemplateWithInset" }) do
		local ok, created = pcall(CreateFrame, "Frame", "HunterSwingForeverMeleeOffer", UIParent, template)
		if ok and created then
			frame = created
			break
		end
	end
	if not frame or not (frame.NineSlice or frame.Bg or frame.Inset) then
		frame = CreateFrame("Frame", "HunterSwingForeverMeleeOffer", UIParent)
		local bg = SolidBox(frame, "BACKGROUND", 0.06, 0.06, 0.07, 0.96)
		bg:SetAllPoints(frame)
	end
	options.meleeOffer = frame

	frame:SetSize(432, 274)
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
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

	local titleText = "New: melee timer for weaving"
	if type(frame.SetTitle) == "function" then
		frame:SetTitle(titleText)
	elseif frame.TitleContainer and frame.TitleContainer.TitleText then
		frame.TitleContainer.TitleText:SetText(titleText)
	elseif frame.TitleText then
		frame.TitleText:SetText(titleText)
	else
		local titleString = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		titleString:SetPoint("TOP", frame, "TOP", 0, -6)
		titleString:SetText(titleText)
	end

	if not frame.CloseButton then
		local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	end

	local escapeList = _G.UISpecialFrames
	if type(escapeList) == "table" and type(tinsert) == "function" then
		tinsert(escapeList, "HunterSwingForeverMeleeOffer")
	end

	local heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	heading:SetPoint("TOPLEFT", frame, "TOPLEFT", 22, -38)
	heading:SetText(titleText)

	local body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	body:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6)
	body:SetWidth(388)
	body:SetJustifyH("LEFT")
	body:SetText("A second gold bar times your melee swings under the Auto Shot bar, so you can weave without guessing. On Forever each melee swing restarts Auto Shot.")

	local stage = CreateFrame("Frame", nil, frame)
	stage:SetSize(388, 82)
	stage:SetPoint("TOP", frame, "TOP", 0, -104)
	SolidBox(stage, "BACKGROUND", 0.09, 0.09, 0.11, 1):SetAllPoints(stage)
	FrameOutline(stage, 0.24, 0.26, 0.30, 0.9)
	LayoutMiniBar(NewMiniBar(stage), stage, { width = 224, height = 16, icon = true, timer = true, border = "fine", y = 13 })
	LayoutMiniBar(NewMiniBar(stage), stage, {
		width = 224,
		height = 10,
		border = "fine",
		fill = { 0.85, 0.70, 0.35, 1 },
		zone = false,
		fillFraction = 0.42,
		timer = true,
		timerText = "1.6",
		y = -13,
	})

	local enable = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	enable:SetSize(170, 24)
	enable:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 22, 20)
	enable:SetText("Enable melee bar")
	AttachTooltip(enable, "Enable melee bar", "Stacks a gold melee timer under the Auto Shot bar. You can turn it off anytime in Customize > Melee bar.")
	enable:SetScript("OnClick", function()
		if ns.db then
			ns.db.meleeBar = "stack"
		end
		if type(ns.SaveActiveProfile) == "function" then
			ns.SaveActiveProfile()
		end
		FinishMeleeOffer()
	end)

	local keep = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	keep:SetSize(140, 24)
	keep:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -22, 20)
	keep:SetText("Keep one bar")
	AttachTooltip(keep, "Keep one bar", "Nothing changes: your single bar keeps switching to MELEE in melee range.")
	keep:SetScript("OnClick", function()
		FinishMeleeOffer()
	end)

	frame:SetScript("OnHide", function()
		if ns.db and ns.db.meleeBarOffered ~= true then
			ns.db.meleeBarOffered = true
		end
		options.meleeOfferPending = false
	end)

	return frame
end

function ns.ShowMeleeBarOffer()
	if not MeleeOfferWanted() then
		return
	end
	if options.welcome and type(options.welcome.IsShown) == "function" and options.welcome:IsShown() then
		options.meleeOfferPending = true
		return
	end
	if InCombatLocked() then
		options.meleeOfferPending = true
		return
	end
	options.meleeOfferPending = false
	local frame = BuildMeleeOfferPopup()
	frame:Show()
	if type(frame.Raise) == "function" then
		frame:Raise()
	end
end

function ns.ScheduleMeleeBarOffer(delay)
	if not MeleeOfferWanted() then
		return
	end
	if options.meleeOfferScheduled then
		return
	end
	options.meleeOfferScheduled = true
	local function Fire()
		options.meleeOfferScheduled = false
		ns.ShowMeleeBarOffer()
	end
	if C_Timer and type(C_Timer.After) == "function" then
		C_Timer.After(delay or 2.5, Fire)
	else
		Fire()
	end
end

function ns.ScheduleUpdatePopup()
	if not ns.db or not ns.isHunter then
		return
	end
	ns.ScheduleMeleeBarOffer(2.5)
	if options.welcomeScheduled then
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
