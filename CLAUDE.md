@AGENTS.md

# Claude Code 전용 설정

## Godot 실행 경로
- 콘솔 실행 파일: `D:/Godot/Godot_v4.7.2-stable_mono_win64/Godot_v4.7.2-stable_mono_win64_console.exe` (이하 `$GODOT`)
- 에디터(GUI): `D:/Godot/Godot_v4.7.2-stable_mono_win64/Godot_v4.7.2-stable_mono_win64.exe`

## 작업 후 검증 (필수)
`.gd` / `.tscn` / `.tres`를 수정했다면 보고 전에 반드시 헤드리스로 검증하고, 출력에 `SCRIPT ERROR`, `Parse Error`, `ERROR:`가 있으면 고친 뒤 다시 검증한다.
1. 리소스 임포트·클래스 등록: `"$GODOT" --headless --path . --import`
2. 메인 씬 짧게 실행(런타임 에러 확인): `"$GODOT" --headless --path . --quit-after 120`
3. 특정 씬만 확인: `"$GODOT" --headless --path . --quit-after 120 res://scenes/<scene>.tscn`
4. 전투 회귀 테스트: `"$GODOT" --headless --path . --script res://tests/combat_smoke_test.gd` → 마지막 줄 `RESULT: PASS` 확인 (전투 관련 수정 시 필수)

## 작업 규칙
- `.godot/` 폴더와 `*.import` 파일은 엔진 생성물이므로 읽거나 수정하지 않는다.
- `.tscn`/`.tres`를 직접 작성할 때 `ext_resource`의 `uid`는 생략 가능(경로 기반으로 로드됨). 기존 파일의 `uid`는 유지한다.
- 새 `class_name`을 추가하면 1번 임포트 명령으로 전역 클래스를 갱신한다.
- 입력 액션은 `project.godot`의 `[input]` 섹션에 정의한다(하드코딩된 키코드 지양).
- 게임 기획/설계 문서는 `docs/`에 Markdown으로 보관한다 (`docs/game_design.md`가 기준 문서).
- 작업 종료 시 `STATUS.md`를 [완료한 작업 / 수정한 파일 / 다음에 할 작업] 3줄로 갱신한다.
