--!strict
-- 작은 화면(가로 모드 휴대폰 등)에서 HUD · 안내 카드가 화면을 덮지 않게 줄이는 헬퍼 (클라이언트 전용).
-- 화면 높이가 REFERENCE_HEIGHT 이상이면 1, 그보다 작으면 비율대로 줄인다 (MIN_SCALE 까지).

local UiScale = {}

local REFERENCE_HEIGHT = 560
local MIN_SCALE = 0.6

function UiScale.Get(): number
	local camera = workspace.CurrentCamera
	if not camera then
		return 1
	end
	return math.clamp(camera.ViewportSize.Y / REFERENCE_HEIGHT, MIN_SCALE, 1)
end

-- guiObject 에 UIScale 을 붙이고 화면 크기가 바뀔 때마다 맞춘다.
-- onChanged(scale) 는 위치처럼 UIScale 로 안 바뀌는 값을 함께 맞출 때 쓴다.
function UiScale.Attach(guiObject: GuiObject, onChanged: ((scale: number) -> ())?): UIScale
	local uiScale = Instance.new("UIScale")
	uiScale.Name = "ViewportScale"
	uiScale.Parent = guiObject

	local function update()
		local scale = UiScale.Get()
		uiScale.Scale = scale
		if onChanged then
			onChanged(scale)
		end
	end
	update()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	return uiScale
end

return UiScale
