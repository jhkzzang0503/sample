#!/usr/bin/env bash
# 스크립트 시험 — 스크립트(scripts/*.sh)를 고칠 때마다 같은 사례를 다시 돌려 본다 (#165 · 지침 3.18 「스크립트 시험」).
# 레포 밖 임시 폴더에 작은 레포(원격 · 작업 폴더)를 만들어 돌리고, 끝나면 그 임시 폴더만 지운다. GitHub · 실제 빌드 도구는 쓰지 않는다
# (gh 는 가짜, 컴파일 · 타입 검사는 CHECK_BE_CMD · CHECK_FE_CMD 로 대신).
# 이 파일은 실행기다 — 사례는 tests/<묶음>.sh · 공통(check 함수 · 시험용 레포)은 tests/common.sh (#385). 새 사례는 그 묶음 파일에.
#
#   bash scripts/test-scripts.sh                 전체 기본 시험 (묶음을 동시에 실행 · 묶음별 시간 표)
#   bash scripts/test-scripts.sh <이름>           해당 묶음만 기본 시험 — 이름은 아래 「묶음」
#   bash scripts/test-scripts.sh <이름> <이름>…   고른 묶음 여럿을 동시에 (#959) — 출력은 준 순서대로 묶음마다 한 덩어리 · 묶음별 시간 표 · 모르는 이름이 있으면 아무것도 안 돌림
#   묶음을 돌리면(#1012 · 하나 · 여럿 · 전체 — 여럿 · 전체는 묶음마다) 같은 열쇠로 통과한 저장 결과는 「(재사용)」 한 줄로 대신하고 시험 장부(gate-log.sh ledger)에 한 줄을 남긴다 — 부른 곳 TEST_CALLER(기본 직접) · 다시 돌리기 TOOL_TESTS_NO_CACHE=1
#   TEST_SCRIPTS_JOBS=<수>                       동시에 돌릴 묶음 수 한도 (기본 4 · 코어가 적으면 코어 수 · 1 이면 차례로 · 1 이상의 숫자가 아니면 기본) — 묶음 여럿 · 전체일 때만 뜻이 있음
#   bash scripts/test-scripts.sh <이름> --only <사례 함수>  묶음의 사례 함수(t_…) 하나만 (#1364) — 저장 결과를 읽지도 남기지도 않음 · 묶음을 통과한 것이 아님 · 장부에는 「<이름>:<사례>」
#   bash scripts/test-scripts.sh [<이름>] --full  기본에서 뺀 사례까지 전부 (사례를 지우지 않고 --full 에 남김 · #266)
#   bash scripts/test-scripts.sh --gitbash [<이름>…]  Git Bash 로만 돌림 (#1011 · PROD 릴리스 뒤 한 번 · release.md 3.7-6) — WSL 이 있는 PC 에서만 뜻이 있고, 없으면 「건너뜀」을 알리고 종료 0 · 바깥의 NO_WSL · AX_RUNNER 는 무시(#1364)
# 기본 = 명령(하위 명령)마다 정상 한 번 · 닫기 · 지우기 · 머지 · 승인을 막는 거부 · 실제 겪은 버그의 회귀. 문구 · 출력 모양만 보는 사례는 두지 않는다 — 기준 한 줄은 지침 3.18.
#   지금 있는 사례는 모두 기본 시험이다(#385). 변형을 새로 더할 때만 fcheck · 「if F; then … else skip N; fi」 로 --full 에 둔다
#
# 묶음 = tests/<이름>.sh 파일 (common.sh 제외 · 파일을 넣으면 실행 · 전체 · tool-tests.sh 에 나옴 — 이름을 적는 목록은 없음 · #470). 파일 안에 bundle_<이름> 함수.
#   파일 머리의 「# 묶음순서: N」 = 시작 · 결과 표 순서(작은 것부터 · 없으면 맨 뒤) · 「# 설명: …」 = -h 에 나오는 설명
# 종료 코드: 0 모두 통과 · 1 실패 있음 · 2 준비 오류
# 종류: 시험
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# 맨 위 실행(실행기가 스스로 다시 부른 것 · WSL 안쪽이 아님)에서는 바깥에서 붙인 NO_WSL · AX_RUNNER 를 지운다 — Git Bash 로 새는 길 (#1364)
if [ "${_AX_FROM_RUNNER:-}" != 1 ]; then
  drop="${NO_WSL:+ NO_WSL}${AX_RUNNER:+ AX_RUNNER}"
  [ -z "$drop" ] || echo "바깥의${drop} 은(는) 무시합니다 — Git Bash 로 돌려야 하면 test-scripts.sh --gitbash" >&2
  unset NO_WSL AX_RUNNER
