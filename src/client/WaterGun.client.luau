--!strict
-- 워터건 조작 (클라이언트)
--   · 워터건을 든 상태에서 누르고 있으면 물줄기가 나간다 (Input Action System).
--       마우스: 왼쪽 버튼 / 게임패드: R2 / 터치: 화면 오른쪽 아래 "분사" 버튼
--     (터치에서는 Tool.Activated 가 누르고 있는 동안 계속 오지 않아서 쓰지 않는다)
--   · 조준: 마우스는 커서 지점, 터치·게임패드는 화면 가운데 → 그 방향으로 총구에서 물줄기 (사거리 제한).
--     터치·게임패드는 화면 가운데 기준 원뿔(TOUCH_AIM_CONE) 안의 가장 가까운 내 오염 덩어리를 자동 조준한다.
--   · 물줄기 끝에 내 오염 덩어리가 있으면 서버에 명중을 보낸다.
--     끝점 근처(AIM_ASSIST studs)에 덩어리가 있어도 맞힌 것으로 쳐서 시원하게 터진다.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UiScale = require(Shared:WaitForChild("UiScale"))
local UiStyle = require(script.Parent:WaitForChild("UiStyle"))
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local hitRemote = Remotes.Get("WashHit")

local TOOL_NAME = "WaterGun"
local RANGE = Config.Wash.WaterGunRange
local AIM_ASSIST = 1.6
local TOUCH_AIM_CONE = math.rad(14) -- 터치·게임패드 자동 조준 원뿔 반각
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
local lastSent: { [Instance]: number } = {}
local splashBudget = 0

local function setSpraying(on: boolean)
	on = on and nozzle ~= nil
	if spraying == on then
		return
	end
	spraying = on
	beam.Enabled = on
	if spraySound then
		if on then
			spraySound:Play()
		else
			spraySound:Stop()
		end
	end
end

----------------------------------------------------------------------
-- 입력 (Input Action System): 워터건을 들고 있을 때만 컨텍스트를 켠다
----------------------------------------------------------------------
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local touchGui = Instance.new("ScreenGui")
touchGui.Name = "WaterGunUI"
touchGui.ResetOnSpawn = false
touchGui.DisplayOrder = 5
touchGui.Enabled = false
touchGui.Parent = playerGui

-- 터치 분사 버튼 (점프 버튼 왼쪽). 작은 원형 아케이드 버튼, 화면을 많이 가리지 않게
local SPRAY_SIZE = 84
local sprayButton = Instance.new("TextButton")
sprayButton.Name = "SprayButton"
sprayButton.AnchorPoint = Vector2.new(1, 1)
sprayButton.Position = UDim2.new(1, -150, 1, -36)
sprayButton.Size = UDim2.fromOffset(SPRAY_SIZE, SPRAY_SIZE)
sprayButton.BackgroundColor3 = UiStyle.Colors.Water
sprayButton.BackgroundTransparency = 0.05
sprayButton.AutoButtonColor = true
sprayButton.Font = UiStyle.Font
sprayButton.Text = "💦"
sprayButton.TextSize = 38
sprayButton.TextColor3 = UiStyle.Colors.Text
sprayButton.Parent = touchGui
UiStyle.Corner(sprayButton)
UiStyle.Gloss(sprayButton)
UiStyle.Stroke(sprayButton, Color3.fromRGB(210, 240, 255), 3)
UiScale.Attach(sprayButton)
UiStyle.Shadow(sprayButton, touchGui)

-- 워터건을 손에 쥘 때: 짧은 소리 + 버튼이 톡 튀어나옴
local function equipFeedback()
	local sound = Instance.new("Sound")
	sound.SoundId = Config.Sounds.Equip
	sound.Volume = 0.5
	sound.Parent = workspace.CurrentCamera
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	local viewportScale = sprayButton:FindFirstChild("ViewportScale") :: UIScale?
	if viewportScale then
		local target = UiScale.Get()
		viewportScale.Scale = target * 0.4
		TweenService
			:Create(
				viewportScale,
				TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = target }
			)
			:Play()
	end
end

local inputContext = Instance.new("InputContext")
inputContext.Name = "WaterGunContext"
inputContext.Enabled = false

local sprayAction = Instance.new("InputAction")
sprayAction.Name = "Spray"
sprayAction.Type = Enum.InputActionType.Bool
sprayAction.Parent = inputContext

