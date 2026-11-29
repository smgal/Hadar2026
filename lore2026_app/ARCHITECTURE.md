# Lore 2026 상세 구조 설계서

- **대상** `lore2026_app`을 처음 수정하는 AI 코딩 에이전트와 개발자
- **코드 기준** `main`의 `047b8c6` · 2026-11-29

사람이 처음 읽을 때는 [그림으로 보는 구조 설계서](ARCHITECTURE.html)를 이용한다. [README](README.md)는 개발자 모드 사용법, [CM2_GUIDE](CM2_GUIDE.md)는 대본 작성 규칙, [HANDOFF](HANDOFF.md)는 플레이 검증 현황과 후속 작업을 담는다. 구조와 호출 순서는 아래에 링크한 코드로 확인한다.

1~7장은 구조와 파일을 빠르게 찾는 용도다. 8장부터는 주요 클래스의 필드와 책임, 액션의 호출 순서, 데이터가 바뀌는 지점과 실패 분기를 설명한다. 마지막 장의 클래스 색인은 수정할 파일을 찾을 때 사용한다.

## 1. 프로젝트 범위와 의존 방향

Flutter 앱 하나에서 로어 3부작을 실행한다. 편별 지도와 사건은 `assets/maps` 및 `assets/ep1`~`ep3`에 있다. 원작 동작을 판단할 때는 [UTF-8 Pascal 참조본](reference/pascal_utf8/README.md)을 편별로 열고 파일과 줄 번호를 근거로 남긴다. 현재 앱의 동작을 판단할 때는 Dart 호출부와 실제 `.cm2`를 확인한다. 저장소의 [`docs/architecture.md`](../docs/architecture.md)는 `hadar2026_app`을 설명한다.

```mermaid
flowchart LR
    App[lore2026_app] --> CM[cm2_script]
    App --> W[lore_world]
    App --> WT[lore_world_text]
    App --> B[lore_battle]
    App --> BT[lore_battle_text]
    WT --> W
    BT --> B
```

화살표는 import 의존 방향이다. 앱이 월드와 전투 사이를 연결한다. 순수 Dart 규칙 패키지끼리 참조할 필요가 생기면 우선 앱의 `LoreBridge`가 필요한 값을 전달할 수 있는지 확인한다.

| 모듈 | 책임 | 공개 진입점 또는 근거 |
| --- | --- | --- |
| Flutter 앱 | 화면, 입력, 문장 표시, 맵·대본·저장·전투의 흐름 조립 | [pubspec](pubspec.yaml), [main](lib/main.dart), [HDGameMain](lib/hd_game_main.dart) |
| `cm2_script` | AST, 파서, 스크립트 실행, 명령·함수 등록, include 로더 | [cm2_script.dart](../packages/cm2_script/lib/cm2_script.dart), [ScriptEngine](../packages/cm2_script/lib/src/cm2_script.dart) |
| `lore_world` | 일행, 장비, 소지품, 능력치, 필드 규칙, 게임 시간, 전투 결과 반영 | [lore_world.dart](../packages/lore_world/lib/lore_world.dart), [월드 API](../packages/lore_world/README.md) |
| `lore_world_text` | 월드 이벤트와 거절 사유를 한국어 문장으로 변환 | [lore_world_text.dart](../packages/lore_world_text/lib/lore_world_text.dart) |
| `lore_battle` | 시드 기반 전투 상태 기계, 전투 규칙, 편별 적 데이터 | [lore_battle.dart](../packages/lore_battle/lib/lore_battle.dart), [전투 계약](../packages/lore_battle/CONTRACT.md) |
| `lore_battle_text` | 전투 이벤트, 이름, 기술, 메뉴 문구와 상태 색 | [lore_battle_text.dart](../packages/lore_battle_text/lib/lore_battle_text.dart) |

다른 패키지에서 가져올 때는 `package:<패키지>/<패키지>.dart` 등 해당 패키지의 공개 진입점을 사용한다. `package:<다른 패키지>/src/...`는 `implementation_imports` 오류다. Dart의 `_`는 라이브러리 범위 가시성이다. 같은 패키지 안의 폴더 간 의존 방향은 코드 리뷰에서 확인한다.

## 2. 앱 내부 계층과 시작 경로

| 위치 | 책임 | 첫 검색 지점 |
| --- | --- | --- |
| `lib/main.dart` | Flutter 시작, 개발자 모드 설정 초기화, 제목 흐름 시작, 대기 중인 맵 이동 실행 | `main`, `MainScreen._initGame`, `_onGameChanged` |
| `lib/hd_game_main.dart` | Flutter 호스트와 앱 포트 조립, 입력 모드 결정, 세션과 호스트 알림 전달 | `HDGameMain._internal`, `init`, `currentInputMode` |
| `lib/presentation/` | Flutter·Bonfire 화면, 키 입력, 맵과 일행 스프라이트, 호스트 구현 | [input_dispatcher](lib/presentation/input/input_dispatcher.dart), [flutter_ui_host](lib/presentation/host/flutter_ui_host.dart) |
| `lib/application/` | 제목, 맵 로드, 타일 사건, 메뉴, 필드, 대본, 저장 및 전투 진행 | [game_session](lib/application/game_session.dart), [ports](lib/application/ports/host_binding.dart) |
| `lib/domain/` | 앱 모델과 상태 자료. 맵·시야·창 데이터·일행 위치·진행 플래그 포함 | [party](lib/domain/party/party.dart), [game_option](lib/domain/game_option.dart), [map_model](lib/domain/map/map_model.dart) |

`HDGameMain`이 `HDHosts.bind(ui, movement, assets)`로 `UiHost`, `PartyMovementHost`, `AssetSource`에 구현을 연결한다. 앱 로직은 포트를 통해 대화, 입력 대기, 이동 연출, 애셋 로드를 요청한다. [`fake_hosts.dart`](test/flow/fake_hosts.dart)도 이 포트로 흐름을 테스트한다. 앱의 `domain` 일부는 `ChangeNotifier`를 사용한다. 순수 Dart 규칙은 `packages/lore_world`와 `packages/lore_battle`에 있다.

```text
main → HDDevMode.init → runApp → MainScreen
     → HDGameMain.init → 화면 애셋 준비 → HDGameSession.init
     → HDTitleFlow.run → 편 선택 → episode.cm2 초기화
     → FLAG_OPENING → 캐릭터 생성 → FLAG_START → 첫 맵 이동 요청
```

위 마지막 줄은 새 게임 경로다. 입력 우선순위는 `window → menu → dialogue → map`이다. `HDInputDispatcher`가 전역 키를 모드별로 전달하고, 지도에서 짧게 눌린 입력은 `HDVirtualInputState`에 저장했다가 `HDPlayerSprite`에서 한 번 소비한다. [제목 흐름](lib/application/title_flow.dart), [입력 우선순위](lib/hd_game_main.dart), [가상 입력 상태](lib/presentation/input/virtual_input_state.dart), [스프라이트 입력과 이동](lib/presentation/panels/player_sprite.dart)

현재 `game_session.dart`와 `script_engine_adapter.dart`, `hd_game_main.dart`와 `input_dispatcher.dart` 사이에는 상호 import가 있다. 새 규칙을 추가할 때는 기존 기능의 소유자와 포트를 우선 찾는다. `HDGameSession`, `HDHosts`, `HDScriptEngine` 등은 앱 수명 동안 공유되는 인스턴스다. 테스트에서 호스트나 애셋을 바꿀 때는 기존 테스트의 초기화와 정리 패턴을 따른다.

## 3. 맵과 CM2 실행

### 파일과 식별자

| 자료 | 역할 |
| --- | --- |
| [`assets/maps/MapInfos.json`](assets/maps/MapInfos.json) | 맵 이름을 ID, JSON, CM2 경로, 맵 종류와 시작 위치에 연결. `E1_Menace`처럼 편별 식별자를 쓴다. |
| [`assets/maps/tiletable.json`](assets/maps/tiletable.json) | 맵 종류와 원작 타일 번호를 앱의 타일 레이어·속성으로 변환. `Map::ChangeTile`에서 사용한다. |
| `assets/epN/*.cm2` | 편별 사건과 연출. `episode.cm2`는 편 전역, 그 외 맵 대본은 맵 수명에 맞춰 로드한다. |
| [`assets/common/const.cm2`](assets/common/const.cm2) | `FLAG_*` 모드와 공통 상수. `FLAG_MAP`은 실행 모드 이름이다. 저장되는 진행 플래그는 `HDGameOption`에 있다. |
| [`assets/common/cm2_symbols.json`](assets/common/cm2_symbols.json) | 동사·함수의 명세. 동사를 추가하거나 서명을 바꾸면 실제 등록 코드와 이 표도 맞춘다. |

`HDScriptEngine`은 `_map`과 `_episode` 두 런타임에 같은 동사를 등록한다. `_map`은 맵 교체 때 대본 및 로컬 실행 상태를 새로 올린다. `_episode`는 편의 여는 글, 새 게임 시작, 예약 사건, 예언을 처리한다. `ScriptEngine.loadFromString`은 최상위 `variable`, `include`, `.assign`을 초기화 과정에서 처리한다. 일반 `run()`은 최상위 `variable`과 `include`를 건너뛰고 나머지 문장을 실행한다. 블록 안 `include`는 그 블록에 들어갈 때 실행된다. [앱 어댑터](lib/application/scripting/script_engine_adapter.dart), [공용 인터프리터](../packages/cm2_script/lib/src/cm2_script.dart)

| 모드 | 진입 조건 |
| --- | --- |
| `FLAG_MAP` 0 | 맵에 들어온 직후 |
| `FLAG_TALK` 1 · `FLAG_SIGN` 2 · `FLAG_ENTER` 4 | 일행이 사람·푯말·입구 방향으로 이동을 시도했을 때, 일행 위치는 유지 |
| `FLAG_EVENT` 3 | 입장 가능한 이벤트 칸을 밟았을 때 |
| `FLAG_TIMER` 5 · `FLAG_START` 7 · `FLAG_PROPHECY` 8 · `FLAG_OPENING` 9 | 편 전역 대본에서 예약 사건·새 게임 시작·예언·캐릭터 생성 전 여는 글 처리 |
| `FLAG_ITEM` 6 | 맵 대본에서 물건 사용 처리 |

`HDTileEventDispatcher.check`는 대화·사건 진행 중 추가 타일 입력을 막는다. 스크립트 대상 타일은 다음 우선순위로 처리한다. 일반 이동과 늪·용암·물 등의 뒤처리는 `HDFieldRules`가 맡는다.

```mermaid
flowchart TD
    Tile["타일 사건"] --> Native{"네이티브 맵 스크립트 있음"}
    Native -->|예| Both["JSON 대사 후 네이티브 스크립트"]
    Native -->|아니오| Cm2{"맵 CM2 로드됨"}
    Cm2 -->|예| Run["좌표와 모드를 설정하고 CM2 실행"]
    Run --> Override{"Event::Override 호출됨"}
    Override -->|예| Done["해당 타일 처리 완료"]
    Override -->|아니오| Json["JSON 대사"]
    Cm2 -->|아니오| Json
```

`runExclusive`는 타일 밖에서 호출한 작업도 실행 중으로 셌다가 마지막 작업이 끝날 때 지도 입력을 허용한다. 맵 전환은 별도로 진행 중인 Future를 공유하며, 새 맵의 입장 대본이 다음 이동을 요청하면 같은 흐름에서 처리한다. [타일 사건 실행기](lib/application/tile_event_dispatcher.dart), [맵 전환 실행기](lib/application/scripting/script_engine_adapter.dart), [필드 처리와 예약 사건](lib/application/field_rules.dart)

### 맵 이동 순서

1. `LoadScript`가 다음 맵과 좌표를 `pendingNavigation`에 기록하고 현재 맵을 비운다. 일반 화면에서는 `MainScreen`이 이를 감지한다.
2. `executePendingNavigation()`이 지도 조작을 잠그고 예약을 소비한다. `HDMapNavigation`이 `MapInfos.json`에서 현재 편의 목적지와 자료를 찾아 `MapBundle`로 돌려준다. `HDGameSession.loadMapFromFile`이 맵별 배우·조명·조우 등의 상태를 초기화하고 자료와 스크립트를 올린다.
3. 좌표가 명시되면 그곳에, 아니면 맵의 시작점이나 중앙에 일행을 배치한다. 입장 방향을 정한 다음 `FLAG_MAP`을 실행한다. `FLAG_MAP`에서 도착 위치와 진행 플래그를 읽을 수 있다.
4. 화면을 갱신하고 페이드를 해제한다. 이전 맵에서 큐에 넣은 도착 문장을 보여 주고 울릴 때가 된 예약 사건을 실행한다. 연속 전환은 같은 Future가 이어서 처리하고, 마지막 도착 절차가 끝나면 지도 입력을 다시 허용한다.

CM2 좌표와 장면 자료 `at`·`goal`은 **1부터**, 앱 지도·일행 위치·`pendingNavigation` 좌표는 **0부터**다. 예를 들어 CM2 `(22, 14)`는 런타임 `(21, 13)`이다. 맵 이동 시 이전 지도 전체를 기억하는 구조가 아니므로 재입장 때 필요한 타일 변화는 저장되는 진행 상태를 읽어 `FLAG_MAP`에서 다시 적용한다. 저장 칸을 불러올 때는 저장된 현재 지도를 복원한다.

근거 [맵 이동 어댑터](lib/application/scripting/script_engine_adapter.dart), [내비게이션과 자료 인덱스](lib/application/map_navigation.dart), [맵 세션](lib/application/game_session.dart), [CM2 작성 규칙](CM2_GUIDE.md)

## 4. 월드와 전투의 경계

```mermaid
sequenceDiagram
    participant W as LoreWorld
    participant A as 앱 전투 Bridge·Runner
    participant B as Battle
    participant UI as 화면·입력
    A->>W: 일행과 소지품 조회
    A->>B: BattleSetup으로 시작
    B-->>A: pendingDecision과 BattleEvent
    A-->>UI: BattleView와 한국어 표시
    UI-->>A: 메뉴 선택
    A->>B: applyCommand 또는 advance
    B-->>A: BattleOutcome
    A->>W: settleBattle(BattleSettlement)
```

1. `HDCm2BattleAdapter`가 등록한 적과 개전 조건을 모은다. `LoreBridge.setupOf()`는 현재 출전 일행을 `CombatantSnapshot`으로 읽고 `BattleSetup`을 만든다.
2. `HDBattleRunner`가 `Battle.pendingDecision`을 읽는다. 질문이 있으면 호스트가 받은 답을 `applyCommand()`로 넘긴다. 질문이 없으면 `advance()`를 부른다. 질문이 남은 상태의 `advance()`는 호출 순서 오류다.
3. 이벤트를 `lore_battle_text`로 문장화하고 상태 변경을 화면에 알린다. 화면은 어댑터의 `active`에서 실시간 `BattleView`를 받는다. 읽기 전용 아군·적 조회로 HP, 상태, 열, 간격을 읽는다.
4. 종료 후 `LoreBridge.settlementOf()`가 `BattleOutcome`을 월드의 `BattleSettlement`로 바꾼다. `LoreWorld.settleBattle()`가 HP·MP·상태, 경험치, 골드, 사용한 화살·아이템, 보조 일원 변화를 반영한다.

| API | 현재 경계 |
| --- | --- |
| `Battle.view`, `BattleView`, `CombatantView`, `EnemyView` | 화면·텍스트의 실시간 조회 계약. 전투 진행 권한은 러너가 가진다. |
| `Battle.applyCommand()`, `advance()` | 러너가 전투를 진행하는 진입점. 내부 난수와 `_setup`은 비공개이며 시작 시 사용량·스냅샷 컬렉션을 복사한다. |
| 엔진이 생성한 `BattleOutcome` | 캐시된 결과의 `combatants`, `consumedItems`, `departedSlots`, `enemies`는 읽기 전용이다. |
| `LoreWorld.seats`, `consumables`, `crystals`, `backpack` | 현재 상태가 반영되는 읽기 전용 컬렉션. 좌석 변경은 `join`, `replace`, `dismiss`, `setAssistant`, `removeAssistant` 등을 이용한다. 아이템은 `give`·`take`, 횃불은 `setTorch`로 변경한다. |
| `Member` | 시나리오 초기화와 월드 규칙이 일부 필드를 갱신한다. `abilities` 8칸과 `skills` 6칸은 고정 길이이며 원소는 갱신할 수 있다. |

