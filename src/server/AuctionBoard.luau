--!strict
-- 경매 보드 (Day 1: 표시 전용)
-- 서버 전체가 공유하는 NPC 경매 매물 3개를 보드에 띄우고, RoundSeconds 마다 새로 뽑는다.
-- 입찰/낙찰 로직은 이후 단계에서 AuctionBoard.GetLots() 를 기반으로 붙인다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))

export type Lot = {
	Id: number,
	TypeId: string,
	StartPrice: number,
	CurrentBid: number,
	TopBidder: string, -- NPC 이름 또는 플레이어 이름
}

local AuctionBoard = {}

local rng = Random.new()
local lots: { Lot } = {}
local roundEndsAt = 0
local nextLotId = 1

local rows: { TextLabel } = {}
local timerLabel: TextLabel? = nil

----------------------------------------------------------------------
-- 매물 뽑기
----------------------------------------------------------------------
local function pickCarType(): string
	local total = 0
	for _, typeId in Config.CarOrder do
		total += Config.CarTypes[typeId].AuctionWeight
	end
	local roll = rng:NextNumber(0, total)
	for _, typeId in Config.CarOrder do
		roll -= Config.CarTypes[typeId].AuctionWeight
		if roll <= 0 then
			return typeId
		end
	end
	return Config.CarOrder[1]
end

local function newLot(): Lot
	local typeId = pickCarType()
	local carType = Config.CarTypes[typeId]
	local price = Config.RollRange(carType.BuyPrice, rng)
	local start = math.floor(price * Config.Auction.StartPriceMultiplier / 10) * 10
	local names = Config.Auction.NpcNames
	local lot: Lot = {
		Id = nextLotId,
		TypeId = typeId,
		StartPrice = start,
		CurrentBid = start,
		TopBidder = names[rng:NextInteger(1, #names)],
	}
	nextLotId += 1
	return lot
end

local function newRound()
	table.clear(lots)
	for _ = 1, Config.Auction.LotCount do
		table.insert(lots, newLot())
	end
	roundEndsAt = os.clock() + Config.Auction.RoundSeconds
end

----------------------------------------------------------------------
-- 보드 UI
----------------------------------------------------------------------
local function buildGui(board: BasePart)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "AuctionGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0.02, 0)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gui

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.04, 0)
	pad.PaddingBottom = UDim.new(0.04, 0)
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.Parent = gui

	local function label(name: string, height: number, order: number, color: Color3): TextLabel
		local l = Instance.new("TextLabel")
		l.Name = name
		l.LayoutOrder = order
		l.Size = UDim2.fromScale(1, height)
		l.BackgroundTransparency = 1
		l.TextScaled = true
		l.Font = Enum.Font.FredokaOne
		l.TextColor3 = color
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = ""
		l.Parent = gui
		return l
	end

	local title = label("Title", 0.2, 1, Color3.fromRGB(255, 200, 40))
	title.Text = "🔨 NPC 경매"
	title.TextXAlignment = Enum.TextXAlignment.Center

	table.clear(rows)
	for i = 1, Config.Auction.LotCount do
		table.insert(rows, label("Lot" .. i, 0.17, 1 + i, Color3.new(1, 1, 1)))
	end

	timerLabel = label("Timer", 0.14, 10, Color3.fromRGB(150, 220, 255));
	(timerLabel :: TextLabel).TextXAlignment = Enum.TextXAlignment.Center

	gui.Parent = board
end

local function render()
	for i, row in rows do
		local lot = lots[i]
		if lot then
			local carType = Config.CarTypes[lot.TypeId]
			row.Text = string.format(
				"%d. %s  ·  현재가 %s  (%s)",
				i,
				carType.DisplayName,
				Format.Money(lot.CurrentBid),
				lot.TopBidder
			)
		else
			row.Text = ""
		end
	end
	if timerLabel then
		timerLabel.Text = "다음 경매까지 " .. Format.Clock(roundEndsAt - os.clock())
	end
end

----------------------------------------------------------------------
-- 공개 API
----------------------------------------------------------------------
function AuctionBoard.GetLots(): { Lot }
	return lots
end

function AuctionBoard.Start(board: BasePart)
	buildGui(board)
	newRound()
	render()

	task.spawn(function()
		while true do
			task.wait(1)
			if os.clock() >= roundEndsAt then
				newRound()
			else
				-- NPC 들이 가끔 호가를 올려 보드가 살아 있는 느낌을 준다
				for _, lot in lots do
					if rng:NextNumber() < 0.12 then
						lot.CurrentBid += Config.Auction.BidIncrement
						local names = Config.Auction.NpcNames
						lot.TopBidder = names[rng:NextInteger(1, #names)]
					end
				end
			end
			render()
		end
	end)
end

return AuctionBoard
