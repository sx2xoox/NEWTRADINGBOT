--!strict
-- 폐차장 복원 제국 (Junkyard Restoration Empire) - 게임 밸런스/데이터 테이블
-- 서버와 클라이언트가 함께 읽는 공용 설정. 숫자 조정은 여기서만 한다.

local Config = {}

----------------------------------------------------------------------
-- 기본값 / 저장
----------------------------------------------------------------------
Config.StartingCash = 1000
Config.DataStoreName = "JRE_PlayerData_v1"
Config.DataVersion = 1
Config.AutoSaveInterval = 60 -- 초

----------------------------------------------------------------------
-- 차종
--  BuyPrice  : 인수가 범위 (즉시 구매/경매 시작가 기준)
--  SellPrice : 완전 복원 시 판매가 범위. 차마다 이 범위 안에서 "잠재 가치"가 정해진다.
--  DirtCount : 세차 시 붙는 오염 덩어리 Part 개수 범위
----------------------------------------------------------------------
export type Range = { Min: number, Max: number }

export type CarType = {
	Id: string,
	DisplayName: string,
	UnlockLevel: number,
	BuyPrice: Range,
	SellPrice: Range?, -- nil 이면 판매 불가 (SCRAP)
	DirtCount: Range,
	Crushable: boolean,
	CrushYield: Range?, -- 압축 시 회수되는 부품 개수
	BaseColor: Color3,
	AuctionWeight: number, -- 경매 매물 등장 가중치
}

Config.CarTypes = {
	Scrap = {
		Id = "Scrap",
		DisplayName = "부품용 똥차 (SCRAP)",
		UnlockLevel = 1,
		BuyPrice = { Min = 150, Max = 200 },
		SellPrice = nil,
		DirtCount = { Min = 0, Max = 0 },
		Crushable = true,
		CrushYield = { Min = 2, Max = 4 },
		BaseColor = Color3.fromRGB(122, 86, 60),
		AuctionWeight = 3,
	},
	Sedan = {
		Id = "Sedan",
		DisplayName = "세단",
		UnlockLevel = 1,
		BuyPrice = { Min = 400, Max = 700 },
		SellPrice = { Min = 1000, Max = 1400 },
		DirtCount = { Min = 12, Max = 13 },
		Crushable = true,
		CrushYield = { Min = 1, Max = 2 },
		BaseColor = Color3.fromRGB(150, 140, 120),
		AuctionWeight = 5,
	},
	Pickup = {
		Id = "Pickup",
		DisplayName = "픽업트럭",
		UnlockLevel = 3,
		BuyPrice = { Min = 2200, Max = 3000 },
		SellPrice = { Min = 4200, Max = 5500 },
		DirtCount = { Min = 14, Max = 15 },
		Crushable = true,
		CrushYield = { Min = 2, Max = 3 },
		BaseColor = Color3.fromRGB(110, 120, 100),
		AuctionWeight = 3,
	},
	Sports = {
		Id = "Sports",
		DisplayName = "스포츠카",
		UnlockLevel = 6,
		BuyPrice = { Min = 10000, Max = 14000 },
		SellPrice = { Min = 18000, Max = 24000 },
		DirtCount = { Min = 15, Max = 16 },
		Crushable = false,
		CrushYield = nil,
		BaseColor = Color3.fromRGB(130, 60, 55),
		AuctionWeight = 1,
	},
} :: { [string]: CarType }

-- UI/경매에서 쓰는 표시 순서
Config.CarOrder = { "Scrap", "Sedan", "Pickup", "Sports" }

----------------------------------------------------------------------
-- 부품 (휠 · 엔진 · 스포일러)
--  ShopPrice  : 부품 상점 구매가 (세단 기준 마진: 인수 ~550 + 부품 230 + 도색 ~35 → 판매 ~1,300)
--  ValueShare : 복원 점수 중 이 부품이 차지하는 비중 (세 부품 합 = 1)
----------------------------------------------------------------------
export type PartDef = {
	Id: string,
	DisplayName: string,
	ShopPrice: number,
	ValueShare: number,
	AssetName: string?, -- ServerStorage.Assets 안의 모델 이름
}

