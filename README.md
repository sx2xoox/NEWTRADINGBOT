# 폐차장 복원 제국 (Junkyard Restoration Empire)

로블록스 MVP. 폐차를 사서 세차, 부품 교체, 도색, 다이노 테스트를 거쳐 되팔거나 전시장에 세워 두는 복원 경영 게임입니다.

작업 규칙(간판 거리 제한, 1줄 배너 UI, 소품 디테일, 조명 톤, 검증 절차)은 [CLAUDE.md](CLAUDE.md)에 있습니다.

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
  UiScale.luau              작은 화면(가로 휴대폰)에서 HUD·배너·버튼을 줄이는 헬퍼
src/server/   → ServerScriptService.Server
  Main.server.luau          서버 진입점 (서비스 초기화 순서, DataService.Start 는 마지막)
  DataService.luau          현금, 부품, 레벨/XP, 전시 슬롯 저장 (DataStore)
  WorldBuilder.luau         맵 배치 (기본 파트, Assets 모델이 있으면 자동 교체)
  AuctionBoard.luau         NPC 경매 보드 (Day 1은 표시만)
  AssetUtil.luau            ServerStorage.Assets 모델 복제·크기 맞춤·바닥 배치
  CarService.luau           작업 차량 스폰 (에셋 조립 또는 기본 파트), Body 만 도색
  WashService.luau          오염 덩어리 배치, 명중 서버 검증, 콤보·완료 보너스
  WaterGunTool.luau         워터건 Tool 지급 (StarterGear 포함), 거치대 ProximityPrompt
  TutorialService.luau      첫 접속 60초 튜토리얼 (세단 + 워터건 + 첫 정산)
src/client/   → StarterPlayer.StarterPlayerScripts.Client
  HUD.client.luau           상단 HUD: 현금, 부품, 레벨/XP 바, +$ 연출 (알림은 배너로)
  WaterGun.client.luau      분사 입력 (Input Action System), 조준·자동 조준, 물줄기, 명중 전송
  WashFX.client.luau        터질 때 파티클·+$ 글자·팝 소리·화면 흔들림, 배너 진행 표시, 완료 반짝이·완료음
  Tutorial.client.luau      배너에 첫 임무·조작법·남은 시간, 내 차 Highlight
  ObjectiveBanner.luau      HUD 아래 얇은 1줄 배너: 임무·진행 막대·타이머·알림 큐
  UiStyle.luau              공용 카툰 스타일: 둥근 모서리, 그라데이션, 그림자, 고정 여백
assets/models/              Tripo 원본 .glb
assets/roblox_ready/        Blender 후처리한 Roblox용 .fbx (Studio에는 이것을 가져온다)
tools/blender/              후처리 스크립트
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

### 조작 (세차)

| 입력 | 분사 | 조준 |
|---|---|---|
| 마우스·키보드 | 왼쪽 버튼을 누르고 있기 | 마우스 커서 |
| 터치 | 오른쪽 아래 💦 분사 버튼을 누르고 있기 | 화면 가운데 (원뿔 14° 안의 보이는 진흙 자동 조준) |
| 게임패드 | R2 | 화면 가운데 (자동 조준) |

분사는 Input Action System(`InputContext` / `InputAction`)으로 받습니다. 터치에서는 `Tool.Activated`가 누르고 있는 동안 계속 오지 않아서 쓰지 않습니다.

### 코드 검사

```bash
rojo sourcemap default.project.json -o sourcemap.json
```

```bash
luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json --definitions=globalTypes.d.luau src
```

```bash
selene src && stylua --check src
```

