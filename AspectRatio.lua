local ADDON_NAME, ns = ...

-- Base IDs (Hawk, Monkey, Cheetah, Pack, Beast, Wild, Viper, Dragonhawk) give localized names.
local ASPECT_SPELL_IDS = { 13165, 13163, 5118, 13159, 13161, 20043, 34074, 61846 }
local ASPECT_NAMES_EN = {
    "Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Cheetah", "Aspect of the Pack",
    "Aspect of the Beast", "Aspect of the Wild", "Aspect of the Viper", "Aspect of the Dragonhawk",
    "Aspect of the Fox", "Aspect of the Iron Hawk",
}
local FALLBACK_ICON = "Interface\\Icons\\Spell_Nature_RavenForm"
local SOUND_THROTTLE = 10

local DEFAULTS = {
    combatOnly = false, sound = true, hideMounted = true, point = "CENTER", x = 0, y = 150, scale = 1,
    clickCast = true, blink = true, showText = true, showBorder = true, alpha = 1,
}
local MIN_SCALE, MAX_SCALE = 0.5, 2
local MIN_ALPHA = 0.25
local BORDER_ALPHA = 0.9
-- Stored as { r, g, b } tables in AspectRatioDB; default white.
local COLOR_KEYS = { "textColor", "borderColor" }

-- Per-content choice: "any", "off", or a localized aspect name.
local CONTEXTS = {
    { key = "world", label = "Open world", default = "any" },
    { key = "city", label = "City / Inn (resting)", default = "off" },
    { key = "dungeon", label = "Dungeon", default = "any" },
    { key = "raid", label = "Raid", default = "any" },
    { key = "pvp", label = "Battleground / Arena", default = "any" },
}

local db
local aspectNames, aspectIDs = {}, {}
local knownList, knownByName, knownIDs = {}, {}, {}
local knowsAspect = false
local bestIcon = FALLBACK_ICON
-- Active aspect name, false when none, nil when unknown.
local cachedActive
local shown = false
local lastSound = 0
local unlocked, testing = false, false
local inCombat = false

local function Readable(v)
    return not (issecretvalue and issecretvalue(v))
end

local function Unpack(ok, ...)
    if ok then return ... end
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    return Unpack(pcall(fn, ...))
end

local function SpellInfo(spell)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = SafeCall(C_Spell.GetSpellInfo, spell)
        if type(info) == "table" then return info.name, info.spellID, info.iconID end
        return nil
    end
    local name, _, icon, _, _, _, id = SafeCall(GetSpellInfo, spell)
    return name, id, icon
end

local function IsKnown(id)
    if not id then return false end
    if C_SpellBook and SafeCall(C_SpellBook.IsSpellKnown, id) == true then return true end
    if SafeCall(IsPlayerSpell, id) == true then return true end
    if SafeCall(IsSpellKnown, id) == true then return true end
    return false
end

local function IsAspectName(name)
    return aspectNames[name] or name:find("^Aspect of ") ~= nil
end

local function AspectSpellName(spellID)
    if not Readable(spellID) or type(spellID) ~= "number" then return nil end
    local name = SpellInfo(spellID)
    if not (Readable(name) and type(name) == "string") then return nil end
    if aspectIDs[spellID] or IsAspectName(name) then return name end
end

---------------------------------------------------------------------------
-- Reminder frame
---------------------------------------------------------------------------
local frame = CreateFrame("Frame", "AspectRatioFrame", UIParent)
frame:SetSize(56, 56)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:EnableMouse(false)
frame:Hide()

local border = frame:CreateTexture(nil, "BACKGROUND")
border:SetPoint("TOPLEFT", -3, 3)
border:SetPoint("BOTTOMRIGHT", 3, -3)
border:SetColorTexture(1, 1, 1, BORDER_ALPHA)

local icon = frame:CreateTexture(nil, "ARTWORK")
icon:SetAllPoints()
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
icon:SetTexture(FALLBACK_ICON)

local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
label:SetPoint("TOP", frame, "BOTTOM", 0, -6)
label:SetTextColor(1, 1, 1)