local function addBinding(name: string, configure: (InputBinding) -> ())
	local binding = Instance.new("InputBinding")
	binding.Name = name
	configure(binding)
	binding.Parent = sprayAction
end
addBinding("MouseBinding", function(b)
	b.KeyCode = Enum.KeyCode.MouseLeftButton
end)
addBinding("GamepadBinding", function(b)
	b.KeyCode = Enum.KeyCode.ButtonR2
end)
addBinding("TouchBinding", function(b)
	b.UIButton = sprayButton
end)
inputContext.Parent = script

sprayAction.StateChanged:Connect(function(state)
	setSpraying(state == true and equippedTool ~= nil)
end)

local function refreshTouchUi()
	touchGui.Enabled = equippedTool ~= nil and UserInputService.PreferredInput == Enum.PreferredInput.Touch
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshTouchUi)

local function bindTool(tool: Tool)
	equippedTool = tool
	local handle = tool:FindFirstChild("Handle")
	nozzle = handle and handle:FindFirstChild("Nozzle") :: Attachment?
	spraySound = handle and handle:FindFirstChild("SpraySound") :: Sound?
	beam.Attachment0 = nozzle
	inputContext.Enabled = true
	refreshTouchUi()
	equipFeedback()

	local unequipConn: RBXScriptConnection
	unequipConn = tool.Unequipped:Connect(function()
		unequipConn:Disconnect()
		setSpraying(false)
		if equippedTool == tool then
			equippedTool = nil
			nozzle = nil
			spraySound = nil
			beam.Attachment0 = nil
			inputContext.Enabled = false
			refreshTouchUi()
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

----------------------------------------------------------------------
-- 매 프레임: 조준 · 연출 · 명중 전송
----------------------------------------------------------------------
local function usesPointer(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
end

local function aimRay(): Ray
	if usesPointer() then
		local mouse = UserInputService:GetMouseLocation()
		return camera:ViewportPointToRay(mouse.X, mouse.Y)
	end
	local size = camera.ViewportSize
	return camera:ViewportPointToRay(size.X / 2, size.Y / 2)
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

-- 총구에서 이 덩어리가 보이는지 (차체 뒤에 숨은 덩어리는 고르지 않는다)
local function canSee(from: Vector3, dirt: BasePart): boolean
	local hit = workspace:Raycast(from, dirt.Position - from, params)
	return hit == nil
		or hit.Instance == dirt
		or (hit.Position - dirt.Position).Magnitude <= dirt.Size.X / 2 + AIM_ASSIST
end

-- 터치·게임패드: 화면 가운데 원뿔 안, 사거리 안, 총구에서 보이는 내 덩어리 중 가장 가운데에 가까운 것
type AimCandidate = { dirt: BasePart, angle: number }

local function autoAimDirt(ray: Ray, from: Vector3): BasePart?
	local candidates: { AimCandidate } = {}
	for _, dirt in CollectionService:GetTagged("Dirt") do
		if dirt:IsA("BasePart") and dirt:GetAttribute("OwnerUserId") == player.UserId then
			if (dirt.Position - from).Magnitude <= RANGE then
				local toDirt = dirt.Position - ray.Origin
				local angle = math.acos(math.clamp(toDirt.Unit:Dot(ray.Direction.Unit), -1, 1))
				if angle < TOUCH_AIM_CONE then
					table.insert(candidates, { dirt = dirt, angle = angle })
				end
			end
		end
	end
	table.sort(candidates, function(a: AimCandidate, b: AimCandidate)
		return a.angle < b.angle
	end)
	for _, c in candidates do
		if canSee(from, c.dirt) then
			return c.dirt
		end
	end
	return nil
end

RunService.RenderStepped:Connect(function(dt)
	local muzzle = nozzle
	if not spraying or not equippedTool or not muzzle then
		beam.Enabled = false
		return
	end
	beam.Enabled = true
	params.FilterDescendantsInstances = { player.Character :: Instance, fxFolder }

	-- 겨눈 곳을 찾고, 총구에서 그곳을 향해 사거리만큼 쏜다
	local ray = aimRay()
	local from = muzzle.WorldPosition
	local target: Vector3
	local assisted = if usesPointer() then nil else autoAimDirt(ray, from)
	if assisted then
		target = assisted.Position
	else
		local viewHit = workspace:Raycast(ray.Origin, ray.Direction * 400, params)
		target = if viewHit then viewHit.Position else ray.Origin + ray.Direction * 400
	end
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
