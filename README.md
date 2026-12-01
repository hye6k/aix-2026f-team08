# 수면과 아침 루틴

목표 도착 시각에서 기상·출발·취침 시각을 계획하고, 기상 확인과 준비 루틴으로 아침 시간 관리를 돕는 Android 앱.
`main`에는 계획 계산, 기상 확인, 준비 루틴 진행, 예상 도착·지각 표시와 기록 저장을 연결한 기본 구현이 있습니다. 장소·반복 일정과 이동 이력을 기반으로 한 출발 추천은 공유 테스트 스냅샷에서 확인할 수 있습니다.

## 1. 문제 정의

- 사용자: 아침 등교·출근 시간을 관리하려는 학생과 직장인.
- 상황과 문제: 늦은 기상과 준비 시간 예측 실패로 지각하거나 수면 시간이 부족해진다.
- 목표: 목표 도착 시각·준비 시간·이동 시간·설정 수면 시간을 바탕으로 계획을 세우고, 실제 기상 확인과 루틴 진행에 따라 예상 도착·지각 시간을 갱신한다.
- 기능 범위·완료 조건·우선순위는 [5주차 계획](docs/week-05.md)과 [7주차 설계](docs/week-07.md)를 따른다.

기본 알람은 취침·기상 일정과 알람을, 지도 서비스는 경로와 예상 이동 시간을 안내합니다. 이 앱은 **취침 안내 → 기상 확인 → 출발·도착 기록 → 다음 출발 추천**을 하나의 반복 일정에 연결합니다.

## 2. 사용자 확인

온라인 탐색 설문 12건 중 6건은 최근 한 달 지각하거나 지각할 뻔한 경험을, 3건은 제시간에 도착할 수 있을지 판단하기 어려웠던 경험을 보고했습니다.

사용자 피드백을 반영해 장소를 먼저 선택하도록 등록 순서를 바꾸고, 홈의 출발 안내를 강조했습니다. 취침 알림에는 지금 잠들었을 때 확보할 수 있는 수면 시간을 표시합니다. 기능 변경과 확인 범위는 [12주차 활동지](docs/week-12.md)와 [공유 테스트 이슈 #44](https://github.com/hye6k/aix-2026f-team08/issues/44)를 참고하세요.

## 3. 실행 방법

Flutter **3.47.8** / 포함 Dart **3.13.7** / JDK **21** / Android SDK **36**.
SDK 설치·기기 연결·검사·빌드는 [개발 안내](docs/development.md)를 따른다.

```bash
git clone https://github.com/hye6k/aix-2026f-team08.git
cd aix-2026f-team08/app
flutter doctor -v
flutter devices
flutter pub get --enforce-lockfile
flutter run -d DEVICE_ID
```

`DEVICE_ID`는 `flutter devices`에 나온 Android 기기 ID로 바꿉니다. **공유 테스트 UI**를 확인하려면 저장소 루트에서 [스냅샷 `bdd509f`](https://github.com/hye6k/aix-2026f-team08/commit/bdd509f)로 전환해 실행합니다.

```bash
git switch --detach bdd509f
cd app
flutter pub get --enforce-lockfile
flutter run -d DEVICE_ID --debug --dart-define=UX_COMPARE=true
```

설정의 **개발자 옵션 → 첫날과 기록 축적 후 비교**에서 같은 일정의 안내 변화를 확인할 수 있습니다. 기록이 부족할 때는 **09:00 도착 마감**을 표시합니다. 예시 기록 30·35·90분이 쌓이면 중앙값 35분을 도착 마감에서 빼 **08:25 출발**을 권장하고 계산 근거를 보여줍니다.

환경변수·API 키·서버는 필요하지 않다. 앱은 `app/`, 수업 활동지는 `docs/`에 있다.
`memo-seed/`는 2주차 실습 자료로 앱과 별개다.

## 4. 아키텍처

```mermaid
flowchart TB
  UI["표현: 화면·화면 모델"] --> DOMAIN["순수 Dart 로직·저장/플랫폼 인터페이스"]
  DATA["데이터: SQLite 저장 구현"] -.->|구현| DOMAIN
  PLATFORM["Android 어댑터: 알람·권한·활동 신호"] -.->|구현| DOMAIN
  DATA --> DB[("기기 내부 SQLite")]
  PLATFORM --> OS["Android OS"]
```

실선은 사용 관계, 점선은 인터페이스 구현 관계다. 기본 구현의 SQLite 저장과 Android 연동은 [앱 실행 구조](docs/app-runtime.md)와 [Android 어댑터](docs/android-platform-adapter.md)에 정리되어 있습니다.
알람 해제·기상 후보·사용자 기상 확인을 별도 이벤트로 처리한다.

## 5. 기술 스택과 선택 이유

- Flutter/Dart, Android 우선: 7주차에 확정한 개발 범위.
- SQLite(`sqflite`): 설정·순서가 있는 루틴·실행 기록을 기기 내부에 저장. 스키마는 T03에서 구현했다.
- `ChangeNotifier`/`ListenableBuilder`: 작은 MVP에 맞는 기본 상태 관리. 현재 탭 선택은 화면 내부 상태로 처리한다.
- Kotlin: Android 알람 예약, 권한 상태 확인과 활동 신호 연동에 사용한다.
- 포맷·정적 분석·위젯 테스트·디버그 APK 빌드 검사. 실제 기기 검증 상태는 [별도 기록](docs/android-validation.md)에 남긴다.

공유 테스트 스냅샷 `bdd509f`에서는 이동 기록 추가·수정, 재실행 후 복원, 추천 갱신을 포함한 Flutter UX 테스트 14건 통과가 보고됐습니다. 잠금화면의 알림 표시는 [실기기 관찰](https://github.com/hye6k/aix-2026f-team08/issues/42)을 참고하세요. 반복 예약과 잠금 중 GPS 동작은 기기별 검증이 남아 있습니다.

## 6. 팀 구성

DataX — 강동혁, 강재환, 박제헌, 오형석.
태스크별 담당은 [5주차](docs/week-05.md), 협업 규칙은 [팀 규칙](docs/team-rules.md)과 [6주차](docs/week-06.md)를 따른다.
AI 산출물의 채택·수정·폐기 근거는 [PROMPTS.md](PROMPTS.md)에 기록한다.

## 7. 라이선스

[MIT](LICENSE).
