-- ForeverUI: square minimap with zone name and clock above it

local _, ns = ...

-- Iterate a frame's regions/children, skipping forbidden (protected) frames.
local function safeList(frame, method)
	if not frame or (frame.IsForbidden and frame:IsForbidden()) then return {} end
	local ok, t = pcall(function() return { frame[method](frame) } end)
	return ok and t or {}
end
local C = ns.colors

-- Tells other addons (minimap icon libraries) the map is square.
function GetMinimapShape() return "SQUARE" end

table.insert(ns.inits, function()
	local SIZE = 220

	Minimap:SetMaskTexture(ns.flat)
	Minimap:SetSize(SIZE, SIZE)
	Minimap:ClearAllPoints()
	Minimap:SetPoint(unpack(ns.layout.minimap))
	ns.Border(Minimap)

	local bg = Minimap:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg:SetPoint("TOPLEFT", -1, 1)
	bg:SetPoint("BOTTOMRIGHT", 1, -1)
	bg:SetColorTexture(unpack(C.panel))

	for _, name in ipairs({
		"MinimapBorder", "MinimapBorderTop", "MinimapZoomIn", "MinimapZoomOut",
		"MiniMapWorldMapButton", "MinimapZoneTextButton", "MinimapToggleButton",
		"TimeManagerClockButton", "GameTimeFrame", "MinimapCompassTexture",
	}) do
		local f = _G[name]
		if f then
			if f.UnregisterAllEvents then
				ns.Kill(f)
			else
				f:Hide()
			end
		end
	end

	-- Scroll to zoom
	Minimap:EnableMouseWheel(true)
	Minimap:SetScript("OnMouseWheel", function(self, delta)
		local z = self:GetZoom()
		if delta > 0 and z < self:GetZoomLevels() - 1 then
			self:SetZoom(z + 1)
		elseif delta < 0 and z > 0 then
			self:SetZoom(z - 1)
		end
	end)

	local zone = ns.Text(Minimap, 13)
	zone:SetPoint("BOTTOMLEFT", Minimap, "TOPLEFT", 0, 8)
	zone:SetWidth(SIZE - 50)
	zone:SetWordWrap(false)
	local clock = ns.Text(Minimap, 12, "RIGHT")
	clock:SetPoint("BOTTOMRIGHT", Minimap, "TOPRIGHT", 0, 8)
	clock:SetTextColor(unpack(C.muted))

	local coords = ns.Text(Minimap, 11)
	coords:SetPoint("BOTTOMLEFT", 6, 6)
	coords:SetTextColor(unpack(C.muted))

	-- Hide Blizzard's zone-name bar (we show the zone above the map) and
	-- put the tracking magnifier inline, left of our zone name.
	local mc = MinimapCluster
	for _, f in ipairs({ mc and mc.BorderTop, mc and mc.ZoneTextButton, _G.MinimapZoneTextButton, _G.MinimapBorderTop }) do
		if f then
			f:SetAlpha(0)
			if f.EnableMouse then f:EnableMouse(false) end
		end
	end
	local tracking = (mc and mc.Tracking) or _G.MiniMapTracking or _G.MiniMapTrackingFrame
	local function placeTracking()
		if not tracking or InCombatLockdown() then return end
		-- The visible box is the button's 17px Background, flush with its frame's
		-- left edge (the magnifier glyph overhangs it), so x = 0 lines the box up.
		tracking:ClearAllPoints()
		tracking:SetPoint("BOTTOMLEFT", Minimap, "TOPLEFT", 0, 6)
		zone:ClearAllPoints()
		zone:SetPoint("LEFT", tracking, "RIGHT", 4, 0)
	end
	placeTracking()
	if C_Timer then C_Timer.After(1, placeTracking) end

	-- Anything else Blizzard draws around the minimap (zone box, borders):
	-- hide it, keeping only the map, the magnifier and the mail/indicator icons.
	local function stripCluster()
		if not mc or InCombatLockdown() then return end
		if tracking and tracking:GetParent() ~= mc and tracking:GetParent() ~= Minimap then tracking:SetParent(mc) end
		local keep = { Minimap, tracking, mc.IndicatorFrame, mc.InstanceDifficulty, _G.MiniMapMailFrame, _G.MiniMapInstanceDifficulty }
		local function needed(c)
			for _, k in pairs(keep) do
				local p = k
				while p do
					if p == c then return true end
					p = p:GetParent()
				end
			end
			return false
		end
		for _, c in ipairs({ mc:GetChildren() }) do
			if not needed(c) then
				c:SetAlpha(0)
				if c.EnableMouse then pcall(c.EnableMouse, c, false) end
			end
		end
		for _, r in ipairs({ mc:GetRegions() }) do r:SetAlpha(0) end
	end
	stripCluster()
	if C_Timer then C_Timer.After(1, stripCluster) end

	-- The day/night sun button sits inside MinimapContainer as an unnamed
	-- ~42px frame; hide any small unnamed child there (not the map itself).
	local function hideSun()
		local mcont = mc and mc.MinimapContainer
		if not mcont then return end
		for _, c in ipairs(safeList(mcont, "GetChildren")) do
			if c ~= Minimap and not c:GetName() and (c:GetWidth() or 0) < 60 and not c.fuiMuted then
				c.fuiMuted = true
				c:SetAlpha(0)
				if c.EnableMouse then pcall(c.EnableMouse, c, false) end
				hooksecurefunc(c, "SetAlpha", function(self, a) if a and a > 0 then self:SetAlpha(0) end end)
			end
		end
	end
	hideSun()
	if C_Timer then C_Timer.After(1, hideSun); C_Timer.After(5, hideSun) end

	-- Hide the game's own decimal coordinate readout (ours is on the map).
	local hiddenCoords
	local function sweep(frame, depth)
		if hiddenCoords or depth > 3 or not frame then return end
		for _, r in ipairs(safeList(frame, "GetRegions")) do
			if r ~= coords and r.GetObjectType and r:GetObjectType() == "FontString" then
				local _, t = pcall(r.GetText, r)
				if type(t) == "string" and not ns.IsSecret(t) and t:match("^%s*%d+%.%d+,%s*%d+%.%d+%s*$") then
					local p = r:GetParent()
					local target = (p and p ~= Minimap and p ~= MinimapCluster and p ~= UIParent) and p or r
					target:SetAlpha(0)
					hooksecurefunc(target, "SetAlpha", function(self, a) if a and a > 0 then self:SetAlpha(0) end end)
					hiddenCoords = target
					return
				end
			end
		end
		for _, c in ipairs(safeList(frame, "GetChildren")) do sweep(c, depth + 1) end
	end
	if C_Timer then
		for _, t in ipairs({ 0.5, 2, 5, 10 }) do
			C_Timer.After(t, function() sweep(MinimapCluster, 0); sweep(UIParent, 0) end)
		end
	end

	-- Right-side bars hang below the minimap with a small gap.
	local function fitRightBars()
		local rb = ForeverUIBarRight
		if not rb or InCombatLockdown() then return end
		local mb, top = Minimap:GetBottom(), UIParent:GetTop()
		if not mb or not top then return end
		mb = mb * Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
		rb:ClearAllPoints()
		rb:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -6, (mb - top) - 24)
	end
	fitRightBars()
	if C_Timer then C_Timer.After(1, fitRightBars) end

	ns.Throttle(CreateFrame("Frame"), 0.5, function()
		zone:SetText(GetMinimapZoneText())
		clock:SetText(date("%H:%M"))
		local x, y
		if C_Map and C_Map.GetBestMapForUnit then
			local map = C_Map.GetBestMapForUnit("player")
			local pos = map and C_Map.GetPlayerMapPosition(map, "player")
			if pos then x, y = pos:GetXY() end
		end
		coords:SetText(x and string.format("%d, %d", x * 100, y * 100) or "")
	end)
