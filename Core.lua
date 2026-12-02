-- ForeverUI: Core
-- Shared colors, layout, widget helpers and API compatibility shims.

local ADDON, ns = ...
ForeverUI = ns

ns.inits = {}
ns.flat = "Interface\\Buttons\\WHITE8x8"
ns.font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function rgb(h)
	return tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255
end
ns.rgb = rgb

ns.colors = {
	panel   = { rgb("1B2128") },
	border  = { rgb("2E3640") },
	text    = { rgb("E6E8EB") },
	muted   = { rgb("A9B0B8") },
	dim     = { rgb("6B737D") },
	accent  = { rgb("E8B04A") },
	health  = { rgb("3FB565") },
	mana    = { rgb("3B82F6") },
	enemy   = { rgb("C9433A") },
	danger  = { rgb("F26B5B") },
	xp      = { rgb("8A5CD6") },
	rested  = { rgb("4F9BFF") },
	paladin = { rgb("F48CBA") },
}

-- Positions, tuned for 1920x1080 at UI scale 1.0. Edit these to move things.
ns.layout = {
	player    = { "TOP", UIParent, "CENTER", -150, -80 },
	target    = { "TOP", UIParent, "CENTER", 150, -80 },
	cast      = { "BOTTOM", UIParent, "BOTTOM", 0, 236 },
	swing     = { "BOTTOM", UIParent, "BOTTOM", 0, 196 },
	cooldowns = { "BOTTOM", UIParent, "BOTTOM", 0, 154 },
	party     = { "TOPLEFT", UIParent, "TOPLEFT", 24, -290 },
	actionbar = { "BOTTOM", UIParent, "BOTTOM", 0, 18 },
	rightbars = { "RIGHT", UIParent, "RIGHT", -6, 0 },
	info      = { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -24, 18 },
	bagbar    = { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -96, 44 },
	minimap   = { "TOPRIGHT", UIParent, "TOPRIGHT", -6, -30 },
}

-- Blessing timer turns red when it has less than this many seconds left.
ns.blessingWarn = 30

---------------------------------------------------------------------------
-- Hiding Blizzard frames
---------------------------------------------------------------------------
ns.hider = CreateFrame("Frame")
ns.hider:Hide()

function ns.Kill(f)
	if not f then return end
	if f.UnregisterAllEvents then f:UnregisterAllEvents() end
	f:Hide()
	f:SetParent(ns.hider)
end

---------------------------------------------------------------------------
-- Widget helpers
---------------------------------------------------------------------------
local function withBackdrop(f)
	if not f.SetBackdrop and BackdropTemplateMixin then
		Mixin(f, BackdropTemplateMixin)
	end
	return f
end

-- 1px border drawn just outside a frame.
function ns.Border(f, color)
	local b = withBackdrop(CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil))
	b:SetPoint("TOPLEFT", -1, 1)
	b:SetPoint("BOTTOMRIGHT", 1, -1)
	b:SetFrameLevel(f:GetFrameLevel() + 2)
	b:SetBackdrop({ edgeFile = ns.flat, edgeSize = 1 })
	b:SetBackdropBorderColor(unpack(color or ns.colors.border))
	f.fuiBorder = b
	return b
end

function ns.SetBorderColor(f, color)
	if f.fuiBorder then f.fuiBorder:SetBackdropBorderColor(unpack(color)) end
end

function ns.Text(parent, size, justify)
	local t = parent:CreateFontString(nil, "OVERLAY")
	t:SetFont(ns.font, size or 12, "OUTLINE")
	t:SetJustifyH(justify or "LEFT")
	t:SetTextColor(unpack(ns.colors.text))
	return t
end

function ns.Bar(parent, w, h, color)
	local s = CreateFrame("StatusBar", nil, parent)
	s:SetSize(w, h)
	s:SetStatusBarTexture(ns.flat)
	s:SetStatusBarColor(unpack(color or ns.colors.health))
	s:SetMinMaxValues(0, 1)
	s:SetValue(1)
	local bg = s:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(unpack(ns.colors.panel))
	ns.Border(s)
	return s
