--!strict
-- 차량 스폰 · 소유 관리.
--   · ServerStorage.Assets 에 sedan_body / wheel_basic 이 있으면 그 모델로 조립하고,
--     없으면 Studio 기본 파트로 대체 차량을 만든다.
--   · 도색은 항상 모델 안의 "Body" 파트(들)의 Color 만 바꾼다 (Trim_Glass 는 그대로).
--   · 플레이어당 작업 중인 차는 1대. 복원 베이가 비어 있으면 베이에, 차 있으면 옆 대기 자리에 놓는다.
--
-- Day 2 기준으로 작업 중인 차는 저장하지 않는다 (나가면 사라짐). 저장은 판매/전시 단계에서 붙인다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local AssetUtil = require(script.Parent:WaitForChild("AssetUtil"))

export type ActiveCar = {
	Owner: Player,
	Record: Config.CarRecord,
	Model: Model,
	SlotIndex: number, -- 0 = 복원 베이, 1.. = 대기 자리
}

local CarService = {}

local active: { [Player]: ActiveCar } = {}
local carsFolder: Folder
local bayAnchor: BasePart

----------------------------------------------------------------------
-- 모델 조립
----------------------------------------------------------------------
local function basePart(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- 기본 파트 대체 세단 (원점 = 밑면 중앙, 정면 = -Z)
local function buildPlaceholderCar(model: Model, typeId: string)
	local isPickup = typeId == "Pickup"
	local isSports = typeId == "Sports"
	local length = if isPickup then 17 elseif isSports then 15 else 16
	local width = if isSports then 7.6 else 7.2
	local wheelR = 1.3
	local bodyH = if isSports then 1.8 else 2.4
	local bodyY = wheelR * 0.9 + bodyH / 2

	local body = basePart(
		"Body",
		Vector3.new(width, bodyH, length),
		CFrame.new(0, bodyY, 0),
		Config.CarModel.DirtyBodyColor,
		Enum.Material.SmoothPlastic,
		model
	)
	-- 캐빈 (지붕도 차체 색)
	local cabinLen = if isPickup then 6 else length * 0.5
	local cabinZ = if isPickup then -1.5 else 0.6
	local cabinH = if isSports then 1.5 else 2.1
	basePart(
		"Body",
		Vector3.new(width - 0.8, 0.35, cabinLen - 1.2),
		CFrame.new(0, bodyY + bodyH / 2 + cabinH + 0.17, cabinZ),
		Config.CarModel.DirtyBodyColor,
		Enum.Material.SmoothPlastic,
		model
	)
	basePart(
		"Trim_Glass",
		Vector3.new(width - 0.7, cabinH, cabinLen - 0.6),
		CFrame.new(0, bodyY + bodyH / 2 + cabinH / 2, cabinZ),
		Color3.fromRGB(40, 48, 58),
		Enum.Material.Glass,
		model
	)
	-- 그릴 · 범퍼
	basePart(
		"Trim_Glass",
		Vector3.new(width - 1.4, 0.9, 0.3),
		CFrame.new(0, bodyY - 0.2, -length / 2 - 0.1),
		Color3.fromRGB(30, 30, 32),
		Enum.Material.Metal,
		model
	)
	basePart(
		"Trim_Glass",
		Vector3.new(width, 0.6, 0.5),
		CFrame.new(0, bodyY - bodyH / 2 + 0.3, length / 2 + 0.1),
		Color3.fromRGB(30, 30, 32),
		Enum.Material.Metal,
		model
	)
	-- 휠 4개 (Cylinder 축 = X)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local wheel = basePart(
				"Wheel",
				Vector3.new(1, wheelR * 2, wheelR * 2),
				CFrame.new(x * (width / 2 - 0.3), wheelR, z * length * 0.32),
				Color3.fromRGB(25, 25, 25),
				Enum.Material.SmoothPlastic,
				model
			)
			wheel.Shape = Enum.PartType.Cylinder
		end
	end
	model.PrimaryPart = body
end

-- 가져온 에셋으로 조립. 없으면 false
local function buildAssetCar(model: Model): boolean
	local bodyTemplate = AssetUtil.GetTemplate(Config.CarModel.BodyAsset)
	if not bodyTemplate or not bodyTemplate:IsA("Model") then
		return false
	end
	local bodyModel = bodyTemplate:Clone()
	AssetUtil.FitSize(bodyModel, Config.CarModel.BodyLength)
	local wheelR = Config.CarModel.WheelDiameter / 2
	AssetUtil.PlaceOnFloor(bodyModel, CFrame.new(0, wheelR * 0.35, 0))
	for _, d in bodyModel:GetDescendants() do
		if d:IsA("BasePart") then
			d.Parent = model
		end
	end
	bodyModel:Destroy()

	local _, size = model:GetBoundingBox()
	local wheelTemplate = AssetUtil.GetTemplate(Config.CarModel.WheelAsset)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local pos = Vector3.new(x * (size.X / 2 - 0.55), wheelR, z * size.Z * 0.31)
			if wheelTemplate and wheelTemplate:IsA("Model") then
				local wheel = wheelTemplate:Clone()
				AssetUtil.FitSize(wheel, Config.CarModel.WheelDiameter)
				-- 휠 원점은 정중앙. 바깥쪽 면이 밖을 보게 왼쪽 휠은 180° 돌린다
				local yaw = if x < 0 then math.pi else 0
				wheel:PivotTo(CFrame.new(pos) * CFrame.Angles(0, yaw, 0))
				for _, d in wheel:GetDescendants() do
					if d:IsA("BasePart") then
						d.Name = "Wheel"
						d.Parent = model
					end
				end
				wheel:Destroy()
			else
				local wheel = basePart(
					"Wheel",
					Vector3.new(1, wheelR * 2, wheelR * 2),
					CFrame.new(pos),
					Color3.fromRGB(25, 25, 25),
					Enum.Material.SmoothPlastic,
					model
				)
				wheel.Shape = Enum.PartType.Cylinder
			end
		end
	end

	local primary = model:FindFirstChild("Body")
	if primary and primary:IsA("BasePart") then
		model.PrimaryPart = primary
	end
	return true
end

----------------------------------------------------------------------
-- 도색
----------------------------------------------------------------------
function CarService.ApplyPaint(model: Model, color: Color3)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Body" then
			d.Color = color
			if d:IsA("MeshPart") then
				d.TextureID = "" -- Body 는 텍스처 없이 Color 로만 칠한다
			end
		end
	end
end

----------------------------------------------------------------------
-- 자리 배정
----------------------------------------------------------------------
local function slotCFrame(slot: number): CFrame
	if slot == 0 then
		return bayAnchor.CFrame
	end
	-- 베이 왼쪽(-X)으로 대기 자리를 늘어놓는다
	-- 대기 자리는 리프트가 없으니 바닥 높이로 내린다
	local offset = Vector3.new(-(Config.Layout.Bay.Size.X / 2 + Config.Layout.Bay.OverflowSpacing * slot - 8), -0.6, 0)
	return bayAnchor.CFrame + offset
end

local function freeSlot(): number
	local used = {}
	for _, car in active do
		used[car.SlotIndex] = true
	end
	local slot = 0
	while used[slot] do
		slot += 1
	end
	return slot
end

----------------------------------------------------------------------
-- 공개 API
----------------------------------------------------------------------
function CarService.Init(world: { BayCarAnchor: BasePart, Root: Instance })
	bayAnchor = world.BayCarAnchor
	carsFolder = Instance.new("Folder")
	carsFolder.Name = "Cars"
	carsFolder.Parent = world.Root

	Players.PlayerRemoving:Connect(function(player)
		CarService.Despawn(player)
	end)
end

function CarService.Get(player: Player): ActiveCar?
	return active[player]
end

-- 플레이어의 작업 차량을 만든다 (이미 있으면 교체)
function CarService.Spawn(player: Player, typeId: string, purchasePrice: number): ActiveCar
	CarService.Despawn(player)

	local record = Config.NewCarRecord(typeId, purchasePrice)
	local model = Instance.new("Model")
	model.Name = "Car_" .. player.UserId
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("TypeId", typeId)

	if not buildAssetCar(model) then
		buildPlaceholderCar(model, typeId)
	end
	CarService.ApplyPaint(model, Config.CarModel.DirtyBodyColor)
	AssetUtil.SetAnchored(model, true)

	local slot = freeSlot()
	AssetUtil.PlaceOnFloor(model, slotCFrame(slot))
	model.Parent = carsFolder

	local car: ActiveCar = { Owner = player, Record = record, Model = model, SlotIndex = slot }
	active[player] = car
	return car
end

function CarService.Despawn(player: Player)
	local car = active[player]
	if car then
		car.Model:Destroy()
		active[player] = nil
	end
end

return CarService
