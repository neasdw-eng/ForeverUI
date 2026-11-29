-- ForeverUI: party frames with your blessing timer on each member

local _, ns = ...
local C = ns.colors

local W, H, GAP = 240, 44, 6
local UNITS = { "player", "party1", "party2", "party3", "party4" }

local function myBlessing(unit)
	return ns.FindAura(unit, "HELPFUL", function(n, src)
		return src == "player" and (n:find("^Blessing of") or n:find("^Greater Blessing of"))
	end)
end

table.insert(ns.inits, function()
	-- Hide Blizzard party frames (classic and modern names).
	for i = 1, 4 do ns.Kill(_G["PartyMemberFrame" .. i]) end
	ns.Kill(PartyFrame)
	if CompactPartyFrame then ns.Kill(CompactPartyFrame) end

	local isPaladin = select(2, UnitClass("player")) == "PALADIN"
	local frames = {}

	for i, unit in ipairs(UNITS) do
		local f = ns.UnitButton("ForeverUIParty" .. i, unit, W, H)
		if i == 1 then
			f:SetPoint(unpack(ns.layout.party))
			RegisterStateDriver(f, "visibility", "[group] show; hide")
		else
			f:SetPoint("TOPLEFT", frames[i - 1], "BOTTOMLEFT", 0, -GAP)
			RegisterUnitWatch(f)
		end

		local bg = f:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(unpack(C.panel))
		ns.Border(f)

		f.hp = CreateFrame("StatusBar", nil, f)
		f.hp:SetAllPoints()
		f.hp:SetStatusBarTexture(ns.flat)
		f.hp:SetMinMaxValues(0, 1)
		f.hp:SetAlpha(0.85)

		f.power = CreateFrame("StatusBar", nil, f)
		f.power:SetPoint("BOTTOMLEFT")
		f.power:SetPoint("BOTTOMRIGHT")
		f.power:SetHeight(3)
		f.power:SetStatusBarTexture(ns.flat)
		f.power:SetStatusBarColor(unpack(C.mana))
		f.power:SetMinMaxValues(0, 1)

		local overlay = CreateFrame("Frame", nil, f)
		overlay:SetAllPoints()
		overlay:SetFrameLevel(f.hp:GetFrameLevel() + 3)

		f.name = ns.Text(overlay, 13)
		f.name:SetPoint("LEFT", 8, 0)
		f.value = ns.Text(overlay, 12, "RIGHT")
		f.value:SetPoint("RIGHT", -8, 0)

		-- Level, shown after the name while you hover the frame.
		f.lvl = ns.Text(overlay, 11)
		f.lvl:SetPoint("LEFT", f.name, "RIGHT", 6, 0)
		f.lvl:SetTextColor(unpack(C.muted))
		f.lvl:Hide()
		f:HookScript("OnEnter", function(self)
			local l = ns.clean(UnitLevel(self.unit))
			self.lvl:SetText("Lv " .. ((l and l > 0) and l or "??"))
			self.lvl:Show()
		end)
		f:HookScript("OnLeave", function(self) self.lvl:Hide() end)

		-- Blessing tag (dark pill left of the health number)
		f.tag = CreateFrame("Frame", nil, overlay)
		f.tag:SetSize(56, 16)
		f.tag:SetPoint("RIGHT", f.value, "LEFT", -6, 0)
		local tbg = f.tag:CreateTexture(nil, "BACKGROUND")
		tbg:SetAllPoints()
		tbg:SetColorTexture(0.05, 0.06, 0.08, 0.85)
		f.tag.icon = f.tag:CreateTexture(nil, "ARTWORK")
		f.tag.icon:SetSize(16, 16)
		f.tag.icon:SetPoint("LEFT")
		f.tag.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		f.tag.text = ns.Text(f.tag, 10, "CENTER")
		f.tag.text:SetPoint("CENTER")
		if not isPaladin then f.tag:Hide() end

		frames[i] = f
	end

	local holder = CreateFrame("Frame", nil, UIParent)
	ns.Throttle(holder, 0.2, function()
		local now = GetTime()
		for _, f in ipairs(frames) do
			local u = f.unit
			if UnitExists(u) then
				local cc = ns.ClassColor(u)
				f.hp:SetStatusBarColor(unpack(cc))
				f.name:SetText(UnitName(u))

				local dead = ns.clean(UnitIsDeadOrGhost(u))
				local off = ns.clean(UnitIsConnected(u)) == false

				if dead or off then
					f.hp:SetMinMaxValues(0, 1)
					f.hp:SetValue(0)
				else
					ns.SetBar(f.hp, UnitHealth(u), UnitHealthMax(u))
				end

				local _, token = UnitPowerType(u)
				if token == "MANA" and not dead and not off then
					ns.SetBar(f.power, UnitPower(u), UnitPowerMax(u))
					f.power:Show()
				else
					f.power:Hide()
				end

				local pct, mode = ns.HealthPercent(u)
				if off then
					f.value:SetText("OFF")
					f.name:SetTextColor(unpack(C.dim))
				elseif dead then
					f.value:SetText("DEAD")
					f.name:SetTextColor(unpack(C.dim))
				else
					ns.SetPctText(f.value, u)
					f.name:SetTextColor(unpack(C.text))
				end

				local low = mode == "plain" and not dead and not off and pct > 0 and pct < 35
				ns.SetBorderColor(f, low and C.danger or C.border)

				-- Fade members out of range (party members only)
				if u ~= "player" and UnitInRange then
					local inRange, checked = UnitInRange(u)
					inRange, checked = ns.clean(inRange), ns.clean(checked)
					f:SetAlpha((checked and inRange == false) and 0.45 or 1)
				end

				-- Your blessing on them (other paladins' blessings are ignored):
				-- its icon plus the time left. In combat aura data is unavailable,
				-- so keep the last one seen and let its timer run down.
				if isPaladin then
					if ns.AurasReadable() then
						local name, icon, _, exp = myBlessing(u)
						f.bName, f.bIcon, f.bExp = name, icon, (exp and exp > 0) and exp or nil
						f.bAt = now
					else
						local c = ns.BlessingCastOn(u)
						if c and c.at > (f.bAt or 0) then f.bName, f.bIcon, f.bExp, f.bAt = c.name, c.icon, c.exp, c.at end
					end
					if dead or off then
						f.tag:Hide()
					else
						f.tag:Show()
						local left = f.bExp and (f.bExp - now)
						if f.bName and not (left and left <= 0) then
							f.tag.icon:SetTexture(f.bIcon)
							f.tag.icon:Show()
							f.tag.text:ClearAllPoints()
							f.tag.text:SetPoint("LEFT", f.tag.icon, "RIGHT", 4, 0)
							f.tag.text:SetText(left and ns.FmtTime(left) or "")
							f.tag.text:SetTextColor(unpack((left and left < ns.blessingWarn) and C.danger or C.text))
						else
							f.tag.icon:Hide()
							f.tag.text:ClearAllPoints()
							f.tag.text:SetPoint("CENTER")
							f.tag.text:SetText("no buff")
							f.tag.text:SetTextColor(unpack(C.danger))
						end
					end
				end
			end
		end
	end)
end)
