--[[
	MatchService
	Classic Tag lobbies. Players queue for a 1v1 or a 4, 6 or 8 player match; when a queue
	fills, everyone sees the role spin, one random player becomes the tagger and
	the round starts in its own copy of the map.

	  * One tagger per match. Tagging a runner passes it on (no instant tag-backs).
	  * Every player's total time as the tagger is tracked; at the end, the least
	    time ranks first and the top places win GraviCoins (ModeConfig placeRewards,
	    or the lobby's own placeRewards: a 1v1 only pays the winner).
	    The starting tagger gets firstTaggerCredit seconds taken off their total.
	  * The tagger is faster in smaller lobbies (ModeConfig lobbies[].taggerSpeed),
	    exposed to the client movement code as the SpeedMultiplier attribute.
	  * Tags are detected here by distance; nothing is trusted from the client.
	  * Free practice: a solo session in the player's own copy of the map, with no
	    tagger, timer or rewards. It uses the same arena slots as matches. Players
	    can stay queued while practicing; when their match fills they are pulled
	    out of practice for the role spin.

	Client messages go through the MatchEvent remote as (kind, data):
	  Queue, QueueLeft, Spin, Start, Tagged, Board, End, Cancelled
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GraviTag = ReplicatedStorage:WaitForChild("GraviTag")
local ModeConfig = require(GraviTag.Config.ModeConfig)

local CosmeticService = require(script.Parent.CosmeticService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local RateLimiter = require(script.Parent.RateLimiter)

local SPIN_TIME = 7 -- role spin + reveal before the round starts
local END_TIME = 5 -- results shown before everyone returns to the lobby
local ARENA_SPACING = 300 -- each simultaneous match plays in its own copy of the map
local TICK = 0.1

local IS_STUDIO = RunService:IsStudio()
local TAGGER_COLOR = Color3.fromRGB(255, 80, 40)

local MatchService = {}

local matchEvent: RemoteEvent
local queues = {} -- [modeId:size] = { mode, lobby, players, since }
local matches = {} -- set of active matches
local matchOf = {} -- [Player] = match
local queueOf = {} -- [Player] = queue
local usedSlots = {} -- [arena slot] = true

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function minPlayers(): number
	return if IS_STUDIO then 1 else 2
end

local function lobbyFor(mode, size: any)
	for _, lobby in mode.lobbies or {} do
		if lobby.size == size then
			return lobby
		end
	end
	return nil
end

-- Arenas --------------------------------------------------------------------------

-- Slot 0 is the map itself; extra simultaneous matches get offset clones.
local function acquireArena(mode): (Model?, number?)
	local maps = Workspace:FindFirstChild("Maps")
	local template = maps and maps:FindFirstChild(mode.map)
	if not template then
		return nil, nil
	end
	local slot = 0
	while usedSlots[slot] do
		slot += 1
	end
	usedSlots[slot] = true
	if slot == 0 then
		return template, slot
	end
	local arena = template:Clone()
	arena.Name = mode.map .. "_" .. slot
	arena:PivotTo(template:GetPivot() + Vector3.new(0, 0, ARENA_SPACING * slot))
	arena.Parent = maps
	return arena, slot
end

local function releaseArena(match)
	if match.slot == nil then
		return
	end
	usedSlots[match.slot] = nil
	if match.slot ~= 0 and match.arena then
		match.arena:Destroy()
	end
	match.slot = nil
end

-- Placement -----------------------------------------------------------------------

-- Teleport, and tell the client which way to face (its camera drives body facing).
local function placeAt(character: Model, target: CFrame)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
	end
	character:PivotTo(target)
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		player:SetAttribute("GT_SpawnLook", target.LookVector)
		player:SetAttribute("GT_SpawnSerial", (player:GetAttribute("GT_SpawnSerial") or 0) + 1)
	end
end

-- Spawn furthest from every other player already placed in this match.
local function pickSpawn(player: Player, match): BasePart?
	local spawns = {}
	local folder = match.arena:FindFirstChild("Spawns")
	for _, child in if folder then folder:GetChildren() else {} do
		if child:IsA("BasePart") then
			table.insert(spawns, child)
		end
	end
	if #spawns == 0 then
		return nil
	end
	local others = {}
	for _, other in match.players do
		local root = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if root and other:GetAttribute("InMatch") then
			table.insert(others, root.Position)
		end
	end
	if #others == 0 then
		return spawns[math.random(#spawns)]
	end
	local best, bestScore = nil, -math.huge
	for _, spawn in spawns do
		local nearest = math.huge
		for _, position in others do
			nearest = math.min(nearest, (spawn.Position - position).Magnitude)
		end
		if nearest > bestScore then
			best, bestScore = spawn, nearest
		end
	end
	return best
end

local function sendToArena(player: Player, match): boolean
	local character = player.Character
	if not character or not match.arena then
		return false
	end
	local spawn = pickSpawn(player, match)
	if not spawn then
		warn("[Match] no spawns in " .. match.arena.Name)
		return false
	end
	-- stand upright on the pad: outer spawns face the middle of the map, spawns
	-- close to the middle face outward so nobody starts staring at the core
	local center = match.arena:GetPivot().Position
	local position = spawn.Position + Vector3.new(0, 4, 0)
	local flatCenter = Vector3.new(center.X, position.Y, center.Z)
	local offset = position - flatCenter
	local lookTarget
	if offset.Magnitude < 1 then
		lookTarget = position + Vector3.new(0, 0, -1)
	elseif offset.Magnitude < 24 then
		lookTarget = position + offset.Unit
	else
		lookTarget = flatCenter
	end
	placeAt(character, CFrame.lookAt(position, lookTarget))
	return true
end

-- Roles ---------------------------------------------------------------------------

-- Freezes a player in place (the tagger before release). The GT_Held attribute also
-- tells their client to ignore every action input (InputController) until released.
local function setHeld(player: Player, held: boolean)
	player:SetAttribute("GT_Held", if held then true else nil)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = held
	end
end

local function setHighlight(player: Player, on: boolean)
	local character = player.Character
	if not character then
		return
	end
	local existing = character:FindFirstChild("GT_TaggerHighlight")
	if on and not existing then
		local highlight = Instance.new("Highlight")
		highlight.Name = "GT_TaggerHighlight"
		highlight.FillColor = TAGGER_COLOR
		highlight.FillTransparency = 0.6
		highlight.OutlineColor = Color3.fromRGB(255, 150, 100)
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = character
	elseif not on and existing then
		existing:Destroy()
	end
end

local function applyRoles(match)
	if match.everTagger then
		match.everTagger[match.tagger] = true -- anyone who was ever IT loses the untouchable XP bonus
	end
	for _, player in match.players do
		local isTagger = player == match.tagger
		player:SetAttribute("MatchRole", if isTagger then "Tagger" else "Runner")
		player:SetAttribute("SpeedMultiplier", if isTagger then match.lobby.taggerSpeed else nil)
		setHighlight(player, isTagger)
	end
end

local function fire(match, kind: string, data)
	for _, player in match.players do
		matchEvent:FireClient(player, kind, data)
	end
end

-- Add the current tagger's running time to their total.
local function bankTaggerTime(match, now: number)
	if match.taggerSince then
		match.taggerTime[match.tagger] = (match.taggerTime[match.tagger] or 0) + now - match.taggerSince
		match.taggerSince = now
	end
end

-- Banked time minus any credit, never below zero. This is what players are ranked by.
local function effectiveTime(match, player: Player): number
	return math.max(0, (match.taggerTime[player] or 0) - (match.credit[player] or 0))
end

-- Raw totals so far plus each player's credit; the client adds the current
-- tagger's live time since taggerSince and subtracts the credit itself.
local function boardPayload(match)
	local board = {}
	for _, player in match.players do
		table.insert(board, {
			userId = player.UserId,
			name = player.DisplayName,
			time = match.taggerTime[player] or 0,
			credit = match.credit[player] or 0,
		})
	end
	return board
end

local function sendToLobby(player: Player)
	player:SetAttribute("RoundOver", nil)
	player:SetAttribute("InMatch", false)
	player:SetAttribute("MatchMode", nil)
	player:SetAttribute("MatchRole", nil)
	player:SetAttribute("SpeedMultiplier", nil)
	setHeld(player, false)
	setHighlight(player, false)
	local lobbySpawn = Workspace:FindFirstChild("SpawnLocation")
	if player.Character and lobbySpawn then
		placeAt(player.Character, lobbySpawn.CFrame + Vector3.new(0, 4, 0))
	end
end

-- Match lifecycle -----------------------------------------------------------------

local function closeMatch(match)
	if not matches[match] then
		return
	end
	matches[match] = nil
	for _, player in match.players do
		matchOf[player] = nil
		sendToLobby(player)
	end
	releaseArena(match)
end

local function cancelMatch(match, message: string)
	fire(match, "Cancelled", { message = message })
	closeMatch(match)
end

local function beginRound(match)
	if not matches[match] then
		return
	end
	if #match.players < minPlayers() then
		cancelMatch(match, "Not enough players - match cancelled")
		return
	end
	local arena, slot = acquireArena(match.mode)
	if not arena then
		cancelMatch(match, "Map unavailable")
		return
	end
	match.arena, match.slot = arena, slot
	match.phase = "Play"
	match.releaseAt = serverNow() + match.mode.releaseDelay
	match.roundLength = match.lobby.roundLength or match.mode.roundLength -- 1v1 rounds are shorter
	match.endsAt = match.releaseAt + match.roundLength
	match.taggerTime = {}
	match.credit = { [match.tagger] = match.mode.firstTaggerCredit or 0 }
	match.tagsMade = {} -- [Player] = tags this round (XP)
	match.everTagger = {} -- [Player] = true once they've been the tagger (XP)

	-- runners first, then the tagger on the spawn furthest from all of them
	for _, player in match.players do
		player:SetAttribute("MatchMode", match.mode.id)
		if player ~= match.tagger then
			sendToArena(player, match)
			player:SetAttribute("InMatch", true)
		end
	end
	sendToArena(match.tagger, match)
	match.tagger:SetAttribute("InMatch", true)
	applyRoles(match)
	setHeld(match.tagger, true)

	fire(match, "Start", {
		releaseAt = match.releaseAt,
		endsAt = match.endsAt,
		taggerUserId = match.tagger.UserId,
		taggerName = match.tagger.DisplayName,
		size = match.lobby.size,
		taggerSpeed = match.lobby.taggerSpeed,
		placeRewards = match.lobby.placeRewards or match.mode.placeRewards,
		finishReward = match.mode.finishReward or 0,
		board = boardPayload(match),
	})
end

local function startMatch(queue, count: number)
	local players = {}
	for _ = 1, count do
		local player = table.remove(queue.players, 1)
		queueOf[player] = nil
		local session = matchOf[player]
		if session and session.practice then -- practicing while queued: end it before the spin
			matchOf[player] = nil
			matches[session] = nil
			releaseArena(session)
			sendToLobby(player)
		end
		table.insert(players, player)
	end
	queue.since = if #queue.players > 0 then os.clock() else nil
	for _, player in queue.players do
		matchEvent:FireClient(player, "Queue", { size = queue.lobby.size, count = #queue.players })
	end

	local match = {
		mode = queue.mode,
		lobby = queue.lobby,
		players = players,
		phase = "Spin",
		immuneUntil = {},
	}
	matches[match] = true
	local taggerIndex = math.random(#players)
	match.tagger = players[taggerIndex]

	local names, userIds = {}, {}
	for index, player in players do
		matchOf[player] = match
		names[index] = player.DisplayName
		userIds[index] = player.UserId
	end
	fire(match, "Spin", {
		names = names,
		userIds = userIds,
		taggerIndex = taggerIndex,
		duration = SPIN_TIME,
		size = match.lobby.size,
		taggerSpeed = match.lobby.taggerSpeed,
		firstTaggerCredit = match.mode.firstTaggerCredit or 0,
	})
	task.delay(SPIN_TIME, beginRound, match)
end

-- Rank by time as tagger (least first), pay out by place, and record stats.
local function endRound(match)
	match.phase = "End"
	bankTaggerTime(match, match.endsAt)
	local function tenths(player)
		return math.floor(effectiveTime(match, player) * 10)
	end
	local ranked = table.clone(match.players)
	table.sort(ranked, function(a, b)
		return tenths(a) < tenths(b)
	end)

	local results = {}
	local place = 0
	for index, player in ranked do
		if index == 1 or tenths(player) > tenths(ranked[index - 1]) then
			place = index -- tied times share a place
		end
		-- GraviCoins and XP, with pass / boost bonuses and level-ups (ProgressionService)
		local rewards = ProgressionService.AwardRound(player, {
			baseCoins = ((match.lobby.placeRewards or match.mode.placeRewards)[place] or 0) + (match.mode.finishReward or 0),
			place = place,
			tags = match.tagsMade[player] or 0,
			untouchable = not match.everTagger[player],
			seconds = match.roundLength,
		})
		table.insert(results, {
			userId = player.UserId,
			name = player.DisplayName,
			time = effectiveTime(match, player),
			place = place,
			coins = if rewards then rewards.coins else 0,
		})
		if rewards then
			matchEvent:FireClient(player, "Rewards", rewards)
		end
		setHeld(player, false)
		player:SetAttribute("RoundOver", true) -- emotes allowed on the results screen
		PlayerDataService.Mutate(player, function(data)
			data.stats.rounds += 1
			if place == 1 then
				data.stats.wins += 1
			end
		end)
	end
	fire(match, "End", { results = results, hold = END_TIME })
	task.delay(END_TIME, closeMatch, match)
end

local function passTag(match, newTagger: Player, now: number)
	local oldTagger = match.tagger
	local victimRoot = newTagger.Character and newTagger.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if victimRoot then
		CosmeticService.PlayTagFX(match.players, oldTagger, victimRoot.Position)
	end
	bankTaggerTime(match, now)
	match.immuneUntil[oldTagger] = now + match.mode.tagBackImmunity
	match.tagger = newTagger
	applyRoles(match)
	match.tagsMade[oldTagger] = (match.tagsMade[oldTagger] or 0) + 1
	PlayerDataService.Mutate(oldTagger, function(data)
		data.stats.tags += 1
	end)
	fire(match, "Tagged", {
		taggerUserId = newTagger.UserId,
		taggerName = newTagger.DisplayName,
		byUserId = oldTagger.UserId,
		byName = oldTagger.DisplayName,
		immunity = match.mode.tagBackImmunity,
		board = boardPayload(match),
		taggerSince = match.taggerSince,
	})
end

local function checkTags(match, now: number)
	local character = match.tagger.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	for _, player in match.players do
		if player ~= match.tagger and (match.immuneUntil[player] or 0) <= now then
			local other = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if other and (other.Position - root.Position).Magnitude <= match.mode.tagRange then
				passTag(match, player, now)
				return
			end
		end
	end
end

local function update()
	local now = serverNow()
	for match in matches do
		if match.phase ~= "Play" then
			continue
		end
		if not match.released and now >= match.releaseAt then
			match.released = true
			match.taggerSince = match.releaseAt -- tagger time only counts once they can move
			for _, player in match.players do
				setHeld(player, false)
			end
		end
		if now >= match.endsAt then
			endRound(match)
		elseif match.released then
			checkTags(match, now)
		end
	end

	-- Studio only: start a partly filled queue so matches can be tested solo
	if IS_STUDIO then
		for _, queue in queues do
			if queue.since and #queue.players > 0 and os.clock() - queue.since >= ModeConfig.StudioQuickStart then
				startMatch(queue, #queue.players)
			end
		end
	end
end

-- Queues --------------------------------------------------------------------------

local function broadcastQueue(queue)
	local startsAt = if IS_STUDIO and queue.since
		then serverNow() + ModeConfig.StudioQuickStart - (os.clock() - queue.since)
		else nil
	for _, player in queue.players do
		matchEvent:FireClient(player, "Queue", {
			size = queue.lobby.size,
			count = #queue.players,
			studioStartsAt = startsAt,
		})
	end
end

local function leaveQueue(player: Player): boolean
	local queue = queueOf[player]
	if not queue then
		return false
	end
	queueOf[player] = nil
	local index = table.find(queue.players, player)
	if index then
		table.remove(queue.players, index)
	end
	if #queue.players == 0 then
		queue.since = nil
	end
	broadcastQueue(queue)
	return true
end

local function removeFromMatch(player: Player)
	local match = matchOf[player]
	if not match then
		return
	end
	matchOf[player] = nil
	if match.practice then
		matches[match] = nil
		releaseArena(match)
		return
	end
	local index = table.find(match.players, player)
	if index then
		table.remove(match.players, index)
	end
	match.immuneUntil[player] = nil
	if match.phase == "End" then
		return
	end
	if #match.players < minPlayers() then
		cancelMatch(match, "Not enough players left - match ended")
		return
	end
	if match.tagger == player then
		if match.taggerSince then
			match.taggerSince = serverNow() -- the leaver's time no longer matters
		end
		match.tagger = match.players[math.random(#match.players)]
		if match.phase == "Play" then
			applyRoles(match)
			fire(match, "Tagged", {
				taggerUserId = match.tagger.UserId,
				taggerName = match.tagger.DisplayName,
				reason = "left",
				board = boardPayload(match),
				taggerSince = match.taggerSince,
			})
		end
	elseif match.phase == "Play" then
		fire(match, "Board", { board = boardPayload(match), taggerSince = match.taggerSince })
	end
end

-- Public API ------------------------------------------------------------------------

function MatchService.Join(player: Player, modeId: any, size: any): (boolean, string)
	local mode = typeof(modeId) == "string" and ModeConfig.ById[modeId]
	if not mode then
		return false, "Unknown mode"
	end
	if not mode.available then
		return false, "This mode is coming soon"
	end
	local lobby = lobbyFor(mode, size)
	if not lobby then
		return false, "Pick a lobby size"
	end
	if matchOf[player] and not matchOf[player].practice then
		return false, "You're already in a match"
	end
	leaveQueue(player)

	local key = mode.id .. ":" .. lobby.size
	local queue = queues[key]
	if not queue then
		queue = { mode = mode, lobby = lobby, players = {} }
		queues[key] = queue
	end
	table.insert(queue.players, player)
	queueOf[player] = queue
	queue.since = queue.since or os.clock()

	if #queue.players >= lobby.size then
		startMatch(queue, lobby.size)
	else
		broadcastQueue(queue)
	end
	return true, "Waiting for players"
end

function MatchService.StartPractice(player: Player): (boolean, string)
	local mode = ModeConfig.ById.Practice
	if not mode or not mode.available then
		return false, "Practice is unavailable"
	end
	if matchOf[player] then
		return false, "You're already in a match"
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, "Wait until you respawn"
	end
	local arena, slot = acquireArena(mode)
	if not arena then
		return false, "Map unavailable"
	end
	local session = { mode = mode, players = { player }, phase = "Practice", practice = true, arena = arena, slot = slot }
	matches[session] = true
	matchOf[player] = session
	player:SetAttribute("MatchMode", mode.id)
	sendToArena(player, session)
	player:SetAttribute("InMatch", true)
	if queueOf[player] then
		return true, "Practicing while you wait - you'll be pulled in when your match is ready"
	end
	return true, "Free practice - press M to leave"
end

function MatchService.LeaveQueue(player: Player): (boolean, string)
	if not leaveQueue(player) then
		return false, "You're not in a queue"
	end
	matchEvent:FireClient(player, "QueueLeft")
	return true, "Left the queue"
end

-- Leaving practice keeps you in any queue you joined; cancel that from the PLAY screen.
function MatchService.Leave(player: Player): (boolean, string)
	removeFromMatch(player)
	sendToLobby(player)
	return true, "Back in the lobby"
end

function MatchService.Init(remotes: Folder)
	matchEvent = remotes.MatchEvent

	remotes.JoinMode.OnServerInvoke = function(player, modeId, size)
		if not RateLimiter.allow(player, "join", 1) then
			return { ok = false, message = "Slow down" }
		end
		local ok, message = MatchService.Join(player, modeId, size)
		return { ok = ok, message = message }
	end
	remotes.StartPractice.OnServerInvoke = function(player)
		if not RateLimiter.allow(player, "practice", 1) then
			return { ok = false, message = "Slow down" }
		end
		local ok, message = MatchService.StartPractice(player)
		return { ok = ok, message = message }
	end
	remotes.LeaveQueue.OnServerInvoke = function(player)
		if not RateLimiter.allow(player, "leaveQueue", 0.5) then
			return { ok = false, message = "Slow down" }
		end
		local ok, message = MatchService.LeaveQueue(player)
		return { ok = ok, message = message }
	end
	remotes.ReturnToLobby.OnServerInvoke = function(player)
		if not RateLimiter.allow(player, "leave", 1) then
			return { ok = false, message = "Slow down" }
		end
		local ok, message = MatchService.Leave(player)
		return { ok = ok, message = message }
	end

	-- Respawning mid-match puts you back in your arena, not in the lobby.
	local function hookPlayer(player: Player)
		player:SetAttribute("InMatch", false)
		player.CharacterAdded:Connect(function(character)
			local match = matchOf[player]
			if not match or (match.phase ~= "Play" and match.phase ~= "Practice") then
				return
			end
			character:WaitForChild("HumanoidRootPart", 10)
			task.wait()
			if matchOf[player] ~= match or not matches[match] then
				return
			end
			sendToArena(player, match)
			setHighlight(player, player == match.tagger)
			if player == match.tagger and not match.released then
				setHeld(player, true)
			end
		end)
	end
	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in Players:GetPlayers() do
		hookPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		leaveQueue(player)
		removeFromMatch(player)
	end)

	task.spawn(function()
		while true do
			task.wait(TICK)
			update()
		end
	end)
end

return MatchService
