# 수면과 아침 루틴

목표 도착 시각에서 기상·출발·취침 시각을 계획하고, 기상 확인과 준비 루틴으로 아침 시간 관리를 돕는 Android 앱.
기본 구현은 `main`에 있다. 장소·일정·이동 기록을 중심으로 바꾼 UI와 발표용 예시 흐름은 공유 테스트 브랜치에서 확인할 수 있다.

## 1. 문제 정의

- 사용자: 아침 등교·출근 시간을 관리하려는 학생과 직장인.
- 상황과 문제: 늦은 기상과 준비 시간 예측 실패로 지각하거나 수면 시간이 부족해진다.
- 목표: 목표 도착 시각·준비 시간·이동 시간·설정 수면 시간을 바탕으로 계획을 세우고, 실제 기상 확인과 루틴 진행에 따라 예상 도착·지각 시간을 갱신한다.
- 기능 범위·완료 조건·우선순위는 [5주차 계획](docs/week-05.md)과 [7주차 설계](docs/week-07.md)를 따른다.

## 2. 사용자 확인

온라인 탐색 설문 12건 중 6건은 최근 한 달간 지각했거나 지각할 뻔한 경험을, 3건은 제시간에 도착할 수 있을지 판단하기 어려웠던 경험을 보고했다. 이 응답으로 전체 사용자나 앱의 효과를 추정하지 않았다.

공유 테스트에서는 장소 등록, 장소·루틴 관리, 홈 출발 안내, 취침 알림의 흐름을 보완했다. 변경과 확인 범위는 [12주차 활동지](docs/week-12.md)와 [공유 테스트 이슈 #44](https://github.com/hye6k/aix-2026f-team08/issues/44)에 기록했다.

## 3. 실행 방법

Flutter **3.47.8** / 포함 Dart **3.13.7** / JDK **21** / Android SDK **36**.
SDK 설치·기기 연결·검사·빌드는 [개발 안내](docs/development.md)를 따른다.

```bash
git clone https://github.com/hye6k/aix-2026f-team08.git
cd aix-2026f-team08/app
flutter pub get --enforce-lockfile
flutter run -d <android-device-id>
```

발표 후보인 새 UI는 [공유 테스트 브랜치의 `bdd509f`](https://github.com/hye6k/aix-2026f-team08/commit/bdd509f)를 기준으로 한다. 깨끗한 체크아웃에서 해당 커밋으로 전환한 뒤 `app`에서 다음과 같이 실행한다.

```bash
flutter pub get --enforce-lockfile
flutter run -d <android-device-id> --debug --dart-define=UX_COMPARE=true
```

설정의 개발자 옵션에서 **첫날과 기록 축적 후 비교**를 열 수 있다. [발표 대본과 시연 진행표](docs/final-demo.md)에 예시 데이터와 조작 순서를 정리했다.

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

이 도식은 `main`의 기본 구현 기준이다. 실선은 사용 관계, 점선은 인터페이스 구현 관계다. SQLite 저장과 Android 알람·활동 신호 연동은 [실행 문서](docs/app-runtime.md)와 [Android 어댑터 문서](docs/android-platform-adapter.md)를 참고한다.
알람 해제·기상 후보·사용자 기상 확인을 별도 이벤트로 처리한다.

## 5. 기술 스택과 선택 이유

- Flutter/Dart, Android 우선: 7주차에 확정한 개발 범위.
- SQLite(`sqflite`): 설정·순서가 있는 루틴·실행 기록을 기기 내부에 저장. 스키마는 T03에서 구현했다.
- `ChangeNotifier`/`ListenableBuilder`: 작은 MVP에 맞는 기본 상태 관리. 현재 탭 선택은 화면 내부 상태로 처리한다.
- Kotlin: Android 알람 예약과 권한·활동 신호 연동에 사용한다.
- 포맷·정적 분석·위젯 테스트·디버그 APK 빌드 검사. 실제 기기 검증 상태는 [별도 기록](docs/android-validation.md)에 남긴다.

## 6. 팀 구성

DataX — 강동혁, 강재환, 박제헌, 오형석.
태스크별 담당은 [5주차](docs/week-05.md), 협업 규칙은 [팀 규칙](docs/team-rules.md)과 [6주차](docs/week-06.md)를 따른다.
AI 산출물의 채택·수정·폐기 근거는 [PROMPTS.md](PROMPTS.md)에 기록한다.

## 7. 라이선스

[MIT](LICENSE).