fi
WHAT=all FULL=0 GITBASH=0 ONLY="" WANT_ONLY=0 ONLY_GIVEN=0
SEL=()
for a in "$@"; do [ "$WANT_ONLY" = 0 ] || { ONLY="$a"; WANT_ONLY=0; continue; }; case "$a" in --only) WANT_ONLY=1 ONLY_GIVEN=1 ;; --full) FULL=1 ;; --gitbash) GITBASH=1 ;; -h|--help) HELP=1 ;; *) WHAT="$a"; case " ${SEL[*]:-} " in *" $a "*) ;; *) SEL+=("$a") ;; esac ;; esac; done
[ "${HELP:-0}" = 1 ] && WHAT=-h     # -h 가 있으면 도움말 우선
[ "$WANT_ONLY" = 0 ] && { [ "$ONLY_GIVEN" = 0 ] || [ -n "$ONLY" ]; } || { echo "ERROR: --only 뒤에 사례 함수 이름을 적으세요" >&2; exit 2; }
bundles() {   # tests/ 의 묶음 이름 — 「묶음순서」 작은 것부터 · 같거나 없으면 이름순
  local f b n
  for f in "$HERE"/tests/*.sh; do
    b="${f##*/}"; b="${b%.sh}"
    [ "$b" != common ] && [ -f "$f" ] || continue
    n="$(sed -n 's/^# 묶음순서: *\([0-9][0-9]*\).*/\1/p' "$f")"; n="${n%%$'\n'*}"
    echo "${n:-999999} $b"
  done | LC_ALL=C sort -k1,1n -k2,2 | cut -d' ' -f2
}
BUNDLES="$(bundles | tr '\n' ' ')"
case "$WHAT" in
  -h|--help)   # awk 한 번으로 출력 — 여러 번 나눠 쓰면 파이프가 먼저 닫힐 때(| head) Git Bash 에서 멈춤
    FILES=("$0"); for b in $BUNDLES; do FILES+=("$HERE/tests/$b.sh"); done
    awk 'FNR == 1 { n++; if (n == 2) print "\n묶음:"; if (n > 1) { b = FILENAME; sub(/.*\//, "", b); sub(/\.sh$/, "", b); print "  " b }; head = 1; next }
      n == 1 { if (!/^#/) head = 0; if (head) { sub(/^# ?/, ""); print }; next }
      sub(/^# 설명: /, "      ")' "${FILES[@]}"
    exit 0 ;;
esac
# 이름을 모두 확인한 뒤에야 돌린다 — 모르는 이름이 하나라도 있으면 아무것도 안 돌림(앞 이름을 덮어써 마지막 묶음만 돌고 통과로 읽히던 #764 의 목적 · #959)
# 이름 하나로 준 all 은 전체 · 이름이 여럿일 때 all 은 묶음 이름이 아니므로 모르는 이름처럼 거절(순서 무관 — 전체가 도는 일을 막음)
if [ "${#SEL[@]}" -gt 0 ] && ! { [ "${#SEL[@]}" = 1 ] && [ "${SEL[0]}" = all ]; }; then
  for a in "${SEL[@]}"; do
    case "$a" in *[[:space:]]*) echo "ERROR: 알 수 없는 묶음: $a" >&2; exit 2 ;; esac
    case " $BUNDLES " in *" $a "*) ;; *) echo "ERROR: 알 수 없는 묶음: $a" >&2; exit 2 ;; esac
  done
