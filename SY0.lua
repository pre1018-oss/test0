local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local CoreGui = game:GetService("CoreGui")
local TeleportService = game:GetService("TeleportService")
local Stats = game:GetService("Stats")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
if not player then return end
local playerGui = player:WaitForChild("PlayerGui")

-- 아이폰 계산기 팔레트 기준
local C_BLACK = Color3.fromRGB(0, 0, 0)
local C_PANEL = Color3.fromRGB(28, 28, 30)
local C_BTN = Color3.fromRGB(44, 44, 46)
local C_BTN_HI = Color3.fromRGB(62, 62, 66)
local C_DARK_GRAY = Color3.fromRGB(62, 62, 66)
local C_BORDER = Color3.fromRGB(72, 72, 78)
local C_DANGER = Color3.fromRGB(175, 34, 28)
local C_RED_PING = Color3.fromRGB(255, 69, 58)
local C_YELLOW = Color3.fromRGB(255, 214, 10)
local C_WHITE = Color3.fromRGB(255, 255, 255)
local C_ORANGE = Color3.fromRGB(255, 159, 10)
local C_GRAY = Color3.fromRGB(142, 142, 148)
local C_ONLINE = Color3.fromRGB(74, 222, 128)

local PLAYER_COLOR_PALETTE = {
	Color3.fromRGB(100, 210, 255),
	Color3.fromRGB(125, 240, 165),
	Color3.fromRGB(255, 214, 102),
	Color3.fromRGB(255, 138, 128),
	Color3.fromRGB(198, 156, 255),
	Color3.fromRGB(255, 179, 102),
	Color3.fromRGB(115, 232, 222),
	Color3.fromRGB(255, 148, 214),
	Color3.fromRGB(178, 224, 118),
	Color3.fromRGB(146, 178, 255),
}

local DOCK_TRANSPARENCY = 0
local BASE_BAR_H = 30
local BAR_H = math.round(BASE_BAR_H * 1.15) -- 35
local MENU_GAP = 4
local NOTCH_RADIUS = 16
local ALERT_DURATION = 5.0
local AUTO_PICKUP_RADIUS = 14

local LOADER_SCRIPT = [=[local urls = {
	"https://raw.githubusercontent.com/pre1018-oss/Test1/refs/heads/main/Test1.lua",
	"https://raw.githubusercontent.com/pre1018-oss/Test2/refs/heads/main/A3v.lua",
	"https://raw.githubusercontent.com/pre1018-oss/Test3/refs/heads/main/SLogic.lua",
}

for i, url in ipairs(urls) do
	local ok, src = pcall(function()
		return game:HttpGet(url)
	end)
	if not ok or type(src) ~= "string" or #src == 0 then
		warn(string.format("[Loader %d] Fetch failed: %s", i, tostring(src)))
		return
	end

	local fn, compileErr = loadstring(src)
	if not fn then
		warn(string.format("[Loader %d] Compile failed: %s", i, tostring(compileErr)))
		return
	end

	local ran, runErr = pcall(fn)
	if not ran then
		warn(string.format("[Loader %d] Runtime failed: %s", i, tostring(runErr)))
		return
	end
end]=]

local isDestroyed = false
local expanded = false
local activeMainTab = "HUB" -- "HUB" | "PLAYER" | "SET" | "CHAT"
local autoPickupEnabled = false
local activeInspectUid = nil
local logFilter = "ALL" -- "ALL" | "KILLS" | "DEATHS"
local chatMode = "ALL" -- "ALL" | "CHAT" | "DM" (단일 선택)
local chatSearchQuery = ""
local chatPlayerFilterUids = {} -- 중복 선택 필터링
local chatPlayerPickerOpen = false
local expandedChatIds = {}
local chatSeq = 0
local combatSearchQuery = ""
local activeTween = nil
local tweenToken = 0
local joinSeq = 0
local alertQueue = {}
local activeAlert = nil
local chatLogs = {}
local chatSeenKeys = {}
local playerColorCache = {}
local hasUnreadDm = false
local promptDebounce = {}
local thumbCache = {}
local thumbFetching = {}
local playerRecords = {}
local selectedUids = {}
local preAddedUids = {}
local seenUserIds = {}
local charDeathConns = {}
local charAddedConns = {}
local searchQuery = ""
local buttonFlashTokens = {}
local isResolvingPreAdd = false

local function copyText(txt)
	local okCopy = false
	pcall(function()
		if type(setclipboard) == "function" then
			setclipboard(txt)
			okCopy = true
		elseif type(toclipboard) == "function" then
			toclipboard(txt)
			okCopy = true
		end
	end)
	return okCopy
end

local function styleText(inst, color)
	inst.TextColor3 = color or C_WHITE
	inst.TextTransparency = 0
	inst.TextStrokeTransparency = 1
	pcall(function() inst.AutoLocalize = false end)
	return inst
end

