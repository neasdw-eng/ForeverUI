-- ForeverUI: player and target frames

local _, ns = ...
local C = ns.colors

local W = 240

-- Name row + health bar + power bar. Returns the frame.
local function BuildUnitFrame(name, unit)
	local f = ns.UnitButton(name, unit, W, 66)

	f.name = ns.Text(f, 13)
	f.name:SetPoint("TOPLEFT", 0, 0)
	f.level = ns.Text(f, 12, "RIGHT")
	f.level:SetPoint("TOPRIGHT", 0, 0)
	f.level:SetTextColor(unpack(C.muted))

	f.hp = ns.Bar(f, W, 24, C.health)
	f.hp:SetPoint("TOPLEFT", 0, -18)
	f.hpText = ns.Text(f.hp, 12, "RIGHT")
	f.hpText:SetPoint("RIGHT", -8, 0)
	f.hpLabel = ns.Text(f.hp, 12)
	f.hpLabel:SetPoint("LEFT", 8, 0)

	f.power = ns.Bar(f, W, 16, C.mana)
	f.power:SetPoint("TOPLEFT", f.hp, "BOTTOMLEFT", 0, -4)
	f.powerText = ns.Text(f.power, 11, "RIGHT")
	f.powerText:SetPoint("RIGHT", -8, 0)
	f.powerLabel = ns.Text(f.power, 11)
	f.powerLabel:SetPoint("LEFT", 8, 0)

	return f
end

local function PowerColor(unit)
	local _, token = UnitPowerType(unit)
	if token == "MANA" then return C.mana end
	if token == "RAGE" then return { ns.rgb("C9433A") } end
	if token == "ENERGY" then return { ns.rgb("E8D44A") } end
	return C.muted
end

---------------------------------------------------------------------------
-- Aura picker: click the aura slot to open a column of your known auras.
-- Secure buttons, so it works in combat.
---------------------------------------------------------------------------
local AURAS = {
	"Devotion Aura", "Retribution Aura", "Concentration Aura", "Sanctity Aura", "Crusader Aura",
	"Shadow Resistance Aura", "Frost Resistance Aura", "Fire Resistance Aura",
}

function ns.AuraPicker(parent)
	local ab = CreateFrame("Button", "ForeverUIAuraButton", parent, "SecureHandlerClickTemplate")
	ab:SetSize(24, 24)
	ab:RegisterForClicks("AnyUp")
	ab.tex = ab:CreateTexture(nil, "ARTWORK")
	ab.tex:SetAllPoints()
	ab.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ns.Border(ab, { 0, 0, 0, 0.6 })
	ab.label = ns.Text(ab, 11, "CENTER")
	ab.label:SetPoint("TOP", ab, "BOTTOM", 0, -3)
	ab.label:Hide()
	local hl = ab:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.225)

	local menu = CreateFrame("Frame", "ForeverUIAuraMenu", ab, "SecureFrameTemplate")
	menu:SetPoint("RIGHT", ab, "LEFT", -8, 0)
	menu:SetSize(30, 30)
	menu:Hide()
	local mbg = menu:CreateTexture(nil, "BACKGROUND")
	mbg:SetPoint("TOPLEFT", -4, 4)
	mbg:SetPoint("BOTTOMRIGHT", 4, -4)
	mbg:SetColorTexture(0.05, 0.06, 0.08, 0.9)

	ab:SetFrameRef("menu", menu)
	ab:SetAttribute("_onclick", [[
		local m = self:GetFrameRef("menu")
		if m:IsShown() then m:Hide() else m:Show() end
	]])

	local items = {}
	local function build()
		if InCombatLockdown() then return end
		ab:SetAttribute("castOnDown", ns.CastsOnKeyDown() and 1 or 0)
		local n = 0
		for _, aura in ipairs(AURAS) do
			local icon = ns.SpellIcon(aura)
			if icon then
				n = n + 1
				local b = items[n]
				if not b then
					b = CreateFrame("Button", "ForeverUIAuraMenu" .. n, menu, "SecureActionButtonTemplate")
					b:SetSize(30, 30)
					b:RegisterForClicks("AnyUp", "AnyDown")
					b:SetAttribute("type", "spell")
					b.tex = b:CreateTexture(nil, "ARTWORK")
					b.tex:SetAllPoints()
					b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
					ns.Border(b, { 0, 0, 0, 0.6 })
					local h = b:CreateTexture(nil, "HIGHLIGHT")
					h:SetAllPoints()
					h:SetColorTexture(1, 1, 1, 0.3)
					b:SetScript("OnEnter", function(self)
						GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
						GameTooltip:SetText(self.aura)
						GameTooltip:Show()
					end)
					b:SetScript("OnLeave", function() GameTooltip:Hide() end)
					-- Close the menu after picking.
					ab:WrapScript(b, "OnClick", "return nil, down and 1 or 0", ns.CLOSE_AFTER_CAST)
					items[n] = b
				end
				b.aura = aura
				b:SetAttribute("spell", aura)
				b.tex:SetTexture(icon)
				b:ClearAllPoints()
				b:SetPoint("RIGHT", menu, "RIGHT", -(n - 1) * 34, 0)
				b:Show()
				if not ab.fallbackIcon then ab.fallbackIcon = icon end
			end
		end
		for i = n + 1, #items do items[i]:Hide() end
		menu:SetWidth(math.max(30, n * 34 - 4))
	end

	build()
	local ev = CreateFrame("Frame")
	ev:RegisterEvent("SPELLS_CHANGED")
	ev:RegisterEvent("PLAYER_REGEN_ENABLED")
	ev:SetScript("OnEvent", build)

	return ab
end

---------------------------------------------------------------------------
-- Seal tracking that survives combat. In combat WoW Forever hides aura
-- names from addons, so:
--  * out of combat (or whenever names are readable) the buff list is truth;
--  * we remember which seal you cast (spell ID from your own cast event);
--  * in combat we ask whether that exact buff is still on you by spell ID,
--    and time it from the buff if readable, else from when you cast it.
---------------------------------------------------------------------------
local SEAL_DURATION = 30
local seal -- { id, icon, exp }