end)


---------------------------------------------------------------------------
-- Buffs: hidden until you hover where they are.
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local bf = BuffFrame
	if not bf then return end
	ns.Throttle(CreateFrame("Frame"), 0.1, function()
		local over = false
		local l, r, t, b = bf:GetLeft(), bf:GetRight(), bf:GetTop(), bf:GetBottom()
		if l then
			local x, y = GetCursorPosition()
			local sc = bf:GetEffectiveScale()
			x, y = x / sc, y / sc
			over = x >= l - 12 and x <= r + 12 and y >= b - 12 and y <= t + 12
		end
		local want = over and 1 or 0
		if bf:GetAlpha() ~= want then bf:SetAlpha(want) end
	end)
end)

---------------------------------------------------------------------------
-- Chat: right edge never goes past the action bars or the player frame.
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local chat = ChatFrame1
	if not chat then return end

	-- Hide the button column beside chat; anchor chat to the left edge.
	for _, name in ipairs({
		"ChatFrame1ButtonFrame", "ChatFrameMenuButton", "ChatFrameChannelButton",
		"ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton",
		"QuickJoinToastButton", "FriendsMicroButton", "ChatFrame1ButtonFrameUpButton",
		"ChatFrame1ButtonFrameDownButton", "ChatFrame1ButtonFrameBottomButton", "SocialsMicroButton",
	}) do
		local f = _G[name]
		if f and not f.fuiMuted then
			f.fuiMuted = true
			f:Hide()
			f:HookScript("OnShow", function(self) self:Hide() end)
		end
	end

	-- Pin chat to the bottom-left corner (leaving room for the input box
	-- and XP bar) and keep its top where it was, so it grows downward.
	local BOTTOM = 44
	local chatTop
	-- Hide all chat tabs; always show the General window.
	for i = 1, (NUM_CHAT_WINDOWS or 10) do
		local tab = _G["ChatFrame" .. i .. "Tab"]
		if tab and not tab.fuiHidden then
			tab.fuiHidden = true
			tab:SetAlpha(0)
			tab:EnableMouse(false)
			hooksecurefunc(tab, "SetAlpha", function(self, a) if a and a > 0 then self:SetAlpha(0) end end)
		end
	end

	local function anchor()
		local top, bottom, left = chat:GetTop(), chat:GetBottom(), chat:GetLeft()
		if not top then return end
		chatTop = chatTop or top
		if math.abs(bottom - BOTTOM) > 1 or left > 7 then
			chat:ClearAllPoints()
			chat:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 6, BOTTOM)
			chat:SetHeight(chatTop - BOTTOM)
		end
	end

	local function cap()
		anchor()
		local left = chat:GetLeft()
		if not left then return end
		local limit
		for _, f in ipairs({ ForeverUIBarCenter, ForeverUIPlayer }) do
			local l = f and f:GetLeft()
			if l and (not limit or l < limit) then limit = l end
		end
		if not limit then return end
		local maxW = limit - left - 16
		if maxW > 150 and math.abs(chat:GetWidth() - maxW) > 1 then
			chat:SetWidth(maxW)
		end
	end

	cap()
	if C_Timer then C_Timer.After(2, cap) end
	local ev = CreateFrame("Frame")
	ev:RegisterEvent("PLAYER_ENTERING_WORLD")
	ev:RegisterEvent("UPDATE_CHAT_WINDOWS")
	ev:RegisterEvent("DISPLAY_SIZE_CHANGED")
	ev:RegisterEvent("UI_SCALE_CHANGED")
	ev:SetScript("OnEvent", function()
		if C_Timer then C_Timer.After(0.5, cap) else cap() end
	end)
	hooksecurefunc(chat, "SetWidth", function(self, w)
		if self.fuiCapping then return end
		self.fuiCapping = true
		cap()
		self.fuiCapping = nil
	end)
