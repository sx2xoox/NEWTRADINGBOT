--!strict
-- 서버 진입점: 맵 배치 → 각 서비스 초기화 → 데이터 로드 시작 순서.
-- (TutorialService 가 PlayerLoaded 를 먼저 구독해야 하므로 DataService.Start 는 마지막)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local Server = script.Parent
local WorldBuilder = require(Server:WaitForChild("WorldBuilder"))
local DataService = require(Server:WaitForChild("DataService"))
local AuctionBoard = require(Server:WaitForChild("AuctionBoard"))
local CarService = require(Server:WaitForChild("CarService"))
local WashService = require(Server:WaitForChild("WashService"))
local WaterGunTool = require(Server:WaitForChild("WaterGunTool"))
local TutorialService = require(Server:WaitForChild("TutorialService"))

Remotes.CreateAll()

local world = WorldBuilder.Build()
CarService.Init(world)
WashService.Init()
WaterGunTool.Init(world)
TutorialService.Init()
AuctionBoard.Start(world.AuctionBoard)

DataService.Start()

print("[JRE] 서버 준비 완료")
