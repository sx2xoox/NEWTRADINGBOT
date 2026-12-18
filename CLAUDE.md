# 폐차장 복원 제국 (Junkyard Restoration Empire): 작업 규칙

Rojo 프로젝트다. 구조와 실행 방법은 README.md를 본다. 아래 규칙은 모든 작업에 항상 적용한다.

## 비주얼 · UI 규칙 (슬롭 방지)

1. **3D 간판(BillboardGui) 제한**
   - 화면을 가리는 큰 공중 간판은 만들지 않는다.
   - 구역 안내는 `MaxDistance = 35` 이하로 두어 가까이 갔을 때만 작게 뜨게 한다. 바닥 안내(SurfaceGui·데칼)나 표지판 파트로 대신해도 된다.
   - 공용 헬퍼: `WorldBuilder`의 `addBillboard` (거리·크기 제한 포함).

2. **모바일 우선 초슬림 UI**
   - 2줄 이상의 설명 팝업은 만들지 않는다. 임무와 안내는 화면 위쪽의 얇은 1줄 배너(`src/client/ObjectiveBanner.luau`)로만 보여 준다.
   - 버튼과 HUD는 화면의 15% 이상을 가리지 않는다. 작고 선명한 카툰·아케이드 스타일로 통일한다: 둥근 모서리, 은은한 그림자, 고정 여백 (`src/client/UiStyle.luau`).

3. **임시 파트 디테일**
   - `ServerStorage.Assets`에 실제 모델(FBX)이 있으면 항상 그것을 먼저 쓴다 (`AssetUtil`).
   - Studio 기본 파트로 환경·소품을 만들 때도 단색 블록 하나로 두지 않는다. 테두리, 안전선, 배관, 타이어, 공구함 같은 보조 파트를 2~3개 이상 조합한다.

4. **조명과 타격감**
   - `Lighting` 톤을 유지한다: 오후 햇살 `ClockTime 16.5`, `Atmosphere`, `ColorCorrection`, 약한 `Bloom` (`default.project.json`).
   - 모든 상호작용(세차, 부품 장착, 도색, 판매 등)에는 파티클, 짧은 사운드, `+$` 숫자 팝업, 부드러운 Tween 중 2가지 이상을 넣는다.

5. **기능을 붙일 때마다 자동 검증**
   - Studio Play 테스트를 휴대폰 해상도(기기 시뮬레이터)로 돌려 UI 겹침, 글자 잘림, 콘솔 오류가 없는지 직접 확인한다.
   - 커밋 전에 `luau-lsp analyze`(strict), `selene src`, `stylua --check src`, `rojo build`를 통과시킨다 (명령은 README의 "코드 검사").