end

-- Square icon with a border and an optional label underneath.
function ns.Icon(parent, size, withLabel)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	f.tex = f:CreateTexture(nil, "ARTWORK")
	f.tex:SetAllPoints()
	f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ns.Border(f, { 0, 0, 0, 0.6 })
	if withLabel then
		f.label = ns.Text(f, 11, "CENTER")
		f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
	end
	return f
end

-- Clickable unit frame (left click targets, right click opens the menu).
function ns.UnitButton(name, unit, w, h)
	local b = CreateFrame("Button", name, UIParent, "SecureUnitButtonTemplate")
	b:SetSize(w, h)
	b:SetAttribute("unit", unit)
	b:SetAttribute("*type1", "target")
	b:SetAttribute("*type2", "togglemenu")
	b:RegisterForClicks("AnyUp")
	b.unit = unit
	return b
end

-- Secure menus: buttons get both down and up clicks; the game casts on one
-- of them (ActionButtonUseKeyDown). Close the menu only after that one.
function ns.CastsOnKeyDown()
	return GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
end
ns.CLOSE_AFTER_CAST = [[
	local onDown = owner:GetAttribute("castOnDown") == 1
	if (message == 1) == onDown then self:GetParent():Hide() end
]]

function ns.Throttle(frame, interval, fn)
	local acc = interval
	local info = debug and debug.getinfo and debug.getinfo(fn, "S")
	local tag = info and ("tick " .. (info.short_src or "?"):match("[^/\\]+$") .. ":" .. tostring(info.linedefined)) or "tick"
	frame:SetScript("OnUpdate", function(self, elapsed)
		acc = acc + elapsed
		if acc >= interval then
			acc = 0
			ns.curTick = tag
			fn(self)
			ns.curTick = nil
		end
	end)
end

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------
function ns.FmtTime(s)
	if not s or s <= 0 then return "" end
	if s >= 3600 then return math.floor(s / 3600) .. "h" end
	if s >= 60 then return math.floor(s / 60) .. "m" end
	if s >= 10 then return tostring(math.floor(s)) end
	return string.format("%.1f", s)
end

function ns.FmtNum(n)
	if n >= 1e6 then return string.format("%.1fm", n / 1e6) end
	if n >= 1e4 then return string.format("%.1fk", n / 1e3) end
	return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- "Blessing of Might" -> "BoM", "Greater Blessing of Kings" -> "GBoK"
function ns.Abbrev(name)
	return (name:gsub("(%a)[%a']*", "%1"):gsub("%s", ""))
end

---------------------------------------------------------------------------
-- Secret values: WoW Forever hides some combat numbers from addon logic.
-- Logic only ever uses ns.clean() values; display passes raw values to
-- widgets that accept secrets (StatusBar, FontString).
---------------------------------------------------------------------------
local issecret = issecretvalue or function() return false end
ns.IsSecret = issecret

-- The value, or nil if it's a secret we can't use in logic.
function ns.clean(v)
	if issecret(v) then return nil end
	return v
end

function ns.SetBar(bar, cur, max)
	if not pcall(bar.SetMinMaxValues, bar, 0, max) then bar:SetMinMaxValues(0, 1) end
	if not pcall(bar.SetValue, bar, cur) then bar:SetValue(0) end
end

local function abbr(n)
	if not issecret(n) then return ns.FmtNum(n) end
	if AbbreviateNumbers then
		local ok, s = pcall(AbbreviateNumbers, n)
		if ok then return s end
	end
	return n
end

-- "cur / max" text that works whether or not the numbers are secret.
function ns.SetNumText(fs, cur, max)
	if not issecret(cur) and not issecret(max) then
		fs:SetText(ns.FmtNum(cur) .. " / " .. ns.FmtNum(max))
		return
	end
	if pcall(fs.SetFormattedText, fs, "%s / %s", abbr(cur), abbr(max)) then return end
	if pcall(fs.SetText, fs, abbr(cur)) then return end
	fs:SetText("")
