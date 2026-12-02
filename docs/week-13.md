# 13주차 활동지 / Week 13 Worksheet

**배포와 문서화 / Deployment and documentation**

- 작성일 / Date: 2026년 11월 25일
- 참여자 / Present: 강동혁, 박제헌, 오형석 (전원)
- 결과보고서 / Report chapter: 7장 검증과 실행 환경
- 최종 반영 / Feeds into: 제출물 ② ③ / Submissions ② ③

수업 참여는 사용자 확인에 따라 기록했다. 아래 실행·문서화 결과는 2026-12-02에 후속 보완했으며, 13주차 수업 당일의 완료 실적으로 소급하지 않는다. 기존 [PR #51](https://github.com/hye6k/aix-2026f-team08/pull/51)의 실행·문서화 정리도 대조했다.

---

## 실행 방식 / How it runs

Android 기기 또는 에뮬레이터에서 실행하는 로컬 앱이다. 설정과 기록을 기기 내부에 저장하고 Android 알람·알림과 연결한다. 서버·회원가입·기기 간 동기화를 사용하지 않는다. 설치형 앱이므로 웹 배포 대신 소스·빌드·실행 안내를 제공한다.

| 기준 | 내용 | 근거 |
|---|---|---|
| 원격 main 점검 | `88c5426`. PR #48의 후속 UX 스냅샷 `bdd509f`, PR #47·#50의 README, PR #49의 Android 빌드 보완 포함 | [원격 커밋](https://github.com/hye6k/aix-2026f-team08/commit/88c5426) |
| 실행 환경 | Flutter 3.47.8 / 포함 Dart 3.13.7 / JDK 21 / Android SDK 36 | [개발 안내](development.md), 버전 고정 파일 |
| 일반 실행 | `app`에서 `flutter pub get --enforce-lockfile` → `flutter run -d DEVICE_ID` | [README 실행 방법](../README.md#3-실행-방법) |
| 후속 UX 진입 | 같은 main에서 `flutter run -d DEVICE_ID --debug --dart-define=UX_COMPARE=true`. 기본 화면과 비교용 UX의 진입을 구분한다. | `app/lib/app/app.dart`, [PR #48](https://github.com/hye6k/aix-2026f-team08/pull/48) |
| 디버그 APK | `app`에서 `flutter build apk --debug --no-pub`, 출력 `app/build/app/outputs/flutter-apk/app-debug.apk` | [개발 안내](development.md), [PR #49의 CI](https://github.com/hye6k/aix-2026f-team08/pull/49/checks) |

`DEVICE_ID`는 `flutter devices`에 표시된 Android 기기 ID로 바꾼다. 에뮬레이터를 사용할 때는 먼저 Android Studio에서 기기를 실행한다. 비교용 UX APK를 빌드할 때도 `--dart-define=UX_COMPARE=true`를 추가한다. 디버그 APK와 스토어 배포용 서명·패키지는 구분하며, 스토어 배포는 수행하지 않았다.

PR #48·#49의 GitHub Actions `check-and-build` 성공을 확인했다. 이는 해당 PR의 자동 검사·APK 빌드 결과이며, 이번 문서 점검에서 앱을 새로 빌드했다는 뜻은 아니다.

## 공개 URL (선택·가점) / Public URL (optional, bonus)

- [GitHub 저장소](https://github.com/hye6k/aix-2026f-team08): 소스와 실행 안내.
- [공유 테스트 이슈 #44](https://github.com/hye6k/aix-2026f-team08/issues/44): 버전별 변경과 피드백.
- 공개 웹 서비스·앱 스토어 URL은 없다. 시연 영상은 별도 제출 파일이며 이 PR에 영상이나 APK를 포함하지 않는다.

제출용 촬영은 12월 1일 Mac Apple M3 Pro에서 Android API 37 에뮬레이터를 사용했다. 영상은 5분 44초·무음이며, 장소·루틴·일정 등록 → 수면 목표 → 하루 흐름 → 실제 Android 알림·기상 화면 → 기록 기반 추천 순서다. 촬영용 앱 식별자를 분리해 기존 앱을 교체하지 않았고, 촬영 후 별도 앱을 제거했다.

촬영 기준 `e753d38`은 원격 main보다 뒤의 로컬 검증 코드다. 하루 흐름은 가상 시각·사건 입력, 추천 비교는 합성 기록 30·35·90분, OS 알림은 별도 테스트 예약으로 확인했다. 실기기 GPS 보행·자동 수면 측정·모든 제조사 동작 검증으로 설명하지 않는다. 최종 제출 소스와 영상의 기준 커밋을 일치시키거나 차이를 명시해야 하며, 이 문서 PR은 미게시 기능 코드를 포함하지 않는다.

## 비밀 정보 처리 / Secret handling

- [ ] 환경변수 분리 Env vars
- [x] .gitignore
- [ ] 커밋 이력에 키 없음 No key in history

- 현재 실행에는 서비스 API 키나 `.env`가 필요하지 않아 환경변수 분리는 적용 대상이 없다. 불필요한 비밀 파일을 만들지 않는다.
- 루트와 앱·Android의 `.gitignore`에서 환경 파일, 서명 키, `local.properties`, 생성 폴더 제외 규칙을 확인했다. 실제 키를 추가해 시험하지 않았다.
- 전체 Git 이력에 대한 비밀 정보 전용 검사는 완료 근거가 없어 미체크로 유지한다. 제외 규칙이 있다는 사실만으로 과거 이력의 비밀 정보 부재를 보장하지 않는다.

## 타 팀원 PC에서 README만으로 실행 / Ran elsewhere using README only

- [ ] 성공 Success  → 보완 Fixes: README만으로 처음부터 설치·실행한 독립 재현 기록은 미확인.

Mac 에뮬레이터 실행과 [삼성 실기기 관측](android-validation.md), [#42의 잠금화면 검증](https://github.com/hye6k/aix-2026f-team08/issues/42)은 있지만 안내자의 개입 없이 README만 읽고 재현한 검사와는 다르다. 독립 확인 시에는 커밋·도구 버전·기기·실행 명령·화면 진입 여부를 기록한다. 설치 과정에서 막히면 README의 해당 단계와 실제 오류를 보완한다.

## README 완성도 / README completeness

- [x] 문제정의 Problem
- [x] 사용자 Users
- [x] 실행방법 How to run
- [x] 아키텍처 Architecture
- [x] 팀원 Team

문제·사용자와 설문 요약, 설치·실행 절차, 계층 도식, 기술 선택, 팀 구성을 확인했다. 추가로 남은 문서화는 최종 제출 소스·APK·영상의 기준 일치, 다운로드 위치 확정, 독립 PC 재현 결과다. README·7주차 구조도는 기본 SQLite 구현을 설명하며, 비교용 UX의 SharedPreferences 저장과 통합 완료 여부는 [PROMPTS.md](../PROMPTS.md)의 범위 구분을 참고한다.

---

> 수업 종료 시 커밋하세요 / Commit this at the end of class
> `git add docs/week-13.md && git commit -m "docs: 13주차 활동지 작성"`