fi
# 동시에 돌리는 경우: 전체 · 묶음 이름 둘 이상 (중복을 걷어내 한 개면 그 묶음만 지금처럼)
MULTI=0; RUNLIST="$BUNDLES"
if [ "$WHAT" = all ]; then MULTI=1
elif [ "${#SEL[@]}" -gt 1 ]; then MULTI=1; RUNLIST="${SEL[*]}"
elif [ "$WHAT" != -h ]; then WHAT="${SEL[0]}"; fi
if [ -n "$ONLY" ] && [ "$WHAT" != -h ]; then
  [ "$MULTI" = 0 ] || { echo "ERROR: --only 는 묶음 이름 하나와 함께 씁니다" >&2; exit 2; }
  CASES="$(sed -n 's/^\(t_[A-Za-z0-9_-]*\)().*/\1/p' "$HERE/tests/$WHAT.sh")"
  grep -qxF -- "$ONLY" <<< "$CASES" || { echo "ERROR: $WHAT 묶음에 없는 사례: $ONLY — 있는 이름:" >&2; printf '  %s\n' $CASES >&2; exit 2; }
fi
# 동시 수 (#1395) — 준 값이 1 이상의 숫자면 그 값 · 아니면 기본 4(코어가 더 적으면 코어 수). 아래 함수 줄은 tool-tests.sh 에도 똑같이 있다 — 함께 고친다(다르면 brief 묶음이 실패)
default_jobs() { local n; if [[ "${1:-}" =~ ^[1-9][0-9]*$ ]]; then echo "$1"; else n="$(nproc 2>/dev/null || echo "${NUMBER_OF_PROCESSORS:-4}")"; if [ "$n" -lt 4 ]; then echo "$n"; else echo 4; fi; fi; }
JOBS="$(default_jobs "${TEST_SCRIPTS_JOBS:-}")"

# WSL 이 있으면 같은 폴더를 WSL 에서 실행 (#448 · 「실행: …」 한 줄 · 없거나 --gitbash 면 Git Bash 그대로 · 환경 실패면 Git Bash 로 다시)
# 묶음 하나씩 정한다 — 전체(all)는 여기서 정하지 않고 아래 묶음마다(나머지는 WSL · Windows 전용 묶음 release(빌드 사례만) 는 Git Bash · 동시)
# shellcheck disable=SC1091
. "$HERE/wsl-run.sh" || exit 2
[ "$GITBASH" = 0 ] || wsl_force_gitbash || exit 0     # --gitbash (#1011) — 안쪽 표시는 여기서만 정함 · 하위 묶음이 환경으로 물려받음
# 묶음 하나를 돌릴 때(#1012) — 실행 환경(--gitbash 가 정해진 뒤)을 열쇠에 넣으려고 WSL 로 넘기기 전에 둔다.
#  저장해 둔 결과 재사용 · 시험 장부 한 줄. tool-tests.sh 가 부른 것(TEST_SCRIPTS_INNER=1) · WSL 안(AX_RUNNER)에서는 하지 않는다(장부 줄이 두 번 남지 않게).
# 같은 열쇠(실행 환경 · scripts + docs · 작업 폴더의 커밋 안 한 변경 포함)로 통과한 저장 결과가 있으면 「(재사용)」 한 줄만 내고 돌지 않는다. 실패한 저장 결과 · --full · TOOL_TESTS_NO_CACHE=1 은 다시 돈다. 부른 곳은 TEST_CALLER(기본 직접).
# 레포 루트가 scripts/ 의 바로 위가 아니면(레포 밖 사본) 저장 결과를 쓰지 않는다 — 고치기 전 코드에서 실패하는지 보는 사본 시험이 가려지지 않게.
if [ "$MULTI" = 0 ] && [ "$WHAT" != -h ] && [ -z "${TEST_SCRIPTS_INNER:-}" ] && [ -z "${AX_RUNNER:-}" ] && [ -f "$HERE/test-cache.sh" ]; then   # test-cache.sh 가 없는 사본(일부만 복사한 시험 레포)은 재사용 · 장부 없이 돈다
  # shellcheck disable=SC1091
  . "$HERE/test-cache.sh" || exit 2
  ROOT="$(cd "$HERE/.." && pwd)"; TOP="$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)"; CDIR="" KEY=""
  if [ -n "$TOP" ] && [ "$(cd "$TOP" && pwd)" = "$ROOT" ] && [ "$FULL" = 0 ] && [ -z "$ONLY" ]; then
    CDIR="$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)/tool-tests-cache"; KEY="$(tc_work_key "$ROOT")" || KEY=""
  fi
  CF=""; [ -z "$KEY" ] || CF="$(tc_file "$CDIR" branch "$KEY" "$WHAT")"
  LT="$(mktemp -d)" || exit 2; t0=$SECONDS
  if [ -n "$CF" ] && tc_read "$CF" "$LT/p" "$LT/f" && [ ! -s "$LT/f" ]; then
    echo "(재사용) $WHAT — 같은 열쇠 $(basename "$CF" | cut -c8-16) · 통과 $(cat "$LT/p") (저장한 결과 · 다시 돌리려면 TOOL_TESTS_NO_CACHE=1)"
    echo; echo "결과: 통과 $(cat "$LT/p") · 실패 0"
    tc_ledger "${TEST_CALLER:-직접}" "$WHAT" 0 통과 "$(tc_env "$WHAT")" 예; rm -rf "$LT"; exit 0
  fi
  TEST_SCRIPTS_INNER=1 bash "$0" "$@" 2>&1 | tee "$LT/log"; rc=${PIPESTATUS[0]}
  res=통과; [ "$rc" = 0 ] || res=실패
  grep -E '^  ❌ ' "$LT/log" | sed 's/^  ❌ //' | sort -u > "$LT/f"; grep -cE '^  ✅ ' "$LT/log" > "$LT/p"
  if [ -n "$CF" ] && grep -q '^결과: ' "$LT/log" && { [ "$rc" = 0 ] || [ "$rc" = 1 ]; }; then tc_write "$CF" "$LT/p" "$LT/f"; fi
  # git 레포가 아닌 사본(옛 코드 확인용)의 실행은 진짜 장부에 남기지 않음 (#1364)
  [ -z "$TOP" ] && [ -z "${TEST_LEDGER_FILE:-}" ] || tc_ledger "${TEST_CALLER:-직접}" "$WHAT${ONLY:+:$ONLY}" "$((SECONDS - t0))" "$res" "$(tc_log_env "$LT/log")" 아니오
  rm -rf "$LT"; exit "$rc"