end

-- Health percent (0-100). Returns value, mode: "plain" (usable in logic),
-- "secret" (display only) or "none".
function ns.HealthPercent(unit)
	local cur, max = ns.clean(UnitHealth(unit)), ns.clean(UnitHealthMax(unit))
	if cur and max then
		return (max > 0 and cur / max * 100 or 0), "plain"
	end
	if UnitHealthPercent then
		local curve = CurveConstants and CurveConstants.ScaleTo100
		local ok, p = pcall(UnitHealthPercent, unit, true, curve)
		if ok then
			if issecret(p) then return p, "secret" end
			if type(p) == "number" then
				if not curve then p = p * 100 end
				return p, "plain"
			end
		end
	end
	return nil, "none"
end

function ns.SetPctText(fs, unit)
	local p, mode = ns.HealthPercent(unit)
	if mode == "plain" then
		fs:SetText(math.floor(p + 0.5) .. "%")
	elseif mode == "secret" then
		if not pcall(fs.SetFormattedText, fs, "%.0f%%", p) then fs:SetText("") end
	else
		fs:SetText("")
	end
end

---------------------------------------------------------------------------
-- API compatibility (works on both classic-style and modern clients)
---------------------------------------------------------------------------
-- Returns exists, name, icon, duration, expirationTime, source, spellId.
-- Secret fields come back as nil.
function ns.Aura(unit, i, filter)
	local name, icon, duration, exp, src, spellId
	if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
		local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
		if not ok or type(a) ~= "table" then return false end
		name, icon, duration, exp, src, spellId = a.name, a.icon, a.duration, a.expirationTime, a.sourceUnit, a.spellId
	elseif UnitAura then
		name, icon, _, _, duration, exp, src, _, _, spellId = UnitAura(unit, i, filter)
		if name == nil then return false end
	else
		return false
	end
	return true, ns.clean(name), icon, ns.clean(duration), ns.clean(exp), ns.clean(src), ns.clean(spellId)
end

-- First aura on unit for which match(name, source) is true.
function ns.FindAura(unit, filter, match)
	for i = 1, 40 do
		local exists, name, icon, duration, exp, src, spellId = ns.Aura(unit, i, filter)
		if not exists then return end
		if name and match(name, src) then
			return name, icon, duration, exp, src, spellId
		end
	end
end

function ns.SpellIcon(spell)
	if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(spell) end
	if GetSpellTexture then return GetSpellTexture(spell) end
end

-- Returns start, duration (raw, possibly secret).
function ns.SpellCooldown(spell)
	if C_Spell and C_Spell.GetSpellCooldown then
		local ok, c = pcall(C_Spell.GetSpellCooldown, spell)
		if ok and type(c) == "table" then return c.startTime, c.duration end
		return
	end
	if GetSpellCooldown then return GetSpellCooldown(spell) end
end

-- Returns usable, noMana (nil when unknown/secret).
function ns.SpellUsable(spell)
	local ok, u, m
	if C_Spell and C_Spell.IsSpellUsable then
		ok, u, m = pcall(C_Spell.IsSpellUsable, spell)
	elseif IsUsableSpell then
		ok, u, m = pcall(IsUsableSpell, spell)
	end
	if not ok then return true, false end
	return ns.clean(u), ns.clean(m)
end

function ns.FreeBagSlots()
	local free, total = 0, 0
	local getFree = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
	local getSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
	if not getFree or not getSlots then return 0, 0 end
	for bag = 0, 4 do
		free = free + (getFree(bag) or 0)
		total = total + (getSlots(bag) or 0)
	end
	return free, total
end

function ns.ClassColor(unit)
	local _, class = UnitClass(unit)
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c then return { c.r, c.g, c.b } end
	return ns.colors.text
end

