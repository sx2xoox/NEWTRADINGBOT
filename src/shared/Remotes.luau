--!strict
-- RemoteEvent 단일 진입점.
-- 서버는 처음 접근할 때 생성하고, 클라이언트는 생성될 때까지 기다린다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

-- 여기 없는 이름은 Get() 에서 에러를 낸다 (오타 방지)
local EVENT_NAMES = {
	CashPopup = true, -- 서버 -> 클라: (amount: number, reason: string?) 화면에 +$ 표시
	Notify = true, -- 서버 -> 클라: (message: string) 토스트 알림
	LevelUp = true, -- 서버 -> 클라: (newLevel: number)

	-- Day 2: 세차
	WashHit = true, -- 클라 -> 서버: (dirt: BasePart) 워터건이 오염 덩어리를 맞힘
	DirtPopped = true, -- 서버 -> 전체: (position: Vector3, cash: number, combo: number, ownerUserId: number)
	WashProgress = true, -- 서버 -> 소유자: (popped: number, total: number)
	WashComplete = true, -- 서버 -> 소유자: (summary: { WashCash, Bonus, Total, Seconds })

	-- Day 2: 튜토리얼
	TutorialState = true, -- 서버 -> 클라: (state: { Active, Step, EndsAt, Total })
}

local Remotes = {}

local function getFolder(): Folder
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end
		return folder :: Folder
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

function Remotes.Get(name: string): RemoteEvent
	assert(EVENT_NAMES[name], "등록되지 않은 Remote 이름: " .. name)
	local folder = getFolder()
	if RunService:IsServer() then
		local existing = folder:FindFirstChild(name)
		if existing then
			return existing :: RemoteEvent
		end
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	return folder:WaitForChild(name) :: RemoteEvent
end

-- 서버 시작 시 한 번 호출해서 모든 Remote 를 미리 만든다
function Remotes.CreateAll()
	assert(RunService:IsServer(), "CreateAll 은 서버 전용")
	for name in EVENT_NAMES do
		Remotes.Get(name)
	end
end

return Remotes
