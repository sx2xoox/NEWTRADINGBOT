--!strict
-- 화면 위쪽 HUD 바로 아래의 얇은 1줄 배너 (클라이언트 공용). 임무 · 안내 · 알림은 모두 여기로만 보낸다.
--   · SetObjective(text, progress?): 지금 할 일 한 줄 + 뒤에 채워지는 진행 막대 (nil 이면 지움)
--   · SetTimer(text?): 임무 줄 끝에 붙는 남은 시간
--   · Flash(text, color?, seconds?): 잠깐 띄우는 알림. 여러 개면 차례로 보여 주고 끝나면 임무 줄로 돌아간다
-- 2줄 이상 쓰지 않는다: 줄바꿈 없이, 넘치면 끝을 … 로 자른다 (CLAUDE.md 규칙 2).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiScale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiScale"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local C = UiStyle.Colors
local TOP = 8 + 44 + UiStyle.Margin -- HUD 바(위 여백 8 + 높이 44) 아래
local HEIGHT = 30
local MAX_WIDTH = 460

local ObjectiveBanner = {}

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

local screen = Instance.new("ScreenGui")
screen.Name = "ObjectiveBanner"
screen.ResetOnSpawn = false
screen.DisplayOrder = 6
screen.Parent = playerGui

local banner = Instance.new("Frame")
banner.Name = "Banner"
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.Position = UDim2.new(0.5, 0, 0, TOP)
banner.Size = UDim2.fromOffset(0, HEIGHT)
banner.AutomaticSize = Enum.AutomaticSize.X
banner.BackgroundColor3 = C.Panel
banner.BackgroundTransparency = 0.1
banner.ClipsDescendants = true
banner.Visible = false
banner.ZIndex = 1
banner.Parent = screen
UiStyle.Corner(banner)
UiStyle.Gloss(banner)
local stroke = UiStyle.Stroke(banner, C.Water, 2)
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MaxSize = Vector2.new(MAX_WIDTH, HEIGHT)
sizeLimit.Parent = banner
local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 14)
pad.PaddingRight = UDim.new(0, 14)
pad.Parent = banner

-- 진행 막대 (글자 뒤)
local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.Position = UDim2.fromOffset(-14, 0)
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = C.Water
fill.BackgroundTransparency = 0.35
fill.BorderSizePixel = 0
fill.Visible = false
fill.ZIndex = 1
fill.Parent = banner

local label = Instance.new("TextLabel")
label.Name = "Text"
label.Size = UDim2.fromScale(0, 1)
label.AutomaticSize = Enum.AutomaticSize.X
label.BackgroundTransparency = 1
label.Font = UiStyle.Font
label.TextSize = 17
label.TextColor3 = C.Text
label.TextWrapped = false
label.TextTruncate = Enum.TextTruncate.AtEnd
label.ZIndex = 2
label.Text = ""
label.Parent = banner
local labelLimit = Instance.new("UISizeConstraint")
labelLimit.MaxSize = Vector2.new(MAX_WIDTH - 28, HEIGHT)
labelLimit.Parent = label
UiStyle.TextStroke(label)

local pop = Instance.new("UIScale")
pop.Parent = label

UiScale.Attach(banner, function(scale)
	banner.Position = UDim2.new(0.5, 0, 0, TOP * scale)
end)
UiStyle.Shadow(banner, screen)

----------------------------------------------------------------------
-- 상태
----------------------------------------------------------------------
type FlashItem = { text: string, color: Color3, seconds: number }

local objectiveText: string? = nil
local objectiveProgress: number? = nil
local timerText: string? = nil
local flashQueue: { FlashItem } = {}
local flashing = false

local function render()
	if flashing then
		return
	end
	if not objectiveText then
		banner.Visible = false
		return
	end
	banner.Visible = true
	stroke.Color = C.Water
	label.Text = if timerText then objectiveText .. "   " .. timerText else objectiveText
	fill.Visible = objectiveProgress ~= nil
	if objectiveProgress then
		-- 배너 안쪽 폭(패딩 포함) 기준으로 채운다
		TweenService:Create(fill, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {
			Size = UDim2.new(objectiveProgress, 28 * objectiveProgress, 1, 0),
		}):Play()
	end
end

local function popText()
	pop.Scale = 0.6
	TweenService:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function runFlashes()
	if flashing then
		return
	end
	flashing = true
	while #flashQueue > 0 do
		local item = table.remove(flashQueue, 1) :: FlashItem
		banner.Visible = true
		fill.Visible = false
		stroke.Color = item.color
		label.Text = item.text
		popText()
		task.wait(item.seconds)
	end
	flashing = false
	render()
end

function ObjectiveBanner.SetObjective(text: string?, progress: number?)
	local changed = text ~= objectiveText
	objectiveText = text
	objectiveProgress = if progress then math.clamp(progress, 0, 1) else nil
	render()
	if changed and text and not flashing then
		popText()
	end
end

function ObjectiveBanner.SetTimer(text: string?)
	timerText = text
	render()
end

function ObjectiveBanner.Flash(text: string, color: Color3?, seconds: number?)
	table.insert(flashQueue, { text = text, color = color or C.Accent, seconds = seconds or 3 })
	task.spawn(runFlashes)
end

return ObjectiveBanner
