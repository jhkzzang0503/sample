#!/usr/bin/env bash
# 스크립트 시험 — 스크립트(scripts/*.sh)를 고칠 때마다 같은 사례를 다시 돌려 본다 (#165 · 지침 3.18 「스크립트 시험」).
# 레포 밖 임시 폴더에 작은 레포(원격 · 작업 폴더)를 만들어 돌리고, 끝나면 그 임시 폴더만 지운다. GitHub · 실제 빌드 도구는 쓰지 않는다
# (gh 는 가짜, 컴파일 · 타입 검사는 CHECK_BE_CMD · CHECK_FE_CMD 로 대신).
# 이 파일은 실행기다 — 사례는 tests/<묶음>.sh · 공통(check 함수 · 시험용 레포)은 tests/common.sh (#385). 새 사례는 그 묶음 파일에.
#
#   bash scripts/test-scripts.sh                 전체 기본 시험 (묶음을 동시에 실행 · 묶음별 시간 표)
#   bash scripts/test-scripts.sh <이름>           해당 묶음만 기본 시험 — judge · check · release · brief · wiki · issues · conflict · handoff · thread · runner · guide
#   bash scripts/test-scripts.sh [<이름>] --full  기본에서 뺀 사례까지 전부 (사례를 지우지 않고 --full 에 남김 · #266)
# 기본 = 명령(하위 명령)마다 정상 한 번 · 닫기 · 지우기 · 머지 · 승인을 막는 거부 · 실제 겪은 버그의 회귀. 문구 · 출력 모양만 보는 사례는 두지 않는다 — 기준 한 줄은 지침 3.18.
#   지금 있는 사례는 모두 기본 시험이다(#385). 변형을 새로 더할 때만 fcheck · 「if F; then … else skip N; fi」 로 --full 에 둔다
#
# 묶음:
#   judge    qa 검사 「바뀐 쪽 판단」 — 문서만 · BE 만 · FE 만 · 둘 다
#   check    qa 검사 실행 — 건너뜀 · 바뀐 쪽만 실행 · 컴파일 실패 · 타입 오류 · 검사 폴더 깨짐(종료 코드 1) · 폴더 재사용
#            혼입 검사 ⑥ 서명 줄 — 공동 작성자 트레일러 · 생성 도구 표시 줄 · 🤖 줄이면 실패 · 기준에 있던 커밋 · 본문 중간 언급은 통과 · 임시 브랜치 머지 커밋도 봄
#            작업 폴더 commit-msg 훅(서명 줄 거부 · 없는 커밋은 통과 · 원래 레포 폴더는 그대로) · start.sh 요약 끝 닫는 키워드 거부 (#343)
#   release  release.sh — 빌드 실패면 태그 없음 + 오류 파일을 바꾼 이슈 번호 · 성공이면 빌드 → 태그 → Release
#   brief    review 브리핑 참고 줄 — prod 머지 · PROD 태그 없음 (해당 있을 때만) · 카드의 prod 충돌 표시 · 배경 다듬기
#            브리핑의 PR · HEAD에 승인과 머지가 연결되는지 확인
#            approve --merge 뒤 「다음:」 안내 — qa: QAS 릴리스(요청 시) · next prod-pr / prod: PROD 릴리스(요청 시) · 배포 완료 처리 · next close (#292)
#            prod 머지(#243) — 이슈 작업 폴더 · 브랜치를 남김 · --dry-run 에 정리 예정 없음 · 미커밋 변경은 경고만 · conflict/ 점검 · 삭제는 그대로 (실제 worktree · 가짜 gh)
#   wiki     gh_wiki_url — origin(https · ssh · .git 없음)에서 <주소>.wiki.git 만들기 · origin 없으면 실패
#   issues   issues.sh — 구역 나눈 목록 · 진행 단계 · 기간 조회 · 범위 밖 · 담당자 변경 · can-work · 배포 마일스톤 · 완료 처리 · 완료 처리 뒤 정리(작업 폴더 · 브랜치 · 작업지시서 · 미커밋 · 잠김 · prod 미머지 건너뜀 · #243) · 페이지 처리 · overlap · scope 범위 변경(#381) · status 상황판(#290) (가짜 gh)
#   conflict conflict-merge.sh · pr.sh 사전 충돌 확인 · rerere (실제 git)
#   handoff  이슈 본문 해시 · pr.sh 본문 바뀜 멈춤 · start.sh ack (#381) · start.sh 인계 블록 — 첫 지시 · 작업지시서에 목적 · 상태 · 범위 · 겹침 · 승인 지점 + 이슈 본문 원문, 조회 실패 · issues.sh 없음에도 멈추지 않음 (#208) · 작업지시서 원문 · 인계 블록 하나만 (#229) · 메시지용 재전송 지시문 · 첫 응답 확인 · 창 잠금 · 이미 있음 → open --new 안내 · 묶음 시험 안내 (#254) · start.sh next 단계별 지시 — 3 · 4장 갱신 · 메시지 · 같은 단계 두 번 · 모르는 단계 · 작업지시서 없음 · 제목 못 찾음 (#292)
#   thread   thread.sh — plan-check(겹침 · 공유 파일 · 3개 초과 · 모듈 빌드 · 머지 순서표 · 마이그레이션 번호 · --others) · start · verify · commit · status · clean · 충돌 모드 (실제 git · 임시 레포) (#218)
#   guide    guide-check.sh — 지침 · 안내문에 적힌 없는 명령 · 옵션 · 깨진 가리키기 · 지침에 언급 없음 · 크기 전 → 후 (임시 레포의 가짜 지침 · 스크립트 · #379)
#   runner   wsl-run.sh WSL 실행기 — WSL 경로 · Git Bash 경로 · 환경 실패면 Git Bash 로 다시 · 시험 실패는 다시 안 돌림 · NO_WSL · 배포 고르기 · 점검 (가짜 wsl.exe · #448)
#            WSL 이 있으면 묶음을 WSL 에서 돌린다(「실행: WSL」 한 줄 · 없거나 NO_WSL=1 이면 Git Bash · release 는 항상 Git Bash) — 시험은 실제 네트워크에 접속하지 않음
# 종료 코드: 0 모두 통과 · 1 실패 있음 · 2 준비 오류
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WHAT=all FULL=0
for a in "$@"; do case "$a" in --full) FULL=1 ;; *) WHAT="$a" ;; esac; done
case "$WHAT" in all|judge|check|release|brief|wiki|issues|conflict|handoff|thread|runner|guide) ;; -h|--help) sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;; *) echo "ERROR: 알 수 없는 묶음: $WHAT" >&2; exit 2 ;; esac

