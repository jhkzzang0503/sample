# scripts (준비 중)

시연 준비 세션이 만든다. 사용법은 각 파일 머리 주석(`-h`)과 `docs/ai-work-guide.md`.

| 파일 | 하는 일 |
|---|---|
| `check-mix.sh` | 혼입 검사 — 이 이슈와 상관없는 커밋이 섞였는지 |
| `check-security.sh` | 보안 검사 — 새로 추가된 줄에 비밀값 · 위험 패턴 |
| `start.sh` | 작업 시작 — 이슈 확인 → 브랜치 · 작업 폴더 → 이슈 댓글 · Projects 상태 |
| `pr.sh` | 검사 → PR → 머지 → 이슈 댓글 · 완료 조건 체크 · Projects 상태 |
| `release.sh` | 태그 → 빌드 → GitHub Release 기록 |
| `reset-demo.sh` | 시연 전 처음 상태로 되돌리기 (브랜치 · 이슈 · 태그 · 보드) |
