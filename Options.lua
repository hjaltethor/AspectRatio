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
    if ColorPickerFrame then
        ColorSwatch("Text color", "textColor", 0)
        ColorSwatch("Border color", "borderColor", 140)
        y = y - 28
    end
    y = y - 6

    local sliders, refreshing = {}, false
    local function Slider(text, minPct, maxPct, get, set)
        if not MinimalSliderWithSteppersMixin then return end
        local sliderLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        sliderLabel:SetPoint("TOPLEFT", current, "BOTTOMLEFT", 0, y - 8)
        sliderLabel:SetWidth(180)
        sliderLabel:SetJustifyH("LEFT")
        sliderLabel:SetText(text)

        local slider = CreateFrame("Frame", nil, panel, "MinimalSliderWithSteppersTemplate")
        slider:SetPoint("LEFT", sliderLabel, "RIGHT", 10, 0)
        slider:SetWidth(240)
        local Label = MinimalSliderWithSteppersMixin.Label
        slider:Init(get() * 100, minPct, maxPct, (maxPct - minPct) / 5, {
            [Label.Right] = CreateMinimalSliderFormatter(Label.Right, function(value)
                return ("%d%%"):format(math.floor(value + 0.5))
            end),
        })
        slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
            if not refreshing then set(math.floor(value + 0.5) / 100) end
        end, slider)
        slider.get = get
        sliders[#sliders + 1] = slider
        y = y - 36
    end
    Slider("Size", ns.MIN_SCALE * 100, ns.MAX_SCALE * 100, function() return db.scale end, ns.SetScale)
    Slider("Opacity", ns.MIN_ALPHA * 100, 100, function() return db.alpha end, ns.SetAlpha)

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
        for _, slider in ipairs(sliders) do slider:SetValue(slider.get() * 100) end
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
