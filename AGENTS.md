# ProjectSlasher - Project Context & Guidelines

## 1. 프로젝트 개요 (Project Overview)
- **프로젝트 이름**: ProjectSlasher
- **장르 및 방향성**: Godot 4 기반의 **2D 횡스크롤 액션 로그라이트('던전 슬래셔' 스타일)** 게임
- **엔진 버전**: Godot Engine 4.7 (`config_version=5`)
- **기본 스크립팅**: GDScript (`.gd`) 기본 작성 (`.NET` 어셈블리 설정 포함: `project/assembly_name="ProjectSlasher"`)
- **렌더링 방식**: GL Compatibility (`gl_compatibility`, Windows 드라이버 설정: `d3d12`)
- **디스플레이 설정**: Stretch Mode `canvas_items`, Stretch Aspect `expand`

---

## 2. 핵심 프로젝트 규칙 (Core Rules)
1. **장르 및 타겟 스타일**: 이 프로젝트는 Godot 4 기반의 2D 횡스크롤 액션 로그라이트('던전 슬래셔' 스타일) 게임이다.
2. **코드 및 리소스 직접 생성/수정**: 코드는 GDScript(`.gd`)를 기본으로 작성하고, 씬(`.tscn`)과 리소스(`.tres`) 파일도 텍스트 구조로 직접 생성·수정하여 연결한다.
3. **체계적인 폴더 구조**: 폴더 구조는 `scenes/`, `scripts/`, `resources/`, `assets/`로 체계적으로 나누어 관리한다.
   - `scenes/`: 씬 파일 (`.tscn`)
   - `scripts/`: GDScript 스크립트 파일 (`.gd`)
   - `resources/`: 커스텀 리소스, 데이터, 머티리얼 등 (`.tres`)
   - `assets/`: 스프라이트, 오디오, 폰트 등 원본 에셋 파일
4. **상업용 수준의 이동 물리 및 조작감**: 모든 이동 물리는 **코요테 타임(Coyote Time)**, **선입력 버퍼(Jump Buffer)**, **대시 캔슬(Dash Cancel)**이 포함된 상업용 수준의 조작감을 기본으로 한다.

---

## 3. 개발 및 코딩 가이드라인 (Development Guidelines)

### 아키텍처 및 씬 구성
- **컴포넌트 기반 설계**: 노드 트리의 결합도를 낮추고 재사용 가능한 씬/컴포넌트 단위로 분리합니다.
- **시그널(Signal) 활용**: 상위 노드 참조나 하위 노드 간 통신 시 직접 참조 대신 시그널("Call down, signal up" 원칙)을 사용합니다.

### 스크립트 작성 규칙
- **정적 타이핑(Static Typing)**: GDScript 작성 시 변수, 매개변수, 반환값에 명시적 타입 힌트(`:`, `->`)를 사용하여 안정성과 자동 완성을 보장합니다.
- **네이밍 컨벤션**:
  - **파일명 (씬/스크립트/리소스)**: `snake_case.tscn`, `snake_case.gd`, `snake_case.tres`
  - **노드 및 클래스명 (`class_name`)**: `PascalCase`
  - **변수 및 함수명**: `snake_case`
  - **상수 및 열거형**: `CONSTANT_CASE`
- **물리 및 프레임 처리**: 이동 및 액션 물리 연산은 `_physics_process(delta: float)`에서 일관되게 처리하며, 타이머/버퍼(코요테 타임, 점프 버퍼 등)는 프레임 독립적인 `delta` 기반으로 구현합니다.

## 토큰 절약 수칙
- 인사말, 배경 설명, 전체 코드 재출력을 절대 금지한다.
- 지정된 파일만 최소한으로 읽고 수정한 뒤 결과는 3줄 이내로 요약 보고한다.

모든 작업 완료 후에는 반드시 STATUS.md 파일에 [완료한 작업 / 수정한 파일 / 다음에 할 작업]을 3줄로 업데이트해라.