local function spellName(id)
	if C_Spell and C_Spell.GetSpellName then return ns.clean(C_Spell.GetSpellName(id)) end
	if GetSpellInfo then return ns.clean((GetSpellInfo(id))) end
end

local function auraBySpellId(id)
	if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return "unknown" end
	local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
	if not ok then return "unknown" end
	if a == nil then return nil end
	return a
end

-- Buff lists can only be trusted fully out of combat. (Checking just one of
-- the two combat flags let an empty in-combat list wipe the blessing icons.)
function ns.AurasReadable()
	return not InCombatLockdown() and not ns.clean(UnitAffectingCombat("player"))
end

-- Blessings you cast, by target name, so icons can follow recasts in combat
-- when the game hides buff lists. Durations are the Classic ones (5 / 15 min).
local blessCasts, pendingTarget = {}, nil
local blessEv = CreateFrame("Frame")
pcall(blessEv.RegisterUnitEvent, blessEv, "UNIT_SPELLCAST_SENT", "player")
pcall(blessEv.RegisterUnitEvent, blessEv, "UNIT_SPELLCAST_SUCCEEDED", "player")
blessEv:SetScript("OnEvent", function(_, event, unit, a1, a2, a3)
	if event == "UNIT_SPELLCAST_SENT" then
		pendingTarget = ns.clean(a1)
		return
	end
	local id = ns.clean(a2)
	local name = id and spellName(id)
	if not name or not (name:find("^Blessing of") or name:find("^Greater Blessing of")) then return end
	local who = pendingTarget
	if not who or who == "" then who = UnitName("player") end
	who = who:match("^[^-]+") or who
	local now = GetTime()
	blessCasts[who] = { name = name, icon = ns.SpellIcon(id), at = now,
		exp = now + (name:find("^Greater") and 900 or 300) }
end)
function ns.BlessingCastOn(unit)
	local n = ns.clean(UnitName(unit))
	return n and blessCasts[n]
end

-- Decision log for /fui seal (only records changes).
ns.sealLog = {}
local lastReason
-- Raw view of what the game returns right now (for diagnosing).
local function snapshot(knownId)
	local got, gaps, hiddenNames, sawNil = 0, 0, 0, false
	if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
		for i = 1, 40 do
			local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
			if ok and type(a) == "table" then
				got = got + 1
				if sawNil then gaps = gaps + 1 end
				if ns.IsSecret(a.name) or a.name == nil then hiddenNames = hiddenNames + 1 end
			else
				sawNil = true
			end
		end
	end
	local byId = "n/a"
	if knownId then
		local r = auraBySpellId(knownId)
		byId = (r == nil and "nil") or (type(r) == "table" and "table") or tostring(r)
	end
	return string.format("buffs=%d after-gap=%d hiddenNames=%d byId(%s)=%s lockdown=%s inCombat=%s",
		got, gaps, hiddenNames, tostring(knownId), byId, tostring(InCombatLockdown()),
		tostring(ns.clean(UnitAffectingCombat("player"))))
end

local function slog(reason, withSnapshot, knownId)
	if reason == lastReason then return end
	lastReason = reason
	if withSnapshot then reason = reason .. " || " .. snapshot(knownId) end
	table.insert(ns.sealLog, { t = GetTime(), combat = InCombatLockdown(), msg = reason })
	if #ns.sealLog > 20 then table.remove(ns.sealLog, 1) end
end

-- Event-driven seal state. The icon only goes away when the game says the
-- seal buff (tracked by its aura instance ID) was removed, when its timer
-- runs out, or when an out-of-combat readable scan finds no seal.
local function isSealName(n) return n and n:find("^Seal of") end

-- True if id is a spell you cast from your spellbook (not a proc/effect).
function ns.IsSpellbookSpell(id)
	local fns = {
		IsPlayerSpell,
		C_SpellBook and C_SpellBook.IsSpellKnown,
		IsSpellKnown,
	}
	for _, fn in ipairs(fns) do
		if fn then
			local ok, r = pcall(fn, id)
			if ok and not ns.IsSecret(r) and r ~= nil then return r and true or false end
		end
	end
	return true
end

local function adoptAura(a, why)
	if type(a) ~= "table" then return end
	local inst = ns.clean(a.auraInstanceID)
	local exp = ns.clean(a.expirationTime)
	local sid = ns.clean(a.spellId)
	seal = seal or {}
	seal.inst = inst or seal.inst
	seal.id = sid or seal.id
	if a.icon and not ns.IsSecret(a.icon) then seal.icon = a.icon end
	if exp and exp > 0 then seal.exp = exp end
	slog(why .. " (inst " .. tostring(seal.inst) .. ")")
end