local function addHairlineBorder(inst, color, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or C_BORDER
	stroke.Thickness = 1
	stroke.Transparency = transparency or 0.35
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = inst
	return stroke
end

local function flashButton(btn, baseBg, baseFg, duration)
	local token = (buttonFlashTokens[btn] or 0) + 1
	buttonFlashTokens[btn] = token
	btn.BackgroundColor3 = C_ORANGE
	btn.TextColor3 = C_BLACK
	task.delay(duration or 0.35, function()
		if buttonFlashTokens[btn] == token and btn and btn.Parent then
			btn.BackgroundColor3 = baseBg
			btn.TextColor3 = baseFg
		end
	end)
end

local function trimFront(str, maxLen)
	str = tostring(str or "")
	if #str <= maxLen then return str end
	return "..." .. string.sub(str, #str - (maxLen - 3) + 1)
end

local function formatClock(ts)
	if not ts then return "N/A" end
	local ok, out = pcall(function()
		return os.date("%H:%M:%S", ts)
	end)
	return (ok and out) or "N/A"
end

local function formatDuration(seconds)
	if seconds == nil then return "N/A" end
	local s = math.max(0, math.floor(seconds))
	local m = math.floor(s / 60)
	local h = math.floor(m / 60)
	if h > 0 then
		return string.format("%dh %dm", h, m % 60)
	end
	return string.format("%dm %ds", m, s % 60)
end

local function getPlayerColor(uid, sender)
	local key = (uid and uid > 0) and ("u:" .. tostring(uid)) or ("s:" .. string.lower(tostring(sender or "")))
	if playerColorCache[key] then
		return playerColorCache[key]
	end
	local hash = 2166136261
	for i = 1, #key do
		hash = bit32.bxor(hash, string.byte(key, i))
		hash = (hash * 16777619) % 4294967296
	end
	local color = PLAYER_COLOR_PALETTE[(hash % #PLAYER_COLOR_PALETTE) + 1]
	playerColorCache[key] = color
	return color
end

local function resolveTargetToUserId(raw)
	local s = tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("^@", "")
	if s == "" then return nil, nil, "EMPTY" end
	local digits = s:match("^%d+$")
	if digits then
		local uid = tonumber(digits)
		if not uid or uid <= 0 then return nil, nil, "INVALID ID" end
		return uid, nil, nil
	end
	local ok, uid = pcall(function()
		return Players:GetUserIdFromNameAsync(s)
	end)
	if ok and uid and tonumber(uid) and tonumber(uid) > 0 then
		return tonumber(uid), s, nil
	end
	return nil, nil, "NOT FOUND"
end

local function stripRichText(raw)
	local s = tostring(raw or "")
	if s == "" then return "" end
	local hasFullTrans = string.find(string.lower(s), "transparency%s*=%s*['\"]?1%.?0?['\"]?") ~= nil
	s = s:gsub("<%s*br%s*/?%s*>", " ")
	s = s:gsub("</?%s*font[^>]*>", "")
	s = s:gsub("</?%s*mark[^>]*>", "")
	s = s:gsub("</?%s*[buis][^>]*>", "")
	s = s:gsub("<[^>]+>", "")
	s = s:gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&"):gsub("&quot;", '"')
	s = s:gsub("^%s+", ""):gsub("%s+$", "")
	if hasFullTrans and #s <= 4 then
		return ""
	end
	if string.find(string.lower(s), "transparency=", 1, true) or string.find(string.lower(s), "rbxasset://fonts", 1, true) then
		return ""
	end
	return s
end

local function isOwnUi(inst)
	if not inst then return false end
	local ok, full = pcall(function() return inst:GetFullName() end)
	if not ok or not full then return false end
	return string.find(full, "ValentineDmTestDock", 1, true) ~= nil
		or string.find(full, "ValentineMenuGui", 1, true) ~= nil
		or string.find(full, "ValentineLogoToggle", 1, true) ~= nil
		or string.find(full, "ValentineMacDock", 1, true) ~= nil
end

local function isClockOrBadgeText(s)
	s = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if s == "" then return true end
	if s:match("^%d+$") then return true end
	if s:match("^%d%d?:%d%d(:%d%d)?$") then return true end
	if s:match("^%d+/%d+$") then return true end
	return false
end

for _, name in ipairs({ "ValentineDmTestDock", "ValentineMenuGui", "ValentineLogoToggle", "ValentineMacDock" }) do
	for _, root in ipairs({ playerGui, CoreGui }) do
		pcall(function()
			local old = root:FindFirstChild(name)
			if old then old:Destroy() end
		end)
	end
end

local function disableBlur(inst)
	if inst and inst:IsA("BlurEffect") then
		pcall(function() inst.Enabled = false end)
	end
end

pcall(function()
	for _, inst in ipairs(Lighting:GetDescendants()) do
		disableBlur(inst)
	end
	Lighting.DescendantAdded:Connect(disableBlur)
end)

local function getViewport()
	local cam = Workspace.CurrentCamera
	if cam and cam.ViewportSize.X > 0 and cam.ViewportSize.Y > 0 then
		return cam.ViewportSize
	end
	return Vector2.new(1280, 720)
end

local function getDockWidth()
	local vp = getViewport()
	return math.clamp(math.floor(vp.X * 0.48), 340, math.max(340, vp.X - 24))
end

local function getMenuHeight()
	local vp = getViewport()
	local avail = vp.Y - (BAR_H + MENU_GAP + 14)
	return math.clamp(avail, 220, 440)
end

local function addCombatRow(rec, kind, counterpart, detail)
	table.insert(rec.combatRows, 1, {
		time = formatClock(os.time()),
		kind = kind,
		counterpart = counterpart or "N/A",
		detail = detail or "",
	})
end

local function readLeaderboardKills(plr)
	if not plr then return nil end
	local ls = plr:FindFirstChild("leaderstats")
	if not ls then return nil end
	for _, child in ipairs(ls:GetChildren()) do
		if child:IsA("IntValue") or child:IsA("NumberValue") then
			local n = string.lower(child.Name)
			if n == "ko" or n == "kills" or n == "kill" or string.find(n, "kill", 1, true) then
				return tonumber(child.Value) or 0
			end
		end
	end
	return nil
end

local centerBtn
local refreshChatView
local syncHubBadges
local refreshInspectCard

local function refreshCenterAlert()
	if not centerBtn then return end
	if activeAlert then
		centerBtn.BackgroundTransparency = DOCK_TRANSPARENCY
		centerBtn.BackgroundColor3 = C_BLACK
		centerBtn.TextColor3 = activeAlert.color or C_ORANGE
		centerBtn.Text = activeAlert.text
	else
		centerBtn.BackgroundTransparency = 1
		centerBtn.BackgroundColor3 = C_BLACK
		centerBtn.TextColor3 = C_GRAY
		centerBtn.Text = "none"
	end
end

local function enqueueAlert(text, color)
	table.insert(alertQueue, {
		text = text,
		color = color or C_ORANGE,
		expiresAt = 0,
	})
	if not activeAlert then
		local item = table.remove(alertQueue, 1)
		item.expiresAt = os.clock() + ALERT_DURATION
		activeAlert = item
		refreshCenterAlert()
	end
end

local function enqueueSelectedAlert(uid, text, color)
	if not selectedUids[uid] then return end
	enqueueAlert(text, color)
end

local function normalizeChatKey(kind, uid, sender, text)
	local actorKey = (uid and uid > 0) and tostring(uid) or string.lower(tostring(sender or ""))
	return tostring(kind or "CHAT") .. "\0" .. actorKey .. "\0" .. tostring(text or "")
end

local function parseExplicitSenderBody(raw)
	local s = stripRichText(raw)
	if s == "" or isClockOrBadgeText(s) or s:match("^%d%d?:%d%d") then
		return nil, nil
	end
	local sender, body = s:match("^%[?([^%]:]+)%]?%s*:%s*(.+)$")
	if not sender or not body then return nil, nil end
	sender = sender:gsub("^%s+", ""):gsub("%s+$", "")
	body = body:gsub("^%s+", ""):gsub("%s+$", "")
	if sender == "" or body == "" or #sender > 32 then return nil, nil end
	if isClockOrBadgeText(sender) or isClockOrBadgeText(body) then return nil, nil end
	return sender, body
end

local function pushPlayerMessage(rawText, uid, senderName, kindOverride)
	local kind = (kindOverride == "DM") and "DM" or "CHAT"
	local cleanText = stripRichText(rawText)
	if cleanText == "" or isClockOrBadgeText(cleanText) then return end

	local resolvedUid = tonumber(uid) or 0
	local sender = stripRichText(senderName or "")

	if resolvedUid > 0 then
		local plr = Players:GetPlayerByUserId(resolvedUid)
		if sender == "" then
			sender = plr and plr.DisplayName or tostring(resolvedUid)
		end
		local pSender, pBody = parseExplicitSenderBody(cleanText)
		if pBody and (pSender == sender or (plr and (pSender == plr.Name or pSender == plr.DisplayName))) then
			cleanText = pBody
		end
	else
		local pSender, pBody = parseExplicitSenderBody(cleanText)
		if not pSender or not pBody then
			return
		end
		sender = pSender
		cleanText = pBody
		local matched = Players:FindFirstChild(sender)
		if matched then
			resolvedUid = matched.UserId
			sender = matched.DisplayName
		end
	end

	if sender == "" or cleanText == "" then return end

	local ts = formatClock(os.time())
	local key = normalizeChatKey(kind, resolvedUid, sender, cleanText)
	if chatSeenKeys[key] then return end
	chatSeenKeys[key] = true

	chatSeq += 1
	table.insert(chatLogs, 1, {
		id = chatSeq,
		time = ts,
		userId = resolvedUid,
		sender = sender,
		text = cleanText,
		kind = kind,
		color = getPlayerColor(resolvedUid, sender),
	})

	if kind == "DM" and resolvedUid ~= player.UserId then
		hasUnreadDm = true
		if syncHubBadges then syncHubBadges() end
		enqueueAlert(string.format("DM %s", sender), C_ORANGE)
	end

	if refreshChatView and expanded and activeMainTab == "CHAT" then
		refreshChatView()
	end
end

local function pruneInvalidChatLogs()
	for i = #chatLogs, 1, -1 do
		local item = chatLogs[i]
		if not item
			or item.kind == "SYS"
			or isClockOrBadgeText(item.text)
			or isClockOrBadgeText(item.sender)
		then
			if item then
				expandedChatIds[item.id] = nil
				chatSeenKeys[normalizeChatKey(item.kind, item.userId, item.sender, item.text)] = nil
			end
			table.remove(chatLogs, i)
		else
			item.color = getPlayerColor(item.userId, item.sender)
		end
	end
end

local function scanChatGuiRoot(root)
	if not root then return end
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("TextLabel") and desc.Visible and desc.TextTransparency < 0.85 and not isOwnUi(desc) then
			local n = string.lower(desc.Name)
			local anc = string.lower(desc:GetFullName())
			local isChatArea = string.find(anc, "experiencechat", 1, true)
				or string.find(anc, "chatscroll", 1, true)
				or string.find(anc, "bubblechat", 1, true)
				or string.find(anc, "defaultchatsystem", 1, true)
			local isJunkName = string.find(n, "channel", 1, true)
				or string.find(n, "badge", 1, true)
				or string.find(n, "unread", 1, true)
				or string.find(n, "count", 1, true)
				or string.find(n, "time", 1, true)
				or string.find(n, "clock", 1, true)
				or string.find(n, "placeholder", 1, true)

			if isChatArea and not isJunkName then
				local sender, body = parseExplicitSenderBody(desc.Text)
				if sender and body and #body <= 400 then
					pushPlayerMessage(body, 0, sender, "CHAT")
				end
			end
		end
	end
end

local function syncGameChatFeed()
	pcall(function() scanChatGuiRoot(playerGui) end)
	pcall(function() scanChatGuiRoot(CoreGui) end)
end

local function preAddPlayerByUserId(uid, knownName)
	if not uid or uid <= 0 then return nil end
	selectedUids[uid] = true

	if Players:GetPlayerByUserId(uid) then
		preAddedUids[uid] = nil
		return playerRecords[uid]
	end

	local existing = playerRecords[uid]
	if existing then
		preAddedUids[uid] = true
		if knownName and knownName ~= "" then
			existing.name = knownName
			existing.displayName = knownName
		end
		return existing
	end

	joinSeq += 1
	preAddedUids[uid] = true
	local rec = {
		userId = uid,
		name = knownName or tostring(uid),
		displayName = knownName or ("@" .. tostring(uid)),
		online = false,
		preAdded = true,
		joinOrder = joinSeq,
		joinedAtWall = nil,
		joinedAtClock = nil,
		leftAtWall = nil,
		accumulatedPlaySec = nil,
		lastKills = nil,
		sessionKills = nil,
		deaths = nil,
		combatRows = {},
	}
	playerRecords[uid] = rec
	return rec
end

local function syncLeaderboardDelta(rec, plr)
	if not rec or not plr or rec.preAdded then return end
	local lbKills = readLeaderboardKills(plr)
	if lbKills == nil then return end
	if rec.lastKills == nil then
		rec.lastKills = lbKills
		return
	end
	if lbKills > rec.lastKills then
		local delta = lbKills - rec.lastKills
		rec.lastKills = lbKills
		rec.sessionKills = (rec.sessionKills or 0) + delta
		addCombatRow(rec, "KILL", string.format("Leaderboard +%d (Env/Self?)", delta), "Delta sync")
	elseif lbKills < rec.lastKills then
		rec.lastKills = lbKills
	end
end

local function recordPlayer(plr, online, isInitialRoster)
	if not plr then return end
	local uid = plr.UserId
	local nowWall = os.time()
	local nowClock = os.clock()
	local prev = playerRecords[uid]

	if not seenUserIds[uid] then
		seenUserIds[uid] = true
	end

	if not prev then
		joinSeq += 1
		local initial = (isInitialRoster == true)
		prev = {
			userId = uid,
			name = plr.Name or tostring(uid),
			displayName = plr.DisplayName or (plr.Name or tostring(uid)),
			online = online,
			preAdded = false,
			joinOrder = joinSeq,
			joinedAtWall = initial and nil or nowWall,
			joinedAtClock = initial and nil or nowClock,
			leftAtWall = nil,
			accumulatedPlaySec = initial and nil or 0,
			lastKills = readLeaderboardKills(plr),
			sessionKills = 0,
			deaths = 0,
			combatRows = {},
		}
		playerRecords[uid] = prev
		if not initial and online then
			enqueueSelectedAlert(uid, string.format("%s JOINED", prev.displayName), C_ONLINE)
		end
	else
		local wasPreAdded = (prev.preAdded == true)
		prev.name = plr.Name or prev.name
		prev.displayName = plr.DisplayName or prev.displayName
		if online and not prev.online then
			joinSeq += 1
			prev.joinOrder = joinSeq
			prev.online = true
			prev.preAdded = false
			prev.joinedAtWall = nowWall
			prev.joinedAtClock = nowClock
			prev.leftAtWall = nil
			if prev.accumulatedPlaySec == nil then
				prev.accumulatedPlaySec = 0
			end
			if prev.sessionKills == nil then prev.sessionKills = 0 end
			if prev.deaths == nil then prev.deaths = 0 end
			if prev.combatRows == nil then prev.combatRows = {} end
			local lbKills = readLeaderboardKills(plr)
			if lbKills ~= nil then prev.lastKills = lbKills end
			preAddedUids[uid] = nil

			if wasPreAdded or selectedUids[uid] then
				enqueueAlert(string.format("%s JOINED", prev.displayName), C_ONLINE)
			end
		elseif (not online) and prev.online then
			prev.online = false
			prev.leftAtWall = nowWall
			if prev.joinedAtClock ~= nil then
				prev.accumulatedPlaySec = (prev.accumulatedPlaySec or 0) + math.max(0, nowClock - prev.joinedAtClock)
			end
			enqueueSelectedAlert(uid, string.format("%s LEFT", prev.displayName), C_DANGER)
		end
	end
end

local function getPlaySeconds(rec)
	if rec.preAdded then return nil end
	if rec.accumulatedPlaySec == nil and rec.joinedAtClock == nil then
		return nil
	end
	local base = rec.accumulatedPlaySec or 0
	if rec.online and rec.joinedAtClock ~= nil then
		base += math.max(0, os.clock() - rec.joinedAtClock)
	end
	return base
end

local function resolveAttackerFromHumanoid(plr, char, hum)
	local candidates = {}
	if hum then
		table.insert(candidates, hum:FindFirstChild("creator"))
		table.insert(candidates, hum:FindFirstChild("LastAttacker"))
		table.insert(candidates, hum:FindFirstChild("Attacker"))
		table.insert(candidates, hum:GetAttribute("Creator"))
		table.insert(candidates, hum:GetAttribute("LastAttacker"))
		table.insert(candidates, hum:GetAttribute("AttackerUserId"))
	end
	if char then
		table.insert(candidates, char:FindFirstChild("creator"))
		table.insert(candidates, char:GetAttribute("Creator"))
		table.insert(candidates, char:GetAttribute("LastAttacker"))
		table.insert(candidates, char:GetAttribute("AttackerUserId"))
	end

	for _, cand in ipairs(candidates) do
		if typeof(cand) == "Instance" then
			if cand:IsA("ObjectValue") and typeof(cand.Value) == "Instance" and cand.Value:IsA("Player") then
				return "PLAYER", cand.Value, cand.Value.DisplayName
			elseif cand:IsA("IntValue") or cand:IsA("NumberValue") then
				local uid = tonumber(cand.Value)
				if uid and uid > 0 then
					local p = Players:GetPlayerByUserId(uid)
					if p then return "PLAYER", p, p.DisplayName end
					return "PLAYER_ID", nil, "ID " .. tostring(uid)
				end
			elseif cand:IsA("StringValue") and cand.Value ~= "" then
				local p = Players:FindFirstChild(cand.Value)
				if p then return "PLAYER", p, p.DisplayName end
				return "ENV", nil, cand.Value
			end
		elseif type(cand) == "number" and cand > 0 then
			local p = Players:GetPlayerByUserId(cand)
			if p then return "PLAYER", p, p.DisplayName end
			return "PLAYER_ID", nil, "ID " .. tostring(cand)
		elseif type(cand) == "string" and cand ~= "" then
			local p = Players:FindFirstChild(cand)
			if p then return "PLAYER", p, p.DisplayName end
			return "ENV", nil, cand
		end
	end

	return "NONE", nil, nil
end

local function recordKillEvent(killerUid, victimRec, syncKillerLb)
	if not killerUid or not victimRec then return end
	local killerRec = playerRecords[killerUid]
	local victimTag = string.format("%s (@%s)", victimRec.displayName, victimRec.name)
	if killerRec and not killerRec.preAdded then
		killerRec.sessionKills = (killerRec.sessionKills or 0) + 1
		if syncKillerLb then
			local killerPlr = Players:GetPlayerByUserId(killerUid)
			local lb = killerPlr and readLeaderboardKills(killerPlr)
			if lb ~= nil then
				killerRec.lastKills = lb
			elseif killerRec.lastKills ~= nil then
				killerRec.lastKills += 1
			end
		end
		addCombatRow(killerRec, "KILL", victimTag, "Eliminated")
		enqueueSelectedAlert(killerUid, string.format("%s KILLED %s", killerRec.displayName, victimRec.displayName), C_ORANGE)
	end
	if not victimRec.preAdded then
		local killerTag = killerRec
			and string.format("%s (@%s)", killerRec.displayName, killerRec.name)
			or ("ID " .. tostring(killerUid))
		addCombatRow(victimRec, "DEATH", killerTag, "Killed by")
	end
end

local function bindCharacterDeathTracker(plr)
	if charDeathConns[plr.UserId] then
		pcall(function() charDeathConns[plr.UserId]:Disconnect() end)
		charDeathConns[plr.UserId] = nil
	end
	if charAddedConns[plr.UserId] then
		pcall(function() charAddedConns[plr.UserId]:Disconnect() end)
		charAddedConns[plr.UserId] = nil
	end

	local function hookChar(char)
		local hum = char:WaitForChild("Humanoid", 10)
		if not hum then return end
		if charDeathConns[plr.UserId] then
			pcall(function() charDeathConns[plr.UserId]:Disconnect() end)
		end
		local handled = false
		charDeathConns[plr.UserId] = hum.Died:Connect(function()
			if handled then return end
			handled = true
			recordPlayer(plr, true, false)
			local victimRec = playerRecords[plr.UserId]
			if not victimRec then return end

			victimRec.deaths = (victimRec.deaths or 0) + 1
			local kind, killerPlr, label = resolveAttackerFromHumanoid(plr, char, hum)

			if kind == "PLAYER" and killerPlr then
				if killerPlr.UserId == plr.UserId then
					addCombatRow(victimRec, "DEATH", "Self-Kill", "Suicide")
					enqueueSelectedAlert(plr.UserId, string.format("%s SELF-KILLED", victimRec.displayName), C_DANGER)
				else
					recordPlayer(killerPlr, true, false)
					recordKillEvent(killerPlr.UserId, victimRec, false)
					enqueueSelectedAlert(plr.UserId, string.format("%s BY %s", victimRec.displayName, killerPlr.DisplayName), C_DANGER)
				end
			elseif kind == "PLAYER_ID" then
				addCombatRow(victimRec, "DEATH", label or "Player", "By ID")
				enqueueSelectedAlert(plr.UserId, string.format("%s DIED (%s)", victimRec.displayName, label), C_DANGER)
			elseif kind == "ENV" then
				addCombatRow(victimRec, "DEATH", "Env / " .. tostring(label), "Hazard")
				enqueueSelectedAlert(plr.UserId, string.format("%s (%s)", victimRec.displayName, label), C_DANGER)
			else
				addCombatRow(victimRec, "DEATH", "Self / Environment", "No creator")
				enqueueSelectedAlert(plr.UserId, string.format("%s DIED", victimRec.displayName), C_DANGER)
			end
		end)
	end

	if plr.Character then
		task.spawn(hookChar, plr.Character)
	end
	charAddedConns[plr.UserId] = plr.CharacterAdded:Connect(function(char)
		hookChar(char)
	end)
end

for _, plr in ipairs(Players:GetPlayers()) do
	recordPlayer(plr, true, true)
	bindCharacterDeathTracker(plr)
end

-- [1] 상단 노치
local gui = Instance.new("ScreenGui")
gui.Name = "ValentineDmTestDock"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 199
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function() gui.AutoLocalize = false end)
gui.Parent = playerGui

local dock = Instance.new("Frame")
dock.Name = "TopNotch"
dock.AnchorPoint = Vector2.new(0.5, 0)
dock.Position = UDim2.new(0.5, 0, 0, 0)
dock.Size = UDim2.fromOffset(getDockWidth(), BAR_H)
dock.BackgroundColor3 = C_BLACK
dock.BackgroundTransparency = DOCK_TRANSPARENCY
dock.BorderSizePixel = 0
dock.ClipsDescendants = true
dock.ZIndex = 2
dock.Parent = gui

Instance.new("UICorner", dock).CornerRadius = UDim.new(0, NOTCH_RADIUS)

local topEdgeFix = Instance.new("Frame")
topEdgeFix.Name = "TopEdgeFix"
topEdgeFix.Position = UDim2.fromOffset(0, 0)
topEdgeFix.Size = UDim2.new(1, 0, 0, NOTCH_RADIUS)
topEdgeFix.BackgroundColor3 = C_BLACK
topEdgeFix.BackgroundTransparency = DOCK_TRANSPARENCY
topEdgeFix.BorderSizePixel = 0
topEdgeFix.Active = false
topEdgeFix.ZIndex = 3
topEdgeFix.Parent = dock

local pingLbl = styleText(Instance.new("TextLabel"), C_WHITE)
pingLbl.Position = UDim2.fromOffset(12, 0)
pingLbl.Size = UDim2.fromOffset(58, BAR_H)
pingLbl.BackgroundTransparency = 1
pingLbl.Text = "0ms"
pingLbl.TextSize = 10
pingLbl.Font = Enum.Font.GothamBold
pingLbl.TextXAlignment = Enum.TextXAlignment.Left
pingLbl.ZIndex = 6
pingLbl.Parent = dock

local countMetricLbl = styleText(Instance.new("TextLabel"), C_WHITE)
countMetricLbl.Position = UDim2.fromOffset(72, 0)
countMetricLbl.Size = UDim2.fromOffset(44, BAR_H)
countMetricLbl.BackgroundTransparency = 1
countMetricLbl.Text = "0"
countMetricLbl.TextSize = 10
countMetricLbl.Font = Enum.Font.GothamBold
countMetricLbl.TextXAlignment = Enum.TextXAlignment.Left
countMetricLbl.ZIndex = 6
countMetricLbl.Parent = dock

centerBtn = styleText(Instance.new("TextButton"), C_GRAY)
centerBtn.Name = "DmCenterStatus"
centerBtn.AnchorPoint = Vector2.new(0.5, 0.5)
centerBtn.Position = UDim2.new(0.5, 0, 0.5, 0)
centerBtn.Size = UDim2.new(0.46, 0, 0, BAR_H - 8)
centerBtn.BackgroundColor3 = C_BLACK
centerBtn.BackgroundTransparency = 1
centerBtn.BorderSizePixel = 0
centerBtn.Text = "none"
centerBtn.TextSize = 10
centerBtn.Font = Enum.Font.GothamBold
centerBtn.TextTruncate = Enum.TextTruncate.AtEnd
centerBtn.Active = true
centerBtn.ZIndex = 10
centerBtn.Parent = dock
Instance.new("UICorner", centerBtn).CornerRadius = UDim.new(0, 7)

local expandBtn = styleText(Instance.new("TextButton"), C_BLACK)
expandBtn.Name = "ExpandButton"
expandBtn.AnchorPoint = Vector2.new(1, 0.5)
expandBtn.Position = UDim2.new(1, -6, 0.5, 0)
expandBtn.Size = UDim2.fromOffset(58, BAR_H - 6)
expandBtn.BackgroundColor3 = C_WHITE
expandBtn.BackgroundTransparency = DOCK_TRANSPARENCY
expandBtn.BorderSizePixel = 0
expandBtn.Text = "+"
expandBtn.TextSize = 14
expandBtn.Font = Enum.Font.GothamBold
expandBtn.Active = true
expandBtn.ZIndex = 20
expandBtn.Parent = dock
Instance.new("UICorner", expandBtn).CornerRadius = UDim.new(0, 8)

-- [2] 확장 메뉴
local menuGui = Instance.new("ScreenGui")
menuGui.Name = "ValentineMenuGui"
menuGui.ResetOnSpawn = false
menuGui.IgnoreGuiInset = true
menuGui.DisplayOrder = 205
menuGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
menuGui.Enabled = true
pcall(function() menuGui.AutoLocalize = false end)
menuGui.Parent = playerGui

local menuWindow = Instance.new("Frame")
menuWindow.Name = "MenuWindow"
menuWindow.AnchorPoint = Vector2.new(0.5, 0)
menuWindow.Position = UDim2.new(0.5, 0, 0, BAR_H + MENU_GAP)
menuWindow.Size = UDim2.fromOffset(getDockWidth(), 0)
menuWindow.BackgroundColor3 = C_BLACK
menuWindow.BackgroundTransparency = DOCK_TRANSPARENCY
menuWindow.BorderSizePixel = 0
menuWindow.ClipsDescendants = true
menuWindow.Visible = false
menuWindow.ZIndex = 2
menuWindow.Parent = menuGui
Instance.new("UICorner", menuWindow).CornerRadius = UDim.new(0, NOTCH_RADIUS)
addHairlineBorder(menuWindow, C_BORDER, 0.45)

local menuBody = Instance.new("Frame")
menuBody.Name = "MenuBody"
menuBody.Position = UDim2.fromOffset(12, 12)
menuBody.Size = UDim2.new(1, -24, 1, -24)
menuBody.BackgroundTransparency = 1
menuBody.ZIndex = 5
menuBody.Parent = menuWindow

-- [2-A] 2x2 대 메뉴 허브
local hubFrame = Instance.new("Frame")
hubFrame.Name = "MainHubFrame"
hubFrame.Size = UDim2.fromScale(1, 1)
hubFrame.BackgroundTransparency = 1
hubFrame.ZIndex = 6
hubFrame.Parent = menuBody

local hubGrid = Instance.new("UIGridLayout")
hubGrid.CellPadding = UDim2.fromOffset(10, 10)
hubGrid.SortOrder = Enum.SortOrder.LayoutOrder
hubGrid.HorizontalAlignment = Enum.HorizontalAlignment.Center
hubGrid.VerticalAlignment = Enum.VerticalAlignment.Center
hubGrid.Parent = hubFrame

local hubPad = Instance.new("UIPadding")
hubPad.PaddingTop = UDim.new(0, 16)
hubPad.PaddingBottom = UDim.new(0, 16)
hubPad.PaddingLeft = UDim.new(0, 6)
hubPad.PaddingRight = UDim.new(0, 6)
hubPad.Parent = hubFrame

local function makeHubBox(title, order, accent)
	local box = styleText(Instance.new("TextButton"), accent or C_WHITE)
	box.Name = "Hub_" .. title
	box.LayoutOrder = order
	box.BackgroundColor3 = C_PANEL
	box.BorderSizePixel = 0
	box.Text = title
	box.TextSize = 15
	box.Font = Enum.Font.GothamBold
	box.ZIndex = 7
	box.Parent = hubFrame
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 14)
	addHairlineBorder(box, C_BORDER, 0.35)
	return box
end

local hubPlayerBtn = makeHubBox("PLAYER", 1, C_WHITE)
local hubSetBtn = makeHubBox("SET", 2, C_WHITE)
local hubChatBtn = makeHubBox("CHAT", 3, C_ORANGE)
local hubSoonBtn = makeHubBox("Soon", 4, C_GRAY)

syncHubBadges = function()
	hubChatBtn.Text = hasUnreadDm and "CHAT  •" or "CHAT"
	hubChatBtn.TextColor3 = hasUnreadDm and C_ORANGE or C_WHITE
end

local function syncHubSizes()
	local w = math.max(240, hubFrame.AbsoluteSize.X - 24)
	local h = math.max(140, hubFrame.AbsoluteSize.Y - 44)
	hubGrid.CellSize = UDim2.fromOffset(math.floor((w - 10) * 0.5), math.floor((h - 10) * 0.5))
end

hubFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncHubSizes)

local subHeader = Instance.new("Frame")
subHeader.Name = "SubHeader"
subHeader.Visible = false
subHeader.Position = UDim2.fromOffset(0, 0)
subHeader.Size = UDim2.new(1, 0, 0, 26)
subHeader.BackgroundTransparency = 1
subHeader.ZIndex = 10
subHeader.Parent = menuBody

local backToHubBtn = styleText(Instance.new("TextButton"), C_ORANGE)
backToHubBtn.Size = UDim2.fromOffset(32, 24)
backToHubBtn.BackgroundTransparency = 1
backToHubBtn.Text = "<"
backToHubBtn.TextSize = 18
backToHubBtn.Font = Enum.Font.GothamBold
backToHubBtn.TextXAlignment = Enum.TextXAlignment.Left
backToHubBtn.ZIndex = 11
backToHubBtn.Parent = subHeader

local subTitleLbl = styleText(Instance.new("TextLabel"), C_GRAY)
subTitleLbl.AnchorPoint = Vector2.new(1, 0)
subTitleLbl.Position = UDim2.new(1, 0, 0, 0)
subTitleLbl.Size = UDim2.new(0.6, 0, 1, 0)
subTitleLbl.BackgroundTransparency = 1
subTitleLbl.Text = ""
subTitleLbl.TextSize = 11
subTitleLbl.Font = Enum.Font.GothamBold
subTitleLbl.TextXAlignment = Enum.TextXAlignment.Right
subTitleLbl.ZIndex = 11
subTitleLbl.Parent = subHeader

-- [2-B] SET 메뉴
local setPanel = Instance.new("Frame")
setPanel.Name = "SetPanel"
setPanel.Visible = false
setPanel.Position = UDim2.fromOffset(0, 32)
setPanel.Size = UDim2.new(1, 0, 1, -32)
setPanel.BackgroundTransparency = 1
setPanel.ZIndex = 6
setPanel.Parent = menuBody

local TOP_ACTION_H = 36

local delSelectedBtn = styleText(Instance.new("TextButton"), C_WHITE)
delSelectedBtn.Name = "DelSelectedToolBtn"
delSelectedBtn.Position = UDim2.fromOffset(0, 0)
delSelectedBtn.Size = UDim2.new(0.22, -4, 0, TOP_ACTION_H)
delSelectedBtn.BackgroundColor3 = C_DARK_GRAY
delSelectedBtn.Text = "DEL ITEM"
delSelectedBtn.TextSize = 9
delSelectedBtn.Font = Enum.Font.GothamBold
delSelectedBtn.ZIndex = 7
delSelectedBtn.Parent = setPanel
Instance.new("UICorner", delSelectedBtn).CornerRadius = UDim.new(0, 8)

local rightSplitHolder = Instance.new("Frame")
rightSplitHolder.Name = "RightSplitHolder"
rightSplitHolder.Position = UDim2.new(0.22, 2, 0, 0)
rightSplitHolder.Size = UDim2.new(0.78, -2, 0, TOP_ACTION_H)
rightSplitHolder.BackgroundTransparency = 1
rightSplitHolder.ZIndex = 7
rightSplitHolder.Parent = setPanel

local copyLoaderBtn = styleText(Instance.new("TextButton"), C_WHITE)
copyLoaderBtn.Name = "CopyLoaderBtn"
copyLoaderBtn.Position = UDim2.new(0, 0, 0, 0)
copyLoaderBtn.Size = UDim2.new(1/3, -4, 1, 0)
copyLoaderBtn.BackgroundColor3 = C_PANEL
copyLoaderBtn.Text = "COPY"
copyLoaderBtn.TextSize = 9
copyLoaderBtn.Font = Enum.Font.GothamBold
copyLoaderBtn.ZIndex = 8
copyLoaderBtn.Parent = rightSplitHolder
Instance.new("UICorner", copyLoaderBtn).CornerRadius = UDim.new(0, 8)

local rejoinBtn = styleText(Instance.new("TextButton"), C_WHITE)
rejoinBtn.Name = "RejoinGameBtn"
rejoinBtn.Position = UDim2.new(1/3, 2, 0, 0)
rejoinBtn.Size = UDim2.new(1/3, -4, 1, 0)
rejoinBtn.BackgroundColor3 = C_DANGER
rejoinBtn.Text = "REJOIN"
rejoinBtn.TextSize = 9
rejoinBtn.Font = Enum.Font.GothamBold
rejoinBtn.ZIndex = 8
rejoinBtn.Parent = rightSplitHolder
Instance.new("UICorner", rejoinBtn).CornerRadius = UDim.new(0, 8)

local autoPickupBtn = styleText(Instance.new("TextButton"), C_GRAY)
autoPickupBtn.Name = "AutoPickupToggleBtn"
autoPickupBtn.Position = UDim2.new(2/3, 4, 0, 0)
autoPickupBtn.Size = UDim2.new(1/3, -4, 1, 0)
autoPickupBtn.BackgroundColor3 = C_BLACK
autoPickupBtn.Text = "AUTO: OFF"
autoPickupBtn.TextSize = 9
autoPickupBtn.Font = Enum.Font.GothamBold
autoPickupBtn.ZIndex = 8
autoPickupBtn.Parent = rightSplitHolder
Instance.new("UICorner", autoPickupBtn).CornerRadius = UDim.new(0, 8)
addHairlineBorder(autoPickupBtn, C_BORDER, 0.35)

local function syncAutoPickupBtn()
	if autoPickupEnabled then
		autoPickupBtn.BackgroundColor3 = C_ORANGE
		autoPickupBtn.TextColor3 = C_BLACK
		autoPickupBtn.Text = "AUTO: ON"
	else
		autoPickupBtn.BackgroundColor3 = C_BLACK
		autoPickupBtn.TextColor3 = C_GRAY
		autoPickupBtn.Text = "AUTO: OFF"
	end
end

local statusLbl = styleText(Instance.new("TextLabel"), C_GRAY)
statusLbl.Name = "MenuStatus"
statusLbl.Position = UDim2.fromOffset(0, TOP_ACTION_H + 8)
statusLbl.Size = UDim2.new(1, 0, 0, 20)
statusLbl.BackgroundTransparency = 1
statusLbl.Text = "READY"
statusLbl.TextSize = 10
statusLbl.Font = Enum.Font.GothamBold
statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.ZIndex = 7
statusLbl.Parent = setPanel

-- [2-C] PLAYER 메뉴
local playerPanel = Instance.new("Frame")
playerPanel.Name = "PlayerPanel"
playerPanel.Visible = false
playerPanel.Position = UDim2.fromOffset(0, 32)
playerPanel.Size = UDim2.new(1, 0, 1, -32)
playerPanel.BackgroundTransparency = 1
playerPanel.ZIndex = 6
playerPanel.Parent = menuBody

local SEARCH_H = 26
local searchRow = Instance.new("Frame")
searchRow.Name = "PlayerSearchRow"
searchRow.Position = UDim2.fromOffset(0, 0)
searchRow.Size = UDim2.new(1, 0, 0, SEARCH_H)
searchRow.BackgroundTransparency = 1
searchRow.ZIndex = 7
searchRow.Parent = playerPanel

local searchBox = Instance.new("TextBox")
searchBox.Name = "PlayerSearchBox"
searchBox.Position = UDim2.fromOffset(0, 0)
searchBox.Size = UDim2.new(1, -78, 1, 0)
searchBox.BackgroundColor3 = C_BLACK
searchBox.BorderSizePixel = 0
searchBox.ClearTextOnFocus = false
searchBox.PlaceholderText = "Search name, @handle, or @UserId..."
searchBox.PlaceholderColor3 = C_GRAY
searchBox.Text = ""
searchBox.TextColor3 = C_WHITE
searchBox.TextSize = 10
searchBox.Font = Enum.Font.GothamMedium
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.ZIndex = 8
searchBox.Parent = searchRow
Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 7)
local searchBoxStroke = addHairlineBorder(searchBox, C_BORDER, 0.25)

