--!strict
-- 첫 60초 튜토리얼 안내 (클라이언트)
--   · 위쪽 1줄 배너: 임무 제목 → 조작법 → (세차 진행 줄 끝에) 남은 시간
--   · 내 차에 노란 외곽선(Highlight)
--   · 완료하면 배너에 "첫 임무 완료" 를 잠깐 띄운다
-- 긴 설명 카드는 쓰지 않는다 (CLAUDE.md 규칙 2).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ObjectiveBanner = require(script.Parent:WaitForChild("ObjectiveBanner"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))

local YELLOW = UiStyle.Colors.Accent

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

-- 조작 안내 한 줄 (지금 쓰는 입력 장치 기준)
local function controlHint(): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Touch then
		return "💦 버튼을 누른 채 진흙을 겨눠요"
	elseif preferred == Enum.PreferredInput.Gamepad then
		return "🎮 R2 를 누른 채 진흙을 겨눠요"
	end
	return "🖱️ 왼쪽 버튼을 누른 채 진흙을 겨눠요"
end

local lastShown = -1
RunService.Heartbeat:Connect(function()
	if not running then
		return
	end
	local left = math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow()))
	if left == lastShown then
		return
	end
	lastShown = left
	-- 시간이 지나도 실패는 없다. 0 이 되면 시간 표시만 지운다
	ObjectiveBanner.SetTimer(if left > 0 then "⏱ " .. Format.Clock(left) else nil)
end)

Remotes.Get("TutorialState").OnClientEvent:Connect(function(state: { [string]: any })
	if state.Step == "Wash" then
		running = true
		lastShown = -1
		endsAt = state.EndsAt
		ObjectiveBanner.Flash("🎯 첫 임무: 진흙투성이 세단 세차", YELLOW, 2.5)
		ObjectiveBanner.Flash(controlHint(), UiStyle.Colors.Water, 4)
		highlightCar(state.CarName)
	elseif state.Step == "Done" then
		running = false
		ObjectiveBanner.SetTimer(nil)
		clearHighlight()
		ObjectiveBanner.Flash("🎉 첫 임무 완료! 다음은 부품 교체", YELLOW, 4)
	end
end)