local sealEv = CreateFrame("Frame")
pcall(sealEv.RegisterUnitEvent, sealEv, "UNIT_SPELLCAST_SUCCEEDED", "player")
pcall(sealEv.RegisterUnitEvent, sealEv, "UNIT_AURA", "player")
sealEv:SetScript("OnEvent", function(_, event, unit, arg1, arg2)
	local now = GetTime()
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		local id = ns.clean(arg2)
		local name = id and spellName(id)
		if isSealName(name) and not ns.IsSpellbookSpell(id) then
			-- e.g. Seal of Command's damage proc (id 20424) shares the name; ignore.
			slog("ignored seal proc (id " .. id .. ")")
			return
		end
		if isSealName(name) then
			seal = { id = id, icon = ns.SpellIcon(id), exp = now + SEAL_DURATION, castAt = now }
			lastReason = nil
			slog("cast " .. name .. " (id " .. id .. ")")
		elseif name == "Judgement" then
			lastReason = nil
			slog("cast Judgement")
			-- Remember the judgement debuff this puts on the target, for when
			-- the game hides the target's auras (combat).
			local sname = seal and spellName(seal.id)
			local what = sname and sname:match("^Seal of (.+)$")
			local LASTS = { ["the Crusader"] = true, Light = true, Wisdom = true, Justice = true }
			if what and LASTS[what] then
				ns.lastJudgement = {
					name = "Judgement of " .. what, icon = seal.icon, exp = now + 10,
					guid = ns.clean(UnitGUID("target")),
				}
			end
		end
		return
	end

	-- UNIT_AURA
	local info = arg1
	-- In combat the event's contents are secret: nothing usable, skip.
	if type(info) ~= "table" or ns.IsSecret(info) then return end
	local full = info.isFullUpdate
	if ns.IsSecret(full) or full then return end
	local added, updated, removed = info.addedAuras, info.updatedAuraInstanceIDs, info.removedAuraInstanceIDs
	if ns.IsSecret(added) then added = nil end
	if ns.IsSecret(updated) then updated = nil end
	if ns.IsSecret(removed) then removed = nil end
	if added then
		for _, aura in ipairs(added) do
			local name, sid = ns.clean(aura.name), ns.clean(aura.spellId)
			local helpful = ns.clean(aura.isHelpful)
			local mine = ns.clean(aura.isFromPlayerOrPlayerPet)
			if isSealName(name) or (seal and sid and sid == seal.id) then
				adoptAura(aura, "seal buff added")
			elseif name == nil and helpful ~= false and mine ~= false
				and seal and seal.castAt and now - seal.castAt < 1 and not seal.inst then
				-- Name hidden: the buff that lands right after your seal cast is the seal.
				adoptAura(aura, "seal buff added (matched to cast)")
			end
		end
	end
	if seal and seal.inst and updated then
		for _, id in ipairs(updated) do
			if ns.clean(id) == seal.inst and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
				local ok, aura = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", seal.inst)
				if ok and aura then adoptAura(aura, "seal buff refreshed") end
			end
		end
	end
	if seal and seal.inst and removed then
		for _, id in ipairs(removed) do
			if ns.clean(id) == seal.inst then
				slog("seal buff removed (inst " .. tostring(seal.inst) .. ")", true, seal.id)
				seal = nil
				return
			end
		end
	end
end)

function ns.CurrentSeal()
	local now = GetTime()
	local fighting = InCombatLockdown() or ns.clean(UnitAffectingCombat("player"))

	-- Out of combat, the buff list is readable: use it as the truth.
	if not fighting then
		for i = 1, 40 do
			local ok, aura = pcall(C_UnitAuras and C_UnitAuras.GetAuraDataByIndex or function() end, "player", i, "HELPFUL")
			if not ok or type(aura) ~= "table" then break end
			local name = ns.clean(aura.name)
			if name == nil then return seal end -- unexpectedly hidden: don't guess
			if isSealName(name) then
				if not seal or seal.inst ~= ns.clean(aura.auraInstanceID) then adoptAura(aura, "buff list: " .. name) end
				return seal
			end
		end
		if seal and not (seal.castAt and now - seal.castAt < 1) then
			slog("out of combat, buff list has no seal", true, seal.id)
			seal = nil
		end
		return seal
	end

	-- In combat WoW Forever returns NO aura data at all (empty buff list, and
	-- lookups by spell ID come back nil even while the seal is up). So trust
	-- the cast: the seal stays until its timer ends or you recast.
	if not seal then return nil end
	if seal.exp and now > seal.exp + 0.5 then
		slog("seal timer ran out", true, seal.id)
		seal = nil
		return nil
	end
	slog("in combat; showing seal from cast timer")
	return seal
end

