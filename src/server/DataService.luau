--!strict
-- 플레이어 데이터 (현금 · 부품 · 레벨/XP · 전시 슬롯) 로드/저장.
--
-- 클라이언트에는 Player Attribute 로 복제한다:
--   Cash, Level, XP, XPNext, Part_Wheel, Part_Engine, Part_Spoiler, DataLoaded
-- (HUD 는 이 Attribute 들만 구독하면 된다)
--
-- Studio 에서 DataStore 를 쓰려면: 게임 설정 > 보안 > "API 서비스에 대한 Studio 액세스 사용"
-- 꺼져 있으면 기본값으로 플레이하고 저장은 건너뛴다 (경고만 출력).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

export type PlayerData = {
	Version: number,
	Cash: number,
	Level: number,
	XP: number,
	Parts: { [string]: number },
	Showroom: { any }, -- 슬롯마다 Config.CarRecord 또는 false (빈 슬롯)
	TutorialDone: boolean,
	Stats: {
		CarsSold: number,
		CarsCrushed: number,
		TotalEarned: number,
	},
}

type Profile = {
	Data: PlayerData,
	CanSave: boolean, -- 로드 실패 시 false: 기존 저장 데이터를 기본값으로 덮어쓰지 않기 위함
	Dirty: boolean,
}

local DataService = {}

local profiles: { [Player]: Profile } = {}
local loadedEvent = Instance.new("BindableEvent")
DataService.PlayerLoaded = loadedEvent.Event -- (player: Player, data: PlayerData)

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore 를 열 수 없음, 저장 없이 진행:", result)
	end
end

----------------------------------------------------------------------
-- 기본값 / 보정
----------------------------------------------------------------------
local function defaultData(): PlayerData
	local parts = {}
	for _, partId in Config.PartOrder do
		parts[partId] = 0
	end
	local showroom = table.create(Config.Showroom.SlotCount, false)
	return {
		Version = Config.DataVersion,
		Cash = Config.StartingCash,
		Level = 1,
		XP = 0,
		Parts = parts,
		Showroom = showroom,
		TutorialDone = false,
		Stats = { CarsSold = 0, CarsCrushed = 0, TotalEarned = 0 },
	}
end

-- 저장된 데이터에 새로 추가된 필드를 기본값으로 채운다
local function reconcile(target: { [any]: any }, template: { [any]: any })
	for key, value in template do
		if target[key] == nil then
			target[key] = if type(value) == "table" then table.clone(value) else value
		elseif type(value) == "table" and type(target[key]) == "table" then
			reconcile(target[key], value)
		end
	end
end

----------------------------------------------------------------------
-- DataStore 호출 (재시도)
----------------------------------------------------------------------
local MAX_ATTEMPTS = 3

local function withRetries<T>(label: string, fn: () -> T): (boolean, T | string)
	local lastErr: string = ""
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = tostring(result)
		warn(string.format("[DataService] %s 실패 (%d/%d): %s", label, attempt, MAX_ATTEMPTS, lastErr))
		-- Studio 에서 API 접근이 꺼져 있으면 재시도해도 소용없다
		if lastErr:find("StudioAccessToApisNotAllowed") or lastErr:find("403") then
			break
		end
		if attempt < MAX_ATTEMPTS then
			task.wait(attempt * 2)
		end
	end
	return false, lastErr
end

local function deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value :: any
	end
	local copy = {}
	for k, v in value :: any do
		copy[k] = deepCopy(v)
	end
	return copy :: any
end

local function keyFor(player: Player): string
	return "player_" .. player.UserId
end

----------------------------------------------------------------------
-- 복제 (Attribute + leaderstats)
----------------------------------------------------------------------
local function replicate(player: Player, data: PlayerData)
	player:SetAttribute("Cash", data.Cash)
	player:SetAttribute("Level", data.Level)
	player:SetAttribute("XP", data.XP)
	player:SetAttribute("XPNext", Config.XpForNextLevel(data.Level))
	for _, partId in Config.PartOrder do
		player:SetAttribute("Part_" .. partId, data.Parts[partId] or 0)
	end

	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		local cash = leaderstats:FindFirstChild("현금") :: IntValue?
		local level = leaderstats:FindFirstChild("레벨") :: IntValue?
		if cash then
			cash.Value = data.Cash
		end
		if level then
			level.Value = data.Level
		end
	end
end