# WSL 이 있으면 같은 폴더를 WSL 에서 실행 (#448 · 「실행: …」 한 줄 · 없거나 NO_WSL=1 이면 Git Bash 그대로 · 환경 실패면 Git Bash 로 다시)
# 묶음 하나씩 정한다 — 전체(all)는 여기서 정하지 않고 아래 묶음마다(나머지는 WSL · Windows 전용 묶음 release 는 Git Bash · 동시)
# shellcheck disable=SC1091
. "$HERE/wsl-run.sh" || exit 2
if [ "$WHAT" != all ]; then
  if wsl_windows_only "$WHAT"; then
    [ -n "${AX_RUNNER:-}" ] || { export AX_RUNNER=gitbash; ! _wsl_platform || echo "실행: Git Bash (Windows 전용 묶음: $WHAT)" >&2; }
  else
    wsl_dispatch "$HERE/.." scripts/test-scripts.sh "$@"
  fi
fi

# shellcheck disable=SC1091
. "$HERE/tests/common.sh" || exit 2

# 전체(all)는 묶음을 동시에 돌린다(#266) — 묶음마다 자기 임시 폴더 · 가짜 gh · 가짜 레포를 쓰고 git 전역 설정 · 고정 경로를 공유하지 않는다. 오래 걸리는 묶음부터 시작.
# 한 묶음이라도 실패(종료 코드 ≠ 0 · 결과 줄 없음)하면 전체 실패. 묶음 하나만 지정하면 지금처럼 그 묶음만 차례로 실행.
if [ "$WHAT" = all ]; then
  ORDER="thread issues handoff brief conflict check release judge wiki runner guide"
  mkdir -p "$W/par"; T0=$SECONDS
  for b in $ORDER; do
    ( s=$SECONDS; bash "$0" "$b" $([ "$FULL" = 1 ] && echo --full) > "$W/par/$b.log" 2>&1; echo "$? $((SECONDS-s))" > "$W/par/$b.rc" ) &
  done
  wait
  TP=0 TF=0 TS=0; ROWS=()
  for b in judge check release brief wiki issues conflict handoff thread runner guide; do
    cat "$W/par/$b.log"
    read -r rc sec < "$W/par/$b.rc" 2>/dev/null || { rc=2; sec=0; }
    res="$(grep -E '^결과: 통과 [0-9]+ · 실패 [0-9]+' "$W/par/$b.log" | tail -1)"
    if [[ "$res" =~ 통과\ ([0-9]+)\ ·\ 실패\ ([0-9]+) ]]; then p="${BASH_REMATCH[1]}"; f="${BASH_REMATCH[2]}"; else p=0; f=1; fi
    [ "$rc" = 0 ] || [ "$f" -gt 0 ] || f=1     # 결과 줄은 통과인데 종료 코드가 실패면 실패로 센다
    sk=0; [[ "$res" =~ 기본\ 제외\ ([0-9]+) ]] && sk="${BASH_REMATCH[1]}"
    TP=$((TP+p)); TF=$((TF+f)); TS=$((TS+sk))
    ROWS+=("$(printf '  %-9s 통과 %-4s 실패 %-3s 기본 제외 %-3s %5ss' "$b" "$p" "$f" "$sk" "$sec")")
  done
  echo; echo "묶음별 결과 ($([ "$FULL" = 1 ] && echo --full || echo 기본) · 동시 실행 · 전체 $((SECONDS-T0))초):"; printf '%s\n' "${ROWS[@]}"
  echo; echo "결과: 통과 $TP · 실패 $TF$([ "$TS" -gt 0 ] && echo " · 기본 제외 $TS (--full 에서 실행)")"
  [ "$TF" = 0 ]; exit $?
fi

# 묶음 하나 — 그 묶음 파일 → bundle_<묶음>
# shellcheck disable=SC1090
. "$HERE/tests/$WHAT.sh" || exit 2
"bundle_$WHAT"
SK=0; [ ! -f "$SKIPF" ] || SK="$(wc -l < "$SKIPF" | tr -d ' ')"
echo; echo "결과: 통과 $PASS · 실패 $FAIL$([ "$SK" -gt 0 ] && echo " · 기본 제외 $SK (--full 에서 실행)")"
[ "$FAIL" = 0 ]
