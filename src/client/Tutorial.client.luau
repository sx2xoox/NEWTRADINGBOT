--!strict
-- 첫 60초 튜토리얼 안내 (클라이언트)
--   · 왼쪽 목표 카드: 할 일 + 조작법 + 남은 시간
--   · 내 차에 노란 외곽선(Highlight)
--   · 완료하면 "첫 수익 달성" 으로 바뀌고 몇 초 뒤 사라진다

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiScale = require(Shared:WaitForChild("UiScale"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local FONT = Enum.Font.FredokaOne
local YELLOW = Color3.fromRGB(255, 210, 60)

local screen = Instance.new("ScreenGui")
screen.Name = "TutorialUI"
screen.ResetOnSpawn = false
screen.DisplayOrder = 7
screen.Parent = playerGui

local card = Instance.new("Frame")
card.Name = "Objective"
card.AnchorPoint = Vector2.new(0, 0.5)
card.Position = UDim2.new(0, 16, 0.42, 0)
card.Size = UDim2.fromOffset(300, 0)
card.AutomaticSize = Enum.AutomaticSize.Y
card.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
card.BackgroundTransparency = 0.1
card.Visible = false
card.Parent = screen
UiScale.Attach(card)
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 14)
corner.Parent = card
local stroke = Instance.new("UIStroke")
stroke.Color = YELLOW
stroke.Thickness = 2
stroke.Parent = card
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 12)
pad.PaddingBottom = UDim.new(0, 12)
pad.PaddingLeft = UDim.new(0, 14)
pad.PaddingRight = UDim.new(0, 14)
pad.Parent = card
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 6)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = card

local function label(order: number, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.LayoutOrder = order
	l.Size = UDim2.fromScale(1, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextSize = size
	l.TextColor3 = color
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = ""
	l.Parent = card
	return l
end

local title = label(1, 22, YELLOW)
local body = label(2, 18, Color3.new(1, 1, 1))
local hint = label(3, 15, Color3.fromRGB(170, 180, 190))
local timer = label(4, 18, Color3.fromRGB(150, 220, 255))

local refreshHint: () -> ()
local endsAt = 0
local running = false
local highlight: Highlight? = nil

local function clearHighlight()
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
end

local function highlightCar(carName: string?)
	clearHighlight()
	if not carName then
		return
	end
	task.spawn(function()
		local junkyard = workspace:WaitForChild("Junkyard", 10)
		local cars = junkyard and junkyard:WaitForChild("Cars", 10)
		local car = cars and cars:WaitForChild(carName, 10)
		if car and running then
			local h = Instance.new("Highlight")
			h.FillTransparency = 1
			h.OutlineColor = YELLOW
			h.OutlineTransparency = 0
			h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			h.Adornee = car
			h.Parent = car
			highlight = h
			-- 깜빡이며 시선을 끈다
			TweenService:Create(h, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
				OutlineTransparency = 0.7,
			}):Play()
		end
	end)
end

RunService.Heartbeat:Connect(function()
	if not running then
		return
	end
	local left = endsAt - workspace:GetServerTimeNow()
	if left > 0 then
		timer.Text = "⏱ 남은 시간 " .. Format.Clock(left)
		timer.TextColor3 = if left <= 10 then Color3.fromRGB(255, 120, 100) else Color3.fromRGB(150, 220, 255)
	else
		timer.Text = "⏱ 시간이 지났어도 괜찮아요. 끝까지 터뜨려 보세요!"
	end
end)

local washing = false

-- 조작 안내는 지금 쓰는 입력 장치에 맞춘다 (기기를 바꾸면 다시 쓴다)
refreshHint = function()
	if not washing then
		return
	end
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Touch then
		hint.Text =
			"화면 가운데로 진흙을 겨누고 오른쪽 아래 💦 분사 버튼을 누르고 있으세요"
	elseif preferred == Enum.PreferredInput.Gamepad then
		hint.Text = "진흙을 화면 가운데로 겨누고 R2 를 누르고 있으세요"
	else
		hint.Text = "마우스 왼쪽 버튼을 누른 채로 진흙을 겨누면 물이 나가요"
	end
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshHint)

Remotes.Get("TutorialState").OnClientEvent:Connect(function(state: { [string]: any })
	if state.Step == "Wash" then
		running = true
		washing = true
		endsAt = state.EndsAt
		card.Visible = true
		title.Text = "🎯 첫 임무: 진흙투성이 세단 세차"
		body.Text = string.format("워터건으로 진흙 덩어리 %d개를 모두 터뜨리세요!", state.Total or 0)
		refreshHint()
		highlightCar(state.CarName)
	elseif state.Step == "Done" then
		running = false
		washing = false
		clearHighlight()
		card.Visible = true
		title.Text = "🎉 첫 수익 달성!"
		body.Text = string.format("%d초 만에 +%s 벌었어요", state.Seconds or 0, Format.Money(state.Total or 0))
		hint.Text = "다음: 부품 교체와 도색으로 차 값을 올려 보세요 (곧 열려요)"
		timer.Text = ""
		task.delay(7, function()
			if not running then
				card.Visible = false
			end
		end)
	end
end)
