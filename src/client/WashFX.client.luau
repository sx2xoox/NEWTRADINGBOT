--!strict
-- 세차 손맛 연출 (클라이언트)
--   · 덩어리가 터질 때: 진흙 파편 + 물방울 폭발, "+$12" 떠오르는 글자, 콤보 표시, 팝 소리(콤보마다 음이 올라감),
--     내 덩어리면 화면이 살짝 흔들림
--   · 상단 세차 진행 바 (7 / 12)
--   · 전부 끝나면 정산 패널

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiScale = require(Shared:WaitForChild("UiScale"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local FONT = Enum.Font.FredokaOne
local CASH_GREEN = Color3.fromRGB(90, 230, 110)
local COMBO_ORANGE = Color3.fromRGB(255, 170, 40)

----------------------------------------------------------------------
-- 월드 연출
----------------------------------------------------------------------
local fxFolder = Instance.new("Folder")
fxFolder.Name = "WashFX"
fxFolder.Parent = workspace

local function emitter(parent: Instance, color: ColorSequence, size: number, speed: NumberRange): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Color = color
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, size * 0.2) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Speed = speed
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -50, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-200, 200)
	e.Parent = parent
	return e
end

local function floatingText(anchor: BasePart, text: string, color: Color3, big: boolean)
	local gui = Instance.new("BillboardGui")
	local uiScale = UiScale.Get()
	gui.Size = UDim2.fromOffset((if big then 220 else 160) * uiScale, (if big then 64 else 48) * uiScale)
	gui.StudsOffset = Vector3.new(0, 1, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = FONT
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = label
	gui.Adornee = anchor
	gui.Parent = anchor

	-- 톡 튀어나왔다가 위로 떠오르며 사라짐
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	TweenService:Create(gui, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = Vector3.new(0, 4, 0),
	}):Play()
	task.delay(0.7, function()
		TweenService:Create(label, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, TweenInfo.new(0.5), { Transparency = 1 }):Play()
	end)
end

local function playSound(parent: Instance, soundId: string, speed: number, volume: number)
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.PlaybackSpeed = speed
	s.Volume = volume
	s.RollOffMaxDistance = 80
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 3)
end

local function shakeCamera(strength: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local r = Random.new()
	humanoid.CameraOffset = Vector3.new(r:NextNumber(-1, 1), r:NextNumber(-1, 1), 0) * strength
	TweenService:Create(humanoid, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CameraOffset = Vector3.zero,
	}):Play()
end

Remotes.Get("DirtPopped").OnClientEvent
	:Connect(function(position: Vector3, cash: number, combo: number, ownerUserId: number)
		local anchor = Instance.new("Part")
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.Position = position
		anchor.Parent = fxFolder
		Debris:AddItem(anchor, 2)

		local mud = emitter(
			anchor,
			ColorSequence.new(Color3.fromRGB(110, 80, 50), Color3.fromRGB(80, 58, 36)),
			0.55,
			NumberRange.new(12, 22)
		)
		mud:Emit(14 + combo * 2)
		local water = emitter(
			anchor,
			ColorSequence.new(Color3.fromRGB(230, 245, 255), Color3.fromRGB(120, 200, 255)),
			0.35,
			NumberRange.new(8, 16)
		)
		water.LightEmission = 0.5
		water:Emit(12)

		local mine = ownerUserId == player.UserId
		if combo >= 2 then
			floatingText(anchor, string.format("+%s  콤보 x%d!", Format.Money(cash), combo), COMBO_ORANGE, true)
		else
			floatingText(anchor, "+" .. Format.Money(cash), CASH_GREEN, false)
		end
		playSound(anchor, Config.Sounds.Pop, 1 + 0.1 * (combo - 1), if mine then 0.7 else 0.3)
		if mine then
			shakeCamera(0.12 + 0.03 * combo)
		end
	end)

