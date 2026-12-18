--!strict
-- 서버 진입점: 맵 배치 → 데이터 → 경매 보드 순서로 시작한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local AuctionBoard = require(script.Parent:WaitForChild("AuctionBoard"))

Remotes.CreateAll()

local world = WorldBuilder.Build()
DataService.Start()
AuctionBoard.Start(world.AuctionBoard)

DataService.PlayerLoaded:Connect(function(player: Player, data)
	if not data.TutorialDone then
		-- Day 2: 여기서 진흙투성이 세단을 world.BayCarAnchor 에 스폰하고 60초 튜토리얼을 시작한다
		Remotes.Get("Notify"):FireClient(player, "폐차장에 오신 걸 환영합니다! 🚗")
	end
end)

print("[JRE] 서버 준비 완료")
