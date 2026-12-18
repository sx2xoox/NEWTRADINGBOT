--!strict
-- 공용 UI 스타일 (클라이언트): 작고 선명한 카툰 · 아케이드 톤
--   · 둥근 모서리, 위가 밝고 아래가 살짝 어두운 그라데이션, 은은한 그림자, 고정 여백
--   · 모든 HUD · 배너 · 버튼이 이 값을 쓴다 (CLAUDE.md 규칙 2)

local UiStyle = {}

UiStyle.Font = Enum.Font.FredokaOne
UiStyle.Margin = 8 -- 화면 가장자리 · 요소 사이 고정 여백 (px, UiScale 전)
UiStyle.Colors = {
	Panel = Color3.fromRGB(24, 26, 34),
	Text = Color3.new(1, 1, 1),
	SubText = Color3.fromRGB(190, 200, 210),
	Cash = Color3.fromRGB(90, 230, 110),
	Combo = Color3.fromRGB(255, 170, 40),
	Accent = Color3.fromRGB(255, 210, 60),
	Water = Color3.fromRGB(70, 170, 255),
	Level = Color3.fromRGB(80, 170, 255),
	Parts = Color3.fromRGB(255, 170, 60),
	Warning = Color3.fromRGB(255, 120, 100),
}

function UiStyle.Corner(gui: GuiObject, radius: UDim?): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius or UDim.new(1, 0) -- 기본은 알약 모양
	corner.Parent = gui
	return corner
end

function UiStyle.Stroke(gui: GuiObject, color: Color3, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = gui
	return stroke
end

-- 위는 밝고 아래는 살짝 어둡게 (배경색에 곱해진다)
function UiStyle.Gloss(gui: GuiObject): UIGradient
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 205, 210))
	gradient.Parent = gui
	return gradient
end

-- 글자 외곽선 (밝은 배경 위에서도 읽히게)
function UiStyle.TextStroke(label: TextLabel | TextButton, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = thickness or 1.5
	stroke.Transparency = 0.2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = label
	return stroke
end

----------------------------------------------------------------------
-- 그림자: 대상 바로 아래에 살짝 내려간 반투명 검은 판을 둔다.
-- 대상의 자식으로 두면 대상 위에 그려지므로, ScreenGui 마다 맨 아래층(ShadowLayer)에 따로 그리고
-- 대상의 화면 위치 · 크기 · 표시 여부를 따라가게 한다.
----------------------------------------------------------------------
local SHADOW_OFFSET = 3
local SHADOW_ALPHA = 0.55 -- 대상이 불투명할 때 그림자 불투명도

local function shadowLayer(screen: ScreenGui): Frame
	local layer = screen:FindFirstChild("ShadowLayer")
	if layer and layer:IsA("Frame") then
		return layer
	end
	local frame = Instance.new("Frame")
	frame.Name = "ShadowLayer"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.ZIndex = 0
	frame.Parent = screen
	return frame
end

local function isShown(gui: GuiObject): boolean
	local node: Instance? = gui
	while node and not node:IsA("LayerCollector") do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		end
		node = node.Parent
	end
	return node ~= nil and (node :: LayerCollector).Enabled
end

function UiStyle.Shadow(gui: GuiObject, screen: ScreenGui): Frame
	local layer = shadowLayer(screen)
	local shadow = Instance.new("Frame")
	shadow.Name = gui.Name .. "Shadow"
	shadow.BackgroundColor3 = Color3.new(0, 0, 0)
	shadow.BorderSizePixel = 0
	shadow.ZIndex = 0 -- ZIndexBehavior 가 Global 인 화면에서도 대상(ZIndex 1 이상) 아래에 그린다
	shadow.Parent = layer
	local corner = Instance.new("UICorner")
	corner.Parent = shadow

	local function sync()
		local origin = layer.AbsolutePosition
		local pos = gui.AbsolutePosition - origin
		local size = gui.AbsoluteSize
		shadow.Position = UDim2.fromOffset(pos.X, pos.Y + SHADOW_OFFSET)
		shadow.Size = UDim2.fromOffset(size.X, size.Y)
		local targetCorner = gui:FindFirstChildOfClass("UICorner")
		if targetCorner then
			local r = targetCorner.CornerRadius
			corner.CornerRadius =
				UDim.new(r.Scale, r.Offset * (if size.Y > 0 then size.Y / math.max(gui.Size.Y.Offset, 1) else 1))
		end
		local opacity = (1 - gui.BackgroundTransparency) * (1 - SHADOW_ALPHA)
		shadow.BackgroundTransparency = 1 - opacity
		shadow.Visible = isShown(gui) and size.X > 0 and opacity > 0.01
	end
	for _, prop in { "AbsolutePosition", "AbsoluteSize", "Visible", "BackgroundTransparency" } do
		gui:GetPropertyChangedSignal(prop):Connect(sync)
	end
	screen:GetPropertyChangedSignal("Enabled"):Connect(sync)
	gui.AncestryChanged:Connect(function()
		if not gui:IsDescendantOf(game) then
			shadow:Destroy()
		else
			sync()
		end
	end)
	task.defer(sync)
	return shadow
end

return UiStyle
