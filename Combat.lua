-- ForeverUI: cast bar, swing timer and cooldown tracker

local _, ns = ...
local C = ns.colors

---------------------------------------------------------------------------
-- Cast bar
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	ns.Kill(CastingBarFrame)
	ns.Kill(PlayerCastingBarFrame)

	local bar = ns.Bar(UIParent, 280, 18, C.accent)
	bar:SetPoint(unpack(ns.layout.cast))
	bar.spell = ns.Text(bar, 12)
	bar.spell:SetPoint("LEFT", 8, 0)
	bar.time = ns.Text(bar, 12, "RIGHT")
	bar.time:SetPoint("RIGHT", -8, 0)
	bar:Hide()

	local startT, endT, channel

	local function refresh()
		local name, _, _, s, e = UnitCastingInfo("player")
		channel = false
		local has = ns.IsSecret(name) or name ~= nil
		if not has then
			name, _, _, s, e = UnitChannelInfo("player")
			has = ns.IsSecret(name) or name ~= nil
			channel = has
		end
		s, e = ns.clean(s), ns.clean(e)
		if has and s and e then
			startT, endT = s / 1000, e / 1000
			if not pcall(bar.spell.SetText, bar.spell, name) then bar.spell:SetText("") end
			bar:Show()
		else
			startT = nil
			bar:Hide()
		end
	end

	local ev = CreateFrame("Frame")
	for _, e in ipairs({
		"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
		"UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
		"UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
	}) do
		pcall(ev.RegisterUnitEvent, ev, e, "player")
	end
	ev:SetScript("OnEvent", refresh)

	bar:SetScript("OnUpdate", function()
		if not startT then return end
		local now = GetTime()
		local total = endT - startT
		if total <= 0 or now >= endT then bar:Hide(); return end
		local p = (now - startT) / total
		bar:SetValue(channel and (1 - p) or p)
		bar.time:SetText(string.format("%.1fs", endT - now))
	end)
end)

---------------------------------------------------------------------------
-- Swing timer (white-hit timer, for seal timing)
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetSize(280, 30)
	f:SetPoint(unpack(ns.layout.swing))

	f.bar = ns.Bar(f, 280, 10, C.text)
	f.bar:SetPoint("TOP", 0, 0)
	f.elapsed = ns.Text(f, 11)
	f.elapsed:SetPoint("TOPLEFT", f.bar, "BOTTOMLEFT", 0, -3)
	f.speed = ns.Text(f, 11, "RIGHT")
	f.speed:SetPoint("TOPRIGHT", f.bar, "BOTTOMRIGHT", 0, -3)
	f.speed:SetTextColor(unpack(C.muted))
	f:Hide()

	local guid = UnitGUID("player")
	local start, dur = 0, 0

	-- Needs the combat log; some clients don't give it to addons.
	if not CombatLogGetCurrentEventInfo then return end
	local ev = CreateFrame("Frame")
	if not pcall(ev.RegisterEvent, ev, "COMBAT_LOG_EVENT_UNFILTERED") then return end
	ev:RegisterEvent("PLAYER_REGEN_ENABLED")
	ev:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" then
			start = 0
			return
		end
		local ok, _, sub, _, src = pcall(CombatLogGetCurrentEventInfo)
		if not ok then return end
		sub, src = ns.clean(sub), ns.clean(src)
		if src == guid and (sub == "SWING_DAMAGE" or sub == "SWING_MISSED") then
			start = GetTime()
			dur = ns.clean(UnitAttackSpeed("player")) or 0
			f:Show()
		end
	end)

	f:SetScript("OnUpdate", function()
		if dur <= 0 then return end
		local e = GetTime() - start
		if e > dur + 1 and not UnitAffectingCombat("player") then f:Hide(); return end
		f.bar:SetValue(math.min(e / dur, 1))
		f.elapsed:SetText(string.format("%.1fs", math.min(e, dur)))
		f.speed:SetText(string.format("%.1fs weapon", dur))
	end)
end)