-- The client's own font for the label; used for "Default" and whenever a saved font is unavailable.
local DEFAULT_FONT, DEFAULT_FONT_SIZE, DEFAULT_FONT_FLAGS = label:GetFont()
DEFAULT_FONT = type(DEFAULT_FONT) == "string" and DEFAULT_FONT or "Fonts\\FRIZQT__.TTF"
DEFAULT_FONT_SIZE = math.floor((tonumber(DEFAULT_FONT_SIZE) or 16) + 0.5)
DEFAULT_FONT_FLAGS = type(DEFAULT_FONT_FLAGS) == "string" and DEFAULT_FONT_FLAGS or ""
local MIN_FONT_SIZE = math.min(8, DEFAULT_FONT_SIZE)
local MAX_FONT_SIZE = math.max(32, DEFAULT_FONT_SIZE)
local OUTLINES = { NONE = true, OUTLINE = true, THICKOUTLINE = true }
local function OutlineOf(flags)
    if flags:find("THICKOUTLINE") then return "THICKOUTLINE" end
    if flags:find("OUTLINE") then return "OUTLINE" end
    return "NONE"
end
DEFAULTS.font = false
DEFAULTS.fontSize = DEFAULT_FONT_SIZE
DEFAULTS.outline = OutlineOf(DEFAULT_FONT_FLAGS)
local BUILTIN_FONTS = {
    { name = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
    { name = "Arial Narrow", path = "Fonts\\ARIALN.TTF" },
    { name = "Morpheus", path = "Fonts\\MORPHEUS.TTF" },
    { name = "Skurri", path = "Fonts\\SKURRI.TTF" },
}

local pulse = border:CreateAnimationGroup()
pulse:SetLooping("BOUNCE")
local fade = pulse:CreateAnimation("Alpha")
fade:SetFromAlpha(1)
fade:SetToAlpha(0.2)
fade:SetDuration(0.5)
fade:SetSmoothing("IN_OUT")


-- Secure click-to-cast overlay. Kept separate (and anchored to UIParent, not the reminder)
-- so the reminder itself stays unprotected and can still show/hide in combat.
local castButton = CreateFrame("Button", "AspectRatioCastButton", UIParent, "SecureActionButtonTemplate")
castButton:SetSize(56, 56)
castButton:SetFrameStrata("MEDIUM")
castButton:SetFrameLevel(frame:GetFrameLevel() + 5)
castButton:SetClampedToScreen(true)
castButton:RegisterForClicks("AnyUp", "AnyDown")
castButton:SetAttribute("type", "spell")
castButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
castButton:Hide()
local function HideCastTooltip()
    if GameTooltip:IsOwned(castButton) then GameTooltip:Hide() end
end

-- Shows the real tooltip of the spell a click would cast.
local function ShowCastTooltip(self)
    local spell = self:GetAttribute("spell")
    if inCombat or not spell then
        HideCastTooltip()
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local id = knownIDs[spell]
    if not (id and GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, id)) then
        GameTooltip:SetText(spell)
    end
    GameTooltip:Show()
end

castButton:SetScript("OnEnter", ShowCastTooltip)
castButton:SetScript("OnLeave", HideCastTooltip)
castButton:SetScript("OnHide", HideCastTooltip)

-- Optional: fonts other addons registered with LibSharedMedia-3.0.
local function GetLSM()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

local function NormPath(path)
    return type(path) == "string" and path:gsub("/", "\\"):lower() or nil
end