local searchPad = Instance.new("UIPadding")
searchPad.PaddingLeft = UDim.new(0, 8)
searchPad.PaddingRight = UDim.new(0, 8)
searchPad.Parent = searchBox

local preAddBtn = styleText(Instance.new("TextButton"), C_ORANGE)
preAddBtn.Name = "PreAddUserIdBtn"
preAddBtn.AnchorPoint = Vector2.new(1, 0)
preAddBtn.Position = UDim2.new(1, 0, 0, 0)
preAddBtn.Size = UDim2.fromOffset(74, SEARCH_H)
preAddBtn.BackgroundColor3 = C_PANEL
preAddBtn.Text = "+ @ID"
preAddBtn.TextSize = 9
preAddBtn.Font = Enum.Font.GothamBold
preAddBtn.ZIndex = 8
preAddBtn.Parent = searchRow
Instance.new("UICorner", preAddBtn).CornerRadius = UDim.new(0, 7)
addHairlineBorder(preAddBtn, C_ORANGE, 0.35)

local countBar = Instance.new("Frame")
countBar.Name = "PlayerCountBar"
countBar.Position = UDim2.fromOffset(0, 30)
countBar.Size = UDim2.new(1, 0, 0, 20)
countBar.BackgroundColor3 = C_BLACK
countBar.BorderSizePixel = 0
countBar.ZIndex = 6
countBar.Parent = playerPanel
Instance.new("UICorner", countBar).CornerRadius = UDim.new(0, 6)
addHairlineBorder(countBar, C_BORDER, 0.45)

