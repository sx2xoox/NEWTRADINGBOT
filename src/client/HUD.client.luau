--!strict
-- 상단 고정 HUD: 현금 · 부품 · 레벨(XP 바)
-- 서버 DataService 가 넣어 주는 Player Attribute 만 구독한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiScale = require(Shared:WaitForChild("UiScale"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local FONT = Enum.Font.FredokaOne
local PILL_BG = Color3.fromRGB(20, 22, 28)
local CASH_GREEN = Color3.fromRGB(90, 230, 110)
local LEVEL_BLUE = Color3.fromRGB(80, 170, 255)

local PART_ICONS: { [string]: string } = { Wheel = "🛞", Engine = "⚙️", Spoiler = "🪽" }

----------------------------------------------------------------------
-- UI 생성
----------------------------------------------------------------------
local screen = Instance.new("ScreenGui")
screen.Name = "HUD"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.DisplayOrder = 5

local bar = Instance.new("Frame")
bar.Name = "TopBar"
bar.AnchorPoint = Vector2.new(0.5, 0)
bar.Position = UDim2.new(0.5, 0, 0, 8)
bar.Size = UDim2.fromOffset(0, 44)
bar.AutomaticSize = Enum.AutomaticSize.X
bar.BackgroundTransparency = 1
bar.Parent = screen

local barLayout = Instance.new("UIListLayout")
barLayout.FillDirection = Enum.FillDirection.Horizontal
barLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
barLayout.VerticalAlignment = Enum.VerticalAlignment.Center
barLayout.Padding = UDim.new(0, 10)
barLayout.SortOrder = Enum.SortOrder.LayoutOrder
barLayout.Parent = bar

local function makePill(name: string, order: number, accent: Color3): Frame
	local pill = Instance.new("Frame")
	pill.Name = name
	pill.LayoutOrder = order
	pill.Size = UDim2.fromOffset(0, 44)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.BackgroundColor3 = PILL_BG
	pill.BackgroundTransparency = 0.15
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 22)
	corner.Parent = pill
	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 2
	stroke.Parent = pill
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.Parent = pill
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = pill
	pill.Parent = bar
	return pill
end

local function makeText(parent: Instance, name: string, order: number, color: Color3, size: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.LayoutOrder = order
	label.Size = UDim2.fromOffset(0, 34)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.BackgroundTransparency = 1
	label.Font = FONT
	label.TextSize = size
	label.TextColor3 = color
	label.Text = ""
	label.Parent = parent
	return label
end

-- 현금
local cashPill = makePill("Cash", 1, CASH_GREEN)
local cashLabel = makeText(cashPill, "Amount", 1, CASH_GREEN, 28)

-- 부품
local partsPill = makePill("Parts", 2, Color3.fromRGB(255, 170, 60))
local partLabels: { [string]: TextLabel } = {}
for i, partId in Config.PartOrder do
	local def = Config.Parts[partId]
	local l = makeText(partsPill, partId, i, Color3.new(1, 1, 1), 22)
	l:SetAttribute("Prefix", (PART_ICONS[partId] or "") .. " " .. def.DisplayName .. " ")
	partLabels[partId] = l
end

-- 레벨 + XP 바
local levelPill = makePill("Level", 3, LEVEL_BLUE)
local levelLabel = makeText(levelPill, "Level", 1, LEVEL_BLUE, 24)
local xpBack = Instance.new("Frame")
xpBack.Name = "XPBar"
xpBack.LayoutOrder = 2
xpBack.Size = UDim2.fromOffset(110, 12)
xpBack.BackgroundColor3 = Color3.fromRGB(50, 55, 70)
xpBack.Parent = levelPill
local xpBackCorner = Instance.new("UICorner")
xpBackCorner.CornerRadius = UDim.new(1, 0)
xpBackCorner.Parent = xpBack
local xpFill = Instance.new("Frame")
xpFill.Name = "Fill"
xpFill.Size = UDim2.fromScale(0, 1)
xpFill.BackgroundColor3 = LEVEL_BLUE
xpFill.Parent = xpBack
local xpFillCorner = Instance.new("UICorner")
xpFillCorner.CornerRadius = UDim.new(1, 0)
xpFillCorner.Parent = xpFill

-- 토스트 알림 (화면 위쪽 가운데)
local toast = Instance.new("TextLabel")
toast.Name = "Toast"
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.new(0.5, 0, 0, 64)
toast.Size = UDim2.fromOffset(0, 36)
toast.AutomaticSize = Enum.AutomaticSize.X
toast.BackgroundColor3 = PILL_BG
toast.BackgroundTransparency = 1
toast.TextTransparency = 1
toast.Font = FONT
toast.TextSize = 22
toast.TextColor3 = Color3.new(1, 1, 1)
toast.Text = ""
toast.Parent = screen

-- 작은 화면에서는 상단 바 · 토스트를 함께 줄인다
UiScale.Attach(bar)
UiScale.Attach(toast, function(scale)
	toast.Position = UDim2.new(0.5, 0, 0, 64 * scale)
end)
local toastPad = Instance.new("UIPadding")
toastPad.PaddingLeft = UDim.new(0, 14)
toastPad.PaddingRight = UDim.new(0, 14)
toastPad.Parent = toast
local toastCorner = Instance.new("UICorner")
toastCorner.CornerRadius = UDim.new(0, 12)
toastCorner.Parent = toast

screen.Parent = playerGui

----------------------------------------------------------------------
-- 값 반영
----------------------------------------------------------------------
-- 현금은 숫자가 굴러 올라가게 표시
local shownCash = Instance.new("NumberValue")
shownCash.Value = 0
shownCash.Changed:Connect(function(v: number)
	cashLabel.Text = Format.Money(v)
end)
cashLabel.Text = Format.Money(0)

local function updateCash(animate: boolean)
	local cash = player:GetAttribute("Cash")
	if typeof(cash) ~= "number" then
		return
	end
	if animate then
		local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(shownCash, info, { Value = cash }):Play()
	else
		shownCash.Value = cash
	end
end

local function updateParts()
	for partId, label in partLabels do
		local count = player:GetAttribute("Part_" .. partId)
		label.Text = (label:GetAttribute("Prefix") :: string)
			.. tostring(if typeof(count) == "number" then count else 0)
	end
end

local function updateLevel()
	local level = player:GetAttribute("Level")
	local xp = player:GetAttribute("XP")
	local nextXp = player:GetAttribute("XPNext")
	levelLabel.Text = "Lv." .. tostring(if typeof(level) == "number" then level else 1)
	local ratio = 0
	if typeof(xp) == "number" and typeof(nextXp) == "number" and nextXp > 0 then
		ratio = math.clamp(xp / nextXp, 0, 1)
	end
	TweenService:Create(xpFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(ratio, 1) }):Play()
end

local function bump(pill: Frame)
	local scale = pill:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = pill
	scale.Scale = 1.12
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

local toastToken = 0
local function showToast(message: string)
	toastToken += 1
	local token = toastToken
	toast.Text = message
	toast.BackgroundTransparency = 0.2
	toast.TextTransparency = 0
	task.delay(3, function()
		if token ~= toastToken then
			return
		end
		TweenService:Create(toast, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
	end)
end

-- 현금 옆에서 "+$10" 이 떠올랐다 사라지는 연출
local function cashPopup(amount: number)
	local popup = Instance.new("TextLabel")
	popup.AnchorPoint = Vector2.new(0.5, 0)
	popup.BackgroundTransparency = 1
	popup.Font = FONT
	popup.TextSize = 26
	popup.TextColor3 = CASH_GREEN
	popup.Text = "+" .. Format.Money(amount)
	popup.Size = UDim2.fromOffset(120, 30)
	local start = cashPill.AbsolutePosition + Vector2.new(cashPill.AbsoluteSize.X / 2, cashPill.AbsoluteSize.Y + 4)
	popup.Position = UDim2.fromOffset(start.X, start.Y)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = popup
	popup.Parent = screen
	local tween = TweenService:Create(popup, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(start.X, start.Y + 40),
		TextTransparency = 1,
	})
	TweenService:Create(stroke, TweenInfo.new(0.9), { Transparency = 1 }):Play()
	tween.Completed:Once(function()
		popup:Destroy()
	end)
	tween:Play()
end

----------------------------------------------------------------------
-- 연결
----------------------------------------------------------------------
player:GetAttributeChangedSignal("Cash"):Connect(function()
	updateCash(true)
	bump(cashPill)
end)
for _, partId in Config.PartOrder do
	player:GetAttributeChangedSignal("Part_" .. partId):Connect(function()
		updateParts()
		bump(partsPill)
	end)
end
for _, attr in { "Level", "XP", "XPNext" } do
	player:GetAttributeChangedSignal(attr):Connect(updateLevel)
end

Remotes.Get("CashPopup").OnClientEvent:Connect(function(amount: number)
	cashPopup(amount)
end)
Remotes.Get("Notify").OnClientEvent:Connect(function(message: string)
	showToast(message)
end)
Remotes.Get("LevelUp").OnClientEvent:Connect(function(newLevel: number)
	showToast("⭐ 레벨 업! Lv." .. newLevel)
	bump(levelPill)
end)

-- 데이터 로드 대기 후 첫 표시
if not player:GetAttribute("DataLoaded") then
	player:GetAttributeChangedSignal("DataLoaded"):Wait()
end
updateCash(false)
updateParts()
updateLevel()

if player:GetAttribute("SaveEnabled") == false then
	showToast("⚠️ 저장 꺼짐 (Studio API 접근 비활성) - 진행 상황이 저장되지 않습니다")
end
