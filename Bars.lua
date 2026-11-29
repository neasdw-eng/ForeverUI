-- ForeverUI: our own action bars.
-- WoW Forever blocks addons from moving Blizzard's bars, so we build secure
-- action buttons of our own on the same action slots, take over their key
-- bindings, and make Blizzard's bars invisible and click-through.

local _, ns = ...
local C = ns.colors

local SIZE, GAP = 40, 4      -- center stack
local RSIZE = 30             -- right-side columns

-- Center stack, bottom row first. Right columns, outermost first.
-- Each row: the action slots it shows and the keys that press them (false =
-- no key). Keys run across the keyboard. Slots chosen so spells keep their
-- keys (1..=, sQ..sT, s1..s5) and the consumables row (49-60) stays visible.
-- Shift+L is left free for the quest-list toggle, Shift+P for the game's
-- Collections (pets / mounts) window.
local CENTER_WIDTH = 12
local CENTER = {
	-- bottom: combat spells (1 .. =)
	{ slots = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 },
	  keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" } },
	-- Holy Light row (Shift+Q ..)
	{ slots = { 61, 62, 63, 64, 65, 72, 13, 14, 15, 16, 17, 18 },
	  keys = { "SHIFT-Q", "SHIFT-W", "SHIFT-E", "SHIFT-R", "SHIFT-T", "SHIFT-Y", "SHIFT-U", "SHIFT-I", "SHIFT-O", false, "SHIFT-[", "SHIFT-]" } },
	-- Divine Protection row (Shift+1 ..)
	{ slots = { 66, 67, 68, 69, 70, 71, 19, 20, 21, 22, 23, 24 },
	  keys = { "SHIFT-1", "SHIFT-2", "SHIFT-3", "SHIFT-4", "SHIFT-5", "SHIFT-6", "SHIFT-7", "SHIFT-8", "SHIFT-9", "SHIFT-0", "SHIFT--", "SHIFT-=" } },
	-- top: misc / consumables (Shift+A ..)
	{ slots = { 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60 },
	  keys = { "SHIFT-A", "SHIFT-S", "SHIFT-D", "SHIFT-F", "SHIFT-G", "SHIFT-H", "SHIFT-J", "SHIFT-K", false, "SHIFT-;", "SHIFT-'", false } },
}
local RIGHT = {
	{ slot = 25, bind = "MULTIACTIONBAR3BUTTON%d" }, -- right
	{ slot = 37, bind = "MULTIACTIONBAR4BUTTON%d" }, -- right 2
}

local buttons = {}
---------------------------------------------------------------------------
-- Moving spells between slots. One owner for every case:
--  * Shift + left mouse (click or drag) on a slot picks its spell up.
--  * While anything is on your cursor, every slot stops casting (type is
--    switched to a no-op) and a left click or a release over a slot places
--    the spell there (whatever was there moves to your cursor).
--  * Releasing over the slot you just picked from (the end of that same
--    click) is ignored, so the spell stays on your cursor.
-- /fui debug prints each step to chat.
---------------------------------------------------------------------------
local pickedSlot, pickedAt = nil, 0
ns.debugArrange = false
local function dbg(...)
	if ns.debugArrange then print("|cffE8B04AFUI|r", ...) end
end
local function cursorDesc()
	local kind, a, b = GetCursorInfo()
	return kind and (kind .. ":" .. tostring(a) .. ":" .. tostring(b)) or "empty"
end
local function pickUp(slot, how)
	PickupAction(slot)
	pickedSlot, pickedAt = slot, GetTime()
	dbg(how, "pickup slot", slot, "-> cursor", cursorDesc())
end
local function place(slot, how)
	PlaceAction(slot)
	pickedSlot = nil
	dbg(how, "place slot", slot, "-> cursor", cursorDesc())
end

---------------------------------------------------------------------------
-- API shims (C_ActionBar on modern clients, globals on older ones)
---------------------------------------------------------------------------
local AB = C_ActionBar or {}
local function call(modern, legacy, ...)
	local fn = modern or legacy
	if not fn then return end
	local ok, a, b, c = pcall(fn, ...)
	if ok then return a, b, c end
end
local function hasAction(s) return ns.clean(call(AB.HasAction, HasAction, s)) end
local function actionTexture(s) return call(AB.GetActionTexture, GetActionTexture, s) end
local function actionCooldown(s)
	local a, b = call(AB.GetActionCooldown, GetActionCooldown, s)
	if type(a) == "table" then return a.startTime, a.duration end
	return a, b