local countLbl = styleText(Instance.new("TextLabel"), C_GRAY)
countLbl.Size = UDim2.new(1, -12, 1, 0)
countLbl.Position = UDim2.fromOffset(6, 0)
countLbl.BackgroundTransparency = 1
countLbl.Text = "NOW: 0   TOTAL: 0   SEL: 0"
countLbl.TextSize = 9
countLbl.Font = Enum.Font.GothamBold
countLbl.TextXAlignment = Enum.TextXAlignment.Left
countLbl.ZIndex = 7
countLbl.Parent = countBar

local function refreshCountBar()
	local nowCount = #Players:GetPlayers()
	local totalCount = 0
	for _ in pairs(seenUserIds) do
		totalCount += 1
	end
	local selCount = 0
	for _, on in pairs(selectedUids) do
		if on then selCount += 1 end
	end
	countLbl.Text = string.format("NOW: %d   TOTAL: %d   SEL: %d", nowCount, totalCount, selCount)
end

local listTop = 55
local listScroll = Instance.new("ScrollingFrame")
listScroll.Name = "PlayerListScroll"
listScroll.Position = UDim2.fromOffset(0, listTop)
listScroll.Size = UDim2.new(1, 0, 1, -listTop)
listScroll.BackgroundColor3 = C_BLACK
listScroll.BackgroundTransparency = 0
listScroll.BorderSizePixel = 0
listScroll.ScrollBarThickness = 3
listScroll.ScrollBarImageColor3 = C_GRAY
listScroll.CanvasSize = UDim2.fromOffset(0, 0)
listScroll.ZIndex = 6
listScroll.Parent = playerPanel
Instance.new("UICorner", listScroll).CornerRadius = UDim.new(0, 9)
addHairlineBorder(listScroll, C_BORDER, 0.35)

local listGrid = Instance.new("UIGridLayout")
listGrid.CellPadding = UDim2.fromOffset(6, 6)
listGrid.SortOrder = Enum.SortOrder.LayoutOrder
listGrid.Parent = listScroll

local listPad = Instance.new("UIPadding")
listPad.PaddingTop = UDim.new(0, 6)
listPad.PaddingBottom = UDim.new(0, 6)
listPad.PaddingLeft = UDim.new(0, 6)
listPad.PaddingRight = UDim.new(0, 6)
listPad.Parent = listScroll

-- 디테일 카드 (상단 고정, 아래 킬로그만 스크롤)
local inspectCard = Instance.new("Frame")
inspectCard.Name = "InspectCard"
inspectCard.Visible = false
inspectCard.Position = UDim2.fromOffset(0, 0)
inspectCard.Size = UDim2.fromScale(1, 1)
inspectCard.BackgroundColor3 = C_BLACK
inspectCard.BorderSizePixel = 0
inspectCard.ClipsDescendants = true
inspectCard.ZIndex = 12
inspectCard.Parent = playerPanel
Instance.new("UICorner", inspectCard).CornerRadius = UDim.new(0, 9)
addHairlineBorder(inspectCard, C_BORDER, 0.2)

local profileHero = Instance.new("Frame")
profileHero.Position = UDim2.fromOffset(10, 10)
profileHero.Size = UDim2.new(1, -20, 0, 62)
profileHero.BackgroundColor3 = C_PANEL
profileHero.BorderSizePixel = 0
profileHero.ZIndex = 13
profileHero.Parent = inspectCard
Instance.new("UICorner", profileHero).CornerRadius = UDim.new(0, 8)
addHairlineBorder(profileHero, C_BORDER, 0.45)

local inspectThumb = Instance.new("ImageLabel")
inspectThumb.Size = UDim2.fromOffset(46, 46)
inspectThumb.Position = UDim2.fromOffset(8, 8)
inspectThumb.BackgroundColor3 = C_BLACK
inspectThumb.BorderSizePixel = 0
inspectThumb.ZIndex = 14
inspectThumb.Parent = profileHero
Instance.new("UICorner", inspectThumb).CornerRadius = UDim.new(0, 7)

local inspectDot = Instance.new("Frame")
inspectDot.Size = UDim2.fromOffset(8, 8)
inspectDot.Position = UDim2.fromOffset(62, 14)
inspectDot.BackgroundColor3 = C_ONLINE
inspectDot.BorderSizePixel = 0
inspectDot.ZIndex = 15
inspectDot.Parent = profileHero
Instance.new("UICorner", inspectDot).CornerRadius = UDim.new(1, 0)

local inspectNameLbl = styleText(Instance.new("TextLabel"), C_WHITE)
inspectNameLbl.Position = UDim2.fromOffset(76, 9)
inspectNameLbl.Size = UDim2.new(1, -172, 0, 18)
inspectNameLbl.BackgroundTransparency = 1
inspectNameLbl.TextSize = 11
inspectNameLbl.Font = Enum.Font.GothamBold
inspectNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
inspectNameLbl.TextXAlignment = Enum.TextXAlignment.Left
inspectNameLbl.ZIndex = 14
inspectNameLbl.Parent = profileHero

local inspectSelBadge = styleText(Instance.new("TextLabel"), C_ORANGE)
inspectSelBadge.Name = "SelectedBadge"
inspectSelBadge.AnchorPoint = Vector2.new(1, 0)
inspectSelBadge.Position = UDim2.new(1, -62, 0, 9)
inspectSelBadge.Size = UDim2.fromOffset(30, 18)
inspectSelBadge.BackgroundTransparency = 1
inspectSelBadge.Text = "SEL"
inspectSelBadge.TextSize = 9
inspectSelBadge.Font = Enum.Font.GothamBold
inspectSelBadge.TextXAlignment = Enum.TextXAlignment.Right
inspectSelBadge.Visible = false
inspectSelBadge.ZIndex = 15
inspectSelBadge.Parent = profileHero

local inspectSubLbl = styleText(Instance.new("TextLabel"), C_GRAY)
inspectSubLbl.Position = UDim2.fromOffset(76, 27)
inspectSubLbl.Size = UDim2.new(1, -138, 0, 14)
inspectSubLbl.BackgroundTransparency = 1
inspectSubLbl.TextSize = 8
inspectSubLbl.Font = Enum.Font.GothamMedium
inspectSubLbl.TextTruncate = Enum.TextTruncate.AtEnd
inspectSubLbl.TextXAlignment = Enum.TextXAlignment.Left
inspectSubLbl.ZIndex = 14
inspectSubLbl.Parent = profileHero