end)

---------------------------------------------------------------------------
-- Shift+L toggles the quest / objective tracker.
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local tracker = ObjectiveTrackerFrame or WatchFrame or QuestWatchFrame
	if not tracker then return end
	local hidden = true -- starts hidden after every reload; Shift+L shows it

	-- Hide the "All Objectives" / "Quests" header bars; keep just the quest list.
	local headers = {}
	local function vanish(f)
		if not f or f.fuiVanished or not f.SetAlpha then return end
		f.fuiVanished = true
		headers[#headers + 1] = f
		f:SetAlpha(0)
		if f.EnableMouse then pcall(f.EnableMouse, f, false) end
		hooksecurefunc(f, "SetAlpha", function(self, a) if a and a > 0 then self:SetAlpha(0) end end)
	end
	local function hideHeaders(frame, depth)
		if not frame or depth > 3 then return end
		for k, v in pairs(frame) do
			if (k == "Header" or k == "HeaderMenu") and type(v) == "table" then vanish(v) end
		end
		if frame.GetChildren then
			for _, c in ipairs(safeList(frame, "GetChildren")) do hideHeaders(c, depth + 1) end
		end
	end
	hideHeaders(tracker, 0)

	ns.Throttle(CreateFrame("Frame"), 2, function() hideHeaders(tracker, 0) end)

	-- IMPORTANT: never call Hide/Show/SetPoint/Update on the tracker from
	-- addon code. That runs Blizzard's tracker layout "tainted", and the next
	-- quest update in combat then gets Blizzard's own action-bar layout
	-- blocked (ADDON_ACTION_BLOCKED MainActionBar:SetPointBase ...).
	-- Hidden = invisible + click-through. Position it with Edit Mode.
	hooksecurefunc(tracker, "SetAlpha", function(self, a)
		if hidden and a and a > 0 then self:SetAlpha(0) end
	end)
	local muted = {}
	local function apply()
		tracker:SetAlpha(hidden and 0 or 1)
		ns.MouseTree(tracker, not hidden, muted)
	end
	apply()
	ns.Throttle(CreateFrame("Frame"), 0.5, function()
		if hidden then ns.MouseTree(tracker, false, muted) end -- new quest lines
	end)
	local btn = CreateFrame("Button", "ForeverUIQuestToggle", UIParent)
	btn:SetScript("OnClick", function()
		hidden = not hidden
		apply()
	end)
	local owner = CreateFrame("Frame")
	local function bind()
		if InCombatLockdown() then return end
		ClearOverrideBindings(owner)
		SetOverrideBindingClick(owner, true, "SHIFT-L", "ForeverUIQuestToggle")
	end
	bind()
	owner:RegisterEvent("PLAYER_REGEN_ENABLED")
	owner:SetScript("OnEvent", bind)
end)