---------------------------------------------------------------------------
-- Player
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	ns.Kill(PlayerFrame)

	local f = BuildUnitFrame("ForeverUIPlayer", "player")
	f:SetPoint(unpack(ns.layout.player))
	f.name:SetText(UnitName("player"))
	f.name:SetTextColor(unpack(ns.ClassColor("player")))
	f.hpLabel:SetText("HP")

	-- Seal / Aura / Forbearance row
	f.aura = ns.AuraPicker(f)
	f.aura:SetPoint("TOPLEFT", f.power, "BOTTOMLEFT", 0, -6)
	-- Order: aura | your blessing on you | active seal (+ timers underneath).
	f.seal = ns.Icon(f, 24, true)
	f.seal.label:SetFont(ns.font, 10, "OUTLINE")
	f.seal.tex:SetAlpha(0.75)
	f.seal.fuiBorder:SetAlpha(0.75)
	f.seal:SetAlpha(0)
	ns.sealIcon = f.seal
	f.bless = ns.Icon(f, 24, true)
	f.bless:SetPoint("LEFT", f.aura, "RIGHT", 6, 0)
	f.seal:SetPoint("LEFT", f.bless, "RIGHT", 6, 0)
	f.bless.label:SetFont(ns.font, 10, "OUTLINE")
	f.bless.tex:SetAlpha(0.75)
	f.bless.fuiBorder:SetAlpha(0.75)
	f.bless:SetAlpha(0)
	ns.blessIcon = f.bless
	f.forb = ns.Icon(f, 30, true)
	f.forb:SetPoint("LEFT", f.seal, "RIGHT", 6, 0)

	-- Compact player frame: no name/level, half-height bars.
	f.name:Hide()
	f.level:Hide()
	f.hpLabel:Hide()
	f.powerLabel:Hide()
	f.hpText:Hide()
	f.powerText:Hide()
	f.hp:SetAlpha(0.75)
	f.power:SetAlpha(0.75)
	f:SetWidth(W * 0.8)
	f.hp:SetWidth(W * 0.8)
	f.power:SetWidth(W * 0.8)

	-- Faded to 20% out of combat, full in combat (SetAlpha is allowed in combat).
	-- Full opacity in combat or with an enemy targeted.
	-- Forever hides your current health and mana from addons even out of
	-- combat, so "above 75%?" can't be tested in Lua. Instead a curve turns
	-- each percent into an opacity (<=75%: 1, above: 0.2) and the game applies
	-- it: health on the frame, mana on an inner wrapper. Opacities multiply,
	-- so out of combat (not hovering): both high = 0.04 (effectively hidden),
	-- one low = 0.2, both low = 1.
	-- Two plain (non-secure) wrappers carry the secret opacities: giving a
	-- secret value to the secure unit button itself was refused by the game
	-- (ADDON_ACTION_FORBIDDEN popup after every reload).
	local outer = CreateFrame("Frame", nil, f)
	outer:SetAllPoints()
	outer:SetFrameLevel(f:GetFrameLevel())
	local wrap = CreateFrame("Frame", nil, outer)
	wrap:SetAllPoints()
	wrap:SetFrameLevel(f:GetFrameLevel())
	for _, c in ipairs({ f:GetChildren() }) do
		if c ~= outer then
			local lvl = c:GetFrameLevel()
			c:SetParent(wrap)
			c:SetFrameLevel(lvl)
		end
	end
	for _, r in ipairs({ f:GetRegions() }) do r:SetParent(wrap) end
	f.fadeWrap = wrap

	local curve
	if C_CurveUtil and C_CurveUtil.CreateCurve then
		local ok, c = pcall(C_CurveUtil.CreateCurve)
		if ok and c then
			pcall(c.AddPoint, c, 0, 1)
			pcall(c.AddPoint, c, 0.75, 1)
			pcall(c.AddPoint, c, 0.7501, 0.2)
			pcall(c.AddPoint, c, 1, 0.2)
			curve = c
		end
	end
	local function factor(kind)
		if not curve then return nil end
		local ok, v
		if kind == "hp" then
			if not UnitHealthPercent then return nil end
			ok, v = pcall(UnitHealthPercent, "player", false, curve)
		else
			if (ns.clean(UnitPowerMax("player")) or 0) == 0 then return 1 end
			if not UnitPowerPercent then return nil end
			ok, v = pcall(UnitPowerPercent, "player", (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0, false, curve)
		end
		if ok and v ~= nil then return v end
	end
	-- Plain fallback when the numbers are readable.
	local function plainFactor(cur, max)
		cur, max = ns.clean(cur), ns.clean(max)
		if not cur or not max then return nil end
		if max == 0 then return 1 end
		return (cur / max > 0.75) and 0.2 or 1
	end
	ns.fadeDebug = {}

	local function combatFade(inCombat)
		local enemy = UnitExists("target") and ns.clean(UnitCanAttack("player", "target"))
			and not ns.clean(UnitIsDeadOrGhost("target"))
		local fa, wa, mode = 1, 1, "combat"
		if not (inCombat or UnitAffectingCombat("player") or enemy) then
			local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
			local x, y = GetCursorPosition()
			local sc = f:GetEffectiveScale()
			x, y = x / sc, y / sc
			local over = l and x >= l - 10 and x <= r + 40 and y <= t + 10 and y >= b - 60
			if over then
				fa, wa, mode = 0.2, 1, "hover"
			else
				fa = plainFactor(UnitHealth("player"), UnitHealthMax("player")) or factor("hp")
				wa = plainFactor(UnitPower("player"), UnitPowerMax("player")) or factor("mp")
				mode = "resources"
				if fa == nil or wa == nil then fa, wa, mode = 0.2, 1, "fallback" end
			end
		end
		ns.fadeDebug.mode = mode
		if not pcall(outer.SetAlpha, outer, fa) then outer:SetAlpha(0.2); ns.fadeDebug.mode = mode .. " (frame alpha refused)" end
		if not pcall(wrap.SetAlpha, wrap, wa) then wrap:SetAlpha(1); ns.fadeDebug.mode = ns.fadeDebug.mode .. " (wrap alpha refused)" end
	end
	ns.Throttle(CreateFrame("Frame"), 0.1, function() combatFade() end)
	local fade = CreateFrame("Frame")
	fade:RegisterEvent("PLAYER_REGEN_DISABLED")
	fade:RegisterEvent("PLAYER_REGEN_ENABLED")
	fade:RegisterEvent("PLAYER_ENTERING_WORLD")
	fade:RegisterEvent("PLAYER_TARGET_CHANGED")
	pcall(fade.RegisterUnitEvent, fade, "UNIT_HEALTH", "target")
	fade:SetScript("OnEvent", function(_, event)
		combatFade(event == "PLAYER_REGEN_DISABLED")
	end)
	combatFade()
	f.aura.tex:SetAlpha(0.75)
	f.aura.fuiBorder:SetAlpha(0.75)
	f:HookScript("OnEnter", function() f.hpText:Show(); f.powerText:Show() end)
	f:HookScript("OnLeave", function() f.hpText:Hide(); f.powerText:Hide() end)
	f:SetHeight(24)
	f.hp:ClearAllPoints()
	f.hp:SetPoint("TOPLEFT", 0, 0)
	f.hp:SetHeight(12)
	f.hpText:SetFont(ns.font, 10, "OUTLINE")
	f.hpLabel:SetFont(ns.font, 10, "OUTLINE")
	f.power:SetHeight(8)
	f.powerText:SetFont(ns.font, 9, "OUTLINE")
	f.powerLabel:SetFont(ns.font, 9, "OUTLINE")

	-- Judgement range indicator, right of the health/mana bars
	f.judge = ns.Icon(f.fadeWrap or f, 24)
	f.judge:SetPoint("TOPLEFT", f.hp, "TOPRIGHT", 6, 0)

	local isPaladin = select(2, UnitClass("player")) == "PALADIN"
	if not isPaladin then
		f.seal:Hide(); f.aura:Hide(); f.forb:Hide(); f.judge:Hide(); f.bless:Hide()
	end

	local function judgementInRange()
		if not UnitExists("target") or not ns.clean(UnitCanAttack("player", "target")) then return false end
		local ok, r
		if C_Spell and C_Spell.IsSpellInRange then
			ok, r = pcall(C_Spell.IsSpellInRange, "Judgement", "target")
		elseif IsSpellInRange then
			ok, r = pcall(IsSpellInRange, "Judgement", "target")
		end
		if not ok then return false end
		r = ns.clean(r)
		return r == true or r == 1
	end

	ns.Throttle(f, 0.1, function()
		local hp, hpMax = UnitHealth("player"), UnitHealthMax("player")
		ns.SetBar(f.hp, hp, hpMax)
		ns.SetNumText(f.hpText, hp, hpMax)

		local p, pMax = UnitPower("player"), UnitPowerMax("player")
		f.power:SetStatusBarColor(unpack(PowerColor("player")))
		ns.SetBar(f.power, p, pMax)
		ns.SetNumText(f.powerText, p, pMax)
		local _, token = UnitPowerType("player")
		f.powerLabel:SetText(token == "MANA" and "Mana" or "")

		f.level:SetText("Lv " .. (ns.clean(UnitLevel("player")) or ""))

		if not isPaladin then return end
		local now = GetTime()

		-- Judgement range: white border in range, gray when not.
		if not f.judge.set then
			local tex = ns.SpellIcon("Judgement")
			if tex then f.judge.tex:SetTexture(tex); f.judge.set = true end
		end
		if judgementInRange() then
			f.judge.tex:SetDesaturated(false)
			f.judge:SetAlpha(1)
			ns.SetBorderColor(f.judge, { 1, 1, 1, 1 })
		else
			f.judge.tex:SetDesaturated(true)
			f.judge:SetAlpha(0.5)
			ns.SetBorderColor(f.judge, { 0, 0, 0, 0.6 })
		end

		-- Seal (shown only while active)
		local seal = ns.CurrentSeal()
		if seal then
			f.seal:SetAlpha(1)
			f.seal.tex:SetTexture(seal.icon)
			f.seal.label:SetText(seal.exp and seal.exp > now and ns.FmtTime(seal.exp - now) or "")
		else
			f.seal:SetAlpha(0)
		end

		-- Your blessing on you (only yours). Aura data is hidden in combat:
		-- keep the last one seen and let its timer run down.
		if ns.AurasReadable() then
			local bName, bIcon, _, bExp = ns.FindAura("player", "HELPFUL", function(n, src)
				return src == "player" and (n:find("^Blessing of") or n:find("^Greater Blessing of"))
			end)
			f.bName, f.bIcon, f.bExp = bName, bIcon, (bExp and bExp > 0) and bExp or nil
			f.bAt = now
		else
			local c = ns.BlessingCastOn("player")
			if c and c.at > (f.bAt or 0) then f.bName, f.bIcon, f.bExp, f.bAt = c.name, c.icon, c.exp, c.at end
		end
		local bLeft = f.bExp and (f.bExp - now)
		if f.bName and not (bLeft and bLeft <= 0) then
			f.bless:SetAlpha(1)
			f.bless.tex:SetTexture(f.bIcon)
			f.bless.label:SetText(bLeft and ns.FmtTime(bLeft) or "")
		else
			f.bless:SetAlpha(0)
		end

		-- Aura: paladin auras live on the (hidden) stance bar, and the game
		-- marks the active one there, in and out of combat. Fall back to the
		-- buff list. No aura: a plain grey square.
		local aIcon, known = nil, false
		if GetNumShapeshiftForms and GetShapeshiftFormInfo then
			for i = 1, (ns.clean(GetNumShapeshiftForms()) or 0) do
				local icon, active = GetShapeshiftFormInfo(i)
				active = ns.clean(active)
				if active ~= nil then known = true end
				if active then aIcon = icon end
			end
		end
		if not known and ns.AurasReadable() then
			local _, icon = ns.FindAura("player", "HELPFUL", function(n, src)
				return n:find(" Aura$") and (src == "player" or src == nil)
			end)
			aIcon, known = icon, true
		end
		if known then
			if aIcon then
				f.aura.tex:SetTexture(aIcon)
				f.aura.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				f.aura.tex:SetDesaturated(false)
			else
				f.aura.tex:SetTexture(nil)
				f.aura.tex:SetColorTexture(0.35, 0.37, 0.4, 0.9)
			end
		end

		-- Forbearance
		local fName, fIcon, _, fExp = ns.FindAura("player", "HARMFUL", function(n) return n == "Forbearance" end)
		if fName then
			f.forb:Show()
			f.forb.tex:SetTexture(fIcon)
			f.forb.label:SetText(ns.FmtTime((fExp or 0) - now))
		else
			f.forb:Hide()
		end
	end)
end)

