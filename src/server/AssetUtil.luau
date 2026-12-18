--!strict
-- ServerStorage.Assets 에 넣어 둔 가져온 모델(assets/roblox_ready/*.fbx)을 다루는 공용 헬퍼.
-- 모델이 없으면 nil 을 돌려주고, 호출한 쪽이 Studio 기본 파트로 대체물을 만든다.

local ServerStorage = game:GetService("ServerStorage")

local AssetUtil = {}

function AssetUtil.GetTemplate(assetName: string): Instance?
	local assets = ServerStorage:FindFirstChild("Assets")
	return assets and assets:FindFirstChild(assetName)
end

-- 가장 긴 변이 targetSize(studs)가 되도록 맞춘다 (가져오기 단위 설정이 달라도 크기가 일정하게)
function AssetUtil.FitSize(model: Model, targetSize: number)
	local extents = model:GetExtentsSize()
	local longest = math.max(extents.X, extents.Y, extents.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * targetSize / longest)
	end
end

-- 바운딩 박스 "밑면 중앙"이 floorCFrame 에 오도록 놓는다.
-- (가져온 모델의 pivot 위치는 Studio 가져오기 설정에 따라 달라서 직접 맞춘다)
function AssetUtil.PlaceOnFloor(instance: Instance, floorCFrame: CFrame)
	if instance:IsA("Model") then
		instance:PivotTo(CFrame.new(instance:GetPivot().Position))
		local boxCf, boxSize = instance:GetBoundingBox()
		local bottomCenter = boxCf.Position - Vector3.new(0, boxSize.Y / 2, 0)
		local pivotOffset = instance:GetPivot().Position - bottomCenter
		instance:PivotTo(floorCFrame * CFrame.new(pivotOffset))
	elseif instance:IsA("BasePart") then
		instance.CFrame = floorCFrame * CFrame.new(0, instance.Size.Y / 2, 0)
	end
end

function AssetUtil.SetAnchored(instance: Instance, anchored: boolean)
	if instance:IsA("BasePart") then
		instance.Anchored = anchored
	end
	for _, d in instance:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = anchored
		end
	end
end

-- 템플릿을 복제해 크기를 맞추고 바닥에 놓는다. 템플릿이 없으면 nil.
function AssetUtil.Place(assetName: string, floorCFrame: CFrame, parent: Instance, targetSize: number?): Instance?
	local template = AssetUtil.GetTemplate(assetName)
	if not template then
		return nil
	end
	local clone = template:Clone()
	if targetSize and clone:IsA("Model") then
		AssetUtil.FitSize(clone, targetSize)
	end
	AssetUtil.PlaceOnFloor(clone, floorCFrame)
	AssetUtil.SetAnchored(clone, true)
	clone.Name = assetName
	clone.Parent = parent
	return clone
end

return AssetUtil