---------------------------------------------------------------------------
-- Chat: drop the "[2. Trade - English 42]" channel tag; tell channels apart
-- by color instead (Trade keeps its color, General gets a yellower tint).
---------------------------------------------------------------------------
local GENERAL_COLOR = { 1.0, 0.9, 0.62 }

table.insert(ns.inits, function()
	local function hook(cf)
		if not cf or cf.fuiChannelHook then return end
		cf.fuiChannelHook = true
		local orig = cf.AddMessage
		cf.AddMessage = function(self, text, r, g, b, ...)
			if type(text) == "string" and not ns.IsSecret(text) then
				local label = text:match("^|Hchannel:[^|]+|h%[([^%]]*)%]|h")
				if label then
					text = text:gsub("^|Hchannel:[^|]+|h%[[^%]]*%]|h%s?", "", 1)
					if label:find("^%d+%.%s*General") then
						r, g, b = GENERAL_COLOR[1], GENERAL_COLOR[2], GENERAL_COLOR[3]
					end
				end
			end
			return orig(self, text, r, g, b, ...)
		end
	end
	for i = 1, (NUM_CHAT_WINDOWS or 10) do hook(_G["ChatFrame" .. i]) end
end)

---------------------------------------------------------------------------
-- Chat input box: invisible until you press Enter to type.
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	for i = 1, (NUM_CHAT_WINDOWS or 10) do
		local eb = _G["ChatFrame" .. i .. "EditBox"]
		if eb and not eb.fuiHidden then
			eb.fuiHidden = true
			local function sync() eb:SetAlpha(eb:HasFocus() and 1 or 0) end
			eb:HookScript("OnEditFocusGained", sync)
			eb:HookScript("OnEditFocusLost", sync)
			eb:HookScript("OnShow", sync)
			-- Blizzard re-fades the box after you send a message; keep it hidden.
			hooksecurefunc(eb, "SetAlpha", function(self, a)
				if a and a > 0 and not self:HasFocus() then self:SetAlpha(0) end
			end)
			ns.Throttle(CreateFrame("Frame"), 0.2, function()
				local want = eb:HasFocus() and 1 or 0
				if eb:GetAlpha() ~= want then eb:SetAlpha(want) end
			end)
			sync()
		end
	end