---------------------------------------------------------------------------
-- Target
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	ns.Kill(TargetFrame)
	ns.Kill(ComboFrame)

	local f = BuildUnitFrame("ForeverUITarget", "target")
	f:SetPoint(unpack(ns.layout.target))
	RegisterUnitWatch(f)

	-- Clicking empty ground clears your target (turns off "Sticky Targeting"),
	-- so the target frame hides when you click off a player.
	if SetCVar and not InCombatLockdown() then pcall(SetCVar, "deselectOnClick", "1") end

	-- Mirror the compact player frame: no name/level/labels, half-height
	-- bars at 80% width and 75% opacity, numbers on hover.
	f.name:Hide()
	f.level:Hide()
	f.hpLabel:Hide()
	f.powerLabel:Hide()
	f:SetSize(W * 0.8, 24)
	f.hp:ClearAllPoints()
	f.hp:SetPoint("TOPLEFT", 0, 0)
	f.hp:SetSize(W * 0.8, 12)
	f.power:SetSize(W * 0.8, 8)
	f.hpText:SetFont(ns.font, 10, "OUTLINE")
	f.powerText:SetFont(ns.font, 9, "OUTLINE")
	f.hp:SetAlpha(0.75)
	f.power:SetAlpha(0.75)
	f.hpText:Hide()
	f.powerText:Hide()
	f:HookScript("OnEnter", function() f.hpText:Show(); f.powerText:Show() end)
	f:HookScript("OnLeave", function() f.hpText:Hide(); f.powerText:Hide() end)

	-- Your judgements on the target
	f.debuffs = {}
	for i = 1, 4 do
		local d = ns.Icon(f, 30, true)
		if i == 1 then
			d:SetPoint("TOPLEFT", f.power, "BOTTOMLEFT", 0, -6)
		else
			d:SetPoint("LEFT", f.debuffs[i - 1], "RIGHT", 6, 0)
		end
		d:Hide()
		f.debuffs[i] = d
	end
	f.showDebuffs = true

	-- Target's buffs: a row of small icons under the bars (hover for details).
	local BUFF_SIZE, BUFF_MAX = 20, 10
	f.buffs = {}
	for i = 1, BUFF_MAX do
		local b = ns.Icon(f, BUFF_SIZE)
		if i == 1 then
			b:SetPoint("TOPLEFT", f.power, "BOTTOMLEFT", 0, -5)
		else
			b:SetPoint("LEFT", f.buffs[i - 1], "RIGHT", 3, 0)
		end
		b:EnableMouse(true)
		b:SetScript("OnEnter", function(self)
			if not self.index then return end
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
			if GameTooltip.SetUnitBuff then
				GameTooltip:SetUnitBuff("target", self.index)
			elseif GameTooltip.SetUnitAura then
				GameTooltip:SetUnitAura("target", self.index, "HELPFUL")
			end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		b:Hide()
		f.buffs[i] = b
	end

	local function reactionColor()
		if UnitIsPlayer("target") then return ns.ClassColor("target") end
		local r = ns.clean(UnitReaction("target", "player")) or 4
		if r <= 3 then return C.danger end
		if r == 4 then return { ns.rgb("E8D44A") } end
		return C.health
	end

	ns.Throttle(f, 0.1, function()
		if not UnitExists("target") then return end

		f.name:SetText(UnitName("target"))
		f.name:SetTextColor(unpack(reactionColor()))

		local lvl = ns.clean(UnitLevel("target")) or -1
		local class = ns.clean(UnitClassification("target"))
		local tag = (class == "worldboss" and "Boss") or ((class == "elite" or class == "rareelite") and "Elite") or (class == "rare" and "Rare") or nil
		f.level:SetText("Lv " .. (lvl > 0 and lvl or "??") .. (tag and (" · " .. tag) or ""))

		local hp, hpMax = UnitHealth("target"), UnitHealthMax("target")
		ns.SetBar(f.hp, hp, hpMax)
		f.hp:SetStatusBarColor(unpack(ns.clean(UnitIsFriend("player", "target")) and C.health or C.enemy))
		if ns.clean(UnitIsDeadOrGhost("target")) then
			f.hpText:SetText("Dead")
		else
			ns.SetNumText(f.hpText, hp, hpMax)
		end

		f.power:SetStatusBarColor(unpack(PowerColor("target")))
		local tp, tpMax = UnitPower("target"), UnitPowerMax("target")
		ns.SetBar(f.power, tp, tpMax)
		ns.SetNumText(f.powerText, tp, tpMax)

		-- Your debuffs on the target (Judgements, Hammer of Justice, ...).
		-- The PLAYER filter lets the game pick yours even when names and
		-- casters are hidden. If it returns nothing in combat, fall back to
		-- the judgement you last cast on this target.
		local now, n = GetTime(), 0
		local guid = ns.clean(UnitGUID("target"))
		local lj = ns.lastJudgement
		if lj and now > lj.exp then ns.lastJudgement, lj = nil, nil end
		local ljHere = lj and (not lj.guid or not guid or lj.guid == guid)
		for i = 1, 40 do
			if n >= #f.debuffs then break end
			local exists, name, icon, _, exp = ns.Aura("target", i, "HARMFUL|PLAYER")
			if not exists then break end
			n = n + 1
			local d = f.debuffs[n]
			pcall(d.tex.SetTexture, d.tex, icon)
			if not (exp and exp > 0) and ljHere and name == lj.name then exp = lj.exp end
			d.label:SetText(exp and exp > now and ns.FmtTime(exp - now) or "")
			d:Show()
		end
		if n == 0 and ljHere and (InCombatLockdown() or ns.clean(UnitAffectingCombat("player"))) then
			n = 1
			local d = f.debuffs[1]
			d.tex:SetTexture(lj.icon)
			d.label:SetText(ns.FmtTime(lj.exp - now))
			d:Show()
		end
		for i = n + 1, #f.debuffs do f.debuffs[i]:Hide() end
		-- Buff row sits under the debuff row when there is one.
		local b1 = f.buffs[1]
		local want = n > 0 and "deb" or "bars"
		if b1.fuiAt ~= want then
			b1.fuiAt = want
			b1:ClearAllPoints()
			if n > 0 then
				b1:SetPoint("TOPLEFT", f.debuffs[1], "BOTTOMLEFT", 0, -18)
			else
				b1:SetPoint("TOPLEFT", f.power, "BOTTOMLEFT", 0, -5)
			end
		end

		-- Buffs
		local shown = 0
		for i = 1, 40 do
			if shown >= #f.buffs then break end
			local exists, _, icon = ns.Aura("target", i, "HELPFUL")
			if not exists then break end
			if icon then
				shown = shown + 1
				local b = f.buffs[shown]
				b.index = i
				pcall(b.tex.SetTexture, b.tex, icon)
				b:Show()
			end
		end
		for i = shown + 1, #f.buffs do
			f.buffs[i].index = nil
			f.buffs[i]:Hide()
		end
	end)
end)

