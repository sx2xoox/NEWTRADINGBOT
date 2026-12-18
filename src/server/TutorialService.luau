--!strict
-- 첫 60초 튜토리얼: 스폰하자마자 눈앞(복원 베이)에 진흙투성이 세단 + 손에 워터건 → 다 터뜨리면 첫 수익 정산.
-- 제한 시간은 안내용이다. 시간이 지나도 실패 처리하지 않고 끝까지 할 수 있다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local CarService = require(script.Parent:WaitForChild("CarService"))
local WashService = require(script.Parent:WaitForChild("WashService"))
local WaterGunTool = require(script.Parent:WaitForChild("WaterGunTool"))

local T = Config.Tutorial

local TutorialService = {}

local activeTutorials: { [Player]: boolean } = {}

local function shouldRun(data: DataService.PlayerData): boolean
	if not data.TutorialDone then
		return true
	end
	return RunService:IsStudio() and T.AlwaysInStudio
end

local function start(player: Player)
	local character = player.Character or player.CharacterAdded:Wait()
	character:WaitForChild("HumanoidRootPart", 10)
	task.wait(0.5) -- 캐릭터가 땅에 닿을 시간
	if not player.Parent then
		return
	end

	local car = CarService.Spawn(player, T.CarTypeId, 0)
	local total = WashService.Begin(player, car)
	WaterGunTool.Give(player, true)

	activeTutorials[player] = true
	Remotes.Get("TutorialState"):FireClient(player, {
		Active = true,
		Step = "Wash",
		EndsAt = workspace:GetServerTimeNow() + T.DurationSeconds,
		Total = total,
		CarName = car.Model.Name,
	})
end

function TutorialService.Init()
	DataService.PlayerLoaded:Connect(function(player: Player, data: DataService.PlayerData)
		if shouldRun(data) then
			task.spawn(start, player)
		end
	end)

	WashService.Completed:Connect(function(player: Player, summary: WashService.WashSummary)
		if not activeTutorials[player] then
			return
		end
		activeTutorials[player] = nil
		DataService.MarkTutorialDone(player)
		Remotes.Get("TutorialState"):FireClient(player, {
			Active = false,
			Step = "Done",
			Seconds = summary.Seconds,
			Total = summary.Total,
		})
	end)

	Players.PlayerRemoving:Connect(function(player)
		activeTutorials[player] = nil
	end)
end

return TutorialService
