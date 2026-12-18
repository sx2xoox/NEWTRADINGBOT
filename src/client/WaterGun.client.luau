--!strict
-- 워터건 조작 (클라이언트)
--   · 워터건을 든 상태에서 누르고 있으면(마우스 왼쪽 / 화면 터치) 물줄기가 나간다.
--   · 조준: 화면에서 누른 지점 → 그 방향으로 총구에서 물줄기 (사거리 제한).
--   · 물줄기 끝에 내 오염 덩어리가 있으면 서버에 명중을 보낸다.
--     끝점 근처(AIM_ASSIST studs)에 덩어리가 있어도 맞힌 것으로 쳐서 모바일에서도 시원하게 터진다.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local hitRemote = Remotes.Get("WashHit")

local TOOL_NAME = "WaterGun"
local RANGE = Config.Wash.WaterGunRange
local AIM_ASSIST = 1.6
local WATER_COLOR = Color3.fromRGB(120, 200, 255)

----------------------------------------------------------------------
-- 물줄기 연출 오브젝트 (내 화면에만)
----------------------------------------------------------------------
local fxFolder = Instance.new("Folder")
fxFolder.Name = "WaterGunFX"
fxFolder.Parent = workspace

local endPart = Instance.new("Part")
endPart.Name = "SprayEnd"
endPart.Anchored = true
endPart.CanCollide = false
endPart.CanQuery = false
endPart.CanTouch = false
endPart.Transparency = 1
endPart.Size = Vector3.new(0.2, 0.2, 0.2)
endPart.Parent = fxFolder

local endAttachment = Instance.new("Attachment")
endAttachment.Parent = endPart

local splash = Instance.new("ParticleEmitter")
splash.Name = "Splash"
splash.Rate = 0
splash.Color = ColorSequence.new(Color3.fromRGB(230, 245, 255), WATER_COLOR)
splash.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
splash.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
splash.Lifetime = NumberRange.new(0.25, 0.45)
splash.Speed = NumberRange.new(8, 15)
splash.SpreadAngle = Vector2.new(80, 80)
splash.Acceleration = Vector3.new(0, -40, 0)
splash.LightEmission = 0.4
splash.Parent = endAttachment

local beam = Instance.new("Beam")
beam.Name = "WaterBeam"
beam.Color = ColorSequence.new(Color3.fromRGB(200, 235, 255), WATER_COLOR)
beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0.45) })
beam.Width0 = 0.22
beam.Width1 = 0.7
beam.LightEmission = 0.5
beam.FaceCamera = true
beam.Segments = 12
beam.Enabled = false
beam.Attachment1 = endAttachment
beam.Parent = endPart

----------------------------------------------------------------------
-- 상태
----------------------------------------------------------------------
local equippedTool: Tool? = nil
local nozzle: Attachment? = nil
local spraySound: Sound? = nil
local spraying = false
local touchPosition: Vector2? = nil
local lastSent: { [Instance]: number } = {}
local splashBudget = 0

local function setSpraying(on: boolean)
	spraying = on
	beam.Enabled = on and nozzle ~= nil
	if spraySound then
		if on then
			spraySound:Play()
		else
			spraySound:Stop()
		end
	end
end

local function bindTool(tool: Tool)
	equippedTool = tool
	local handle = tool:FindFirstChild("Handle")
	nozzle = handle and handle:FindFirstChild("Nozzle") :: Attachment?
	spraySound = handle and handle:FindFirstChild("SpraySound") :: Sound?
	beam.Attachment0 = nozzle

	tool.Activated:Connect(function()
		setSpraying(true)
	end)
	tool.Deactivated:Connect(function()
		setSpraying(false)
	end)
	tool.Unequipped:Connect(function()
		setSpraying(false)
		if equippedTool == tool then
			equippedTool = nil
			nozzle = nil
			beam.Attachment0 = nil
		end
	end)
end

local function watchCharacter(character: Model)
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child.Name == TOOL_NAME then
			bindTool(child)
		end
	end)
	local existing = character:FindFirstChild(TOOL_NAME)
	if existing and existing:IsA("Tool") then
		bindTool(existing)
	end
end

if player.Character then
	watchCharacter(player.Character)
end
player.CharacterAdded:Connect(watchCharacter)

-- 터치 위치 추적 (모바일 조준)
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		touchPosition = Vector2.new(input.Position.X, input.Position.Y)
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		touchPosition = Vector2.new(input.Position.X, input.Position.Y)
	end
end)

----------------------------------------------------------------------
-- 매 프레임: 조준 · 연출 · 명중 전송
----------------------------------------------------------------------
local function aimRay(): Ray
	if UserInputService.TouchEnabled and touchPosition then
		return camera:ScreenPointToRay(touchPosition.X, touchPosition.Y)
	end
	local mouse = UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(mouse.X, mouse.Y)
end

local function nearestOwnDirt(position: Vector3): BasePart?
	local best, bestDist = nil, AIM_ASSIST
	for _, dirt in CollectionService:GetTagged("Dirt") do
		if dirt:IsA("BasePart") and dirt:GetAttribute("OwnerUserId") == player.UserId then
			local d = (dirt.Position - position).Magnitude - dirt.Size.X / 2
			if d < bestDist then
				best, bestDist = dirt, d
			end
		end
	end
	return best
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

RunService.RenderStepped:Connect(function(dt)
	if not spraying or not equippedTool or not nozzle then
		beam.Enabled = false
		return
	end
	beam.Enabled = true
	params.FilterDescendantsInstances = { player.Character :: Instance, fxFolder }

	-- 화면에서 누른 곳을 찾고, 총구에서 그곳을 향해 사거리만큼 쏜다
	local ray = aimRay()
	local viewHit = workspace:Raycast(ray.Origin, ray.Direction * 400, params)
	local target = if viewHit then viewHit.Position else ray.Origin + ray.Direction * 400
	local from = nozzle.WorldPosition
	local dir = target - from
	if dir.Magnitude > RANGE then
		dir = dir.Unit * RANGE
	end
	local hit = workspace:Raycast(from, dir, params)
	local endPos = if hit then hit.Position else from + dir
	endPart.Position = endPos

	-- 물보라는 맞은 곳에서만, 초당 약 60개
	if hit then
		splashBudget += dt * 60
		local n = math.floor(splashBudget)
		if n > 0 then
			splashBudget -= n
			splash:Emit(n)
		end
	end

	local dirt: BasePart? = nil
	if hit and CollectionService:HasTag(hit.Instance, "Dirt") then
		if hit.Instance:GetAttribute("OwnerUserId") == player.UserId then
			dirt = hit.Instance :: BasePart
		end
	elseif hit then
		dirt = nearestOwnDirt(endPos)
	end
	if dirt then
		local now = os.clock()
		if now - (lastSent[dirt] or 0) >= Config.Wash.HitInterval then
			lastSent[dirt] = now
			hitRemote:FireServer(dirt)
		end
	end
end)

-- 터진 덩어리 기록 정리
CollectionService:GetInstanceRemovedSignal("Dirt"):Connect(function(dirt)
	lastSent[dirt] = nil
end)