end)

---------------------------------------------------------------------------
-- Damage meter: its whole title row ("Damage Done" + C / gear / minimize)
-- only shows while you hover over that row.
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local row, zoneTop, zoneBottom, zoneLeft, zoneRight, meterWin
	local meterHidden = true -- starts hidden after every reload; Shift+V shows it

	local function collect(win, title)
		-- Take over the window first: this needs no positions.
		meterWin = win
		ns.meterTitle = title
		if not win.fuiMeterHooked then
			win.fuiMeterHooked = true
			hooksecurefunc(win, "SetAlpha", function(self, a)
				if meterHidden and a and a > 0 then self:SetAlpha(0) end
			end)
		end
		if meterHidden then
			win:SetAlpha(0)
			if not InCombatLockdown() and win.EnableMouse then pcall(win.EnableMouse, win, false) end
		end
		-- Positions can be hidden from addons in combat: bail and retry later.
		local tTop, tBottom = ns.clean(title:GetTop()), ns.clean(title:GetBottom())
		if not tTop or not tBottom then return end
		local mid = (tTop + tBottom) / 2
		local items = {}
		-- Header band: from the window's top edge down to a bit below the title
		-- (catches the title, its buttons and the gold divider line under it).
		local bandTop = (ns.clean(win:GetTop()) or tTop) + 2
		local bandBottom = tBottom - 12
		local function consider(r)
			if r == win then return end
			local t, b = ns.clean(r:GetTop()), ns.clean(r:GetBottom())
			if not (t and b) or t - b >= 45 then return end
			local overlapsTitle = b <= mid + 4 and t >= mid - 4
			local center = (t + b) / 2
			local inBand = center <= bandTop and center >= bandBottom
			if overlapsTitle or inBand then items[#items + 1] = r end
		end
		for _, r in ipairs(safeList(win, "GetRegions")) do consider(r) end
		for _, c in ipairs(safeList(win, "GetChildren")) do
			consider(c)
			-- one level deeper (header container children)
			local ct, cb = ns.clean(c:GetTop()), ns.clean(c:GetBottom())
			if ct and cb and ct - cb >= 45 then
				-- Inner window (e.g. DamageMeterSessionWindow1): its header-bar
				-- texture and buttons live here.
				for _, rr in ipairs(safeList(c, "GetRegions")) do consider(rr) end
				for _, cc in ipairs(safeList(c, "GetChildren")) do consider(cc) end
			end
		end
		local wl, wr = ns.clean(win:GetLeft()), ns.clean(win:GetRight())
		if not wl or not wr then return end
		row = items
		zoneLeft, zoneRight = wl, wr
		zoneTop, zoneBottom = tTop + 6, tBottom - 12
	end

	local function find(frame, depth)
		if row or not frame or depth > 5 then return end
		for _, r in ipairs(safeList(frame, "GetRegions")) do
			if r.GetObjectType and r:GetObjectType() == "FontString" then
				local _, t = pcall(r.GetText, r)
				if type(t) == "string" and not ns.IsSecret(t) and (t == "Damage Done" or t == "Healing Done") then
					-- The meter window: highest ancestor under UIParent.
					local win = r:GetParent()
					while win:GetParent() and win:GetParent() ~= UIParent do win = win:GetParent() end
					collect(win, r)
					return
				end
			end
		end
		for _, c in ipairs(safeList(frame, "GetChildren")) do find(c, depth + 1) end
	end

	ns.ToggleMeter = function()
		if not meterWin then return end
		meterHidden = not meterHidden
		meterWin:SetAlpha(meterHidden and 0 or 1)
		if not InCombatLockdown() and meterWin.EnableMouse then
			pcall(meterWin.EnableMouse, meterWin, not meterHidden)
		end
	end

	local tries = 0
	ns.Throttle(CreateFrame("Frame"), 0.05, function()
		if not row then
			tries = tries + 1
			if tries % 40 == 1 then find(UIParent, 0) end
			return
		end
		local x, y = GetCursorPosition()
		local sc = UIParent:GetEffectiveScale()
		x, y = x / sc, y / sc
		local over = not meterHidden and zoneLeft and x >= zoneLeft and x <= zoneRight and y >= zoneBottom and y <= zoneTop
		local want = over and 1 or 0
		for _, r in ipairs(row) do
			if r:GetAlpha() ~= want then r:SetAlpha(want) end
		end
	end)
end)