end
local function usableAction(s) return call(AB.IsUsableAction, IsUsableAction, s) end

-- Cooldown sweep for an action slot. In combat the game may hide cooldown
-- numbers from addons ("secret values"), so try, in order:
--  1. a duration object (C_ActionBar.GetActionCooldownDuration) the
--     Cooldown widget can draw without us reading it,
--  2. the start/duration table or values passed straight to SetCooldown.
-- Never clear the sweep just because a call failed. Results go to
-- ns.cdLog for /fui cd.
ns.cdLog = {}
local function logCd(slot, msg)
	local e = ns.cdLog[slot]
	if not e or e.msg ~= msg then ns.cdLog[slot] = { msg = msg, t = GetTime(), combat = InCombatLockdown() } end
end
function ns.SetActionCooldown(cd, slot)
	if AB.GetActionCooldownDuration and cd.SetCooldownFromDurationObject then
		local ok, dobj = pcall(AB.GetActionCooldownDuration, slot)
		if ok and dobj ~= nil then
			local ok2, err = pcall(cd.SetCooldownFromDurationObject, cd, dobj)
			if ok2 then logCd(slot, "durationObject ok") return end
			logCd(slot, "durationObject set failed: " .. tostring(err))
		elseif not ok then
			logCd(slot, "GetActionCooldownDuration failed: " .. tostring(dobj))
		end
	end
	local ok, a, b, c, d = pcall(AB.GetActionCooldown or GetActionCooldown, slot)
	if not ok then logCd(slot, "GetActionCooldown failed: " .. tostring(a)) return end
	local start, dur, enabled, modRate
	if type(a) == "table" then
		start, dur, enabled, modRate = a.startTime, a.duration, a.isEnabled, a.modRate
	else
		start, dur, enabled, modRate = a, b, c, d
	end
	local ok2, err = pcall(cd.SetCooldown, cd, start, dur, modRate)
	if not ok2 then ok2, err = pcall(cd.SetCooldown, cd, start, dur) end
	if ok2 then
		logCd(slot, "SetCooldown ok" .. (ns.IsSecret(start) and " (secret)" or ""))
	else
		logCd(slot, "SetCooldown failed: " .. tostring(err))
	end
end
local function inRangeAction(s) return call(AB.IsActionInRange, IsActionInRange, s) end
local function currentAction(s) return call(AB.IsCurrentAction, IsCurrentAction, s) end
local function actionCount(s) return call(AB.GetActionCount, GetActionCount, s) end
local function stackable(s)
	return ns.clean(call(AB.IsConsumableAction, IsConsumableAction, s)) or ns.clean(call(AB.IsStackableAction, IsStackableAction, s))
end

local function ShortKey(key)
	if not key then return "" end
	key = key:gsub("SHIFT%-", "s"):gsub("CTRL%-", "c"):gsub("ALT%-", "a"):gsub("META%-", "m")
	key = key:gsub("MOUSEWHEELUP", "WU"):gsub("MOUSEWHEELDOWN", "WD"):gsub("BUTTON", "M"):gsub("NUMPAD", "N")
	return key
end

