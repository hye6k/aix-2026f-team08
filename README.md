# 수면과 아침 루틴

DataX(08팀)의 Android 앱입니다. 학생과 직장인이 목표 도착 시각을 기준으로 취침과 아침 준비를 계획하고, 같은 경로의 이동 기록을 바탕으로 언제 출발할지 판단하도록 돕습니다.

## 어떤 문제를 해결하나요?

등교나 출근 전에 취침·기상·준비·이동 시간을 맞춰야 합니다. 탐색 설문 12건 중 6건은 최근 한 달 동안 지각했거나 지각할 뻔한 경험을, 3건은 제시간에 도착할 수 있을지 판단하기 어려운 경험을 보고했습니다. 설문은 문제를 파악하는 데 사용했습니다.

Google 시계는 취침·기상 일정과 알람을, Google 지도는 경로와 예상 이동 시간을 제공합니다. 이 앱은 **취침 안내 → 기상 확인 → 출발·도착 기록 → 다음 출발 추천**을 같은 반복 일정에 연결합니다. 시계와 지도 기능 비교는 [Google 시계 도움말](https://support.google.com/clock/answer/2840926)과 [Google 지도 길찾기 도움말](https://support.google.com/maps/answer/144339) 기준입니다.

## 어떤 버전을 실행하나요?

| 대상 | 확인할 수 있는 기능 |
| --- | --- |
| [`main`](https://github.com/hye6k/aix-2026f-team08/tree/main) | 목표 시각을 기준으로 한 계획 계산, 기상 확인, 준비 루틴 진행, 예상 도착·지각 표시, 기록 저장 |
| [공유 테스트 스냅샷 `bdd509f`](https://github.com/hye6k/aix-2026f-team08/commit/bdd509f) | 장소와 반복 일정 등록, 취침 알림과 기상 알람, 이동 기록 추가·수정, 기록 기반 출발 추천과 계산 근거 |

공유 테스트 스냅샷에서는 기록이 부족하면 도착 마감을 보여줍니다. 같은 경로의 유효한 완료 기록이 3건 이상이면 최근 최대 5건의 중앙값을 이용합니다. 예시 기록이 **30·35·90분**이면, 09:00 도착 마감에서 중앙값 **35분**을 빼 **08:25 출발**을 권장합니다.

## 3. 실행 방법

Flutter **3.47.8**(Dart **3.13.7** 포함), JDK **21**, Android SDK **36**이 필요합니다. 기기 또는 에뮬레이터 연결은 [개발 환경 안내](docs/development.md)를 참고하세요.

```sh
git clone https://github.com/hye6k/aix-2026f-team08.git
cd aix-2026f-team08/app
flutter doctor -v
flutter devices
flutter pub get --enforce-lockfile
flutter run -d DEVICE_ID
```

`DEVICE_ID`는 `flutter devices`에서 확인한 Android 기기 ID로 바꿉니다. 공유 테스트 스냅샷은 저장소 루트에서 다음 순서로 실행합니다.

```sh
git switch --detach bdd509f
cd app
flutter pub get --enforce-lockfile
flutter run -d DEVICE_ID --debug --dart-define=UX_COMPARE=true
```

앱의 **설정 → 개발자 옵션 → 첫날과 기록 축적 후 비교**에서 예시 기록으로 안내 전후를 비교할 수 있습니다. **하루 흐름 시연**은 취침 안내부터 도착 기록까지 예시 이벤트를 사용합니다. 로컬 실행에는 계정이나 서비스 API 키가 필요하지 않습니다.

## 기술 구성

| 영역 | 기술과 역할 |
| --- | --- |
| `app/lib/presentation` | Flutter 화면과 입력·상태 표시 |
| `app/lib/domain` | Dart로 시각 계산, 기상 상태 전이, 루틴·도착 예측 규칙 구현 |
| `app/lib/data` | 기본 구현의 SQLite 저장과 재실행 시 세션 복원 |
| `app/android` | Kotlin·MethodChannel로 Android 권한, 알람과 알림 연동 |

구현 범위는 [아키텍처 활동지](docs/week-07.md)와 [Android 연동 문서](docs/android-platform-adapter.md)를 참고하세요. `memo-seed/`는 수업의 초기 실습 자료입니다.

## 검증과 남은 과제

- [12주차 활동지](docs/week-12.md)에 필수 기상 시각 입력, 이동 기록의 중앙값, Android 테스트 알림을 확인한 결과를 정리했습니다.
- [공유 테스트 이슈 #44](https://github.com/hye6k/aix-2026f-team08/issues/44)에 스냅샷별 기능과 안드로이드 관찰 결과가 있습니다. `bdd509f`에서는 기록 추가·수정, 재실행 후 복원과 추천 갱신을 포함한 Flutter UX 테스트 14건 통과가 보고됐습니다.
- 구성에 따라 잠금화면에서는 아이콘이나 요약만 표시될 수 있습니다. 반복 알람, 잠금·절전 상태에서의 동작과 GPS 자동 감지는 기기별 추가 확인이 필요합니다. [실기기 검증 기록](docs/android-validation.md) · [잠금화면 이슈 #42](https://github.com/hye6k/aix-2026f-team08/issues/42)

## 팀

| 팀원 | 주요 역할 |
| --- | --- |
| 강동혁 | 앱 구조와 주요 기능 구현, Android 연동, 공유 테스트 브랜치 관리 |
| 박제헌 | 설정, 루틴 등록·편집 화면 |
| 오형석 | 테스트 시나리오, 실기기·에뮬레이터 검증, UX 피드백과 PR 리뷰 |

[팀 규칙](docs/team-rules.md) · [AI 협업 기록](PROMPTS.md) · [MIT 라이선스](LICENSE)
