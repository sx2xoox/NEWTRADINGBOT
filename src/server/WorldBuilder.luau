--!strict
-- Day 1 맵 배치: Studio 기본 파트로 폐차장 레이아웃을 만든다.
--   · 스폰 (복원 베이를 바라봄)
--   · 만능 복원 베이 1곳 (세차/부품/도색이 모두 여기서)
--   · 경매 보드 + 즉시 구매 카운터
--   · 전시장 슬롯 3개
--   · 다이노 테스트 자리, 유압 압축기 자리
--
-- ServerStorage.Assets 에 같은 이름의 모델(예: "crusher", "dyno_roller", "water_gun")이 있으면
-- 기본 파트 대신 그 모델을 배치한다. assets/roblox_ready/*.fbx 를 Studio 로 가져온 뒤
-- 이름만 맞춰 Assets 폴더에 넣으면 자동으로 교체된다.
--
-- Workspace 에 이미 "Junkyard" 가 있으면 (Studio 에서 손으로 다듬은 경우) 새로 만들지 않는다.
--
-- CLAUDE.md 규칙: 공중 간판은 MaxDistance 35 이하의 작은 이름표만, 소품은 단색 블록 하나로 두지 않고
-- 테두리 · 안전선 · 타이어 · 공구함 같은 보조 파트를 붙인다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local AssetUtil = require(script.Parent:WaitForChild("AssetUtil"))

local Layout = Config.Layout
local FLOOR = Layout.FloorY

local COLORS = {
	Dirt = Color3.fromRGB(139, 115, 85),
	Concrete = Color3.fromRGB(160, 160, 156),
	DarkMetal = Color3.fromRGB(60, 62, 66),
	Metal = Color3.fromRGB(150, 152, 158),
	HazardYellow = Color3.fromRGB(245, 195, 30),
	HazardBlack = Color3.fromRGB(30, 30, 30),
	Rust = Color3.fromRGB(140, 75, 40),
	Board = Color3.fromRGB(40, 48, 60),
	ShowroomFloor = Color3.fromRGB(225, 225, 230),
	Accent = Color3.fromRGB(255, 140, 30),
	Rubber = Color3.fromRGB(28, 28, 30),
	ToolRed = Color3.fromRGB(200, 40, 35),
	Hose = Color3.fromRGB(240, 200, 40),
}

export type World = {
	Root: Folder,
	SpawnLocation: SpawnLocation,
	BayCarAnchor: BasePart,
	WaterGunRack: BasePart,
	AuctionBoard: BasePart,
	InstantBuyCounter: BasePart,
	ShowroomSlots: { BasePart },
	DynoCarAnchor: BasePart,
	CrusherCarAnchor: BasePart,
}

local WorldBuilder = {}

----------------------------------------------------------------------
-- 헬퍼
----------------------------------------------------------------------
type PartProps = {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3?,
	Material: Enum.Material?,
	Shape: Enum.PartType?,
	Transparency: number?,
	CanCollide: boolean?,
	Parent: Instance,
}

local function makePart(props: PartProps): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Anchored = true
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color or COLORS.Concrete
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		part.Shape = props.Shape
	end
	if props.Transparency then
		part.Transparency = props.Transparency
	end
	if props.CanCollide ~= nil then
		part.CanCollide = props.CanCollide
	end
	part.Parent = props.Parent
	return part
end

-- 보이지 않는 기준점 (차/연출이 놓일 위치)
local function makeAnchor(name: string, cf: CFrame, parent: Instance): Part
	local anchor = makePart({
		Name = name,
		Size = Vector3.new(1, 1, 1),
		CFrame = cf,
		Transparency = 1,
		CanCollide = false,
		Parent = parent,
	})
	anchor.CanQuery = false
	anchor.CanTouch = false
	return anchor
end

-- 바닥 위 점 -> 높이 h 인 블록의 중심 CFrame
local function onFloor(pos: Vector3, height: number): CFrame
	return CFrame.new(pos.X, FLOOR + height / 2, pos.Z)
end

-- 블록 앞면에 큰 글씨 간판
local function addSign(part: BasePart, face: Enum.NormalId, text: string, textColor: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Sign"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = textColor or Color3.new(1, 1, 1)
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Parent = label
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = label
	gui.Parent = part
end

-- 머리 위에 떠 있는 작은 이름표. 가까이(LABEL_MAX_DISTANCE 안) 갔을 때만 보인다 (CLAUDE.md 규칙 1)
local LABEL_MAX_DISTANCE = 30
local function addBillboard(adornee: BasePart, text: string, offsetY: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	-- 크기를 studs 로 잡아 멀어질수록 작아지게 한다 (픽셀 크기면 멀리서도 화면을 덮는다)
	gui.Size = UDim2.fromScale(6, 1.3)
	gui.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = LABEL_MAX_DISTANCE
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Parent = label
	gui.Adornee = adornee
	gui.Parent = adornee
end

-- 눕힌 타이어 (고철 더미 · 장식용)
local function makeTire(name: string, cf: CFrame, diameter: number, parent: Instance)
	local tire = makePart({
		Name = name,
		Size = Vector3.new(diameter * 0.36, diameter, diameter), -- Cylinder 축 = X
		CFrame = cf * CFrame.Angles(0, 0, math.pi / 2),
		Color = COLORS.Rubber,
		Material = Enum.Material.Rubber,
		Shape = Enum.PartType.Cylinder,
		Parent = parent,
	})
	makePart({
		Name = name .. "Hub",
		Size = Vector3.new(diameter * 0.38, diameter * 0.45, diameter * 0.45),
		CFrame = tire.CFrame,
		Color = COLORS.Metal,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		Parent = parent,
	})
end

-- 빨간 공구함 (서랍 줄 + 손잡이)
local function makeToolChest(name: string, cf: CFrame, parent: Instance)
	local w, h, d = 3.2, 3.6, 1.8
	local body = makePart({
		Name = name,
		Size = Vector3.new(w, h, d),
		CFrame = cf * CFrame.new(0, h / 2, 0),
		Color = COLORS.ToolRed,
		Material = Enum.Material.Metal,
		Parent = parent,
	})
	for i = 1, 4 do
		makePart({
			Name = name .. "Drawer" .. i,
			Size = Vector3.new(w - 0.3, 0.08, 0.06),
			CFrame = body.CFrame * CFrame.new(0, h / 2 - i * (h / 5), -d / 2 - 0.03),
			Color = COLORS.HazardBlack,
			CanCollide = false,
			Parent = parent,
		})
		makePart({
			Name = name .. "Handle" .. i,
			Size = Vector3.new(1, 0.12, 0.12),
			CFrame = body.CFrame * CFrame.new(0, h / 2 - i * (h / 5) + 0.25, -d / 2 - 0.08),
			Color = COLORS.Metal,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = parent,
		})
	end
	makePart({
		Name = name .. "Top",
		Size = Vector3.new(w + 0.2, 0.2, d + 0.2),
		CFrame = body.CFrame * CFrame.new(0, h / 2 + 0.1, 0),
		Color = COLORS.DarkMetal,
		Material = Enum.Material.DiamondPlate,
		Parent = parent,
	})
end

-- 바닥 테두리 안전선: 노랑 · 검정 줄무늬 (DASH studs 마다 번갈아)
local function makeHazardBorder(prefix: string, center: CFrame, sizeX: number, sizeZ: number, parent: Instance)
	local STRIPE_W = 0.8
	local DASH = 1.6
	local edges: { { from: Vector3, dir: Vector3, length: number } } = {
		{ from = Vector3.new(-sizeX / 2, 0, -sizeZ / 2), dir = Vector3.xAxis, length = sizeX },
		{ from = Vector3.new(-sizeX / 2, 0, sizeZ / 2), dir = Vector3.xAxis, length = sizeX },
		{ from = Vector3.new(-sizeX / 2, 0, -sizeZ / 2), dir = Vector3.zAxis, length = sizeZ },
		{ from = Vector3.new(sizeX / 2, 0, -sizeZ / 2), dir = Vector3.zAxis, length = sizeZ },
	}
	for i, e in edges do
		local count = math.max(1, math.floor(e.length / DASH + 0.5))
		local dash = e.length / count
		for k = 0, count - 1 do
			local mid = e.from + e.dir * (dash * (k + 0.5))
			makePart({
				Name = string.format("%sEdge%d_%d", prefix, i, k),
				Size = if e.dir == Vector3.xAxis
					then Vector3.new(dash, 0.08, STRIPE_W)
					else Vector3.new(STRIPE_W, 0.08, dash),
				CFrame = center * CFrame.new(mid),
				Color = if k % 2 == 0 then COLORS.HazardYellow else COLORS.HazardBlack,
				CanCollide = false,
				Parent = parent,
			})
		end
	end
end

-- ServerStorage.Assets 에 모델이 있으면 기본 파트 대신 그 모델을 놓는다 (AssetUtil 참고)
local tryPlaceAsset = AssetUtil.Place

local function yawToward(from: Vector3, to: Vector3): CFrame
	local flatTo = Vector3.new(to.X, from.Y, to.Z)
	return CFrame.lookAt(from, flatTo)
end

----------------------------------------------------------------------
-- 구역별 빌드
----------------------------------------------------------------------
local function buildGround(root: Folder)
	local size = Layout.GroundSize
	makePart({
		Name = "Ground",
		Size = Vector3.new(size.X, 1, size.Y),
		CFrame = CFrame.new(0, FLOOR - 0.5, 0),
		Color = COLORS.Dirt,
		Material = Enum.Material.Ground,
		Parent = root,
	})

	-- 외곽 펜스
	local fence = Instance.new("Folder")
	fence.Name = "Fence"
	fence.Parent = root
	local h = 8
	local halfX, halfZ = size.X / 2, size.Y / 2
	local sides: { { cf: CFrame, size: Vector3 } } = {
		{ cf = CFrame.new(0, FLOOR + h / 2, -halfZ), size = Vector3.new(size.X, h, 1) },
		{ cf = CFrame.new(0, FLOOR + h / 2, halfZ), size = Vector3.new(size.X, h, 1) },
		{ cf = CFrame.new(-halfX, FLOOR + h / 2, 0), size = Vector3.new(1, h, size.Y) },
		{ cf = CFrame.new(halfX, FLOOR + h / 2, 0), size = Vector3.new(1, h, size.Y) },
	}
	for i, side in sides do
		makePart({
			Name = "FenceSide" .. i,
			Size = side.size,
			CFrame = side.cf,
			Color = COLORS.Metal,
			Material = Enum.Material.DiamondPlate,
			Parent = fence,
		})
	end
	-- 기둥 (20 studs 간격) + 위쪽 노란 난간
	local POST_GAP = 20
	for x = -halfX, halfX, POST_GAP do
		for _, z in { -halfZ, halfZ } do
			makePart({
				Name = "Post",
				Size = Vector3.new(1.6, h + 1, 1.6),
				CFrame = CFrame.new(x, FLOOR + (h + 1) / 2, z),
				Color = COLORS.DarkMetal,
				Material = Enum.Material.Metal,
				Parent = fence,
			})
		end
	end
	for z = -halfZ + POST_GAP, halfZ - POST_GAP, POST_GAP do
		for _, x in { -halfX, halfX } do
			makePart({
				Name = "Post",
				Size = Vector3.new(1.6, h + 1, 1.6),
				CFrame = CFrame.new(x, FLOOR + (h + 1) / 2, z),
				Color = COLORS.DarkMetal,
				Material = Enum.Material.Metal,
				Parent = fence,
			})
		end
	end
	for i, side in sides do
		local isX = side.size.X > side.size.Z
		makePart({
			Name = "Rail" .. i,
			Size = if isX then Vector3.new(side.size.X, 0.5, 1.4) else Vector3.new(1.4, 0.5, side.size.Z),
			CFrame = side.cf * CFrame.new(0, h / 2 + 0.25, 0),
			Color = COLORS.HazardYellow,
			Material = Enum.Material.Metal,
			Parent = fence,
		})
	end

	-- 분위기용 고철 더미
	local rng = Random.new(42)
	local piles = Instance.new("Folder")
	piles.Name = "ScrapPiles"
	piles.Parent = root
	local pileSpots = {
		Vector3.new(-90, 0, -80),
		Vector3.new(-70, 0, -90),
		Vector3.new(85, 0, -85),
		Vector3.new(95, 0, 60),
		Vector3.new(-95, 0, 70),
		Vector3.new(0, 0, -95),
	}
	for i, spot in pileSpots do
		for j = 1, 5 do
			local s = Vector3.new(rng:NextNumber(4, 9), rng:NextNumber(2, 5), rng:NextNumber(4, 9))
			local offset = Vector3.new(rng:NextNumber(-5, 5), 0, rng:NextNumber(-5, 5))
			local y = FLOOR + s.Y / 2 + (j - 1) * 1.2
			makePart({
				Name = string.format("Scrap%d_%d", i, j),
				Size = s,
				CFrame = CFrame.new(spot + offset + Vector3.new(0, y, 0))
					* CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, math.pi), rng:NextNumber(-0.3, 0.3)),
				Color = if rng:NextNumber() < 0.5 then COLORS.Rust else COLORS.DarkMetal,
				Material = if rng:NextNumber() < 0.5 then Enum.Material.CorrodedMetal else Enum.Material.Metal,
				Parent = piles,
			})
		end
		-- 더미 옆 타이어 탑
		local tireSpot = spot + Vector3.new(rng:NextNumber(6, 9), 0, rng:NextNumber(-4, 4))
		for k = 1, rng:NextInteger(2, 4) do
			makeTire(
				string.format("Tire%d_%d", i, k),
				CFrame.new(tireSpot + Vector3.new(rng:NextNumber(-0.3, 0.3), FLOOR + 0.6 + (k - 1) * 1.15, 0))
					* CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
				3.2,
				piles
			)
		end
	end
end

local function buildSpawn(root: Folder): SpawnLocation
	local pos = Layout.Spawn
	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "Spawn"
	spawnLocation.Anchored = true
	spawnLocation.Size = Vector3.new(8, 1, 8)
	spawnLocation.CFrame = yawToward(Vector3.new(pos.X, FLOOR + 0.5, pos.Z), Layout.Bay.Position)
	spawnLocation.Color = COLORS.Accent
	spawnLocation.Material = Enum.Material.SmoothPlastic
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.Duration = 0
	spawnLocation.Neutral = true
	spawnLocation.Parent = root
	-- 테두리 안전선 + 베이 쪽을 가리키는 화살표
	local topCf = spawnLocation.CFrame * CFrame.new(0, 0.54, 0)
	makeHazardBorder("Spawn", topCf, 8, 8, root)
	local arrow = makePart({
		Name = "SpawnArrow",
		Size = Vector3.new(2.4, 0.08, 3),
		CFrame = topCf * CFrame.new(0, 0, -1),
		Color = Color3.new(1, 1, 1),
		CanCollide = false,
		Parent = root,
	})
	addSign(arrow, Enum.NormalId.Top, "▲", COLORS.HazardBlack)
	return spawnLocation
end

local function buildBay(root: Folder): (BasePart, BasePart)
	local folder = Instance.new("Folder")
	folder.Name = "RestorationBay"
	folder.Parent = root

	local pos = Layout.Bay.Position
	local size = Layout.Bay.Size

	makePart({
		Name = "Pad",
		Size = Vector3.new(size.X, 0.4, size.Y),
		CFrame = onFloor(pos, 0.4),
		Color = COLORS.Concrete,
		Material = Enum.Material.Concrete,
		Parent = folder,
	})

	-- 노랑/검정 테두리
	local stripeW = 1
	local edges = {
		{ Vector3.new(0, 0, -size.Y / 2), Vector3.new(size.X, 0.1, stripeW) },
		{ Vector3.new(0, 0, size.Y / 2), Vector3.new(size.X, 0.1, stripeW) },
		{ Vector3.new(-size.X / 2, 0, 0), Vector3.new(stripeW, 0.1, size.Y) },
		{ Vector3.new(size.X / 2, 0, 0), Vector3.new(stripeW, 0.1, size.Y) },
	}
	for i, e in edges do
		makePart({
			Name = "Stripe" .. i,
			Size = e[2],
			CFrame = CFrame.new(pos + e[1] + Vector3.new(0, FLOOR + 0.45, 0)),
			Color = COLORS.HazardYellow,
			Material = Enum.Material.SmoothPlastic,
			Parent = folder,
		})
	end

	-- 차가 올라가는 리프트 판
	makePart({
		Name = "Lift",
		Size = Vector3.new(10, 0.3, 18),
		CFrame = CFrame.new(pos + Vector3.new(0, FLOOR + 0.55, 0)),
		Color = COLORS.DarkMetal,
		Material = Enum.Material.DiamondPlate,
		Parent = folder,
	})

	-- 게이트 프레임 + 간판 (스폰 쪽 = +Z 에서 보이도록)
	local frameH = 16
	local gateZ = pos.Z + size.Y / 2 - 1
	for _, x in { -size.X / 2 + 1, size.X / 2 - 1 } do
		makePart({
			Name = "Pillar",
			Size = Vector3.new(1.5, frameH, 1.5),
			CFrame = CFrame.new(pos.X + x, FLOOR + frameH / 2, gateZ),
			Color = COLORS.HazardYellow,
			Material = Enum.Material.Metal,
			Parent = folder,
		})
	end
	local beam = makePart({
		Name = "SignBeam",
		Size = Vector3.new(size.X, 3.5, 1),
		CFrame = CFrame.new(pos.X, FLOOR + frameH - 1.75, gateZ),
		Color = COLORS.HazardBlack,
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	})
	addSign(beam, Enum.NormalId.Back, "🔧 만능 복원 베이", COLORS.HazardYellow)
	addSign(beam, Enum.NormalId.Front, "🔧 만능 복원 베이", COLORS.HazardYellow)

	-- 차가 놓일 기준점 (리프트 위, 앞이 스폰 쪽을 향함)
	local carAnchor =
		makeAnchor("CarAnchor", CFrame.new(pos + Vector3.new(0, FLOOR + 0.7, 0)) * CFrame.Angles(0, math.pi, 0), folder)

	-- 워터건 거치대 (베이 오른쪽 앞): 받침판 + 기둥 + 호스 릴 + 걸린 워터건
	local rackPos = pos + Vector3.new(size.X / 2 - 3, 0, size.Y / 2 - 4)
	makePart({
		Name = "RackBase",
		Size = Vector3.new(3, 0.3, 3),
		CFrame = onFloor(rackPos, 0.3),
		Color = COLORS.DarkMetal,
		Material = Enum.Material.DiamondPlate,
		Parent = folder,
	})
	local rack = makePart({
		Name = "WaterGunRack",
		Size = Vector3.new(0.8, 4, 0.8),
		CFrame = onFloor(rackPos, 4) + Vector3.new(0, 0.3, 0),
		Color = Color3.fromRGB(40, 110, 200),
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	local reel = makePart({
		Name = "HoseReel",
		Size = Vector3.new(0.7, 2.2, 2.2), -- Cylinder 축 = X
		CFrame = rack.CFrame * CFrame.new(0.75, -0.6, 0),
		Color = COLORS.Hose,
		Material = Enum.Material.Rubber,
		Shape = Enum.PartType.Cylinder,
		Parent = folder,
	})
	makePart({
		Name = "HoseReelHub",
		Size = Vector3.new(0.8, 0.9, 0.9),
		CFrame = reel.CFrame,
		Color = COLORS.Metal,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		Parent = folder,
	})
	if not tryPlaceAsset("water_gun", CFrame.new(rackPos.X, FLOOR + 4.4, rackPos.Z - 0.6), folder, 2.5) then
		-- 기본 파트 워터건 (몸통 + 총구 + 손잡이)
		local gunCf = rack.CFrame * CFrame.new(0, 1.3, -0.7)
		local body = makePart({
			Name = "GunBody",
			Size = Vector3.new(0.45, 0.7, 2),
			CFrame = gunCf,
			Color = Color3.fromRGB(40, 140, 230),
			CanCollide = false,
			Parent = folder,
		})
		makePart({
			Name = "GunNozzle",
			Size = Vector3.new(0.25, 0.25, 0.8),
			CFrame = body.CFrame * CFrame.new(0, 0.15, -1.3),
			Color = COLORS.Metal,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = folder,
		})
		makePart({
			Name = "GunGrip",
			Size = Vector3.new(0.35, 0.8, 0.45),
			CFrame = body.CFrame * CFrame.new(0, -0.6, 0.5) * CFrame.Angles(math.rad(-15), 0, 0),
			Color = COLORS.Rubber,
			Material = Enum.Material.Rubber,
			CanCollide = false,
			Parent = folder,
		})
	end
	addBillboard(rack, "💦 워터건", 3.6)

	-- 베이 왼쪽 앞 공구함 + 바닥 타이어 (분위기용)
	local chestPos = pos + Vector3.new(-size.X / 2 + 3, 0, size.Y / 2 - 4)
	makeToolChest("ToolChest", CFrame.new(chestPos.X, FLOOR + 0.4, chestPos.Z), folder)
	makeTire("SpareTire", CFrame.new(chestPos.X + 2.8, FLOOR + 0.98, chestPos.Z + 0.5), 2.6, folder)

	return carAnchor, rack
end

local function buildAuction(root: Folder): (BasePart, BasePart)
	local folder = Instance.new("Folder")
	folder.Name = "Auction"
	folder.Parent = root

	local cfg = Layout.AuctionBoard
	local boardW, boardH = 18, 11
	local base = Vector3.new(cfg.Position.X, FLOOR + 3 + boardH / 2, cfg.Position.Z)
	local boardCf = yawToward(base, cfg.FaceToward)

	for _, side in { -1, 1 } do
		makePart({
			Name = "Leg",
			Size = Vector3.new(1, 3 + boardH, 1),
			CFrame = boardCf * CFrame.new(side * (boardW / 2 - 1), -1.5, 0.6),
			Color = COLORS.DarkMetal,
			Material = Enum.Material.Metal,
			Parent = folder,
		})
	end
	local board = makePart({
		Name = "AuctionBoard",
		Size = Vector3.new(boardW, boardH, 0.6),
		CFrame = boardCf,
		Color = COLORS.Board,
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	})
	-- AuctionBoard 서비스가 board 의 Front 면에 SurfaceGui 를 붙여 매물을 갱신한다
	makePart({
		Name = "LightBar",
		Size = Vector3.new(boardW + 0.6, 0.6, 1),
		CFrame = boardCf * CFrame.new(0, boardH / 2 + 0.3, 0),
		Color = COLORS.HazardYellow,
		Material = Enum.Material.Neon,
		Parent = folder,
	})

	-- 즉시 구매 카운터
	local ib = Layout.InstantBuy.Position
	local counter = makePart({
		Name = "InstantBuyCounter",
		Size = Vector3.new(8, 3.5, 3),
		CFrame = yawToward(Vector3.new(ib.X, FLOOR + 1.75, ib.Z), Layout.Spawn),
		Color = COLORS.Accent,
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	})
	-- 상판 · 앞면 안전선 · 금전등록기
	makePart({
		Name = "CounterTop",
		Size = Vector3.new(8.6, 0.3, 3.6),
		CFrame = counter.CFrame * CFrame.new(0, 1.9, 0),
		Color = COLORS.DarkMetal,
		Material = Enum.Material.DiamondPlate,
		Parent = folder,
	})
	makePart({
		Name = "CounterStripe",
		Size = Vector3.new(8, 0.5, 0.08),
		CFrame = counter.CFrame * CFrame.new(0, -0.9, -1.54),
		Color = COLORS.HazardBlack,
		CanCollide = false,
		Parent = folder,
	})
	local register = makePart({
		Name = "Register",
		Size = Vector3.new(1.6, 1, 1.2),
		CFrame = counter.CFrame * CFrame.new(2.2, 2.55, 0.3) * CFrame.Angles(math.rad(-12), 0, 0),
		Color = Color3.fromRGB(60, 64, 72),
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	makePart({
		Name = "RegisterScreen",
		Size = Vector3.new(1.2, 0.5, 0.06),
		CFrame = register.CFrame * CFrame.new(0, 0.15, -0.62),
		Color = Color3.fromRGB(90, 230, 110),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = folder,
	})
	addBillboard(counter, "🛒 즉시 구매", 3.8)

	return board, counter
end

local function buildShowroom(root: Folder): { BasePart }
	local folder = Instance.new("Folder")
	folder.Name = "Showroom"
	folder.Parent = root

	local cfg = Layout.Showroom
	local count = Config.Showroom.SlotCount
	local depth = 22
	local width = cfg.SlotSpacing * count + 4

	makePart({
		Name = "Floor",
		Size = Vector3.new(depth, 0.5, width),
		CFrame = onFloor(cfg.Position, 0.5),
		Color = COLORS.ShowroomFloor,
		Material = Enum.Material.Marble,
		Parent = folder,
	})
	-- 뒷벽 (바깥쪽 +X)
	local wall = makePart({
		Name = "BackWall",
		Size = Vector3.new(1, 12, width),
		CFrame = CFrame.new(cfg.Position.X + depth / 2, FLOOR + 6, cfg.Position.Z),
		Color = Color3.fromRGB(35, 40, 50),
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	})
	local banner = makePart({
		Name = "Banner",
		Size = Vector3.new(0.2, 3, width - 4),
		CFrame = CFrame.new(cfg.Position.X + depth / 2 - 0.65, FLOOR + 10, cfg.Position.Z),
		Color = Color3.fromRGB(35, 40, 50),
		CanCollide = false,
		Parent = folder,
	})
	addSign(banner, Enum.NormalId.Left, "🏆 전시장", COLORS.Accent)
	local _ = wall

	local slots = {}
	for i = 1, count do
		local z = cfg.Position.Z + (i - (count + 1) / 2) * cfg.SlotSpacing
		local slotPos = Vector3.new(cfg.Position.X, 0, z)
		local pad = makePart({
			Name = "SlotPad" .. i,
			Size = Vector3.new(18, 0.2, cfg.SlotSpacing - 3),
			CFrame = CFrame.new(slotPos.X, FLOOR + 0.6, slotPos.Z),
			Color = Color3.fromRGB(70, 75, 85),
			Material = Enum.Material.Glass,
			Parent = folder,
		})
		pad:SetAttribute("SlotIndex", i)
		-- 공중 간판 대신 바닥에 슬롯 번호를 칠한다 (CLAUDE.md 규칙 1)
		addSign(pad, Enum.NormalId.Top, "전시 " .. i, Color3.fromRGB(230, 235, 245))
		makeHazardBorder("SlotPad" .. i, pad.CFrame * CFrame.new(0, 0.12, 0), 18, cfg.SlotSpacing - 3, folder)
		-- 차는 -X(맵 중앙) 쪽을 바라보게
		local anchor = makeAnchor(
			"Slot" .. i,
			CFrame.new(slotPos.X, FLOOR + 0.7, slotPos.Z) * CFrame.Angles(0, math.pi / 2, 0),
			folder
		)
		anchor:SetAttribute("SlotIndex", i)
		table.insert(slots, anchor)
	end
	return slots
end

local function buildDyno(root: Folder): BasePart
	local folder = Instance.new("Folder")
	folder.Name = "Dyno"
	folder.Parent = root

	local pos = Layout.Dyno.Position
	local floorCf = CFrame.new(pos.X, FLOOR, pos.Z)
	local carAnchor = makeAnchor("CarAnchor", floorCf * CFrame.new(0, 1.2, 0), folder)

	if tryPlaceAsset("dyno_roller", floorCf, folder, 22) then
		addBillboard(carAnchor, "🏁 다이노 테스트", 5)
		return carAnchor
	end

	-- 기본 파트 대체물
	makePart({
		Name = "Base",
		Size = Vector3.new(14, 1, 22),
		CFrame = onFloor(pos, 1),
		Color = COLORS.DarkMetal,
		Material = Enum.Material.DiamondPlate,
		Parent = folder,
	})
	for i, z in { -6, 6 } do
		local roller = makePart({
			Name = "Roller" .. i,
			Size = Vector3.new(12, 1.6, 1.6), -- Cylinder 축 = X
			CFrame = CFrame.new(pos.X, FLOOR + 1, pos.Z + z),
			Color = COLORS.Metal,
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			Parent = folder,
		})
		roller:SetAttribute("IsRoller", true)
	end
	local panel = makePart({
		Name = "ControlPanel",
		Size = Vector3.new(3, 5, 2),
		CFrame = onFloor(pos + Vector3.new(9, 0, 8), 5),
		Color = COLORS.HazardYellow,
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	local screen = makePart({
		Name = "Screen",
		Size = Vector3.new(2.4, 1.6, 0.2),
		CFrame = panel.CFrame * CFrame.new(0, 1.2, -1.05),
		Color = Color3.fromRGB(40, 255, 120),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = folder,
	})
	local _ = screen
	addBillboard(carAnchor, "🏁 다이노 테스트", 5)
	return carAnchor
end

local function buildCrusher(root: Folder): BasePart
	local folder = Instance.new("Folder")
	folder.Name = "Crusher"
	folder.Parent = root

	local pos = Layout.Crusher.Position
	local floorCf = CFrame.new(pos.X, FLOOR, pos.Z)
	local carAnchor = makeAnchor("CarAnchor", floorCf * CFrame.new(0, 1.2, 0), folder)

	if tryPlaceAsset("crusher", floorCf, folder, 20) then
		addBillboard(carAnchor, "🗜️ 유압 압축기", 18)
		return carAnchor
	end

	makePart({
		Name = "Base",
		Size = Vector3.new(16, 1, 20),
		CFrame = onFloor(pos, 1),
		Color = COLORS.DarkMetal,
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	local pillarH = 14
	for _, x in { -7, 7 } do
		for _, z in { -9, 9 } do
			makePart({
				Name = "Pillar",
				Size = Vector3.new(1.6, pillarH, 1.6),
				CFrame = CFrame.new(pos.X + x, FLOOR + 1 + pillarH / 2, pos.Z + z),
				Color = COLORS.HazardYellow,
				Material = Enum.Material.Metal,
				Parent = folder,
			})
		end
	end
	makePart({
		Name = "TopFrame",
		Size = Vector3.new(16, 1.5, 20),
		CFrame = CFrame.new(pos.X, FLOOR + 1 + pillarH + 0.75, pos.Z),
		Color = COLORS.HazardYellow,
		Material = Enum.Material.Metal,
		Parent = folder,
	})
	-- 압축 연출 때 위아래로 움직일 판 (Day 이후 애니메이션)
	local press = makePart({
		Name = "PressPlate",
		Size = Vector3.new(13, 1.2, 17),
		CFrame = CFrame.new(pos.X, FLOOR + pillarH - 1, pos.Z),
		Color = COLORS.DarkMetal,
		Material = Enum.Material.DiamondPlate,
		Parent = folder,
	})
	press:SetAttribute("RestY", press.Position.Y)
	addBillboard(carAnchor, "🗜️ 유압 압축기", 18)
	return carAnchor
end

----------------------------------------------------------------------
-- 진입점
----------------------------------------------------------------------
-- 이미 만들어진 맵이면 이름으로 찾아서 반환
local function collect(root: Folder): World
	local function find(path: { string }): Instance
		local node: Instance = root
		for _, name in path do
			node = node:WaitForChild(name, 5) :: Instance
			assert(node, "Junkyard 맵에서 찾을 수 없음: " .. table.concat(path, "."))
		end
		return node
	end
	local slots = {}
	for i = 1, Config.Showroom.SlotCount do
		table.insert(slots, find({ "Showroom", "Slot" .. i }) :: BasePart)
	end
	return {
		Root = root,
		SpawnLocation = find({ "Spawn" }) :: SpawnLocation,
		BayCarAnchor = find({ "RestorationBay", "CarAnchor" }) :: BasePart,
		WaterGunRack = find({ "RestorationBay", "WaterGunRack" }) :: BasePart,
		AuctionBoard = find({ "Auction", "AuctionBoard" }) :: BasePart,
		InstantBuyCounter = find({ "Auction", "InstantBuyCounter" }) :: BasePart,
		ShowroomSlots = slots,
		DynoCarAnchor = find({ "Dyno", "CarAnchor" }) :: BasePart,
		CrusherCarAnchor = find({ "Crusher", "CarAnchor" }) :: BasePart,
	}
end

function WorldBuilder.Build(): World
	local existing = workspace:FindFirstChild("Junkyard")
	if existing and existing:IsA("Folder") then
		return collect(existing)
	end

	-- Baseplate 템플릿의 기본 SpawnLocation 이 복원 베이 한가운데 있으면 거기서 태어나므로 끈다
	for _, d in workspace:GetDescendants() do
		if d:IsA("SpawnLocation") then
			d.Enabled = false
		end
	end

	local root = Instance.new("Folder")
	root.Name = "Junkyard"

	buildGround(root)
	buildSpawn(root)
	buildBay(root)
	buildAuction(root)
	buildShowroom(root)
	buildDyno(root)
	buildCrusher(root)

	root.Parent = workspace
	return collect(root)
end

return WorldBuilder