---------------------------------------------------------------------------
-- Button
---------------------------------------------------------------------------
local function MakeButton(parent, name, slot, size, bindCmd)
	local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
	b:SetSize(size, size)
	b:SetAttribute("type", "action")
	b:SetAttribute("action", slot)
	-- Shift + left MOUSE click never casts (key bindings click with button
	-- "Keybind", so Shift keybinds still cast).
	b:SetAttribute("shift-type1", "fuiarrange")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:RegisterForDrag("LeftButton")
	b.slot, b.bindCmd = slot, bindCmd
	b:HookScript("OnClick", function(self, button, down)
		if button ~= "LeftButton" or InCombatLockdown() then return end
		dbg("click", down and "down" or "up", "slot", self.slot, "shift", tostring(IsShiftKeyDown()), "cursor", cursorDesc())
		if not down then return end
		if GetCursorInfo() then
			place(self.slot, "click")
		elseif IsShiftKeyDown() then
			pickUp(self.slot, "shift-click")
		end
	end)

	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(unpack(C.panel))

	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 1, -1)
	b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cd:SetAllPoints(b.icon)
	if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(false) end

	local over = CreateFrame("Frame", nil, b)
	over:SetAllPoints()
	over:SetFrameLevel(b.cd:GetFrameLevel() + 2)
	b.hotkey = ns.Text(over, 10, "RIGHT")
	b.hotkey:SetPoint("TOPRIGHT", -2, -3)
	b.hotkey:Hide() -- keybind labels hidden
	b.count = ns.Text(over, 11, "RIGHT")
	b.count:SetPoint("BOTTOMRIGHT", -2, 2)

	ns.Border(b, { 0, 0, 0, 0.6 })

	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.15)

	b:SetScript("OnEnter", function(self)
		if hasAction(self.slot) then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetAction(self.slot)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnDragStart", function(self)
		dbg("dragstart slot", self.slot, "cursor", cursorDesc())
		if InCombatLockdown() or GetCursorInfo() then return end -- the click already picked it up
		if IsShiftKeyDown() or not GetCVarBool("lockActionBars") then pickUp(self.slot, "drag") end
	end)
	b:SetScript("OnReceiveDrag", function(self)
		dbg("receivedrag slot", self.slot, "cursor", cursorDesc())
		if InCombatLockdown() or not GetCursorInfo() then return end
		if pickedSlot == self.slot and GetTime() - pickedAt < 0.6 then
			dbg("ignored: release on the slot just picked from")
			return
		end
		place(self.slot, "drop")
	end)

	table.insert(buttons, b)
	return b
end

local function UpdateButton(b)
	local s = b.slot
	if not hasAction(s) then
		b.icon:Hide()
		b.count:SetText("")
		b.cd:SetCooldown(0, 0)
		ns.SetBorderColor(b, { 0, 0, 0, 0.6 })
		-- Empty slots fade to 15%, but show fully while you're placing a spell.
		local want = GetCursorInfo() and 1 or 0.15
		if b:GetAlpha() ~= want then b:SetAlpha(want) end
		return
	end
	if b:GetAlpha() ~= 1 then b:SetAlpha(1) end
	b.icon:SetTexture(actionTexture(s))
	b.icon:Show()

	ns.SetActionCooldown(b.cd, s)

	if stackable(s) then
		local n = actionCount(s)
		if not pcall(b.count.SetText, b.count, n) then b.count:SetText("") end
	else
		b.count:SetText("")
	end

	local usable, noMana = usableAction(s)
	usable, noMana = ns.clean(usable), ns.clean(noMana)
	if usable == nil then usable = true end
	local inRange = ns.clean(inRangeAction(s))
	if inRange == false or inRange == 0 then
		b.icon:SetVertexColor(0.85, 0.3, 0.3)
	elseif noMana then
		b.icon:SetVertexColor(0.4, 0.5, 1)
	elseif not usable then
		b.icon:SetVertexColor(0.4, 0.4, 0.4)
	else
		b.icon:SetVertexColor(1, 1, 1)
	end

	ns.SetBorderColor(b, ns.clean(currentAction(s)) and C.accent or { 0, 0, 0, 0.6 })
end

---------------------------------------------------------------------------
-- Key bindings: whatever keys you bound to Blizzard's bars now press ours.
---------------------------------------------------------------------------
local binder = CreateFrame("Frame")
local lastSig

local function Bind()
	if InCombatLockdown() then binder.pending = true return end
	local parts = {}
	for _, b in ipairs(buttons) do
		local k1, k2
		if b.fixedKey then k1 = b.fixedKey elseif not b.noKey then k1, k2 = GetBindingKey(b.bindCmd) end
		b.k1, b.k2 = k1, k2
		parts[#parts + 1] = tostring(k1) .. "," .. tostring(k2)
	end
	local sig = table.concat(parts, ";")
	if sig == lastSig then return end
	lastSig = sig
	ClearOverrideBindings(binder)
	for _, b in ipairs(buttons) do
		for _, k in ipairs({ b.k1, b.k2 }) do
			if k then SetOverrideBindingClick(binder, true, k, b:GetName(), "Keybind") end
		end
		b.hotkey:SetText(ShortKey(b.k1))
	end
end

binder:RegisterEvent("UPDATE_BINDINGS")
binder:RegisterEvent("PLAYER_REGEN_ENABLED")
binder:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_REGEN_ENABLED" and not self.pending then return end
	self.pending = nil
	if #buttons > 0 then Bind() end
end)