Config.Parts = {
	Wheel = { Id = "Wheel", DisplayName = "휠", ShopPrice = 60, ValueShare = 0.4, AssetName = "wheel_basic" },
	Engine = { Id = "Engine", DisplayName = "엔진", ShopPrice = 120, ValueShare = 0.4, AssetName = nil },
	Spoiler = { Id = "Spoiler", DisplayName = "스포일러", ShopPrice = 50, ValueShare = 0.2, AssetName = nil },
} :: { [string]: PartDef }

Config.PartOrder = { "Wheel", "Engine", "Spoiler" }

----------------------------------------------------------------------
-- 도색 색상
--  ValueBonus : 판매가에 곱해지는 추가 보너스 (0.05 = +5%)
----------------------------------------------------------------------
export type PaintDef = {
	Id: string,
	DisplayName: string,
	Color: Color3,
	Cost: number,
	ValueBonus: number,
}

Config.Paints = {
	{
		Id = "White",
		DisplayName = "퓨어 화이트",
		Color = Color3.fromRGB(240, 240, 236),
		Cost = 20,
		ValueBonus = 0.00,
	},
	{
		Id = "Black",
		DisplayName = "미드나잇 블랙",
		Color = Color3.fromRGB(28, 28, 32),
		Cost = 20,
		ValueBonus = 0.00,
	},
	{ Id = "Red", DisplayName = "레이싱 레드", Color = Color3.fromRGB(205, 35, 40), Cost = 35, ValueBonus = 0.03 },
	{ Id = "Blue", DisplayName = "오션 블루", Color = Color3.fromRGB(30, 95, 200), Cost = 35, ValueBonus = 0.03 },
	{
		Id = "Yellow",
		DisplayName = "택시 옐로",
		Color = Color3.fromRGB(250, 200, 30),
		Cost = 35,
		ValueBonus = 0.02,
	},
	{
		Id = "Green",
		DisplayName = "브리티시 그린",
		Color = Color3.fromRGB(20, 90, 55),
		Cost = 50,
		ValueBonus = 0.05,
	},
	{
		Id = "Orange",
		DisplayName = "선셋 오렌지",
		Color = Color3.fromRGB(245, 120, 30),
		Cost = 50,
		ValueBonus = 0.05,
	},
	{
		Id = "Purple",
		DisplayName = "네온 퍼플",
		Color = Color3.fromRGB(130, 50, 200),
		Cost = 80,
		ValueBonus = 0.08,
	},
} :: { PaintDef }

function Config.GetPaint(paintId: string?): PaintDef?
	if not paintId then
		return nil
	end
	for _, paint in Config.Paints do
		if paint.Id == paintId then
			return paint
		end
	end
	return nil
end

----------------------------------------------------------------------
-- 가치 산정
--  복원 점수(0~1) = 세차*Wash + 부품*Parts + 도색*Paint
--  판매가 = 현상태가 + (잠재가치 - 현상태가) * 복원점수
--          * (1 + 도색 보너스) * (1 + 다이노 보너스)
----------------------------------------------------------------------
Config.Valuation = {
	Weights = { Wash = 0.35, Parts = 0.35, Paint = 0.30 },
	AsIsMultiplier = 0.55, -- 아무것도 안 했을 때: SellPrice.Min * 0.55
	Dyno = {
		BaseBonus = 0.10, -- 다이노 테스트만 통과해도 +10%
		PerfectBonus = 0.20, -- 타이밍 부스트 완벽 시 +20%
		PerfectWindow = 0.08, -- 0~1 게이지에서 "완벽" 판정 폭 (중심 ±)
		GoodWindow = 0.20,
		RunSeconds = 4,
	},
}

