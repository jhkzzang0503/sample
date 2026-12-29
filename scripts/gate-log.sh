#!/usr/bin/env bash
# 잡은 것 기록 (#891) — 멈추는 도구가 검사 · 장치로 멈췄을 때 PC 기록 파일에 한 줄씩 덧붙이고, 도구 · 검사별 건수를 표로 본다.
# 두어 주 뒤 「어느 단계가 실제로 무엇을 잡았나」를 세어 뺄 단계를 사람이 고르는 근거다(세기만 한다 — 단계를 빼지 않음).
#
#   bash scripts/gate-log.sh add <도구> <검사> <이슈 번호 또는 -> <막음|확인 필요> <한 줄 사유> [--once]
#       <작업 폴더 자리>/gate-log.tsv 에 탭으로 나눈 한 줄을 덧붙인다: 날짜(한국) · 도구 · 검사 · #이슈 · 결과 · 사유
#       --once : 오늘 같은 줄(도구 · 검사 · 이슈 · 결과 · 사유가 같음)이 이미 있으면 더하지 않는다(카드를 볼 때마다 불리는 곳용)
#       사유는 한 줄 · 100자까지로 줄인다. 명령 전체 · 환경 변수 · 비밀값은 받는 쪽(부르는 곳)이 넘기지 않는다.
#       기록을 못 써도 경고 한 줄만 내고 종료 0 — 부른 도구의 결과 · 종료 코드를 바꾸지 않는다.
#   bash scripts/gate-log.sh table [--since YYYY-MM-DD]
#       도구 · 검사 · 결과별 건수 표(많은 순). 기록이 없으면 「기록 없음」. 종료 0 (인자 오류만 2)
#   bash scripts/gate-log.sh ledger add <부른 곳> <묶음> <초> <통과|실패> <WSL|Git Bash|Git Bash(지정)|Git Bash(자동)> <예|아니오>   (#1012 시험 장부)
#       <작업 폴더 자리>/test-ledger.tsv(gate-log.tsv 옆 · 시험용 TEST_LEDGER_FILE)에 탭 7칸 한 줄: 날짜(한국) · 부른 곳 · 묶음 · 초 · 통과|실패 · 실행 환경 · 재사용(예|아니오)
#       test-scripts.sh · tool-tests.sh 가 시험이 끝날 때 스스로 남긴다 — 사람 · AI 가 손으로 더하지 않는다. 못 써도 경고만 · 종료 0.
#   bash scripts/gate-log.sh ledger table [--since YYYY-MM-DD]
#       묶음별 실행 수 · 재사용 수 · 시간 합(실행한 것만) · 실패 수 (시간 합 많은 순). 기록이 없으면 「기록 없음」. 종료 0 (인자 오류만 2)
#   기록 파일을 바꾸려면 GATE_LOG_FILE=<경로>(시험용) · 원래 자리는 gh-lib.sh gh_wt_base (WORKTREE_DIR > ax.worktreeDir > …).
# 종료 코드: add 0(항상) · table 0 · 인자 오류 2 (ledger 도 같음)
set -u
export LC_ALL=C.UTF-8   # 한글을 글자 단위로 자르려고(바이트로 자르면 깨짐)
HERE="$(cd "$(dirname "$0")" 2>/dev/null && pwd)" || exit 0
# 종류: 안쪽

log_file() {   # 기록 파일 경로 — 못 정하면 1
  [ -z "${GATE_LOG_FILE:-}" ] || { printf '%s\n' "$GATE_LOG_FILE"; return 0; }
  local common main base d
  # 이 스크립트가 git 없는 임시 사본(pr.sh 가 푼 prod 판 scripts/)이면 HERE 에서는 레포를 못 찾는다 — 실행한 폴더(PWD)의 레포로 한 번 더 (#1029).
  # PWD 의 레포는 이 도구(scripts/gate-log.sh)가 든 레포일 때만 쓴다 — 다른 레포의 작업 폴더 자리에 쓰지 않으려고.
  for d in "$HERE" "$PWD"; do
    common="$(git -C "$d" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || continue
    main="${common%/.git}"; [ "$main" != "$common" ] || continue
    [ "$d" = "$HERE" ] || [ -f "$main/scripts/gate-log.sh" ] || continue
    base="$( . "$HERE/gh-lib.sh" >/dev/null 2>&1 && gh_wt_base "$main" 2>/dev/null )" && [ -n "$base" ] || continue
    printf '%s/gate-log.tsv\n' "$base"; return 0
  done
  return 1
}
ledger_file() { [ -z "${TEST_LEDGER_FILE:-}" ] || { printf '%s\n' "$TEST_LEDGER_FILE"; return 0; }; local f; f="$(log_file)" || return 1; printf '%s/test-ledger.tsv\n' "$(dirname "$f")"; }
kst_now() { date -u -d '9 hours' '+%Y-%m-%d %H:%M' 2>/dev/null || date '+%Y-%m-%d %H:%M'; }
clean() {   # 탭 · 줄바꿈 → 공백 · 앞뒤 공백 제거 · $2 자까지
  local s="${1//$'\t'/ }"; s="${s//$'\r'/ }"; s="${s//$'\n'/ }"
  s="$(printf '%s' "$s" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"   # 한글이 잘리지 않게 sed 로 다듬음
  printf '%s' "${s:0:$2}"
}