---------------------------------------------------------------------------
-- Make Blizzard's bars, micro menu and bag bar invisible and click-through.
---------------------------------------------------------------------------
local function Vanish(f)
	if not f or f.fuiVanished then return end
	f.fuiVanished = true
	f:SetAlpha(0)
	hooksecurefunc(f, "SetAlpha", function(self, a)
		if a and a > 0 then self:SetAlpha(0) end
	end)
end

local function NoMouse(f)
	if f and f.EnableMouse then pcall(f.EnableMouse, f, false) end
end

-- Blizzard's hidden bars raise themselves to the TOOLTIP layer and turn the
-- mouse on while you hold a spell (to be the drop target). That swallowed
-- every click/drop on our bars. Keep them click-through, always.
local function NeverMouse(f)
	if not f or f.fuiNeverMouse or not f.EnableMouse then return end
	f.fuiNeverMouse = true
	NoMouse(f)
	hooksecurefunc(f, "EnableMouse", function(self, on)
		if on and not InCombatLockdown() then self:EnableMouse(false) end
	end)
	if f.SetMouseClickEnabled then
		pcall(f.SetMouseClickEnabled, f, false)
		hooksecurefunc(f, "SetMouseClickEnabled", function(self, on)
			if on and not InCombatLockdown() then self:SetMouseClickEnabled(false) end
		end)
	end
end

local function HideBlizzard()
	for _, name in ipairs({
		"MainMenuBar", "MainActionBar", "MainMenuBarArtFrame",
		"MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
		"MultiBar5", "MultiBar6", "MultiBar7",
		"MicroMenuContainer", "MicroMenu", "MicroButtonAndBagsBar", "BagsBar",
		"StatusTrackingBarManager", "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer",
		"MainMenuExpBar", "ReputationWatchBar", "MainMenuBarMaxLevelBar",
		"StanceBar", "StanceBarFrame", "ShapeshiftBarFrame",
	}) do
		Vanish(_G[name])
		NeverMouse(_G[name])
	end
	-- Paladin auras on the stance bar: replaced by the aura picker.
	for i = 1, 10 do
		for _, prefix in ipairs({ "StanceButton", "ShapeshiftButton" }) do
			local b = _G[prefix .. i]
			Vanish(b); NoMouse(b)
		end
	end

	for _, prefix in ipairs({
		"ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
		"MultiBarRightButton", "MultiBarLeftButton",
	}) do
		for i = 1, 12 do NoMouse(_G[prefix .. i]) end
	end

	-- Micro menu + bags: invisible, no mouse. Key bindings (C, B, P, L...) still work.
	local micro = MICRO_BUTTONS or {
		"CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton", "AchievementMicroButton",
		"QuestLogMicroButton", "SocialsMicroButton", "GuildMicroButton", "LFGMicroButton",
		"CollectionsMicroButton", "EJMicroButton", "WorldMapMicroButton", "StoreMicroButton",
		"MainMenuMicroButton", "HelpMicroButton",
	}
	for _, name in ipairs(micro) do
		local m = _G[name]
		Vanish(m); NoMouse(m)
	end
	-- Catch any menu button the list above misses (names differ by client).
	for name, obj in pairs(_G) do
		if type(name) == "string" and name:find("MicroButton$") and type(obj) == "table"
			and obj.EnableMouse and not (obj.IsForbidden and obj:IsForbidden()) then
			Vanish(obj); NoMouse(obj)
		end
	end
	for _, holder in ipairs({ MicroMenu, MicroMenuContainer, MicroButtonAndBagsBar, MainMenuBar, MainMenuBarArtFrame }) do
		if holder and holder.GetChildren then
			NoMouse(holder)
			for _, c in ipairs({ holder:GetChildren() }) do
				local n = c.GetName and c:GetName()
				if n and n:find("MicroButton") then Vanish(c); NoMouse(c) end
			end
		end
	end
	for _, name in ipairs({ "BagBarExpandToggle" }) do
		local b = _G[name]
		Vanish(b); NoMouse(b)
	end
end