---------------------------------------------------------------------------
-- Blessing watchdog: find out what removes your blessings.
-- 1) Combat log: every aura-removed / dispel event for a Blessing on you or
--    your party, with who caused it (if the client gives addons the log).
-- 2) Snapshot: blessings on you at the start of a fight vs. after it.
-- 3) Your own casts (blessings, auras, seals) with their target, since a
--    paladin's new blessing on someone replaces their old one.
-- Anything suspicious prints in chat; /fui bufflog shows the last 20 entries.
---------------------------------------------------------------------------
do
	local log = {}
	ns.buffLog = log
	local function add(msg, loud)
		local line = date("%H:%M:%S") .. " " .. msg
		table.insert(log, line)
		if #log > 40 then table.remove(log, 1) end
		-- Silent now (the "lost" blessings were Blessing of Freedom replacing
		-- your own; one blessing per paladin per target). /fui bufflog still shows them.
	end
	local function isBless(n) return n and (n:find("^Blessing of") or n:find("^Greater Blessing of")) end
	local function myBlessings()
		local t = {}
		for i = 1, 40 do
			local exists, name, _, _, _, src = ns.Aura("player", i, "HELPFUL")
			if not exists then break end
			if isBless(name) then t[name] = ns.clean(UnitName(src or "")) or "?" end
		end
		return t
	end

	local ev = CreateFrame("Frame")
	local before
	ev:RegisterEvent("PLAYER_REGEN_DISABLED")
	ev:RegisterEvent("PLAYER_REGEN_ENABLED")
	pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SENT", "player")
	pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
	-- No combat-log registration here: on WoW Forever an addon registering
	-- COMBAT_LOG_EVENT_UNFILTERED is refused (the "blocked" popup at login).
	local gotLog = false
	local sentTarget
	local REMOVE = { SPELL_AURA_REMOVED = true, SPELL_AURA_BROKEN = true, SPELL_AURA_BROKEN_SPELL = true,
		SPELL_DISPEL = true, SPELL_STOLEN = true }
	ev:SetScript("OnEvent", function(_, event, a1, a2, a3)
		if event == "PLAYER_REGEN_DISABLED" then
			before = ns.AurasReadable() and myBlessings() or before
			-- Regen-disabled fires as combat starts; lists may already be hidden.
			if not before or next(before) == nil then before = ns.lastBlessSnap end
			return
		elseif event == "PLAYER_REGEN_ENABLED" then
			C_Timer.After(0.5, function()
				local after = myBlessings()
				for name, who in pairs(before or {}) do
					if not after[name] then
						add("|cffff6060" .. name .. "|r (from " .. who .. ") was on you before the fight and is gone now", true)
					end
				end
				ns.lastBlessSnap = after
			end)
			return
		elseif event == "UNIT_SPELLCAST_SENT" then
			sentTarget = ns.clean(a2)
			return
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			local id = ns.clean(a3)
			local name = id and ((C_Spell and C_Spell.GetSpellName and ns.clean(C_Spell.GetSpellName(id))) or (GetSpellInfo and GetSpellInfo(id)))
			if isBless(name) then
				local tgt = (sentTarget and sentTarget ~= "") and sentTarget or UnitName("player")
				add("you cast " .. name .. " on " .. tgt .. (InCombatLockdown() and " (in combat)" or ""),
					InCombatLockdown() and tgt == UnitName("player"))
			end
			return
		end
		-- combat log
		local ok, _, sub, _, _, srcName, _, _, dstGUID, dstName, _, _, _, spellName, _, _, extraName =
			pcall(CombatLogGetCurrentEventInfo)
		if not ok then return end
		sub, spellName, extraName = ns.clean(sub), ns.clean(spellName), ns.clean(extraName)
		if not sub or not REMOVE[sub] then return end
		local blessing = (sub == "SPELL_DISPEL" or sub == "SPELL_STOLEN") and extraName or spellName
		if not isBless(blessing) then return end
		dstGUID, dstName, srcName = ns.clean(dstGUID), ns.clean(dstName) or "?", ns.clean(srcName) or "?"
		local onMe = dstGUID and dstGUID == UnitGUID("player")
		if sub == "SPELL_AURA_REMOVED" then
			add(blessing .. " removed from " .. dstName .. (InCombatLockdown() and " (in combat)" or ""), onMe and InCombatLockdown())
		else
			add("|cffff6060" .. blessing .. "|r on " .. dstName .. " " .. sub:lower():gsub("spell_", ""):gsub("_", " ")
				.. " by " .. srcName .. (sub == "SPELL_DISPEL" and (" (" .. (spellName or "?") .. ")") or ""), true)
		end
	end)
	C_Timer.After(3, function()
		ns.lastBlessSnap = myBlessings()
		add("watching blessings (combat log " .. (gotLog and "available" or "NOT available") .. ")")
	end)
