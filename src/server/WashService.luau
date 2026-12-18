--!strict
-- 세차: 차 표면에 오염 덩어리(Part)를 붙이고, 워터건 명중을 검증해서 터뜨리고 보상한다.
--   · 덩어리는 DirtHitsToPop 번 맞으면 터진다. 맞을 때마다 쪼그라들고 밝아진다.
--   · 터질 때마다 즉시 +$ (연속으로 터뜨리면 콤보 보너스), 전부 터뜨리면 완료 보너스.
--   · 터뜨릴수록 차체 색이 칙칙한 흙색 → 원래 도장색으로 돌아온다.
--
-- 클라이언트는 "이 덩어리를 맞혔다"만 보낸다. 소유자 · 거리 · 빈도는 서버가 검사한다.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local CarService = require(script.Parent:WaitForChild("CarService"))

local DIRT_TAG = "Dirt"
local W = Config.Wash

export type WashSummary = {
	WashCash: number,
	Bonus: number,
	Total: number,
	Seconds: number,
	Popped: number,
}

type Session = {
	Car: CarService.ActiveCar,
	Total: number,
	Popped: number,
	WashCash: number,
	StartedAt: number,
	Combo: number,
	LastPopAt: number,
	RecentHits: { number },
	Completed: boolean,
}

local WashService = {}

local sessions: { [Player]: Session } = {}
local lastHitAt: { [BasePart]: number } = {}
local completedEvent = Instance.new("BindableEvent")
WashService.Completed = completedEvent.Event -- (player: Player, summary: WashSummary)

local rng = Random.new()

local MUD_COLORS = {
	Color3.fromRGB(92, 66, 42),
	Color3.fromRGB(110, 80, 50),
	Color3.fromRGB(78, 60, 40),
	Color3.fromRGB(120, 95, 60),
}
local CLEAN_BODY_COLOR = Color3.fromRGB(196, 200, 206) -- 세차 후 드러나는 원래 색 (바랜 은색)