---------------------------------------------------------------------------
-- While something is on the cursor, slots don't cast (so a click places).
---------------------------------------------------------------------------
local cursorWatch = CreateFrame("Frame")
local arranging = false
local function syncArrangeMode()
	if InCombatLockdown() then return end
	local kind = GetCursorInfo()
	local holding = kind ~= nil
	-- Raise the bars over everything only for spells/macros; with an item on
	-- the cursor the bags must stay on top so you can drop it in a bag slot.
	local raise = holding and kind ~= "item"
	local state = holding and (raise and "raise" or "item") or false
	if state == arranging then return end
	arranging = state
	for _, b in ipairs(buttons) do b:SetAttribute("type", holding and "fuiarrange" or "action") end
	for _, bar in ipairs({ ForeverUIBarCenter, ForeverUIBarRight }) do
		bar:SetFrameStrata(raise and "TOOLTIP" or "HIGH")
		if raise then bar:SetFrameLevel(200) else bar:SetFrameLevel(20) end
	end
	dbg("arrange mode", tostring(holding))
end
for _, e in ipairs({ "CURSOR_CHANGED", "CURSOR_UPDATE", "ACTIONBAR_SLOT_CHANGED", "PLAYER_REGEN_ENABLED" }) do
	pcall(cursorWatch.RegisterEvent, cursorWatch, e)
end
cursorWatch:SetScript("OnEvent", syncArrangeMode)
ns.Throttle(cursorWatch, 0.1, syncArrangeMode)

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	-- 4 stacked bars in the middle, 6 wide
	local center = CreateFrame("Frame", "ForeverUIBarCenter", UIParent)
	center:SetSize(CENTER_WIDTH * SIZE + (CENTER_WIDTH - 1) * GAP, #CENTER * SIZE + (#CENTER - 1) * GAP)
	center:SetPoint(unpack(ns.layout.actionbar))
	center:SetFrameStrata("HIGH")
	center:SetFrameLevel(20)
	ns.centerRows = {}
	for r, def in ipairs(CENTER) do
		ns.centerRows[r] = {}
		for i = 1, CENTER_WIDTH do
			local b = MakeButton(center, "ForeverUIBar" .. r .. "Button" .. i, def.slots[i], SIZE, nil)
			b.fixedKey = def.keys[i] or nil
			ns.centerRows[r][i] = b
			b.noKey = not def.keys[i]
			b:SetPoint("BOTTOMLEFT", (i - 1) * (SIZE + GAP), (r - 1) * (SIZE + GAP))
		end
	end

	-- 2 columns on the right
	local right = CreateFrame("Frame", "ForeverUIBarRight", UIParent)
	right:SetSize(#RIGHT * RSIZE + (#RIGHT - 1) * GAP, 12 * RSIZE + 11 * GAP)
	right:SetPoint(unpack(ns.layout.rightbars))
	right:SetFrameStrata("HIGH")
	right:SetFrameLevel(20)
	for c, def in ipairs(RIGHT) do
		for i = 1, 12 do
			local b = MakeButton(right, "ForeverUIBarRight" .. c .. "Button" .. i, def.slot + i - 1, RSIZE, def.bind:format(i))
			b:SetPoint("TOPRIGHT", -(c - 1) * (RSIZE + GAP), -(i - 1) * (RSIZE + GAP))
		end
	end

	HideBlizzard()
	Bind()

	ns.Throttle(center, 0.15, function()
		for _, b in ipairs(buttons) do UpdateButton(b) end
	end)
end)


-- True when the cursor is over region r (frame or font string), with padding.
local function mouseIn(r, pad)
	local l, rt, t, b = r:GetLeft(), r:GetRight(), r:GetTop(), r:GetBottom()
	if not l then return false end
	local x, y = GetCursorPosition()
	local sc = r:GetEffectiveScale()
	x, y = x / sc, y / sc
	pad = pad or 0
	return x >= l - pad and x <= rt + pad and y >= b - pad and y <= t + pad
end

-- Show r only while the cursor is over area (defaults to r itself).
local function hoverReveal(r, pad, area)
	r:SetAlpha(0)
	ns.Throttle(CreateFrame("Frame"), 0.05, function()
		local want = mouseIn(area or r, pad) and 1 or 0
		if r:GetAlpha() ~= want then r:SetAlpha(want) end
	end)
end

-- Center bars (+ XP bar under them): out of combat they only show while you
-- hover that area (or hold a spell to drop on them). Always shown in combat.
table.insert(ns.inits, function()
	local center = ForeverUIBarCenter
	if not center then return end
	local function want(xp)
		if InCombatLockdown() or ns.clean(UnitAffectingCombat("player")) then return 1 end
		if GetCursorInfo() ~= nil then return 1 end
		if ns.MouseOverBags and ns.MouseOverBags() then return 0 end
		if mouseIn(center, 8) or (xp and xp:IsShown() and mouseIn(xp, 8)) then return 1 end
		return 0
	end
	local function apply()
		local xp = ForeverUIXP -- built by a later init
		local a = want(xp)
		if center:GetAlpha() ~= a then center:SetAlpha(a) end
		if xp and xp:GetAlpha() ~= a then xp:SetAlpha(a) end
	end
	apply()
	ns.Throttle(CreateFrame("Frame"), 0.05, apply)
	local ev = CreateFrame("Frame")
	ev:RegisterEvent("PLAYER_REGEN_DISABLED")
	ev:RegisterEvent("PLAYER_REGEN_ENABLED")
	ev:SetScript("OnEvent", apply)
end)

-- Right-side bars: hidden until you hover them (or hold a spell to drop on them).
table.insert(ns.inits, function()
	local right = ForeverUIBarRight
	if not right then return end
	right:SetAlpha(0)
	ns.Throttle(CreateFrame("Frame"), 0.05, function()
		local want = (mouseIn(right, 8) or GetCursorInfo() ~= nil) and 1 or 0
		if right:GetAlpha() ~= want then right:SetAlpha(want) end
	end)
end)

---------------------------------------------------------------------------
-- Info line, bottom right
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local info = ns.Text(UIParent, 12, "RIGHT")
	info:SetPoint(unpack(ns.layout.info))
	info:SetTextColor(unpack(C.muted))
	hoverReveal(info, 10)
	ns.Throttle(CreateFrame("Frame"), 1, function()
		local free, total = ns.FreeBagSlots()
		local money = GetMoney()
		local g, s = math.floor(money / 10000), math.floor((money % 10000) / 100)
		local _, _, home, world = GetNetStats()
		info:SetText(string.format("Bags %d/%d   |cffE8C55A%dg %ds|r   %d ms   %d fps",
			total - free, total, g, s, math.max(home or 0, world or 0), math.floor(GetFramerate())))
	end)
end)