-- 차 한 대의 상태 (서버가 들고 있고, 전시 슬롯에도 이 형태로 저장된다)
export type CarRecord = {
	TypeId: string,
	Potential: number, -- 완전 복원 시 기준가 (SellPrice 범위 안에서 롤)
	Wash: number, -- 0~1 (터뜨린 오염 / 전체 오염)
	Parts: { [string]: boolean }, -- 교체 완료한 부품
	PaintId: string?,
	DynoBonus: number, -- 0, 또는 0.10~0.20
	PurchasePrice: number,
}

function Config.RollRange(range: Range, rng: Random?): number
	local r = rng or Random.new()
	return r:NextInteger(range.Min, range.Max)
end

function Config.NewCarRecord(typeId: string, purchasePrice: number, rng: Random?): CarRecord
	local carType = Config.CarTypes[typeId]
	assert(carType, "알 수 없는 차종: " .. tostring(typeId))
	local potential = if carType.SellPrice then Config.RollRange(carType.SellPrice, rng) else 0
	return {
		TypeId = typeId,
		Potential = potential,
		Wash = 0,
		Parts = {},
		PaintId = nil,
		DynoBonus = 0,
		PurchasePrice = purchasePrice,
	}
end

function Config.RestorationScore(car: CarRecord): number
	local w = Config.Valuation.Weights
	local partScore = 0
	for partId, def in Config.Parts do
		if car.Parts[partId] then
			partScore += def.ValueShare
		end
	end
	local paintScore = if car.PaintId then 1 else 0
	local wash = math.clamp(car.Wash, 0, 1)
	return math.clamp(wash * w.Wash + partScore * w.Parts + paintScore * w.Paint, 0, 1)
end

-- 현재 상태에서 팔면 받을 금액 (정수 $)
function Config.EstimateValue(car: CarRecord): number
	local carType = Config.CarTypes[car.TypeId]
	if not carType or not carType.SellPrice then
		return 0
	end
	local asIs = carType.SellPrice.Min * Config.Valuation.AsIsMultiplier
	local score = Config.RestorationScore(car)
	local value = asIs + (car.Potential - asIs) * score
	local paint = Config.GetPaint(car.PaintId)
	if paint then
		value *= 1 + paint.ValueBonus
	end
	value *= 1 + math.clamp(car.DynoBonus, 0, Config.Valuation.Dyno.PerfectBonus)
	return math.floor(value + 0.5)
end

-- 다이노 타이밍 게이지(0~1, 0.5가 정중앙) → 보너스
function Config.DynoBonusFromTiming(gauge: number): number
	local d = Config.Valuation.Dyno
	local offset = math.abs(gauge - 0.5)
	if offset <= d.PerfectWindow then
		return d.PerfectBonus
	elseif offset <= d.GoodWindow then
		local t = (offset - d.PerfectWindow) / (d.GoodWindow - d.PerfectWindow)
		return d.PerfectBonus - (d.PerfectBonus - d.BaseBonus) * t
	end
	return d.BaseBonus
end

----------------------------------------------------------------------
-- 세차
----------------------------------------------------------------------
Config.Wash = {
	CashPerDirt = 10, -- 오염 덩어리 하나 터뜨릴 때 기본 +$
	XpPerDirt = 2,
	DirtHitsToPop = 3, -- 워터건 몇 번 맞아야 터지는지
	HitInterval = 0.11, -- 클라이언트가 같은 덩어리에 맞았다고 보내는 최소 간격 (초)
	ServerMaxHitsPerSecond = 14, -- 서버 검증: 초당 이보다 많은 명중은 버린다
	WaterGunRange = 22, -- studs (서버는 +6 여유를 두고 검사)
	DirtSize = { Min = 1.5, Max = 2.6 }, -- 덩어리 지름 (studs)
	DirtMinSpacing = 2.2, -- 덩어리끼리 최소 간격
	-- 위를 보는 면(지붕 등)은 차 밑면에서 이 높이(studs)까지만 붙인다.
	-- 더 높으면 땅에 선 플레이어 눈높이보다 위라 물줄기가 닿지 않는다.
	DirtMaxTopHeight = 4.5,

	-- 연속으로 터뜨리면 콤보: ComboWindow 초 안에 다음 덩어리를 터뜨리면 단계 +1
	ComboWindow = 1.6,
	ComboBonusPerStep = 2, -- 콤보 1단계당 +$
	ComboMaxSteps = 5,

	CompletionBonus = 50, -- 전부 터뜨리면 받는 정산 보너스
	CompletionXp = 30,
}