fi

if [ "$MULTI" = 0 ]; then
  if wsl_windows_only "$WHAT"; then
    [ -n "${AX_RUNNER:-}" ] || { export AX_RUNNER=gitbash; ! _wsl_platform || echo "실행: Git Bash (Windows 전용 묶음: $WHAT)" >&2; }
  else
    wsl_dispatch "$HERE/.." scripts/test-scripts.sh "$@"
  fi
fi

REAL_LEDGER="${TEST_LEDGER_FILE:-}"   # common.sh 가 시험용 장부로 바꾸기 전 값 — 하위 묶음 실행(전체 · 여럿)은 진짜 장부에 남김 (#1012)
REAL_GATELOG="${GATE_LOG_FILE:-}"     # 장부 자리는 기록 파일(GATE_LOG_FILE) 옆이라 이것도 되돌려야 함 — 안 그러면 장부 줄이 시험 임시 폴더로 감 (#1035)
# shellcheck disable=SC1091
export _AX_FROM_RUNNER=1   # common.sh 는 이 표시가 없으면 멈춘다 (#1364)
. "$HERE/tests/common.sh" || exit 2

# 전체(all) · 묶음 이름 여럿은 묶음을 동시에 돌린다(#266 · #959) — 묶음마다 자기 임시 폴더 · 가짜 gh · 가짜 레포를 쓰고 git 전역 설정 · 고정 경로를 공유하지 않는다.
# 동시 수는 TEST_SCRIPTS_JOBS(1 이면 차례로) · 묶음 안의 사례는 쪼개지 않는다 · 출력은 묶음 순서대로 한 덩어리씩.
# 한 묶음이라도 실패(종료 코드 ≠ 0 · 결과 줄 없음)하면 전체 실패. 묶음 하나만 지정하면 지금처럼 그 묶음만 차례로 실행.
if [ "$MULTI" = 1 ]; then
  mkdir -p "$W/par"; T0=$SECONDS
  for b in $RUNLIST; do
    while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n 2>/dev/null || true; done
    ( s=$SECONDS; if [ -n "$REAL_LEDGER" ]; then export TEST_LEDGER_FILE="$REAL_LEDGER"; else unset TEST_LEDGER_FILE; fi; if [ -n "$REAL_GATELOG" ]; then export GATE_LOG_FILE="$REAL_GATELOG"; else unset GATE_LOG_FILE; fi; bash "$0" "$b" $([ "$FULL" = 1 ] && echo --full) > "$W/par/$b.log" 2>&1; echo "$? $((SECONDS-s))" > "$W/par/$b.rc" ) &
  done
  wait
  TP=0 TF=0 TS=0; ROWS=()
  for b in $RUNLIST; do
    cat "$W/par/$b.log"
    read -r rc sec < "$W/par/$b.rc" 2>/dev/null || { rc=2; sec=0; }
    res="$(grep -E '^결과: 통과 [0-9]+ · 실패 [0-9]+' "$W/par/$b.log" | tail -1)"
    if [[ "$res" =~ 통과\ ([0-9]+)\ ·\ 실패\ ([0-9]+) ]]; then p="${BASH_REMATCH[1]}"; f="${BASH_REMATCH[2]}"; else p=0; f=1; fi
    [ "$rc" = 0 ] || [ "$f" -gt 0 ] || f=1     # 결과 줄은 통과인데 종료 코드가 실패면 실패로 센다
    sk=0; [[ "$res" =~ 기본\ 제외\ ([0-9]+) ]] && sk="${BASH_REMATCH[1]}"
    TP=$((TP+p)); TF=$((TF+f)); TS=$((TS+sk))
    ROWS+=("$(printf '  %-9s 통과 %-4s 실패 %-3s 기본 제외 %-3s %5ss' "$b" "$p" "$f" "$sk" "$sec")")
  done
  echo; echo "묶음별 결과 ($([ "$FULL" = 1 ] && echo --full || echo 기본) · $(case "$JOBS" in 1) echo 차례로 ;; *) echo "동시 실행 최대 $JOBS" ;; esac) · 전체 $((SECONDS-T0))초):"; printf '%s\n' "${ROWS[@]}"
  echo; echo "결과: 통과 $TP · 실패 $TF$([ "$TS" -gt 0 ] && echo " · 기본 제외 $TS (--full 에서 실행)")"
  [ "$TF" = 0 ]; exit $?