---------------------------------------------------------------------------
-- XP bar along the bottom edge
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local holder = CreateFrame("Frame", "ForeverUIXP", UIParent)
	local center = ForeverUIBarCenter
	if center then
		-- Same width as the center action bars, just beneath them.
		holder:SetPoint("TOPLEFT", center, "BOTTOMLEFT", 0, -4)
		holder:SetPoint("TOPRIGHT", center, "BOTTOMRIGHT", 0, -4)
	else
		holder:SetPoint("BOTTOMLEFT")
		holder:SetPoint("BOTTOMRIGHT")
	end
	holder:SetHeight(10)
	local bg = holder:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.06, 0.08, 1)

	local rested = CreateFrame("StatusBar", nil, holder)
	rested:SetAllPoints()
	rested:SetStatusBarTexture(ns.flat)
	rested:SetStatusBarColor(C.rested[1], C.rested[2], C.rested[3], 0.4)

	local f = CreateFrame("StatusBar", nil, holder)
	f:SetAllPoints()
	f:SetFrameLevel(rested:GetFrameLevel() + 1)
	f:SetStatusBarTexture(ns.flat)
	f:SetStatusBarColor(unpack(C.xp))

	local txt = ns.Text(f, 10, "CENTER")
	txt:SetPoint("CENTER")
	hoverReveal(txt, 6, holder)  -- bar always visible; numbers on hover

	ns.Throttle(holder, 0.5, function()
		local maxLvl = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
		if UnitLevel("player") >= maxLvl then holder:Hide(); return end
		local cur, max = ns.clean(UnitXP("player")), ns.clean(UnitXPMax("player"))
		if not cur or not max then return end
		local rest = ns.clean(GetXPExhaustion()) or 0
		f:SetMinMaxValues(0, max)
		f:SetValue(cur)
		rested:SetMinMaxValues(0, max)
		rested:SetValue(math.min(cur + rest, max))
		local pct = max > 0 and math.floor(cur / max * 100) or 0
		local rpct = max > 0 and math.floor(rest / max * 100) or 0
		txt:SetText("XP " .. pct .. "%" .. (rpct > 0 and ("  ·  Rested " .. rpct .. "%") or ""))
	end)
