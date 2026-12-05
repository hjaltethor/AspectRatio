local _, ns = ...

local ROW_HEIGHT = 34

function ns.CreateOptions()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local db = ns.db

    local panel = CreateFrame("Frame")

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Aspect Ratio")

    local desc = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetText("Choose which aspect you want to be reminded about in each type of content.")

    local current = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    current:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -12)

    local dropdowns = {}
    for i, ctx in ipairs(ns.CONTEXTS) do
        local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        label:SetPoint("TOPLEFT", current, "BOTTOMLEFT", 0, -24 - (i - 1) * ROW_HEIGHT)
        label:SetWidth(180)
        label:SetJustifyH("LEFT")
        label:SetText(ctx.label)

        local dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
        dropdown:SetPoint("LEFT", label, "RIGHT", 10, 0)
        dropdown:SetWidth(240)
        dropdown:SetupMenu(function(_, root)
            local function IsSelected(value)
                return ns.ResolveChoice(db.aspects[ctx.key]) == value
            end
            local function SetSelected(value)
                db.aspects[ctx.key] = value
                ns.Update()
            end
            root:CreateRadio("Any aspect", IsSelected, SetSelected, "any")
            root:CreateRadio("No reminder", IsSelected, SetSelected, "off")
            root:CreateDivider()
            for _, aspect in ipairs(ns.GetKnownAspects()) do
                root:CreateRadio(("|T%s:16|t %s"):format(aspect.icon, aspect.name), IsSelected, SetSelected, aspect.name)
            end
        end)
        dropdowns[#dropdowns + 1] = dropdown
    end

    local Refresh
    local y = -24 - #ns.CONTEXTS * ROW_HEIGHT - 12
    local checkboxes = {}
    local function Checkbox(text, key, x)
        local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        cb:SetPoint("TOPLEFT", current, "BOTTOMLEFT", x - 4, y)
        cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.label:SetText(text)
        cb:SetScript("OnClick", function(self)
            db[key] = self:GetChecked() and true or false
            ns.Update()
            Refresh()
        end)
        cb.key = key
        checkboxes[#checkboxes + 1] = cb
        return cb
    end
    for _, opt in ipairs({
        { "Only remind in combat", "combatOnly" },
        { "Play warning sound", "sound" },
        { "Hide while mounted", "hideMounted" },
        { "Click the reminder to cast your last used aspect, or the one required here (out of combat)", "clickCast" },
    }) do
        Checkbox(opt[1], opt[2], 0)
        y = y - 28
    end

    local appearance = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    appearance:SetPoint("TOPLEFT", current, "BOTTOMLEFT", 0, y - 12)
    appearance:SetText("Appearance")
    y = y - 32
    Checkbox("Show border", "showBorder", 0)
    local blinkCheckbox = Checkbox("Blink", "blink", 140)
    Checkbox("Show text", "showText", 280)
    y = y - 34

    local function OpenColorPicker(color, onChange)
        local prev = { r = color.r, g = color.g, b = color.b }
        local function Apply()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            onChange(r, g, b)
        end
        local function Cancel(previous)
            local p = type(previous) == "table" and previous.r and previous or prev
            onChange(p.r, p.g, p.b)
        end
        if ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({
                r = prev.r, g = prev.g, b = prev.b, hasOpacity = false,
                swatchFunc = Apply, cancelFunc = Cancel,
            })
        else
            -- Older API: clear callbacks before SetColorRGB so another addon's func isn't fired.
            ColorPickerFrame:Hide()
            ColorPickerFrame.func, ColorPickerFrame.opacityFunc, ColorPickerFrame.cancelFunc = nil, nil, nil
            ColorPickerFrame.hasOpacity = false
            ColorPickerFrame.previousValues = prev
            ColorPickerFrame:SetColorRGB(prev.r, prev.g, prev.b)
            ColorPickerFrame.func, ColorPickerFrame.cancelFunc = Apply, Cancel
            ShowUIPanel(ColorPickerFrame)
        end
    end

    local swatches = {}
    local function ColorSwatch(text, key, x)
        local btn = CreateFrame("Button", nil, panel)
        btn:SetSize(20, 20)
        btn:SetPoint("TOPLEFT", current, "BOTTOMLEFT", x + 2, y)
        local edge = btn:CreateTexture(nil, "BACKGROUND")
        edge:SetAllPoints()
        edge:SetColorTexture(0.6, 0.6, 0.6)
        btn.color = btn:CreateTexture(nil, "ARTWORK")
        btn.color:SetPoint("TOPLEFT", 2, -2)
        btn.color:SetPoint("BOTTOMRIGHT", -2, 2)
        local swatchLabel = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        swatchLabel:SetPoint("LEFT", btn, "RIGHT", 8, 0)
        swatchLabel:SetText(text)
        btn.Update = function()
            local c = db[key]
            btn.color:SetColorTexture(c.r, c.g, c.b)
        end
        btn:SetScript("OnClick", function()
            OpenColorPicker(db[key], function(r, g, b)
                ns.SetColor(key, r, g, b)
                btn.Update()
            end)
        end)
        swatches[#swatches + 1] = btn
    end
    -- Two-column rows below the checkboxes; COL2 keeps the second column inside the ~665px canvas.
    local COL2, LABEL_WIDTH, CONTROL_WIDTH = 316, 64, 190
    local function RowLabel(text, x, dy)
        local rowLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        rowLabel:SetPoint("TOPLEFT", current, "BOTTOMLEFT", x, y - dy)
        rowLabel:SetSize(LABEL_WIDTH, 20)
        rowLabel:SetJustifyH("LEFT")
        rowLabel:SetText(text)
        return rowLabel
    end
    local function Dropdown(text, x, dy, setup)
        local dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
        dropdown:SetPoint("LEFT", RowLabel(text, x, dy), "RIGHT", 6, 0)
        dropdown:SetWidth(CONTROL_WIDTH)
        dropdown:SetupMenu(setup)
        dropdowns[#dropdowns + 1] = dropdown
        return dropdown
    end

    if ColorPickerFrame then
        ColorSwatch("Text color", "textColor", 0)
        ColorSwatch("Border color", "borderColor", 140)
    end
    Dropdown("Outline", COL2, 0, function(_, root)
        local function IsSelected(value) return db.outline == value end
        local function SetSelected(value) ns.SetOutline(value) end
        root:CreateRadio("None", IsSelected, SetSelected, "NONE")
        root:CreateRadio("Outline", IsSelected, SetSelected, "OUTLINE")
        root:CreateRadio("Thick outline", IsSelected, SetSelected, "THICKOUTLINE")
    end)
    y = y - 34

    local function NormPath(path) return type(path) == "string" and path:gsub("/", "\\"):lower() or nil end
    -- Rebuilt each time the menu opens so fonts registered later via LibSharedMedia show up.
    local fontDropdown = Dropdown("Font", 0, 8, function(_, root)
        local function IsSelected(font)
            if not font then return not db.font end
            return NormPath(db.font) == NormPath(font.path)
        end
        local function SetSelected(font)
            if font then ns.SetFont(font.path, font.lsm and font.name or nil) else ns.SetFont(false) end
        end
        if root.SetScrollMode then root:SetScrollMode(400) end
        root:CreateRadio("Default", IsSelected, SetSelected, false)
        for _, font in ipairs(ns.GetFonts()) do
            root:CreateRadio(font.name, IsSelected, SetSelected, font)
        end
    end)
    -- Only shown when nothing matches, i.e. the saved font is unavailable and the default is used.
    if fontDropdown.SetDefaultText then fontDropdown:SetDefaultText("Unavailable (using default)") end

    local sliders, refreshing = {}, false
    local function Percent(value) return ("%d%%"):format(math.floor(value + 0.5)) end
    local function Slider(text, x, minValue, maxValue, steps, get, set, format)
        if not MinimalSliderWithSteppersMixin then return end
        local slider = CreateFrame("Frame", nil, panel, "MinimalSliderWithSteppersTemplate")
        slider:SetPoint("LEFT", RowLabel(text, x, 8), "RIGHT", 6, 0)
        slider:SetWidth(CONTROL_WIDTH)
        local Label = MinimalSliderWithSteppersMixin.Label
        slider:Init(get(), minValue, maxValue, steps, {
            [Label.Right] = CreateMinimalSliderFormatter(Label.Right, format),
        })
        slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
            if not refreshing then set(math.floor(value + 0.5)) end
        end, slider)
        slider.get = get
        sliders[#sliders + 1] = slider
    end
    Slider("Text size", COL2, ns.MIN_FONT_SIZE, ns.MAX_FONT_SIZE, ns.MAX_FONT_SIZE - ns.MIN_FONT_SIZE,
        function() return db.fontSize end, ns.SetFontSize, function(value) return tostring(math.floor(value + 0.5)) end)
    y = y - 36
    Slider("Size", 0, ns.MIN_SCALE * 100, ns.MAX_SCALE * 100, (ns.MAX_SCALE - ns.MIN_SCALE) * 20,
        function() return db.scale * 100 end, function(value) ns.SetScale(value / 100) end, Percent)
    Slider("Opacity", COL2, ns.MIN_ALPHA * 100, 100, (1 - ns.MIN_ALPHA) * 20,
        function() return db.alpha * 100 end, function(value) ns.SetAlpha(value / 100) end, Percent)
    y = y - 36

    local buttonTop = y
    local function Button(text, x, onClick)
        local btn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        btn:SetSize(130, 22)
        btn:SetPoint("TOPLEFT", current, "BOTTOMLEFT", x, buttonTop)
        btn:SetText(text)
        btn:SetScript("OnClick", function() onClick(); Refresh() end)
        return btn
    end
    local unlockBtn = Button("Unlock", 0, function() ns.SetUnlocked(not ns.IsUnlocked()) end)
    local testBtn = Button("Test", 140, function() ns.SetTesting(not ns.IsTesting()) end)
    Button("Reset position", 280, ns.ResetPosition)

    local contextLabels = {}
    for _, ctx in ipairs(ns.CONTEXTS) do contextLabels[ctx.key] = ctx.label end

    Refresh = function()
        current:SetText("Current content: |cffffffff" .. contextLabels[ns.CurrentContext()] .. "|r")
        for _, dropdown in ipairs(dropdowns) do dropdown:GenerateMenu() end
        for _, cb in ipairs(checkboxes) do cb:SetChecked(db[cb.key]) end
        blinkCheckbox:SetEnabled(db.showBorder)
        blinkCheckbox.label:SetFontObject(db.showBorder and GameFontHighlight or GameFontDisable)
        for _, swatch in ipairs(swatches) do swatch.Update() end
        refreshing = true
        for _, slider in ipairs(sliders) do slider:SetValue(slider.get()) end
        refreshing = false
        unlockBtn:SetText(ns.IsUnlocked() and "Lock" or "Unlock")
        testBtn:SetText(ns.IsTesting() and "Stop test" or "Test")
    end
    panel:SetScript("OnShow", Refresh)

    local category = Settings.RegisterCanvasLayoutCategory(panel, "Aspect Ratio")
    Settings.RegisterAddOnCategory(category)
    ns.OpenOptions = function()
        Settings.OpenToCategory(category:GetID())
    end
end