local inspectTimeLbl = styleText(Instance.new("TextLabel"), C_GRAY)
inspectTimeLbl.Position = UDim2.fromOffset(76, 41)
inspectTimeLbl.Size = UDim2.new(1, -84, 0, 14)
inspectTimeLbl.BackgroundTransparency = 1
inspectTimeLbl.TextSize = 8
inspectTimeLbl.Font = Enum.Font.GothamMedium
inspectTimeLbl.TextTruncate = Enum.TextTruncate.AtEnd
inspectTimeLbl.TextXAlignment = Enum.TextXAlignment.Left
inspectTimeLbl.ZIndex = 14
inspectTimeLbl.Parent = profileHero

local inspectCloseBtn = styleText(Instance.new("TextButton"), C_WHITE)
inspectCloseBtn.AnchorPoint = Vector2.new(1, 0)
inspectCloseBtn.Position = UDim2.new(1, -8, 0, 8)
inspectCloseBtn.Size = UDim2.fromOffset(48, 22)
inspectCloseBtn.BackgroundColor3 = C_BLACK
inspectCloseBtn.Text = "CLOSE"
inspectCloseBtn.TextSize = 8
inspectCloseBtn.Font = Enum.Font.GothamBold
inspectCloseBtn.ZIndex = 15
inspectCloseBtn.Parent = profileHero
Instance.new("UICorner", inspectCloseBtn).CornerRadius = UDim.new(0, 6)
addHairlineBorder(inspectCloseBtn, C_BORDER, 0.3)

local kpiRow = Instance.new("Frame")
kpiRow.Position = UDim2.fromOffset(10, 78)
kpiRow.Size = UDim2.new(1, -20, 0, 38)
kpiRow.BackgroundTransparency = 1
kpiRow.ZIndex = 13
kpiRow.Parent = inspectCard

local function makeKpiBox(title, xScale, wScale, accentColor)
	local box = Instance.new("Frame")
	box.Position = UDim2.new(xScale, 2, 0, 0)
	box.Size = UDim2.new(wScale, -4, 1, 0)
	box.BackgroundColor3 = C_BLACK
	box.BorderSizePixel = 0
	box.ZIndex = 14
	box.Parent = kpiRow
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 7)
	addHairlineBorder(box, C_BORDER, 0.4)

	local tLbl = styleText(Instance.new("TextLabel"), C_GRAY)
	tLbl.Position = UDim2.fromOffset(0, 4)
	tLbl.Size = UDim2.new(1, 0, 0, 12)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = title
	tLbl.TextSize = 7
	tLbl.Font = Enum.Font.GothamBold
	tLbl.ZIndex = 15
	tLbl.Parent = box

	local vLbl = styleText(Instance.new("TextLabel"), accentColor or C_WHITE)
	vLbl.Position = UDim2.fromOffset(0, 17)
	vLbl.Size = UDim2.new(1, 0, 0, 16)
	vLbl.BackgroundTransparency = 1
	vLbl.Text = "N/A"
	vLbl.TextSize = 11
	vLbl.Font = Enum.Font.GothamBold
	vLbl.ZIndex = 15
	vLbl.Parent = box
	return vLbl
end

local kpiTotalVal = makeKpiBox("TOTAL KILLS", 0, 1/3, C_WHITE)
local kpiSessionVal = makeKpiBox("SESSION KILLS", 1/3, 1/3, C_ORANGE)
local kpiDeathsVal = makeKpiBox("DEATHS", 2/3, 1/3, C_DANGER)

local filterBar = Instance.new("Frame")
filterBar.Position = UDim2.fromOffset(10, 122)
filterBar.Size = UDim2.new(1, -20, 0, 22)
filterBar.BackgroundColor3 = C_BLACK
filterBar.BorderSizePixel = 0
filterBar.ZIndex = 13
filterBar.Parent = inspectCard
Instance.new("UICorner", filterBar).CornerRadius = UDim.new(0, 6)
addHairlineBorder(filterBar, C_BORDER, 0.4)

local function makeFilterBtn(text, xScale, wScale, key)
	local b = styleText(Instance.new("TextButton"), C_GRAY)
	b.Position = UDim2.new(xScale, 2, 0, 2)
	b.Size = UDim2.new(wScale, -4, 1, -4)
	b.BackgroundColor3 = C_BLACK
	b.Text = text
	b.TextSize = 8
	b.Font = Enum.Font.GothamBold
	b.ZIndex = 14
	b.Parent = filterBar
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
	b.Activated:Connect(function()
		logFilter = key
		refreshInspectCard()
	end)
	return b
end

local filterAllBtn = makeFilterBtn("ALL", 0, 1/3, "ALL")
local filterKillsBtn = makeFilterBtn("KILLS", 1/3, 1/3, "KILLS")
local filterDeathsBtn = makeFilterBtn("DEATHS", 2/3, 1/3, "DEATHS")

local tableHeader = Instance.new("Frame")
tableHeader.Position = UDim2.fromOffset(10, 150)
tableHeader.Size = UDim2.new(1, -20, 0, 20)
tableHeader.BackgroundColor3 = C_PANEL
tableHeader.BorderSizePixel = 0
tableHeader.ZIndex = 13
tableHeader.Parent = inspectCard
Instance.new("UICorner", tableHeader).CornerRadius = UDim.new(0, 5)

local function addHeaderCol(txt, xScale, wScale)
	local l = styleText(Instance.new("TextLabel"), C_GRAY)
	l.Position = UDim2.new(xScale, 4, 0, 0)
	l.Size = UDim2.new(wScale, -4, 1, 0)
	l.BackgroundTransparency = 1
	l.Text = txt
	l.TextSize = 8
	l.Font = Enum.Font.GothamBold
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.ZIndex = 14
	l.Parent = tableHeader
end

addHeaderCol("TIME", 0, 0.21)
addHeaderCol("TYPE", 0.21, 0.14)
addHeaderCol("TARGET / ACTOR", 0.35, 0.33)

local combatSearchBox = Instance.new("TextBox")
combatSearchBox.AnchorPoint = Vector2.new(1, 0.5)
combatSearchBox.Position = UDim2.new(1, -3, 0.5, 0)
combatSearchBox.Size = UDim2.new(0.31, 0, 0, 16)
combatSearchBox.BackgroundColor3 = C_BLACK
combatSearchBox.BorderSizePixel = 0
combatSearchBox.ClearTextOnFocus = false
combatSearchBox.PlaceholderText = "Filter..."
combatSearchBox.PlaceholderColor3 = C_GRAY
combatSearchBox.Text = ""
combatSearchBox.TextColor3 = C_WHITE
combatSearchBox.TextSize = 8
combatSearchBox.Font = Enum.Font.GothamMedium
combatSearchBox.ZIndex = 15
combatSearchBox.Parent = tableHeader
Instance.new("UICorner", combatSearchBox).CornerRadius = UDim.new(0, 4)
addHairlineBorder(combatSearchBox, C_BORDER, 0.3)

local combatScroll = Instance.new("ScrollingFrame")
combatScroll.Name = "CombatLogScroll"
combatScroll.Position = UDim2.fromOffset(10, 174)
combatScroll.Size = UDim2.new(1, -20, 1, -184)
combatScroll.BackgroundColor3 = C_BLACK
combatScroll.BorderSizePixel = 0
combatScroll.ScrollBarThickness = 3
combatScroll.ScrollBarImageColor3 = C_GRAY
combatScroll.CanvasSize = UDim2.fromOffset(0, 0)
combatScroll.ZIndex = 13
combatScroll.Parent = inspectCard
Instance.new("UICorner", combatScroll).CornerRadius = UDim.new(0, 6)
addHairlineBorder(combatScroll, C_BORDER, 0.4)

local combatRowsHolder = Instance.new("Frame")
combatRowsHolder.Position = UDim2.fromOffset(2, 2)
combatRowsHolder.Size = UDim2.new(1, -4, 0, 0)
combatRowsHolder.BackgroundTransparency = 1
combatRowsHolder.ZIndex = 14
combatRowsHolder.Parent = combatScroll

local logListLayout = Instance.new("UIListLayout")
logListLayout.Padding = UDim.new(0, 2)
logListLayout.SortOrder = Enum.SortOrder.LayoutOrder
logListLayout.Parent = combatRowsHolder

-- [2-D] CHAT 백업 메뉴 (단일 필터 ALL/CHAT/DM + 중복 플레이어 필터)
local chatPanel = Instance.new("Frame")
chatPanel.Name = "ChatPanel"
chatPanel.Visible = false
chatPanel.Position = UDim2.fromOffset(0, 32)
chatPanel.Size = UDim2.new(1, 0, 1, -32)
chatPanel.BackgroundTransparency = 1
chatPanel.ZIndex = 6
chatPanel.Parent = menuBody

local chatFilterBar = Instance.new("Frame")
chatFilterBar.Position = UDim2.fromOffset(0, 0)
chatFilterBar.Size = UDim2.new(1, 0, 0, 22)
chatFilterBar.BackgroundColor3 = C_BLACK
chatFilterBar.BorderSizePixel = 0
chatFilterBar.ZIndex = 7
chatFilterBar.Parent = chatPanel
Instance.new("UICorner", chatFilterBar).CornerRadius = UDim.new(0, 6)
addHairlineBorder(chatFilterBar, C_BORDER, 0.4)

local function makeChatModeBtn(text, idx, modeKey)
	local b = styleText(Instance.new("TextButton"), C_GRAY)
	b.Position = UDim2.new((1/3) * idx, 2, 0, 2)
	b.Size = UDim2.new(1/3, -3, 1, -4)
	b.BackgroundColor3 = C_BLACK
	b.Text = text
	b.TextSize = 8
	b.Font = Enum.Font.GothamBold
	b.ZIndex = 8
	b.Parent = chatFilterBar
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
	b.Activated:Connect(function()
		chatMode = modeKey
		if modeKey == "ALL" then
			table.clear(chatPlayerFilterUids)
		end
		refreshChatView()
	end)
	return b
end

local chatAllBtn = makeChatModeBtn("ALL", 0, "ALL")
local chatMsgBtn = makeChatModeBtn("CHAT", 1, "CHAT")
local chatDmBtn = makeChatModeBtn("DM", 2, "DM")

local chatSplitSearch = Instance.new("Frame")
chatSplitSearch.Position = UDim2.fromOffset(0, 26)
chatSplitSearch.Size = UDim2.new(1, 0, 0, 22)
chatSplitSearch.BackgroundTransparency = 1
chatSplitSearch.ZIndex = 7
chatSplitSearch.Parent = chatPanel

local chatSearchBox = Instance.new("TextBox")
chatSearchBox.Position = UDim2.new(0, 0, 0, 0)
chatSearchBox.Size = UDim2.new(0.56, -3, 1, 0)
chatSearchBox.BackgroundColor3 = C_BLACK
chatSearchBox.BorderSizePixel = 0
chatSearchBox.ClearTextOnFocus = false
chatSearchBox.PlaceholderText = "Search all..."
chatSearchBox.PlaceholderColor3 = C_GRAY
chatSearchBox.Text = ""
chatSearchBox.TextColor3 = C_WHITE
chatSearchBox.TextSize = 9
chatSearchBox.Font = Enum.Font.GothamMedium
chatSearchBox.TextXAlignment = Enum.TextXAlignment.Left
chatSearchBox.ZIndex = 8
chatSearchBox.Parent = chatSplitSearch
Instance.new("UICorner", chatSearchBox).CornerRadius = UDim.new(0, 6)
addHairlineBorder(chatSearchBox, C_BORDER, 0.3)

local chatSearchPad = Instance.new("UIPadding")
chatSearchPad.PaddingLeft = UDim.new(0, 8)
chatSearchPad.PaddingRight = UDim.new(0, 6)
chatSearchPad.Parent = chatSearchBox

local chatPlayerFilterBtn = styleText(Instance.new("TextButton"), C_WHITE)
chatPlayerFilterBtn.Position = UDim2.new(0.56, 3, 0, 0)
chatPlayerFilterBtn.Size = UDim2.new(0.44, -3, 1, 0)
chatPlayerFilterBtn.BackgroundColor3 = C_PANEL
chatPlayerFilterBtn.Text = "PLAYERS (0)"
chatPlayerFilterBtn.TextSize = 8
chatPlayerFilterBtn.Font = Enum.Font.GothamBold
chatPlayerFilterBtn.ZIndex = 8
chatPlayerFilterBtn.Parent = chatSplitSearch
Instance.new("UICorner", chatPlayerFilterBtn).CornerRadius = UDim.new(0, 6)
addHairlineBorder(chatPlayerFilterBtn, C_BORDER, 0.35)

