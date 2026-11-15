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
	hl:SetColorTexture(1, 1, 1, 0.15)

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
					h:SetColorTexture(1, 1, 1, 0.2)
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

	ab:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Click to choose an aura")
		GameTooltip:Show()
	end)
	ab:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return ab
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
	f.seal = ns.Icon(f, 30, true)
	f.seal:SetPoint("TOPLEFT", f.power, "BOTTOMLEFT", 0, -6)
	f.seal:Hide()
	f.aura = ns.AuraPicker(f)
	f.aura:SetPoint("TOPLEFT", f.power, "BOTTOMLEFT", 0, -6)
	f.forb = ns.Icon(f, 30, true)
	f.forb:SetPoint("LEFT", f.aura, "RIGHT", 6, 0)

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
	local function combatFade()
		f:SetAlpha(UnitAffectingCombat("player") and 1 or 0.2)
	end
	local fade = CreateFrame("Frame")
	fade:RegisterEvent("PLAYER_REGEN_DISABLED")
	fade:RegisterEvent("PLAYER_REGEN_ENABLED")
	fade:RegisterEvent("PLAYER_ENTERING_WORLD")
	fade:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then f:SetAlpha(1) else combatFade() end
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
	f.judge = ns.Icon(f, 24)
	f.judge:SetPoint("TOPLEFT", f.hp, "TOPRIGHT", 6, 0)

	local isPaladin = select(2, UnitClass("player")) == "PALADIN"
	if not isPaladin then
		f.seal:Hide(); f.aura:Hide(); f.forb:Hide(); f.judge:Hide()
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

		-- Seal: always shown; red border when you have none.
		local sName, sIcon, _, sExp = ns.FindAura("player", "HELPFUL", function(n) return n:find("^Seal of") end)
		if sName then
			f.seal:SetAlpha(1)
			f.seal.tex:SetTexture(sIcon)
			f.seal.tex:SetDesaturated(false)
			ns.SetBorderColor(f.seal, { 0, 0, 0, 0.6 })
			f.seal.label:SetText(sExp and sExp > 0 and ns.FmtTime(sExp - now) or "Seal")
			f.seal.label:SetTextColor(unpack(C.text))
		else
			f.seal:SetAlpha(0)
		end

		-- Aura
		local aName, aIcon = ns.FindAura("player", "HELPFUL", function(n, src) return src == "player" and n:find(" Aura$") end)
		if aName then
			f.aura.tex:SetTexture(aIcon)
			f.aura.tex:SetDesaturated(false)
			f.aura.label:SetText("Aura")
		else
			f.aura.tex:SetTexture(f.aura.fallbackIcon)
			f.aura.tex:SetDesaturated(true)
			f.aura.label:SetText("No aura")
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
	f.showDebuffs = false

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

		-- Judgements you've applied
		local now, n = GetTime(), 0
		for i = 1, 40 do
			local exists, name, icon, _, exp, src = ns.Aura("target", i, "HARMFUL")
			if not exists then break end
			if f.showDebuffs and name and src == "player" and name:find("^Judgement") and n < #f.debuffs then
				n = n + 1
				local d = f.debuffs[n]
				d.tex:SetTexture(icon)
				d.label:SetText(exp and exp > 0 and ns.FmtTime(exp - now) or "")
				d:Show()
			end
		end
		for i = n + 1, #f.debuffs do f.debuffs[i]:Hide() end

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