---------------------------------------------------------------------------
-- Cooldown tracker
---------------------------------------------------------------------------
local TRACKED = {
	"Judgement",
	"Consecration",
	"Exorcism",
	"Hammer of Wrath",
	"Hammer of Justice",
	"Repentance",
	"Divine Shield",
	"Lay on Hands",
}

if false then -- cooldown row replaced by the 4th action bar
table.insert(ns.inits, function()
	local SIZE, GAP = 40, 8
	local holder = CreateFrame("Frame", nil, UIParent)
	holder:SetSize(1, SIZE)
	holder:SetPoint(unpack(ns.layout.cooldowns))

	local icons = {}

	local function build()
		for _, ic in ipairs(icons) do ic:Hide() end
		local known = {}
		for _, spell in ipairs(TRACKED) do
			local tex = ns.SpellIcon(spell)
			if tex then table.insert(known, { spell = spell, tex = tex }) end
		end
		holder:SetWidth(math.max(1, #known * SIZE + (#known - 1) * GAP))
		for i, k in ipairs(known) do
			local ic = icons[i]
			if not ic then
				ic = ns.Icon(holder, SIZE)
				ic.cd = CreateFrame("Cooldown", nil, ic, "CooldownFrameTemplate")
				ic.cd:SetAllPoints()
				if ic.cd.SetHideCountdownNumbers then ic.cd:SetHideCountdownNumbers(true) end
				ic.time = ns.Text(ic, 14, "CENTER")
				ic.time:SetPoint("CENTER")
				ic.time:SetParent(ic.cd)
				icons[i] = ic
			end
			ic.spell = k.spell
			ic.tex:SetTexture(k.tex)
			ic:ClearAllPoints()
			ic:SetPoint("LEFT", holder, "LEFT", (i - 1) * (SIZE + GAP), 0)
			ic:Show()
		end
		for i = #known + 1, #icons do icons[i].spell = nil end
	end

	local ev = CreateFrame("Frame")
	ev:RegisterEvent("SPELLS_CHANGED")
	ev:RegisterEvent("PLAYER_ENTERING_WORLD")
	ev:SetScript("OnEvent", build)
	build()

	ns.Throttle(holder, 0.1, function()
		local now = GetTime()
		for _, ic in ipairs(icons) do
			if ic.spell and ic:IsShown() then
				local rs, rd = ns.SpellCooldown(ic.spell)
				local s, d = ns.clean(rs), ns.clean(rd)
				local onCD = false
				if s and d then
					onCD = d > 1.5 and s > 0
					if onCD then
						ic.cd:SetCooldown(s, d)
						ic.time:SetText(ns.FmtTime(s + d - now))
					else
						ic.cd:SetCooldown(0, 0)
						ic.time:SetText("")
					end
				else
					-- Secret cooldown: let the game draw the swipe and its own numbers.
					if ic.cd.SetHideCountdownNumbers then ic.cd:SetHideCountdownNumbers(false) end
					pcall(ic.cd.SetCooldown, ic.cd, rs, rd)
					ic.time:SetText("")
				end

				local usable, noMana = ns.SpellUsable(ic.spell)
				if usable == nil then usable = true end
				if noMana then
					ic.tex:SetVertexColor(0.4, 0.5, 1)
				elseif not usable then
					ic.tex:SetVertexColor(0.35, 0.35, 0.35)
				else
					ic.tex:SetVertexColor(1, 1, 1)
				end

				-- Hammer of Wrath lights up when it's castable (target under 20%).
				if ic.spell == "Hammer of Wrath" and usable and not onCD then
					ns.SetBorderColor(ic, C.accent)
				else
					ns.SetBorderColor(ic, { 0, 0, 0, 0.6 })
				end
			end
		end
	end)
end)
end

---------------------------------------------------------------------------
-- Buff wheel (Shift+B): ring of your blessings. Click one to cast it on your
-- friendly target, or on yourself when you have no (friendly) target.
-- Uses the highest rank you know. Secure, so it works in combat.
---------------------------------------------------------------------------
local BLESSINGS = {
	"Blessing of Kings", "Blessing of Might", "Blessing of Wisdom", "Blessing of Salvation",
	"Blessing of Light", "Blessing of Sanctuary",
}

-- Highest rank you know of a spell, found by walking your spellbook.
-- Returns spellID, "Rank N" (either may be nil). A plain "/cast Name" was
-- casting an old rank, so the wheel casts "Name(Rank N)" explicitly.
local function rankNum(sub) return sub and tonumber(tostring(sub):match("(%d+)")) or 0 end
local function subtext(id)
	local sub
	if C_Spell and C_Spell.GetSpellSubtext then sub = C_Spell.GetSpellSubtext(id)
	elseif GetSpellSubtext then sub = GetSpellSubtext(id) end
	sub = ns.clean(sub)
	return (sub and sub ~= "") and sub or nil
end
function ns.HighestRank(name)
	local bestId, bestSub, bestRank, bestIdx = nil, nil, -1, -1
	local function consider(idx, sName, id, sub)
		if sName ~= name or not id then return end
		sub = sub or subtext(id)
		local r = rankNum(sub)
		if r > bestRank or (r == bestRank and idx > bestIdx) then bestId, bestSub, bestRank, bestIdx = id, sub, r, idx end
	end
	if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
		local bank = Enum.SpellBookSpellBank.Player
		for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
			if info then
				for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
					local ok, it = pcall(C_SpellBook.GetSpellBookItemInfo, i, bank)
					if ok and it and it.spellID then
						local sName = ns.clean(it.name) or ns.clean(C_Spell.GetSpellName(it.spellID))
						consider(i, sName, it.spellID, (it.subName and it.subName ~= "") and it.subName or nil)
					end
				end
			end
		end
	elseif GetNumSpellTabs and GetSpellBookItemName then
		for tab = 1, GetNumSpellTabs() do
			local _, _, offset, num = GetSpellTabInfo(tab)
			for i = offset + 1, offset + num do
				local sName, sub, id = GetSpellBookItemName(i, "spell")
				consider(i, sName, id, (sub and sub ~= "") and sub or nil)
			end
		end
	end
	return bestId, bestSub
end

table.insert(ns.inits, function()
	local wheel = CreateFrame("Frame", "ForeverUIBuffWheel", UIParent, "SecureFrameTemplate")
	wheel:SetSize(240, 240)
	wheel:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
	wheel:SetFrameStrata("DIALOG")
	wheel:Hide()

	local who = ns.Text(wheel, 13, "CENTER")
	who:SetPoint("CENTER")
	local items = {}
	-- Who the wheel will buff, matching the macro: [@target,help,nodead][@player].
	local function buffUnit()
		if UnitExists("target") and ns.clean(UnitCanAssist("player", "target"))
			and not ns.clean(UnitIsDeadOrGhost("target")) then
			return "target"
		end
		return "player"
	end
	-- Gray out blessings they already have (from anyone). Buff names are
	-- hidden in combat, so then nothing is grayed.
	local function refresh()
		local unit = buffUnit()
		local name = unit == "target" and not UnitIsUnit("target", "player") and UnitName("target")
		who:SetText("Buff: " .. (name or "You"))
		local has = {}
		for i = 1, 40 do
			local exists, aName = ns.Aura(unit, i, "HELPFUL")
			if not exists then break end
			if aName then has[(aName:gsub("^Greater ", ""))] = true end
		end
		for _, b in ipairs(items) do
			if b:IsShown() and b.spell then
				local got = has[b.spell]
				b.tex:SetDesaturated(got and true or false)
				b.tex:SetAlpha(got and 0.35 or 1)
				ns.SetBorderColor(b, got and { 0, 0, 0, 0.4 } or { 0, 0, 0, 0.8 })
			end
		end
	end
	wheel:HookScript("OnShow", refresh)
	ns.Throttle(wheel, 0.2, refresh)

	local toggle = CreateFrame("Button", "ForeverUIBuffWheelToggle", UIParent, "SecureHandlerClickTemplate")
	toggle:SetFrameRef("wheel", wheel)
	toggle:SetAttribute("_onclick", [[
		local w = self:GetFrameRef("wheel")
		if w:IsShown() then w:Hide() else w:Show() end
	]])

	local function build()
		if InCombatLockdown() then return end
		toggle:SetAttribute("castOnDown", ns.CastsOnKeyDown() and 1 or 0)
		local known = {}
		for _, spell in ipairs(BLESSINGS) do
			local icon = ns.SpellIcon(spell)
			if icon then known[#known + 1] = { spell = spell, icon = icon } end
		end
		local n, R = #known, 84
		for i, k in ipairs(known) do
			local b = items[i]
			if not b then
				b = CreateFrame("Button", "ForeverUIBuffWheel" .. i, wheel, "SecureActionButtonTemplate")
				b:SetSize(42, 42)
				b:RegisterForClicks("AnyUp", "AnyDown")
				b:SetAttribute("type", "macro")
				b.tex = b:CreateTexture(nil, "ARTWORK")
				b.tex:SetAllPoints()
				b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				ns.Border(b, { 0, 0, 0, 0.8 })
				local h = b:CreateTexture(nil, "HIGHLIGHT")
				h:SetAllPoints()
				h:SetColorTexture(1, 1, 1, 0.2)
				b:SetScript("OnEnter", function(self)
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					GameTooltip:SetText(self.spell .. (self.rankSub and (" (" .. self.rankSub .. ")") or ""))
					GameTooltip:Show()
				end)
				b:SetScript("OnLeave", function() GameTooltip:Hide() end)
				toggle:WrapScript(b, "OnClick", "return nil, down and 1 or 0", ns.CLOSE_AFTER_CAST)
				items[i] = b
			end
			b.spell = k.spell
			local id, sub = ns.HighestRank(k.spell)
			b.rankId, b.rankSub = id, sub
			b:SetAttribute("macrotext", "/cast [@target,help,nodead][@player] " .. k.spell .. (sub and ("(" .. sub .. ")") or ""))
			b.tex:SetTexture((id and ns.SpellIcon(id)) or k.icon)
			local a = (i - 1) / math.max(n, 1) * 2 * math.pi - math.pi / 2
			b:ClearAllPoints()
			b:SetPoint("CENTER", wheel, "CENTER", R * math.cos(a), -R * math.sin(a))
			b:Show()
		end
		for i = n + 1, #items do items[i]:Hide() end
	end
	build()
	if C_Timer then C_Timer.After(3, build); C_Timer.After(10, build) end -- rank text can load late
	ns.wheelInfo = function()
		for _, b in ipairs(items) do
			if b:IsShown() then
				print(string.format("|cffE8B04AFUI wheel|r %s -> id %s %s | %s", tostring(b.spell), tostring(b.rankId),
					tostring(b.rankSub), tostring(b:GetAttribute("macrotext"))))
			end
		end
	end

	local owner = CreateFrame("Frame")
	local function bind()
		if InCombatLockdown() then return end
		ClearOverrideBindings(owner)
		SetOverrideBindingClick(owner, true, "SHIFT-B", "ForeverUIBuffWheelToggle")
	end
	bind()
	owner:RegisterEvent("SPELLS_CHANGED")
	owner:RegisterEvent("PLAYER_REGEN_ENABLED")
	owner:SetScript("OnEvent", function() build(); bind() end)
end)

---------------------------------------------------------------------------
-- Rebuff: one button for things that should always be on (an aura,
-- Find Minerals, Find Treasure). Each press casts the next missing one.
-- A "FUI Rebuff" macro is created for your action bar, and a glowing icon
-- appears next to your aura slot while something is missing.
---------------------------------------------------------------------------
local DEFAULT_AURA = "Devotion Aura"
local TRACKING = { "Find Minerals", "Find Treasure" }

local function trackingActive(name)
	if C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo then
		for i = 1, (C_Minimap.GetNumTrackingTypes() or 0) do
			local info, _, active = C_Minimap.GetTrackingInfo(i)
			if type(info) == "table" then
				if info.name == name and info.active then return true end
			elseif info == name and active then
				return true
			end
		end
	end
	if GetTrackingTexture then
		local tex, icon = GetTrackingTexture(), ns.SpellIcon(name)
		if tex and icon and tex == icon then return true end
	end
	return ns.FindAura("player", "HELPFUL", function(n) return n == name end) ~= nil
end

table.insert(ns.inits, function()
	local b = CreateFrame("Button", "ForeverUIRebuff", UIParent, "SecureActionButtonTemplate")
	b:SetSize(24, 24)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "macro")
	b:SetAttribute("macrotext", "")
	b.tex = b:CreateTexture(nil, "ARTWORK")
	b.tex:SetAllPoints()
	b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ns.Border(b, C.accent)
	b:Hide()
	if ns.blessIcon then
		b:SetPoint("LEFT", ns.blessIcon, "RIGHT", 6, 0)
	elseif ns.sealIcon then
		b:SetPoint("LEFT", ns.sealIcon, "RIGHT", 6, 0)
	elseif ForeverUIAuraButton then
		b:SetPoint("LEFT", ForeverUIAuraButton, "RIGHT", 6, 0)
	else
		b:SetPoint("CENTER", UIParent, "CENTER", 0, -120)
	end
	b:SetScript("OnEnter", function(self)
		if not self.next then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Rebuff: cast " .. self.next)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)

	-- Some clients allow only one tracking at a time; if casting the second
	-- turns off the first, we stop asking for the second.
	local singleTracking, lastCast, lastAt = false, nil, 0

	local function nextMissing()
		if ns.clean(UnitIsDeadOrGhost("player")) then return end
		local hasAura = ns.FindAura("player", "HELPFUL", function(n, src) return src == "player" and n:find(" Aura$") end)
		if not hasAura and ns.SpellIcon(DEFAULT_AURA) then return DEFAULT_AURA end
		local anyOn = false
		for _, t in ipairs(TRACKING) do
			if ns.SpellIcon(t) and trackingActive(t) then anyOn = true end
		end
		for _, t in ipairs(TRACKING) do
			if ns.SpellIcon(t) and not trackingActive(t) then
				if not (singleTracking and anyOn) then return t end
			end
		end
	end

	ns.Throttle(b, 0.5, function()
		if InCombatLockdown() then return end
		local spell = nextMissing()
		-- Detect one-tracking-at-a-time clients.
		if lastCast and GetTime() - lastAt < 4 and lastCast ~= DEFAULT_AURA and trackingActive(lastCast) then
			for _, t in ipairs(TRACKING) do
				if t ~= lastCast and ns.SpellIcon(t) and not trackingActive(t) then singleTracking = true end
			end
			lastCast = nil
		end
		if spell ~= b.next then
			b.next = spell
			b:SetAttribute("macrotext", spell and ("/cast " .. spell) or "")
			if spell then b.tex:SetTexture(ns.SpellIcon(spell)) end
		end
		b:SetShown(spell ~= nil)
	end)
	b:HookScript("PostClick", function(self)
		if self.next then lastCast, lastAt = self.next, GetTime() end
	end)

	-- A real macro you can drag to a bar: /click ForeverUIRebuff
	if GetMacroIndexByName and CreateMacro and not InCombatLockdown() then
		if GetMacroIndexByName("FUI Rebuff") == 0 then
			pcall(CreateMacro, "FUI Rebuff", 134400, "#showtooltip\n/click ForeverUIRebuff", false)
		end
	end
end)

---------------------------------------------------------------------------
-- "FUI Reload" macro (/reload), put once on an empty slot of the right bars.
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local NAME = "FUI Reload"
	local function setup()
		if InCombatLockdown() or GetCursorInfo() then return end
		-- Only on first creation: if you later take it off your bars (the
		-- macro still exists), it isn't put back.
		if GetMacroIndexByName(NAME) ~= 0 then return end
		local ok, idx = pcall(CreateMacro, NAME, 136243, "/reload", false)
		if not ok or not idx then return end
		-- Bottom of the outer right column first, then the inner one.
		local order = {}
		for s = 36, 25, -1 do order[#order + 1] = s end
		for s = 48, 37, -1 do order[#order + 1] = s end
		for _, slot in ipairs(order) do
			if not HasAction(slot) then
				PickupMacro(idx)
				PlaceAction(slot)
				ClearCursor()
				print("|cffE8B04AFUI|r added a /reload button to your right bar")
				return
			end
		end
	end
	if C_Timer then C_Timer.After(2, setup) end
end)
