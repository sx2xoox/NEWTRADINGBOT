--!strict
-- 세차 손맛 연출 (클라이언트)
--   · 덩어리가 터질 때: 진흙 파편 + 물방울 폭발, "+$12" 떠오르는 글자, 콤보 표시, 팝 소리(콤보마다 음이 올라감),
--     내 덩어리면 화면이 살짝 흔들림
--   · 진행은 위쪽 1줄 배너에 "💦 진흙 터뜨리기 7 / 12" (ObjectiveBanner)
--   · 전부 끝나면: 차 위로 반짝이 폭발 + 큰 "+$" 글자 + 완료음 + 배너에 한 줄 정산

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiScale = require(Shared:WaitForChild("UiScale"))
local ObjectiveBanner = require(script.Parent:WaitForChild("ObjectiveBanner"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local player = Players.LocalPlayer

local FONT = UiStyle.Font
local CASH_GREEN = UiStyle.Colors.Cash
local COMBO_ORANGE = UiStyle.Colors.Combo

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
	gui.MaxDistance = 60 -- 숫자 팝업은 근처에서만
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
-- 세차 진행 (위쪽 1줄 배너)
----------------------------------------------------------------------
Remotes.Get("WashProgress").OnClientEvent:Connect(function(popped: number, total: number)
	if total <= 0 then
		ObjectiveBanner.SetObjective(nil)
		return
	end
	ObjectiveBanner.SetObjective(string.format("💦 진흙 터뜨리기  %d / %d", popped, total), popped / total)
end)

----------------------------------------------------------------------
-- 세차 완료: 차 위 반짝이 폭발 + 큰 +$ + 완료음 + 배너 한 줄 정산
----------------------------------------------------------------------
local function myCarTop(): Vector3?
	local junkyard = workspace:FindFirstChild("Junkyard")
	local cars = junkyard and junkyard:FindFirstChild("Cars")
	local car = cars and cars:FindFirstChild("Car_" .. player.UserId)
	if car and car:IsA("Model") then
		local cf, size = car:GetBoundingBox()
		return cf.Position + Vector3.new(0, size.Y / 2 + 1, 0)
	end
	return nil
end

local function celebrate(position: Vector3, total: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position
	anchor.Parent = fxFolder
	Debris:AddItem(anchor, 3)

	local sparkle = emitter(
		anchor,
		ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 230, 120)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(140, 230, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
		}),
		0.45,
		NumberRange.new(14, 26)
	)
	sparkle.LightEmission = 0.8
	sparkle.Acceleration = Vector3.new(0, -30, 0)
	sparkle.Lifetime = NumberRange.new(0.6, 1.1)
	sparkle:Emit(60)
	floatingText(anchor, "+" .. Format.Money(total), CASH_GREEN, true)
	playSound(anchor, Config.Sounds.Complete, 1, 0.6)
	shakeCamera(0.25)
end

Remotes.Get("WashComplete").OnClientEvent
	:Connect(function(summary: { WashCash: number, Bonus: number, Total: number, Seconds: number, Popped: number })
		ObjectiveBanner.SetObjective(nil)
		local top = myCarTop()
		if top then
			celebrate(top, summary.Total)
		end
		ObjectiveBanner.Flash(
			string.format(
				"✨ 세차 완료! +%s  (보너스 %s)",
				Format.Money(summary.Total),
				Format.Money(summary.Bonus)
			),
			CASH_GREEN,
			3.5
		)
	end)