월드 좌석은 0번 주인공, 1~4번 동료, 5번 보조 일원이다. 대본의 대원 번호는 1~6이다. 숨겨진 대원은 저장·좌석 자료에 남을 수 있다. `member()`와 `presentSeats`는 현재 드러난 대원만 반환한다. 게임 내 수치를 바꾸는 작업은 기존 명령과 정산 경로부터 확인한다. `gold`·`food`·`arrows` 생성자·필드 검증 통일은 후속 작업이다.

근거 [앱 전투 어댑터](lib/application/battle_bridge/cm2_battle_adapter.dart), [전투 러너](lib/application/battle_bridge/battle_runner.dart), [Bridge](lib/application/battle_bridge/lore_bridge.dart), [전투 모델](../packages/lore_battle/lib/src/model/battle.dart), [월드 모델](../packages/lore_world/lib/src/model/world.dart), [일행 명령과 전투 정산](../packages/lore_world/lib/src/rules/party.dart)

## 5. 상태 소유권, 저장과 장면 재현

| 수명 | 소유자 | 상태 예 |
| --- | --- | --- |
| 한 판 | `HDGameSession.party.world`의 `LoreWorld` | 대원, 장비, 인벤토리, 달력, 필드 버프 |
| 한 판 | `HDGameSession.gameOption`의 `HDGameOption` | 이름 있는 플래그·변수, 현재 맵 이름·종류, CM2 파일 경로 |
| 맵 입장 사이 | `HDGameSession`의 지도와 `HDMapRuntime` | 현재 타일, 배우, 밝힌 영역, 조우 표, 방벽, 지도 음악 |
| 스크립트 로드 사이 | `HDScriptEngine`의 맵·편 `ScriptEngine` | 대본 로컬 변수·문맥, 모드, 대상 좌표 |
| 전투 한 번 | `Battle` | 대기 중인 결정, 현재 전투원, 전투 소지품, 난수 진행, 전투 결과 |

`HDSaveManager`는 SharedPreferences에 저장한다. 앱 외곽 형식은 버전 `100`이고 그 안의 `LoreWorld` 직렬화 버전은 `1`이다. 저장에는 현재 지도 JSON, 맵 런타임, 조명, 예약 사건과 일행·진행 상태가 들어간다. 로드는 일행과 옵션, 맵 메타데이터, 맵·편 스크립트를 준비한 다음 저장된 맵·런타임·위치·방향을 그대로 복원한다. `FLAG_MAP`은 일반 맵 입장과 개발자 장면 점프 경로에서 실행한다. [저장 관리자](lib/application/save_manager.dart), [일행 직렬화](lib/domain/party/party.dart), [월드 저장 계약](../packages/lore_world/lib/src/model/world.dart)

개발자 모드는 저장 칸을 읽는 대신 `assets/dev/epN.json` 장면 자료를 쓴다. `DevSceneBook.resolve()`가 `from` 또는 앞 장면을 따라 변경분을 누적하고 `HDDevJump.jump()`가 새 월드, 플래그·변수, 시각, 필요 시 예약을 구성한다. 목적지를 0부터 세는 좌표로 예약하고 일반 맵 이동 경로에서 `FLAG_MAP`을 실행한다. 장면 파일은 진행 재현용이며 자동 검증은 지도·위치·도달 가능성·이름 등 실제 테스트가 주장하는 범위에서 읽는다. 이야기 장면의 완료는 별도의 플레이 검증으로 확인한다. [장면 자료](lib/application/dev/dev_scenes.dart), [장면 점프 구현](lib/application/dev/dev_jump.dart), [개발자 모드 테스트](test/dev/dev_jump_test.dart)

## 6. 변경 종류별로 먼저 열 파일

| 바꾸려는 것 | 시작 파일 | 이웃 검증 |
| --- | --- | --- |
| 사건, 대사, 선택지, 승리 분기 | 해당 `assets/epN/*.cm2`, [CM2 안내](CM2_GUIDE.md) | CM2 검사기, `test/flow/`, 개발자 모드 실제 장면 |
| 새 CM2 동사 또는 함수 | [스크립트 어댑터](lib/application/scripting/script_engine_adapter.dart) 또는 [world_verbs](lib/application/scripting/world_verbs.dart), [동사 표](assets/common/cm2_symbols.json) | `test/flow/`, CM2 검사기 |
| 맵 입장, 이동, 장애물·타일 | [맵 내비게이션](lib/application/map_navigation.dart), [타일 속성](lib/domain/map/tile_properties.dart), [타일 사건](lib/application/tile_event_dispatcher.dart) | [전체 맵 스모크 테스트](test/flow/all_maps_smoke_test.dart), 해당 장면의 실제 이동 |
| 일행, 장비, 성장, 필드 규칙 | [월드 공개 API](../packages/lore_world/lib/lore_world.dart), `packages/lore_world/lib/src/rules/` | `packages/lore_world/test/`, 필요 시 월드 문장과 앱 연결부 |
| 전투 공식, 적 데이터, 전투 종료 | [전투 모델](../packages/lore_battle/lib/src/model/battle.dart), `packages/lore_battle/lib/src/rules/`·`data/` | `packages/lore_battle/test/`, [앱 반복 전투](test/battle/repeat_battle_test.dart) |
| 입력 우선순위, 창 크기, 대화 분할 | [입력 디스패처](lib/presentation/input/input_dispatcher.dart), [Flutter 호스트](lib/presentation/host/flutter_ui_host.dart), [창 화면](lib/presentation/panels/window_view.dart) | `test/presentation/`, 키보드 실제 조작 |
| 저장 구조, 옛 저장 데이터 | [저장 관리자](lib/application/save_manager.dart), [월드 저장](../packages/lore_world/lib/src/model/world.dart) | [월드 저장 테스트](../packages/lore_world/test/save_test.dart), 앱 저장·불러오기 흐름 |
| 개발자 모드 장면 | `assets/dev/epN.json`, [장면 해석](lib/application/dev/dev_scenes.dart), [월드 재구성](lib/application/dev/dev_jump.dart) | `flutter test test/dev/`, 해당 장면의 실제 사건 |

## 7. 실행과 검사

앱 폴더에서 실행한다. Chrome이 설치된 환경에서는 첫 실행에서 개발자 모드를 켜고 장면을 선택할 수 있다.

```shell
cd lore2026_app
flutter pub get
flutter run -d chrome --dart-define=LORE_DEV=true
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub
```

패키지별로 해당 디렉터리에서 `dart pub get`, `dart analyze`, `dart test`를 실행한다. CI는 `lore2026_app`, `lore_world`, `lore_world_text`, `lore_battle`, `lore_battle_text`, `cm2_script` 작업으로 이 검사를 실행한다. 앱의 기존 info는 출력되며, 오류·경고와 `implementation_imports` 위반은 실패로 잡힌다. CM2 정적 검사는 아래처럼 독립 실행할 수 있다.

```shell
# 저장소 루트에서 시작
cd tools/lore_cm2_check
dart pub get
dart run bin/check.dart --assets ../../lore2026_app/assets
```

Windows에서는 검사기의 경로 구분자 처리 때문에 편별 읽기·쓰기 집계와 지도 메타데이터 연결이 달라질 수 있다. 이 기준의 Windows 실행은 72개 파일에서 오류 0건과 경고 81건이었고, 임시 검증본에서 상대 경로를 `/`로 통일하자 경고 2건(`COMPANIONS_MET`, `JOINED_POLLUX`)이 남았다. Windows에서 경고를 검토할 때는 편 전체의 참조를 함께 살핀다. [검사기](../tools/lore_cm2_check/bin/check.dart)

| 검사 | 검증하는 범위 |
| --- | --- |
| Dart 분석 | 타입, 공개 진입점과 분석 규칙. 같은 패키지 내 폴더 의존 방향은 별도로 코드에서 살핀다. |
| 패키지 테스트 | 월드와 전투 규칙, 모듈 독립성, 읽기 전용 경계, CM2 파서·엔진 |
| Flutter 테스트 | 가짜 호스트를 통한 앱 연결, 맵·장면 재현, 전투와 UI의 회귀 |
| Lore CM2 검사기 | 이름, include, 명령·함수 등 정적 대본 계약 |
| 개발자 모드 플레이 | 실제 입력, 장면의 사건 발동, 진행과 연출 |