---------------------------------------------------------------------------
-- Startup: build everything once we're out of combat.
---------------------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event)
	if InCombatLockdown() then
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	self:UnregisterAllEvents()
	ns.loginAt = GetTime()
	for i, init in ipairs(ns.inits) do
		local info = debug and debug.getinfo and debug.getinfo(init, "S")
		ns.curInit = info and ((info.short_src or "?"):match("[^/\\]+$") .. ":" .. tostring(info.linedefined)) or ("#" .. i)
		local ok, err = pcall(init)
		ns.curInit = nil
		if not ok then
			print("|cffE8B04AForeverUI|r error: " .. tostring(err))
		end
	end
end)

-- Turn the mouse off (or back on) for a frame and everything inside it,
-- without Hide/Show. `store` remembers which frames we turned off.
function ns.MouseTree(root, enable, store)
	if enable then
		for f in pairs(store) do
			if not InCombatLockdown() or not f:IsProtected() then pcall(f.EnableMouse, f, true) end
			store[f] = nil
		end
		return
	end
	local function walk(f, depth)
		if depth > 6 or (f.IsForbidden and f:IsForbidden()) then return end
		if f.IsMouseEnabled and f:IsMouseEnabled() and not (f:IsProtected() and InCombatLockdown()) then
			if pcall(f.EnableMouse, f, false) then store[f] = true end
		end
		local ok, kids = pcall(function() return { f:GetChildren() } end)
		if ok then for _, c in ipairs(kids) do walk(c, depth + 1) end end
	end
	walk(root, 0)
end

-- Report exactly which protected action got blocked, if any.
local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_ACTION_BLOCKED")
watch:RegisterEvent("ADDON_ACTION_FORBIDDEN")
local blockedText
watch:SetScript("OnEvent", function(_, event, addon, func)
	if addon == ADDON then
		local msg = "ForeverUI " .. event .. ": " .. tostring(func)
		print("|cffE8B04A" .. msg .. "|r")
		ns.blockedLog = ns.blockedLog or {}
		table.insert(ns.blockedLog, date("%H:%M:%S") .. " " .. event:gsub("ADDON_ACTION_", "") .. " " .. tostring(func)
			.. " during=" .. tostring(ns.curInit or ns.curTick or "-")
			.. " t+" .. string.format("%.1f", GetTime() - (ns.loginAt or GetTime())))
		print("|cffE8B04AFUI|r blocked during " .. tostring(ns.curInit or ns.curTick or "-")
			.. " t+" .. string.format("%.1f", GetTime() - (ns.loginAt or GetTime())))
		if not blockedText then
			blockedText = UIParent:CreateFontString(nil, "OVERLAY")
			blockedText:SetFont(ns.font, 16, "OUTLINE")
			blockedText:SetPoint("TOP", UIParent, "TOP", 0, -140)
			blockedText:SetTextColor(1, 0.4, 0.35)
		end
		blockedText:SetText(msg)
		blockedText:Show()
		if C_Timer then C_Timer.After(8, function() blockedText:Hide() end) end
	end
end)