sub="${1:-}"; [ $# -gt 0 ] && shift
case "$sub" in
  add)
    ONCE=0; A=()
    for a in "$@"; do case "$a" in --once) ONCE=1 ;; *) A+=("$a") ;; esac; done
    [ "${#A[@]}" -ge 5 ] || { echo "사용법: gate-log.sh add <도구> <검사> <이슈 번호 또는 -> <막음|확인 필요> <사유> [--once]" >&2; exit 2; }
    tool="$(clean "${A[0]}" 30)"; chk="$(clean "${A[1]}" 40)"; iss="${A[2]#\#}"; res="$(clean "${A[3]}" 10)"; why="$(clean "${A[4]}" 100)"
    case "$iss" in ''|*[!0-9]*) iss="-" ;; esac
    case "$res" in 막음|"확인 필요") ;; *) echo "사용법: 결과는 막음 또는 확인 필요" >&2; exit 2 ;; esac
    [ -n "$tool" ] && [ -n "$chk" ] || exit 2
    f="$(log_file)" || { echo "주의: 잡은 것 기록의 자리를 정하지 못해 남기지 않음" >&2; exit 0; }
    now="$(kst_now)"; row="$(printf '%s\t%s\t%s\t#%s\t%s\t%s' "${now}" "$tool" "$chk" "$iss" "$res" "$why")"
    if [ "$ONCE" = 1 ] && [ -f "$f" ]; then
      rest="${row#*$'\t'}"   # 날짜 · 시각을 뺀 나머지
      day="${now%% *}"
      if awk -F'\t' -v d="$day" -v rest="$rest" '{ r=$2; for (i=3;i<=NF;i++) r=r "\t" $i; if (substr($1,1,10) == d && r == rest) { f=1; exit } } END { exit f ? 0 : 1 }' "$f" 2>/dev/null; then exit 0; fi
    fi
    { mkdir -p "$(dirname "$f")" && printf '%s\n' "$row" >> "$f"; } 2>/dev/null || echo "주의: 잡은 것 기록을 남기지 못함($f) — 도구 결과는 그대로" >&2
    exit 0 ;;
  table)
    SINCE=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --since) [ $# -ge 2 ] && [[ "$2" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { echo "--since 뒤에 날짜(YYYY-MM-DD)를 적으세요" >&2; exit 2; }; SINCE="$2"; shift 2 ;;
        *) echo "알 수 없는 인자: $1" >&2; exit 2 ;;
      esac
    done
    f="$(log_file)" || { echo "잡은 것 기록의 자리를 정하지 못함"; exit 0; }
    [ -s "$f" ] || { echo "기록 없음 ($f)"; exit 0; }
    out="$(awk -F'\t' -v since="$SINCE" 'NF >= 5 && (since == "" || substr($1,1,10) >= since) { k=$2 "\t" $3 "\t" $5; n[k]++; if (first == "" || $1 < first) first=substr($1,1,10); if ($1 > last) last=substr($1,1,10); total++ }
      END { if (!total) exit 3; for (k in n) printf "%d\t%s\n", n[k], k; printf "#range\t%s\t%s\t%d\n", first, last, total }' "$f")"; rc=$?
    [ "$rc" = 0 ] && [ -n "$out" ] || { echo "기록 없음${SINCE:+ ($SINCE 이후)}"; exit 0; }
    rng="$(printf '%s\n' "$out" | grep '^#range' | cut -f2-)"; IFS=$'\t' read -r d1 d2 tot <<< "$rng"
    echo "잡은 것 기록 — ${d1} ~ ${d2} · 모두 ${tot}건${SINCE:+ (--since $SINCE)}"
    printf '%s\n' "건수	도구	검사	결과"
    printf '%s\n' "$out" | grep -v '^#range' | LC_ALL=C sort -t$'\t' -k1,1nr -k2,2 -k3,3
    exit 0 ;;
  ledger)
    lsub="${1:-}"; [ $# -gt 0 ] && shift
    case "$lsub" in
      add)
        [ $# -eq 6 ] || { echo "사용법: gate-log.sh ledger add <부른 곳> <묶음> <초> <통과|실패> <WSL|Git Bash> <예|아니오>" >&2; exit 2; }
        who="$(clean "$1" 30)"; bun="$(clean "$2" 30)"; sec="$3"; res="$4"; env_="$5"; reu="$6"
        [[ "$sec" =~ ^[0-9]+$ ]] || { echo "사용법: 초는 숫자" >&2; exit 2; }
        case "$res" in 통과|실패) ;; *) echo "사용법: 결과는 통과 또는 실패" >&2; exit 2 ;; esac
        case "$env_" in WSL|"Git Bash"|"Git Bash(지정)"|"Git Bash(자동)") ;; *) echo "사용법: 실행 환경은 WSL 또는 Git Bash" >&2; exit 2 ;; esac
        case "$reu" in 예|아니오) ;; *) echo "사용법: 재사용은 예 또는 아니오" >&2; exit 2 ;; esac
        [ -n "$who" ] && [ -n "$bun" ] || exit 2
        f="$(ledger_file)" || { echo "주의: 시험 장부의 자리를 정하지 못해 남기지 않음" >&2; exit 0; }
        { mkdir -p "$(dirname "$f")" && printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(kst_now)" "$who" "$bun" "$sec" "$res" "$env_" "$reu" >> "$f"; } 2>/dev/null || echo "주의: 시험 장부를 남기지 못함($f) — 시험 결과는 그대로" >&2
        exit 0 ;;
      table)
        SINCE=""
        while [ $# -gt 0 ]; do
          case "$1" in
            --since) [ $# -ge 2 ] && [[ "$2" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { echo "--since 뒤에 날짜(YYYY-MM-DD)를 적으세요" >&2; exit 2; }; SINCE="$2"; shift 2 ;;
            *) echo "알 수 없는 인자: $1" >&2; exit 2 ;;
          esac
        done
        f="$(ledger_file)" || { echo "시험 장부의 자리를 정하지 못함"; exit 0; }
        [ -s "$f" ] || { echo "기록 없음 ($f)"; exit 0; }
        out="$(awk -F'\t' -v since="$SINCE" 'NF >= 7 && (since == "" || substr($1,1,10) >= since) { b=$3; total++
            if ($7 == "예") re[b]++; else { run[b]++; sec[b] += $4 }
            if ($5 == "실패") fl[b]++; seen[b] = 1
            if (first == "" || $1 < first) first = substr($1,1,10); if (substr($1,1,10) > last) last = substr($1,1,10) }
          END { if (!total) exit 3; for (b in seen) printf "%s\t%d\t%d\t%d\t%d\n", b, run[b], re[b], sec[b], fl[b]; printf "#range\t%s\t%s\t%d\n", first, last, total }' "$f")"; rc=$?
        [ "$rc" = 0 ] && [ -n "$out" ] || { echo "기록 없음${SINCE:+ ($SINCE 이후)}"; exit 0; }
        IFS=$'\t' read -r d1 d2 tot <<< "$(printf '%s\n' "$out" | grep '^#range' | cut -f2-)"
        echo "시험 장부 — ${d1} ~ ${d2} · 모두 ${tot}건${SINCE:+ (--since $SINCE)}"
        printf '%s\n' "묶음	실행	재사용	시간 합(초)	실패"
        printf '%s\n' "$out" | grep -v '^#range' | LC_ALL=C sort -t$'\t' -k4,4nr -k1,1
        exit 0 ;;
      *) echo "사용법: gate-log.sh ledger add|table (-h 로 사용법)" >&2; exit 2 ;;
    esac ;;
  -h|--help|"") sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "알 수 없는 명령: $sub (-h 로 사용법)" >&2; exit 2 ;;
esac