local chatPlayerPicker = Instance.new("ScrollingFrame")
chatPlayerPicker.Name = "ChatPlayerPicker"
chatPlayerPicker.Visible = false
chatPlayerPicker.Position = UDim2.fromOffset(0, 52)
chatPlayerPicker.Size = UDim2.new(1, 0, 0, 106)
chatPlayerPicker.BackgroundColor3 = C_PANEL
chatPlayerPicker.BorderSizePixel = 0
chatPlayerPicker.ScrollBarThickness = 3
chatPlayerPicker.ScrollBarImageColor3 = C_GRAY
chatPlayerPicker.CanvasSize = UDim2.fromOffset(0, 0)
chatPlayerPicker.ZIndex = 20
chatPlayerPicker.Parent = chatPanel
Instance.new("UICorner", chatPlayerPicker).CornerRadius = UDim.new(0, 8)
addHairlineBorder(chatPlayerPicker, C_ORANGE, 0.25)

local pickerGrid = Instance.new("UIGridLayout")
pickerGrid.CellPadding = UDim2.fromOffset(4, 4)
pickerGrid.CellSize = UDim2.fromOffset(120, 22)
pickerGrid.SortOrder = Enum.SortOrder.LayoutOrder
pickerGrid.Parent = chatPlayerPicker

local pickerPad = Instance.new("UIPadding")
pickerPad.PaddingTop = UDim.new(0, 4)
pickerPad.PaddingBottom = UDim.new(0, 4)
pickerPad.PaddingLeft = UDim.new(0, 4)
pickerPad.PaddingRight = UDim.new(0, 4)
pickerPad.Parent = chatPlayerPicker

local dmScroll = Instance.new("ScrollingFrame")
dmScroll.Position = UDim2.fromOffset(0, 52)
dmScroll.Size = UDim2.new(1, 0, 1, -52)
dmScroll.BackgroundColor3 = C_BLACK
dmScroll.BorderSizePixel = 0
dmScroll.ScrollBarThickness = 3
dmScroll.ScrollBarImageColor3 = C_GRAY
dmScroll.CanvasSize = UDim2.fromOffset(0, 0)
dmScroll.ZIndex = 7
dmScroll.Parent = chatPanel
Instance.new("UICorner", dmScroll).CornerRadius = UDim.new(0, 9)
addHairlineBorder(dmScroll, C_BORDER, 0.35)

local dmEmptyLbl = styleText(Instance.new("TextLabel"), C_GRAY)
dmEmptyLbl.Name = "EmptyLabel"
dmEmptyLbl.Size = UDim2.new(1, 0, 0, 28)
dmEmptyLbl.BackgroundTransparency = 1
dmEmptyLbl.Text = "NO MESSAGES"
dmEmptyLbl.TextSize = 9
dmEmptyLbl.Font = Enum.Font.GothamBold
dmEmptyLbl.Visible = false
dmEmptyLbl.ZIndex = 8
dmEmptyLbl.Parent = dmScroll

local function countActivePlayerFilters()
	local n = 0
	for _, on in pairs(chatPlayerFilterUids) do
		if on then n += 1 end
	end
	return n
end

local function rebuildChatPlayerPicker()
	for _, child in ipairs(chatPlayerPicker:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	local list = {}
	for _, rec in pairs(playerRecords) do
		table.insert(list, rec)
	end
	table.sort(list, function(a, b)
		if (a.online == true) ~= (b.online == true) then return a.online == true end
		return string.lower(a.displayName) < string.lower(b.displayName)
	end)

	local w = math.max(180, chatPlayerPicker.AbsoluteSize.X - 12)
	local cellW = math.floor((w - 4) * 0.5)
	pickerGrid.CellSize = UDim2.fromOffset(cellW, 22)

	for i, rec in ipairs(list) do
		local active = chatPlayerFilterUids[rec.userId] == true
		local btn = styleText(Instance.new("TextButton"), active and C_BLACK or getPlayerColor(rec.userId, rec.displayName))
		btn.LayoutOrder = i
		btn.BackgroundColor3 = active and C_ORANGE or C_BLACK
		btn.Text = (active and "✓ " or "") .. rec.displayName
		btn.TextSize = 8
		btn.Font = Enum.Font.GothamBold
		btn.TextTruncate = Enum.TextTruncate.AtEnd
		btn.ZIndex = 21
		btn.Parent = chatPlayerPicker
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)
		btn.Activated:Connect(function()
			if chatPlayerFilterUids[rec.userId] then
				chatPlayerFilterUids[rec.userId] = nil
			else
				chatPlayerFilterUids[rec.userId] = true
			end
			rebuildChatPlayerPicker()
			refreshChatView()
		end)
	end

	local rows = math.ceil(#list * 0.5)
	chatPlayerPicker.CanvasSize = UDim2.fromOffset(0, rows * 26 + 8)
end

chatPlayerFilterBtn.Activated:Connect(function()
	chatPlayerPickerOpen = not chatPlayerPickerOpen
	chatPlayerPicker.Visible = chatPlayerPickerOpen
	if chatPlayerPickerOpen then
		rebuildChatPlayerPicker()
		dmScroll.Position = UDim2.fromOffset(0, 162)
		dmScroll.Size = UDim2.new(1, 0, 1, -162)
	else
		dmScroll.Position = UDim2.fromOffset(0, 52)
		dmScroll.Size = UDim2.new(1, 0, 1, -52)
	end
end)

local function syncChatFilterButtons()
	local pCount = countActivePlayerFilters()
	chatPlayerFilterBtn.Text = (pCount > 0) and string.format("PLAYERS (%d)", pCount) or "PLAYERS"
	chatPlayerFilterBtn.BackgroundColor3 = (pCount > 0) and C_ORANGE or C_PANEL
	chatPlayerFilterBtn.TextColor3 = (pCount > 0) and C_BLACK or C_WHITE

	local map = {
		{ chatAllBtn, "ALL" },
		{ chatMsgBtn, "CHAT" },
		{ chatDmBtn, "DM" },
	}
	for _, entry in ipairs(map) do
		local btn, key = entry[1], entry[2]
		local on = (chatMode == key)
		btn.BackgroundColor3 = on and C_ORANGE or C_BLACK
		btn.TextColor3 = on and C_BLACK or C_GRAY
	end
end

refreshChatView = function()
	pruneInvalidChatLogs()
	syncChatFilterButtons()

	for _, child in ipairs(dmScroll:GetChildren()) do
		if child ~= dmEmptyLbl and (child:IsA("Frame") or child:IsA("TextLabel")) then
			child:Destroy()
		end
	end

	local pFilterActive = countActivePlayerFilters() > 0
	local q = string.lower(string.match(chatSearchQuery or "", "^%s*(.-)%s*$") or "")
	local filtered = {}

	for _, item in ipairs(chatLogs) do
		local okKind = (chatMode == "ALL") or (item.kind == chatMode)
		local okPlayer = (not pFilterActive) or (item.userId > 0 and chatPlayerFilterUids[item.userId] == true)
		local okQuery = (q == "")
			or string.find(string.lower(item.sender), q, 1, true)
			or string.find(string.lower(item.text), q, 1, true)
			or string.find(string.lower(item.time), q, 1, true)

		if okKind and okPlayer and okQuery then
			table.insert(filtered, item)
		end
	end

	local availW = math.max(200, dmScroll.AbsoluteSize.X - 16)
	local totalH = 8

	for i, item in ipairs(filtered) do
		local isExp = expandedChatIds[item.id] == true
		local rowH = isExp and 54 or 24
		local playerColor = item.color or getPlayerColor(item.userId, item.sender)

		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Position = UDim2.fromOffset(4, totalH - 4)
		row.Size = UDim2.new(1, -12, 0, rowH)
		row.BackgroundColor3 = (i % 2 == 1) and C_PANEL or C_BLACK
		row.BorderSizePixel = 0
		row.ZIndex = 8
		row.Parent = dmScroll
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)
		if item.kind == "DM" then
			addHairlineBorder(row, C_ORANGE, 0.35)
		end

		local timeLbl = styleText(Instance.new("TextLabel"), C_GRAY)
		timeLbl.Position = UDim2.fromOffset(6, 3)
		timeLbl.Size = UDim2.fromOffset(48, 16)
		timeLbl.BackgroundTransparency = 1
		timeLbl.Text = item.time
		timeLbl.TextSize = 8
		timeLbl.Font = Enum.Font.GothamMedium
		timeLbl.TextXAlignment = Enum.TextXAlignment.Left
		timeLbl.ZIndex = 9
		timeLbl.Parent = row

		local senderLbl = styleText(Instance.new("TextLabel"), playerColor)
		senderLbl.Position = UDim2.fromOffset(56, 3)
		senderLbl.Size = UDim2.fromOffset(78, 16)
		senderLbl.BackgroundTransparency = 1
		senderLbl.Text = (item.kind == "DM") and ("DM " .. item.sender) or item.sender
		senderLbl.TextSize = 8
		senderLbl.Font = Enum.Font.GothamBold
		senderLbl.TextTruncate = Enum.TextTruncate.AtEnd
		senderLbl.TextXAlignment = Enum.TextXAlignment.Left
		senderLbl.ZIndex = 9
		senderLbl.Parent = row

		local bodyLbl = styleText(Instance.new("TextLabel"), C_WHITE)
		bodyLbl.Position = UDim2.fromOffset(138, 3)
		bodyLbl.Size = UDim2.new(1, -144, 0, isExp and 46 or 16)
		bodyLbl.BackgroundTransparency = 1
		bodyLbl.Text = item.text
		bodyLbl.TextSize = 8
		bodyLbl.Font = Enum.Font.GothamMedium
		bodyLbl.TextWrapped = isExp
		bodyLbl.TextTruncate = isExp and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
		bodyLbl.TextXAlignment = Enum.TextXAlignment.Left
		bodyLbl.TextYAlignment = isExp and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center
		bodyLbl.ZIndex = 9
		bodyLbl.Parent = row

		local clickBtn = Instance.new("TextButton")
		clickBtn.Size = UDim2.fromScale(1, 1)
		clickBtn.BackgroundTransparency = 1
		clickBtn.Text = ""
		clickBtn.ZIndex = 10
		clickBtn.Parent = row
		clickBtn.Activated:Connect(function()
			expandedChatIds[item.id] = (not isExp) or nil
			refreshChatView()
		end)

		totalH += rowH + 2
	end

	if #filtered == 0 then
		dmEmptyLbl.Visible = true
		dmScroll.CanvasSize = UDim2.fromOffset(0, 36)
	else
		dmEmptyLbl.Visible = false
		dmScroll.CanvasSize = UDim2.fromOffset(availW, totalH)
	end
end

chatSearchBox:GetPropertyChangedSignal("Text"):Connect(function()
	chatSearchQuery = chatSearchBox.Text or ""
	if expanded and activeMainTab == "CHAT" then
		refreshChatView()
	end
end)

local function closeInspectCard()
	activeInspectUid = nil
	combatSearchQuery = ""
	combatSearchBox.Text = ""
	inspectCard.Visible = false
	inspectSelBadge.Visible = false
	searchRow.Visible = true
	countBar.Visible = true
	listScroll.Visible = true
end