-- Shift+V shows / hides the damage meter.
table.insert(ns.inits, function()
	local btn = CreateFrame("Button", "ForeverUIMeterToggle", UIParent)
	btn:SetScript("OnClick", function()
		if ns.ToggleMeter then ns.ToggleMeter() end
	end)
	local owner = CreateFrame("Frame")
	local function bind()
		if InCombatLockdown() then return end
		ClearOverrideBindings(owner)
		SetOverrideBindingClick(owner, true, "SHIFT-V", "ForeverUIMeterToggle")
	end
	bind()
	owner:RegisterEvent("PLAYER_REGEN_ENABLED")
	owner:SetScript("OnEvent", bind)
end)

---------------------------------------------------------------------------
-- Whispers stay in the General window. Blizzard's "new tab" whisper mode
-- popped open a tab you couldn't leave (the General tab is hidden).
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	if SetCVar then
		pcall(SetCVar, "whisperMode", "inline")
		pcall(SetCVar, "bnWhisperMode", "inline")
	end
	-- (No FCF_* calls here: they taint Blizzard's chat globals.)
end)

---------------------------------------------------------------------------
-- Shift+C toggles the chat window. While hidden, pressing Enter still opens
-- the input box and shows chat until you finish typing.
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local chat, eb = ChatFrame1, ChatFrame1EditBox
	if not chat then return end
	local hidden, typing = false, false
	local function apply()
		local show = not hidden or typing
		if (chat:GetAlpha() > 0) ~= show then chat:SetAlpha(show and 1 or 0) end
		chat:EnableMouse(show)
		if chat.EnableMouseWheel then chat:EnableMouseWheel(show) end
	end
	hooksecurefunc(chat, "SetAlpha", function(self, a)
		local show = not hidden or typing
		if not show and a and a > 0 then self:SetAlpha(0) end
	end)
	if eb then
		eb:HookScript("OnEditFocusGained", function() typing = true; apply() end)
		eb:HookScript("OnEditFocusLost", function() typing = false; apply() end)
	end
	local btn = CreateFrame("Button", "ForeverUIChatToggle", UIParent)
	btn:SetScript("OnClick", function() hidden = not hidden; apply() end)
	local owner = CreateFrame("Frame")
	local function bind()
		if InCombatLockdown() then return end
		ClearOverrideBindings(owner)
		SetOverrideBindingClick(owner, true, "SHIFT-C", "ForeverUIChatToggle")
	end
	bind()
	owner:RegisterEvent("PLAYER_REGEN_ENABLED")
	owner:SetScript("OnEvent", bind)