코드 기준 PR에서 로컬 테스트 756개와 GitHub Actions 작업 10개가 통과했다. 현재 결과가 필요하면 [워크플로](../.github/workflows/ci.yml)의 명령을 다시 실행한다. 첫 플레이 검증은 1부 대표 장면부터 진행한다. 재현 출발점은 [HANDOFF의 다음 할 일](HANDOFF.md#다음-할-일-사용자와-정한-순서)과 [`1-54` 장면 자료](assets/dev/ep1.json)다.

## 8. 앱 조립과 시작

### 클래스 다이어그램 · 실행 진입점과 호스트

~~~mermaid
classDiagram
    direction TB
    class LoreApp {
        +build(context) Widget
    }
    class MainScreen
    class MainScreenState {
        -bool _ready
        -_initGame()
        -_onGameChanged()
        -_loadPendingMap()
    }
    class HDGameMain {
        +init()
        +currentInputMode HDInputMode
        +navigateToPending()
        +checkTileEvent(x, y, isInteraction)
    }
    class HDHosts {
        +bind(ui, movement, assets)
        +ui UiHost
        +movement PartyMovementHost
        +assets AssetSource
    }
    class UiHost {
        <<interface>>
        +showMenu(items) Future
        +showWindowMenu(items) Future
        +beginNarrative()
        +addLog(message) Future
        +endNarrative() Future
        +refresh()
    }
    class PartyMovementHost {
        <<interface>>
        +animatePartyMove(dx, dy) Future
    }
    class AssetSource {
        <<interface>>
        +loadString(path) Future
    }
    class HDFlutterUiHost
    class HDBundleAssetSource
    class HDGameSession
    class HDTitleFlow
    LoreApp --> MainScreen : MaterialApp home
    MainScreen *-- MainScreenState : createState
    MainScreenState --> HDGameMain : initialize and observe
    MainScreenState --> HDTitleFlow : open title
    HDGameMain --> HDGameSession : init and listen
    HDGameMain --> HDHosts : bind
    HDGameMain --> HDFlutterUiHost : delegate
    HDGameMain ..|> UiHost
    HDGameMain ..|> PartyMovementHost
    HDFlutterUiHost ..|> UiHost
    HDFlutterUiHost ..|> PartyMovementHost
    HDBundleAssetSource ..|> AssetSource
    HDHosts --> UiHost
    HDHosts --> PartyMovementHost
    HDHosts --> AssetSource
~~~

그림의 `MainScreenState`는 실제 클래스 `_MainScreenState`의 표시 이름이다. `UiHost`와 `PartyMovementHost`는 앱이 정한 포트다. `HDGameMain`은 기존 화면 호출부에 같은 동작을 위임하고, `HDHosts`에는 실제 `HDFlutterUiHost`를 연결한다. `HDBundleAssetSource`는 문자열 데이터 로드를 Flutter 번들에 연결한다. 화면 기능을 추가할 때는 필요한 포트의 입력과 반환값을 먼저 정한다. 포트를 추가하면 Flutter 구현과 테스트용 구현이 모두 컴파일되는지 확인한다. [앱 진입점](lib/main.dart) · [파사드와 조립](lib/hd_game_main.dart) · [포트 바인딩](lib/application/ports/host_binding.dart)

| 객체 | 처음 생성되거나 연결되는 시점 | 상태의 수명 | 변경 시 확인할 계약 |
| --- | --- | --- | --- |
| `MainScreen`과 화면 State | Flutter 트리가 홈을 만든다 | 해당 위젯이 살아 있는 동안 | `initState`의 리스너 등록과 `dispose`의 해제 |
| `HDGameMain` | 화면이 리스너를 등록하며 팩토리를 호출한다 | 앱 전역 입력 등록과 호스트 연결을 보유 | 맵이 비고 예약이 생겼다는 변경을 화면에 알린다 |
| `HDGameSession` | 파사드 또는 앱 서비스가 세션 팩토리를 사용한다 | 제목 복귀, 새 게임과 로드를 거쳐 객체가 공유된다 | 세션 자체와 안에서 교체되는 `world`·`map`의 수명 구분 |
| `HDHosts` | 파사드 조립 코드가 세 포트를 바인딩한다 | 테스트는 다른 구현을 연결할 수 있다 | 디스크·번들 로드는 `AssetSource` 경계로 보낸다 |
| `HDTitleFlow` | 세션 초기화 후 `MainScreen`이 제목 흐름을 실행한다 | `_running`으로 중첩 제목 메뉴를 제한한다 | 취소·새 게임·이어 하기·개발자 모드 선택의 반환 경로 |

### 시퀀스 · 최초 부팅과 새 게임

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant Main as main / MainScreen
    participant Facade as HDGameMain
    participant Host as HDFlutterUiHost
    participant S as HDGameSession
    participant TitleFlow as HDTitleFlow
    participant E as HDScriptEngine
    Main->>Main: Flutter와 HDDevMode 초기화
    Main->>Facade: 리스너 등록 및 init
    Facade->>Host: preloadAssets
    Facade->>S: init
    S->>S: 네이티브 준비, 맵 인덱스 및 타일 표 로드
    Main->>TitleFlow: run
    User->>TitleFlow: 새 게임 편 선택
    TitleFlow->>E: loadEpisode
    TitleFlow->>S: 편의 임시 LoreWorld 준비
    TitleFlow->>E: runEpisode FLAG_OPENING
    TitleFlow->>User: 주인공 생성 입력 요청
    User-->>TitleFlow: 이름과 캐릭터 선택
    TitleFlow->>S: LoreWorld.newGame으로 일행 구성
    opt 1부
        TitleFlow->>User: 초기 동료 선택
    end
    TitleFlow->>E: runEpisode FLAG_START
    E->>S: LoadScript에서 현재 맵 비우기
    S-->>Main: 갱신 알림과 이동 예약
    Main->>Facade: navigateToPending
~~~

`FLAG_OPENING`은 캐릭터 생성 이전에 실행된다. 여는 글에서 생성될 주인공 이름을 넣는 변경은 호출 순서부터 확인한다. `FLAG_START`는 캐릭터와 초기 일행을 준비한 다음 실행된다. 첫 맵을 바꾸려면 제목 위젯보다 먼저 편 `episode.cm2`의 `FLAG_START`와 지도 인덱스 ID를 확인한다. [제목 흐름](lib/application/title_flow.dart) · [편 모드 실행](lib/application/scripting/script_engine_adapter.dart)

### 상태 알림을 따라가는 방법

| 관찰 대상 | 변화가 시작되는 위치 | 관찰자 | 디버깅 순서 |
| --- | --- | --- | --- |
| 지도 교체 | `setNewMap()`이 `mapVersion` 증가 | 파사드와 `MainScreen` | 세션 지도 → 버전 → 화면 표시. 이전 맵의 진행 로그 삭제도 파사드 쪽 |
| 대화·메뉴 | `HDFlutterUiHost`의 현재 로그와 메뉴 상태 | 콘솔과 입력 상태를 읽는 위젯 | 호스트에서 새 값 확인 → `notifyListeners` → 활성 입력 모드 검사 |
| 일행 값 | `HDParty.notifyListeners()`와 필요 시 `UiHost.refresh()` | 일행 구독자와 앱 패널 | 값 변경과 알림이 같은 액션에 포함되는지 확인 |
| 전투 중 상태 | 러너의 `onStep`과 전투 어댑터 | `HDBattleOverlay`·`HDStatusPanel` | `adapter.active`의 유효성 → `BattleView`에서 가져온 값 → 어댑터 알림 |

`HDGameMain`과 일부 상태 객체는 마이크로태스크로 변경을 전달한다. 테스트에서 상태 확인과 위젯 렌더링 확인을 함께 할 때는 관련 Future를 기다린 뒤 화면 프레임을 진행한다. 같은 팩토리를 다시 호출하면 기존 세션 또는 어댑터를 얻는다. 새 게임 테스트 간 격리는 `resetToTitle`, 테스트 호스트 바인딩, 필요한 캐시 초기화를 이용한다.

## 9. 지도 모델, 걷기, 맵 교체

### 클래스 다이어그램 · 지도 메타데이터와 현재 세션

~~~mermaid
classDiagram
    direction TB
    class HDGameSession {
        +map MapModel
        +mapInfo LoreMapInfo
        +mapRuntime HDMapRuntime
        +actors Map
        +party HDParty
        +gameOption HDGameOption
        +loadMapFromFile(fileName) Future
        +clearCurrentMap()
        +setNewMap(newMap)
    }
    class HDMapNavigation {
        +infos() Future
        +tileTable() Future
        +loadByName(fileName) Future
        +invalidate()
    }
    class HDMapLoader {
        +loadMap(assetPath) Future
    }
    class MapBundle {
        +mapName String
        +json MapModel
        +cm2Path String
        +info LoreMapInfo
    }
    class LoreMapInfo {
        +id int
        +name String
        +episode int
        +type int
        +start Record
        +exit MapLink
        +enter MapLink
    }
    class MapLink {
        +map String
        +x int
        +y int
    }
    class MapModel {
        +width int
        +height int
        +data List
        +events List
        +tileOverrides Map
        +getUnit(x, y) MapUnit
        +toJson() Map
    }
    class HDMapRuntime {
        +handicaps Set
        +encounterTable List
        +magicBarriers List
        +clear()
        +isBarrier(x, y) bool
    }
    class HDParty
    class HDGameOption
    class HDActor
    class HDLightAreas
    HDGameSession --> HDMapNavigation : map lookup
    HDMapNavigation --> HDMapLoader : asset decode
    HDMapNavigation ..> MapBundle : produces
    MapBundle --> LoreMapInfo : optional info
    MapBundle --> MapModel : optional map
    LoreMapInfo --> MapLink : enter and exit
    HDGameSession --> MapModel : current map
    HDGameSession --> LoreMapInfo : current metadata
    HDGameSession *-- HDMapRuntime
    HDGameSession *-- HDLightAreas
    HDGameSession o-- HDActor : actors by ID
    HDGameSession *-- HDParty
    HDGameSession *-- HDGameOption
~~~

`MapBundle`은 맵 로드 결과를 전달하는 값이다. `MapModel`은 실제 칸과 JSON 사건을 담고, `LoreMapInfo`는 지도 이외의 도착 정보와 편별 식별자를 담는다. `HDMapRuntime`에는 대본이 맵 입장 뒤 설정한 조우, 통행 제약, 방벽, 음악 등의 상태가 들어간다. `HDMapNavigation`은 경로와 메타데이터를 조합하고 `HDMapLoader`는 지도 JSON의 셀 데이터를 읽는다. [세션](lib/application/game_session.dart) · [맵 묶음](lib/domain/map/map_bundle.dart) · [맵 로더](lib/application/map_loader.dart) · [맵 런타임](lib/domain/map/map_runtime.dart)

### 데이터 흐름 · 원본 지도에서 화면과 충돌까지

~~~mermaid
flowchart LR
    Info["MapInfos.json<br/>이름, 편, 메타데이터"] --> Nav["HDMapNavigation"]
    Json["MapNNN.json<br/>폭, 높이, 레이어, events"] --> Loader["HDMapLoader"]
    Nav --> Loader
    Loader --> Model["MapModel<br/>MapUnit, MapEvent"]
    Tiles["tiletable.json<br/>번호와 그래픽 레이어"] --> Table["TileTable"]
    Table --> Mutation["CM2 Map::ChangeTile"]
    Mutation --> Model
    Model --> Pass["HDTileProperties<br/>동작 분류, 통행"]
    Model --> Render["HDWorldMap<br/>타일과 배우 표시"]
    Pass --> Dispatcher["HDTileEventDispatcher"]
~~~

| JSON 데이터 | 메모리 필드 | 바뀐 칸을 볼 때 확인할 점 |
| --- | --- | --- |
| `data` 레이어 0 | `MapUnit.ixTile` | 기본 바닥. 로더는 RPG Maker A5 번호의 기준값을 앱 값으로 바꾼다 |
| 레이어 1 | `ixDecor` | 걸을 수 있는 바닥 장식. 그림의 위치와 통행 분류를 다룰 때 확인 |
| 레이어 2·3 | `ixObj0`·`ixObj1` | 가구와 NPC 등 오브젝트. 여러 오브젝트가 겹칠 수 있다 |
| 레이어 4 | `shadow` | 사분면 그림자와 밝기 계산에서 참조하는 값 |
| 레이어 5 | `ixEvent`의 상위 비트 | 변환기의 `region`을 행동 분류로 변환. 분류에 사용되는 값은 1~9 |
| `events[]` | `MapEvent` 및 칸의 `ixEvent` | 이벤트 종류와 ID, 대사를 함께 확인. 명시된 사건 유형은 같은 칸의 region 분류를 덮을 수 있다 |
| `tiletable.json` | `TileTable`·`TileEntry` | 같은 원작 번호도 편·맵 종류·맵 재정의에 따라 다른 레이어와 동작을 얻는다 |

`MapModel.data`는 행 우선 배열이다. 좌표에서 칸을 찾을 때에는 `getUnit(x, y)`를 사용한다. 맵 파일의 `data`는 레이어별 배열을 이어 놓은 형식이고, 앱 저장의 `layers`는 각 레이어의 연속 값을 압축한 자료다. 각각 `HDMapLoader.loadMap()`과 `MapModel.fromJson()`이 읽는다. 깨진 레이어를 확인할 때 실행 경로에 맞는 로더를 연다. [지도 모델](lib/domain/map/map_model.dart) · [지도 칸](lib/domain/map/map_unit.dart) · [타일 분류](lib/domain/map/tile_properties.dart) · [정적 사건 모델](lib/domain/map/map_event.dart)

### 시퀀스 · 걸어서 한 칸 이동하고 사건 실행

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant Input as HDInputDispatcher
    participant Virtual as HDVirtualInputState
    participant Sprite as HDPlayerSprite
    participant Party as HDParty
    participant Tiles as HDTileProperties
    participant D as HDTileEventDispatcher
    User->>Input: 방향 키 누름
    Input->>Virtual: 방향과 짧은 입력 기록
    Sprite->>Virtual: 프레임에서 takeStepTap
    Sprite->>Party: setFace
    Sprite->>Tiles: 목적지 칸 종류와 통행 판정
    alt 목적지가 통행 가능
        Sprite->>Sprite: 목표 픽셀 위치까지 이동
        Note over Party,D: 이동 중에는 메뉴 열기와 수동 상호작용을 보류
        Sprite->>Party: move로 칸 좌표 동기화
        Sprite->>D: check 현재 칸, isInteraction false
        D->>D: 밟기 사건 또는 지형 뒤처리
    else 접근 대상이 상호작용 칸
        Sprite->>D: check 대상 칸, isInteraction true
        D->>D: 말 걸기와 입구 대본 분기
    else 통행 불가
        Sprite->>Sprite: 같은 칸에 머무르고 방향 유지
    end
~~~

물 위 통행에는 `HDParty.walkOnWater`, 맵 가장자리에는 `isInsideWalkRange`가 관여한다. 이동 애니메이션 중에는 픽셀 위치가 논리 칸 좌표에 앞설 수 있다. 도달 시점에 `party.move()`가 이전 좌표를 저장하고 현재 칸을 동기화한다. 대본의 `WarpPrevPos`는 이 이전 좌표를 사용한다. 이동 중에는 새 메뉴와 수동 상호작용 입력을 받지 않으므로 도달 시점에 밟기 사건을 실행할 수 있다. [일행 스프라이트](lib/presentation/panels/player_sprite.dart) · [일행 위치](lib/domain/party/party.dart) · [입력 순서 회귀 테스트](test/flow/map_action_order_test.dart)

### 시퀀스 · Enter로 바라보는 칸에 상호작용

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant Input as 전역 입력
    participant Sprite as HDPlayerSprite.update
    participant Party as HDParty
    participant Dispatch as HDTileEventDispatcher
    participant Engine as 맵 HDScriptEngine
    User->>Input: Enter 또는 E
    Input->>Input: 지도 모드에서 액션 탭 기록
    Sprite->>Sprite: 액션 키와 takeActionTap 확인
    alt 지도 모드로 막 복귀한 같은 키
        Sprite->>Sprite: 액션 래치 후 키 해제 대기
    else 지도 모드의 새 액션
        Sprite->>Party: 바라보는 방향과 현재 칸 읽기
        Sprite->>Dispatch: 앞 칸을 상호작용으로 검사
        opt 이동 중이 아니며 맵 CM2의 스크립트 대상 칸
            Dispatch->>Engine: 대상 좌표와 모드 설정, run
        end
    end
~~~

대화가 닫히는 Enter가 같은 프레임에 새 상호작용을 실행하면 입력 모드 전환 래치를 확인한다. 방향키를 눌러 대상에 부딪히는 경로에는 같은 칸의 반복 상호작용을 줄이는 별도 좌표 기록이 있다. 재현 시 입력 방법과 현재 창·메뉴 상태를 함께 적으면 동일 증상이 어느 경로에서 생기는지 좁힐 수 있다.

### 시퀀스 · LoadScript에서 도착 후 예약까지

~~~mermaid
sequenceDiagram
    participant Old as 이전 맵 또는 편 대본
    participant E as HDScriptEngine
    participant Screen as MainScreen
    participant S as HDGameSession
    participant Nav as HDMapNavigation
    participant P as HDParty
    participant F as HDFieldRules
    Old->>E: LoadScript 맵과 선택 좌표
    E->>E: pendingNavigation 설정과 실행 중지 표시
    E->>S: clearCurrentMap
    S-->>Screen: 맵 변경 알림
    Screen->>E: 파사드를 통해 executePendingNavigation
    E->>E: 지도 조작 잠금
    loop 예약이 있는 동안 같은 Future에서 처리
        E->>E: 예약 소비 및 창 정리
        E->>S: loadMapFromFile
        S->>Nav: loadByName
        Nav-->>S: MapBundle
        S->>S: 이전 맵별 상태 초기화와 지도 교체
        S->>E: 목적지 맵 대본 로드
        E->>P: 도착 위치와 방향 설정
        E->>E: FLAG_MAP 실행
        opt 현재 맵에서 도착 완료
            E->>E: 화면 갱신, 페이드, 도착 문장
            E->>F: fireDueTimerNow
        end
    end
    E->>E: 지도 조작 잠금 해제
~~~

맵 키만 받은 이동은 인덱스의 `start` 값을 사용하고, 위치가 명시된 이동은 예약 좌표를 사용한다. 위치에 따라 `FLAG_MAP`이 타일 또는 대사를 다르게 만드는 경우 이 순서가 중요하다. 맵 대본 파일을 로드하지 못하면 현재 맵의 CM2 경로를 해제한다. 편 대본과 지도 JSON의 존재 여부는 각각 확인한다. 지도 전환 직후 다음 지도까지 바로 예약하는 경우 도착 문장은 적절한 지도에 도착할 때까지 남는다. [LoadScript와 예약 소비](lib/application/scripting/script_engine_adapter.dart) · [인덱스 로더](lib/application/map_navigation.dart)

## 10. CM2 인터프리터와 진행 상태

### 클래스 다이어그램 · AST, 실행 엔진, 앱 명령

~~~mermaid
classDiagram
    direction TB
    class HDScriptEngine {
        -ScriptEngine _map
        -ScriptEngine _episode
        -ScriptEngine _running
        +loadScript(assetPath) Future
        +loadEpisode(episode) Future
        +runEpisode(mode) Future
        +executePendingNavigation() Future
        +pendingNavigation Record
    }
    class ScriptEngine {
        +variables Map
        +currentScript List
        +scriptMode int
        +targetX int
        +targetY int
        +halted bool
        +handled bool
        +loadFromString(content) Future
        +run() Future
        +registerCommand(name, handler)
        +registerFunction(name, handler)
    }
    class ScriptStatement {
        <<abstract>>
    }
    class CommandStatement {
        +command String
        +args List
        +line int
    }
    class IfStatement {
        +conditionFunc String
        +conditionArgs List
        +body List
        +elseBody List
    }
    class HDGameOption {
        +flags Map
        +variables Map
        +flag(name) bool
        +variable(name) int
    }
    class HDTileEventDispatcher {
        +check() Future
        +runExclusive(body) Future
    }
    class HDNativeScriptRunner
    class HDMapScript
    HDScriptEngine *-- ScriptEngine : map and episode
    HDScriptEngine --> HDGameOption : registered verbs
    ScriptEngine o-- ScriptStatement : currentScript
    CommandStatement --|> ScriptStatement
    IfStatement --|> ScriptStatement
    IfStatement o-- ScriptStatement : condition branches
    HDTileEventDispatcher --> HDScriptEngine
    HDTileEventDispatcher --> HDNativeScriptRunner
    HDNativeScriptRunner --> HDMapScript : currentMapScript
~~~

`HDScriptEngine → HDGameOption`은 앱 동사의 런타임 참조다. 앱은 두 실행기에 같은 Core·World 명령과 함수를 등록하고 애셋에서 include를 읽게 한다. `CommandStatement`와 `IfStatement`는 파서가 만든 자료다. 새 게임 동사를 위해서는 등록부와 명세를 보고, 언어 문법을 바꾸려면 AST, 파서, 엔진과 도구의 호출부를 함께 확인한다. [스크립트 어댑터](lib/application/scripting/script_engine_adapter.dart) · [AST](../packages/cm2_script/lib/src/ast.dart) · [파서](../packages/cm2_script/lib/src/parser.dart) · [월드 동사](lib/application/scripting/world_verbs.dart)

### 시퀀스 · 대본 로드와 한 번의 사건 실행

~~~mermaid
sequenceDiagram
    participant App as HDScriptEngine
    participant A as AssetSource
    participant Engine as ScriptEngine
    participant AST as parseScript
    participant Verb as 등록된 앱 명령
    App->>A: loadString 대본
    alt 파일을 읽음
        App->>Engine: loadFromString
        Engine->>Engine: 변수와 컨텍스트 초기화
        Engine->>AST: parseScript
        AST-->>Engine: 루트 문장 목록
        Engine->>Engine: 최상위 variable, include, assign 초기화
        App->>Engine: 모드와 대상 좌표 설정
        App->>Engine: run
        Engine->>Engine: handled와 halted 초기화
        loop 루트 또는 선택된 블록의 문장
            Engine->>Engine: 조건 또는 명령 평가
            opt 앱 동사
                Engine->>Verb: 등록된 처리기 호출
                Verb-->>Engine: 완료
            end
        end
    else 맵 대본 파일 없음
        App->>Engine: 과거 맵 스크립트와 실행 변수 초기화
    end
~~~

`loadFromString` 단계에서 루트의 세 종류 문장이 초기화된다. 일반 `run`은 루트 `variable`과 `include`를 건너뛰며 루트 대입은 다시 실행될 수 있다. `if` 블록 안의 include와 대입은 블록에 진입할 때 나타나는 일반 문장이다. `Event::Override`는 지도 JSON 처리 우선순위에 쓰이는 `handled`를 바꾼다. `halt`나 지도 이동은 실행 중단을 나타내는 `halted`를 바꾼다. 두 값은 매 실행 시작 시 초기화된다. 단계별 테스트에서는 어느 실행기가 마지막으로 실행됐는지 확인한다. [인터프리터](../packages/cm2_script/lib/src/cm2_script.dart) · [CM2 안내](CM2_GUIDE.md)

### 데이터 흐름 · 이름 있는 진행 상태와 실행 변수

~~~mermaid
flowchart TD
    Text["소스 문장과 식"] --> AST["ScriptStatement"]
    AST --> Local["ScriptEngine.variables<br/>실행기 로컬 이름"]
    AST --> Context["ScriptEngine context<br/>이름 있는 작업 공간"]
    AST --> Verbs["등록된 앱 동사"]
    Verbs --> Option["HDGameOption<br/>Flag:: / Variable::"]
    Verbs --> World["LoreWorld<br/>Party:: / Item:: 처리"]
    Verbs --> Session["HDGameSession<br/>지도, 타이머, 조명"]
    Verbs --> Ui["UiHost<br/>대사, 창, 페이드"]
    Option --> Save["앱 저장 자료"]
    World --> Save
    Session --> Save
~~~

| 이름의 종류 | 예시 | 생성과 조회 | 수명·주의 |
| --- | --- | --- | --- |
| 동작 모드 상수 | `FLAG_MAP`, `FLAG_TALK` | `const.cm2`를 include하고 `ScriptMode()`와 비교 | 현재 실행 이유를 비교하는 숫자. 진행 플래그의 참조 키와 별도 |
| 루트·블록 실행 변수 | `variable(x)`, `x.assign(42)` | `ScriptEngine` 안의 이름으로 계산 | 맵 실행기와 편 실행기에 별도 저장. 대본 로드 시 초기화 |
| 명명 컨텍스트 | `Context::SetCurrent`, `Context::Set` | 공용 실행기의 컨텍스트 맵을 변경 | 대본 작업 공간. 지속해야 하는 진행 상태의 앱 명령은 `Flag::*`와 `Variable::*` |
| 진행 플래그와 변수 | `Flag::Set`, `Variable::Set` | 앱 동사가 `HDGameOption`을 읽고 쓴다 | 저장·장면 재현에 쓰이므로 읽고 쓰는 대본의 이름과 편을 함께 확인 |
| 명령·함수 시그니처 | `Map::ChangeTile`, `Party::Joined()` | 실제 등록 코드와 `cm2_symbols.json` | 이름, 인자 순서, 좌표·자리 번호 변환, 반환값을 함께 검토 |

### 시퀀스 · 타일 하나를 대본에서 바꾸기

~~~mermaid
sequenceDiagram
    participant C as Map::ChangeTile 처리기
    participant S as HDGameSession
    participant M as MapModel
    participant T as TileTable
    participant U as MapUnit
    participant UI as 지도 관찰자
    C->>C: 대본 x와 y를 0부터 세는 값으로 변환
    C->>S: 현재 맵과 맵 이름 조회
    C->>M: getUnit
    alt 칸이 존재
        C->>T: entry 현재 맵 이름과 원작 타일 번호
        T-->>C: TileEntry
        C->>U: TileEntry.applyTo
        U-->>C: 칸의 레이어와 행동 갱신
    else 맵 밖
        C->>C: 맵 밖 좌표 진단
    end
    opt 대본이 DisplayMap 또는 DisplayStatus 호출
        C->>S: 지도 버전과 옵션 갱신
        C-->>UI: 호스트 화면 갱신 요청
    end
~~~

타일의 원작 번호, 표시 레이어, 동작 분류는 서로 연결된 값이다. `Map::ChangeTile`의 단일 호출은 `TileEntry`를 칸에 적용한다. 명시적인 갱신 동사인 `DisplayMap`과 `DisplayStatus`는 별도 경로에서 버전과 호스트 알림을 처리한다. 지도 변경 기능을 검토할 때 좌표 하나의 `Map::GetTile`, `getUnit()` 결과, `HDTileProperties.getUnitAction()`을 함께 보면 잘못된 레이어와 값 변환을 구분할 수 있다. 지속해야 하는 지도 변화라면 대본에 기록한 진행 플래그를 재입장 `FLAG_MAP`이 읽는지도 확인한다. [타일 변경 동사](lib/application/scripting/script_engine_adapter.dart) · [TileTable](lib/domain/map/tile_table.dart)

### 시퀀스 · 예약 사건과 편 런타임

~~~mermaid
sequenceDiagram
    participant Script as 현재 CM2 사건
    participant S as HDGameSession
    participant W as LoreCalendar
    participant Field as HDFieldRules
    participant D as HDTileEventDispatcher
    participant E as 편 HDScriptEngine
    participant UI as UiHost
    Script->>S: Timer::Set id, minutes
    S->>W: 현재 게임 시각 조회
    S->>S: HDTimer 예약 저장
    Script-->>Field: 사건 또는 맵 입장 완료
    Field->>S: takeDueTimer
    alt 울릴 시각 도달
        Field->>E: firedTimerId 설정
        Field->>UI: beginNarrative
        Field->>D: runExclusive
        D->>E: runEpisode FLAG_TIMER
        E->>E: Timer::Id로 분기 선택
        Field->>UI: endNarrative
        opt 맵이 있고 추가 예약이 울릴 시각
            Field->>S: 다음 takeDueTimer
        end
    end
~~~

`HDTimer`는 한 번에 하나를 보관한다. 만료 시각은 월드 달력을 기준으로 기록한다. 맵 전환 예약이 있으면 명령 종료 후 타이머 실행을 도착까지 미루고, 새 지도의 `FLAG_MAP`과 도착 처리 뒤에 재평가한다. 즉시 예약을 만드는 변경은 맵 이전과 엔딩 시나리오를 포함해 확인한다. 휴식은 `restLimit`을 월드에 넘겨 시계 전진을 제한한다. [필드 예약 처리](lib/application/field_rules.dart) · [예약 테스트](test/flow/zero_minute_timer_test.dart)

## 11. 월드 모델과 필드 액션

### 클래스 다이어그램 · 월드, 대원, 자리와 시간

~~~mermaid
classDiagram
    direction TB
    class HDParty {
        +world LoreWorld
        +x int
        +y int
        +faced int
        +hidden bool
        +setPosition(newX, newY)
        +move(dx, dy)
        +warpToPrev()
    }
    class PartyPosition {
        +x int
        +y int
        +xPrev int
        +yPrev int
        +faced int
        +isMoving bool
    }
    class LoreWorld {
        +episode Episode
        +seats List
        +consumables Map
        +crystals Map
        +backpack Map
        +torch int
        +member(seat) Member
        +give(key, count) int
        +take(key, count) bool
        +setTorch(value)
    }
    class Member {
        +name String
        +nameKey String
        +rosterKey String
        +family Family
        +classId int
        +abilities List
        +skills List
        +hp int
        +mp int
        +maxHp int
        +maxMp int
        +hidden bool
        +setAbility(ability, value)
    }
    class LoreCalendar {
        +year int
        +month int
        +day int
        +advance()
    }
    class FieldBuffs {
        +levitation int
        +waterWalk int
        +swampWalk int
        +mindReadSteps int
    }
    class GameOptions
    HDParty *-- PartyPosition : map position
    HDParty --> LoreWorld : replaceable world
    LoreWorld o-- Member : six slots, nullable
    LoreWorld --> LoreCalendar
    LoreWorld --> FieldBuffs
    LoreWorld --> GameOptions
~~~

`HDParty`는 지도에 서 있는 위치와 화면에서 일행 그림을 표시하는 상태를 소유한다. `LoreWorld`는 규칙에 참여하는 각 대원, 소모품, 장비, 시각을 소유한다. `HDParty.hidden`은 화면의 일행 스프라이트에 영향을 주며, `Member.hidden`은 월드의 멤버 검색과 규칙 참여에 영향을 준다. 전투 진입에서 어느 숨김을 봐야 하는지, 지도 연출에서 어느 숨김을 변경해야 하는지를 이 두 필드로 구분한다. [앱 일행](lib/domain/party/party.dart) · [월드](../packages/lore_world/lib/src/model/world.dart) · [대원](../packages/lore_world/lib/src/domain/member.dart) · [달력과 효과](../packages/lore_world/lib/src/domain/calendar.dart)

| 데이터 | 보관 위치 | 상태를 바꾸는 경로 | 자주 놓치는 점 |
| --- | --- | --- | --- |
| 주인공·동료·보조 일원 | `seats`의 0·1~4·5번 | `join`, `replace`, `dismiss`, `setAssistant`, `removeAssistant` | 빈자리와 숨겨진 자리를 구분. 대본 자리 번호는 1부터 |
| 인물 표시 이름 | `Member.name`, `nameKey`, `rosterKey` | 캐릭터 생성이나 명부 구성 | 저장·합류 판정에는 로스터 키, 화면에는 텍스트 패키지의 이름 해석 |
| 능력치·기술치 | 대원의 8칸·6칸 리스트 | `setAbility` 및 기술치 슬롯 갱신 | 고정 길이. 배열 슬롯 의미는 계열의 인덱스 계약에서 확인 |
| 장비 | `Member.weapon`, `shield`, `armour`와 배낭 | `equip`, `unequip`, `discardEquipped` | 장착 상태와 배낭 수량이 맞아야 한다 |
| 공급품 | `gold`, `food`, `arrows` | 지급과 사용 명령, 일부 구성 경로의 필드 | 범위 검증이 생성자·필드에 통일되어 있다는 가정을 피한다 |
| 상태와 파생값 | 대원 HP·MP·상태 카운터, 능력·레벨·장비 | 휴식, 치료, 전투 정산 등 규칙 | 최대치와 표시 상태가 계산되는 경로를 먼저 확인 |
| 필드 효과 | `FieldBuffs`·횃불 | 변화 마법, 이동 및 휴식 | 걸음으로 줄어드는 효과와 휴식으로 바뀌는 효과를 각각 확인 |

### 클래스 다이어그램 · 월드 명령의 결과와 앱 어댑터

~~~mermaid
classDiagram
    direction TB
    class LoreWorld {
        +step(input, rng) Outcome
        +rest(hours, rng, notAfter) Outcome
        +equip(seat, key) Outcome
        +castChange(caster, spell) Outcome
        +settleBattle(result) Outcome
    }
    class Outcome {
        +events List
        +refusal Refusal
        +isRefused bool
        +mapAction MapActionNeeded
        +gameOver bool
    }
    class Refusal {
        +reason RefusalReason
        +seat int
        +key String
    }
    class LoreEvent {
        <<abstract>>
    }
    class MapActionNeeded
    class EncounterStarted
    class Equipped
    class HDFieldRules
    class HDMenuFlows
    class HDFieldMagic
    LoreWorld ..> Outcome : commands return
    Outcome --> Refusal : on refusal
    Outcome o-- LoreEvent : ordered events
    MapActionNeeded --|> LoreEvent
    EncounterStarted --|> LoreEvent
    Equipped --|> LoreEvent
    HDFieldRules --> LoreWorld : step and rest
    HDMenuFlows --> LoreWorld : UI commands
    HDMenuFlows --> HDFieldMagic : performs map action
    HDFieldMagic ..> MapActionNeeded
~~~

그림의 `step`, `equip`, `castChange`, `settleBattle` 등은 `LoreWorld`를 대상으로 호출하는 확장 메서드다. 결과의 `LoreEvent`는 앱이 문장으로 바꿀 수 있는 구조화된 사건이다. `MapActionNeeded`는 지도 효력이 필요한 시점을 전달한다. `EncounterStarted`는 조우 수를 전달하고 실제 적 선택 및 전투 시작은 앱이 맡는다. 문장 변경은 이벤트 의미와 별개로 텍스트 계층에서 시작한다. [Outcome과 Refusal](../packages/lore_world/lib/src/contract/outcome.dart) · [이벤트](../packages/lore_world/lib/src/contract/events.dart) · [앱 월드 문장 연결](lib/application/world_text.dart)

### 시퀀스 · 한 걸음의 위험, 시간, 무작위 조우

~~~mermaid
sequenceDiagram
    participant D as HDTileEventDispatcher
    participant Field as HDFieldRules
    participant World as LoreWorld
    participant UI as UiHost
    participant B as HDCm2BattleAdapter
    D->>Field: normalStep 또는 enterSwamp / enterLava
    Field->>World: step StepInput, 현장 RNG
    World-->>Field: Outcome과 LoreEvent
    Field->>UI: 상태 문장 및 화면 알림
    alt 일행 행동 불가
        Field->>UI: 게임 오버 메뉴 흐름
    else 일반 이동에 조우 이벤트
        Field->>B: 조우 표에서 적을 뽑아 등록
        Field->>B: start 0
        Field->>Field: checkTimer
    else 일반 이동
        Field->>Field: checkTimer
    end
~~~

`StepInput`은 지도 종류, 지형, 조우 허용 여부를 넘긴다. `normalStep`은 맵 조우 표와 개발자 모드의 조우 옵션을 함께 본다. 늪·용암은 지형 상태를 넘기고 조우를 끈다. 스크립트 이벤트 칸, 일반 지형 칸, 지형 피해 칸에는 실행 경로 차이가 있으므로 걸음당 시간이나 전투 발생을 고치기 전에 해당 타일 분류부터 재현한다. [필드 어댑터](lib/application/field_rules.dart) · [월드 걸음 규칙](../packages/lore_world/lib/src/rules/field.dart)

### 시퀀스 · 휴식과 예약 시각의 상한

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant Menu as HDMenuFlows
    participant F as HDFieldRules
    participant S as HDGameSession
    participant W as LoreWorld
    participant UI as UiHost
    User->>Menu: 휴식 시간 선택
    Menu->>F: rest hours
    F->>S: restLimit 조회
    F->>W: rest hours, rng, notAfter
    W->>W: 시간 전진, 식량, 회복, 효과 및 성장 계산
    W-->>F: Outcome
    F->>UI: 휴식 문장 및 상태 갱신
    Menu->>UI: 본문 확인 흐름
    Menu->>F: checkTimer
~~~

월드는 `notAfter`를 받아 휴식으로 진행할 수 있는 시각을 제한한다. 장소에서 쉬도록 하는 메뉴는 결과 표시를 마친 뒤 예약 사건을 점검한다. 대본의 시간 조작은 현재 호출하는 동사를 먼저 확인한다. 휴식 결과의 수치 변화, `RestMember`·`LevelUp` 이벤트, 예약 분기가 같은 단계로 얽혀 보이면 월드 테스트와 앱 테스트를 따로 따라간다. [휴식 메뉴](lib/application/menu_flows.dart) · [필드 규칙](../packages/lore_world/lib/src/rules/field.dart)

### 시퀀스 · 장비를 배낭에서 장착 슬롯으로 이동

~~~mermaid
sequenceDiagram
    participant Source as 메뉴 또는 장비 준비 코드
    participant Equip as EquipmentRules
    participant W as LoreWorld
    participant M as Member
    participant Text as 결과 소비자
    Source->>Equip: equip seat, key
    Equip->>W: 대원과 배낭 보유량 확인
    Equip->>M: 슬롯 점유와 착용 자격 확인
    alt 검증 통과
        Equip->>W: take key
        Equip->>M: 슬롯에 장비 키 지정
        Equip-->>Source: Outcome accepted, Equipped
    else 거절
        Equip-->>Source: Outcome refused와 RefusalReason
    end
    opt UI에서 호출
        Source->>Text: 결과를 문장과 상태 표시로 반영
    end
~~~

장비를 바꾸면 처음에 기존 장비를 해제하고 다음 장비를 장착하는 흐름이 필요할 수 있다. `checkEquip`은 배낭 보유량과 슬롯 점유, 인물의 자격을 읽는다. 해제는 배낭 한도 때문에 거절될 수 있다. 개발자 모드의 장비 문제는 후보 키의 유형, 가격 상한, 장착 자격, `equip` 결과 순서로 좁힌다. 전투 시작 스냅샷은 그 시점에 장착된 장비로 계산된다. [장착과 해제](../packages/lore_world/lib/src/rules/equipment.dart) · [개발자 장비 구성](lib/application/dev/dev_jump.dart)

### 시퀀스 · 지도에 영향을 주는 필드 마법

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant Menu as HDMenuFlows
    participant Magic as HDFieldMagic
    participant World as LoreWorld
    participant RT as HDMapRuntime
    participant Party as HDParty
    User->>Menu: 변화 마법 선택
    Menu->>Magic: actionOfChangeSpell과 blockedHere 조회
    alt 맵에서 마법 종류가 허용됨
        Menu->>World: castChange caster, spell, distance
        World-->>Menu: Outcome 및 필요한 맵 액션
        opt 공간 이동
            Menu->>Magic: perform MapActionNeeded
            Magic->>RT: 지나갈 칸의 방벽 검사
            Magic->>Magic: 이벤트 칸, 목적지 통행과 범위 검사
            opt 착지 가능
                Magic->>Party: setPosition
            end
        end
    else 지역 제약 적용
        Menu->>User: 해당 지역의 제약 문구
    end
~~~

지역에 따른 마법 종류 제한과 특정 착지 칸의 실패는 검사 시점이 다르다. `blockedHere`는 앱의 지역 금지 상태를 읽는다. `perform`은 성공한 월드 명령 뒤 실제 지도 효과를 수행한다. `_teleport`는 목적지의 이벤트 칸, 이동 경로의 방벽, 착지 통행을 나눠 검사한다. 마력이나 사용 물품을 먼저 처리했는지 확인할 때는 `Outcome`을 만드는 시점과 `perform`을 부르는 시점 둘 다 추적한다. [필드 마법](lib/application/field_magic.dart) · [월드 마법](../packages/lore_world/lib/src/rules/magic.dart) · [방벽 테스트](test/flow/magic_barrier_test.dart)

## 12. 전투 계약, 판단, 반복과 정산

### 클래스 다이어그램 · 전투 진행 권한과 조회 권한

~~~mermaid
classDiagram
    direction TB
    class HDCm2BattleAdapter {
        +active BattleView
        +lastOutcome BattleOutcome
        +init()
        +registerEnemy(legacyId)
        +registerVariant(key)
        +start(flags) Future
        +result() int
    }
    class HDBattleRunner {
        +onBattleStarted Callback
        +onStep Callback
        +run(setup) Future
    }
    class Battle {
        -BattleSetup _setup
        -BattleRng _rng
        +view BattleView
        +phase BattlePhase
        +pendingDecision BattleDecision
        +outcome BattleOutcome
        +advance() List
        +applyCommand(command) List
    }
    class BattleView {
        <<interface>>
        +party List
        +enemies List
        +gap int
        +leaderSlot int
    }
    class BattleViewWrapper {
        -Battle _battle
    }
    class Combatant {
        +hp int
        +mp int
        +rank int
        +snapshot CombatantSnapshot
    }
    class EnemyInstance {
        +hp int
        +rank int
        +abilities Set
        +toState() EnemyState
    }
    class CombatantView {
        <<interface>>
        +hp int
        +rank int
        +snapshot CombatantSnapshot
    }
    class EnemyView {
        <<interface>>
        +hp int
        +rank int
        +nameKey String
    }
    class HDBattleOverlay
    class HDStatusPanel
    HDCm2BattleAdapter ..> HDBattleRunner : starts
    HDBattleRunner --> Battle : owns driver
    HDBattleRunner ..> BattleView : returns view in callback
    Battle ..|> BattleView
    BattleViewWrapper ..|> BattleView
    BattleViewWrapper --> Battle : delegates reads
    Battle *-- Combatant
    Battle *-- EnemyInstance
    Combatant ..|> CombatantView
    EnemyInstance ..|> EnemyView
    BattleView --> CombatantView
    BattleView --> EnemyView
    HDBattleOverlay --> BattleView
    HDStatusPanel --> BattleView
~~~

그림의 `BattleViewWrapper`는 실제 `_BattleView`다. 화면이 받는 활성 객체는 이 래퍼다. `Battle`도 조회 인터페이스를 구현해 모델을 직접 구동하는 테스트와 텍스트 도구가 같은 조회 계약을 쓸 수 있다. 가변 `Combatant`·`EnemyInstance`는 패키지의 공개 진입점에서 숨기고, 공개 조회의 중첩 목록과 집합은 읽기 전용으로 제공한다. 전투 중 일행 수치의 소유자는 `Battle`이며, 앱 월드 수치는 전투 종료 시 정산으로 갱신한다. [전투 모델](../packages/lore_battle/lib/src/model/battle.dart) · [공개 진입점](../packages/lore_battle/lib/lore_battle.dart) · [상태 패널](lib/presentation/panels/status_panel.dart)

### 클래스 다이어그램 · 전투에 들어오고 나가는 값

~~~mermaid
classDiagram
    direction TB
    class LoreBridge {
        +snapshotOf(member, seat, episode) CombatantSnapshot
        +setupOf(world, enemies, seed) BattleSetup
        +settlementOf(outcome) BattleSettlement
    }
    class BattleSetup {
        +party List
        +enemyKeys List
        +seed int
        +episode int
        +consumables Map
        +enemyOverrides Map
    }
    class CombatantSnapshot {
        +slot int
        +hp int
        +maxHp int
        +skills List
        +weaponKey String
    }
    class EnemyOverride {
        +level int
        +hp int
        +abilities Set
    }
    class BattleOutcome {
        +resultCode BattleResultCode
        +combatants List
        +consumedItems Map
        +newAssistant CombatantSnapshot
        +departedSlots List
        +enemies List
    }
    class CombatantResult {
        +slot int
        +hp int
        +mp int
        +experienceGained int
        +acLoss int
    }
    class EnemyState {
        +key String
        +isDown bool
        +left bool
        +resume EnemyOverride
    }
    class BattleSettlement
    class SeatSettlement
    LoreBridge ..> BattleSetup : constructs
    LoreBridge ..> BattleOutcome : reads
    LoreBridge ..> BattleSettlement : translates
    BattleSetup o-- CombatantSnapshot
    BattleSetup --> EnemyOverride : per index
    BattleOutcome o-- CombatantResult
    BattleOutcome o-- EnemyState
    BattleOutcome --> CombatantSnapshot : new assistant
    EnemyState --> EnemyOverride : resume
    BattleSettlement o-- SeatSettlement
~~~

| 필드 또는 식별자 | 슬롯·형식 | 변환하는 곳 | 점검할 불변조건 |
| --- | --- | --- | --- |
| 아군 `seat` → `slot` | 0부터 5까지, 보조 일원 5 | `LoreBridge.snapshotOf`·`settlementOf` | 표시 순서가 바뀌어도 정산은 슬롯으로 찾는다 |
| 적 등록 번호 | 편별 정수 ID 또는 변형 키 | 어댑터의 `registerEnemy`·`registerVariant` | 편이 다르면 같은 ID의 적 데이터가 바뀔 수 있다 |
| 모델의 적 위치 | 전투의 0부터 세는 등록 순서 | `enemyKeys`와 `enemyOverrides` | 결과를 표시하거나 반복할 때 인덱스의 기준을 일치시킨다 |
| 대본이 읽는 적 번호 | 최초 등록의 1부터 세는 번호 | `origin`과 `_finalByIndex` | 재전투로 살아남은 적만 좁힌 뒤에도 최초 등록 번호 유지 |
| 시작 장비와 능력 | 월드에서 계산한 결과와 전투용 키 | `snapshotOf`·`weaponKeyOf` | 표시용 이름과 전투 규칙이 읽는 키를 구분 |
| 전투 소지품 | 전투에 쓸 수 있는 키와 수량 | `LoreBridge.setupOf` | 전투 소지품 사본과 종료 후 소모량을 구분 |
| 결과 이벤트 | `BattleEvent` 목록 | 모델이 명령과 단계에서 반환 | 이벤트는 문장과 표시의 재료이며 지속 상태는 결과 DTO로 전달 |

키보드 메뉴의 순번, 월드의 고정 자리, 전투 배열에서의 위치는 각각 의미가 있다. 재정렬은 보이는 순서를 바꿀 수 있으나 도메인 ID까지 바꿀 필요는 없다. `BattleSetup`을 만들고 나서 호출자가 기술치나 소지품 컬렉션을 수정해도 진행 중인 전투는 자체 사본을 읽는다. 엔진이 만든 `BattleOutcome`의 결과 컬렉션도 읽기 전용이다. [앱 Bridge](lib/application/battle_bridge/lore_bridge.dart) · [전투 자료 계약](../packages/lore_battle/lib/src/contract/battle_setup.dart)

### 시퀀스 · 대본이 고정 전투를 준비하고 진입

~~~mermaid
sequenceDiagram
    participant C as 맵 CM2
    participant A as HDCm2BattleAdapter
    participant Data as 편별 적 표
    participant UI as UiHost
    participant Bridge as LoreBridge
    participant R as HDBattleRunner
    C->>A: Battle::Init
    loop 적 편성
        C->>A: RegisterEnemy 또는 RegisterVariant
        A->>Data: 현재 편에서 적 데이터 조회
        A->>A: 키와 개별 재정의 보관
    end
    C->>A: Battle::Start flags
    opt 교전 머리말 사용
        A->>UI: 적 명단과 교전 또는 도주 선택
        UI-->>A: 선택
        A->>A: 선공 또는 전투 전 도주 판정
    end
    opt 전투 진입
        A->>Bridge: setupOf 월드와 편성, 시드
        Bridge-->>A: BattleSetup
        A->>R: run setup
    end
~~~

| `HDBattleFlag` | 비트 | 어댑터가 적용하는 의미 |
| --- | ---: | --- |
| `noEscape` | 1 | 전투 전 도주 메뉴와 모델의 도주 선택을 제한 |
| `enemyFirst` | 2 | 적 우선 조건 전달 |
| `noPrelude` | 4 | 교전 직전 머리말과 선택을 생략 |
| `loseOk` | 8 | 전멸을 대본이 후속 처리할 수 있도록 어댑터의 자동 게임 오버 분기를 제한 |
| `repeat` | 16 | 도주 후 이어서 교전. 전투에서 도주한 경우 남은 적을 상태와 함께 재구성 |
| `renew` | 32 | 승리 후 최초 등록 편성을 새로 구성 |

머리말 도주는 일행 평균 행운과 적 평균 민첩성을 비교하고, 교전의 선공 판정은 일행 평균 민첩성을 쓴다. 전투 엔진 안에서의 도주와 개전 직전의 도주는 호출하는 코드가 다르다. 등록한 적이 없는 경우 어댑터는 결과를 `none`으로 둔다. `Battle::Result()`의 값은 `none = -1`, `evade = 0`, `win = 1`, `lose = 2`다. 대본과의 약속은 열거 선언 순서 대신 `wire` 값으로 유지한다. [전투 플래그와 머리말](lib/application/battle_bridge/cm2_battle_adapter.dart) · [대본 결과 값](lib/domain/battle/battle_result.dart)

### 상태도 · BattlePhase와 호출 가능 시점

~~~mermaid
stateDiagram-v2
    state "intro" as Intro
    state "collecting" as Collect
    state "resolvingRound" as Resolve
    state "finished" as Done
    [*] --> Intro
    Intro --> Collect : advance and ask actions
    Intro --> Resolve : enemy first round
    Intro --> Done : encounter already resolved
    Collect --> Collect : applyCommand, more decisions
    Collect --> Resolve : last decision accepted
    Resolve --> Resolve : advance, resolve more actors
    Resolve --> Collect : next round
    Resolve --> Done : win, evade, lose
    Done --> [*]
~~~

`pendingDecision`은 현재 `_Ask`에 따라 행동, 적 대상, 아군 대상, 기술, 물품, 지시를 요청할 수 있다. `applyCommand`는 질문의 자리와 명령 종류를 확인한다. 결정 수집이 끝나면 양쪽 대열 지시를 해석하고 선제 순서를 구성한다. 공격을 실행하다 대상이 이미 쓰러지는 경우에는 결정 때 겨냥한 인덱스와 실행 때 선택할 수 있는 대상을 구분한다. [명령과 질문 타입](../packages/lore_battle/lib/src/contract/battle_command.dart) · [모델 구현](../packages/lore_battle/lib/src/model/battle.dart)

### 클래스 다이어그램 · 전투 질문과 응답 타입

~~~mermaid
classDiagram
    direction LR
    class BattleDecision {
        <<abstract>>
        +slot int
    }
    class BattleCommand {
        <<abstract>>
        +slot int
    }
    class ActionDecision
    class OrderDecision
    class EnemyTargetDecision
    class AllyTargetDecision
    class SpellDecision
    class ItemDecision
    class ChooseAction
    class ChooseEnemyTarget
    class ChooseAllyTarget
    class ChooseSpell
    class ChooseItem
    class CancelChoice
    ActionDecision --|> BattleDecision
    OrderDecision --|> BattleDecision
    EnemyTargetDecision --|> BattleDecision
    AllyTargetDecision --|> BattleDecision
    SpellDecision --|> BattleDecision
    ItemDecision --|> BattleDecision
    ChooseAction --|> BattleCommand
    ChooseEnemyTarget --|> BattleCommand
    ChooseAllyTarget --|> BattleCommand
    ChooseSpell --|> BattleCommand
    ChooseItem --|> BattleCommand
    CancelChoice --|> BattleCommand
    ActionDecision ..> ChooseAction : accepts
    OrderDecision ..> ChooseAction : accepts
    EnemyTargetDecision ..> ChooseEnemyTarget : accepts
    AllyTargetDecision ..> ChooseAllyTarget : accepts
    SpellDecision ..> ChooseSpell : accepts
    ItemDecision ..> ChooseItem : accepts
~~~

첫 질문과 하위 질문의 취소 처리는 현재 모델 상태에 의해 결정된다. 러너는 사용자 취소를 같은 `CancelChoice` 계약으로 넘긴다. 행동을 추가할 때는 행동 열거와 선택지를 만드는 조건, 실제 명령에 대한 단계 처리, 키보드 메뉴 변환, 사건 문구를 함께 읽는다. 모델의 결정 포맷이 바뀌면 화면에서 줄 번호를 어떤 슬롯이나 데이터 키로 해석하는지도 체크한다. [결정 DTO](../packages/lore_battle/lib/src/contract/battle_command.dart) · [러너의 결정 분기](lib/application/battle_bridge/battle_runner.dart)

### 시퀀스 · 한 번의 결정과 화면 갱신

~~~mermaid
sequenceDiagram
    participant B as Battle
    participant R as HDBattleRunner
    participant UI as UiHost
    participant Txt as lore_battle_text
    participant A as HDCm2BattleAdapter
    participant Screen as 전투화면과 상태 패널
    R->>B: BattleSetup으로 생성
    R->>A: onBattleStarted Battle.view
    A-->>Screen: 활성 전투 알림
    loop 전투 진행
        R->>B: pendingDecision 조회
        alt 질문 있음
            R->>UI: 이전 문장을 읽고 선택
            UI-->>R: 메뉴 응답
            R->>B: applyCommand
        else 질문 없음
            R->>B: advance
        end
        B-->>R: BattleEvent 목록
        R->>Txt: 이름과 이벤트를 문장으로 변환
        R->>UI: 결과 문장 표시
        R->>A: onStep
        A-->>Screen: 다시 읽기
        Screen->>B: BattleView에서 현재 값 읽기
    end
~~~

러너는 표시되지 않은 문장이 있을 때 새 질문이나 라운드 전환에서 읽기 대기를 처리한다. `showWindowMenu`의 선택 번호를 `BattleCommand`로 바꾸는 곳은 `_ask`다. 전투 검증 시 모델의 이벤트 순서와 표시 대기 흐름을 구분해서 보면, 규칙을 바꿔야 하는지 입력 대기를 바꿔야 하는지 판단할 수 있다. [러너와 메뉴](lib/application/battle_bridge/battle_runner.dart) · [전투 문장](../packages/lore_battle_text/lib/src/battle_lines.dart)

### 데이터 흐름 · 물리 공격이 막히는 지점

~~~mermaid
flowchart TD
    Start["행동 순서에서 물리 공격"] --> Target["실행 시점의 대상과 대열"]
    Target --> Rank["거리와 무기 공격 방식 선택"]
    Rank --> Reach["사거리 부족과 대신 맞을 가능성"]
    Reach --> Accuracy{"명중 판정"}
    Accuracy -->|실패| Miss["AttackMissed"]
    Accuracy -->|성공| Deviation["기본 피해의 편차 적용"]
    Deviation --> Resist{"물리 저항 판정"}
    Resist -->|막힘| ResistEvent["EnemyBlocked: resisted"]
    Resist -->|통과| Defence["방어로 줄어든 피해"]
    Defence -->|0 이하| Absorb["EnemyBlocked: absorbed"]
    Defence -->|양수| Element["속성 보정 및 피해 반영"]
    Element --> Effect["피해 및 상태 이벤트"]
~~~

그림은 정상 의식의 대상을 때리는 `_strike` 경로다. 의식 불명인 적을 마무리하는 분기는 별도로 시작한다. 화면의 방어 문장을 조사할 때는 `EnemyBlocked.kind`를 확인하면 물리 저항과 방어에 흡수된 경우를 구분할 수 있다. 거리는 현재 간격과 두 대상의 열에 영향을 받으며 명중 이전에 대상이 바뀔 수 있다. 먼저 시작 시드, 대원 무기 키, 열, 적 재정의, 실제 이벤트를 기록하면 같은 규칙을 반복 검증할 수 있다. [물리 판정](../packages/lore_battle/lib/src/rules/physical.dart) · [전투 위치](../packages/lore_battle/lib/src/rules/position.dart)

### 시퀀스 · 전투 종료, 정산, 다시 교전

~~~mermaid
sequenceDiagram
    participant R as HDBattleRunner
    participant A as HDCm2BattleAdapter
    participant Bridge as LoreBridge
    participant W as LoreWorld
    participant S as 화면
    participant C as CM2 대본
    R-->>A: BattleOutcome
    A->>A: 활성 조회 제거, 결과 및 최초 적 번호 기록
    A->>Bridge: settlementOf outcome
    Bridge-->>A: BattleSettlement
    A->>W: settleBattle
    A-->>S: 월드와 전투 관찰자 갱신
    alt renew이고 승리
        A->>A: 처음 편성과 재정의로 재구성
        A->>R: 새 시드와 현재 월드로 다음 판
    else repeat이고 도주
        A->>A: 쓰러진 적과 떠난 적 제외, resume 적용
        A->>R: 살아남은 편성으로 다음 판
    else 반복할 조건 해소
        A-->>C: Battle::Start 반환
        C->>A: Battle::Result 또는 Battle::Downed
    end
~~~

반복 분기는 월드에 이전 판의 결과가 반영된 뒤 새 `BattleSetup`을 만든다. `Battle::Downed`에서 쓰는 수는 화면의 행 수가 아니라 등록 적의 결과 기록을 기준으로 읽는다. `BattleSettlement`를 바꿀 때는 좌석과 소모품, 보조 일원, 방어력 감소의 대응을 각각 확인한다. 전투가 끝나기 전 표시가 월드 값을 읽는 경로와 전투 후 표시가 월드로 돌아오는 경로 모두 확인한다. [전투 결과 반영 어댑터](lib/application/battle_bridge/cm2_battle_adapter.dart) · [월드의 정산](../packages/lore_world/lib/src/rules/party.dart) · [반복 전투 테스트](test/battle/repeat_battle_test.dart)

## 13. 저장, 이어 하기와 개발자 장면

### 데이터 흐름 · 저장 슬롯의 구조

~~~mermaid
flowchart LR
    S["HDGameSession"] --> Party["HDParty.toJson"]
    Party --> World["LoreWorld.toJson<br/>내부 version 1"]
    S --> Option["HDGameOption.toJson"]
    S --> Map["MapModel.toJson<br/>레이어별 압축"]
    S --> Runtime["HDMapRuntime과 HDLightAreas"]
    S --> Timer["HDTimer<br/>예약이 있는 경우"]
    World --> File["앱 저장 JSON<br/>version 100"]
    Party --> File
    Option --> File
    Map --> File
    Runtime --> File
    Timer --> File
    File --> Storage["SharedPreferences<br/>lore2026_save_INDEX"]
~~~

| 외곽 JSON 키 | 소유 객체 또는 값 | 로드에서의 역할 | 변경 시 주의점 |
| --- | --- | --- | --- |
| `version` | `HDSaveManager` | 저장 형식이 현재 앱과 맞는지 확인 | 앱의 외곽 버전과 월드 내부 버전을 별도로 추적 |
| `episode` | 세션의 편 번호 | 슬롯 목록의 요약 및 식별 | 실제 게임 세계의 편 번호는 복원된 월드도 확인 |
| `party` | `HDParty` | 현재·직전 위치, 방향, 내부 월드 복원 | 좌표가 앱 기준 0부터. 월드 내부 버전은 `LoreWorld.load`가 해석 |
| `gameOption` | `HDGameOption` | 플래그·변수와 지도 이름·종류·대본 경로 복원 | 저장될 진행 상태와 실행기 로컬 상태의 구분 |
| `map` | 현재 `MapModel` | 현재 맵의 칸 데이터를 복원 | 기본 맵 JSON의 `data`와 세이브의 압축 `layers` 구분 |
| `mapRuntime`·`lightAreas` | 현재 맵의 효과와 조명 | 조우, 방벽, 어둠, 음악, 밝혀 둔 영역 복원 | 새로 입장했을 때의 초기화 경로와 짝 비교 |
| `timer` | `HDTimer` | 예약 ID와 시각 복원 | 값이 없는 슬롯과 이미 울릴 시각이 된 예약을 구분 |

저장 맵의 압축은 각 레이어를 `[값, 개수, …]`로 표현한다. 예를 들어 한 레이어가 `[3, 3, 3, 8, 8]`이면 `[3, 3, 8, 2]`가 된다. `tileOverrides`는 정수 인덱스를 JSON 맵에서 쓰기 위해 문자열 키로 저장한다. `MapModel.toJson`의 현재 형식은 타일 배열과 재정의만 직렬화한다. 런타임 배우나 콘솔 문장, 지도 JSON의 `events[]` 원본 목록이 저장본에도 들어 있다고 가정하면 저장 후 재현을 잘못 진단할 수 있다. [세이브 관리자](lib/application/save_manager.dart) · [지도 압축](lib/domain/map/map_model.dart) · [월드 직렬화](../packages/lore_world/lib/src/model/world.dart)

### 시퀀스 · 저장 칸 선택과 쓰기

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant M as HDMenuFlows
    participant Save as HDSaveManager
    participant P as SharedPreferences
    participant S as HDGameSession
    User->>M: 게임 저장 메뉴 선택
    loop 저장 칸 4개
        M->>Save: summary index
        Save->>P: getString
        Save-->>M: 요약 또는 빈 칸
    end
    M->>User: 슬롯 목록 표시
    User-->>M: 선택
    opt 유효한 선택
        M->>Save: saveGame selected minus 1
        Save->>S: 일행, 진행 상태, 지도, 런타임, 조명, 예약 조회
        Save->>P: JSON 문자열 저장
        P-->>Save: 저장소의 성공 여부
        Save-->>M: 저장소 결과 전달
        M-->>User: 저장 결과 표시
    end
~~~

요약은 플레이어 이름, 편, 지도 제목, 날짜를 읽기 위해 저장 문자열을 해석한다. 자리 선택 번호는 메뉴에서 1부터 시작하고 실제 저장 인덱스는 0부터다. 슬롯을 조사할 때 화면에 보이는 이름, 저장 키 접미사, 앱 저장 버전을 차례대로 맞춘다. 브라우저 저장 용량 문제는 지도 크기와 레이어 압축, 슬롯 수를 고려해 재현한다. [저장 메뉴](lib/application/menu_flows.dart) · [슬롯 요약](lib/application/save_manager.dart)

### 시퀀스 · 저장 로드와 실행 중인 흐름의 종료

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant Invoke as 제목 또는 게임 내 메뉴
    participant Save as HDSaveManager
    participant P as SharedPreferences
    participant S as HDGameSession
    participant E as HDScriptEngine
    User->>Invoke: 이어 하기 또는 게임 불러오기
    Invoke->>Save: loadGame index
    Save->>P: 저장 JSON 읽기
    alt 형식과 일행 값 확인
        Save->>S: 월드와 진행 상태 복원
        Save->>E: 맵 대본 및 편 대본 로드
        Save->>S: 맵 런타임, 조명, 예약 복원
        Save->>S: 저장된 맵, 위치 및 방향 복원
        Save->>S: 지도 버전과 UI 갱신
        Save-->>Invoke: true
        Invoke->>S: sessionId 증가
        opt 스크립트 실행 중의 상위 호출부
            Invoke-->>E: GameReloadException으로 과거 흐름 접기
        end
    else 빈 슬롯 또는 버전 불일치
        Save-->>Invoke: false
        Invoke-->>User: 읽을 수 없는 저장 안내
    end
~~~

저장 로드는 지도 메타데이터와 대본을 준비한 뒤 세이브의 지도 데이터·위치에 맞춘다. `pendingNavigation`과 도착 문장을 비우는 것도 복원 절차에 포함된다. 게임 내 메뉴가 성공을 반환하면 상위 경로가 로드 전 사건을 종료할 수 있다. 테스트에서 `loadGame`을 직접 호출하면 호출자 쪽의 세션 ID 변경과 예외 흐름을 직접 확인해야 한다. `GameReloadException`은 로드 및 종료에 쓰이는 제어 흐름이므로, 대본 실행 오류를 기록하는 코드에서 일반 오류와의 처리 차이를 살핀다. [저장 복원](lib/application/save_manager.dart) · [게임 내 로드](lib/application/menu_flows.dart) · [종료 예외](lib/application/game_reload_exception.dart)

### 클래스 다이어그램 · 장면 자료와 한 판의 재구성

~~~mermaid
classDiagram
    direction TB
    class HDDevMode {
        +enabled bool
        +noEncounters bool
        +switchOnTitle bool
        +init(query, define) Future
        +setEnabled(on) Future
    }
    class HDDevJump {
        +book(episode) Future
        +pickAndJump(episode) Future
        +jump(book, id) Future
        +buildWorld(episode, state) LoreWorld
        +showDevMenu() Future
    }
    class DevSceneBook {
        +episode int
        +scenes List
        +parse(text) DevSceneBook
        +resolve(id) DevSceneState
    }
    class DevScene {
        +id String
        +title String
        +map String
        +at List
        +from String
        +check String
    }
    class DevSceneState {
        +hero Map
        +party List
        +flags Set
        +vars Map
        +items Map
        +time List
        +timer List
    }
    class LoreWorld
    class HDGameSession
    class HDScriptEngine
    HDDevJump --> DevSceneBook : cached per episode
    DevSceneBook o-- DevScene
    DevSceneBook ..> DevSceneState : resolves
    DevSceneState --> DevScene : destination
    DevScene --> DevScene : optional from
    HDDevJump ..> LoreWorld : reconstructs
    HDDevJump --> HDGameSession
    HDDevJump --> HDScriptEngine : pending map
    HDDevMode ..> HDDevJump : controls access
~~~

| 장면 키 | 누적 방식 | 확인 예 |
| --- | --- | --- |
| `from` | 기본적으로 이전 장면. 명시하면 해당 장면에서 이어 쌓음 | 반역 경로의 기준이 충성 경로에 포함되는지 확인 |
| `chapter` | 장이 생략되면 앞 장면의 장 제목을 사용 | 제목 화면의 장 그룹과 목록 순서 |
| `hero` | 키별 병합 | 이름만 바꾸거나 기존 계열·계급을 덮는 장면 |
| `party`, `level`, `skills`, `gear` | 키가 있으면 배열 또는 스칼라 교체 | 동료가 목록에 있는지와 구성 뒤 장착 여부는 서로 다른 검사 |
| `flags` | 이름을 추가하고 `-이름`이면 제거 | 앞 장면의 상태를 제거해야 하는 분기를 확인 |
| `vars`·`items` | 키별로 뒤의 값이 앞을 덮음 | 수량 합계로 읽지 않고 마지막 장면이 준 값을 적용 |
| `time` | 전체 날짜·시각 교체 | `day+N` 등의 값은 최종 달력을 기준으로 계산 |
| `unlock` | 해금 키의 합집합 | 편에서 어떤 기능을 열었는지 보기 |
| `timer` | 도착 대상 장면의 값만 사용 | 이전 장면의 0분 예약이 현재 장면을 흔드는지 확인 |
| `at`·`goal`·`ending` | 목적지와 테스트 기대 | `at`·`goal`은 1부터. 즉시 엔딩은 고정 위치 검증에서 예외 |

`from`을 따라가는 과정은 없는 장면 ID와 순환을 감지한다. 도시 또는 전쟁 상태가 맞지 않으면 먼저 선택한 장면의 ID와 `from` 사슬을 확인한다. 동일한 맵이라도 초기 일행, 시각, 진행 상태가 달라질 수 있다. 테스트에서 기대 상태는 자리·지도 뿐 아니라 특정 플래그와 필요한 규칙 기능까지 직접 주장한다. [장면 자료 해석](lib/application/dev/dev_scenes.dart) · [장면 일행 구성](lib/application/dev/dev_jump.dart) · [장면 검증 테스트](test/dev/dev_jump_test.dart)

### 시퀀스 · 개발자 점프의 맵 도착

~~~mermaid
sequenceDiagram
    actor Dev as 개발자
    participant J as HDDevJump
    participant Book as DevSceneBook
    participant S as HDGameSession
    participant E as HDScriptEngine
    participant Screen as MainScreen
    Dev->>J: 편, 장, 장면 선택
    J->>Book: resolve sceneId
    Book-->>J: DevSceneState
    J->>S: resetToTitle
    J->>E: loadEpisode
    J->>S: 새 LoreWorld와 옵션, 시각, 예약 구성
    J->>E: 도착 문장과 pendingNavigation 지정
    J->>S: clearCurrentMap
    S-->>Screen: 지도 변경 알림
    Screen->>E: 앱 파사드로 예약 이동 실행
    E->>S: 지도 로드, 위치와 방향 결정
    E->>E: FLAG_MAP과 도착 메시지
~~~

장면의 구성이 실패했는지 판단하려면 `DevSceneState`, `buildWorld` 결과와 실제 도착 뒤 월드를 각각 관찰한다. 맵 입장 스크립트가 출현 인물이나 장비·플래그를 바꿀 수 있기 때문이다. `1-54`에서 장비를 조사하는 예라면 장면 상태의 일행과 `gear`, 장착 전후의 대원 슬롯, `LoreBridge.snapshotOf`의 `weaponKey`·`weaponName`를 순서대로 확인한다. [개발자 모드 설정](lib/application/dev/dev_mode.dart) · [1부 장면 자료](assets/dev/ep1.json)

## 14. 창, UI 입력, 대사와 지도 표시

### 클래스 다이어그램 · 창의 모델과 이벤트 소비자

~~~mermaid
classDiagram
    direction LR
    class HDFlutterUiHost {
        +showWindowMenu(items) Future
        +showMessageWindow(text) Future
        +askText(prompt) Future
        +showLetter() Future
    }
    class HDWindowManager {
        +windows List
        +addWindow(window)
        +removeWindow(window)
        +clear()
    }
    class HDWindow {
        <<abstract>>
        +isVisible bool
    }
    class HDMessageWindow {
        +waitForClose() Future
        +close()
    }
    class HDSelectionWindow {
        +selectedIndex int
        +result Future
        +moveCursor(delta)
        +confirm()
        +cancel()
    }
    class HDTextInputWindow
    class HDMapOverviewWindow
    class HDSceneryWindow
    class HDLetterWindow
    class HDWindowLayer
    class HDWindowWidget
    class HDWindowKeyDispatcher {
        +handleInput(event) bool
    }
    HDFlutterUiHost --> HDWindowManager : pushes and removes
    HDWindowManager o-- HDWindow : stack
    HDMessageWindow --|> HDWindow
    HDSelectionWindow --|> HDWindow
    HDTextInputWindow --|> HDWindow
    HDMapOverviewWindow --|> HDWindow
    HDSceneryWindow --|> HDWindow
    HDLetterWindow --|> HDWindow
    HDWindowLayer --> HDWindowManager : reads stack
    HDWindowLayer --> HDWindowWidget : builds
    HDWindowWidget --> HDWindow : renders data
    HDWindowKeyDispatcher --> HDWindowManager : finds visible window
    HDWindowKeyDispatcher --> HDSelectionWindow : routes keys
~~~

`HDWindowManager`는 창 목록을 관리한다. 화면은 `HDWindowLayer`에서 목록을 그리며, 키 디스패처는 표시 중인 창이 입력을 처리할 수 있는지 위에서부터 확인한다. 키 처리, 화면 스타일과 데이터 상태를 바꾸는 작업에서 각각의 소유 파일을 선택한다. `HDTextInputWindow`는 입력 필드의 포커스 흐름도 확인해야 한다. 선택 위젯의 너비가 모자란 문제라면 창 상태보다 긴 선택지의 텍스트 측정 방식과 화면 가장자리 배치가 출발점이다. [창 스택](lib/application/window_manager.dart) · [창 화면](lib/presentation/panels/window_view.dart) · [창 키 분기](lib/presentation/input/window_key_dispatcher.dart)

### 시퀀스 · 창 선택 메뉴를 열고 응답을 반환

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant Flow as 메뉴 또는 전투 러너
    participant Host as HDFlutterUiHost
    participant Stack as HDWindowManager
    participant Key as HDWindowKeyDispatcher
    participant W as HDSelectionWindow
    Flow->>Host: showWindowMenu
    Host->>W: 항목과 초기 번호로 생성
    Host->>Stack: addWindow
    Host->>W: await result
    User->>Key: 창 탐색 또는 확인, 취소
    Key->>Stack: 위에서부터 표시 중인 창 확인
    Key->>W: moveCursor, confirm 또는 cancel
    W-->>Host: 선택 번호 또는 취소
    Host->>Stack: finally removeWindow
    Host-->>Flow: 결과 전달
~~~

창 기반 메뉴는 `HDSelectionWindow.result`를 기다린다. 콘솔 메뉴 `showMenu`는 호스트의 `activeMenu`와 `HDMenu.completer`를 이용하는 별도 경로다. 입력 문제가 메뉴 전체에서 일어나는지 특정 창에서만 일어나는지 확인한 후, 선택 번호·취소 반환값을 처리하는 호출부까지 조사한다. 페이지의 실행 예에서 Enter가 닫는 창과 콘솔의 읽기 대기는 별도의 상태다. [Flutter 호스트](lib/presentation/host/flutter_ui_host.dart) · [선택창 모델](lib/domain/window/selection_window_data.dart) · [창 테스트](test/presentation/panels/selection_box_test.dart)

### 클래스 다이어그램 · 콘솔 문장, 메뉴와 대기

~~~mermaid
classDiagram
    direction TB
    class HDFlutterUiHost {
        +consoleLog HDConsoleLog
        +activeMenu HDMenu
        +header String
        +isWaitingForKey bool
        +viewMode HDConsoleViewMode
        +addLog(message, isDialogue) Future
        +waitForAnyKey() Future
        +beginNarrative()
        +endNarrative(summary, autoFlush) Future
    }
    class HDConsoleLog {
        +events List
        +progress List
        +appendEvent(line)
        +appendProgress(line, maxLinesPerPage)
        +clearEvents()
        +clearProgress()
    }
    class HDMenu
    class HDDialogPanel
    class HDGameMain
    class HDInputDispatcher
    class HDTextUtils {
        +splitToRawLines() List
    }
    HDFlutterUiHost *-- HDConsoleLog
    HDFlutterUiHost --> HDMenu : active menu
    HDFlutterUiHost ..> HDTextUtils : wrap raw text
    HDDialogPanel --> HDGameMain : host state
    HDGameMain --> HDFlutterUiHost
    HDInputDispatcher --> HDGameMain : route console input
~~~

| 표시 상태 | 데이터 원천 | 바뀌는 타이밍 |
| --- | --- | --- |
| 진행 로그 | `HDConsoleLog.progress` | 일반 이동 문구나 이야기 요약. 맵 전환에서 진행 로그를 비운다 |
| 사건 본문 | `HDConsoleLog.events` | 대화·사건·전투 문장. 페이지가 차면 읽기 대기 후 본문 제거 |
| 대화 머리글 | `HDFlutterUiHost.header` | 푯말 등 사건이 설정. 한 대화의 페이지 전환에서 유지되고 대화 초기화·종료 시 정리 |
| 활성 콘솔 메뉴 | `HDMenu` | 제목 또는 콘솔 흐름에서 선택을 기다릴 때 |
| 창 메뉴 | `HDWindowManager.windows` | 창이 표시될 때 우선 입력을 받음 |
| 한 번의 키 대기 | 호스트의 키 대기 Completer | `waitForAnyKey`에서 만들고 입력 디스패처를 거쳐 해제 |
| 페이드나 섬광 | 호스트의 화면 덮개 상태 | CM2 명령에 따라 진행. 다음 맵 도착 흐름도 덮개를 정리할 수 있음 |

### 시퀀스 · 긴 대사의 페이지 전환

~~~mermaid
sequenceDiagram
    participant Verb as CM2 또는 앱 유스케이스
    participant H as HDFlutterUiHost
    participant Txt as HDTextUtils
    participant Log as HDConsoleLog
    participant P as HDDialogPanel
    participant Key as 입력 디스패처
    Verb->>H: beginNarrative와 addLog
    H->>Txt: 폭과 글꼴로 줄 분리
    loop 표시할 줄
        alt 본문 페이지 가득 참
            H->>H: waitForAnyKey
            H-->>P: 대기 표시
            Key->>H: 키 대기 해제
            H->>Log: 사건 본문만 비워 다음 페이지
        end
        H->>Log: appendEvent
        H-->>P: 갱신 알림
    end
    Verb->>H: endNarrative
    opt 자동 읽기 대기와 남은 본문
        H->>H: 마지막 페이지에 키 대기
    end
    H->>Log: 사건 본문 정리와 선택적 진행 요약 추가
~~~

`linesPerPage`는 패널 높이와 머리글이 차지하는 공간으로 계산한다. 긴 대사의 잘림이 바뀌면 문자열 나누기와 페이지 수, 실제 사용 가능한 본문 높이를 함께 점검한다. 일반 진행 줄은 이동 중 화면 아래에 쌓이고, 사건 본문은 오버레이에서 읽는다. 읽기 대기가 많아 보이면 대본의 `PressAnyKey`, 페이지 초과 대기, `endNarrative(autoFlush:)` 세 지점을 시간순으로 확인한다. [콘솔 호스트](lib/presentation/host/flutter_ui_host.dart) · [콘솔 데이터](lib/domain/console/console_log.dart) · [페이지 분할 테스트](test/presentation/host/dialog_page_test.dart)

### 데이터 흐름 · 지도 표시와 시야

~~~mermaid
flowchart LR
    Model["MapModel과 MapUnit"] --> Renderer["지도 렌더러"]
    A["세션의 HDActor"] --> Renderer
    Party["HDParty 좌표와 방향"] --> Sprite["HDPlayerSprite와 카메라"]
    Party --> Renderer
    World["LoreWorld.sight<br/>달력, 횃불, 필드 효과"] --> Sight["HDSightCalculator"]
    Zone["HDMapRuntime.darkZone"] --> Sight
    Sight --> Renderer
    Light["HDLightAreas<br/>대본이 밝힌 구역"] --> Renderer
    Renderer --> View["Bonfire 맵 뷰포트"]
    Sprite --> View
~~~

지도 회귀를 볼 때 타일 이미지 조합, 시야 가림, 장면 속 배우, 플레이어 스프라이트를 각각 확인한다. 밝게 보이는 칸은 통행 속성이 바뀌었다는 뜻으로 해석하지 않는다. 시야와 통행은 각각의 계산을 거쳐 동일 칸 자료를 읽는다. `HDActor`는 지도에 표시되는 장면 속 인물이며 일행의 `Member`와 수명이 다르다. 카메라가 일행의 픽셀 위치를 계속 따라가므로 `HDParty.hidden`으로 일행 그림을 가려도 화면 이동을 연출할 수 있다. [지도 렌더러](lib/presentation/panels/world_map_renderer.dart) · [시야 계산](lib/domain/lighting/sight_calculator.dart) · [배우](lib/domain/map/actor.dart)

## 15. 연출, 시설과 대본의 선택

### 클래스 다이어그램 · 지도 뷰포트와 현장 연출

~~~mermaid
classDiagram
    direction TB
    class HDMapViewport
    class HDWorldMap {
        +mapModel MapModel
        +render(canvas)
    }
    class WorldMap
    class HDPlayerSprite {
        +render(canvas)
        +update(dt)
    }
    class SimplePlayer
    class HDGameSession
    class HDParty
    class HDActor
    class HDLightAreas
    class HDSightCalculator {
        +sightRangeFor() int
    }
    class LoreWorld
    class HDScriptEngine
    HDWorldMap --|> WorldMap
    HDPlayerSprite --|> SimplePlayer
    HDMapViewport --> HDWorldMap : map component
    HDMapViewport --> HDPlayerSprite : player component
    HDPlayerSprite --> HDParty : logical position
    HDWorldMap --> HDGameSession : actors and lighting
    HDGameSession o-- HDActor : scene actors
    HDGameSession --> HDLightAreas : lighting rectangles
    HDWorldMap ..> HDSightCalculator : visibility
    HDSightCalculator ..> LoreWorld : field sight rules
    HDScriptEngine --> HDGameSession : applies changes
~~~

지도 표시에는 여러 단위가 함께 쓰인다. 월드 좌표는 앱의 지도 칸이고, 렌더러의 표시 칸은 32px이다. 타일 이미지 원본은 48px 기준이며 배우에 사용하는 이미지 종류도 다를 수 있다. 화면 위치 문제는 어느 단위를 읽고 썼는지 먼저 확인한다. `HDMapViewport`가 새 지도 모델을 장착하는 시점과 스프라이트가 같은 지도 모델의 좌표를 읽는 시점도 비교한다. [맵 뷰포트](lib/presentation/panels/map_viewport.dart) · [지도 렌더러](lib/presentation/panels/world_map_renderer.dart)

### 시퀀스 · 대본 안의 선택 분기

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant C as CM2
    participant Select as HDSelect
    participant H as UiHost
    participant Input as HDInputDispatcher
    C->>Select: Select::Init
    loop 선택지 문구
        C->>Select: Select::Add
    end
    C->>Select: Select::Run
    Select->>H: showMenu clearLogs false
    H-->>User: 기존 대사 아래에 선택지 표시
    User->>Input: 항목 확정 또는 취소
    Input->>H: 콘솔 메뉴 Completer 완료
    H-->>Select: 반환값
    C->>Select: Select::Result
    C->>C: 결과에 맞는 대본 분기
~~~

대본의 `Select`는 여러 문장에 걸쳐 선택지 목록을 모은다. 같은 사건에서 질문을 새로 만들 때는 초기화·추가·실행·결과 조회를 한 묶음으로 읽는다. `Select::Run`은 대화 하단의 콘솔 메뉴를 사용한다. 대본이 팝업 선택을 쓰는 경로와 화면의 입력 모드가 다를 수 있으므로 문제를 재현할 때 실제로 사용한 동사를 기록한다. [HDSelect](lib/application/select.dart) · [스크립트 동사 등록](lib/application/scripting/script_engine_adapter.dart)

### 시퀀스 · 시설 메뉴에서 식량 구매

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant C as 맵 CM2
    participant F as HDFacilities
    participant UI as UiHost
    participant W as LoreWorld ShopRules
    participant T as 월드 문장 계층
    C->>F: Shop::Grocery
    F->>W: 현재 식량 조회
    F->>UI: 패키지별 수량과 가격 선택
    User->>UI: 수량 선택
    UI-->>F: 선택 번호
    alt 구매 선택
        F->>W: buyFood packs
        W-->>F: Outcome
        alt 승인
            F->>UI: 구매 문구 및 일행 갱신
        else 거절
            F->>T: 거절 사유 문장화
            F->>UI: 결과 문구와 갱신
        end
    else 취소
        F->>UI: 취소 응답 문구
    end
~~~

시설 메뉴의 선택 번호는 구매 단위를 정하는 입력이다. 계산과 소지금·한도 검사, 수량 갱신은 월드의 `ShopRules`로 이어진다. 구매 실패를 확인하려면 메뉴에서 고른 수량과 규칙에 전달된 단위, `Outcome.reason`, 변경 전후 금화·식량을 비교한다. 가게별 품목과 가격 변경은 대본, 시설 메뉴, 월드 테이블에서 각각 무엇을 소유하는지 확인하고 시작한다. [시설 흐름](lib/application/facilities.dart) · [상점과 병원 규칙](../packages/lore_world/lib/src/rules/town.dart)

### 시퀀스 · 이야기 크리스탈을 사용해 맵 사건 실행

~~~mermaid
sequenceDiagram
    actor User as 플레이어
    participant Menu as HDMenuFlows
    participant W as LoreWorld
    participant E as HDScriptEngine
    participant C as 맵 CM2
    User->>Menu: 크리스탈 선택
    Menu->>W: useCrystal key, rng
    W-->>Menu: Outcome
    alt StoryCrystalUsed이며 지도 유형 허용
        Menu->>E: usedItemKey 설정
        opt 로드된 맵 대본
            Menu->>E: runMapMode FLAG_ITEM
            E->>C: 일행 현재 위치를 대상으로 실행
            C->>E: 분기에 따른 효과
        end
        Menu->>E: usedItemKey 초기화
        Menu->>Menu: 지도 이동과 handled 또는 진행 상태 변화 확인
    else 필드 전용 물건이며 현재 지도 제한
        Menu-->>User: 장소 제약 표시
    end
~~~

`StoryCrystalUsed`는 대본이 응답할 수 있는 종류임을 전달한다. 월드에서 일반 효력을 끝내는 크리스탈과 `FLAG_ITEM`로 지도 대본에 넘기는 종류는 따라갈 파일이 다르다. 필드 전용 크리스탈 볼, 현재 맵 대본의 존재, `Item::Used()`가 읽는 키, `Event::Override` 및 진행 상태 변화 순으로 확인하면 무반응 문구의 원인을 좁힐 수 있다. [물건 사용 메뉴](lib/application/menu_flows.dart) · [아이템 규칙](../packages/lore_world/lib/src/rules/items.dart)

### 시퀀스 · 엔딩을 기록하고 제목으로 복귀

~~~mermaid
sequenceDiagram
    participant CM as CM2
    participant T as HDTitleFlow
    participant P as SharedPreferences
    participant UI as UiHost
    participant S as HDGameSession
    CM->>T: Game::Ending에 전달된 종료 이름
    T->>P: 현재 편과 엔딩 태그를 중복 없이 기록
    T->>UI: 페이드와 종료 화면, 키 대기
    T->>S: resetToTitle
    S->>S: 지도와 진행 상태 초기화
    T->>UI: 사건 로그 정리
    T->>T: 새 비동기 흐름에서 제목 run 예약
    T-->>CM: 기존 대본 제어 흐름 종료
~~~

엔딩 본문은 대본에서 읽고, 완료 기록과 종료 화면은 `finishWithEnding`에서 처리한다. 일반 게임 오버는 패배 사유에 맞는 안내와 재개 선택을 표시한다. 성공적인 로드 또는 제목 복귀가 기존 이벤트 흐름을 접는 지점은 `GameReloadException`의 소비 위치까지 확인한다. 종료 후 새 장면을 띄우는 변경은 과거 지도 요청, 도착 문장, 예약 사건이 남는지 테스트한다. [엔딩과 제목 복귀](lib/application/title_flow.dart) · [게임 종료 메뉴](lib/application/menu_flows.dart)

## 16. 작업별 추적 예제와 회귀 확인

### 예제 · 1부 판저 바이퍼 앞의 호출 연결

~~~mermaid
sequenceDiagram
    actor Dev as 개발자
    participant J as HDDevJump
    participant E as 맵 CM2
    participant A as HDCm2BattleAdapter
    participant R as HDBattleRunner
    participant W as LoreWorld
    Dev->>J: 장면 1-54
    J->>E: E1_DungeonEvil at 25,45
    Dev->>E: 25,43 이벤트 구역에 진입
    E->>A: Battle::Init 및 적 66 네 번, 71 한 번 등록
    E->>A: enemyFirst와 noPrelude
    A->>R: 출전 스냅샷과 편성으로 진행
    R-->>A: BattleOutcome
    A->>W: settleBattle
    A-->>E: 전투 결과
    alt 승리
        E->>E: PANZER_VIPER_DEAD, 타일 변경, 이름 연출
        E->>W: Party::PromoteDemigod
    else 승리 조건 불충족
        E->>E: 복귀 분기 또는 흐름 종료
    end
~~~

이 예제는 현재 CM2 코드의 행동을 그린 것이다. 장면은 `E1_DungeonEvil`의 CM2 좌표 `(25,45)`에 시작해 `(25,43)`을 목표로 한다. 대본의 트리거는 가로 24~27의 43행 구역이다. 승리한 분기에서는 진행 플래그를 세우고 `Map::ChangeTileArea`와 `DisplayMap`을 실행한 뒤 적 명단 표시를 장면 연출에 사용한다. 원작과 일치 여부를 다룰 때는 1부 Pascal 소스의 해당 절차를 따로 읽어 줄 번호를 확인한다. [장면 JSON](assets/dev/ep1.json) · [던전 대본](assets/ep1/DungeonEvil.cm2) · [원작 참조 안내](reference/pascal_utf8/README.md)

| 질문 | 첫 관찰값 | 다음 추적 지점 | 재현 기록의 예 |
| --- | --- | --- | --- |
| 지도에 도착했지만 사건이 시작되지 않는다 | 도착 맵 이름과 두 좌표 기준 | 목표 칸 `ixEvent`, `HDTileAction`, `ScriptMode()`와 `OnArea` | `E1_DungeonEvil`, CM2 `25,43`, 첫 접근과 재입장 |
| 베텔규스가 맨손으로 표시된다 | 개발자 점프 직후 `Member.weapon` | 장착 후보와 `LoreBridge.snapshotOf`의 `weaponKey`·`weaponName` | 장면 ID, 레벨, 장비 키, 출전 슬롯 |
| 공격이 연속으로 저지된다 | `AttackMissed`와 `EnemyBlocked.kind` | 전투 시드, 첫 라운드 선공, 적 물리 저항·방어, 양쪽 열 | 시드와 행동 순서, 저지 이벤트 종류 |
| HP 표시가 전투 중에 멈춘다 | `adapter.active` 및 현재 실시간 HP | `HDBattleRunner.onStep`, 패널이 읽는 `CombatantView`, 전투 전후 월드 값 | 어떤 턴인지, 실제 이벤트와 보이는 수치 |
| 승리 후 연출이 진행되지 않는다 | `Battle::Result` 반환값과 대본 분기 | 정산이 끝났는지, `PANZER_VIPER_DEAD`, 남은 키 대기 | 전투 종료 결과, 플래그, 마지막 대사, 대상 좌표 |
| 맵을 나갔다 오면 바꾼 타일이 복구된다 | 퇴장 전 진행 플래그와 재입장 시 값 | `FLAG_MAP`의 분기와 `Map::ChangeTileArea` 입력 | 처음 입장·재입장·저장 로드 중 어떤 경로인지 |

### 작게 재현하는 방법

1. **지도에서 시작한다.** 장면 ID, 편, 맵 이름, 현재 칸과 목표 칸, 입력 방법을 적는다. 지도 이름이 여러 편에 있으면 `MapInfos.json`의 고유 이름을 쓴다.
2. **실행 분기를 확인한다.** 맵 또는 편 런타임, `ScriptMode()`, 대상 좌표, 진행 플래그로 선택된 대본 구간을 찾는다. 같은 문장을 출력하는 분기라도 좌표·플래그 조건이 다를 수 있다.
3. **모델과 표시를 살핀다.** 상태가 기대한 값인지 먼저 읽고, 화면에서 보는 값의 알림과 변환을 따라간다. 순수 규칙에 문제가 있으면 최소 입력으로 패키지 테스트에서 재현한다.
4. **재입장 또는 로드를 포함한다.** 지속 상태가 필요한 경우 현재 지도와 저장된 지도, 다음 입장 시 재구성하는 타일을 따로 확인한다. 변경 후 같은 장면에서 이어지는 다음 진행도 검증한다.
5. **근거를 기록한다.** 현재 앱은 Dart 코드와 CM2 줄, 원작 비교는 Pascal 파일과 줄 번호를 남긴다. Lore와 Hadar에서 이름이 같은 클래스가 있으면 이번 작업이 어느 호출부를 타는지 확인한다.

## 17. 검증 구조와 주요 클래스 색인

### 데이터 흐름 · 변경에서 CI와 실제 장면까지

~~~mermaid
flowchart TD
    Code["Dart 규칙 또는 앱 로직"] --> Analyze["Dart / Flutter 분석<br/>타입과 import 규칙"]
    Code --> Unit["패키지 테스트<br/>규칙과 불변조건"]
    Code --> Flow["앱 흐름 테스트<br/>가짜 호스트와 실제 자산"]
    Assets["맵 JSON과 CM2"] --> Checker["로컬 Lore CM2 검사기"]
    Assets --> Flow
    Assets --> Play["개발자 장면에서 실제 플레이"]
    Analyze --> Actions["GitHub Actions"]
    Unit --> Actions
    Flow --> Actions
    Checker --> Review["변경 검토"]
    Play --> Review
    Actions --> Review
~~~

| 검증 경계 | 테스트에서 관찰할 대상 | 관련 파일 |
| --- | --- | --- |
| 월드 순수성 | 월드 외부 패키지 의존, 기계 의존 및 난수 정책 | [월드 purity](../packages/lore_world/test/purity_test.dart) |
| 월드 값과 저장 | 명령 입력·거절·상태 변경, 고정 길이, 저장 복원과 입력 경계 | [대원 속성](../packages/lore_world/test/attributes_test.dart), [월드 저장](../packages/lore_world/test/save_test.dart) |
| 전투 내부 계약 | 단계 구동, 위치와 전투 규칙, 전투 사본, 읽기 전용 결과 | [전투 전체](../packages/lore_battle/test/flow/full_battle_test.dart), [전투 공식](../packages/lore_battle/test/rules/formulas_test.dart) |
| 전투와 앱의 연결 | 반복 전투, 정산과 대본 결과 인덱스 | [반복 전투](test/battle/repeat_battle_test.dart) |
| 앱 지도 연결 | 여러 지도 로드, 1·2·3부 시작 위치 도달 | [전체 맵](test/flow/all_maps_smoke_test.dart), [1부 시작](test/flow/title_to_castle_lore_test.dart), [2부 시작](test/flow/title_to_ep2_home_test.dart), [3부 시작](test/flow/title_to_menace_test.dart) |
| 지도 조작과 저장 실패 | 걸음과 메뉴의 경합, 입장 중 입력, 저장소 쓰기 실패 처리 | [지도 입력 순서](test/flow/map_action_order_test.dart), [쓰기 실패](test/flow/save_game_test.dart) |
| CM2와 지도 트리거 | 미끄럼 뒤 사건 재실행, 방벽, 즉시 예약, 예언 | [베리알 미끄럼](test/flow/belial_slide_test.dart), [마법 방벽](test/flow/magic_barrier_test.dart), [예약](test/flow/zero_minute_timer_test.dart), [예언](test/flow/ep1_prophecy_test.dart) |
| UI 입력과 화면 | 창 너비와 대화 페이지 같은 위젯 경계 | [선택창](test/presentation/panels/selection_box_test.dart), [대화 페이지](test/presentation/host/dialog_page_test.dart) |
| 장면 재구성 | 자료 누적과 기준 맵·위치·도달 가능성 | [장면 책](test/dev/dev_scenes_test.dart), [장면 점프](test/dev/dev_jump_test.dart) |

CI의 `lore_app`은 앱 폴더에서 Flutter 분석·테스트를 구동한다. `lore_packages`는 네 Lore 패키지를 매트릭스로 실행하고, 공유 `cm2_script`는 기존 독립 작업에서 실행한다. `implementation_imports`는 여섯 프로젝트 모두 오류다. 앱의 정보 수준 진단은 로그에 출력된다. Lore CM2 검사는 `tools/lore_cm2_check`의 로컬 도구다. 워크플로의 CM2 언어 서버 작업을 볼 때는 검사가 바라보는 애셋 경로를 확인한다. [CI 워크플로](../.github/workflows/ci.yml) · [앱 분석 설정](analysis_options.yaml)

### 주요 클래스 색인 · 조립과 앱 흐름

| 클래스·타입 | 호출 진입점 또는 소유 상태 | 다음 코드 |
| --- | --- | --- |
| [`LoreApp`](lib/main.dart) | Flutter 테마와 홈 위젯 | `MainScreen`과 지도·콘솔 영역 배치 |
| [`_MainScreenState`](lib/main.dart) | 최초 초기화, `_ready`, 지도 변경 감시 | `HDGameMain.init`·`navigateToPending` |
| [`HDGameMain`](lib/hd_game_main.dart) | 호스트 조립, 입력 모드, 알림 재전달 | `HDHosts`, `HDGameSession`, 입력 디스패처 |
| [`HDHosts`](lib/application/ports/host_binding.dart) | 앱 수명 동안 현재 바인딩된 포트 | Flutter 구현 또는 테스트 호스트 |
| [`UiHost`](lib/application/ports/ui_host.dart) | 메뉴, 메시지, 이름 표시, 화면 효과, 대기 | `HDFlutterUiHost` |
| [`PartyMovementHost`](lib/application/ports/movement_host.dart) | 스크립트용 일행 이동 연출 | 호스트의 애니메이션 구현 |
| [`AssetSource`](lib/application/ports/asset_source.dart) | 앱의 애셋 문자열 로드 | Flutter 번들, 테스트 파일 소스 |
| [`HDTitleFlow`](lib/application/title_flow.dart) | 새 게임, 이어 하기, 엔딩과 제목 복귀 | CM2 편 런타임, 저장 관리자, 창 호스트 |
| [`HDMenuFlows`](lib/application/menu_flows.dart) | 게임 내 메뉴 입력을 도메인 명령으로 변환 | 월드 확장 규칙, 필드 서비스, 저장 호출 |
| [`HDFacilities`](lib/application/facilities.dart) | 상점·병원·훈련 메뉴 | `ShopRules`, `HospitalRules`, `TrainingRules` |
| [`HDFieldRules`](lib/application/field_rules.dart) | 걸음, 지형 피해, 휴식 결과와 예약·조우 | `LoreWorld.step`, `rest`, 전투와 편 CM2 |
| [`HDFieldMagic`](lib/application/field_magic.dart) | `MapActionNeeded`를 실제 지도 효과로 수행 | 지도 통행, 방벽, 지도·풍경 창 |
| [`HDSaveManager`](lib/application/save_manager.dart) | 슬롯 요약과 저장할 JSON, 앱 저장 버전 | `HDParty`·`MapModel`·`HDGameOption`의 직렬화 |
| [`HDDevMode`](lib/application/dev/dev_mode.dart) | 개발 메뉴 노출과 조우 설정 | 제목·메뉴 흐름, 필드 조우 |
| [`HDDevJump`](lib/application/dev/dev_jump.dart) | 편별 장면 자료 캐시와 재현 입력 | `DevSceneBook`, 새 월드와 이동 예약 |

### 주요 클래스 색인 · 지도, 진행, 화면

| 클래스·타입 | 호출 진입점 또는 소유 상태 | 다음 코드 |
| --- | --- | --- |
| [`HDGameSession`](lib/application/game_session.dart) | 현재 맵·일행·옵션·배우·조명·예약 | 로드 시 `HDMapNavigation`, 대본과 화면 알림 |
| [`HDTimer`](lib/application/game_session.dart) | 게임 시각에 예약한 ID와 만료 시점 | 필드·도착 후 만료 처리 |
| [`HDMapNavigation`](lib/application/map_navigation.dart) | 맵 인덱스·타일 표 캐시 | `HDMapLoader`, `MapBundle` |
| [`HDMapLoader`](lib/application/map_loader.dart) | 애셋 JSON 레이어를 런타임 칸으로 변환 | `MapModel`·`MapUnit`, 정적 사건 |
| [`MapModel`](lib/domain/map/map_model.dart) | 지도 크기·칸 배열·정적 사건과 저장 스키마 | 렌더러와 지도 사건 조회 |
| [`MapUnit`](lib/domain/map/map_unit.dart) | 한 칸의 타일, 장식, 오브젝트, 그림자, 행동 비트 | `HDTileProperties`·`TileEntry` |
| [`TileTable`](lib/domain/map/tile_table.dart) | 원작 타일 번호를 편과 맵에 맞춰 찾음 | `TileEntry.applyTo`, `numberOf` |
| [`HDTileProperties`](lib/domain/map/tile_properties.dart) | 행동 분류와 통행 여부 | 스프라이트 검사와 `HDTileEventDispatcher` |
| [`HDTileEventDispatcher`](lib/application/tile_event_dispatcher.dart) | 사건 실행 중 표시와 사건 구현 선택 | 현장 규칙, 지도·편 CM2, 호스트 |
| [`HDGameOption`](lib/domain/game_option.dart) | 진행 이름과 숫자, 현재 맵 관련 키 | 앱 저장과 동사, 개발자 장면 |
| [`HDScriptEngine`](lib/application/scripting/script_engine_adapter.dart) | 맵·편 실행기, 이동 예약, 도착 문장, 동사 등록 | `ScriptEngine`·`HDGameSession` |
| [`HDNativeScriptRunner`](lib/application/scripting/native_script_runner.dart) | 선택적 Dart 맵 스크립트의 생성과 전달 | `HDMapScript`·`HDMapScriptContext` |
| [`HDPlayerSprite`](lib/presentation/panels/player_sprite.dart) | 픽셀 이동, 짧은 키 소비, 카메라와 논리 위치 동기화 | `HDParty`와 타일 사건 |
| [`HDWorldMap`](lib/presentation/panels/world_map_renderer.dart) | 타일·배우·그림자 그리기 | `HDSightCalculator`, `HDLightAreas` |
| [`HDFlutterUiHost`](lib/presentation/host/flutter_ui_host.dart) | 로그, 창 생성, 메뉴와 키 대기, 화면 덮개 | 화면 위젯, 창 스택, 입력 디스패처 |
| [`HDInputDispatcher`](lib/presentation/input/input_dispatcher.dart) | 전역 키와 현재 입력 모드별 처리 | 창 키 디스패처, 콘솔 메뉴, 가상 입력 |

### 주요 클래스 색인 · 규칙 패키지와 경계

| 클래스·계약 | 주요 단위 | 변경을 따라갈 곳 |
| --- | --- | --- |
| [`ScriptEngine`](../packages/cm2_script/lib/src/cm2_script.dart) | 로드, 명령·함수, AST 실행과 로컬 상태 | 앱 어댑터의 등록 및 검사 도구 |
| [`LoreWorld`](../packages/lore_world/lib/src/model/world.dart) | 조작 가능한 월드, 읽기 전용 좌석·아이템 모음 | 확장 규칙과 `Outcome` |
| [`Member`](../packages/lore_world/lib/src/domain/member.dart) | 대원의 상태, 장비, 파생 능력치 | 필드·장비·전투 스냅샷 |
| [`PartyRules`](../packages/lore_world/lib/src/rules/party.dart) | 자리 변경, 가리기, 보조 일원과 전투 정산 | 앱 대본과 `LoreBridge` |
| [`EquipmentRules`](../packages/lore_world/lib/src/rules/equipment.dart) | 착용 자격과 장착 슬롯 이동 | 장비 메뉴, 대본 및 개발자 초기 상태 |
| [`Outcome`](../packages/lore_world/lib/src/contract/outcome.dart) | 수락·거절과 구조화한 월드 사건 | 텍스트 변환과 지도 효과 분기 |
| [`LoreBridge`](lib/application/battle_bridge/lore_bridge.dart) | 장비·상태·슬롯을 두 계약 사이에서 변환 | `BattleSetup` 및 `BattleSettlement` |
| [`HDCm2BattleAdapter`](lib/application/battle_bridge/cm2_battle_adapter.dart) | 편성, 선공, 도주와 반복, 화면 조회 제공 | 러너, 월드 정산, 대본 결과 분기 |
| [`HDBattleRunner`](lib/application/battle_bridge/battle_runner.dart) | 질문·명령·진행 반복과 출력 대기 | `Battle`과 `UiHost` |
| [`Battle`](../packages/lore_battle/lib/src/model/battle.dart) | 결정 수집, 행동 진행, HP와 난수 상태 | 명령, 공식, 상태 조회, 결과 |
| [`BattleView`](../packages/lore_battle/lib/src/model/battle.dart) | 현재 전투의 읽기 권한 | 화면의 대열, 적·일행·상태 표시 |
| [`BattleDecision`·`BattleCommand`](../packages/lore_battle/lib/src/contract/battle_command.dart) | 단계별 질문과 응답의 타입 | 모델의 `pendingDecision`·`applyCommand`와 러너 메뉴 |
| [`BattleEvent`](../packages/lore_battle/lib/src/contract/battle_event.dart) | 전투에서 화면이 표시할 구조화된 사건 | `lore_battle_text`의 문장과 이름 |
| [`BattleSetup`·`BattleOutcome`](../packages/lore_battle/lib/src/contract/battle_setup.dart) | 입장용 자료와 종료 스냅샷 | 앱의 생성·정산 및 반복 전투 |

변경 뒤에는 문서의 클래스 경계와 시퀀스가 호출부와 일치하는지 확인한다. 새 공개 API를 추가할 때 상태 소유자, 입력과 반환 자료, 성공과 실패 사이에 값이 바뀌는 지점을 설명할 수 있으면 관련 테스트도 찾기 쉽다.