end)

---------------------------------------------------------------------------
-- Micro-menu reminder popups ("unopened item in your collection" etc.)
-- point at buttons we've hidden, so suppress them.
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local function kill(f)
		if not f or f.fuiMuted then return end
		f.fuiMuted = true
		f:Hide()
		f:HookScript("OnShow", function(self) self:Hide() end)
	end

	for name, obj in pairs(_G) do
		if type(name) == "string" and name:find("MicroButtonAlert$") and type(obj) == "table" and obj.Hide then
			kill(obj)
		end
	end

	local function isMicro(region)
		local n = region and region.GetName and region:GetName()
		return n and (n:find("MicroButton") or n:find("MicroMenu") or n:find("BagsBar") or n:find("Backpack")) and true or false
	end

	-- Blizzard shows these as HelpTips anchored to a micro button.
	local function sweep()
		if not (HelpTip and HelpTip.framePool and HelpTip.framePool.EnumerateActive) then return end
		local doomed = {}
		for tip in HelpTip.framePool:EnumerateActive() do
			if isMicro(tip.relativeRegion) or isMicro(tip.owner) or isMicro(tip:GetParent()) then
				doomed[#doomed + 1] = tip
			end
		end
		for _, tip in ipairs(doomed) do
			local text = tip.info and tip.info.text
			if not (text and pcall(HelpTip.Hide, HelpTip, tip.owner or UIParent, text)) then tip:Hide() end
			if tip:IsShown() then tip:Hide() end
		end
	end

	if MainMenuMicroButton_ShowAlert then
		hooksecurefunc("MainMenuMicroButton_ShowAlert", function() sweep() end)
	end
	if HelpTip and HelpTip.Show then
		hooksecurefunc(HelpTip, "Show", function() sweep() end)
	end
	sweep()
	ns.Throttle(CreateFrame("Frame"), 1, sweep)
end)

---------------------------------------------------------------------------
-- Bags: your bag key opens ALL bags, and while they're open a bag bar shows
-- at the bottom right so you can swap bags.
---------------------------------------------------------------------------
local BAG_SLOTS = {
	"MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot",
	"CharacterBag2Slot", "CharacterBag3Slot", "CharacterReagentBag0Slot", "KeyRingButton",
}