fi

# 묶음 하나 — 그 묶음 파일 → bundle_<묶음>
# shellcheck disable=SC1090
. "$HERE/tests/$WHAT.sh" || exit 2
if [ -n "$ONLY" ]; then before=$FAIL; "$ONLY"; else "bundle_$WHAT"; fi
SK=0; [ ! -f "$SKIPF" ] || SK="$(wc -l < "$SKIPF" | tr -d ' ')"
if declare -F counted >/dev/null; then   # 하위 셸에서 센 것까지 (#1364) · 못 세면 실패
  p="$(counted pass)"; f="$(counted fail)"
  if [ -d "$CNTD" ] && [ -f "$CNTOK" ]; then PASS="$p"; FAIL="$f"
  else echo "  ❌ 사례 수를 세지 못함 — 실패로 끝냅니다"; [ "$PASS" -ge "$p" ] || PASS="$p"; [ "$FAIL" -ge "$f" ] || FAIL="$f"; FAIL=$((FAIL+1)); fi
fi
[ -z "$ONLY" ] || [ $((PASS + FAIL)) -gt 0 ] || { echo "  ❌ 돈 사례가 없음: $ONLY"; FAIL=1; }
echo; echo "결과: 통과 $PASS · 실패 $FAIL$([ "$SK" -gt 0 ] && echo " · 기본 제외 $SK (--full 에서 실행)")${ONLY:+ (사례 하나: $ONLY — 묶음을 통과한 것이 아님)}"
[ "$FAIL" = 0 ]
