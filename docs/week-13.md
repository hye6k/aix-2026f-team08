# 13주차 활동지 / Week 13 Worksheet

**배포와 문서화 / Deployment and documentation**

- 문서 보완일 / Updated: 2026년 12월 2일
- 참여자 / Present: 13주차 수업 참여 기록 확인 필요
- 결과보고서 / Report chapter: 6.3 테스트와 실행 환경
- 최종 반영 / Feeds into: 실행 가능한 결과물, 시연 영상

## 실행 방식 / How it runs

Android 기기 또는 에뮬레이터에서 로컬로 실행한다. Flutter 앱이 기기 내부에 설정과 기록을 저장하고 Android의 알람·알림 기능에 연결하는 구조다. 웹 서버나 계정은 필요하지 않다.

- 제출 전 문서 점검 기준은 `main`의 `5752dfb`다. 새 UX 기능은 [PR #48](https://github.com/hye6k/aix-2026f-team08/pull/48), 제출용 README는 [PR #47](https://github.com/hye6k/aix-2026f-team08/pull/47)에서 각각 병합했다.
- [README의 실행 방법](../README.md#3-실행-방법)에 따라 Flutter 3.47.8, JDK 21, Android SDK 36 환경을 준비한다. `app`에서 `flutter pub get --enforce-lockfile` 후 `flutter run -d DEVICE_ID`로 실행한다.
- [공유 테스트 스냅샷 `bdd509f`](https://github.com/hye6k/aix-2026f-team08/commit/bdd509f)의 예시 UI는 `flutter run --debug --dart-define=UX_COMPARE=true`로 확인할 수 있다. 빌드와 테스트 결과는 [이슈 #44](https://github.com/hye6k/aix-2026f-team08/issues/44)에서 버전별로 확인한다.

## 공개 URL (선택·가점) / Public URL (optional, bonus)

[GitHub 저장소](https://github.com/hye6k/aix-2026f-team08)에서 소스와 실행 안내를 제공한다. 공개 앱 배포 URL은 미확인이다.

## 비밀 정보 처리 / Secret handling

- [x] 로컬 실행에 서비스 API 키나 `.env`가 필요하지 않음을 실행 안내에 명시
- [x] 저장소와 앱의 `.gitignore`에서 환경 파일, 로컬 SDK 설정 및 서명 파일 제외 규칙 확인
- [ ] 전체 Git 이력의 비밀 정보 검사 결과 확인

## 타 팀원 PC에서 README만으로 실행 / Ran elsewhere using README only

- [ ] 별도 PC에서 README만 읽고 처음부터 설치·실행한 기록 확인

[12주차 검증](week-12.md)과 [이슈 #44](https://github.com/hye6k/aix-2026f-team08/issues/44)에 여러 환경의 관찰 기록이 있다. README 재현 검증에는 사용한 커밋, 도구 버전, 실행 단계, 화면 진입 여부를 별도로 기록한다.

## README 완성도 / README completeness

- [x] 문제·사용자와 탐색 설문 요약
- [x] 기본 구현과 공유 테스트 브랜치의 실행 방법
- [x] 아키텍처 및 팀 구성
- [ ] 최종 빌드 기준과 시연 영상 링크 확정 후 반영