local function createLeaderstats(player: Player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local cash = Instance.new("IntValue")
	cash.Name = "현금"
	cash.Parent = leaderstats
	local level = Instance.new("IntValue")
	level.Name = "레벨"
	level.Parent = leaderstats
	leaderstats.Parent = player
end

----------------------------------------------------------------------
-- 로드 / 저장
----------------------------------------------------------------------
local function loadPlayer(player: Player)
	local data = defaultData()
	local canSave = false

	if store then
		local activeStore = store
		local ok, result = withRetries("로드 " .. player.Name, function()
			return activeStore:GetAsync(keyFor(player))
		end)
		if ok then
			canSave = true
			if type(result) == "table" then
				reconcile(result, data :: any)
				data = result :: any
			end
		else
			warn("[DataService] 로드 실패, 이번 세션은 저장하지 않음:", player.Name)
		end
	end

	if not player.Parent then
		return -- 로드 중에 나감
	end

	profiles[player] = { Data = data, CanSave = canSave, Dirty = false }
	createLeaderstats(player)
	replicate(player, data)
	player:SetAttribute("DataLoaded", true)
	player:SetAttribute("SaveEnabled", canSave)
	loadedEvent:Fire(player, data)
end

function DataService.Save(player: Player): boolean
	local profile = profiles[player]
	if not profile or not profile.CanSave or not store then
		return false
	end
	local activeStore = store :: DataStore
	local snapshot = deepCopy(profile.Data)
	local ok = withRetries("저장 " .. player.Name, function()
		activeStore:UpdateAsync(keyFor(player), function()
			return snapshot
		end)
		return true
	end)
	if ok then
		profile.Dirty = false
	end
	return ok
end

----------------------------------------------------------------------
-- 조회
----------------------------------------------------------------------
function DataService.Get(player: Player): PlayerData?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

-- 데이터가 로드될 때까지 대기 (최대 timeout 초)
function DataService.WaitFor(player: Player, timeout: number?): PlayerData?
	local deadline = os.clock() + (timeout or 30)
	while not profiles[player] and player.Parent and os.clock() < deadline do
		task.wait(0.1)
	end
	return DataService.Get(player)
end

local function mutate(player: Player, fn: (PlayerData) -> ()): PlayerData?
	local profile = profiles[player]
	if not profile then
		return nil
	end
	fn(profile.Data)
	profile.Dirty = true
	replicate(player, profile.Data)
	return profile.Data
end

----------------------------------------------------------------------
-- 현금
----------------------------------------------------------------------
-- amount > 0 만 허용. popup=true 면 클라이언트에 +$ 연출 이벤트를 보낸다
function DataService.AddCash(player: Player, amount: number, reason: string?, popup: boolean?): number?
	assert(amount >= 0, "AddCash 는 양수만")
	local rounded = math.floor(amount + 0.5)
	local data = mutate(player, function(d)
		d.Cash += rounded
		d.Stats.TotalEarned += rounded
	end)
	if data and popup ~= false then
		Remotes.Get("CashPopup"):FireClient(player, rounded, reason)
	end
	return if data then data.Cash else nil
end

-- 잔액이 충분하면 차감하고 true
function DataService.TrySpendCash(player: Player, amount: number): boolean
	local profile = profiles[player]
	if not profile or amount < 0 or profile.Data.Cash < amount then
		return false
	end
	mutate(player, function(d)
		d.Cash -= math.floor(amount + 0.5)
	end)
	return true
end

----------------------------------------------------------------------
-- 부품
----------------------------------------------------------------------
function DataService.AddParts(player: Player, partId: string, count: number)
	assert(Config.Parts[partId], "알 수 없는 부품: " .. partId)
	mutate(player, function(d)
		d.Parts[partId] = (d.Parts[partId] or 0) + count
	end)
end

function DataService.TryUseParts(player: Player, partId: string, count: number): boolean
	local profile = profiles[player]
	if not profile or (profile.Data.Parts[partId] or 0) < count then
		return false
	end
	mutate(player, function(d)
		d.Parts[partId] -= count
	end)
	return true
end

----------------------------------------------------------------------
-- 레벨 / XP
----------------------------------------------------------------------
function DataService.AddXP(player: Player, amount: number): boolean
	local leveledUp = false
	local data = mutate(player, function(d)
		d.XP += math.floor(amount)
		while d.Level < Config.Levels.MaxLevel and d.XP >= Config.XpForNextLevel(d.Level) do
			d.XP -= Config.XpForNextLevel(d.Level)
			d.Level += 1
			leveledUp = true
		end
	end)
	if data and leveledUp then
		Remotes.Get("LevelUp"):FireClient(player, data.Level)
	end
	return leveledUp
end

----------------------------------------------------------------------
-- 전시 슬롯
----------------------------------------------------------------------
function DataService.GetShowroomSlot(player: Player, slot: number): any
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	local record = data.Showroom[slot]
	return if record then record else nil
end

-- record = Config.CarRecord, 비우려면 nil
function DataService.SetShowroomSlot(player: Player, slot: number, record: any)
	assert(slot >= 1 and slot <= Config.Showroom.SlotCount, "잘못된 전시 슬롯: " .. slot)
	mutate(player, function(d)
		d.Showroom[slot] = if record then record else false
	end)
end

function DataService.MarkTutorialDone(player: Player)
	mutate(player, function(d)
		d.TutorialDone = true
	end)
end

----------------------------------------------------------------------
-- 시작
----------------------------------------------------------------------
function DataService.Start()
	Players.PlayerAdded:Connect(function(player)
		task.spawn(loadPlayer, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		DataService.Save(player)
		profiles[player] = nil
	end)

	-- 자동 저장
	task.spawn(function()
		while true do
			task.wait(Config.AutoSaveInterval)
			for player, profile in profiles do
				if profile.Dirty then
					task.spawn(DataService.Save, player)
				end
			end
		end
	end)

	-- 서버 종료 시 전원 저장
	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				DataService.Save(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
