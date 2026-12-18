# 폐차장 복원 제국 (Junkyard Restoration Empire)

로블록스 MVP. 폐차를 사서 세차, 부품 교체, 도색, 다이노 테스트를 거쳐 되팔거나 전시장에 세워 두는 복원 경영 게임입니다.

## 한 판 루프 (3~5분)

1. **인수**: 즉시 구매하거나 NPC 경매에서 낙찰받습니다.
2. **세차**: 만능 베이에서 워터건으로 오염 덩어리 12~16개를 터뜨립니다. 하나 터질 때마다 +$가 뜹니다.
3. **부품 교체**: 휠, 엔진, 스포일러를 바꿉니다.
4. **도색**
5. **다이노 테스트**: 직접 운전하지 않고, 롤러 위에서 3~5초 가속하는 동안 타이밍 부스트를 한 번 누릅니다. 판매가 +10~20% 보너스가 붙습니다.
6. **판매 또는 전시**: 전시장 슬롯은 3개입니다.

SCRAP(부품용 똥차, 150~200$)은 유압 압축기로 부숴서 부품을 회수합니다.

## 폴더 구조

```
default.project.json        Rojo 프로젝트 (Studio 인스턴스 트리와 파일 매핑)
src/shared/   → ReplicatedStorage.Shared
  Config.luau               차종, 가격, 부품, 도색, 가치 산정, 레벨, 경매, 맵 배치 테이블
  Format.luau               $1,234 형식 숫자 표시
  Remotes.luau              RemoteEvent 단일 진입점
src/server/   → ServerScriptService.Server
  Main.server.luau          서버 진입점
  DataService.luau          현금, 부품, 레벨/XP, 전시 슬롯 저장 (DataStore)
  WorldBuilder.luau         맵 배치 (기본 파트, Assets 모델이 있으면 자동 교체)
  AuctionBoard.luau         NPC 경매 보드 (Day 1은 표시만)
src/client/   → StarterPlayer.StarterPlayerScripts.Client
  HUD.client.luau           상단 HUD: 현금, 부품, 레벨/XP 바, +$ 연출, 토스트
assets/models/              Tripo로 생성한 .glb 에셋
```

## Studio에서 실행하기

로블록스 스튜디오는 Windows와 macOS에서만 돌아갑니다. 아래 두 방법 중 하나를 쓰세요.

### 방법 A: Rojo 실시간 동기화 (권장)

1. 도구를 설치합니다. [Rokit](https://github.com/rojo-rbx/rokit)을 쓰는 경우:
   ```bash
   rokit install
   ```
2. Studio에서 Rojo 플러그인을 설치합니다:
   ```bash
   rojo plugin install
   ```
3. 저장소 폴더에서 Rojo 서버를 켭니다:
   ```bash
   rojo serve
   ```
4. Studio에서 빈 Baseplate를 열고, 플러그인 탭 > Rojo > **Connect**를 누릅니다.
5. **Play(F5)**를 누릅니다.

이후 이 저장소의 파일을 고치면 Studio에 바로 반영됩니다.

### 방법 B: 플레이스 파일로 열기

```bash
rojo build -o JunkyardEmpire.rbxlx
```

만들어진 `JunkyardEmpire.rbxlx`를 더블클릭하면 Studio에서 열립니다.

### 저장(DataStore) 켜기

1. 플레이스를 Roblox에 게시합니다 (파일 > Roblox에 게시).
2. 게임 설정 > 보안 > **API 서비스에 대한 Studio 액세스 사용**을 켭니다.

꺼져 있어도 게임은 동작합니다. 시작 현금 $1,000으로 플레이되고, HUD에 "저장 꺼짐" 안내만 뜹니다.

## 3D 에셋 (Tripo)

| 파일 | 내용 | 삼각형 | 텍스처 |
|---|---|---|---|
| `assets/models/sedan_body.glb` | 세단 차체 (바퀴, 실내 없음) | 8,077 | 1024² |
| `assets/models/wheel_basic.glb` | 기본 휠 | 2,748 | 1024² |
| `assets/models/water_gun.glb` | 고압 워터건 | 3,942 | 1024² |
| `assets/models/crusher.glb` | 유압 압축기 | 7,217 | 1024² |
| `assets/models/dyno_roller.glb` | 다이노 롤러 플랫폼 | 7,989 | 1024² |

미리보기: `assets/models/_preview.png`

- 모두 Roblox 메시 한도(2만 삼각형)와 텍스처 한도(1024×1024) 안에 들어옵니다.
- Studio 3D 가져오기 호환성을 위해 meshopt 압축과 양자화를 풀어서 저장했습니다.
- 모델은 가장 긴 변이 1 단위로 정규화돼 있습니다. 배치할 때 `WorldBuilder`가 목표 크기(studs)로 자동 확대합니다.

### Studio로 가져오기

1. **파일 > 가져오기 > 3D**(또는 Avatar 탭 > Import 3D)에서 `.glb`를 선택합니다.
2. 가져온 모델의 이름을 파일명과 똑같이 바꿉니다. 예: `crusher`, `dyno_roller`, `water_gun`
3. 그 모델을 `ServerStorage > Assets` 폴더에 넣습니다.

다음 플레이부터 `WorldBuilder`가 기본 파트 대신 그 모델을 배치합니다. 차체와 휠은 Day 2 이후 차량 스폰에서 사용합니다.

## 진행 상황

- [x] **Day 1**: Config, DataService, HUD, 맵 배치, 1차 에셋 5종
- [ ] **Day 2**: 세차 손맛 (튜토리얼 세단 스폰, 오염 Part, 워터건 툴, +$ 연출, 60초 첫 정산)
- [ ] Day 3: 즉시 구매와 경매 입찰, 부품 교체
- [ ] Day 4: 도색, 다이노 테스트
- [ ] Day 5: 판매, 전시장, 압축기