`globalTypes.d.luau`는 [luau-lsp 저장소](https://github.com/JohnnyMorganz/luau-lsp/blob/main/scripts/globalTypes.d.luau)에서 받습니다.

### 방법 B: 플레이스 파일로 열기

```bash
rojo build -o JunkyardEmpire.rbxlx
```

만들어진 `JunkyardEmpire.rbxlx`를 더블클릭하면 Studio에서 열립니다.

### 저장(DataStore) 켜기

1. 플레이스를 Roblox에 게시합니다 (파일 > Roblox에 게시).
2. 게임 설정 > 보안 > **API 서비스에 대한 Studio 액세스 사용**을 켭니다.

꺼져 있어도 게임은 동작합니다. 시작 현금 $1,000으로 플레이되고, HUD에 "저장 꺼짐" 안내만 뜹니다.

## 3D 에셋

에셋은 두 단계로 관리합니다. Tripo로 생성한 원본을 `assets/models/`에 두고, Blender로 후처리한 Roblox용 FBX를 `assets/roblox_ready/`에 둡니다. **Studio에는 `roblox_ready`의 FBX만 가져오세요.**

### Roblox용 결과물 (`assets/roblox_ready/`)

| 파일 | 오브젝트 (MeshPart) | 삼각형 | 크기 X×Y×Z (studs) | 원점 |
|---|---|---|---|---|
| `sedan_body.fbx` | `Body` 2,884 / `Trim_Glass` 4,715 | 7,599 | 8.0 × 4.7 × 16.0 | 밑면 중앙 |
| `wheel_basic.fbx` | `wheel_basic` | 2,433 | 0.9 × 2.6 × 2.6 | 정중앙 |
| `water_gun.fbx` | `water_gun` | 3,942 | 0.5 × 1.4 × 2.5 | 밑면 중앙 |
| `crusher.fbx` | `crusher` | 7,217 | 18.9 × 20.0 × 16.3 | 밑면 중앙 |
| `dyno_roller.fbx` | `dyno_roller` | 7,989 | 22.0 × 9.4 × 16.4 | 밑면 중앙 |

- 미리보기: `assets/roblox_ready/_preview.png`. 열마다 정면(-Z), 오른쪽(+X), 3/4 시점이고, 분홍 화살표가 Roblox 정면(-Z)입니다. 세단 `Body`는 도색 예시로 빨강을 칠해 렌더링했습니다.
- 텍스처는 FBX 안에 들어 있습니다. 수동으로 지정할 때 쓸 사본은 `textures/`에 있습니다.
- 처리 결과의 세부 수치는 `report.json`에 있습니다.

### 후처리 규칙 (`tools/blender/roblox_postprocess.py`)

1. **폴리곤**: 오브젝트 합계가 8,000 삼각형을 넘으면 Decimate(Collapse)로 7,600까지 줄입니다. glTF 가져오기에서 UV 경계마다 갈라진 정점은 먼저 합칩니다.
2. **원점과 정면**: 원점은 바운딩 박스 밑면 중앙에 둡니다(휠은 정중앙). 정면은 Roblox -Z, 위는 +Y로 맞춥니다.
   - 세단은 그릴이 -Z를 보도록 180° 돌렸습니다.
   - 워터건은 대각선으로 생성돼 있어서, 긴 축을 찾아 총구가 -Z를 보도록 정렬했습니다.
   - 휠은 축이 X 방향입니다.
3. **크기**: 가장 긴 변을 목표 길이(studs)에 맞추고, 1 stud = 0.28 m로 환산해 미터 단위로 저장합니다.
4. **차체 분리**: 세단을 두 오브젝트로 나눕니다.
   - `Body`: 도색될 차체입니다. 텍스처 없이 흰색 단색이라 Roblox에서 `Body.Color`로 바로 칠해집니다.
   - `Trim_Glass`: 유리창, 그릴, 범퍼, 라이트, 실내입니다. 흑백으로 바꾼 텍스처를 써서 차체 색과 상관없이 짙은 회색 유리로 보입니다.
   - Tripo 텍스처는 유리까지 차체와 같은 초록색이라, 색이 아니라 형태로 나눴습니다. 차 폭이 좁아지는 벨트라인 위의 옆면·앞뒤 유리, 앞뒤 끝 아래쪽 범퍼, 텍스처가 아주 어두운 면, 실내 조각이 Trim입니다. 그래서 창틀 기둥(필러) 일부도 Trim 쪽에 들어갑니다.
5. **휠 정리**: 휠 옆면과 바깥으로 튀어나온 브래킷 조각 7개를 지웠습니다.
6. **재질**: Roblox가 FBX에서 읽는 색상 텍스처 1장과 Principled 재질만 남겼습니다. 금속성, 거칠기, 노멀 맵은 뺐습니다.

다시 돌릴 때는 Blender 4.2 이상이 필요합니다. 특정 에셋만 처리하려면 `--` 뒤에 이름을 붙입니다.

```bash
blender --background --python tools/blender/roblox_postprocess.py
```

```bash
blender --background --python tools/blender/roblox_postprocess.py -- sedan_body wheel_basic
```

### Studio로 가져오기

1. **파일 > 가져오기 > 3D**에서 `assets/roblox_ready/<이름>.fbx`를 선택합니다.
2. 가져오기 창에서 크기를 확인합니다. 세단이 약 8 × 4.7 × 16 studs여야 합니다. 크기가 크게 다르면 가져오기 설정의 단위(Scale Unit)를 **Meter**로 바꿉니다.
3. 가져온 모델의 이름을 파일명과 같게 맞춥니다(`crusher`, `dyno_roller`, `water_gun` 등). 그 모델을 `ServerStorage > Assets`에 넣습니다.

다음 플레이부터 `WorldBuilder`가 기본 파트 대신 그 모델을 배치합니다. 크기가 조금 달라도 자동으로 목표 크기에 맞춥니다. 차체와 휠은 Day 2 이후 차량 스폰에서 쓰고, 도색할 때는 `sedan_body` 모델 안의 `Body` MeshPart `Color`만 바꿉니다.

### 원본 (`assets/models/`)

Tripo에서 받은 GLB에서 meshopt 압축과 양자화만 푼 원본입니다. 미리보기: `assets/models/_preview.png`

## 진행 상황

- [x] **Day 1**: Config, DataService, HUD, 맵 배치, 1차 에셋 5종 (Blender 후처리 포함)
- [x] **Day 2**: 세차 손맛 (튜토리얼 세단 스폰, 오염 Part, 워터건 툴, +$ 연출, 60초 첫 정산). Studio 플레이테스트(휴대폰 기기 시뮬레이터)로 확인
- [ ] Day 3: 즉시 구매와 경매 입찰, 부품 교체
- [ ] Day 4: 도색, 다이노 테스트
- [ ] Day 5: 판매, 전시장, 압축기