table.insert(ns.inits, function()
	local bar = CreateFrame("Frame", "ForeverUIBagBar", UIParent)
	bar:SetPoint(unpack(ns.layout.bagbar))
	bar:SetFrameStrata("HIGH")
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", -6, 6)
	bg:SetPoint("BOTTOMRIGHT", 6, -6)
	bg:SetColorTexture(0.05, 0.06, 0.08, 0.9)
	ns.Border(bar)
	bar:Hide()

	local SZ, GP = 36, 6
	local slots = {}
	for _, name in ipairs(BAG_SLOTS) do
		local b = _G[name]
		if b then slots[#slots + 1] = b end
	end
	bar:SetSize(math.max(1, #slots * SZ + (#slots - 1) * GP), SZ)

	local function place()
		for i = #slots, 1, -1 do
			local b = slots[i]
			if b:GetParent() ~= bar then b:SetParent(bar) end
			b:SetScale(1)
			b:ClearAllPoints()
			-- Backpack on the right, bags to its left (Blizzard order).
			b:SetPoint("RIGHT", bar, "RIGHT", -(i - 1) * (SZ + GP), 0)
			b:SetSize(SZ, SZ)
			b:SetAlpha(1)
			if b.EnableMouse then b:EnableMouse(true) end
			b:Show()
		end
	end
	place()

	-- Show the bar whenever any bag is open.
	local function anyBagOpen()
		if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() then return true end
		for i = 1, (NUM_CONTAINER_FRAMES or 13) do
			local cf = _G["ContainerFrame" .. i]
			if cf and cf:IsShown() then return true end
		end
		return false
	end
	-- Line the open bag windows' right edge up with the bag bar's.
	local function alignBags()
		if InCombatLockdown() or not bar:IsShown() then return end
		local target = bar:GetRight()
		if not target then return end
		target = target + 6
		local frames, maxRight = {}, nil
		local function visibleRight(cf)
			-- The frame has transparent padding; its close button marks the art's edge.
			local cb = cf.CloseButton or (cf:GetName() and _G[cf:GetName() .. "CloseButton"])
			local r = cb and cb:IsShown() and cb:GetRight()
			if r then return r * cb:GetEffectiveScale() / UIParent:GetEffectiveScale() + 3 end
			return cf:GetRight() * cf:GetEffectiveScale() / UIParent:GetEffectiveScale()
		end
		local function consider(cf)
			if cf and cf:IsShown() and cf:GetRight() then
				frames[#frames + 1] = cf
				local r = visibleRight(cf)
				if not maxRight or r > maxRight then maxRight = r end
			end
		end
		consider(ContainerFrameCombinedBags)
		for i = 1, (NUM_CONTAINER_FRAMES or 13) do consider(_G["ContainerFrame" .. i]) end
		if not maxRight then return end
		local delta = target - maxRight
		if math.abs(delta) < 0.5 then return end
		local isBag = {}
		for _, cf in ipairs(frames) do isBag[cf] = true end
		for _, cf in ipairs(frames) do
			for p = 1, cf:GetNumPoints() do
				local point, rel, relPoint, x, y = cf:GetPoint(p)
				if type(rel) == "string" then rel = _G[rel] end
				-- Shift only frames anchored to something other than another bag
				-- (the column heads); the rest follow them.
				if not isBag[rel] then
					local sc = cf:GetEffectiveScale() / UIParent:GetEffectiveScale()
					cf:SetPoint(point, rel or UIParent, relPoint, (x or 0) + delta / sc, y or 0)
				end
			end
		end
	end

	-- Bags draw in front of the action bars (which sit at HIGH strata).
	local function raiseBags()
		local function raise(cf)
			if cf and cf:IsShown() then
				-- DIALOG is above our bars (HIGH). Strata carries to every item
				-- button inside; a higher frame level alone did not.
				if cf:GetFrameStrata() ~= "DIALOG" then cf:SetFrameStrata("DIALOG") end
			end
		end
		raise(ContainerFrameCombinedBags)
		for i = 1, (NUM_CONTAINER_FRAMES or 13) do raise(_G["ContainerFrame" .. i]) end
	end

	ns.MouseOverBags = function()
		local function over(cf) return cf and cf:IsShown() and cf:IsMouseOver() end
		if over(ContainerFrameCombinedBags) then return true end
		for i = 1, (NUM_CONTAINER_FRAMES or 13) do if over(_G["ContainerFrame" .. i]) then return true end end
		return false
	end

	local function sync()
		local open = anyBagOpen()
		if open then raiseBags() end
		if open and not bar:IsShown() then
			place()
			bar:Show()
		elseif not open and bar:IsShown() then
			bar:Hide()
		end
		if open then alignBags() end
	end

	-- Align in the same frame Blizzard positions the bags, so they never
	-- appear in the old spot first. The timer below is only a safety net.
	if UpdateContainerFrameAnchors then hooksecurefunc("UpdateContainerFrameAnchors", sync) end
	local function hookShow(cf)
		if cf and not cf.fuiAlignHook then
			cf.fuiAlignHook = true
			cf:HookScript("OnShow", sync)
		end
	end
	hookShow(ContainerFrameCombinedBags)
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do hookShow(_G["ContainerFrame" .. i]) end
	ns.Throttle(CreateFrame("Frame"), 0.1, sync)

	-- Your bag keys (Open All Bags / Toggle Backpack) now toggle all bags.
	-- Bound straight to Blizzard's own OPENALLBAGS command (not a click on
	-- our button): bags opened from addon code taint them, and then using an
	-- item from your bags is blocked (ADDON_ACTION_FORBIDDEN UseContainerItem).
	local owner = CreateFrame("Frame")
	local last
	local function bind()
		if InCombatLockdown() then return end
		local keys = {}
		for _, cmd in ipairs({ "OPENALLBAGS", "TOGGLEBACKPACK" }) do
			for _, k in ipairs({ GetBindingKey(cmd) }) do keys[#keys + 1] = k end
		end
		local sig = table.concat(keys, ",")
		if sig == last then return end
		last = sig
		ClearOverrideBindings(owner)
		for _, k in ipairs(keys) do SetOverrideBinding(owner, false, k, "OPENALLBAGS") end
	end
	bind()
	owner:RegisterEvent("UPDATE_BINDINGS")
	owner:RegisterEvent("PLAYER_REGEN_ENABLED")
	owner:SetScript("OnEvent", bind)
end)