end)

---------------------------------------------------------------------------
-- Shift+N toggles the minimap corner: map, zone name, magnifier, clock.
-- Alpha + click-through only (Hide/Show on Blizzard's managed frames taints
-- their layout code; see the quest tracker note).
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	local hidden = false
	local muted = {}
	local function apply()
		for _, f in ipairs({ MinimapCluster, Minimap }) do
			if f then f:SetAlpha(hidden and 0 or 1) end
		end
		if MinimapCluster then ns.MouseTree(MinimapCluster, not hidden, muted) end
		if Minimap then ns.MouseTree(Minimap, not hidden, muted) end
		-- The player arrow and map blips are drawn by the game engine and ignore
		-- alpha, so also park the map itself off screen while hidden.
		if Minimap and not (Minimap:IsProtected() and InCombatLockdown()) then
			Minimap:ClearAllPoints()
			if hidden then
				Minimap:SetPoint("BOTTOMLEFT", UIParent, "TOPRIGHT", 2000, 2000)
			else
				Minimap:SetPoint(unpack(ns.layout.minimap))
			end
		end
	end
	local btn = CreateFrame("Button", "ForeverUIMapToggle", UIParent)
	btn:SetScript("OnClick", function() hidden = not hidden; apply() end)
	local owner = CreateFrame("Frame")
	local function bind()
		if InCombatLockdown() then return end
		ClearOverrideBindings(owner)
		SetOverrideBindingClick(owner, true, "SHIFT-N", "ForeverUIMapToggle")
	end
	bind()
	owner:RegisterEvent("PLAYER_REGEN_ENABLED")
	owner:SetScript("OnEvent", bind)
end)

---------------------------------------------------------------------------
-- Hide the "World refresh in N Minutes" banner (ShardTransferImminentFrame).
---------------------------------------------------------------------------
table.insert(ns.inits, function()
	-- It fades itself in with an animation (which ignores SetAlpha), so park
	-- it under a hidden frame of ours. It's a plain notice parented to
	-- UIParent, not part of any managed layout, so this doesn't taint layout.
	local sink = CreateFrame("Frame")
	sink:Hide()
	local function quiet(f)
		if not f or f.fuiQuiet then return end
		f.fuiQuiet = true
		f:SetParent(sink)
		hooksecurefunc(f, "SetParent", function(self, p) if p ~= sink then self:SetParent(sink) end end)
	end
	-- The banner and its little arrow icon: every ShardTransfer* frame
	-- parented straight to UIParent.
	local function quietAll()
		for name, obj in pairs(_G) do
			if type(name) == "string" and name:find("^ShardTransfer") and type(obj) == "table"
				and obj.GetParent and obj.SetParent and not (obj.IsForbidden and obj:IsForbidden())
				and (obj:GetParent() == UIParent or obj:GetParent() == sink) then
				quiet(obj)
			end
		end
	end
	quietAll()
	ns.shardQuiet = quietAll
	-- In case it's created later (load-on-demand).
	if not _G.ShardTransferImminentFrame then
		local t = 0
		ns.Throttle(CreateFrame("Frame"), 2, function(self)
			t = t + 1
			if _G.ShardTransferImminentFrame then quietAll(); self:SetScript("OnUpdate", nil) end
			if t > 60 then self:SetScript("OnUpdate", nil) end
		end)
	end
end)