SLASH_FOREVERUI1 = "/fui"
SlashCmdList.FOREVERUI = function(msg)
	-- /fui place <spellbookIndex> <actionSlot>: put a spellbook spell in a slot.
	local bi, sl
	if msg then bi, sl = msg:match("^place%s+(%d+)%s+(%d+)") end
	if bi and not InCombatLockdown() then
		ClearCursor()
		if PickupSpellBookItem then PickupSpellBookItem(tonumber(bi), "spell")
		elseif C_SpellBook and C_SpellBook.PickupSpellBookItem then C_SpellBook.PickupSpellBookItem(tonumber(bi), Enum.SpellBookSpellBank.Player) end
		PlaceAction(tonumber(sl))
		ClearCursor()
		print("|cffE8B04AFUI|r placed spellbook " .. bi .. " in slot " .. sl)
		return
	end
	if msg and msg:lower():find("rows") then
		-- Print the first named action on each center row (bottom to top).
		for r, b in ipairs(ns.centerRows or {}) do
			local names = {}
			for _, btn in ipairs(b) do
				local kind, id = GetActionInfo(btn.slot)
				local name
				if kind == "spell" then
					name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
				elseif kind == "item" then
					name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
				elseif kind == "macro" then
					name = GetMacroInfo and GetMacroInfo(id)
				end
				if name then names[#names + 1] = name end
			end
			print("|cffE8B04AFUI row " .. r .. "|r", table.concat(names, ", "))
		end
		return
	end
	if msg and msg:lower():find("^%s*sealtest") then
		for _, id in ipairs({ 20375, 20424 }) do
			print("|cffE8B04AFUI|r spellbook spell", id, tostring(ns.IsSpellbookSpell and ns.IsSpellbookSpell(id)))
		end
		return
	end
	if msg and msg:lower():find("^%s*seal") then
		local now = GetTime()
		for _, e in ipairs(ns.sealLog or {}) do
			print(string.format("|cffE8B04AFUI seal|r %ds ago%s: %s", math.floor(now - e.t), e.combat and " [combat]" or "", e.msg))
		end
		if not ns.sealLog or #ns.sealLog == 0 then print("|cffE8B04AFUI seal|r no entries yet") end
		return
	end
	if msg and msg:lower():find("^%s*cd") then
		-- How each bottom-row slot's cooldown was last drawn (and whether in combat).
		for slot = 1, 12 do
			local e = ns.cdLog and ns.cdLog[slot]
			if e then
				print(string.format("|cffE8B04AFUI cd|r slot %d: %s (%s, %ds ago)", slot, e.msg,
					e.combat and "combat" or "no combat", math.floor(GetTime() - e.t)))
			end
		end
		return
	end
	if msg and msg:lower():find("track") then
		local tr = MinimapCluster and MinimapCluster.Tracking or _G.MiniMapTracking
		if not tr then print("FUI track: none") return end
		local ms = Minimap:GetEffectiveScale()
		print(string.format("|cffE8B04AFUI track|r map L=%.2f  frame L=%.2f w=%.1f x=%s", Minimap:GetLeft() * ms,
			tr:GetLeft() * tr:GetEffectiveScale(), tr:GetWidth(), tostring(tr._fuiX)))
		local function walk(f, depth, path)
			for _, rg in ipairs({ f:GetRegions() }) do
				if rg:IsObjectType("Texture") and rg:GetLeft() then
					print(string.format("  %s tex %s shown=%s a=%.2f L=%.2f w=%.1f %s", path, rg:GetDebugName() or "?",
						tostring(rg:IsVisible()), rg:GetAlpha(), rg:GetLeft() * rg:GetEffectiveScale(), rg:GetWidth(),
						tostring(rg:GetAtlas() or rg:GetTexture())))
				end
			end
			if depth > 0 then
				for i, c in ipairs({ f:GetChildren() }) do walk(c, depth - 1, path .. "." .. i) end
			end
		end
		walk(tr, 2, "T")
		return
	end
	if msg and msg:lower():find("taint") then
		-- List Blizzard globals / frame fields that ForeverUI has tainted.
		local out, n = {}, 0
		local function note(s) if s:find("fuiBorder") or s:find("^ChatFrame1%.") then return end n = n + 1; if n <= 40 then out[#out + 1] = s end end
		for k in pairs(_G) do
			if type(k) == "string" then
				local ok, who = issecurevariable(k)
				if not ok and who == ADDON and not k:find("^ForeverUI") and not k:find("^SLASH_FOREVERUI") then note("G." .. k) end
			end
		end
		local seen = {}
		local function scan(t, path, depth)
			if type(t) ~= "table" or seen[t] then return end
			seen[t] = true
			for k, v in pairs(t) do
				if type(k) == "string" then
					local ok, who = issecurevariable(t, k)
					if not ok and who == ADDON and not k:find("^fui") and not k:find("^_fui") then note(path .. "." .. k) end
					if depth > 0 and type(v) == "table" and k ~= "0" and not (v.IsForbidden and v:IsForbidden()) then
						scan(v, path .. "." .. k, depth - 1)
					end
				end
			end
		end
		for _, name in ipairs({ "EditModeManagerFrame", "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
			"MultiBarRight", "MultiBarLeft", "StanceBar", "StatusTrackingBarManager", "UIParentBottomManagedFrameContainer",
			"UIParentRightManagedFrameContainer", "ObjectiveTrackerFrame", "MinimapCluster", "Minimap", "BagsBar", "MicroMenu",
			"MicroMenuContainer", "GamepadMainActionBarFrame", "GamepadSpellFlyout", "ActionBarController", "ActionButton1",
			"MainMenuBarBackpackButton", "ContainerFrameCombinedBags", "ContainerFrame1", "ChatFrame1", "DamageMeter",
			"UIParent", "EditModeSystemSelectionLayout", "PlayerFrame", "TargetFrame", "PartyFrame", "BuffFrame" }) do
			local f = _G[name]
			if f then pcall(scan, f, name, 1) end
		end
		print("|cffE8B04AFUI taint|r " .. n .. " tainted: " .. table.concat(out, ", "))
		return
	end
	if msg and msg:lower():find("wheel") then
		if ns.wheelInfo then ns.wheelInfo() end
		return
	end
	if msg and msg:lower():find("vitals") then
		local function d(v) return ns.IsSecret(v) and "SECRET" or tostring(v) end
		print("|cffE8B04AFUI vitals|r hp", d(UnitHealth("player")), d(UnitHealthMax("player")), "mp", d(UnitPower("player")), d(UnitPowerMax("player")),
			"combat", tostring(UnitAffectingCombat("player")), "lock", tostring(InCombatLockdown()),
			"alpha", ForeverUIPlayer and d(ForeverUIPlayer:GetAlpha()) or "?", "pct", d(UnitHealthPercent and UnitHealthPercent("player")),
			"curve", tostring(C_CurveUtil ~= nil), "ppct", tostring(UnitPowerPercent ~= nil),
			"fade", ns.fadeDebug and ns.fadeDebug.mode or "?")
		return
	end
	if msg and msg:lower():find("^find ") then
		-- /fui find <text>: which frame shows this text?
		local want = msg:sub(6):lower()
		local seen, hits = {}, 0
		local function path(f)
			local p = {}
			while f and f ~= UIParent and #p < 8 do
				p[#p + 1] = (f.GetDebugName and f:GetDebugName()) or f:GetName() or "?"
				f = f:GetParent()
			end
			return table.concat(p, " < ")
		end
		local function walk(f, depth)
			if depth > 8 or seen[f] or (f.IsForbidden and f:IsForbidden()) then return end
			seen[f] = true
			local ok, regions = pcall(function() return { f:GetRegions() } end)
			if ok then
				for _, r in ipairs(regions) do
					if r.GetText then
						local okT, t = pcall(r.GetText, r)
						if okT and type(t) == "string" and not ns.IsSecret(t) and t:lower():find(want, 1, true) then
							hits = hits + 1
							print("|cffE8B04AFUI find|r " .. path(f) .. " strata " .. f:GetFrameStrata())
						end
					end
				end
			end
			local okC, kids = pcall(function() return { f:GetChildren() } end)
			if okC then for _, c in ipairs(kids) do walk(c, depth + 1) end end
		end
		walk(UIParent, 0)
		print("|cffE8B04AFUI find|r " .. hits .. " hit(s) for '" .. want .. "'")
		return
	end
	if msg and msg:lower():find("bufflog") then
		local l = ns.buffLog or {}
		if #l == 0 then print("|cffE8B04AFUI blessings|r nothing logged yet") end
		for i = math.max(1, #l - 19), #l do print("|cffE8B04AFUI|r " .. l[i]) end
		return
	end
	if msg and msg:lower():find("^binds") then
		-- What is bound to a key, and which pet/collection commands exist.
		local key = msg:match("^binds%s+(%S+)")
		if key then
			print("|cffE8B04AFUI binds|r " .. key:upper() .. " -> " .. tostring((GetBindingAction(key:upper(), true)))
				.. " | collections=" .. tostring((GetBindingKey("TOGGLECOLLECTIONS"))) .. " pets=" .. tostring((GetBindingKey("TOGGLECOLLECTIONSPETJOURNAL"))) .. " petBind=" .. tostring(ns.petBind) .. " names=" .. tostring(BINDING_NAME_TOGGLECOLLECTIONSPETJOURNAL) .. "/" .. tostring(BINDING_NAME_TOGGLECOLLECTIONS)
				.. " | blocked: " .. table.concat(ns.blockedLog or { "none" }, "; "))
			return
		end
		for _, cmd in ipairs({ "TOGGLECOLLECTIONS", "TOGGLECOLLECTIONSMOUNTJOURNAL", "TOGGLECOLLECTIONSPETJOURNAL",
			"TOGGLEPETJOURNAL", "TOGGLEMOUNTJOURNAL", "TOGGLECOMPANIONS", "TOGGLEPETBOOK", "TOGGLESPELLBOOK" }) do
			local k1, k2 = GetBindingKey(cmd)
			print("|cffE8B04AFUI binds|r " .. cmd .. " = " .. tostring(k1) .. (k2 and (", " .. k2) or ""))
		end
		print("|cffE8B04AFUI binds|r frames: CollectionsJournal=" .. tostring(CollectionsJournal ~= nil)
			.. " PetJournal=" .. tostring(_G.PetJournal ~= nil) .. " ToggleCollectionsJournal=" .. tostring(ToggleCollectionsJournal ~= nil)
			.. " CompanionFrame=" .. tostring(_G.CompanionFrame ~= nil) .. " SpellBookCompanionsFrame=" .. tostring(_G.SpellBookCompanionsFrame ~= nil))
		return
	end
	if msg and msg:lower():find("^auras") then
		-- Your buffs as the game hands them to addons right now.
		local function d(v) return ns.IsSecret(v) and "SECRET" or tostring(v) end
		local out = {}
		for _, filter in ipairs({ "HELPFUL", "HELPFUL|PLAYER" }) do
			local n = 0
			for i = 1, 40 do
				local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, filter)
				if not ok or type(a) ~= "table" then break end
				n = n + 1
				if n <= 8 then out[#out + 1] = filter:gsub("HELPFUL", "H") .. ":" .. d(a.name) .. "/" .. d(a.sourceUnit) .. "/" .. d(a.spellId) .. "/" .. d(a.isFromPlayerOrPlayerPet) end
			end
			out[#out + 1] = filter .. " count=" .. n
		end
		print("|cffE8B04AFUI auras|r combat=" .. tostring(InCombatLockdown()) .. " " .. table.concat(out, "  "))
		local pf = ForeverUIPlayer
		if pf and pf.bless then
			print("|cffE8B04AFUI auras|r bless slot: name=" .. tostring(pf.bName) .. " exp=" .. tostring(pf.bExp)
				.. " alpha=" .. tostring(pf.bless:GetAlpha()) .. " shown=" .. tostring(pf.bless:IsShown())
				.. " readable=" .. tostring(ns.AurasReadable and ns.AurasReadable()))
		end
		return
	end
	if msg and msg:lower():find("^uw") then
		local p = ns.uwProbe or {}
		local known = IsPlayerSpell and IsPlayerSpell(1310735)
		print("|cffE8B04AFUI uw|r talent=" .. tostring(known) .. " combatlog=" .. tostring(CombatLogGetCurrentEventInfo ~= nil)
			.. " byName=" .. tostring(C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName ~= nil)
			.. " | in-combat checks=" .. tostring(p.ticks or 0) .. " echo seen=" .. tostring(p.seen or 0)
			.. " secretStacks=" .. tostring(p.secretStacks))
		if ns.uwState then print("|cffE8B04AFUI uw|r " .. ns.uwState()) else print("|cffE8B04AFUI uw|r indicator not built (init skipped or errored)") end
		return
	end
	if msg and msg:lower():find("mapicons") then
		-- List visible named frames whose centre is over the minimap.
		local l, r, t, b = Minimap:GetLeft(), Minimap:GetRight(), Minimap:GetTop(), Minimap:GetBottom()
		local seen = {}
		local function walk(f, depth)
			if depth > 3 or seen[f] or (f.IsForbidden and f:IsForbidden()) then return end
			seen[f] = true
			for _, c in ipairs({ f:GetChildren() }) do
				if c:IsVisible() and c:GetEffectiveAlpha() > 0.05 then
					local x, y = c:GetCenter()
					if x and x > l and x < r and y > b and y < t and c ~= Minimap then
						print("|cffE8B04AFUI map|r", c:GetName() or (c.GetDebugName and c:GetDebugName()) or "?", math.floor(c:GetWidth()))
					end
				end
				walk(c, depth + 1)
			end
		end
		walk(Minimap, 0); walk(MinimapCluster, 0)
		return
	end
	if msg and msg:lower():find("meter") then
		-- List everything in the top 70px of the damage meter window.
		local title = ns.meterTitle
		if not title then print("FUI meter: not found yet") return end
		local win = title:GetParent()
		while win:GetParent() and win:GetParent() ~= UIParent do win = win:GetParent() end
		local wt = win:GetTop() or 0
		print("FUI meter win", win:GetName() or tostring(win), "top", math.floor(wt), "title", math.floor(title:GetTop() or 0), math.floor(title:GetBottom() or 0))
		local function walk(f, depth)
			if depth > 4 or (f.IsForbidden and f:IsForbidden()) then return end
			local regs = { f:GetRegions() }
			for _, r in ipairs(regs) do
				local t, b = r:GetTop(), r:GetBottom()
				if t and b and t > wt - 70 and r:IsShown() and (t - b) <= 60 and r:GetObjectType() == "Texture" then
					local okA, atlas = pcall(function() return r.GetAtlas and r:GetAtlas() end)
					local okT, tex = pcall(function() return r.GetTexture and r:GetTexture() end)
					local key = "-"
					for k, v in pairs(f) do if v == r then key = tostring(k) break end end
					print(string.rep(" ", depth) .. r:GetObjectType(), "key", key, "t", math.floor(t - wt), "h", math.floor(t - b),
						"a", string.format("%.2f", r:GetAlpha() or 1), tostring((okA and atlas) or (okT and tex) or ""):sub(1, 36),
						"in", f:GetName() or (f.GetDebugName and f:GetDebugName() or "?"):sub(-30))
				end
			end
			for _, c in ipairs({ f:GetChildren() }) do
				local t = c:GetTop()
				if t and t > wt - 70 and c:IsShown() then walk(c, depth + 1) end
			end
		end
		walk(win, 0)
		return
	end
	if msg and msg:lower():find("focus") then
		-- Print every frame under the mouse (to find invisible click-blockers).
		local list = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
		for _, x in ipairs(list) do
			local ok, name = pcall(function() return x:GetName() end)
			local p = x.GetParent and x:GetParent()
			local pn = p and (p.GetName and p:GetName()) or "-"
			print("|cffE8B04AFUI focus|r", (ok and name) or tostring(x), x:GetFrameStrata(), x:GetFrameLevel(),
				"alpha", string.format("%.2f", x:GetEffectiveAlpha()), "parent", tostring(pn))
		end
		if #list == 0 then print("|cffE8B04AFUI focus|r none") end
		print("|cffE8B04AFUI cursor|r", tostring((GetCursorInfo())))
		return
	end
	if msg and msg:lower():find("debug") then
		ns.debugArrange = not ns.debugArrange
		print("|cffE8B04AForeverUI|r debug " .. (ns.debugArrange and "on" or "off"))
		return
	end
	print("|cffE8B04AForeverUI|r loaded. /fui debug toggles drag/drop logging.")
end