local function rebuildPlayerList()
	for _, child in ipairs(listScroll:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		recordPlayer(plr, true, true)
		local rec = playerRecords[plr.UserId]
		if rec then
			syncLeaderboardDelta(rec, plr)
		end
	end

	refreshCountBar()

	local w = math.max(240, listScroll.AbsoluteSize.X - 18)
	local cellW = math.floor((w - 6) * 0.5)
	listGrid.CellSize = UDim2.fromOffset(cellW, 56)

	local q = string.lower(string.match(searchQuery or "", "^%s*(.-)%s*$") or "")
	local list = {}
	for _, rec in pairs(playerRecords) do
		if q == ""
			or string.find(string.lower(rec.displayName), q, 1, true)
			or string.find(string.lower(rec.name), q, 1, true)
			or string.find(tostring(rec.userId), q, 1, true)
		then
			table.insert(list, rec)
		end
	end

	table.sort(list, function(a, b)
		local aOnline = a.online == true
		local bOnline = b.online == true
		if aOnline ~= bOnline then
			return aOnline
		end
		local aSel = selectedUids[a.userId] == true
		local bSel = selectedUids[b.userId] == true
		if aSel ~= bSel then
			return aSel
		end
		local aKills = a.lastKills or -1
		local bKills = b.lastKills or -1
		if aKills ~= bKills then
			return aKills > bKills
		end
		if (a.joinOrder or 0) ~= (b.joinOrder or 0) then
			return (a.joinOrder or 0) > (b.joinOrder or 0)
		end
		return string.lower(a.name) < string.lower(b.name)
	end)

	for i, rec in ipairs(list) do
		local isSel = selectedUids[rec.userId] == true

		local card = Instance.new("Frame")
		card.LayoutOrder = i
		card.BackgroundColor3 = isSel and C_PANEL or C_BLACK
		card.BorderSizePixel = 0
		card.ZIndex = 7
		card.Parent = listScroll
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
		addHairlineBorder(card, isSel and C_ORANGE or (rec.online and C_BORDER or Color3.fromRGB(52, 52, 58)), isSel and 0.1 or 0.45)

		local selectBtn = Instance.new("TextButton")
		selectBtn.Size = UDim2.new(1, -48, 1, 0)
		selectBtn.BackgroundTransparency = 1
		selectBtn.Text = ""
		selectBtn.ZIndex = 8
		selectBtn.Parent = card

		local av = Instance.new("ImageLabel")
		av.Size = UDim2.fromOffset(42, 42)
		av.Position = UDim2.fromOffset(6, 7)
		av.BackgroundColor3 = C_BLACK
		av.BorderSizePixel = 0
		av.Image = thumbCache[rec.userId] or "rbxassetid://0"
		av.ImageTransparency = rec.online and 0 or 0.45
		av.ZIndex = 9
		av.Parent = selectBtn
		Instance.new("UICorner", av).CornerRadius = UDim.new(0, 6)

		if not thumbCache[rec.userId] and not thumbFetching[rec.userId] then
			thumbFetching[rec.userId] = true
			task.spawn(function()
				local content, isReady = "", false
				pcall(function()
					content, isReady = Players:GetUserThumbnailAsync(rec.userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
				end)
				thumbFetching[rec.userId] = nil
				if content and content ~= "" and isReady then
					thumbCache[rec.userId] = content
					if av and av.Parent then av.Image = content end
				end
			end)
		end

		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(1, 0.5)
		dot.Position = UDim2.new(1, -4, 0, 16)
		dot.Size = UDim2.fromOffset(7, 7)
		dot.BackgroundColor3 = rec.online and C_ONLINE or (rec.preAdded and C_ORANGE or C_GRAY)
		dot.BorderSizePixel = 0
		dot.ZIndex = 10
		dot.Parent = selectBtn
		Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

		local nameLbl = styleText(Instance.new("TextLabel"), isSel and C_ORANGE or (rec.online and C_WHITE or C_GRAY))
		nameLbl.Position = UDim2.fromOffset(54, 7)
		nameLbl.Size = UDim2.new(1, -70, 0, 18)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Text = rec.displayName
		nameLbl.TextSize = 11
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.ZIndex = 9
		nameLbl.Parent = selectBtn

		local subText = rec.preAdded and ("PRE @" .. tostring(rec.userId))
			or ((rec.lastKills ~= nil) and string.format("@%s · %dK", rec.name, rec.lastKills) or ("@" .. rec.name))
		local idLbl = styleText(Instance.new("TextLabel"), C_GRAY)
		idLbl.Position = UDim2.fromOffset(54, 28)
		idLbl.Size = UDim2.new(1, -60, 0, 16)
		idLbl.BackgroundTransparency = 1
		idLbl.Text = subText
		idLbl.TextSize = 9
		idLbl.Font = Enum.Font.Gotham
		idLbl.TextTruncate = Enum.TextTruncate.AtEnd
		idLbl.TextXAlignment = Enum.TextXAlignment.Left
		idLbl.ZIndex = 9
		idLbl.Parent = selectBtn

		local detailBtn = styleText(Instance.new("TextButton"), isSel and C_BLACK or C_WHITE)
		detailBtn.AnchorPoint = Vector2.new(1, 0.5)
		detailBtn.Position = UDim2.new(1, -5, 0.5, 0)
		detailBtn.Size = UDim2.fromOffset(40, 26)
		detailBtn.BackgroundColor3 = isSel and C_ORANGE or C_BLACK
		detailBtn.Text = "Detail"
		detailBtn.TextSize = 8
		detailBtn.Font = Enum.Font.GothamBold
		detailBtn.ZIndex = 10
		detailBtn.Parent = card
		Instance.new("UICorner", detailBtn).CornerRadius = UDim.new(0, 6)
		addHairlineBorder(detailBtn, isSel and C_ORANGE or C_BORDER, 0.35)

		selectBtn.Activated:Connect(function()
			if selectedUids[rec.userId] then
				selectedUids[rec.userId] = nil
			else
				selectedUids[rec.userId] = true
			end
			rebuildPlayerList()
		end)

		detailBtn.Activated:Connect(function()
			activeInspectUid = rec.userId
			logFilter = "ALL"
			combatSearchQuery = ""
			combatSearchBox.Text = ""
			searchRow.Visible = false
			countBar.Visible = false
			listScroll.Visible = false
			inspectCard.Visible = true
			combatScroll.CanvasPosition = Vector2.zero
			inspectThumb.Image = thumbCache[rec.userId] or "rbxassetid://0"
			refreshInspectCard()
		end)
	end

	local rows = math.ceil(#list * 0.5)
	listScroll.CanvasSize = UDim2.fromOffset(0, rows * 62 + 14)
end

local function showPreAddFeedback(reason)
	preAddBtn.BackgroundColor3 = C_DANGER
	preAddBtn.TextColor3 = C_WHITE
	preAddBtn.Text = reason or "ERR"
	searchBoxStroke.Color = C_RED_PING
	searchBoxStroke.Transparency = 0.05
	countLbl.TextColor3 = C_RED_PING
	countLbl.Text = string.format("ADD FAILED: %s", reason or "INVALID")
	task.delay(1.4, function()
		if preAddBtn and preAddBtn.Parent then
			preAddBtn.BackgroundColor3 = C_PANEL
			preAddBtn.TextColor3 = C_ORANGE
			preAddBtn.Text = "+ @ID"
		end
		if searchBoxStroke and searchBoxStroke.Parent then
			searchBoxStroke.Color = C_BORDER
			searchBoxStroke.Transparency = 0.25
		end
		if countLbl and countLbl.Parent then
			countLbl.TextColor3 = C_GRAY
			refreshCountBar()
		end
	end)
end

preAddBtn.Activated:Connect(function()
	if isResolvingPreAdd then return end
	local raw = searchBox.Text
	isResolvingPreAdd = true
	preAddBtn.Text = "..."
	task.spawn(function()
		local uid, resolvedName, errReason = resolveTargetToUserId(raw)
		isResolvingPreAdd = false
		if not uid then
			showPreAddFeedback(errReason)
			return
		end
		preAddPlayerByUserId(uid, resolvedName)
		searchBox.Text = ""
		searchQuery = ""
		flashButton(preAddBtn, C_PANEL, C_ORANGE, 0.35)
		rebuildPlayerList()
	end)
end)

local function switchMainTab(tab)
	activeMainTab = tab
	local isHub = (tab == "HUB")
	hubFrame.Visible = isHub
	subHeader.Visible = not isHub
	playerPanel.Visible = (tab == "PLAYER")
	setPanel.Visible = (tab == "SET")
	chatPanel.Visible = (tab == "CHAT")

	if isHub then
		closeInspectCard()
		subTitleLbl.Text = ""
		syncHubSizes()
	elseif tab == "PLAYER" then
		subTitleLbl.Text = "PLAYER"
		closeInspectCard()
		rebuildPlayerList()
	elseif tab == "SET" then
		subTitleLbl.Text = "SET"
	elseif tab == "CHAT" then
		subTitleLbl.Text = "CHAT"
		hasUnreadDm = false
		chatPlayerPickerOpen = false
		chatPlayerPicker.Visible = false
		dmScroll.Position = UDim2.fromOffset(0, 52)
		dmScroll.Size = UDim2.new(1, 0, 1, -52)
		syncHubBadges()
		syncGameChatFeed()
		refreshChatView()
	end
end

hubPlayerBtn.Activated:Connect(function() switchMainTab("PLAYER") end)
hubSetBtn.Activated:Connect(function() switchMainTab("SET") end)
hubChatBtn.Activated:Connect(function() switchMainTab("CHAT") end)
hubSoonBtn.Activated:Connect(function() end)
backToHubBtn.Activated:Connect(function() switchMainTab("HUB") end)
inspectCloseBtn.Activated:Connect(closeInspectCard)

combatSearchBox:GetPropertyChangedSignal("Text"):Connect(function()
	combatSearchQuery = combatSearchBox.Text or ""
	refreshInspectCard()
end)

local function syncFilterButtons()
	local map = {
		ALL = filterAllBtn,
		KILLS = filterKillsBtn,
		DEATHS = filterDeathsBtn,
	}
	for key, btn in pairs(map) do
		local active = (logFilter == key)
		btn.BackgroundColor3 = active and C_ORANGE or C_BLACK
		btn.TextColor3 = active and C_BLACK or C_GRAY
	end
end

function refreshInspectCard()
	if not activeInspectUid or not inspectCard.Visible then return end
	local rec = playerRecords[activeInspectUid]
	if not rec then return end

	syncFilterButtons()

	local livePlr = Players:GetPlayerByUserId(rec.userId)
	if livePlr then
		syncLeaderboardDelta(rec, livePlr)
	end

	inspectDot.BackgroundColor3 = rec.online and C_ONLINE or (rec.preAdded and C_ORANGE or C_GRAY)
	inspectNameLbl.Text = rec.displayName
	inspectSelBadge.Visible = (selectedUids[rec.userId] == true)
	inspectSubLbl.Text = rec.preAdded
		and string.format("PRE-ADDED  ·  #%d", rec.userId)
		or string.format("@%s  ·  #%d", rec.name, rec.userId)

	if rec.preAdded then
		inspectTimeLbl.Text = "WAITING FOR JOIN (SEL)"
		kpiTotalVal.Text = "N/A"
		kpiSessionVal.Text = "N/A"
		kpiDeathsVal.Text = "N/A"
	else
		local playSpan = formatDuration(getPlaySeconds(rec))
		local inTxt = formatClock(rec.joinedAtWall)
		local outTxt = rec.online and "-" or formatClock(rec.leftAtWall)
		inspectTimeLbl.Text = string.format("IN %s  |  OUT %s  |  %s", inTxt, outTxt, playSpan)
		kpiTotalVal.Text = (rec.lastKills ~= nil) and tostring(rec.lastKills) or "N/A"
		kpiSessionVal.Text = tostring(rec.sessionKills or 0)
		kpiDeathsVal.Text = tostring(rec.deaths or 0)
	end

	for _, child in ipairs(combatRowsHolder:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local cq = string.lower(string.match(combatSearchQuery or "", "^%s*(.-)%s*$") or "")
	local shown = 0
	for idx, row in ipairs(rec.combatRows) do
		local typeMatch = (logFilter == "ALL")
			or (logFilter == "KILLS" and row.kind == "KILL")
			or (logFilter == "DEATHS" and row.kind == "DEATH")
		local nameMatch = (cq == "")
			or string.find(string.lower(row.counterpart), cq, 1, true)
			or string.find(string.lower(row.detail), cq, 1, true)

		if typeMatch and nameMatch then
			shown += 1
			local lineFrame = Instance.new("Frame")
			lineFrame.LayoutOrder = idx
			lineFrame.Size = UDim2.new(1, 0, 0, 20)
			lineFrame.BackgroundColor3 = (shown % 2 == 1) and C_BLACK or C_PANEL
			lineFrame.BorderSizePixel = 0
			lineFrame.ZIndex = 15
			lineFrame.Parent = combatRowsHolder
			Instance.new("UICorner", lineFrame).CornerRadius = UDim.new(0, 4)

			local tLbl = styleText(Instance.new("TextLabel"), C_GRAY)
			tLbl.Position = UDim2.new(0, 4, 0, 0)
			tLbl.Size = UDim2.new(0.21, -4, 1, 0)
			tLbl.BackgroundTransparency = 1
			tLbl.Text = row.time
			tLbl.TextSize = 8
			tLbl.Font = Enum.Font.GothamMedium
			tLbl.TextXAlignment = Enum.TextXAlignment.Left
			tLbl.ZIndex = 16
			tLbl.Parent = lineFrame

			local isKill = (row.kind == "KILL")
			local kLbl = styleText(Instance.new("TextLabel"), isKill and C_ONLINE or C_DANGER)
			kLbl.Position = UDim2.new(0.21, 0, 0, 0)
			kLbl.Size = UDim2.new(0.14, -2, 1, 0)
			kLbl.BackgroundTransparency = 1
			kLbl.Text = isKill and "KILL" or "DIED"
			kLbl.TextSize = 8
			kLbl.Font = Enum.Font.GothamBold
			kLbl.TextXAlignment = Enum.TextXAlignment.Left
			kLbl.ZIndex = 16
			kLbl.Parent = lineFrame

			local pLbl = styleText(Instance.new("TextLabel"), C_WHITE)
			pLbl.Position = UDim2.new(0.35, 0, 0, 0)
			pLbl.Size = UDim2.new(0.65, -6, 1, 0)
			pLbl.BackgroundTransparency = 1
			pLbl.Text = row.counterpart
			pLbl.TextSize = 8
			pLbl.Font = Enum.Font.GothamMedium
			pLbl.TextTruncate = Enum.TextTruncate.AtEnd
			pLbl.TextXAlignment = Enum.TextXAlignment.Left
			pLbl.ZIndex = 16
			pLbl.Parent = lineFrame
		end
	end

	if shown == 0 then
		local emptyFrame = Instance.new("Frame")
		emptyFrame.Size = UDim2.new(1, 0, 0, 22)
		emptyFrame.BackgroundTransparency = 1
		emptyFrame.ZIndex = 15
		emptyFrame.Parent = combatRowsHolder

		local eLbl = styleText(Instance.new("TextLabel"), C_GRAY)
		eLbl.Size = UDim2.fromScale(1, 1)
		eLbl.BackgroundTransparency = 1
		eLbl.Text = "NO RECORDS"
		eLbl.TextSize = 9
		eLbl.Font = Enum.Font.GothamBold
		eLbl.ZIndex = 16
		eLbl.Parent = emptyFrame
		shown = 1
	end

	local rowsH = shown * 22 + 4
	combatRowsHolder.Size = UDim2.new(1, -4, 0, rowsH)
	combatScroll.CanvasSize = UDim2.fromOffset(0, rowsH)
end

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	searchQuery = searchBox.Text or ""
	if expanded and activeMainTab == "PLAYER" then
		rebuildPlayerList()
	end
end)

Players.PlayerAdded:Connect(function(plr)
	recordPlayer(plr, true, false)
	bindCharacterDeathTracker(plr)
	refreshCountBar()
	if expanded and activeMainTab == "PLAYER" then task.defer(rebuildPlayerList) end
	if activeInspectUid == plr.UserId then refreshInspectCard() end
end)

Players.PlayerRemoving:Connect(function(plr)
	recordPlayer(plr, false, false)
	if charDeathConns[plr.UserId] then
		pcall(function() charDeathConns[plr.UserId]:Disconnect() end)
		charDeathConns[plr.UserId] = nil
	end
	if charAddedConns[plr.UserId] then
		pcall(function() charAddedConns[plr.UserId]:Disconnect() end)
		charAddedConns[plr.UserId] = nil
	end
	refreshCountBar()
	if expanded and activeMainTab == "PLAYER" then task.defer(rebuildPlayerList) end
	if activeInspectUid == plr.UserId then refreshInspectCard() end
end)

-- [5] ProximityPrompt 온/오프 전용 트리거
local function triggerPromptOnce(prompt)
	if not autoPickupEnabled then return end
	if not prompt or not prompt:IsA("ProximityPrompt") or not prompt.Enabled then return end
	local now = os.clock()
	if (promptDebounce[prompt] or 0) > now then return end
	promptDebounce[prompt] = now + 1.5
	pcall(function()
		prompt:InputHoldBegin()
		task.delay(0.15, function()
			pcall(function() prompt:InputHoldEnd() end)
		end)
	end)
end

local function getPromptPosition(prompt)
	local parent = prompt.Parent
	if not parent then return nil end
	if parent:IsA("BasePart") then return parent.Position end
	if parent:IsA("Attachment") then return parent.WorldPosition end
	if parent:IsA("Model") and parent.PrimaryPart then return parent.PrimaryPart.Position end
	return nil
end

autoPickupBtn.Activated:Connect(function()
	autoPickupEnabled = not autoPickupEnabled
	syncAutoPickupBtn()
	statusLbl.TextColor3 = autoPickupEnabled and C_ONLINE or C_GRAY
	statusLbl.Text = autoPickupEnabled and "AUTO PICKUP: ON" or "AUTO PICKUP: OFF"
end)

-- [6] SET 버튼 이벤트
delSelectedBtn.Activated:Connect(function()
	flashButton(delSelectedBtn, C_DARK_GRAY, C_WHITE, 0.35)

	local char = player.Character
	local equipped = char and char:FindFirstChildOfClass("Tool")
	if equipped then
		local toolName = equipped.Name
		pcall(function() equipped:Destroy() end)
		statusLbl.TextColor3 = C_ORANGE
		statusLbl.Text = "DELETED: " .. trimFront(toolName, 24)
		return
	end

	local bp = player:FindFirstChildOfClass("Backpack")
	local firstTool = bp and bp:FindFirstChildOfClass("Tool")
	if firstTool then
		local toolName = firstTool.Name
		pcall(function() firstTool:Destroy() end)
		statusLbl.TextColor3 = C_ORANGE
		statusLbl.Text = "DELETED: " .. trimFront(toolName, 24)
		return
	end

	statusLbl.TextColor3 = C_GRAY
	statusLbl.Text = "NO SELECTED TOOL"
end)

copyLoaderBtn.Activated:Connect(function()
	flashButton(copyLoaderBtn, C_PANEL, C_WHITE, 0.35)

	if copyText(LOADER_SCRIPT) then
		statusLbl.TextColor3 = C_ORANGE
		statusLbl.Text = "COPIED LOADER"
	else
		print(LOADER_SCRIPT)
		statusLbl.TextColor3 = C_GRAY
		statusLbl.Text = "PRINTED TO CONSOLE"
	end
end)

rejoinBtn.Activated:Connect(function()
	statusLbl.TextColor3 = C_ORANGE
	statusLbl.Text = "REJOINING SAME SERVER..."
	local ok = pcall(function()
		if game.JobId and game.JobId ~= "" then
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
		else
			TeleportService:Teleport(game.PlaceId, player)
		end
	end)
	if not ok then
		statusLbl.TextColor3 = C_GRAY
		statusLbl.Text = "REJOIN FAILED"
	end
end)

local function getPingMs()
	local ping = 0
	pcall(function()
		local item = Stats.Network.ServerStatsItem["Data Ping"]
		if item and item.GetValue then
			ping = math.floor(tonumber(item:GetValue()) or 0)
		end
	end)
	if ping <= 0 then
		pcall(function()
			ping = math.floor((player:GetNetworkPing() or 0) * 1000)
		end)
	end
	return math.max(0, ping)
end

local function getPingColor(ping)
	if ping >= 200 then return C_RED_PING end
	if ping >= 90 then return C_ORANGE end
	if ping >= 75 then return C_YELLOW end
	return C_WHITE
end

local function refreshMetrics()
	if isDestroyed or not dock.Parent then return end
	local ok, list = pcall(function() return Players:GetPlayers() end)
	local count = (ok and type(list) == "table") and #list or 0
	local ping = getPingMs()
	pingLbl.TextColor3 = getPingColor(ping)
	pingLbl.Text = string.format("%dms", ping)
	countMetricLbl.TextColor3 = C_WHITE
	countMetricLbl.Text = tostring(count)
end

local function isPrivateChannel(msg)
	local ch = msg and msg.TextChannel
	local name = string.lower(tostring(ch and ch.Name or ""))
	return string.find(name, "whisper", 1, true)
		or string.find(name, "dm", 1, true)
		or string.find(name, "private", 1, true)
		or string.find(name, "rbxwhisper", 1, true)
end

local function setMenuExpanded(open)
	expanded = open
	expandBtn.Text = expanded and "-" or "+"
	expandBtn.BackgroundColor3 = expanded and C_BTN_HI or C_WHITE
	expandBtn.TextColor3 = expanded and C_WHITE or C_BLACK
	tweenToken += 1
	local myToken = tweenToken

	if activeTween then
		activeTween:Cancel()
		activeTween = nil
	end

	local w = getDockWidth()
	local targetH = getMenuHeight()
	dock.Size = UDim2.fromOffset(w, BAR_H)
	menuWindow.Position = UDim2.new(0.5, 0, 0, BAR_H + MENU_GAP)
	menuGui.Enabled = true

	if expanded then
		menuWindow.Visible = true
		switchMainTab("HUB")
		activeTween = TweenService:Create(
			menuWindow,
			TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(w, targetH) }
		)
		activeTween:Play()
	else
		activeTween = TweenService:Create(
			menuWindow,
			TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
			{ Size = UDim2.fromOffset(w, 0) }
		)
		activeTween.Completed:Connect(function(state)
			if myToken ~= tweenToken then return end
			if state == Enum.PlaybackState.Completed and not expanded then
				menuWindow.Visible = false
			end
		end)
		activeTween:Play()
	end
end

expandBtn.Activated:Connect(function()
	setMenuExpanded(not expanded)
end)

centerBtn.Activated:Connect(function()
	if activeAlert then
		activeAlert = nil
		table.clear(alertQueue)
		refreshCenterAlert()
	end
end)

local hookedChannels = {}
local function hookTextChatMessage(msg)
	if not msg then return end
	local src = msg.TextSource
	if not src then return end

	local uid = tonumber(src.UserId) or 0
	if uid <= 0 then return end

	local plr = Players:GetPlayerByUserId(uid)
	local sender = (plr and plr.DisplayName) or src.Name
	if not sender or sender == "" then return end

	local kind = (uid ~= player.UserId and isPrivateChannel(msg)) and "DM" or "CHAT"
	pushPlayerMessage(msg.Text or "", uid, sender, kind)
end

local function bindTextChannel(ch)
	if not ch or not ch:IsA("TextChannel") or hookedChannels[ch] then return end
	hookedChannels[ch] = true
	pcall(function()
		if ch.MessageReceived then
			ch.MessageReceived:Connect(hookTextChatMessage)
		end
	end)
end

pcall(function()
	if TextChatService.MessageReceived then
		TextChatService.MessageReceived:Connect(hookTextChatMessage)
	end
	if TextChatService.SendingMessage then
		TextChatService.SendingMessage:Connect(function(msg)
			if not msg then return end
			local kind = isPrivateChannel(msg) and "DM" or "CHAT"
			pushPlayerMessage(msg.Text or "", player.UserId, player.DisplayName, kind)
		end)
	end
	local channels = TextChatService:FindFirstChild("TextChannels")
	if channels then
		for _, ch in ipairs(channels:GetDescendants()) do
			bindTextChannel(ch)
		end
		channels.DescendantAdded:Connect(bindTextChannel)
	end
end)

pcall(function()
	local ev = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
	local onMsg = ev and ev:FindFirstChild("OnMessageDoneFiltering")
	if onMsg and onMsg:IsA("RemoteEvent") then
		onMsg.OnClientEvent:Connect(function(data)
			if type(data) ~= "table" then return end
			local uid = tonumber(data.SpeakerUserId) or 0
			if uid <= 0 then return end

			local plr = Players:GetPlayerByUserId(uid)
			local sender = (plr and plr.DisplayName) or tostring(data.FromSpeaker or "")
			if sender == "" then return end

			local ch = string.lower(tostring(data.ChannelName or data.OriginalChannel or ""))
			local kind = (uid ~= player.UserId and (string.find(ch, "whisper", 1, true) or string.find(ch, "dm", 1, true))) and "DM" or "CHAT"
			pushPlayerMessage(tostring(data.Message or ""), uid, sender, kind)
		end)
	end
end)

local acc = 0
local scanAcc = 0
local inspectAcc = 0
local chatSyncAcc = 0
RunService.RenderStepped:Connect(function(dt)
	if isDestroyed then return end

	if activeAlert and os.clock() >= activeAlert.expiresAt then
		if #alertQueue > 0 then
			local nextItem = table.remove(alertQueue, 1)
			nextItem.expiresAt = os.clock() + ALERT_DURATION
			activeAlert = nextItem
		else
			activeAlert = nil
		end
		refreshCenterAlert()
	end

	acc += dt
	if acc >= 0.4 then
		acc = 0
		refreshMetrics()
	end

	inspectAcc += dt
	if inspectAcc >= 1.0 then
		inspectAcc = 0
		if expanded and activeMainTab == "PLAYER" and activeInspectUid then
			refreshInspectCard()
		end
	end

	chatSyncAcc += dt
	if chatSyncAcc >= 1.5 then
		chatSyncAcc = 0
		syncGameChatFeed()
	end

	scanAcc += dt
	if scanAcc >= 0.35 and autoPickupEnabled then
		scanAcc = 0
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root then
			for _, desc in ipairs(Workspace:GetDescendants()) do
				if desc:IsA("ProximityPrompt") and desc.Enabled then
					local pos = getPromptPosition(desc)
					if pos and (pos - root.Position).Magnitude <= AUTO_PICKUP_RADIUS then
						triggerPromptOnce(desc)
					end
				end
			end
		end
	end
end)

syncGameChatFeed()
syncHubBadges()
syncAutoPickupBtn()
refreshCountBar()
refreshMetrics()
refreshCenterAlert()
