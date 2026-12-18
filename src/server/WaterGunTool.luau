--!strict
-- 워터건 Tool 생성 · 지급.
--   · ServerStorage.Assets.water_gun 이 있으면 그 MeshPart 를 손잡이로 쓰고, 없으면 파란 블록.
--   · 총구 위치는 Handle 안의 "Nozzle" Attachment (물줄기가 여기서 나간다).
--   · 복원 베이의 워터건 거치대에 ProximityPrompt 를 달아 언제든 다시 집을 수 있다.
--   · 손에 쥔 각도가 어색하면 아래 GRIP 값만 조정하면 된다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local AssetUtil = require(script.Parent:WaitForChild("AssetUtil"))

local TOOL_NAME = "WaterGun"
local GUN_LENGTH = 2.5 -- studs
local GRIP = CFrame.new(0, -0.35, 0.35)

local WaterGunTool = {}

local function findMeshPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	return instance:FindFirstChildWhichIsA("MeshPart", true) or instance:FindFirstChildWhichIsA("BasePart", true)
end

local function buildTool(): Tool
	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.ToolTip = "누르고 있으면 물이 나가요"
	tool.CanBeDropped = false
	tool.RequiresHandle = true

	local handle: BasePart
	local template = AssetUtil.GetTemplate("water_gun")
	local mesh = template and findMeshPart(template)
	if mesh then
		handle = mesh:Clone()
		local s = handle.Size
		handle.Size = s * (GUN_LENGTH / math.max(s.X, s.Y, s.Z))
	else
		local part = Instance.new("Part")
		part.Size = Vector3.new(0.45, 1.1, GUN_LENGTH)
		part.Color = Color3.fromRGB(40, 110, 220)
		part.Material = Enum.Material.SmoothPlastic
		handle = part
	end
	handle.Name = "Handle"
	handle.Anchored = false
	handle.CanCollide = false
	handle.Massless = true
	for _, child in handle:GetChildren() do
		if child:IsA("Attachment") then
			child:Destroy()
		end
	end

	-- 총구: 정면(-Z) 끝, 위쪽 1/4 높이
	local nozzle = Instance.new("Attachment")
	nozzle.Name = "Nozzle"
	nozzle.Position = Vector3.new(0, handle.Size.Y * 0.25, -handle.Size.Z / 2)
	nozzle.Parent = handle

	local spray = Instance.new("Sound")
	spray.Name = "SpraySound"
	spray.SoundId = Config.Sounds.Spray
	spray.Looped = true
	spray.Volume = 0.35
	spray.PlaybackSpeed = 1.6
	spray.Parent = handle

	handle.Parent = tool
	tool.Grip = GRIP
	return tool
end

local function hasTool(player: Player): boolean
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	return (backpack ~= nil and backpack:FindFirstChild(TOOL_NAME) ~= nil)
		or (character ~= nil and character:FindFirstChild(TOOL_NAME) ~= nil)
end

-- 워터건을 준다. equip=true 면 바로 손에 쥐어 준다. 리스폰해도 남도록 StarterGear 에도 넣는다.
function WaterGunTool.Give(player: Player, equip: boolean?)
	local starterGear = player:FindFirstChild("StarterGear")
	if starterGear and not starterGear:FindFirstChild(TOOL_NAME) then
		buildTool().Parent = starterGear
	end
	if not hasTool(player) then
		local backpack = player:FindFirstChildOfClass("Backpack")
		if backpack then
			buildTool().Parent = backpack
		end
	end
	if equip then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local backpack = player:FindFirstChildOfClass("Backpack")
		local tool = backpack and backpack:FindFirstChild(TOOL_NAME)
		if humanoid and tool and tool:IsA("Tool") then
			humanoid:EquipTool(tool)
		end
	end
end

function WaterGunTool.Init(world: { WaterGunRack: BasePart })
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TakeWaterGun"
	prompt.ActionText = "워터건 들기"
	prompt.ObjectText = "고압 워터건"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = world.WaterGunRack
	prompt.Triggered:Connect(function(player)
		WaterGunTool.Give(player, true)
	end)
end

return WaterGunTool