----------------------------------------------------------------------
-- 레벨
----------------------------------------------------------------------
Config.Levels = {
	MaxLevel = 30,
	XpPerSaleDivisor = 20, -- 판매가 / 20 만큼 XP
}

function Config.XpForNextLevel(level: number): number
	return math.floor(100 * level ^ 1.5)
end

----------------------------------------------------------------------
-- 전시장
----------------------------------------------------------------------
Config.Showroom = {
	SlotCount = 3,
	IncomeRatePerMinute = 0.008, -- 전시 차량 가치의 0.8%/분 을 관람 수익으로
}

----------------------------------------------------------------------
-- 경매 (NPC)
----------------------------------------------------------------------
Config.Auction = {
	LotCount = 3,
	RoundSeconds = 60, -- 보드 매물 교체 주기
	StartPriceMultiplier = 0.75, -- 시작가 = 인수가 롤 * 0.75
	BidIncrement = 50,
	NpcNames = { "고철왕 김씨", "렉카 박사장", "튜닝러 J", "중고나라 큰손", "정비소 최반장" },
}

----------------------------------------------------------------------
-- 튜토리얼 (첫 60초)
----------------------------------------------------------------------
Config.Tutorial = {
	DurationSeconds = 60,
	CarTypeId = "Sedan",
	FreeCar = true, -- 첫 세단은 무료로 지급
	-- Studio 에서는 저장이 꺼져 있는 경우가 많아, 매번 튜토리얼을 다시 보여 준다
	AlwaysInStudio = true,
}

----------------------------------------------------------------------
-- 사운드 (rbxasset:// 은 Studio/클라이언트 기본 내장 파일. 원하는 rbxassetid:// 로 바꿔도 된다)
----------------------------------------------------------------------
Config.Sounds = {
	Spray = "rbxasset://sounds/swoosh.wav",
	Pop = "rbxasset://sounds/electronicpingshort.wav",
	Complete = "rbxasset://sounds/victory.wav",
	Equip = "rbxasset://sounds/clickfast.wav",
}

----------------------------------------------------------------------
-- 차량 모델 (가져온 에셋이 있을 때 쓰는 크기, studs)
----------------------------------------------------------------------
Config.CarModel = {
	BodyAsset = "sedan_body", -- ServerStorage.Assets 안 모델 (Body + Trim_Glass MeshPart)
	WheelAsset = "wheel_basic",
	BodyLength = 16,
	WheelDiameter = 2.6,
	DirtyBodyColor = Color3.fromRGB(122, 104, 82), -- 인수 직후 칙칙한 차체 색
}

----------------------------------------------------------------------
-- 월드 배치 (studs). 바닥 높이는 Layout.FloorY.
-- 스폰은 +Z 쪽에서 -Z(복원 베이)를 바라본다.
----------------------------------------------------------------------
Config.Layout = {
	FloorY = 0.1,
	GroundSize = Vector2.new(240, 220),
	Spawn = Vector3.new(0, 0, 34),
	Bay = { Position = Vector3.new(0, 0, 0), Size = Vector2.new(32, 26), OverflowSpacing = 24 },
	AuctionBoard = { Position = Vector3.new(-38, 0, 16), FaceToward = Vector3.new(0, 0, 34) },
	InstantBuy = { Position = Vector3.new(-38, 0, 30) },
	Showroom = { Position = Vector3.new(52, 0, 4), SlotSpacing = 18 },
	Dyno = { Position = Vector3.new(-36, 0, -30) },
	Crusher = { Position = Vector3.new(36, 0, -40) },
}

return Config