-- Built-in fonts plus LSM fonts, de-duplicated by path. Built on demand, as LSM fonts can register late.
local function GetFonts()
    local list, seen = {}, {}
    local function Add(name, path, lsm)
        local key = NormPath(path)
        if key and not seen[key] and type(name) == "string" then
            seen[key] = true
            list[#list + 1] = { name = name, path = path, lsm = lsm }
        end
    end
    for _, f in ipairs(BUILTIN_FONTS) do Add(f.name, f.path) end
    local LSM = GetLSM()
    if LSM then
        local fonts = SafeCall(LSM.HashTable, LSM, "font")
        local names = SafeCall(LSM.List, LSM, "font")
        if type(fonts) == "table" and type(names) == "table" then
            for _, name in ipairs(names) do Add(name, fonts[name], true) end
        end
    end
    return list
end

-- Path to use for the saved font, or the default when it's no longer available (e.g. LSM addon removed).
local function ResolveFont()
    local path = db.font
    if type(path) ~= "string" then return DEFAULT_FONT end
    local LSM = GetLSM()
    if LSM and type(db.fontName) == "string" then
        local fetched = SafeCall(LSM.Fetch, LSM, "font", db.fontName, true)
        if type(fetched) == "string" then return fetched end
    end
    local key = NormPath(path)
    for _, f in ipairs(GetFonts()) do
        if NormPath(f.path) == key then return f.path end
    end
    return DEFAULT_FONT
end

local appliedFont
local function ApplyFont()
    local path = ResolveFont()
    local flags = db.outline == DEFAULTS.outline and DEFAULT_FONT_FLAGS or (db.outline == "NONE" and "" or db.outline)
    local key = path .. "|" .. db.fontSize .. "|" .. flags
    if key == appliedFont then return end
    appliedFont = key
    local ok, result = pcall(label.SetFont, label, path, db.fontSize, flags)
    if not ok or result == false or not label:GetFont() then
        label:SetFont(DEFAULT_FONT, db.fontSize, flags)
    end
end

local function ApplyAppearance()
    if not db then return end
    frame:SetAlpha(db.alpha)
    local tc, bc = db.textColor, db.borderColor
    label:SetTextColor(tc.r, tc.g, tc.b)
    border:SetColorTexture(bc.r, bc.g, bc.b, BORDER_ALPHA)
    border:SetShown(db.showBorder)
    label:SetShown(db.showText or unlocked)
    ApplyFont()
    if db.blink and db.showBorder and frame:IsShown() then
        if not pulse:IsPlaying() then pulse:Play() end
    else
        pulse:Stop()
    end
    if not InCombatLockdown() then castButton:SetAlpha(db.alpha) end
end

frame:SetScript("OnShow", ApplyAppearance)
frame:SetScript("OnHide", function() pulse:Stop() end)

local function ClampAlpha(alpha)
    alpha = tonumber(alpha) or DEFAULTS.alpha
    return math.min(1, math.max(MIN_ALPHA, alpha))
end

local function SetAlpha(alpha)
    db.alpha = ClampAlpha(alpha)
    ApplyAppearance()
end

local function Channel(v)
    v = tonumber(v)
    return v and math.min(1, math.max(0, v))
end

local function ValidColor(c)
    if type(c) == "table" then
        local r, g, b = Channel(c.r), Channel(c.g), Channel(c.b)
        if r and g and b then return { r = r, g = g, b = b } end
    end
    return { r = 1, g = 1, b = 1 }
end

local function SetColor(key, r, g, b)
    db[key] = ValidColor({ r = r, g = g, b = b })
    ApplyAppearance()
end

local function ClampFontSize(size)
    size = math.floor((tonumber(size) or DEFAULTS.fontSize) + 0.5)
    return math.min(MAX_FONT_SIZE, math.max(MIN_FONT_SIZE, size))
end

-- path false = the client's default font; name is the LSM name, if any.
local function SetFont(path, name)
    db.font = type(path) == "string" and path or false
    db.fontName = db.font and name or nil
    ApplyAppearance()
end

local function SetFontSize(size)
    db.fontSize = ClampFontSize(size)
    ApplyAppearance()
end

local function SetOutline(outline)
    db.outline = OUTLINES[outline] and outline or DEFAULTS.outline
    ApplyAppearance()
end

local function ApplyPosition()
    frame:SetScale(db.scale)
    frame:ClearAllPoints()
    frame:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    if not InCombatLockdown() then
        castButton:SetScale(db.scale)
        castButton:ClearAllPoints()
        castButton:SetPoint(db.point, UIParent, db.point, db.x, db.y)
    end
end

frame:SetScript("OnDragStart", function(self)
    if unlocked then self:StartMoving() end
end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint()
    db.point, db.x, db.y = point, x, y
    ApplyPosition()
end)

-- Protected frames can only be changed out of combat; PLAYER_REGEN_DISABLED hides it before lockdown.
local function SyncCastButton(spell)
    if InCombatLockdown() then return end
    if inCombat or unlocked or not (spell and db.clickCast and frame:IsShown()) then
        castButton:Hide()
        return
    end
    if castButton:GetAttribute("spell") ~= spell then
        castButton:SetAttribute("spell", spell)
        if GameTooltip:IsOwned(castButton) then ShowCastTooltip(castButton) end
    end
    castButton:Show()
end

-- Offset from the frame's anchor point to its center, in unscaled frame units.
local function CenterOffset(point)
    local w, h = frame:GetSize()
    local cx = point:find("LEFT") and w / 2 or point:find("RIGHT") and -w / 2 or 0
    local cy = point:find("TOP") and -h / 2 or point:find("BOTTOM") and h / 2 or 0
    return cx, cy
end

local function ClampScale(scale)
    scale = tonumber(scale) or DEFAULTS.scale
    return math.min(MAX_SCALE, math.max(MIN_SCALE, scale))
end

-- SetPoint offsets are in the frame's scaled space, so rescale them to keep the icon's center in place.
local function SetScale(scale)
    scale = ClampScale(scale)
    local old = db.scale
    if scale == old then return end
    local cx, cy = CenterOffset(db.point)
    db.x = (db.x + cx) * old / scale - cx
    db.y = (db.y + cy) * old / scale - cy
    db.scale = scale
    ApplyPosition()
end

---------------------------------------------------------------------------
-- Aspect detection
---------------------------------------------------------------------------
local function RefreshKnownAspects()
    wipe(aspectNames)
    wipe(aspectIDs)
    wipe(knownList)
    wipe(knownByName)
    wipe(knownIDs)
    knowsAspect = false
    bestIcon = nil

    local candidates = {}
    for _, id in ipairs(ASPECT_SPELL_IDS) do
        aspectIDs[id] = true
        local name = SpellInfo(id)
        if type(name) == "string" then candidates[#candidates + 1] = name end
    end
    for _, name in ipairs(ASPECT_NAMES_EN) do candidates[#candidates + 1] = name end

    for _, candidate in ipairs(candidates) do
        aspectNames[candidate] = true
        local name, id, iconID = SpellInfo(candidate)
        if type(name) == "string" and type(id) == "number" then
            aspectNames[name] = true
            aspectIDs[id] = true
            if IsKnown(id) and not knownByName[name] then
                knowsAspect = true
                knownByName[name] = iconID or FALLBACK_ICON
                knownIDs[name] = id
                knownList[#knownList + 1] = { name = name, icon = knownByName[name] }
                bestIcon = bestIcon or iconID
            end
        end
    end
    bestIcon = bestIcon or FALLBACK_ICON
end

local function FromPlayer(aura)
    local src = aura.sourceUnit
    if Readable(src) and type(src) == "string" then
        return src == "player" or UnitIsUnit(src, "player")
    end
    local own = aura.isFromPlayerOrPlayerPet
    if Readable(own) and type(own) == "boolean" then return own end
    return true
end

-- Some clients put aspects on the stance bar, which stays readable in combat.
local function StanceAspect()
    local count = SafeCall(GetNumShapeshiftForms)
    if not Readable(count) or type(count) ~= "number" then return nil end
    for i = 1, count do
        local _, active, _, spellID = SafeCall(GetShapeshiftFormInfo, i)
        if Readable(active) and active then
            local name = AspectSpellName(spellID)
            if name then return name end
        end
    end
end

-- Returns the active aspect name, false for none, or nil when aura data is restricted.
local function AspectActive()
    local stance = StanceAspect()
    if stance then return stance end

    local api = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if api then
        local uncertain = false
        for i = 1, 255 do
            local ok, aura = pcall(api, "player", i, "HELPFUL")
            if not ok or not Readable(aura) then uncertain = true; break end
            if aura == nil then break end
            local name = aura.name
            local nameOK = Readable(name) and type(name) == "string"
            local aspect
            if nameOK then
                aspect = IsAspectName(name) and name
            else
                aspect = AspectSpellName(aura.spellId)
            end
            if aspect then
                if FromPlayer(aura) then return aspect end
            elseif not nameOK then
                uncertain = true
            end
        end
        if not uncertain then return false end
    end

    local byID = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if byID then
        for id in pairs(aspectIDs) do
            local ok, aura = pcall(byID, id)
            if ok and Readable(aura) and aura then
                local name = AspectSpellName(id)
                if name then return name end
            end
        end
    end
    return nil
end

local function CurrentContext()
    local inInstance, instanceType = IsInInstance()
    if inInstance then
        if instanceType == "party" then return "dungeon" end
        if instanceType == "raid" then return "raid" end
        if instanceType == "pvp" or instanceType == "arena" then return "pvp" end
    end
    if IsResting() then return "city" end
    return "world"
end

-- Falls back to "any" when the chosen aspect isn't known (e.g. not learned yet).
local function ResolveChoice(choice)
    if choice == "off" then return "off" end
    if choice ~= "any" and knownByName[choice] then return choice end
    return "any"
end

-- Aspect cast when clicking a "No Aspect" reminder: the last one used, else the first known (Hawk first).
local function ClickAspect()
    if knownByName[db.lastAspect] then return db.lastAspect end
    return knownList[1] and knownList[1].name
end

-- Icon for "No Aspect": the aspect a click would cast.
local function ClickIcon()
    return knownByName[ClickAspect()] or bestIcon
end

local function SetActive(active)
    cachedActive = active
    if type(active) == "string" then db.lastAspect = active end
end

---------------------------------------------------------------------------
-- Update loop
---------------------------------------------------------------------------
local function ShouldRemind()
    if not knowsAspect then return false end
    local active = AspectActive()
    if active ~= nil then SetActive(active) end

    if UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return false end
    if UnitInVehicle and UnitInVehicle("player") then return false end
    if db.hideMounted and IsMounted() then return false end
    if db.combatOnly and not InCombatLockdown() then return false end

    local desired = ResolveChoice(db.aspects[CurrentContext()])
    if desired == "off" or cachedActive == nil then return false end
    if desired == "any" then return cachedActive == false, desired end
    return cachedActive ~= desired, desired
end

local function Update()
    if not db then return end
    ApplyAppearance()
    if unlocked or testing then
        icon:SetTexture(ClickIcon())
        label:SetText(unlocked and "Drag to move\n/aspectratio lock" or "No Aspect")
        frame:Show()
        SyncCastButton(not unlocked and ClickAspect())
        return
    end

    local remind, desired = ShouldRemind()
    if remind and not shown and db.sound then
        local now = GetTime()
        if now - lastSound >= SOUND_THROTTLE then
            lastSound = now
            PlaySound(SOUNDKIT.RAID_WARNING, "Master")
        end
    end
    shown = remind
    if desired == "any" then
        icon:SetTexture(ClickIcon())
        label:SetText("No Aspect")
    elseif desired then
        icon:SetTexture(knownByName[desired])
        label:SetText("Use " .. desired)
    end
    frame:SetShown(remind)
    SyncCastButton(remind and (desired == "any" and ClickAspect() or desired))
end

local function SetUnlocked(value)
    unlocked = value
    frame:EnableMouse(value)
    Update()
end

local function ResetPosition()
    db.point = DEFAULTS.point
    db.x, db.y = DEFAULTS.x / db.scale, DEFAULTS.y / db.scale
    ApplyPosition()
end

ns.CONTEXTS = CONTEXTS
ns.CurrentContext = CurrentContext
ns.ResolveChoice = ResolveChoice
ns.Update = Update
ns.SetUnlocked = SetUnlocked
ns.ResetPosition = ResetPosition
ns.SetScale = SetScale
ns.MIN_SCALE, ns.MAX_SCALE = MIN_SCALE, MAX_SCALE
ns.SetAlpha = SetAlpha
ns.MIN_ALPHA = MIN_ALPHA
ns.SetColor = SetColor
ns.GetFonts = GetFonts
ns.SetFont = SetFont
ns.SetFontSize = SetFontSize
ns.SetOutline = SetOutline
ns.MIN_FONT_SIZE, ns.MAX_FONT_SIZE = MIN_FONT_SIZE, MAX_FONT_SIZE
ns.GetKnownAspects = function() return knownList end
ns.IsUnlocked = function() return unlocked end
ns.IsTesting = function() return testing end
ns.SetTesting = function(value) testing = value; Update() end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        local _, class = UnitClass("player")
        if class ~= "HUNTER" then
            self:UnregisterAllEvents()
            return
        end

        AspectRatioDB = AspectRatioDB or {}
        db = AspectRatioDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        db.scale = ClampScale(db.scale)
        db.alpha = ClampAlpha(db.alpha)
        for _, key in ipairs(COLOR_KEYS) do db[key] = ValidColor(db[key]) end
        db.fontSize = ClampFontSize(db.fontSize)
        if not OUTLINES[db.outline] then db.outline = DEFAULTS.outline end
        if type(db.font) ~= "string" then db.font, db.fontName = false, nil end
        db.clickAspect = nil
        if type(db.aspects) ~= "table" then db.aspects = {} end
        for _, ctx in ipairs(CONTEXTS) do
            if db.aspects[ctx.key] == nil then db.aspects[ctx.key] = ctx.default end
        end
        ns.db = db
        inCombat = InCombatLockdown()
        ApplyPosition()
        RefreshKnownAspects()
        ns.CreateOptions()

        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("PLAYER_DEAD")
        self:RegisterEvent("PLAYER_ALIVE")
        self:RegisterEvent("PLAYER_UNGHOST")
        self:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
        self:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
        self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        self:RegisterEvent("PLAYER_UPDATE_RESTING")
        self:RegisterUnitEvent("UNIT_AURA", "player")
        self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        C_Timer.NewTicker(1, Update)
    elseif event == "SPELLS_CHANGED" then
        RefreshKnownAspects()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        local name = AspectSpellName(spellID)
        if name then SetActive(name) end
    elseif event == "PLAYER_DEAD" then
        cachedActive = false
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        HideCastTooltip()
        if not InCombatLockdown() then castButton:Hide() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        ApplyPosition()
    end
    Update()
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffabd473Aspect Ratio|r: " .. msg)
end

local function OnOff(v) return v and "|cff00ff00on|r" or "|cffff0000off|r" end

SLASH_ASPECTRATIO1 = "/aspectratio"
SlashCmdList.ASPECTRATIO = function(msg)
    if not db then
        Print("only active on hunters.")
        return
    end
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" and ns.OpenOptions then
        ns.OpenOptions()
    elseif cmd == "unlock" then
        SetUnlocked(true)
        Print("unlocked. Drag the icon, then type /aspectratio lock.")
    elseif cmd == "lock" then
        SetUnlocked(false)
        Print("locked.")
    elseif cmd == "combat" then
        db.combatOnly = not db.combatOnly
        Print("combat only: " .. OnOff(db.combatOnly))
    elseif cmd == "sound" then
        db.sound = not db.sound
        Print("sound: " .. OnOff(db.sound))
    elseif cmd == "mount" then
        db.hideMounted = not db.hideMounted
        Print("hide while mounted: " .. OnOff(db.hideMounted))
    elseif cmd == "click" then
        db.clickCast = not db.clickCast
        Print("click to cast (out of combat): " .. OnOff(db.clickCast))
    elseif cmd == "test" then
        testing = not testing
        Print("test mode: " .. OnOff(testing))
    elseif cmd == "scale" then
        local pct = tonumber((arg:gsub("%%$", "")))
        if pct and pct >= MIN_SCALE * 100 and pct <= MAX_SCALE * 100 then
            SetScale(math.floor(pct + 0.5) / 100)
            Print(("scale: %d%%"):format(math.floor(db.scale * 100 + 0.5)))
        else
            Print(("usage: /aspectratio scale <%d-%d> (currently %d%%)"):format(
                MIN_SCALE * 100, MAX_SCALE * 100, math.floor(db.scale * 100 + 0.5)))
        end
    elseif cmd == "reset" then
        ResetPosition()
        Print("position reset.")
    else
        Print("commands:")
        Print("/aspectratio - open options")
        Print("/aspectratio unlock | lock - move the reminder")
        Print("/aspectratio combat - only remind in combat (" .. OnOff(db.combatOnly) .. ")")
        Print("/aspectratio sound - toggle warning sound (" .. OnOff(db.sound) .. ")")
        Print("/aspectratio mount - hide while mounted (" .. OnOff(db.hideMounted) .. ")")
        Print("/aspectratio click - click the reminder to cast your last used aspect, or the one required here, out of combat (" .. OnOff(db.clickCast) .. ")")
        Print("/aspectratio test - toggle test display")
        Print(("/aspectratio scale <%d-%d> - resize the reminder (%d%%)"):format(
            MIN_SCALE * 100, MAX_SCALE * 100, math.floor(db.scale * 100 + 0.5)))
        Print("/aspectratio reset - reset position")
    end
    Update()
end