----------------------------------------------------------------------
-- 오염 덩어리 배치
----------------------------------------------------------------------
local function spawnDirt(car: CarService.ActiveCar, count: number): number
	local model = car.Model
	local folder = Instance.new("Folder")
	folder.Name = "Dirt"
	folder.Parent = model

	local boxCf, boxSize = model:GetBoundingBox()
	local center = boxCf.Position
	local floorY = center.Y - boxSize.Y / 2

	local carParts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(carParts, d)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = carParts

	local placed: { Vector3 } = {}
	local attempts = 0
	while #placed < count and attempts < count * 25 do
		attempts += 1
		-- 차를 둘러싼 반구에서 차 중심을 향해 쏴서 표면 점을 찾는다 (옆면 · 보닛 · 트렁크 위주)
		local yaw = rng:NextNumber(0, math.pi * 2)
		local pitch = math.rad(rng:NextNumber(-5, 65))
		local dir = Vector3.new(math.cos(pitch) * math.sin(yaw), math.sin(pitch), math.cos(pitch) * math.cos(yaw))
		local target = center
			+ Vector3.new(rng:NextNumber(-0.3, 0.3) * boxSize.X, 0, rng:NextNumber(-0.4, 0.4) * boxSize.Z)
		local origin = target + dir * boxSize.Magnitude
		local result = workspace:Raycast(origin, target - origin, params)
		local reachable = result ~= nil
			and result.Instance.Name ~= "Wheel"
			and result.Position.Y > floorY + 1.2
			-- 눈높이보다 높은 윗면(지붕)은 땅에서 겨눌 수 없으니 뺀다
			and not (result.Normal.Y > 0.5 and result.Position.Y > floorY + W.DirtMaxTopHeight)
		if result and reachable then
			local ok = true
			for _, p in placed do
				if (p - result.Position).Magnitude < W.DirtMinSpacing then
					ok = false
					break
				end
			end
			if ok then
				table.insert(placed, result.Position)
				local d = rng:NextNumber(W.DirtSize.Min, W.DirtSize.Max)
				local blob = Instance.new("Part")
				blob.Name = "DirtBlob"
				blob.Shape = Enum.PartType.Ball
				blob.Size = Vector3.new(d, d, d)
				-- 표면에 반쯤 묻히게
				blob.CFrame = CFrame.new(result.Position + result.Normal * d * 0.18)
				blob.Color = MUD_COLORS[rng:NextInteger(1, #MUD_COLORS)]
				blob.Material = Enum.Material.Ground
				blob.Anchored = true
				blob.CanCollide = false
				blob.CanTouch = false
				blob.CanQuery = true
				blob.CastShadow = false
				blob:SetAttribute("OwnerUserId", car.Owner.UserId)
				blob:SetAttribute("Hp", W.DirtHitsToPop)
				blob:SetAttribute("BaseSize", d)
				CollectionService:AddTag(blob, DIRT_TAG)
				blob.Parent = folder
			end
		end
	end
	return #placed
end

----------------------------------------------------------------------
-- 명중 처리
----------------------------------------------------------------------
local function rateLimited(session: Session, now: number): boolean
	local hits = session.RecentHits
	while hits[1] and now - hits[1] > 1 do
		table.remove(hits, 1)
	end
	if #hits >= W.ServerMaxHitsPerSecond then
		return true
	end
	table.insert(hits, now)
	return false
end

local function complete(player: Player, session: Session)
	session.Completed = true
	local bonus = W.CompletionBonus
	DataService.AddCash(player, bonus, "세차 완료", true)
	DataService.AddXP(player, W.CompletionXp)
	local summary: WashSummary = {
		WashCash = session.WashCash,
		Bonus = bonus,
		Total = session.WashCash + bonus,
		Seconds = math.floor(os.clock() - session.StartedAt + 0.5),
		Popped = session.Popped,
	}
	CarService.ApplyPaint(session.Car.Model, CLEAN_BODY_COLOR)
	Remotes.Get("WashComplete"):FireClient(player, summary)
	completedEvent:Fire(player, summary)
end

local function pop(player: Player, session: Session, dirt: BasePart)
	local now = os.clock()
	if now - session.LastPopAt <= W.ComboWindow then
		session.Combo = math.min(session.Combo + 1, W.ComboMaxSteps + 1)
	else
		session.Combo = 1
	end
	session.LastPopAt = now

	local cash = W.CashPerDirt + (session.Combo - 1) * W.ComboBonusPerStep
	DataService.AddCash(player, cash, "세차", false) -- +$ 는 월드 연출로 보여 주므로 HUD 팝업은 끈다
	DataService.AddXP(player, W.XpPerDirt)

	session.WashCash += cash
	session.Popped += 1
	local car = session.Car
	car.Record.Wash = session.Popped / session.Total

	-- 터뜨린 만큼 차체 색이 돌아온다
	CarService.ApplyPaint(car.Model, Config.CarModel.DirtyBodyColor:Lerp(CLEAN_BODY_COLOR, car.Record.Wash))

	Remotes.Get("DirtPopped"):FireAllClients(dirt.Position, cash, session.Combo, player.UserId)
	Remotes.Get("WashProgress"):FireClient(player, session.Popped, session.Total)
	lastHitAt[dirt] = nil
	dirt:Destroy()

	if session.Popped >= session.Total then
		complete(player, session)
	end
end

local function onHit(player: Player, rawDirt: unknown)
	-- 클라이언트가 보낸 값은 무엇이든 올 수 있으니 타입부터 확인한다
	if typeof(rawDirt) ~= "Instance" then
		return
	end
	local instance = rawDirt :: Instance
	if not instance:IsA("BasePart") or not instance.Parent then
		return
	end
	local dirt = instance :: BasePart
	if not CollectionService:HasTag(dirt, DIRT_TAG) or dirt:GetAttribute("OwnerUserId") ~= player.UserId then
		return
	end
	local session = sessions[player]
	if not session or session.Completed then
		return
	end

	local now = os.clock()
	if rateLimited(session, now) then
		return
	end
	-- 같은 덩어리 연타 간격 (클라 간격의 70% 미만이면 무시)
	local last = lastHitAt[dirt]
	if last and now - last < W.HitInterval * 0.7 then
		return
	end

	-- 거리 검사
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or (root.Position - dirt.Position).Magnitude > W.WaterGunRange + 6 then
		return
	end
	lastHitAt[dirt] = now

	local hp = (dirt:GetAttribute("Hp") :: number) - 1
	dirt:SetAttribute("Hp", hp)
	if hp <= 0 then
		pop(player, session, dirt)
		return
	end

	-- 맞을 때마다 쪼그라들고 젖어서 밝아진다
	local base = dirt:GetAttribute("BaseSize") :: number
	local ratio = 0.5 + 0.5 * hp / W.DirtHitsToPop
	local size = base * ratio
	TweenService:Create(dirt, TweenInfo.new(0.08, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = Vector3.new(size, size, size),
		Color = dirt.Color:Lerp(Color3.fromRGB(170, 150, 120), 0.35),
	}):Play()
end

----------------------------------------------------------------------
-- 공개 API
----------------------------------------------------------------------
-- 차에 오염을 붙이고 세차를 시작한다. 실제로 붙은 덩어리 개수를 돌려준다.
function WashService.Begin(player: Player, car: CarService.ActiveCar): number
	WashService.End(player)
	local carType = Config.CarTypes[car.Record.TypeId]
	local count = Config.RollRange(carType.DirtCount, rng)
	local placed = spawnDirt(car, count)
	sessions[player] = {
		Car = car,
		Total = placed,
		Popped = 0,
		WashCash = 0,
		StartedAt = os.clock(),
		Combo = 0,
		LastPopAt = 0,
		RecentHits = {},
		Completed = placed == 0,
	}
	Remotes.Get("WashProgress"):FireClient(player, 0, placed)
	return placed
end

function WashService.End(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	local folder = session.Car.Model:FindFirstChild("Dirt")
	if folder then
		for _, d in folder:GetChildren() do
			lastHitAt[d :: BasePart] = nil
		end
		folder:Destroy()
	end
end

function WashService.IsWashing(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and not session.Completed
end

function WashService.Init()
	Remotes.Get("WashHit").OnServerEvent:Connect(onHit)
	Players.PlayerRemoving:Connect(function(player)
		WashService.End(player)
	end)
end

return WashService