end

---------------------------------------------------------------------------
-- Unsealed Wrath (Ret 31-pt talent, WoW Forever): each melee swing stores
-- an "Echo of <Seal>" stack (max 3, 15 s). Swapping to a different Seal
-- spends them on your next hit, each stack procs the stored Seal once.
-- Indicator right of your seal: stored Seal's icon, stack count, timer;
-- gold border + glow at 3 stacks = swap now.
---------------------------------------------------------------------------
local ECHOES = { "Command", "Righteousness", "Fury", "Justice", "Light", "Wisdom" }
ns.uwProbe = { log = {} }
table.insert(ns.inits, function()
	local pf = ForeverUIPlayer
	if not pf or select(2, UnitClass("player")) ~= "PALADIN" then return end
	local parent = pf.fadeWrap or pf
	local e = ns.Icon(parent, 24, true)
	e.label:SetFont(ns.font, 10, "OUTLINE")
	e.count = ns.Text(e, 13, "CENTER")
	e.count:SetFont(ns.font, 13, "OUTLINE")
	e.count:SetPoint("CENTER", 0, 0)
	e.glow = e:CreateTexture(nil, "OVERLAY")
	e.glow:SetPoint("TOPLEFT", -4, 4)
	e.glow:SetPoint("BOTTOMRIGHT", 4, -4)
	e.glow:SetColorTexture(1, 0.8, 0.3, 0.35)
	e.glow:Hide()
	e:SetAlpha(0)
	e:SetPoint("LEFT", pf.seal, "RIGHT", 6, 0)
	-- Forbearance moves one slot right.
	if pf.forb then pf.forb:ClearAllPoints(); pf.forb:SetPoint("LEFT", e, "RIGHT", 6, 0) end
	pf.echo = e
	ns.echoIcon = e

	local byName = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
	local function read()
		-- Returns icon, stacks (may be a secret number), expiration, readable
		local best
		for _, s in ipairs(ECHOES) do
			local a
			if byName then
				local ok, r = pcall(byName, "player", "Echo of " .. s, "HELPFUL")
				if ok then a = r end
			end
			if not a and ns.AurasReadable() and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
				for i = 1, 40 do
					local ok, x = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
					if not ok or type(x) ~= "table" then break end
					if ns.clean(x.name) == "Echo of " .. s then a = x break end
				end
			end
			if type(a) == "table" then
				best = best or { icon = a.icon, stacks = a.applications, exp = a.expirationTime, seal = s }
			end
		end
		return best
	end

	-- In combat the game hides your buffs (and the combat log) from addons,
	-- so Echo stacks can't be read. Estimate them instead: while auto-attack
	-- is on, you swing once per weapon-speed seconds, and each swing with a
	-- Seal adds a stack of that Seal's Echo (max 3). Swapping Seals starts
	-- a new count. Shown with a "~" so you know it's an estimate.
	local atkStart, swapAt, swapSeal
	local est = CreateFrame("Frame")
	est:RegisterEvent("PLAYER_ENTER_COMBAT") -- auto-attack turned on
	est:RegisterEvent("PLAYER_LEAVE_COMBAT") -- auto-attack turned off
	pcall(est.RegisterUnitEvent, est, "UNIT_SPELLCAST_SUCCEEDED", "player")
	est:SetScript("OnEvent", function(_, ev, _, _, id)
		local now = GetTime()
		if ev == "PLAYER_ENTER_COMBAT" then atkStart = now
		elseif ev == "PLAYER_LEAVE_COMBAT" then atkStart = nil
		else
			local cur = ns.CurrentSeal and ns.CurrentSeal()
			if cur and cur.castAt and now - cur.castAt < 0.5 then swapAt, swapSeal = now, cur end
		end
	end)
	-- Weapon speed is hidden in combat too: remember it from out of combat,
	-- or read it off the weapon's tooltip ("Speed 3.60").
	local cachedSpeed
	local function weaponSpeed()
		local live = ns.clean(UnitAttackSpeed("player"))
		if live and live > 0 then cachedSpeed = live return live end
		if cachedSpeed then return cachedSpeed end
		if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
			local ok, info = pcall(C_TooltipInfo.GetInventoryItem, "player", 16)
			if ok and type(info) == "table" and info.lines then
				for _, l in ipairs(info.lines) do
					for _, t in ipairs({ ns.clean(l.leftText), ns.clean(l.rightText) }) do
						local v = type(t) == "string" and tonumber(t:match("^Speed%s+([%d%.]+)"))
						if v then cachedSpeed = v return v end
					end
				end
			end
		end
	end
	C_Timer.After(2, weaponSpeed)
	local spd = CreateFrame("Frame")
	spd:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
	spd:RegisterEvent("PLAYER_REGEN_ENABLED")
	spd:SetScript("OnEvent", function() cachedSpeed = nil; weaponSpeed() end)
	ns.uwSpeed = weaponSpeed

	local function estimate()
		if not atkStart then return end
		local cur = ns.CurrentSeal and ns.CurrentSeal()
		if not cur then return end
		local speed = weaponSpeed()
		if not speed or speed <= 0 then return end
		local now = GetTime()
		local swings
		if swapAt and swapAt > atkStart then
			swings = math.floor((now - swapAt) / speed)        -- next swing comes within one speed
		else
			swings = math.floor((now - atkStart) / speed) + 1  -- first swing lands right away
		end
		if swings < 1 then return end
		return { icon = cur.icon, stacks = math.min(3, swings), estimate = true }
	end

	ns.uwState = function()
		local cur = ns.CurrentSeal and ns.CurrentSeal()
		return string.format("atk=%s swap=%s seal=%s speed=%s icon=%s alpha=%s est=%s read=%s",
			atkStart and string.format("%.0fs ago", GetTime() - atkStart) or "off",
			swapAt and string.format("%.0fs ago", GetTime() - swapAt) or "-",
			cur and tostring(cur.id) or "none", tostring(ns.clean(UnitAttackSpeed("player"))) .. "/cached " .. tostring(weaponSpeed()),
			tostring(e:IsShown()) .. "/" .. tostring(e:GetParent() and e:GetParent():IsVisible()),
			tostring(e:GetAlpha()), tostring(estimate() and estimate().stacks), tostring(read() ~= nil))
	end
	local probeTick = 0
	ns.Throttle(CreateFrame("Frame"), 0.1, function()
		local d = read()
		if not d and (InCombatLockdown() or ns.clean(UnitAffectingCombat("player"))) then d = estimate() end
		local inCombat = InCombatLockdown()
		-- Probe: what does the client give us in combat? (/fui uw)
		if inCombat then
			probeTick = probeTick + 1
			if probeTick % 10 == 0 then
				local p = ns.uwProbe
				p.ticks = (p.ticks or 0) + 1
				if d then p.seen = (p.seen or 0) + 1; p.secretStacks = ns.IsSecret(d.stacks) or p.secretStacks end
			end
		end
		if not d then
			e:SetAlpha(0)
			return
		end
		e:SetAlpha(1)
		pcall(e.tex.SetTexture, e.tex, d.icon)
		local n = d.stacks
		if ns.IsSecret(n) then
			pcall(e.count.SetText, e.count, n) -- the game can show it even if we can't read it
			e.glow:Hide()
			ns.SetBorderColor(e, { 0, 0, 0, 0.6 })
		else
			n = tonumber(n) or 1
			if n < 1 then n = 1 end
			e.count:SetText(d.estimate and ("~" .. n) or n)
			local full = n >= 3
			e.glow:SetShown(full)
			ns.SetBorderColor(e, full and { 1, 0.8, 0.3, 1 } or { 0, 0, 0, 0.6 })
		end
		local exp = ns.clean(d.exp)
		e.label:SetText((exp and exp > 0) and ns.FmtTime(exp - GetTime()) or "")
	end)
end)