----------------------------------------------------------------------
-- 세차 진행 바 (HUD 아래)
----------------------------------------------------------------------
local screen = Instance.new("ScreenGui")
screen.Name = "WashUI"
screen.ResetOnSpawn = false
screen.DisplayOrder = 6
screen.Parent = playerGui

local progress = Instance.new("Frame")
progress.Name = "WashProgress"
progress.AnchorPoint = Vector2.new(0.5, 0)
progress.Position = UDim2.new(0.5, 0, 0, 106) -- HUD 바(8~52)와 토스트(64~100) 아래
progress.Size = UDim2.fromOffset(300, 34)
progress.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
progress.BackgroundTransparency = 0.15
progress.Visible = false
progress.Parent = screen
UiScale.Attach(progress, function(scale)
	progress.Position = UDim2.new(0.5, 0, 0, 106 * scale)
end)
local progressCorner = Instance.new("UICorner")
progressCorner.CornerRadius = UDim.new(0, 17)
progressCorner.Parent = progress
local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Color3.fromRGB(80, 190, 255)
fill.Parent = progress
local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(0, 17)
fillCorner.Parent = fill
local progressLabel = Instance.new("TextLabel")
progressLabel.Size = UDim2.fromScale(1, 1)
progressLabel.BackgroundTransparency = 1
progressLabel.Font = FONT
progressLabel.TextSize = 20
progressLabel.TextColor3 = Color3.new(1, 1, 1)
progressLabel.ZIndex = 2
progressLabel.Parent = progress
local progressStroke = Instance.new("UIStroke")
progressStroke.Thickness = 2
progressStroke.Parent = progressLabel

Remotes.Get("WashProgress").OnClientEvent:Connect(function(popped: number, total: number)
	if total <= 0 then
		progress.Visible = false
		return
	end
	progress.Visible = true
	progressLabel.Text = string.format("💦 세차  %d / %d", popped, total)
	TweenService:Create(fill, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {
		Size = UDim2.fromScale(popped / total, 1),
	}):Play()
end)

----------------------------------------------------------------------
-- 세차 완료 정산 패널
----------------------------------------------------------------------
local function showSummary(summary: { WashCash: number, Bonus: number, Total: number, Seconds: number, Popped: number })
	local panel = Instance.new("Frame")
	panel.Name = "WashSummary"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.42)
	panel.Size = UDim2.fromOffset(360, 230)
	panel.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	panel.BackgroundTransparency = 0.05
	panel.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = panel
	local stroke = Instance.new("UIStroke")
	stroke.Color = CASH_GREEN
	stroke.Thickness = 3
	stroke.Parent = panel
	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = panel
	local list = Instance.new("UIListLayout")
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 16)
	pad.Parent = panel

	local function line(text: string, size: number, color: Color3, order: number)
		local l = Instance.new("TextLabel")
		l.LayoutOrder = order
		l.Size = UDim2.new(1, -24, 0, size + 8)
		l.BackgroundTransparency = 1
		l.Font = FONT
		l.TextSize = size
		l.TextColor3 = color
		l.Text = text
		l.Parent = panel
	end
	line("✨ 세차 완료! ✨", 34, Color3.new(1, 1, 1), 1)
	line(
		string.format("오염 %d개 제거  ·  %d초", summary.Popped, summary.Seconds),
		18,
		Color3.fromRGB(180, 190, 200),
		2
	)
	line("세차 수익  " .. Format.Money(summary.WashCash), 22, CASH_GREEN, 3)
	line("완료 보너스  " .. Format.Money(summary.Bonus), 22, COMBO_ORANGE, 4)
	line("합계  +" .. Format.Money(summary.Total), 30, CASH_GREEN, 5)

	TweenService
		:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = UiScale.Get() })
		:Play()
	playSound(screen, Config.Sounds.Complete, 1, 0.6)
	task.delay(5, function()
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
			:Play()
		task.wait(0.3)
		panel:Destroy()
		progress.Visible = false
	end)
end

Remotes.Get("WashComplete").OnClientEvent:Connect(showSummary)
