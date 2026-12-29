# 시험 묶음 brief — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh brief 로
# shellcheck shell=bash
# 묶음순서: 40
# 설명: review 브리핑 참고 줄 — prod 머지 · PROD 태그 없음 (해당 있을 때만) · 카드의 prod 충돌 표시 · 배경 다듬기
# 설명: 브리핑의 PR · HEAD에 승인과 머지가 연결되는지 확인
# 설명: approve --merge 뒤 「다음:」 안내 — qa: QAS 릴리스(요청 시) · next prod-pr / prod: PROD 릴리스(요청 시) · 배포 완료 처리 · next close (#292)
# 설명: prod 머지 뒤 qa · dev 동기화(#667) — 내용 변경 0 만 머지 · 이미 포함이면 PR 없음 · 내용 변경 · 충돌 판정은 보고만 (실제 git · 가짜 gh)
# 설명: prod 여러 장 한 명령(#1093) — 동기화는 끝에 한 번 · 가운데 실패하면 앞 것까지만 동기화 · 짝 · 순서 · 로그인 확인은 한 번 · 바깥에서 건너뛰기 불가 (실제 git · 가짜 gh)
# 설명: prod 머지(#243) — 이슈 작업 폴더 · 브랜치를 남김 · --dry-run 에 정리 예정 없음 · 미커밋 변경은 경고만 · conflict/ 점검 · 삭제는 그대로 (실제 worktree · 가짜 gh)
# 설명: 기존 시험 지움 · 고침(#698) — test-change.sh 글 비교(지움 · 고침 · 더하기만 · 안 건드림 · 분기 뒤 prod 사례) · 카드 🟡 · 건드린 PR 에서만 부름 · pr.sh 안내 · 막지 않음 (실제 git · 가짜 gh)
# 설명: dev 판 시험(#920) — dev 판 도구 경로만으로 바뀐 묶음을 한 번 더 · 앱 파일은 안 보임 · 못 읽으면 「확인 못 함」 · 새 실패도 막지 않음 · 같은 도구 상태는 재사용 · pr.sh 본문 줄 (실제 git · 가짜 실행기)
# ============================================================ brief
t_brief() {
  echo "[brief] 브리핑 참고 줄 — prod 머지 · PROD 태그 없음"
  mkrepo br || { bad "시험 레포 준비 실패"; return; }
  local R="$W/br/work"; cd "$R" || return
  # shellcheck disable=SC1091
  . scripts/gh-lib.sh 2>/dev/null || { bad "gh-lib.sh 를 불러오지 못함"; return; }
  git checkout -q prod; git tag -a PROD-20261201-01 -m p; git push -q origin PROD-20261201-01
  git commit -q --allow-empty -m "#12 다른 변경"; git commit -q --allow-empty -m "#5 변경"; git commit -q --allow-empty -m "#12 추가"; git commit -q --allow-empty -m "머지 아님 제목"
  git push -q origin prod
  check "태그 없는 이슈 → #5 #12 (번호순 · 중복 한 번)" 0 "#5 #12" "" -- gh_prod_untagged
  cd "$HERE" || true
}

t_approval() {
  echo "[brief] 브리핑 대상과 승인 · 머지 연결"
  mkrepo approval || { bad "승인 시험 레포 준비 실패"; return; }
  local work="$W/approval/work" stub="$W/approval/stub" sha other
  other=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
  mkdir -p "$stub"
  branch "$work" issue/41-demo prod docs/a.md "#41 문서" || { bad "시험 브랜치 준비 실패"; return; }   # 승인 재확인(#502)은 실제 커밋이 필요
  sha="$(git -C "$work" rev-parse origin/issue/41-demo)"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/"*"/pulls/43/reviews")
    if [[ " $* " != *" event=APPROVE "* ]]; then [ -n "${STUB_REVIEWS:-}" ] && { printf '%b\n' "$STUB_REVIEWS"; exit 0; }; exit 1; fi   # 읽기(GET) — 리뷰 목록 줄(작성자 \t 상태 \t commit) · 판정은 review.sh 가 한다(#943)
    [[ " $* " == *" commit_id=$STUB_HEAD "* ]] || exit 1
    echo APPROVE >> "${STUB_CALLS:-/dev/null}"
    echo "리뷰 SHA 확인" >&2 ;;
  "api repos/"*) echo maintain ;;   # 로컬 origin 으로 바뀐 주소(insteadOf)도 받음
  "pr view")
    [ "$3" = 43 ] || exit 1
    case "$*" in
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_HEAD" ;;
      *state,headRefOid*) printf '%s\t%s\n' "${STUB_VIEWSTATE:-OPEN}" "${STUB_VIEWHEAD:-$STUB_HEAD}" ;;   # 머지 일시 오류 뒤 다시 읽기(#943)
      *comments*) printf '%b\n' "${STUB_COMMENTS:-}" ;;   # 줄: 작성자 \t 본문(#943)
      *) printf '%s\t%s\t%s\tissue/41-demo\t%s\tfalse\t제목\n' "${STUB_STATE:-OPEN}" "${STUB_BASE:-qa}" "${STUB_AUTHOR:-author}" "$STUB_HEAD" ;;
    esac ;;
  "pr comment") echo COMMENT >> "${STUB_CALLS:-/dev/null}" ;;
  "pr merge")
    echo MERGE >> "${STUB_CALLS:-/dev/null}"
    [ -z "${STUB_MERGE_ERR:-}" ] || [ "$(grep -c MERGE "${STUB_CALLS:-/dev/null}")" -gt "${STUB_MERGE_FAILS:-99}" ] || { echo "$STUB_MERGE_ERR" >&2; exit 1; }   # STUB_MERGE_FAILS 번 실패한 뒤 성공
    [[ " $* " == *" --match-head-commit $STUB_HEAD "* ]] || exit 1 ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git config url."$W/approval/origin.git".insteadOf https://github.com/test/sample.git
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH" STUB_HEAD="$sha"
    # (#1404) 승인 직전 재확인은 복사본으로 옮기지 않는다 — WSL 이 있는 PC 처럼 차려 놓고 실제 승인을 돌려 wsl.exe 를 한 번도 부르지 않는지 본다
    printf '#!/bin/sh\necho "$*" >> "%s/approval/wsl.log"\n[ "$1" = -l ] && { echo Ubuntu; exit 0; }\nexit 0\n' "$W" > "$stub/wsl.exe"; chmod +x "$stub/wsl.exe"; echo "ok Ubuntu" > "$W/approval/wsl-probe"
    check "동일 PR · HEAD → 승인 · 머지" 0 "머지 완료" "WSL 복사본" -- env -u AX_RUNNER WSL_EXE="$stub/wsl.exe" WSL_PROBE_FILE="$W/approval/wsl-probe" WSL_COPY_GH="$stub/gh" bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    [ ! -s "$W/approval/wsl.log" ] && ok "(#1404) 승인 · 직전 재확인(혼입 · 보안)은 Git Bash 에서 — wsl.exe 호출 0" || bad "(#1404) 승인 중에 wsl.exe 를 부름" "$(cat "$W/approval/wsl.log")"
    check "(#1404) 같은 차림에서 카드 만들기(brief)는 복사본으로 가려 함 — 위 시험의 차림이 실제로 듣는다는 확인" 0 "" "" -- env -u AX_RUNNER WSL_EXE="$stub/wsl.exe" WSL_PROBE_FILE="$W/approval/wsl-probe" WSL_COPY_GH="$stub/gh" WSL_COPY_URL=x bash -c 'bash scripts/review.sh brief 41 --dialog questions >/dev/null 2>&1; exit 0'
    [ -s "$W/approval/wsl.log" ] && ok "(#1404) 카드 만들기는 wsl.exe 를 부름(차림 확인)" || bad "(#1404) 차림이 듣지 않음 — 위 「호출 0」 이 증명이 아님"
    check "다른 HEAD → 승인 전 중단" 1 "다시 브리핑" "리뷰 SHA 확인" -- bash scripts/review.sh approve qa pr:43 --head "$other" --merge
    check "브리핑 PR 대신 다른 PR 탐색 금지" 1 "다시 브리핑" "리뷰 SHA 확인" -- env STUB_STATE=CLOSED bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    check "대상 브랜치 변경 → 승인 전 중단" 1 "다시 브리핑" "리뷰 SHA 확인" -- env STUB_BASE=prod bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    check "브리핑 없이 이슈 번호 승인 금지" 2 "브리핑의 승인 대상" "" -- bash scripts/review.sh approve qa 41 --merge
    # 머지 일시 오류 재시도 · 승인 기록 중복 방지 (#943) — 대기 0 · 호출 횟수를 STUB_CALLS 에 남김
    export MERGE_RETRY_WAIT=0 STUB_CALLS="$W/approval/calls"
    : > "$STUB_CALLS"
    check "(정상 #943) 머지가 502 로 실패해도 다시 읽으니 같은 HEAD 로 머지됨 → 성공으로 이어 감" 0 "이미 머지됨" "" -- env STUB_MERGE_ERR="HTTP 502: Bad Gateway" STUB_VIEWSTATE=MERGED bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    : > "$STUB_CALLS"
    check "(예외 #943) 일시 오류가 계속되고 머지 안 됨 → 정한 횟수(4) 뒤 「머지 실패」 멈춤" 1 "머지 실패 — 보고하고 멈춤" "" -- env STUB_MERGE_ERR="Merge already in progress" STUB_VIEWSTATE=OPEN bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    [ "$(grep -c MERGE "$STUB_CALLS")" = 4 ] && ok "(예외 #943) 머지 시도 4회에서 멈춤" || bad "(예외 #943) 머지 시도 횟수" "$(cat "$STUB_CALLS")"
    : > "$STUB_CALLS"
    check "(예외 #943) 다른 HEAD 로 머지돼 있으면 성공으로 보지 않음" 1 "머지 실패 — 보고하고 멈춤" "" -- env STUB_MERGE_ERR="HTTP 502: Bad Gateway" STUB_VIEWSTATE=MERGED STUB_VIEWHEAD="$other" bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    : > "$STUB_CALLS"
    check "(예외 #943) 일시 오류가 아닌 실패(충돌 등)는 다시 시도하지 않고 멈춤" 1 "머지 실패 — 보고하고 멈춤" "" -- env STUB_MERGE_ERR="Pull request is not mergeable" bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    [ "$(grep -c MERGE "$STUB_CALLS")" = 1 ] && ok "(예외 #943) 일시 오류가 아니면 머지 시도 1회" || bad "(예외 #943) 시도 횟수" "$(cat "$STUB_CALLS")"
    : > "$STUB_CALLS"
    check "(정상 #943) 자기 PR · 같은 HEAD 승인 기록이 있으면 다시 쓰지 않음" 0 "이미 있음" "" -- env STUB_AUTHOR=reviewer STUB_COMMENTS="reviewer\t릴리스 담당 승인 (reviewer · 2026-12-21 10:00) — 자기 PR 이라 리뷰 승인 대신 기록 · HEAD $sha" bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    [ ! -s <(grep COMMENT "$STUB_CALLS") ] && ok "(정상 #943) 승인 기록 댓글을 새로 달지 않음" || bad "(정상 #943) 댓글이 또 달림" "$(cat "$STUB_CALLS")"
    : > "$STUB_CALLS"
    check "(정상 #943) 자기 PR · 다른 HEAD 의 기록만 있으면 새로 기록" 0 "댓글로 승인 기록" "" -- env STUB_AUTHOR=reviewer STUB_COMMENTS="reviewer\t릴리스 담당 승인 (reviewer · 2026-12-21 10:00) — 기록 · HEAD $other" bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    grep -q COMMENT "$STUB_CALLS" && ok "(정상 #943) 새 HEAD 는 승인 기록을 씀" || bad "(정상 #943) 기록 안 씀" "$(cat "$STUB_CALLS")"
    : > "$STUB_CALLS"
    check "(정상 #943) 자기 PR · 같은 문구 · 같은 HEAD 여도 작성자가 다른 계정이면 새로 기록" 0 "댓글로 승인 기록" "" -- env STUB_AUTHOR=reviewer STUB_COMMENTS="someone\t릴리스 담당 승인 (reviewer · 2026-12-21 10:00) — 자기 PR 이라 리뷰 승인 대신 기록 · HEAD $sha" bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    grep -q COMMENT "$STUB_CALLS" && ok "(정상 #943) 다른 계정의 같은 문구는 내 기록으로 안 셈" || bad "(정상 #943) 다른 계정 문구를 내 기록으로 셈" "$(cat "$STUB_CALLS")"
    : > "$STUB_CALLS"
    check "(정상 #943) 타인 PR · 같은 HEAD 의 내 승인이 이미 있으면 다시 승인하지 않음" 0 "이미 있음" "" -- env STUB_REVIEWS="reviewer\tAPPROVED\t$sha" bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    ! grep -q APPROVE "$STUB_CALLS" && ok "(정상 #943) 리뷰 승인을 또 달지 않음" || bad "(정상 #943) 승인이 또 달림" "$(cat "$STUB_CALLS")"
    local rv rvn
    for rv in "reviewer\tAPPROVED\t$other|다른 HEAD 의 승인" "reviewer\tDISMISSED\t$sha|취소된(DISMISSED) 승인" "someone\tAPPROVED\t$sha|다른 사람의 승인"; do
      rvn="${rv#*|}"; : > "$STUB_CALLS"
      check "(정상 #943) 타인 PR · $rvn 만 있으면 새로 승인" 0 "승인 완료" "" -- env STUB_REVIEWS="${rv%%|*}" bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
      grep -q APPROVE "$STUB_CALLS" && ok "(정상 #943) $rvn 은 건너뛰지 않고 승인을 씀" || bad "(정상 #943) $rvn 인데 승인을 건너뜀" "$(cat "$STUB_CALLS")"
    done
    : > "$STUB_CALLS"
    check "(정상 #943) 첫 시도 502 · 다시 읽으니 아직 OPEN → 같은 머지를 다시 시도해 두 번째에 성공" 0 "머지 완료" "" -- env STUB_MERGE_ERR="HTTP 502: Bad Gateway" STUB_MERGE_FAILS=1 STUB_VIEWSTATE=OPEN bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    [ "$(grep -c MERGE "$STUB_CALLS")" = 2 ] && ok "(정상 #943) 머지 시도 2회" || bad "(정상 #943) 시도 횟수" "$(cat "$STUB_CALLS")"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/approval/pass"
  ) || { bad "브리핑 대상과 승인 · 머지 연결"; return; }
  PASS="$(cat "$W/approval/pass")"
}

# gh_ 의 stderr 거르기 (#1037) — 경쟁을 잡는 확률 검출(옛 방식은 겹쳐 돌 때 가끔 빈 파일 · 회수를 늘리면 잡을 확률이 올라가고 시간도 는다) · 돌아온 직후 `2>파일` 에 오류가 다 쓰여 있음 · hint 는 걸러지고 오류 · 종료 코드 · stdout 은 그대로 (가짜 gh)
t_ghfilter() {
  echo "[brief] gh_ — 반환 직후 오류 출력 완결(확률 검출) · 거르기 그대로 (#1037)"
  mkrepo ghf || { bad "gh_ 시험 레포 준비 실패"; return; }
  local d="$W/ghf/stub" r="$W/ghf/work" i bad_n=0 out se
  mkdir -p "$d"
  cat > "$d/gh" <<'GHEOF'
#!/usr/bin/env bash
echo "hint: 안내 줄" >&2; echo "HTTP 502: Bad Gateway" >&2; echo "본문 stdout"; exit 7
GHEOF
  chmod +x "$d/gh"
  cat > "$d/w.sh" <<'WEOF'
cd "$1" || exit 2
export GH_LIB_TEST=1 PATH="$2:$PATH"
. scripts/gh-lib.sh
m=0
for _ in $(seq 30); do gh_ pr merge 1 >/dev/null 2>"$2/err$3"; grep -q "502" "$2/err$3" || m=$((m + 1)); done
echo "$m"
WEOF
  # 겹쳐 돌려 부하를 준다 — 옛 방식은 이때 가끔 빈 파일을 읽었다
  for i in 1 2 3 4 5 6 7 8; do bash "$d/w.sh" "$r" "$d" "$i" > "$d/m$i" 2>&1 & done; wait
  for i in 1 2 3 4 5 6 7 8; do [ "$(cat "$d/m$i")" = 0 ] || bad_n=$((bad_n + 1)); done
  [ "$bad_n" = 0 ] && ok "(정상 #1037) gh_ 가 돌아온 직후 2>파일 에 오류가 이미 다 쓰여 있음 (8동시 × 30회)" || bad "(정상 #1037) 돌아온 직후 오류 파일이 빔 — $bad_n 개 실행에서" "$(cat "$d"/m*)"
  out="$(cd "$r" && GH_LIB_TEST=1 PATH="$d:$PATH" bash -c '. scripts/gh-lib.sh; o="$(gh_ pr merge 1 2>"$1/e")"; rc=$?; echo "rc=$rc out=$o"; cat "$1/e"' _ "$d" 2>&1)"
  printf '#!/usr/bin/env bash\necho 성공\nexit 0\n' > "$d/gh0"; chmod +x "$d/gh0"
  se="$(cd "$r" && GH_LIB_TEST=1 PATH="$d:$PATH" bash -c 'set -e; . scripts/gh-lib.sh; GH="$1/gh0"; gh_ pr view 1 >/dev/null; echo 계속됨' _ "$d" 2>&1)"
  grep -qF "계속됨" <<< "$se" && ok "(정상 #1037) set -e 호출자에서 stderr 없는 성공 호출 뒤에도 멈추지 않음" || bad "(정상 #1037) set -e 호출자가 stderr 없는 성공 호출에서 멈춤" "$se"
  grep -qF "rc=7 out=본문 stdout" <<< "$out" && grep -qF "HTTP 502: Bad Gateway" <<< "$out" && ! grep -qF "hint:" <<< "$out" && ok "(정상 #1037) hint 줄은 걸러지고 오류 문구 · 종료 코드 · stdout 은 그대로" || bad "(정상 #1037) 거르기 · 종료 코드 · stdout 이 달라짐" "$out"
}

# merge_retry 단독 (#943) — 마지막 시도 뒤에도 PR 상태를 읽음 · 이미 머지됐고 소스 브랜치가 남았으면 지움 · 못 지우면 알림 (실제 git · 가짜 gh_)
t_mergeretry() {
  echo "[brief] merge_retry — 마지막 읽기 · 소스 브랜치 삭제 확인 (#943)"
  mkrepo mr || { bad "merge_retry 시험 레포 준비 실패"; return; }
  local R="$W/mr/work" cnt="$W/mr/viewcount" mcnt="$W/mr/mergecount"
  local before=$FAIL
  (
    cd "$R" || exit 1
    git checkout -q -b conflict/41-qa && git commit -q --allow-empty -m "#41 임시" && git push -q origin conflict/41-qa || exit 1
    HX="$(git rev-parse HEAD)"
    export GH_LIB_TEST=1; TMP="$W/mr/tmp"; mkdir -p "$TMP"; MERGE_RETRY_WAIT=0
    # shellcheck disable=SC1091
    eval "$(sed -n '/^merge_ok_after() {/,/^}/p;/^merge_retry() {/,/^}/p' "$HERE/review.sh")"
    GH_MERGE_MSG=(); DEL=(--delete-branch); hr=conflict/41-qa; base=qa; iss=41
    gh_repo() { echo test/sample; }
    gh_() {
      case "$1 $2" in
        "pr merge") local m; m="$(cat "$mcnt" 2>/dev/null)"; m="${m:-0}"; echo $((m + 1)) > "$mcnt"
          if { [ "$m" = 0 ] && [ -z "${STUB_FIRSTHARD:-}" ]; } || [ "${STUB_ALLTRANSIENT:-1}" = 1 ]; then echo "HTTP 502: Bad Gateway" >&2; else echo "Pull request is not mergeable" >&2; fi; return 1 ;;
        "pr view") local c; c="$(cat "$cnt" 2>/dev/null)"; c="${c:-0}"; echo $((c + 1)) > "$cnt"
          [ -z "${STUB_NOREAD:-}" ] || return 1
          if [ "$c" -lt "${STUB_OPEN_READS:-0}" ]; then printf 'OPEN\t%s\n' "$HX"; else printf 'MERGED\t%s\n' "${STUB_VIEWHEAD:-$HX}"; fi ;;
        "api -X") [ "${STUB_DELETE_FAIL:-0}" = 1 ] && return 1; git push -q origin --delete "$hr" ;;
        *) return 1 ;;
      esac
    }
    reset() { : > "$cnt"; : > "$mcnt"; }
    reset; MERGE_TRIES=2 STUB_OPEN_READS=1
    merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 0 ] && ok "(정상 #943) 마지막(2번째) 시도 뒤에도 다시 읽어 MERGED 면 성공" || bad "(정상 #943) 마지막 읽기를 안 함 (rc=$rc)"
    [ "$MERGE_DEL_FAIL" = 0 ] && ! git ls-remote --exit-code --heads origin conflict/41-qa >/dev/null 2>&1 && ok "(정상 #943) 이미 머지된 뒤 남은 conflict/ 원격 브랜치(머지한 HEAD 와 같음)를 지움" || bad "(정상 #943) 원격 브랜치가 남음 · 실패 표시" "fail=$MERGE_DEL_FAIL"
    git push -q origin conflict/41-qa 2>/dev/null
    reset; STUB_OPEN_READS=0 STUB_DELETE_FAIL=1; export STUB_DELETE_FAIL
    merge_retry 43 "$HX" >/dev/null
    [ "$MERGE_DEL_FAIL" = 1 ] && ok "(예외 #943) 브랜치를 못 지우면 MERGE_DEL_FAIL=1 (삭제했다고 쓰지 않음)" || bad "(예외 #943) 삭제 실패를 못 알림"
    reset; MERGE_TRIES=2 STUB_OPEN_READS=9; STUB_DELETE_FAIL=0
    merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 1 ] && ok "(예외 #943) 끝까지 OPEN 이면 정한 횟수 뒤 실패" || bad "(예외 #943) 끝까지 OPEN 인데 성공 처리 (rc=$rc)"
    # 502 → OPEN → 2번째 시도는 일시 오류가 아닌 「not mergeable」(그 사이 GitHub 머지가 끝남) → 읽기 MERGED → 성공 (#940 흐름)
    local sl="$W/mr/sleeps"; : > "$sl"
    sleep() { echo "$1" >> "$sl"; }   # 대기 시간을 기록만 한다
    reset; MERGE_TRIES=4 MERGE_RETRY_WAIT=1 STUB_OPEN_READS=1 STUB_ALLTRANSIENT=0
    merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 0 ] && ok "(정상 #943) 다시 시도한 뒤의 일시 오류 아닌 실패도 상태를 읽어 MERGED · 같은 HEAD 면 성공" || bad "(정상 #943) 2번째 시도 실패를 바로 실패로 봄 (rc=$rc)"
    [ "$(tr '\n' ' ' < "$sl")" = "1 2 " ] && ok "(정상 #943) 2번째 시도가 일시 오류가 아니어도 같은 간격으로 기다린 뒤 읽음(대기 1 · 2)" || bad "(정상 #943) 대기 기록이 다름" "$(cat "$sl")"
    unset -f sleep; MERGE_RETRY_WAIT=0
    reset; STUB_OPEN_READS=9 STUB_ALLTRANSIENT=0
    merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 1 ] && [ "$(cat "$mcnt")" = 2 ] && ok "(예외 #943) 다시 시도 뒤 실패 · 읽어도 OPEN 이면 멈춤(머지 시도 2회)" || bad "(예외 #943) 멈추지 않음 (rc=$rc · 시도 $(cat "$mcnt"))"
    # 원격 conflict/ 브랜치가 머지한 HEAD 와 다르면 지우지 않고 알림
    git push -q origin conflict/41-qa 2>/dev/null
    git commit -q --allow-empty -m "#41 그 뒤 커밋" && git push -q origin conflict/41-qa
    reset; STUB_OPEN_READS=0 STUB_DELETE_FAIL=0
    merge_retry 43 "$HX" >/dev/null
    [ "$MERGE_DEL_FAIL" = 1 ] && git ls-remote --exit-code --heads origin conflict/41-qa >/dev/null 2>&1 && ok "(예외 #943) 원격 브랜치가 머지한 HEAD 와 다르면 지우지 않고 알림" || bad "(예외 #943) 다른 HEAD 의 브랜치를 지움 · 알리지 않음" "fail=$MERGE_DEL_FAIL"
    # 일시 오류가 아닌 첫 실패도 상태 · HEAD 를 한 번 읽어 판정 (#1093) — 응답이 끊겨도 GitHub 는 머지했을 수 있다
    export STUB_ALLTRANSIENT=0 STUB_FIRSTHARD=1; unset STUB_DELETE_FAIL
    git push -q origin conflict/41-qa 2>/dev/null; HX="$(git rev-parse HEAD)"
    reset; STUB_OPEN_READS=0 merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 0 ] && [ "$(cat "$mcnt")" = 1 ] && ! git ls-remote --exit-code --heads origin conflict/41-qa >/dev/null 2>&1 && [ "$MERGE_DEL_FAIL" = 0 ] && ok "(정상 #1093) 일시 오류가 아니어도 다시 읽어 MERGED · 같은 HEAD 면 이어 감 · 남은 conflict/ 브랜치를 확인해 지움(머지 시도 1회)" || bad "(정상 #1093) 끊김 뒤 이어 가지 않음 (rc=$rc · 시도 $(cat "$mcnt") · 삭제실패 $MERGE_DEL_FAIL)"
    git push -q origin conflict/41-qa 2>/dev/null
    reset; STUB_OPEN_READS=0 STUB_VIEWHEAD="$(printf 'f%.0s' $(seq 40))" merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 1 ] && [[ "$MERGE_WHY" == *"MERGED"*"다름"* ]] && git ls-remote --exit-code --heads origin conflict/41-qa >/dev/null 2>&1 && ok "(예외 #1093) 일시 오류 아님 + MERGED + 다른 HEAD → 거부(브랜치도 안 지움) · 이유에 다시 읽은 상태" || bad "(예외 #1093) 다른 HEAD 를 성공으로 봄 (rc=$rc · $MERGE_WHY)"
    reset; STUB_OPEN_READS=9 merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 1 ] && [ "$(cat "$mcnt")" = 1 ] && [[ "$MERGE_WHY" == *OPEN* ]] && ok "(예외 #1093) 일시 오류 아님 + OPEN → 다시 머지하지 않고 실패(머지 시도 1회) · 이유에 OPEN" || bad "(예외 #1093) OPEN 인데 다시 머지함 (rc=$rc · 시도 $(cat "$mcnt"))"
    # API 로 못 읽으면 git 으로 한 번 더 — 승인 전에 대상에 없던 SHA 가 대상에 들어 있으면 머지된 것
    PRE_IN_BASE=1; reset; STUB_NOREAD=1 merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 1 ] && [[ "$MERGE_WHY" == *"git 으로는"* ]] && ok "(예외 #1093) API 로 못 읽고 git 으로도 대상에 없으면 머지 안 된 것으로(확인 못 함이 아님)" || bad "(예외 #1093) git 확인 이상 (rc=$rc · $MERGE_WHY)"
    git push -q origin "$HX:refs/heads/qa" 2>/dev/null
    reset; STUB_NOREAD=1 merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 0 ] && ok "(정상 #1093) API 로 못 읽어도 git 에서 고른 SHA 가 대상에 들어 있으면 머지된 것" || bad "(정상 #1093) git 확인으로 이어 가지 않음 (rc=$rc)"
    git() { if [ "${1:-}" = fetch ] && [ -n "${STUB_GITFAIL:-}" ]; then return 1; fi; command git "$@"; }
    reset; STUB_NOREAD=1 STUB_GITFAIL=1 merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 2 ] && ok "(예외 #1093) API 도 git 도 못 쓰면 2(머지 여부 확인 못 함)" || bad "(예외 #1093) 확인 못 함이 아님 (rc=$rc)"
    PRE_IN_BASE=0; reset; STUB_NOREAD=1 merge_retry 43 "$HX" >/dev/null; rc=$?
    [ "$rc" = 2 ] && ok "(예외 #1093) 승인 전부터 대상에 있던 SHA 는 git 확인 근거가 못 됨 → 2" || bad "(예외 #1093) 근거 없는 git 확인 (rc=$rc)"
    unset -f git; unset STUB_ALLTRANSIENT STUB_FIRSTHARD
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/mr/pass"   # 하위 셸의 결과를 가져온다(t_approval 과 같은 방식)
  ) || { bad "merge_retry 시험"; return; }
  PASS="$(cat "$W/mr/pass")"
}

# prod 머지가 이슈 작업 폴더 · 브랜치를 건드리지 않는지 (#243) — 실제 worktree · 가짜 gh (머지 인자를 log 에 남김)
t_prodmerge() {
  echo "[brief] prod 머지 — 이슈 작업 폴더 · 브랜치를 남김 (#243)"
  mkrepo pm || { bad "prod 머지 시험 레포 준비 실패"; return; }
  local work="$W/pm/work" stub="$W/pm/stub" sha csha
  mkdir -p "$stub"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/"*"/pulls/43/reviews") exit 0 ;;
  "api repos/"*"/issues/4"[12]) [ "${STUB_ASSIGNEE_FAIL:-0}" != 1 ] || exit 1; echo "${STUB_ASSIGNEE-reviewer}" ;;   # (#816) 이슈 담당자
  "api repos/"*) echo maintain ;;
  "pr view")
    case "$*" in
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_HEAD" ;;
      *) printf 'OPEN\t%s\tauthor\t%s\t%s\tfalse\t제목\n' "${STUB_BASE:-prod}" "${STUB_HR:-issue/41-demo}" "$STUB_HEAD" ;;
    esac ;;
  "pr merge") echo "MERGE $*" >> "$STUB_LOG" ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git worktree add -q -b issue/41-demo "$W/pm/ax-wt/41" prod || exit 1
    # 승인 재확인(#502)용 실제 커밋 — 이슈 브랜치 · qa 에 다른 이슈 · 임시 브랜치(이슈 + qa 머지 1건)
    ( cd "$W/pm/ax-wt/41" && echo x >> docs/a.md && git commit -qam "#41 변경" && git push -q origin issue/41-demo 2>/dev/null ) || exit 1
    branch "$work" issue/63-other qa docs/b.md "#63 다른 이슈" && git push -q origin issue/63-other:qa 2>/dev/null || exit 1
    git checkout -q prod
    sha="$(git rev-parse origin/issue/41-demo)"
    git tag QAS-20261201-01 "$sha" && git push -q origin QAS-20261201-01 2>/dev/null || exit 1   # prod 승인은 최신 QAS 에 있어야 함
    csha="$(git commit-tree "$(git merge-tree --write-tree "$sha" origin/qa)" -p "$sha" -p origin/qa -m "#41 qa 충돌 해결")" && git push -q origin "$csha:refs/heads/conflict/41-qa" 2>/dev/null || exit 1
    git config url."$W/pm/origin.git".insteadOf https://github.com/test/sample.git
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH" STUB_HEAD="$sha" STUB_LOG="$W/pm/log"
    : > "$STUB_LOG"
    check "prod 머지 — 작업 폴더가 열려 있어도 머지 · 남김 안내" 0 "이슈 브랜치 · 작업 폴더는 남김" "소스 브랜치" -- bash scripts/review.sh approve prod pr:43 --head "$sha" --merge
    grep -q '^MERGE ' "$STUB_LOG" && ! grep -q -- '--delete-branch' "$STUB_LOG" && ok "머지 호출에 --delete-branch 없음" || bad "머지 인자 이상" "$(cat "$STUB_LOG")"
    grep -q -- '--subject Merge PR #43 → prod' <<< "$(grep '^MERGE ' "$STUB_LOG")" && ! grep -q 'issue/41' <<< "$(grep '^MERGE ' "$STUB_LOG")" \
      && ok "머지 메시지 — 브랜치 이름 없이 「Merge PR #43 → prod」 (#343)" || bad "머지 메시지에 브랜치 이름이 있거나 --subject 없음" "$(cat "$STUB_LOG")"
    [ -d "$W/pm/ax-wt/41" ] && git rev-parse --verify --quiet refs/heads/issue/41-demo >/dev/null && grep -q 'ax-wt/41' <<< "$(git worktree list)" \
      && ok "머지 뒤 작업 폴더 · 로컬 브랜치 · worktree 등록이 그대로" || bad "작업 폴더 · 브랜치가 사라짐" "$(git worktree list)"
    echo wip > "$W/pm/ax-wt/41/wip.txt"; : > "$STUB_LOG"
    check "미커밋 변경 — 경고만 하고 머지 (종료 0)" 0 "주의: issue/41-demo 의 작업 폴더에 미커밋 변경이 있음" "" -- bash scripts/review.sh approve prod pr:43 --head "$sha" --merge
    grep -qF "머지 완료 → prod" <<< "$OUT" && grep -q '^MERGE ' "$STUB_LOG" && [ -f "$W/pm/ax-wt/41/wip.txt" ] \
      && ok "미커밋 변경 — 머지됨 · 파일 그대로" || bad "미커밋 경고 뒤 머지 안 됨" "$OUT"
    # (#816) 팀 사용 — 「다음:」 줄: 담당자 = 승인한 계정 · 작업지시서 있음이면 지금 문구 그대로 · 아니면 「담당 개발자 쪽」 (이 시험의 변경은 docs 뿐이라 AI 도구 변경 문구)
    echo x > "$W/pm/ax-wt/handoff-41.md"
    rm -f "$W/pm/ax-wt/handoff-41.md"
    echo x > "$W/pm/ax-wt/handoff-41.md"
    rm -f "$W/pm/ax-wt/handoff-41.md"
    # (#1291) AI 도구 변경의 「다음:」 순서 — 「이슈 세션 닫기 → issues.sh finish」(지침 3.14-9) · 팀이면 개발자가 세션을 닫은 뒤 릴리스 담당 tool-done · 이슈가 닫히면 개발자 cleanup
    echo x > "$W/pm/ax-wt/handoff-41.md"
    check "(정상 #1291) AI 도구 변경 prod 머지(혼자) — 다음: 완료 조건 체크 → 이슈 세션 닫기 → finish" 0 "보고를 받고 완료 조건 체크 → 이슈 세션 닫기 → 완료 처리 · 정리: bash scripts/issues.sh finish 41" "tool-done" -- bash scripts/review.sh approve prod pr:43 --head "$sha" --merge
    rm -f "$W/pm/ax-wt/handoff-41.md"
    check "(정상 #1291) AI 도구 변경 prod 머지(팀) — 개발자: 체크 → 세션 닫기 · 릴리스 담당: tool-done · 개발자: 닫히면 cleanup" 0 "보고를 받고 완료 조건 체크 → 이슈 세션 닫기 · 릴리스 담당 쪽: 그 뒤 완료 처리 bash scripts/issues.sh tool-done 41 · 담당 개발자 쪽: 이슈가 닫히면 bash scripts/issues.sh cleanup 41" "" -- bash scripts/review.sh approve prod pr:43 --head "$sha" --merge
    # (#976) 앱 파일 이슈(backend) — 「다음:」 줄: qa 머지 = QAS 릴리스 · prod PR 지시 / prod 머지 = PROD 릴리스 · 마무리 · 완료 처리 없음(AI 도구 변경 문구가 아님)
    local asha
    branch "$work" issue/42-app prod backend/src/main/java/A.java "#42 앱 변경" || exit 1
    asha="$(git rev-parse origin/issue/42-app)"
    git tag QAS-20261201-02 "$asha" && git push -q origin QAS-20261201-02 2>/dev/null || exit 1
    git checkout -q prod
    echo x > "$W/pm/ax-wt/handoff-42.md"   # 이 PC 에 작업지시서가 있으면 담당 개발자 쪽 문구가 아님
    : > "$STUB_LOG"
    check "(#976) 앱 이슈 qa 머지 — 다음: QAS 릴리스 안내 · prod PR 지시 (AI 도구 변경 · 되돌림 · 담당 개발자 쪽 문구 아님)" 0 "다음: QAS 릴리스는 「검수 릴리스 만들어줘」 요청 시 (release.sh QAS) · QAS 에 들어간 뒤 이슈 세션에 prod PR 지시: bash scripts/start.sh next 42 prod-pr" "AI 도구 변경" -- env STUB_HEAD="$asha" STUB_BASE=qa STUB_HR=issue/42-app bash scripts/review.sh approve qa pr:43 --head "$asha" --merge
    check "(#976) 앱 이슈 prod 머지 — 다음: PROD 릴리스 안내 · 마무리 지시 · 완료 조건 체크 · 이슈 세션 닫기 (AI 도구 변경 문구 아님)" 0 "다음: PROD 릴리스는 「운영 릴리스 만들어줘」 요청 시 (release.sh PROD 42) · 이슈 세션 마무리 지시: bash scripts/start.sh next 42 close → 보고를 받고 완료 조건 체크 → 이슈 세션 닫기 (작업 폴더 · 브랜치는 배포 완료 처리 때 정리 · 지침 3.14-9)" "AI 도구 변경" -- env STUB_HEAD="$asha" STUB_BASE=prod STUB_HR=issue/42-app bash scripts/review.sh approve prod pr:43 --head "$asha" --merge
    rm -f "$W/pm/ax-wt/handoff-42.md"
    : > "$STUB_LOG"
    # conflict/ 는 #100 그대로 — 체크아웃돼 있으면 멈춤 · 없으면 브랜치 삭제 켬
    git worktree add -q -b conflict/41-qa "$W/pm/ax-wt/c41" prod || exit 1
    : > "$STUB_LOG"
    check "conflict/ 가 작업 폴더에 체크아웃 — 머지하지 않고 멈춤 (회귀 #100)" 1 "conflict/41-qa 가 작업 폴더에 체크아웃돼 있음" "" -- env STUB_HR=conflict/41-qa STUB_BASE=qa bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    [ ! -s "$STUB_LOG" ] && ok "conflict/ 체크아웃 — 머지 호출 없음" || bad "멈춰야 하는데 머지됨" "$(cat "$STUB_LOG")"
    git worktree remove "$W/pm/ax-wt/c41" || exit 1
    # 이름이 ax-wt 가 아닌 작업 폴더도 WORKTREE_DIR 기준으로 알아봄 (#434)
    git worktree add -q "$W/pm/other-wt/41" conflict/41-qa || exit 1
    check "WORKTREE_DIR 의 이슈 작업 폴더 — switch 되돌리기 안내 (회귀 #434)" 1 "되돌리기: git -C " "git worktree remove" -- env WORKTREE_DIR="$W/pm/other-wt" STUB_HR=conflict/41-qa STUB_BASE=qa bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    git worktree remove "$W/pm/other-wt/41" || exit 1
    check "conflict/ 체크아웃 없음 — 브랜치 삭제 켜고 머지" 0 "소스 브랜치 conflict/41-qa 삭제" "" -- env STUB_HEAD="$csha" STUB_HR=conflict/41-qa STUB_BASE=qa bash scripts/review.sh approve qa pr:43 --head "$csha" --merge
    grep -q -- '--delete-branch' "$STUB_LOG" && ok "conflict/ 머지 — --delete-branch 켬" || bad "conflict/ 머지에 브랜치 삭제 없음" "$(cat "$STUB_LOG")"
    # (#435) 되돌린 이슈 브랜치의 qa 머지 — 「다음:」 은 이슈 닫기
    git -C "$W/pm/ax-wt/41" revert -n HEAD && git -C "$W/pm/ax-wt/41" commit -qm "#41 되돌림: 문서" && git -C "$W/pm/ax-wt/41" push -q origin issue/41-demo 2>/dev/null || exit 1
    local rsha; rsha="$(git -C "$W/pm/ax-wt/41" rev-parse HEAD)"
    check "(#435) 되돌림 qa 머지 — 다음: 이슈 닫기(not planned) · QAS 안내 없음" 0 'gh issue close 41 --reason "not planned"' "QAS 릴리스는" -- env STUB_HEAD="$rsha" STUB_BASE=qa bash scripts/review.sh approve qa pr:43 --head "$rsha" --merge
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/pm/pass"
  ) || { bad "prod 머지 — 작업 폴더 · 브랜치 남김"; return; }
  PASS="$(cat "$W/pm/pass")"
}


# prod 충돌 표시 (#282) — 실제 레포에서 prod 를 앞서 나가게 만든 뒤 카드 확인 · 가짜 gh
t_prodconf() {
  echo "[brief] 카드의 prod 충돌 표시 (#282)"
  mkrepo pc || { bad "prod 충돌 시험 레포 준비 실패"; return; }
  local d="$W/pc" work="$W/pc/work" stub="$W/pc/stub" sc sd sq
  mkdir -p "$stub"
  branch "$work" issue/50-x prod docs/a.md "#50 문서 변경" || { bad "시험 브랜치 준비 실패"; return; }
  branch "$work" issue/51-y prod frontend/src/main.ts "#51 화면 변경" || { bad "시험 브랜치 준비 실패"; return; }
  branch "$work" issue/53-q prod docs/a.md "#53 문서 변경" || { bad "시험 브랜치 준비 실패"; return; }
  sc="$(git -C "$work" rev-parse origin/issue/50-x)"; sd="$(git -C "$work" rev-parse origin/issue/51-y)"; sq="$(git -C "$work" rev-parse origin/issue/53-q)"
  # qa PR 끼리 순서 충돌 (#436) — 같은 파일을 고친 임시 PR 둘 (qa 기준)
  local s54 s55
  branch "$work" conflict/54-qa qa docs/a.md "#54 임시" && branch "$work" conflict/55-qa qa docs/a.md "#55 임시" || { bad "시험 브랜치 준비 실패"; return; }
  s54="$(git -C "$work" rev-parse origin/conflict/54-qa)"; s55="$(git -C "$work" rev-parse origin/conflict/55-qa)"
  # 되돌림 (#435) — 커밋은 있는데 prod 대비 바뀐 내용 없음
  local s58
  branch "$work" issue/58-rv prod docs/a.md "#58 문서" && ( cd "$work" && git revert -n HEAD && git commit -qm "#58 되돌림: 문서" && git push -q origin issue/58-rv 2>/dev/null ) || { bad "시험 브랜치 준비 실패"; return; }
  s58="$(git -C "$work" rev-parse origin/issue/58-rv)"
  # prod 가 먼저 앞서 나감 — 50 · 53 과 같은 파일의 같은 자리를 다르게 고침
  ( cd "$work" && git checkout -q prod && echo "// prod 먼저" >> docs/a.md && git add -A && git commit -qm "#49 prod 먼저" && git push -q origin prod ) || { bad "prod 앞서가기 실패"; return; }
  cat > "$stub/gh" <<STUBEOF
#!/usr/bin/env bash
pr() { # pr <대상> <번호> <머리> <SHA> <mergeable> [혼입 검사 줄] [보안 검사 줄]
  printf '@@@@PR %s %s\ntitle=#%s 제목\nauthor=dev1\ndate=12/14\nhead=%s\nsha=%s\nmg=%s\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/%s\ndemo=false\nmix=%s\nsec=%s\nbuild=빌드 확인: 성공\nhold=\ncommits=변경\nfile=docs/a.md\n' "\$1" "\$2" "\$2" "\$3" "\$4" "\$5" "\$2" "\${6:-혼입 검사: 통과}" "\${7:-보안 검사: 통과 · 실패 0건 · 확인 0건}"
}
case "\$1 \$2" in
  "--version ") exit 0 ;;   # 복사본 실행기가 gh 를 부를 수 있는지 볼 때(#1404)
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "\$*" in
      *pullRequests*)
        pr prod 50 issue/50-x $sc MERGEABLE
        pr prod 51 issue/51-y $sd MERGEABLE
        pr prod 52 issue/52-z cccccccccccccccccccccccccccccccccccccccc MERGEABLE
        pr qa 53 issue/53-q $sq MERGEABLE
        pr qa 54 conflict/54-qa $s54 MERGEABLE
        pr qa 55 conflict/55-qa $s55 MERGEABLE
        pr prod 56 issue/56-w $sd CONFLICTING
        pr qa 58 issue/58-rv $s58 MERGEABLE
        pr qa 57 conflict/57-qa $sd MERGEABLE "혼입 검사: 통과 (새 내용 1(🟡 확인: docs/b.md) · ⑥ 서명 0건)"
        pr qa 59 issue/58-rv $s58 MERGEABLE "혼입 검사: 통과" "보안 검사: 통과 · 실패 0건 · 확인 1건: SEC-003" ;;
    esac ;;
  "pr diff") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git config url."$d/origin.git".insteadOf https://github.com/test/sample.git
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    check "정상 — 충돌 없는 prod PR 은 prod 충돌 줄이 없고 승인 권장" 0 "🟢 승인 권장" "prod 충돌" -- bash scripts/review.sh brief prod pr:51 --dialog questions
    check "(#1246) 표 브리핑 끝에 걸린 시간 한 줄" 0 "⏱ 브리핑에 걸린 시간" "" -- bash scripts/review.sh brief prod pr:51
    check "(#1246) 선택 창 출력(stdout)에는 걸린 시간 줄을 넣지 않음" 0 "승인 권장" "⏱" -- bash -c 'bash scripts/review.sh brief prod pr:51 --dialog questions 2>/dev/null'
    check "예외 — 충돌하는 prod PR: ⚠ prod 충돌 · 승인 권장 아님" 0 "⚠ prod 충돌" "승인 권장" -- bash scripts/review.sh brief prod pr:50 --dialog questions
    grep -qF "3.15-5" <<< "$OUT" && grep -qF "🔴 보류" <<< "$OUT" && ok "충돌 카드에 다음 할 일(3.15-5) · 🔴 보류" || bad "충돌 카드 내용이 다름" "$OUT"
    check "경계 — 확인 못 함(커밋 없음) → 「확인 못 함」 · 승인 권장 아님" 0 "prod 충돌 확인 못 함" "승인 권장" -- bash scripts/review.sh brief prod pr:52 --dialog questions
    check "qa PR — 충돌 예고만(🟡) · 보류 아님" 0 "⚠ prod 충돌 예상" "🔴" -- bash scripts/review.sh brief qa pr:53 --dialog questions
    check "(#435) 되돌린 qa PR 카드 — 「되돌림 — 승인해도 prod 로 안 감」" 0 "되돌림 — 승인해도 prod 로 안 감" "" -- bash scripts/review.sh brief qa pr:58
    check "(#436) qa 임시 PR 끼리 같은 파일 — 순서 충돌 · --remake 안내" 0 "PR #54 이 먼저 머지되면 충돌" "" -- bash scripts/review.sh brief qa pr:54 pr:55 --dialog questions
    check "(#436) 혼입 검사 「새 내용 N(🟡 확인)」 → 카드 ⚠ 혼입 · 🟡 확인 후" 0 "⚠ 혼입" "✅ 혼입" -- bash scripts/review.sh brief qa pr:57
    grep -qF "🟡 확인 후" <<< "$OUT" && grep -qF "충돌 없던 파일을 바꿈 1건: docs/b.md" <<< "$OUT" && ok "(#436) 카드에 바뀐 파일 목록" || bad "(#436) 카드의 🟡 표시 · 파일 목록 없음" "$OUT"
    # (#1404) 카드 만들기를 WSL 디스크의 복사본에서 — 가짜 wsl.exe(이 PC 에서 그대로 실행) · 안쪽 git 은 진짜 레포를 대면 실패(99)하고 적는다
    local rg U="$d/origin.git" a b ra rb k
    rg="$(command -v git)"; ! command -v cygpath >/dev/null 2>&1 || U="$(cygpath -m "$U")"
    mkdir -p "$stub/in" "$d/w" "$d/nohome"
    printf '[user]\n\tuseConfigOnly = true\n' > "$d/nohome/.gitconfig"   # 안쪽(WSL)에는 git 사용자 정보가 없다 — 실제 WSL 과 같은 차림
    printf '#!/usr/bin/env bash\ncase "$(pwd -P 2>/dev/null)/" in */pc/work/*) echo "cwd: $*" >> "%s/poison.log"; exit 99 ;; esac\nfor a in "$@" "${GIT_DIR:-}"; do case "$a" in */pc/work*|*\\\\pc\\\\work*) echo "arg: $*" >> "%s/poison.log"; exit 99 ;; esac; done\nexec "%s" "$@"\n' "$d" "$d" "$rg" > "$stub/in/git"
    printf '#!/usr/bin/env bash\nif [ "$1" = -l ]; then echo Ubuntu; exit 0; fi\n[ "$1" = -d ] && [ "$3" = -e ] || exit 1\nshift 3\nexec env -i PATH="%s/in:$PATH" HOME="%s/nohome" GIT_CONFIG_NOSYSTEM=1 TMPDIR="${TMPDIR:-/tmp}" GIT_ALLOW_PROTOCOL=file "$@"\n' "$stub" "$d" > "$d/w/wsl.exe"
    command -v wslpath >/dev/null 2>&1 || printf '#!/bin/sh\n[ "$1" = -u ] && shift\ncygpath -u "$1"\n' > "$d/w/wslpath"
    chmod +x "$stub/in/git" "$d/w"/*
    viacopy() { env -u AX_RUNNER -u WSL_COPY -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL WSL_EXE="$d/w/wsl.exe" WSL_PROBE_FILE="$d/probe" WSL_COPY_OFF_FILE="$d/off" WSL_COPY_DIR="$d/copies" WSL_COPY_URL="$U" WSL_COPY_GH="$stub/gh" GATE_LOG_FILE="$d/gl-copy.tsv" PATH="$d/w:$PATH" "$@"; }
    for k in "prod pr:51" "prod pr:50" "qa pr:57" "qa pr:54 pr:55" "qa pr:59"; do
      # shellcheck disable=SC2086
      a="$(bash scripts/review.sh brief $k --dialog questions 2>/dev/null)"; ra=$?
      # shellcheck disable=SC2086
      b="$(viacopy bash scripts/review.sh brief $k --dialog questions 2>"$d/copy.err")"; rb=$?
      ! command -v cygpath >/dev/null 2>&1 || b="${b//"$(cygpath -m "$d")"/$d}"   # 시험의 받는 주소만 Windows 경로 모양이라 카드의 링크 줄 글자가 다르다 — 그 모양만 맞춰 견준다
      [ "$ra" = 0 ] && [ "$rb" = 0 ] && [ -n "$a" ] && [ "$a" = "$b" ] && grep -qF "실행: WSL 복사본" "$d/copy.err" && ! grep -qF "실행: Git Bash" "$d/copy.err" && ok "(#1404) 복사본에서 만든 카드 = 바로 만든 카드 · 종료 코드 같음 ($k)" || bad "(#1404) 복사본 카드가 다름 ($k) — 종료 $ra · $rb" "$(diff <(printf '%s\n' "$a") <(printf '%s\n' "$b") | head -8)"$'\n'"$(cat "$d/copy.err")"
    done
    # 순서 충돌하는 qa PR 둘(pr:54 · pr:55) — 모의 머지 커밋을 만드는 확인이 복사본에서도 돌아 경고가 그대로 나온다
    b="$(viacopy bash scripts/review.sh brief qa pr:54 pr:55 --dialog questions 2>"$d/copy.err")"
    grep -qF "이 먼저 머지되면 충돌" <<< "$b" && ! grep -qF "순서 충돌 확인 못 함" <<< "$b" && ! grep -qF "실행: Git Bash" "$d/copy.err" && ok "(#1404) 사용자 정보가 없는 안쪽에서도 순서 충돌 경고가 나옴(qa pr:54 pr:55)" || bad "(#1404) 복사본 카드에 순서 충돌 경고가 없음" "$b"
    # 판단 못 함이면 「충돌 없음」이 아니라 ❔ · 의견은 승인 권장이 아님 — 모의 머지 커밋을 만들지 못하는 차림(사용자 정보 없음)으로 바로 돌린다
    b="$(env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL -u EMAIL HOME="$d/nohome" GIT_CONFIG_NOSYSTEM=1 bash scripts/review.sh brief qa pr:54 pr:55 --dialog questions 2>/dev/null)"
    grep -qF "순서 충돌 확인 못 함" <<< "$b" && ! grep -qF "🟢 승인 권장" <<< "$b" && ok "(#1404) 순서 충돌을 판단하지 못하면 ❔ 줄 · 의견은 승인 권장이 아님" || bad "(#1404) 판단 못 함이 조용히 넘어감(승인 권장으로 나옴)" "$b"
    grep -qF "보안" "$d/gl-copy.tsv" 2>/dev/null && ok "(#1404) 잡은 것 기록은 부른 쪽이 넘긴 자리에 남음(복사본 쪽에 따로 쌓이지 않음)" || bad "(#1404) 잡은 것 기록이 넘긴 자리에 없음" "$(cat "$d/gl-copy.tsv" 2>&1)"
    [ ! -s "$d/poison.log" ] && ok "(#1404) 카드를 만드는 동안 안쪽 git 이 진짜 레포에 닿지 않음" || bad "(#1404) 안쪽 git 이 진짜 레포를 댐" "$(cat "$d/poison.log")"
    OUT="$(viacopy bash scripts/review.sh show 51 2>&1)"; grep -qF "WSL 복사본" <<< "$OUT" && bad "(#1404) brief 가 아닌 명령(show)이 복사본으로 옮겨짐" "$OUT" || ok "(#1404) brief 가 아닌 명령(show)은 복사본으로 옮기지 않음"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$d/pass"
  ) || { bad "prod 충돌 표시"; return; }
  PASS="$(cat "$d/pass")"
}

# 검사 범위 · 검사 스크립트 출처 (#503) — --base 는 prod 조상만 · 검사 · 판정은 origin/prod 판
t_prodcheck() {
  echo "[brief] pr.sh 검사 범위 · 검사 스크립트 출처 (#503)"
  mkrepo p503 || { bad "#503 시험 레포 준비 실패"; return; }
  local work="$W/p503/work"
  (
    cd "$work" && git push -q origin prod:dev 2>/dev/null || exit 1
    local secret='String password = "Abcd1234efgh";' mid
    # ① 앱 코드 + 비밀값 커밋 뒤에 문서 커밋
    git checkout -q -b issue/70-mid prod && echo "$secret" >> backend/src/main/java/A.java && git commit -qam "#70 앱" && mid="$(git rev-parse HEAD)" \
      && echo x >> docs/a.md && git commit -qam "#70 문서" && git push -q origin issue/70-mid 2>/dev/null || exit 1
    check "--base 이슈 브랜치 중간 커밋 → 거부 (#503)" 2 "prod 의 조상 커밋" "혼입 검사: 통과" -- bash scripts/pr.sh issue/70-mid 70 dev --base "$mid" --dry-run
    # ② qa 를 머지한 브랜치
    git checkout -q qa && echo y >> docs/a.md && git commit -qam "#99 qa" && git push -q origin qa 2>/dev/null
    git checkout -q -b issue/71-qa prod && echo z > docs/z.md && git add -A && git commit -qm "#71 z" && git merge -q --no-edit qa && git push -q origin issue/71-qa 2>/dev/null || exit 1
    check "--base origin/qa → 거부 (#503)" 2 "prod 의 조상 커밋" "혼입 검사: 통과" -- bash scripts/pr.sh issue/71-qa 71 dev --base origin/qa --dry-run
    # ③ 정상 — 핫픽스: PROD- 태그
    git checkout -q prod && git tag PROD-20260101-01 && git push -q origin PROD-20260101-01 2>/dev/null
    git checkout -q -b hotfix/72-fix PROD-20260101-01 && echo h > docs/h.md && git add -A && git commit -qm "#72 h" && git push -q origin hotfix/72-fix 2>/dev/null || exit 1
    check "(정상) --base PROD- 태그 → 통과 (#503)" 0 "[--dry-run] PR:" "" -- bash scripts/pr.sh hotfix/72-fix 72 prod --base PROD-20260101-01 --dry-run
    # ④ 브랜치가 보안 검사를 「항상 통과」로 고침 — 그 브랜치를 체크아웃한 채 실행
    git checkout -q -b issue/73-sec prod && printf '#!/usr/bin/env bash\necho "보안 검사: 통과 (가짜)"\n' > scripts/check-security.sh \
      && echo "$secret" >> backend/src/main/java/A.java && git commit -qam "#73 느슨" && git push -q origin issue/73-sec 2>/dev/null || exit 1
    check "브랜치가 고친 보안 검사 → prod 판으로 실패 (#503)" 1 "보안 검사: 실패" "(가짜)" -- bash scripts/pr.sh issue/73-sec 73 dev --dry-run
    # ⑤ 브랜치가 혼입 검사를 느슨하게 고치고 다른 이슈 커밋
    git checkout -q -b issue/74-mix prod && printf '#!/usr/bin/env bash\necho "혼입 검사: 통과 (가짜)"\n' > scripts/check-mix.sh \
      && git commit -qam "#74 느슨" && echo m >> docs/a.md && git commit -qam "#999 남의 것" && git push -q origin issue/74-mix 2>/dev/null || exit 1
    check "브랜치가 고친 혼입 검사 → prod 판으로 실패 (#503)" 1 "① 다른 이슈 커밋 1건" "(가짜)" -- bash scripts/pr.sh issue/74-mix 74 dev --dry-run
    # ⑥ 브랜치가 AI 도구 변경 판정을 느슨하게 고치고 앱 파일 변경
    git checkout -q -b issue/75-judge prod && echo 'tool_only_files() { cat >/dev/null; return 0; }' >> scripts/gh-lib.sh \
      && echo "// app" >> backend/src/main/java/A.java && git commit -qam "#75 판정" && git push -q origin issue/75-judge 2>/dev/null || exit 1
    check "브랜치가 고친 AI 도구 변경 판정 → prod 판으로 일반 이슈 (#503)" 1 "qa+prod 를 쓸 수 없음" "PR #" -- bash scripts/pr.sh issue/75-judge 75 qa+prod --dry-run
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/p503/pass"
  ) || { bad "#503 검사 범위 · 출처 시험"; return; }
  PASS="$(cat "$W/p503/pass")"
}

# AI 도구 변경 (#327 · 지침 3.4-7) — 판정 · pr.sh qa+prod · 한 카드 승인 · 카드 · prod 머지 조건 (실제 git · 가짜 gh)
t_toolchg() {
  echo "[brief] AI 도구 변경 (#327) — 판정 · qa+prod · 한 카드 승인 · 카드 · 일반 이슈는 그대로"
  mkrepo tc || { bad "AI 도구 변경 시험 레포 준비 실패"; return; }
  local work="$W/tc/work" stub="$W/tc/stub" lib j st sg sa
  lib="$work/scripts/gh-lib.sh"; mkdir -p "$stub"
  # 판정 함수
  check "판정 — AGENTS · README · docs · scripts 만이면 AI 도구 변경" 0 "" "" -- bash -c ". '$lib'; printf 'AGENTS.md\nREADME.md\ndocs/a.md\nscripts/pr.sh\n' | tool_only_files"
  check "판정 — scripts/build.sh 는 일반 이슈 (이유 출력)" 1 "scripts/build.sh 는 산출물을 만든다" "" -- bash -c ". '$lib'; tool_only_files < <(printf 'docs/a.md\nscripts/build.sh\n'); rc=\$?; echo \"\$TOOL_WHY\"; exit \$rc"
  check "판정 — 앱 파일이 섞이면 일반 이슈 (이유에 파일 이름)" 1 "backend/src/main/java/A.java" "" -- bash -c ". '$lib'; tool_only_files < <(printf 'docs/a.md\nbackend/src/main/java/A.java\n'); rc=\$?; echo \"\$TOOL_WHY\"; exit \$rc"
  check "판정 — 이슈 · PR 틀만이면 AI 도구 변경 (#731)" 0 "" "" -- bash -c ". '$lib'; printf '.github/ISSUE_TEMPLATE/epic.md\n.github/pull_request_template.md\n' | tool_only_files"
  check "판정 — 틀 + 앱 파일이면 일반 이슈 (#731)" 1 "backend/src/main/java/A.java" "" -- bash -c ". '$lib'; tool_only_files < <(printf '.github/ISSUE_TEMPLATE/task.md\nbackend/src/main/java/A.java\n'); rc=\$?; echo \"\$TOOL_WHY\"; exit \$rc"
  check "판정 — .github/workflows 는 일반 이슈 (#731)" 1 ".github/workflows/ci.yml" "" -- bash -c ". '$lib'; tool_only_files < <(printf '.github/pull_request_template.md\n.github/workflows/ci.yml\n'); rc=\$?; echo \"\$TOOL_WHY\"; exit \$rc"
  check "판정 — 바뀐 파일이 없으면 일반 이슈" 1 "" "" -- bash -c ". '$lib'; tool_only_files < /dev/null"
  # 시험용 브랜치 — 도구(문서만 · 문서 + 스크립트) · 일반(앱 파일)
  branch "$work" issue/60-doc prod docs/a.md "#60 문서" || { bad "시험 브랜치 준비 실패"; return; }
  branch "$work" issue/61-scr prod scripts/x.sh "#61 스크립트" || { bad "시험 브랜치 준비 실패"; return; }
  branch "$work" issue/62-app prod backend/src/main/java/A.java "#62 앱" || { bad "시험 브랜치 준비 실패"; return; }
  # pr.sh — qa+prod
  (
    cd "$work" || exit 1
    check "pr.sh qa+prod — 일반 이슈(앱 파일)는 이유를 출력하고 거부" 1 "qa+prod 를 쓸 수 없음" "PR #" -- bash scripts/pr.sh issue/62-app 62 qa+prod --dry-run
    check "pr.sh qa+prod — AI 도구 변경이면 qa · prod 를 차례로(--dry-run) · prod ① 생략 문구" 0 "prod 사전 확인: AI 도구 변경 — 최신 QAS 포함 확인 생략" "최신 검수 QAS" -- bash scripts/pr.sh issue/60-doc 60 qa+prod --dry-run
    check "pr.sh prod — 일반 이슈는 지금처럼 QAS 태그 확인(원격에 QAS- 없음 → 멈춤)" 1 "QAS- 태그가 없습니다" "AI 도구 변경" -- bash scripts/pr.sh issue/62-app 62 prod --dry-run
    check "scripts/ 를 바꾼 AI 도구 변경 — (정상 #334) 도구가 만든 줄이 본문에 들어감" 0 "- 스크립트 시험: brief 통과 3 · 실패 0 · 새 실패 0 (기준 prod abcdef1)" "" -- env TOOL_TEST_LINES="스크립트 시험: brief 통과 3 · 실패 0 · 새 실패 0 (기준 prod abcdef1)" bash scripts/pr.sh issue/61-scr 61 prod --dry-run
    check "tool-tests.sh — (정상 #334) 이슈 브랜치와 기준에서 돌려 형식대로 한 줄 · 새 실패 0" 0 " 새 실패 0 (기준 prod " "" -- bash scripts/tool-tests.sh issue/61-scr --bundles wiki
    grep -qE '^스크립트 시험: wiki 통과 [1-9][0-9]* · 실패 0 · 새 실패 0 \(기준 prod [0-9a-f]{7,40}\)$' <<< "$OUT" && ok "tool-tests.sh 출력이 tool_tests_ok 형식과 같음" || bad "tool-tests.sh 출력 형식 이상" "$OUT"
    check "tool-tests.sh — (예외 #334) 알 수 없는 묶음은 거절" 2 "알 수 없는 묶음" "" -- bash scripts/tool-tests.sh issue/61-scr --bundles zzz
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/tc/pass1"
  ) || { bad "pr.sh qa+prod 시험"; return; }
  PASS="$(cat "$W/tc/pass1")"
  # 한 카드 승인 — 가짜 gh: PR 43(qa) · 44(prod) 가 같은 이슈 브랜치
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr view")
    n="$3"; case "$n" in 43) base=qa; st="${STUB_QST:-OPEN}" ;; 44) base=prod; st="${STUB_PST:-OPEN}" ;; *) exit 1 ;; esac
    case "$*" in
      *"--json body"*) printf '%s\n' "${STUB_BODY:-}" ;;
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_SHA" ;;
      *author*) printf '%s\t%s\tauthor\t%s\t%s\tfalse\t제목\n' "$st" "$base" "$STUB_HR" "$STUB_SHA" ;;
      *) printf '%s\t%s\t%s\t%s\tfalse\n' "$st" "$base" "$STUB_HR" "$STUB_SHA" ;;
    esac ;;
  "pr merge") [ "$3" = 44 ] && [ "${STUB_FAIL_PROD:-0}" = 1 ] && exit 1; echo "MERGE $3" >> "$STUB_LOG"
    if [ "$3" = 43 ]; then   # 실제 GitHub 처럼 qa 가 앞으로 감
      git fetch -q origin qa && c="$(git commit-tree "$(git merge-tree --write-tree origin/qa "$STUB_SHA")" -p origin/qa -p "$STUB_SHA" -m sim)" && git push -q origin "$c:refs/heads/qa" 2>/dev/null || exit 1
    fi ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  cp "$stub/gh" "$W/tc/gh-approve"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_LOG="$W/tc/log"
    shaD="$(git rev-parse origin/issue/60-doc)"; shaS="$(git rev-parse origin/issue/61-scr)"; shaA="$(git rev-parse origin/issue/62-app)"
    qa0="$(git rev-parse origin/qa)"
    : > "$STUB_LOG"
    check "qa+prod 승인 — 일반 이슈(앱 파일)는 아무것도 머지하지 않음" 1 "AI 도구 변경이 아님" "" -- env STUB_HR=issue/62-app STUB_SHA="$shaA" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaA" --head "$shaA" --merge
    [ ! -s "$STUB_LOG" ] && ok "일반 이슈 — 머지 호출 없음" || bad "일반 이슈인데 머지됨" "$(cat "$STUB_LOG")"
    check "qa+prod 승인 — --head 가 하나면 인자 오류" 2 "카드의 값 둘" "" -- env STUB_HR=issue/60-doc STUB_SHA="$shaD" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaD" --merge
    check "qa+prod 승인 — 문서만: qa → prod 차례로 머지 · 릴리스 없음" 0 "qa + prod 머지 완료 — 릴리스 없음" "" -- env STUB_HR=issue/60-doc STUB_SHA="$shaD" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaD" --head "$shaD" --merge
    grep -qF "완료 조건 체크 → 이슈 세션 닫기 → 완료 처리 · 정리 bash scripts/issues.sh finish 60" <<< "$OUT" && ok "(정상 #1291) qa+prod 머지 뒤 「다음」 — 이슈 세션 닫기 → finish" || bad "(#1291) qa+prod 머지 뒤 순서 문구 이상" "$(grep -F '머지 완료' <<< "$OUT")"
    [ "$(tr '\n' ' ' < "$STUB_LOG")" = "MERGE 43 MERGE 44 " ] && ok "머지 순서 qa(43) → prod(44)" || bad "머지 순서가 다름" "$(cat "$STUB_LOG")"
    : > "$STUB_LOG"
    check "qa+prod 승인 — (#662) 같은 이슈 브랜치 · 같은 HEAD 면 혼입 · 보안 검사는 한 번만 · 실제 머지 두 단계는 결과를 재사용" 0 "앞에서 한 검사 결과 재사용" "" -- env STUB_HR=issue/60-doc STUB_SHA="$shaD" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaD" --head "$shaD" --merge
    grep -q "재확인 (PR #44): 혼입 검사 통과.*재사용" <<< "$OUT" && ok "(#790) 재사용한 prod 단계 줄도 prod PR 번호(#44)로 나옴" || bad "(#790) 재사용한 prod 단계 줄에 prod PR 번호가 없음" "$OUT"
    [ "$(tr '\n' ' ' < "$STUB_LOG")" = "MERGE 43 MERGE 44 " ] && ok "재사용해도 머지 순서 qa(43) → prod(44)" || bad "재사용 뒤 머지 순서가 다름" "$(cat "$STUB_LOG")"
    : > "$STUB_LOG"; mkdir -p "$W/tc/fake-cache"; printf '999999' > "$W/tc/fake-cache/owner"
    for _ in 1 2; do env REVIEW_CHECK_CACHE="$W/tc/fake-cache" STUB_HR=issue/60-doc STUB_SHA="$shaD" bash scripts/review.sh approve qa pr:43 --head "$shaD" --merge --dry-run > "$W/tc/fake-out" 2>&1; done
    grep -q "재확인 (PR #43): 혼입 검사 통과" "$W/tc/fake-out" && ! grep -q "재사용" "$W/tc/fake-out" && ok "(#662) 표식이 부모와 다른 캐시 폴더는 무시하고 검사 — 재사용 없음" || bad "(#662) 남의 캐시 폴더를 재사용함" "$(cat "$W/tc/fake-out")"
    mkdir -p "$W/tc/fake-cache1"; printf '1' > "$W/tc/fake-cache1/owner"
    for _ in 1 2; do env REVIEW_CHECK_CACHE="$W/tc/fake-cache1" STUB_HR=issue/60-doc STUB_SHA="$shaD" bash scripts/review.sh approve qa pr:43 --head "$shaD" --merge --dry-run > "$W/tc/fake-out" 2>&1; done
    grep -q "재확인 (PR #43): 혼입 검사 통과" "$W/tc/fake-out" && ! grep -q "재사용" "$W/tc/fake-out" && ok "(#662) 표식 1 인 가짜 캐시 폴더는 거부 — 재사용 없음" || bad "(#662) 표식 1 인 폴더를 재사용함" "$(cat "$W/tc/fake-out")"
    : > "$STUB_LOG"
    check "qa+prod 승인 — scripts/ 를 바꿨는데 시험 줄 없음 → 머지하지 않음 (prod 머지 조건)" 1 "스크립트 시험 통과 결과가 없거나 실패" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="- 혼입 검사: 통과" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaS" --head "$shaS" --merge
    check "qa+prod 승인 — (예외 #334) 손으로 쓴 문장(#321 PR 줄 같은 것)은 통과로 보지 않음 → 머지하지 않음" 1 "형식이 아닌 줄" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="- 스크립트 시험: …같은 1건만 실패 · 이번 변경으로 새 실패 없음(… 2건 통과)" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaS" --head "$shaS" --merge
    check "qa+prod 승인 — (예외 #334) 새 실패 1 이면 머지하지 않음" 1 "새 실패 1" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="- 스크립트 시험: brief 통과 10 · 실패 2 · 새 실패 1 (기준 prod ea9a0c2)" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaS" --head "$shaS" --merge
    [ ! -s "$STUB_LOG" ] && ok "시험 없음 · 실패 — 머지 호출 없음" || bad "시험 결과가 없는데 머지됨" "$(cat "$STUB_LOG")"
    check "단독 prod 승인도 같은 조건 — scripts/ 변경 + 시험 줄 없음 → 거부" 1 "스크립트 시험 통과 결과가 없거나 실패" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="" bash scripts/review.sh approve prod pr:44 --head "$shaS" --merge
    check "qa+prod 승인 — 시험 통과 줄이 있으면 머지" 0 "qa + prod 머지 완료" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="- 스크립트 시험: brief 통과 10 · 실패 2 · 새 실패 0 (기준 prod ea9a0c2)" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaS" --head "$shaS" --merge
    : > "$STUB_LOG"
    check "qa 머지 뒤 prod 실패 → 멈추고 「qa 만 들어간 상태」 보고" 1 "qa 만 들어간 상태" "" -- env STUB_HR=issue/60-doc STUB_SHA="$shaD" STUB_FAIL_PROD=1 bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaD" --head "$shaD" --merge
    [ "$(tr '\n' ' ' < "$STUB_LOG")" = "MERGE 43 " ] && ok "qa 만 머지됨(prod 호출은 실패)" || bad "머지 기록이 다름" "$(cat "$STUB_LOG")"
    : > "$STUB_LOG"
    check "다시 실행 — qa 가 이미 머지됐으면 prod 만 진행" 0 "qa PR #43 은 이미 머지됨 — prod 만 진행" "" -- env STUB_HR=issue/60-doc STUB_SHA="$shaD" STUB_QST=MERGED bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaD" --head "$shaD" --merge
    [ "$(tr '\n' ' ' < "$STUB_LOG")" = "MERGE 44 " ] && ok "다시 실행 — prod(44) 만 머지" || bad "다시 실행 기록이 다름" "$(cat "$STUB_LOG")"
    git push -qf origin "$qa0:refs/heads/qa" 2>/dev/null   # 뒤 사례를 위해 qa 를 되돌림 (시험 레포)
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/tc/pass2"
  ) || { bad "qa+prod 승인 시험"; return; }
  PASS="$(cat "$W/tc/pass2")"
  # 브리핑 카드 — qa PR · prod PR 이 같은 이슈 브랜치이고 파일이 모두 AI 도구 파일이면 카드 한 장 (가짜 graphql)
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "$*" in
      *pullRequests*) cat "$STUB_PRS" ;;
      *issueOrPullRequest*) if [ -n "${STUB_ISS:-}" ]; then cat "$STUB_ISS"; else printf '@@@@ISS 60\nititle=문서 정리\n@@\n## 배경\n문서를 정리한다. 둘째.\n@@@@ISS 62\nititle=앱 변경\n@@\n## 배경\n앱을 바꾼다.\n'
      fi ;;
    esac ;;
  "pr diff") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  pr_kv() {   # pr_kv <대상> <PR> <브랜치> <SHA> <시험 줄> <파일…>
    local t="$1" n="$2" hr="$3" s="$4" tl="$5"; shift 5
    printf '@@@@PR %s %s\ntitle=#60 제목\nauthor=dev\ndate=12/15\nhead=%s\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/%s\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=\ntests=%s\nhold=\ncommits=변경\n' "$t" "$n" "$hr" "$s" "$n" "$tl"
    local f; for f in "$@"; do printf 'file=%s\n' "$f"; done
  }
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/tc/prs.txt"
    sd="$(git rev-parse origin/issue/60-doc)"; sa="$(git rev-parse origin/issue/62-app)"; ss="$(git rev-parse origin/issue/61-scr)"
    { pr_kv qa 43 issue/60-doc "$sd" "" docs/a.md; pr_kv prod 44 issue/60-doc "$sd" "" docs/a.md; } > "$STUB_PRS"
    check "카드 — qa PR + prod PR(AI 도구 변경)이 카드 한 장 · 승인 대상에 PR · SHA 둘" 0 "승인 대상 qa+prod · qa PR #43 · HEAD $sd · prod PR #44 · HEAD $sd" "" -- bash scripts/review.sh brief --dialog questions
    [ "$(grep -c '^{"questions"' <<< "$OUT")" = 1 ] && ok "카드 — 선택 창 하나(prod 카드는 합쳐짐)" || bad "카드 수가 다름" "$OUT"
    { pr_kv qa 43 issue/62-app "$sa" "" backend/src/main/java/A.java; pr_kv prod 44 issue/62-app "$sa" "" backend/src/main/java/A.java; } > "$STUB_PRS"
    check "카드 — 일반 이슈는 qa 카드 · prod 카드 따로(지금과 같음)" 0 "승인 대상 prod · PR #44 · HEAD $sa" "qa+prod" -- bash scripts/review.sh brief --dialog questions
    { pr_kv qa 43 issue/62-app "$sa" "" backend/src/main/java/A.java; echo "decided=없음"; } > "$STUB_PRS"
    check "카드 — (#559) 적은 칸은 내용(「없음」 포함) · 안 적은 칸은 ⚠ 비어 있음" 0 "| ↳ 지움 · 합침 | ⚠ 비어 있음 |" "| ↳ 정한 것 | ⚠" -- bash scripts/review.sh brief qa
    { pr_kv qa 43 issue/62-app "$sa" "" backend/src/main/java/A.java; echo "decided=없음"; echo "removed=docs/** 와 scripts/*.sh 줄"; } > "$STUB_PRS"
    out2="$(bash scripts/review.sh brief qa --dialog questions 2>/dev/null)"
    grep -qF "지움·합침 docs/** 와 scripts/*.sh 줄" <<< "$out2" && ok "(#790) 지움 · 합침 칸의 docs/** 가 파일 목록으로 풀리지 않고 받은 글 그대로 나옴" || bad "(#790) 지움 · 합침 칸이 풀림" "$out2"
    { pr_kv qa 43 issue/61-scr "$ss" "" scripts/x.sh; pr_kv prod 44 issue/61-scr "$ss" "" scripts/x.sh; } > "$STUB_PRS"
    check "카드 — scripts/ 변경 + 시험 줄 없음 → 🔴 보류 · 이유" 0 "🔴 보류" "" -- bash scripts/review.sh brief
    { pr_kv qa 43 issue/61-scr "$ss" "" scripts/x.sh; pr_kv prod 44 issue/61-scr "$ss" "스크립트 시험: brief 통과 10 · 실패 2 · 새 실패 0 (기준 prod ea9a0c2)" scripts/x.sh; } > "$STUB_PRS"
    check "카드 — 시험 통과 줄이 prod PR 본문에 있으면 🟢" 0 "✅ 스크립트 시험 1묶음 · 통과 10 · 새 실패 0 · 실패 2 (기준 prod ea9a0c2)" "새 실패 0 이 아님" -- bash scripts/review.sh brief
    # 시험 줄 한 줄 요약 · 미리보기는 승인 선택지에만 (#387)
    two="스크립트 시험: brief 통과 10 · 실패 0 · 새 실패 0 (기준 prod ea9a0c2) ¦ 스크립트 시험: wiki 통과 5 · 실패 0 · 새 실패 0 (기준 prod ea9a0c2)"
    { pr_kv qa 43 issue/61-scr "$ss" "" scripts/x.sh; pr_kv prod 44 issue/61-scr "$ss" "$two" scripts/x.sh; } > "$STUB_PRS"
    { pr_kv qa 43 issue/61-scr "$ss" "" scripts/x.sh; pr_kv prod 44 issue/61-scr "$ss" "${two/wiki 통과 5 · 실패 0 · 새 실패 0/wiki 통과 4 · 실패 1 · 새 실패 1}" scripts/x.sh; } > "$STUB_PRS"
    # 카드 배경 (#376) — 표 기호 · 번호 · 글머리를 떼고 글만 (표의 배경 줄 · 선택 창 카드)
    export STUB_ISS="$W/tc/iss-bg.txt"
    { pr_kv qa 43 issue/60-doc "$sd" "" docs/a.md; pr_kv prod 44 issue/60-doc "$sd" "" docs/a.md; } > "$STUB_PRS"
    bgiss() { { printf '@@@@ISS 60\nititle=배경 시험\n@@\n'; printf '%s\n' "$@"; } > "$STUB_ISS"; }
    bgiss '1. 첫 항목 글' '2) 둘째 항목' '3. 셋째 항목'
    check "카드 배경 — (회귀 #376) 「## 배경」 없는 번호 목록 → 「1.」 이 아니라 첫 항목 글(앞 2줄)" 0 '| ↳ 배경 | 첫 항목 글 둘째 항목 | | |' "" -- bash scripts/review.sh brief
    check "카드 배경 — (회귀 #376) 선택 창의 첫 문장이 「1.」 만이 아님" 0 "↳ 배경   첫 항목 글 둘째 항목" "" -- bash scripts/review.sh brief --dialog questions
    # 새 댓글 (#727) — 시작 때 기록한 기준 뒤의 사람 댓글을 카드 한 줄로 · 판정(🟡 확인 후)은 바꾸지 않음 · 같은 묶음 조회에 얹어 호출이 늘지 않음
    seen60="$(git rev-parse --path-format=absolute --git-common-dir)/issue-seen/60"; mkdir -p "$(dirname "$seen60")"
    cm727() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$(printf '%s' "$4" | base64 | tr -d '\n')"; }
    { printf '@@@@ISS 60\nititle=문서 정리\n@@\n## 배경\n문서를 정리한다.\n@@COMMENTS@@\n'; cm727 k1 2099-01-01T00:00:00Z pm '이건 빼 주세요'; cm727 k2 2099-01-01T01:00:00Z dev1 'PR #43 → qa'; } > "$STUB_ISS"
    printf -- '- 2000-01-01T00:00:00Z\n' > "$seen60"
    check "카드 — (정상 #727) 새 댓글 N건 한 줄(스크립트 댓글은 뺌)" 0 "🟡 새 댓글 1건 — 승인 전에 확인" "새 댓글 2건" -- bash scripts/review.sh brief
    printf -- '- 2000-01-01T00:00:00Z\n' > "$seen60"
    { printf '@@@@ISS 60\nititle=문서 정리\n@@\n## 배경\n문서를 정리한다.\n@@COMMENTS@@\n'; cm727 k2 2099-01-01T01:00:00Z dev1 'PR #43 → qa'; } > "$STUB_ISS"
    check "카드 — (정상 #727) 스크립트가 남긴 댓글만 있으면 알리지 않음" 0 "" "새 댓글" -- bash scripts/review.sh brief
    # 「댓글 확인」 뒤 · 내 댓글 (#1245) — 카드도 상황판과 같은 판정 · 카드를 만드는 계정(reviewer)의 댓글만 뺌
    printf -- '- 2000-01-01T00:00:00Z\n' > "$seen60"
    { printf '@@@@ISS 60\nititle=문서 정리\n@@\n## 배경\n문서를 정리한다.\n@@COMMENTS@@\n'; cm727 k1 2099-01-01T00:00:00Z pm '이건 빼 주세요'; cm727 k2 2099-01-01T01:00:00Z reviewer '2099-01-01 댓글 확인 — 위 댓글 봄'; } > "$STUB_ISS"
    check "카드 — (정상 #1245) 「댓글 확인」 앞 댓글은 본 것이라 🟡 가 뜨지 않음" 0 "" "새 댓글" -- bash scripts/review.sh brief
    { printf '@@@@ISS 60\nititle=문서 정리\n@@\n## 배경\n문서를 정리한다.\n@@COMMENTS@@\n'; cm727 k1 2099-01-01T00:00:00Z pm '이건 빼 주세요'; cm727 k2 2099-01-01T01:00:00Z reviewer '2099-01-01 댓글 확인 — 위 댓글 봄'; cm727 k3 2099-01-01T02:00:00Z pm '확인 뒤에 또 하나'; cm727 k4 2099-01-01T03:00:00Z reviewer '내가 단 댓글'; cm727 k5 2099-01-01T04:00:00Z dev1 '개발자가 단 댓글'; } > "$STUB_ISS"
    check "카드 — (예외 #1245) 확인 뒤 다른 사람 댓글은 🟡 (내 댓글만 뺌 · 개발자 댓글은 셈)" 0 "🟡 새 댓글 2건 — 승인 전에 확인" "새 댓글 3건" -- bash scripts/review.sh brief
    # 재작업 (#1245) — 확인 줄과 같은 초의 댓글 · 기준 댓글이 지워짐 · 댓글 조회 실패
    hd60() { printf '@@@@ISS 60\nititle=문서 정리\n@@\n## 배경\n문서를 정리한다.\n@@COMMENTS@@\n'; }
    printf -- '- 2000-01-01T00:00:00Z\n' > "$seen60"
    { hd60; cm727 k1 2099-01-01T00:00:00Z pm '확인 줄과 같은 초에 단 댓글'; cm727 k2 2099-01-01T00:00:00Z reviewer '2099-01-01 댓글 확인 — 앞 댓글 봄'; } > "$STUB_ISS"
    check "카드 — (예외 #1245) 「댓글 확인」 줄과 같은 초에 단 다른 사람 댓글은 남음" 0 "🟡 새 댓글 1건 — 승인 전에 확인" "" -- bash scripts/review.sh brief
    printf 'gone 2099-01-01T00:30:00Z\n' > "$seen60"
    { hd60; cm727 k1 2099-01-01T00:00:00Z pm '기준보다 앞 댓글'; cm727 k3 2099-01-01T00:30:00Z pm '기준과 같은 초 댓글'; cm727 k2 2099-01-01T01:00:00Z pm '기준 뒤 댓글'; } > "$STUB_ISS"
    check "카드 — (경계 #1245) 기준 댓글이 지워졌으면 날짜가 더 이른 것만 뺌(기준과 같은 초는 남음)" 0 "🟡 새 댓글 2건 — 승인 전에 확인" "새 댓글 3건" -- bash scripts/review.sh brief
    printf -- '- 2000-01-01T00:00:00Z\n' > "$seen60"; : > "$STUB_ISS"
    check "카드 — (예외 #1245) 댓글 조회 실패는 「없음」이 아니라 ❔ 확인 못 함" 0 "❔ 새 댓글 확인 못 함" "🟡 새 댓글" -- bash scripts/review.sh brief
    # 「댓글 확인」 로 비우는 것은 카드 · 상황판뿐 (#1245) — 에픽 댓글 · next 알림은 한 사람이 확인해도 다른 담당자에게 뜸
    rawe="@@COMMENTS@@"$'\n'"$(cm727 f1 2099-05-01T00:00:00Z pm '확인 전 댓글')"$'\n'"$(cm727 f2 2099-05-01T01:00:00Z dev1 '2099-05-01 댓글 확인 — 반영함')"
    OUT="$(bash -c '. scripts/gh-lib.sh; comments_new "$1" e0 2000-01-01T00:00:00Z ""' _ "$rawe" 2>&1)"
    grep -qF "확인 전 댓글" <<< "$OUT" && ok "(예외 #1245) 에픽 댓글은 확인 줄로 비우지 않음" || bad "(#1245) 에픽 댓글이 확인 줄에 지워짐" "$OUT"
    OUT="$(bash -c '. scripts/gh-lib.sh; comments_new "$1" e0 2000-01-01T00:00:00Z "" 1' _ "$rawe" 2>&1)"
    ! grep -qF "확인 전 댓글" <<< "$OUT" && ok "(정상 #1245) 카드 · 상황판(비우기 켬)은 확인 줄 앞을 뺌" || bad "(#1245) 이슈 댓글에 확인 앞이 남음" "$OUT"
    # 앞에 빈 줄이 여럿이고 글이 아주 짧아도 첫 줄이 비지 않음 (#1245 · first_line)
    OUT="$(bash -c '. scripts/gh-lib.sh; comments_new "$1" e0 2000-01-01T00:00:00Z ""' _ "@@COMMENTS@@"$'\n'"$(cm727 g1 2099-06-01T00:00:00Z pm $'\n\nx')" 2>&1)"
    grep -qF "pm	x" <<< "$OUT" && ok "(경계 #1245) 빈 줄 둘 + 한 글자 댓글도 첫 줄이 비지 않음" || bad "(#1245) 빈 줄 여럿 뒤 짧은 글의 첫 줄이 빔" "$OUT"
    rm -f "$seen60"
    unset STUB_ISS
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/tc/pass3"
  ) || { bad "브리핑 카드 시험"; return; }
  PASS="$(cat "$W/tc/pass3")"
  # 충돌 임시 PR 짝 (#496) — qa 를 앞으로 보낸 뒤 conflict/60-qa = 이슈 HEAD + origin/qa 머지
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/tc/prs.txt" STUB_LOG="$W/tc/log"
    branch "$work" issue/63-other qa docs/b.md "#63 다른 이슈" && git push -q origin issue/63-other:qa 2>/dev/null || exit 1
    sd="$(git rev-parse origin/issue/60-doc)"
    mktemp_() {   # mktemp_ <새 브랜치> [해결 중 고칠 파일] — 임시 브랜치를 만들고 SHA 출력
      git checkout -q -B "$1" "$sd" && git merge -q --no-ff --no-commit origin/qa >/dev/null 2>&1 || return 1
      [ -z "${2:-}" ] || { echo "// 해결" >> "$2"; git add -A; }
      git commit -qm "#60 qa 충돌 해결" && git push -qf origin "$1" 2>/dev/null && git rev-parse HEAD
    }
    st="$(mktemp_ conflict/60-qa)" || { bad "임시 브랜치 준비 실패"; exit 1; }
    se="$(mktemp_ tmp-evil backend/src/main/java/A.java)" || { bad "앱 섞인 임시 브랜치 준비 실패"; exit 1; }
    git checkout -q -B tmp-extra "$st" && echo x >> docs/a.md && git commit -qam "#60 더" && git push -q origin tmp-extra 2>/dev/null; sx="$(git rev-parse HEAD)"
    git checkout -q qa
    qa1="$(git rev-parse origin/qa)"
    temp_prs() {   # temp_prs <임시 HEAD> — 원 PR(42) + 임시 PR(43) + prod PR(44)
      { pr_kv qa 42 issue/60-doc "$sd" "" docs/a.md; pr_kv qa 43 conflict/60-qa "$1" "" docs/a.md backend/src/main/java/Noise.java
        pr_kv prod 44 issue/60-doc "$sd" "" docs/a.md; } > "$STUB_PRS"
    }
    temp_prs "$st"
    check "카드 — (#496) 임시 PR + prod PR 이 카드 한 장 · 다른 이슈 파일 목록은 무시" 0 "승인 대상 qa+prod · qa PR #43 · HEAD $st · prod PR #44 · HEAD $sd" "승인 대상 prod · PR #44" -- bash scripts/review.sh brief --dialog questions
    temp_prs "$se"
    temp_prs "$sx"
    { pr_kv qa 43 conflict/61-qa "$st" "" docs/a.md; pr_kv prod 44 issue/60-doc "$sd" "" docs/a.md; } > "$STUB_PRS"
    # approve — 승인용 가짜 gh (PR 43 = 임시 · 44 = 이슈 브랜치)
    # 임시 PR 을 따로 머지한 뒤 — qa PR 없이 prod PR 만 (최신 QAS 는 이슈 커밋이 없는 태그)
    git tag QAS-20261201-01 origin/prod && git push -q origin QAS-20261201-01 2>/dev/null
    pr_kv prod 44 issue/60-doc "$sd" "" docs/a.md > "$STUB_PRS"
    check "카드 — (#496) qa 에 없는 도구 변경 prod PR 은 지금처럼 「검수 먼저」" 0 "최신 검수 QAS-20261201-01 에 없음" "QAS 포함 확인 생략" -- bash scripts/review.sh brief
    git push -q origin "$st":qa 2>/dev/null || { bad "qa 반영 준비 실패"; exit 1; }
    check "카드 — (#496) qa 에 들어간 도구 변경 prod PR 은 QAS 확인 생략" 0 "QAS 포함 확인 생략" "에 없음 — 검수 먼저" -- bash scripts/review.sh brief
    ss="$(git rev-parse origin/issue/61-scr)"
    pr_kv prod 44 issue/61-scr "$ss" "" scripts/x.sh > "$STUB_PRS"
    cp "$W/tc/gh-approve" "$stub/gh"
    mkdir -p "$stub/t"; cp "$stub/gh" "$stub/t/gh.real"
    cat > "$stub/t/gh" <<'STUBEOF'
#!/usr/bin/env bash
if [ "$1 $2" = "pr view" ] && [ "$3" = 43 ]; then STUB_HR="$STUB_QHR" STUB_SHA="$STUB_QSHA"; export STUB_HR STUB_SHA; fi
exec "$(dirname "$0")/gh.real" "$@"
STUBEOF
    chmod +x "$stub/t/gh" "$stub/t/gh.real"
    export PATH="$stub/t:$PATH" STUB_HR=issue/60-doc STUB_SHA="$sd" STUB_QHR=conflict/60-qa
    : > "$STUB_LOG"
    git push -qf origin "$qa1:refs/heads/qa" 2>/dev/null   # 임시 PR 이 아직 qa 에 머지되기 전 상태 (시험 레포)
    check "qa+prod 승인 — (#496) 앱 파일이 섞인 임시 PR 은 머지하지 않음" 1 "qa 에 들어가는 변경" "" -- env STUB_QSHA="$se" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$se" --head "$sd" --merge
    check "qa+prod 승인 — (#496) 커밋이 더 있는 임시 PR 은 머지하지 않음" 1 "머지 커밋 1개" "" -- env STUB_QSHA="$sx" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$sx" --head "$sd" --merge
    check "qa+prod 승인 — (#496) 다른 이슈의 임시 PR 은 머지하지 않음" 1 "아님" "" -- env STUB_QHR=conflict/61-qa STUB_QSHA="$st" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$st" --head "$sd" --merge
    check "qa+prod 승인 — (#496) 머지된 임시 PR 도 카드의 SHA 가 다르면 멈춤" 1 "HEAD 가 브리핑과 다름" "" -- env STUB_QST=MERGED STUB_QSHA="$st" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$sx" --head "$sd" --merge
    [ ! -s "$STUB_LOG" ] && ok "거부 사례 — 머지 호출 없음" || bad "거부해야 하는데 머지됨" "$(cat "$STUB_LOG")"
    check "qa+prod 승인 — (#496) 임시 PR → prod 차례로 머지 · QAS 안내 없음" 0 "qa + prod 머지 완료" "QAS 릴리스는 「검수" -- env STUB_QSHA="$st" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$st" --head "$sd" --merge
    [ "$(tr '\n' ' ' < "$STUB_LOG")" = "MERGE 43 MERGE 44 " ] && ok "머지 순서 임시(43) → prod(44)" || bad "머지 순서가 다름" "$(cat "$STUB_LOG")"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/tc/pass4"
  ) || { bad "충돌 임시 PR 짝 시험"; return; }
  PASS="$(cat "$W/tc/pass4")"
}

# tool-tests.sh 묶음 고르기 (#385) — 돌리지 않고 고른 묶음만 확인
t_toolpick() {
  echo "[brief] tool-tests.sh 묶음 고르기 (#385) — 바꾼 파일 → 묶음"
  mkrepo pick || { bad "묶음 고르기 시험 레포 준비 실패"; return; }
  local work="$W/pick/work"
  branch "$work" issue/71-w prod scripts/tests/wiki.sh "#71 묶음 파일" && branch "$work" issue/72-b issue/71-w scripts/thread.sh "#72 스크립트도" \
    && branch "$work" issue/73-c prod scripts/tests/common.sh "#73 공통" \
    && branch "$work" issue/74-r prod scripts/review.sh "#74 승인" && branch "$work" issue/75-m prod scripts/check-mix.sh "#75 혼입" || { bad "시험 브랜치 준비 실패"; return; }
  (
    cd "$work" || exit 1
    check "묶음 고르기 — (정상) tests/<묶음>.sh 만 바뀌면 그 묶음만" 0 "wiki" " " -- bash scripts/tool-tests.sh issue/71-w --print-bundles
    check "묶음 고르기 — (정상 #1141) review.sh 를 바꾸면 이어 쌓기 승인 시험이 든 stack 묶음도" 0 "brief stack" "" -- bash scripts/tool-tests.sh issue/74-r --print-bundles
    check "묶음 고르기 — (정상 #1141) check-mix.sh 를 바꾸면 stack 묶음도" 0 "stack" "" -- bash scripts/tool-tests.sh issue/75-m --print-bundles
    check "묶음 고르기 — (정상) 스크립트도 바뀌면 그 스크립트의 묶음을 더함" 0 "wiki thread" "brief" -- bash scripts/tool-tests.sh issue/72-b --print-bundles
    check "묶음 고르기 — (예외) tests/common.sh 가 바뀌면 전체" 0 "" "" -- bash -c 'o=" $(bash scripts/tool-tests.sh issue/73-c --print-bundles) " || exit 1; for b in judge check release brief wiki issues conflict handoff thread; do case "$o" in *" $b "*) ;; *) echo "빠짐: $b"; exit 1 ;; esac; done'   # 순서는 보지 않고 이름이 모두 있는지만(#1290 — 새 묶음이 끼어도 그대로)
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/pick/pass"
  ) || { bad "tool-tests.sh 묶음 고르기 시험"; return; }
  PASS="$(cat "$W/pick/pass")"
}

# 묶음 파일 자동 등록 (#470) — 파일 하나만 더하면 실행 · 전체 · tool-tests.sh 에 나온다
t_bundleauto() {
  echo "[brief] 시험 묶음 자동 등록 (#470) — 새 묶음 파일 하나"
  mkrepo auto || { bad "자동 등록 시험 레포 준비 실패"; return; }
  local work="$W/auto/work"
  (
    cd "$work" || exit 1
    export _AX_GITBASH_INNER=1
    git checkout -q -b issue/74-new prod || exit 1
    printf '# 새 묶음\n# 묶음순서: 5\n# 설명: 새 묶음 설명\nbundle_zz-new() { ok "새 사례"; }\n' > scripts/tests/zz-new.sh
    git add -A && git commit -qm "#74 새 묶음" && git push -q origin issue/74-new 2>/dev/null || exit 1
    check "자동 등록 — (정상) tool-tests.sh 가 새 묶음 파일만 고름" 0 "zz-new" "wiki" -- bash scripts/tool-tests.sh issue/74-new --print-bundles
    check "자동 등록 — (정상) 기준에 없는 새 묶음은 기준 실패 없이 한 줄" 0 "스크립트 시험: zz-new 통과 1 · 실패 0 · 새 실패 0 " "" -- env TOOL_TESTS_NO_CACHE=1 bash scripts/tool-tests.sh issue/74-new
    check "자동 등록 — (정상) 이름으로 실행" 0 "결과: 통과 1 · 실패 0" "" -- bash scripts/test-scripts.sh zz-new
    find scripts/tests -name '*.sh' ! -name common.sh ! -name zz-new.sh ! -name wiki.sh -delete   # 전체 실행은 작은 묶음 둘로
    check "자동 등록 — (정상) 전체 실행에 포함" 0 "  zz-new    통과 1 " "" -- bash scripts/test-scripts.sh
    check "자동 등록 — (예외) 모르는 이름 거절" 2 "알 수 없는 묶음: zzz" "" -- bash scripts/test-scripts.sh zzz
    check "자동 등록 — (예외) common 은 묶음이 아님" 2 "알 수 없는 묶음: common" "" -- bash scripts/test-scripts.sh common
    check "자동 등록 — (예외 #764 · #959) 묶음 이름 여럿 중 모르는 이름이 있으면 아무것도 안 돌고 거절" 2 "알 수 없는 묶음: zzz" "결과: 통과" -- bash scripts/test-scripts.sh zz-new zzz wiki
    check "자동 등록 — (정상 #959) 묶음 이름이 둘이면 둘 다 돌고 합계" 0 "  zz-new    통과 1 " "" -- bash scripts/test-scripts.sh zz-new wiki
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/auto/pass"
  ) || { bad "시험 묶음 자동 등록 시험"; return; }
  PASS="$(cat "$W/auto/pass")"
}

# tool-tests.sh 결과 재사용 (#385) — 실제 git · 가장 빠른 wiki 묶음으로
t_toolcache() {
  echo "[brief] tool-tests.sh 결과 재사용 (#385) — 같은 scripts 트리 · 같은 기준만"
  mkrepo cache || { bad "결과 재사용 시험 레포 준비 실패"; return; }
  local work="$W/cache/work"
  branch "$work" issue/70-c prod scripts/x.sh "#70 스크립트" || { bad "시험 브랜치 준비 실패"; return; }
  (
    cd "$work" || exit 1
    unset TOOL_TESTS_NO_CACHE   # 바깥 실행의 값이 재사용 사례에 새지 않게
    TT="bash scripts/tool-tests.sh issue/70-c --bundles wiki"; C="$work/.git/tool-tests-cache"
    check "재사용 — 첫 실행은 돌림" 0 "스크립트 시험을 돌립니다" "(재사용)" -- $TT
    line1="$(grep '^스크립트 시험:' <<< "$OUT")"
    check "재사용 — (정상) 다시 실행하면 재사용 · 돌리지 않음" 0 "(재사용) 이슈 브랜치 · wiki" "돌립니다" -- $TT
    [ "$(grep '^스크립트 시험:' <<< "$OUT")" = "$line1" ] \
      && ( . scripts/gh-lib.sh && tool_tests_ok "- $line1" ) && ok "재사용 — 결과 줄은 첫 실행과 같고 prod 머지 조건 형식" || bad "재사용 결과가 다름" "$OUT"
    for f in "$C"/branch-*; do sed '$d' "$f" > "$f.cut" && mv "$f.cut" "$f"; done
    check "재사용 — (예외) 저장 파일이 깨지면 다시 돌림" 0 "스크립트 시험을 돌립니다" "(재사용) 이슈 브랜치" -- $TT
    for f in "$C"/branch-*; do printf 'tool-tests-cache 2\nowner %s\npass 3\nfail 1\n저장된 실패\nend\n' "$( . scripts/test-cache.sh; tc_owner )" > "$f"; done
    check "재사용 — (예외 #1012) 저장된 실패 결과는 재사용하지 않고 다시 돌림" 0 "스크립트 시험을 돌립니다" "(재사용) 이슈 브랜치" -- $TT
    grep -q '^스크립트 시험: wiki 통과 [1-9][0-9]* · 실패 0 · 새 실패 0 ' <<< "$OUT" && ok "재사용 — (#1012) 저장된 실패가 새 실패로 넘어가지 않음" || bad "저장된 실패가 판정에 쓰임" "$OUT"
    rm -f "$C"/newfail-*   # 직전 새 실패 기록(#406)이 있으면 같은 실패에서 멈추므로 지우고 재사용만 본다
    check "재사용 — TOOL_TESTS_NO_CACHE=1 이면 다시 돌림" 0 "새 실패 0" "(재사용)" -- env TOOL_TESTS_NO_CACHE=1 $TT
    git checkout -q issue/70-c && printf 'x' >> scripts/x.sh && git commit -qam "#70 한 글자" && git push -q origin issue/70-c 2>/dev/null
    check "재사용 — (예외) scripts/ 가 한 글자라도 다르면 브랜치 쪽은 다시 돌림" 0 "스크립트 시험을 돌립니다" "(재사용) 이슈 브랜치" -- $TT
    # (#1012) 열쇠 — docs 만 바뀌어도 다시 돌림(옛 열쇠는 scripts 트리뿐이라 재사용해 버림) · 주인이 다르면 안 씀 · 실행 환경이 다르면 다른 열쇠 · 장부는 묶음마다 한 줄
    $TT >/dev/null 2>&1; : > "$TEST_LEDGER_FILE"
    git checkout -q issue/70-c && echo "문서 한 줄" >> docs/a.md && git commit -qam "#70 docs" && git push -q origin issue/70-c 2>/dev/null
    check "재사용 — (예외 #1012) docs 만 바뀌어도 브랜치 쪽은 다시 돌림" 0 "스크립트 시험을 돌립니다" "(재사용) 이슈 브랜치" -- env TEST_CALLER=pr.sh $TT
    [ "$(awk -F'\t' '$2=="pr.sh" && $3=="wiki" && $7=="아니오"' "$TEST_LEDGER_FILE" | wc -l | tr -d ' ')" = 1 ] && ok "장부 — (#1012) 돌린 묶음은 부른 곳(pr.sh) · 재사용 아니오 로 한 줄만(test-scripts.sh 가 또 쓰지 않음)" || bad "장부 줄이 없거나 두 번 남음" "$(cat "$TEST_LEDGER_FILE")"
    for f in "$C"/branch-*; do sed -i 's/^owner .*/owner 다른사람/' "$f"; done
    check "재사용 — (예외 #1012) 저장 자리 주인이 다르면 쓰지 않고 다시 돌림" 0 "스크립트 시험을 돌립니다" "(재사용) 이슈 브랜치" -- $TT
    [ "$( . scripts/test-cache.sh; AX_RUNNER=wsl tc_file x branch k wiki )" != "$( . scripts/test-cache.sh; AX_RUNNER=gitbash tc_file x branch k wiki )" ] && ok "재사용 — (예외 #1012) 실행 환경(WSL · Git Bash)이 다르면 다른 열쇠" || bad "실행 환경이 열쇠에 안 들어감"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/cache/pass"
  ) || { bad "tool-tests.sh 결과 재사용 시험"; return; }
  PASS="$(cat "$W/cache/pass")"
}

# tool-tests.sh 기준 쪽 (#402) — 이슈 브랜치에서 실패한 묶음만. 시험 실행기를 가짜로 바꿔 어느 쪽에서 무엇이 돌았는지 기록한다
t_toollazy() {
  echo "[brief] tool-tests.sh 기준 쪽 (#402) — 실패한 묶음만 기준에서"
  mkrepo lazy || { bad "기준 쪽 시험 레포 준비 실패"; return; }
  local work="$W/lazy/work"
  (
    cd "$work" || exit 1
    export STUB_RUNS="$W/lazy/runs" TOOL_TESTS_NO_CACHE=1
    mk() {   # mk <브랜치> <분기점> <judge 실패 사례 이름…> — 가짜 실행기: 모든 묶음 통과 1 · judge 만 지정한 사례가 실패
      local br="$1" from="$2" n; shift 2
      git checkout -q -b "$br" "$from" || return 1
      {
        echo 'echo "$(basename "$PWD") $1" >> "$STUB_RUNS"'
        echo 'echo "  ✅ 통과 사례"'
        for n in "$@"; do echo "[ \"\$1\" != judge ] || echo '  ❌ $n'"; done
        echo 'echo "결과: 끝"'
      } > scripts/test-scripts.sh
      git add -A && git commit -qm "#80 $br" && git push -q origin "$br" 2>/dev/null
    }
    mk issue/80-ok prod && mk issue/81-base prod 원래실패 && mk issue/82-new issue/81-base 원래실패 새사례 && git checkout -q prod || exit 1
    : > "$STUB_RUNS"
    check "기준 쪽 — (정상 #402) 브랜치 모두 통과 → 새 실패 0" 0 "스크립트 시험: judge 통과 1 · 실패 0 · 새 실패 0 (기준 prod " "실패한 묶음만" -- bash scripts/tool-tests.sh issue/80-ok --base origin/issue/81-base --bundles "judge wiki"
    [ "$(sort "$STUB_RUNS" | tr '\n' ',')" = "branch judge,branch wiki," ] && ok "기준 쪽 — 브랜치가 통과하면 기준은 돌지 않음" || bad "돌린 것이 다름" "$(cat "$STUB_RUNS")"
    : > "$STUB_RUNS"
    [ ! -e "$work/.git/tool-tests-logs" ] && ok "로그 — (#472) 모두 통과하면 남기지 않음" || bad "통과인데 로그가 남음" "$(ls "$work/.git/tool-tests-logs")"
    check "기준 쪽 — (정상 #402) 실패가 있으면 기준과 비교해 새 실패만 셈" 0 "스크립트 시험: judge 통과 1 · 실패 2 · 새 실패 1 (기준 prod " "" -- bash scripts/tool-tests.sh issue/82-new --base origin/issue/81-base --bundles "judge wiki"
    grep -qF "새 실패 [judge]: 새사례" <<< "$OUT" && grep -qF "기존 실패 [judge](기준에서도 실패): 원래실패" <<< "$OUT" \
      && ok "기준 쪽 — 사례 이름으로 새 · 기존 실패를 구분" || bad "구분이 다름" "$OUT"
    [ "$(sort "$STUB_RUNS" | tr '\n' ',')" = "base judge,branch judge,branch wiki," ] && ok "기준 쪽 — 실패한 묶음(judge)만 기준에서 돎" || bad "돌린 것이 다름" "$(cat "$STUB_RUNS")"
    local lg; lg="$(sed -n 's/^실패 로그 (branch · judge): //p' <<< "$OUT")"
    [ -f "$lg" ] && grep -qF "❌ 새사례" "$lg" && grep -q '^실패 로그 (base · judge): ' <<< "$OUT" && ! grep -q '^실패 로그 (.* · wiki)' <<< "$OUT" \
      && ok "로그 — (#472) 실패한 묶음만 남기고 경로를 출력 · 임시 폴더가 지워져도 남음" || bad "실패 로그 이상" "$OUT"
    for n in 1 2 3; do : > "$work/.git/tool-tests-logs/2000010$n-000000-branch-x-judge.log"; done
    TOOL_TESTS_LOG_KEEP=3 bash scripts/tool-tests.sh issue/82-new --base origin/issue/81-base --bundles wiki >/dev/null 2>&1
    : > "$STUB_RUNS"
    check "직전 새 실패 — (#406) 또 새 실패면 멈춤 · 줄 없음" 1 "또 새 실패: judge" "스크립트 시험: " -- bash scripts/tool-tests.sh issue/82-new --base origin/issue/81-base --bundles "judge wiki"
    [ "$(sort "$STUB_RUNS" | tr '\n' ',')" = "base judge,branch judge," ] && ok "직전 새 실패 — 나머지 묶음(wiki)은 돌지 않음" || bad "돌린 것이 다름" "$(cat "$STUB_RUNS")"
    mk issue/83-fix issue/81-base && git push -q -f origin issue/83-fix:issue/82-new 2>/dev/null || exit 1
    : > "$STUB_RUNS"
    check "직전 새 실패 — (#406) 고쳐지면 전부 돌고 줄을 냄" 0 "스크립트 시험: wiki 통과 1 · 실패 0 · 새 실패 0 (기준 prod " "또 새 실패" -- bash scripts/tool-tests.sh issue/82-new --base origin/issue/81-base --bundles "judge wiki"
    [ ! -e "$work/.git/tool-tests-cache/newfail-issue_82-new" ] && ok "직전 새 실패 — 고쳐지면 기록을 지움" || bad "기록이 남음"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/lazy/pass"
  ) || { bad "tool-tests.sh 기준 쪽 시험"; return; }
  PASS="$(cat "$W/lazy/pass")"
}

# qa 카드의 파일 수 · 분류 · +/− 는 이슈가 바꾼 것 기준 (#459) — 공통 조상이 여럿인 실제 레포 · 가짜 gh 는 섞인 값을 준다
t_qasum() {
  echo "[brief] qa 카드 요약은 이슈 변경 기준 (#459)"
  mkrepo qs || { bad "qa 요약 시험 레포 준비 실패"; return; }
  local d="$W/qs" work="$W/qs/work" stub="$W/qs/stub" sha
  mkdir -p "$stub"
  branch "$work" issue/90-a prod docs/other.md "#90 다른 문서" || { bad "시험 브랜치 준비 실패"; return; }
  branch "$work" issue/91-b prod frontend/src/styles.css "#91 화면" || { bad "시험 브랜치 준비 실패"; return; }
  sha="$(git -C "$work" rev-parse origin/issue/91-b)"
  cat > "$stub/gh" <<STUBEOF
#!/usr/bin/env bash
case "\$1 \$2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "\$*" in
      *pullRequests*)
        printf '@@@@PR qa 91\ntitle=#91 제목\nauthor=dev\ndate=12/16\nhead=issue/91-b\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=148\ndel=52\nurl=https://github.com/test/sample/pull/91\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=빌드 확인: 성공\nhold=\ncommits=변경\nfile=frontend/src/styles.css\nfile=docs/other.md\nfile=scripts/x.sh\n' "\${STUB_SHA:-$sha}" ;;
    esac ;;
  "pr view")
    printf 'PR #91 · #91 제목\n대상: issue/91-b → qa · 작성 dev · 2026-12-16 · 머지 MERGEABLE · 리뷰 아직 · +148 -52\nPR: https://github.com/test/sample/pull/91\n검사: 혼입 검사: 통과\nHEAD: %s\n@@files\n  frontend/src/styles.css  +100 -50\n  docs/other.md  +48 -2\n' "\${STUB_SHA:-$sha}" ;;
  "issue view") printf '제목: #91 화면\n' ;;
  "pr diff") printf '+++ b/docs/other.md\n' ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git config url."$d/origin.git".insteadOf https://github.com/test/sample.git
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    check "show — (정상 #473) 이슈 변경의 파일 · +/− (brief 와 같은 1개 +1 −0) · 다른 이슈 파일 없음" 0 "  frontend/src/styles.css  +1 -0" "docs/other.md" -- bash scripts/review.sh show 91
    grep -qF "리뷰 아직 · +1 -0" <<< "$OUT" && [ "$(grep -cE '^  .+  \+[0-9]+ -[0-9]+$' <<< "$OUT")" = 1 ] && grep -qF '+++ b/frontend/src/styles.css' <<< "$OUT" \
      && ok "show — 머리 합계 · 파일 수 · 변경 내용이 이슈 변경" || bad "show 값이 다름" "$OUT"
    check "qa 카드 — (정상) 섞인 GitHub 값이 아니라 이슈 변경의 분류 · 파일 수 · +/−" 0 "| 🖥 FE · 파일 1개 +1 −0 |" "파일 3개" -- bash scripts/review.sh brief qa
    check "qa 카드 — (예외) 커밋을 못 가져오면 GitHub 값 + 「확인 못 함」 · 승인 권장 아님" 0 "❔ 파일 요약 확인 못 함(GitHub 값)" "승인 권장 |" -- env STUB_SHA=cccccccccccccccccccccccccccccccccccccccc bash scripts/review.sh brief qa
    git push -q origin "$sha:refs/heads/prod" 2>/dev/null
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$d/pass"
  ) || { bad "qa 카드 요약"; return; }
  PASS="$(cat "$d/pass")"
}

# DB 변경 표시 · 선행 이슈 경고 (#637) — 패턴은 origin/prod 의 scripts/db-patterns.conf · 가짜 gh · 실제 git
t_dbpre() {
  echo "[brief] qa 카드 — DB 변경 표시 (패턴 파일) · 선행 이슈 경고 (#637)"
  mkrepo dbp || { bad "DB 시험 레포 준비 실패"; return; }
  local d="$W/dbp" work="$W/dbp/work" stub="$W/dbp/stub" sha81 sha82 sha83 sha84 sha85 sha86
  mkdir -p "$stub"
  ( cd "$work" || exit 1
    # 옮기기만 한 파일(#1284) — prod 에 엔티티 파일을 두고, #85 는 폴더만 옮김(package · import 줄만 바뀜) · #86 은 옮기면서 칸을 더함
    git checkout -q prod && printf 'package demo;\n\nimport demo.Other;\n\n@Entity\nclass M {\n  Long id;\n  String name;\n  String memo;\n  int count;\n}\n' > backend/src/main/java/M.java && git add -A && git commit -qm "엔티티 M" && git push -q origin prod
    # 새 API 주소(#1284) — prod 에 컨트롤러 하나(앞부분 /api/posts · 주소 셋). mkapi <번호> <새 파일의 @RequestMapping 줄> [더할 주소 줄] — 삭제 주소를 새 파일로 옮긴 브랜치
    git checkout -q prod && printf '@RequestMapping("/api/posts")\nclass PC {\n  @GetMapping("/{id}")\n  void get() {}\n  //\n  //\n  //\n  //\n  @PostMapping\n  void add() {}\n  //\n  //\n  //\n  //\n  @DeleteMapping("/{id}")\n  void del() {}\n}\n' > backend/src/main/java/PC.java && git add -A && git commit -qm "컨트롤러 PC" && git push -q origin prod
    mkapi() { git checkout -q -b "issue/$1-api" prod && sed -i '/@DeleteMapping/,/void del/d' backend/src/main/java/PC.java && printf '%s\nclass PD {\n  @DeleteMapping("/{id}")\n  void del() {}\n%s}\n' "$2" "${3:-}" > backend/src/main/java/PD.java && git add -A && git commit -qm "#$1 옮김" && git push -q origin "issue/$1-api"; }
    mkapi 91 '@RequestMapping("/api/posts")' && mkapi 92 '@RequestMapping("/api/other")' && mkapi 94 '@RequestMapping("/api/posts")' $'  @GetMapping("/new")\n  void n() {}\n' && mkapi 95 '@RequestMapping(value = "/api/posts")' && mkapi 97 '@RequestMapping("/api/posts")' $'  @PostMapping\n  void add2() {}\n'
    git checkout -q -b issue/93-api prod && sed -i 's#@RequestMapping("/api/posts")#@RequestMapping("/api/p2")#' backend/src/main/java/PC.java && git commit -qam "#93 앞부분만 바꿈" && git push -q origin issue/93-api
    # 이름만 바뀌어도 실제 DB 변경인 것(#1284 재작업) — 마이그레이션 파일 번호 바꿈 · 시험 폴더의 sql → main · 시험 폴더의 엔티티 → main
    git checkout -q prod && mkdir -p backend/src/main/resources/db/migration backend/src/test/resources backend/src/test/java && printf 'create table a (id int);\n' > backend/src/main/resources/db/migration/V1__init.sql && printf 'create table t (id int);\n' > backend/src/test/resources/t.sql && printf '@Entity\nclass TE {\n  Long id;\n}\n' > backend/src/test/java/TE.java && git add -A && git commit -qm "마이그레이션 · 시험 파일" && git push -q origin prod
    mvdb() { git checkout -q -b "issue/$1-db" prod && mkdir -p "$(dirname "$3")" && git mv "$2" "$3" && git commit -qm "#$1 이름만 바꿈" && git push -q origin "issue/$1-db"; }
    mvdb 87 backend/src/main/resources/db/migration/V1__init.sql backend/src/main/resources/db/migration/V2__init.sql && mvdb 88 backend/src/test/resources/t.sql backend/src/main/resources/t.sql && mvdb 89 backend/src/test/java/TE.java backend/src/main/java/TE.java
    git checkout -q -b issue/96-api prod && printf '@RequestMapping("/api/new")\nclass NC {\n  @GetMapping\n  void list() {}\n  @PostMapping("/x")\n  void x() {}\n}\n' > backend/src/main/java/NC.java && git add -A && git commit -qm "#96 새 컨트롤러" && git push -q origin issue/96-api
    git checkout -q -b issue/85-mv prod && mkdir -p backend/src/main/java/m && git mv backend/src/main/java/M.java backend/src/main/java/m/M.java && sed -i 's/^package demo;/package demo.m;/; s/^import demo.Other;/import demo.x.Other;/' backend/src/main/java/m/M.java && git add -A && git commit -qm "#85 옮김" && git push -q origin issue/85-mv
    git checkout -q -b issue/86-mvchg prod && mkdir -p backend/src/main/java/m2 && git mv backend/src/main/java/M.java backend/src/main/java/m2/M.java && sed -i 's/^package demo;/package demo.m2;/; s/^  int count;/  int count;\n  String added;/' backend/src/main/java/m2/M.java && git add -A && git commit -qm "#86 옮기며 칸 추가" && git push -q origin issue/86-mvchg
    git checkout -q -b issue/81-ent prod && printf '@Entity\nclass E {}\n' > backend/src/main/java/E.java && git add -A && git commit -qm "#81 엔티티" && git push -q origin issue/81-ent
    git checkout -q -b issue/82-doc prod && echo x >> docs/a.md && git add -A && git commit -qm "#82 문서" && git push -q origin issue/82-doc
    git checkout -q -b issue/83-foo prod && echo x > docs/data.foo && git add -A && git commit -qm "#83 foo" && git push -q origin issue/83-foo
    git checkout -q -b issue/84-big prod && { printf "@Entity\nclass Big {}\n"; head -c 3000000 /dev/zero | tr "\\0" "x" | fold -w 80; } > backend/src/main/java/Big.java && git add -A && git commit -qm "#84 큰 엔티티" && git push -q origin issue/84-big
    git checkout -q prod ) || { bad "DB 시험 브랜치 준비 실패"; return; }
  sha81="$(git -C "$work" rev-parse origin/issue/81-ent)"; sha82="$(git -C "$work" rev-parse origin/issue/82-doc)"; sha83="$(git -C "$work" rev-parse origin/issue/83-foo)"; sha84="$(git -C "$work" rev-parse origin/issue/84-big)"
  sha85="$(git -C "$work" rev-parse origin/issue/85-mv)"; sha86="$(git -C "$work" rev-parse origin/issue/86-mvchg)"
  cat > "$stub/gh" <<STUBEOF
#!/usr/bin/env bash
pr() { printf '@@@@PR qa %s\ntitle=#%s 제목\nauthor=dev\ndate=12/16\nhead=%s\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/%s\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=빌드 확인: 성공\nhold=\ncommits=변경\nfile=%s\n' "\$1" "\$1" "\$2" "\$3" "\$1" "\$4"; }
case "\$1 \$2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "\$*" in
      *issueOrPullRequest*) printf '@@@@ISS 82\nititle=문서\n@@\n## 목적\n문서\n선행: #7\n' ;;
      *pullRequests*) case "\$STUB_ONLY" in 81) pr 81 issue/81-ent $sha81 backend/src/main/java/E.java ;; 82) pr 82 issue/82-doc $sha82 docs/a.md ;; 83) pr 83 issue/83-foo $sha83 docs/data.foo ;; 84) pr 84 issue/84-big $sha84 backend/src/main/java/Big.java ;; 85) pr 85 issue/85-mv $sha85 backend/src/main/java/m/M.java ;; 86) pr 86 issue/86-mvchg $sha86 backend/src/main/java/m2/M.java ;; 9[1-7]) pr \$STUB_ONLY issue/\$STUB_ONLY-api \$(git rev-parse origin/issue/\$STUB_ONLY-api) backend/src/main/java/PD.java ;; 8[7-9]) pr \$STUB_ONLY issue/\$STUB_ONLY-db \$(git rev-parse origin/issue/\$STUB_ONLY-db) "\$STUB_FILE" ;; esac ;;
    esac ;;
  "pr diff") : ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git config url."$d/origin.git".insteadOf https://github.com/test/sample.git
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    check "DB — (예외) 패턴 설정이 없으면 판정하지 않고 알림" 0 "DB 변경 판정 안 함(설정 없음)" "⚠ DB 변경:" -- env STUB_ONLY=81 bash scripts/review.sh brief qa
    git checkout -q prod && cp "$HERE/db-patterns.conf" scripts/db-patterns.conf && git add scripts/db-patterns.conf && git commit -qm "패턴" && git push -q origin prod 2>/dev/null || exit 1
    check "DB — (정상) 엔티티(@Entity) 파일이 바뀐 PR 에 🟡 DB 변경 줄 · 설정 없음 알림은 없음" 0 "⚠ DB 변경: backend/src/main/java/E.java" "판정 안 함" -- env STUB_ONLY=81 bash scripts/review.sh brief qa
    grep -qF '🟡 확인 후' <<< "$OUT" && ok "DB — 의견이 🟡 확인 후" || bad "DB — 의견이 🟡 이 아님" "$OUT"
    printf '경로 \\.foo$\n' >> scripts/db-patterns.conf && git commit -qam "패턴 .foo" && git push -q origin prod 2>/dev/null || exit 1
    check "DB — (정상) 패턴 파일만 바꾸면(스크립트 그대로) 다른 경로도 판정" 0 "⚠ DB 변경: docs/data.foo" "" -- env STUB_ONLY=83 bash scripts/review.sh brief qa
    check "DB — (경계 #1245) 3MB 가 넘는 엔티티 파일도 DB 변경 경고가 빠지지 않음" 0 "⚠ DB 변경: backend/src/main/java/Big.java" "" -- env STUB_ONLY=84 bash scripts/review.sh brief qa
    check "DB — (경계 #1284) 내용은 그대로 두고 옮기기만 한 엔티티 파일(package · import 줄만 바뀜)은 DB 변경으로 뜨지 않음" 0 "이슈 #85" "⚠ DB 변경" -- env STUB_ONLY=85 bash scripts/review.sh brief qa
    check "DB — (경계 #1284) 옮기면서 내용도 바꾼 엔티티 파일은 DB 변경으로 뜸" 0 "⚠ DB 변경: backend/src/main/java/m2/M.java" "" -- env STUB_ONLY=86 bash scripts/review.sh brief qa
    check "DB — (예외 #1284) 마이그레이션 파일은 내용 그대로 이름만 바꿔도(V1 → V2) DB 변경으로 뜸 — 경로로 걸린 것은 빼지 않음" 0 "⚠ DB 변경: backend/src/main/resources/db/migration/V2__init.sql" "" -- env STUB_ONLY=87 STUB_FILE=backend/src/main/resources/db/migration/V2__init.sql bash scripts/review.sh brief qa
    check "DB — (예외 #1284) 시험 폴더의 sql 을 main 으로 옮기면 뜸" 0 "⚠ DB 변경: backend/src/main/resources/t.sql" "" -- env STUB_ONLY=88 STUB_FILE=backend/src/main/resources/t.sql bash scripts/review.sh brief qa
    check "DB — (예외 #1284) 시험 폴더의 엔티티를 main 으로 옮기면(소스 뿌리가 다름) 내용이 그대로여도 뜸" 0 "⚠ DB 변경: backend/src/main/java/TE.java" "" -- env STUB_ONLY=89 STUB_FILE=backend/src/main/java/TE.java bash scripts/review.sh brief qa
    check "API — (예외 #1284) 새 컨트롤러만 더하면(기준 쪽에 읽을 앞부분이 없음 · 경로 없는 @GetMapping 포함) 빼지 않고 뜸 · 경로 없는 줄도 보임" 0 "⚠ 새 API 주소: /api/new,@GetMapping,/x" "자리만 옮김" -- env STUB_ONLY=96 bash scripts/review.sh brief qa
    check "API — (경계 #1284) 주소 줄을 같은 앞부분(@RequestMapping)의 다른 파일로 옮기기만 하면 「새 API 주소」로 뜨지 않고 한 줄만 남김" 0 "ℹ 주소는 그대로 · 자리만 옮김 2건" "⚠ 새 API 주소" -- env STUB_ONLY=91 bash scripts/review.sh brief qa
    check "API — (경계 #1284) 다른 앞부분의 파일로 옮기면 빼지 않고 전부 뜸" 0 "⚠ 새 API 주소: /api/other,/{id}" "자리만 옮김" -- env STUB_ONLY=92 bash scripts/review.sh brief qa
    check "API — (경계 #1284) 앞부분만 바뀌어도 뜸" 0 "⚠ 새 API 주소: /api/p2" "자리만 옮김" -- env STUB_ONLY=93 bash scripts/review.sh brief qa
    check "API — (경계 #1284) 옮기면서 새 주소 하나를 더하면 그 하나만 뜸" 0 "⚠ 새 API 주소: /new —" "" -- env STUB_ONLY=94 bash scripts/review.sh brief qa
    grep -qF "ℹ 주소는 그대로 · 자리만 옮김 2건" <<< "$OUT" && ok "API — (경계 #1284) 옮긴 둘은 「자리만 옮김 2건」" || bad "옮긴 것 줄이 다름" "$OUT"
    check "API — (예외 #1284) 옮기면서 경로 글자 없는 새 주소(@PostMapping)를 더하면 ⚠ 로 뜸 — 버리지 않음" 0 "⚠ 새 API 주소: @PostMapping /api/posts —" "" -- env STUB_ONLY=97 bash scripts/review.sh brief qa
    check "API — (예외 #1284) 앞부분을 못 읽는 표기(value =)면 빼지 않고 전부 뜸" 0 "⚠ 새 API 주소: /api/posts,/{id}" "자리만 옮김" -- env STUB_ONLY=95 bash scripts/review.sh brief qa
    check "선행 — (정상) 본문 「선행: #7」 인데 qa 에 #7 이 없으면 경고" 0 "⚠ 선행 #7 이 qa 에 아직 없음" "" -- env STUB_ONLY=82 bash scripts/review.sh brief qa
    git checkout -q qa && git commit -q --allow-empty -m "#7 선행 변경" && git push -q origin qa 2>/dev/null || exit 1
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$d/pass"
  ) || { bad "DB 변경 · 선행 경고"; return; }
  PASS="$(cat "$d/pass")"
}

# 승인 직전 재확인 (#502) — 검토 보고서의 재현 사례 · 지금 정상 경로 (실제 git · 가짜 gh)
t_recheck() {
  echo "[brief] 승인 직전 재확인 (#502)"
  mkrepo rc || { bad "재확인 시험 레포 준비 실패"; return; }
  local work="$W/rc/work" stub="$W/rc/stub"
  mkdir -p "$stub"
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr view")
    case "$*" in
      *"--json body"*) echo "" ;;
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_SHA" ;;
      *author*) printf 'OPEN\t%s\tauthor\t%s\t%s\tfalse\t제목\n' "$STUB_BASE" "$STUB_HR" "$STUB_SHA" ;;
      *) printf 'OPEN\t%s\t%s\t%s\tfalse\n' "$([ "$3" = 43 ] && echo qa || echo prod)" "$STUB_HR" "$STUB_SHA" ;;
    esac ;;
  "pr merge") echo "MERGE $3" >> "$STUB_LOG" ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_LOG="$W/rc/log"; : > "$STUB_LOG"
    ap() {   # ap <대상> <head> [SHA] — 그 PR 의 승인 · 머지
      local s="${3:-$(git rev-parse "origin/$2")}"
      STUB_BASE="$1" STUB_HR="$2" STUB_SHA="$s" bash scripts/review.sh approve "$1" pr:43 --head "$s" --merge
    }
    git tag -a PROD-20261201-01 -m p && git push -q origin PROD-20261201-01 2>/dev/null
    branch "$work" issue/92-ok prod frontend/src/main.ts "#92 화면" || exit 1
    branch "$work" issue/93-late prod backend/src/main/java/A.java "#93 앱" || exit 1
    check "QAS 태그가 하나도 없는 prod 승인 → 거부" 1 "원격에 QAS- 태그가 없음" "머지 완료" -- ap prod issue/92-ok
    git checkout -q qa && git merge -q --no-ff -m "#92 qa" origin/issue/92-ok && git push -q origin qa 2>/dev/null || exit 1
    git tag -a QAS-20261201-01 -m q && git push -q origin QAS-20261201-01 2>/dev/null
    check "(정상) 일반 prod — 최신 QAS 에 있으면 승인 · 머지" 0 "머지 완료 → prod" "" -- ap prod issue/92-ok
    check "최신 QAS 에 없는 이슈의 prod 승인 → 거부" 1 "최신 검수 QAS-20261201-01 에 없음" "머지 완료" -- ap prod issue/93-late
    : > "$STUB_LOG"
    check "qa → prod PR 승인 → 거부" 1 "승인할 수 없는 브랜치" "머지 완료" -- ap prod qa
    git push -q origin prod:dev 2>/dev/null
    check "dev → prod PR 승인 → 거부" 1 "승인할 수 없는 브랜치" "머지 완료" -- ap prod dev
    git push -q origin issue/92-ok:refs/heads/conflict/92-qa 2>/dev/null
    check "conflict/ → prod PR 승인 → 거부" 1 "승인할 수 없는 브랜치" "머지 완료" -- ap prod conflict/92-qa
    # qa 를 머지한 이슈 브랜치 (혼입)
    git checkout -q -b issue/94-mix prod && echo x >> docs/a.md && git commit -qam "#94 문서" && git merge -q --no-ff -m "qa 머지" origin/qa && git push -q origin issue/94-mix 2>/dev/null || exit 1
    check "qa 를 머지한 브랜치의 prod 승인 → 혼입 검사로 거부" 1 "혼입 검사 실패" "머지 완료" -- ap prod issue/94-mix
    check "qa 를 머지한 브랜치의 qa 승인 → 거부" 1 "혼입 검사 실패" "머지 완료" -- ap qa issue/94-mix
    # 보안 — 값은 시험 파일에 그대로 적지 않고 만들어 넣는다
    local_p=pass
    git checkout -q -b issue/96-sec prod && echo "// ${local_p}word = \"Zx81kQ0pLm\"" >> backend/src/main/java/A.java && git commit -qam "#96 앱" && git push -q origin issue/96-sec 2>/dev/null || exit 1
    check "PR 뒤 보안 검사에 걸리는 브랜치 → 거부 (값은 출력하지 않음)" 1 "보안 검사 실패" "Zx81kQ0pLm" -- ap qa issue/96-sec
    branch "$work" issue/97-chk prod backend/src/main/java/A.java "#97 앱" && git checkout -q issue/97-chk && echo 'class B { void f() { System.out.println(1); } }' > backend/src/main/java/B.java && git add -A && git commit -qm "#97 출력" && git push -q origin issue/97-chk 2>/dev/null || exit 1
    check "(정상) 보안 「확인」 항목은 보여 주기만 하고 승인" 0 "[확인] SEC-017" "" -- ap qa issue/97-chk
    # 조회 실패
    : > "$STUB_LOG"
    check "PR 커밋을 가져오지 못함 (시험 줄 없는 scripts 변경 등) → 거부" 1 "바뀐 파일 목록을 읽지 못함" "머지 완료" -- ap prod issue/92-ok dddddddddddddddddddddddddddddddddddddddd
    branch "$work" issue/98-scr prod scripts/x.sh "#98 스크립트" || exit 1
    git remote set-url origin "$W/rc/nowhere.git"
    check "origin 을 읽지 못함 → 승인하지 않음" 1 "승인하지 않음" "머지 완료" -- ap qa issue/98-scr
    git remote set-url origin "$W/rc/origin.git"
    [ ! -s "$STUB_LOG" ] && ok "거부 사례 — 머지 호출 없음" || bad "거부해야 하는데 머지됨" "$(cat "$STUB_LOG")"
    check "승인할 SHA 와 origin 의 브랜치가 다름 → 거부" 1 "승인하려는 커밋이 아니거나 없음" "머지 완료" -- ap qa issue/97-chk "$(git rev-parse origin/issue/93-late)"
    # 앱 파일을 docs/ 로 옮김 (rename 우회)
    git checkout -q -b issue/99-mv prod && git mv backend/src/main/java/A.java docs/A.java && git commit -qm "#99 옮김" && git push -q origin issue/99-mv 2>/dev/null || exit 1
    check "앱 파일을 docs/ 로 옮긴 브랜치는 AI 도구 변경이 아님" 1 "backend/src/main/java/A.java" "" -- bash -c '. scripts/gh-lib.sh; is_tool_only_ref origin/issue/99-mv; rc=$?; echo "$TOOL_WHY"; exit $rc'
    check "옮긴 브랜치의 qa+prod 승인 → 아무것도 머지하지 않음" 1 "AI 도구 변경이 아님" "머지 완료" -- env STUB_HR=issue/99-mv STUB_SHA="$(git rev-parse origin/issue/99-mv)" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$(git rev-parse origin/issue/99-mv)" --head "$(git rev-parse origin/issue/99-mv)" --merge
    # 핫픽스 — prod 승인 뒤 같은 브랜치의 qa 역반영
    git checkout -q -b hotfix/95-h PROD-20261201-01 && echo "// h" >> frontend/src/main.ts && git commit -qam "#95 긴급" && git push -q origin hotfix/95-h 2>/dev/null || exit 1
    check "(정상) 핫픽스 → prod 승인 (QAS 확인 없음)" 0 "머지 완료 → prod" "" -- ap prod hotfix/95-h
    git checkout -q prod && git merge -q --no-ff -m "Merge PR #1 → prod" hotfix/95-h && git push -q origin prod 2>/dev/null || exit 1
    check "(정상) prod 에 들어간 핫픽스의 qa 역반영 승인" 0 "머지 완료 → qa" "" -- ap qa hotfix/95-h
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/rc/pass"
  ) || { bad "승인 직전 재확인 시험"; return; }
  PASS="$(cat "$W/rc/pass")"
}


t_prodsync() {
  echo "[brief] prod 머지 뒤 qa · dev 동기화 (#667) — 내용 변경 0 만 머지 · 이미 포함 · 내용 변경 · 충돌 판정 (실제 git · 가짜 gh)"
  mkrepo ps || { bad "동기화 시험 레포 준비 실패"; return; }
  local work="$W/ps/work" M
  (
    cd "$work" || exit 1
    git fetch -q origin; git checkout -q -B dev prod && git push -q origin dev || exit 1
    for t in qa dev; do   # qa · dev 에는 prod 와 내용이 같은 변경이 다른 커밋으로 먼저 들어가 있음 (실제로 qa · dev 로 따로 머지된 모양)
      git checkout -q "$t" && echo b > docs/b.md && git add -A && git commit -qm "#5 b ($t)" && git push -q origin "$t" || exit 1
    done
    git checkout -q prod && echo b > docs/b.md && git add -A && git commit -qm "#5 b (prod)" && git push -q origin prod || exit 1
    M="$(git rev-parse HEAD)"; export STUB_M="$M" STUB_LOG="$W/ps/log"
    export GH_LIB_TEST=1; TMP="$W/ps/tmp"; mkdir -p "$TMP"
    # shellcheck disable=SC1091
    eval "$(sed -n '/^sync_prod() {/,/^}/p' "$HERE/review.sh")"
    gh_() {
      case "$1 $2" in
        "pr view") case "$*" in
            *mergeCommit*) echo "$STUB_M" ;;
            *mergeable,headRefOid*) printf '%s	%s
' "${STUB_MG:-MERGEABLE}" "${STUB_NOW:-$STUB_M}" ;; esac ;;
        "pr create") local b a p=""; for a in "$@"; do [ "$p" = --base ] && b="$a"; p="$a"; done; echo "CREATE $b" >> "$STUB_LOG"
          [ "$b" = qa ] && echo "https://github.com/test/sample/pull/90" || echo "https://github.com/test/sample/pull/91" ;;
        "pr merge") [[ " $* " == *" --match-head-commit $STUB_M "* ]] || return 1
          local b=qa; [ "$3" = 91 ] && b=dev; echo "MERGE $b" >> "$STUB_LOG"   # 실제 GitHub 처럼 대상이 앞으로 감
          git fetch -q origin "$b" && local c; c="$(git commit-tree "$(git merge-tree --write-tree "origin/$b" "$STUB_M")" -p "origin/$b" -p "$STUB_M" -m sync)"             && git push -q origin "$c:refs/heads/$b" 2>/dev/null ;;
        "pr close") echo "CLOSE $3" >> "$STUB_LOG" ;;
        *) return 1 ;;
      esac
    }
    : > "$STUB_LOG"
    check "내용 변경 0 — qa · dev 동기화 PR 을 만들어 머지 (--match-head-commit 으로 머지한 prod 커밋 고정)" 0 "동기화 dev: prod → dev PR #91 머지 완료" "⚠" -- sync_prod 44 5
    [ "$(grep -c '^CREATE ' "$STUB_LOG")" = 2 ] && [ "$(grep -c '^MERGE ' "$STUB_LOG")" = 2 ] && ok "PR 2건 생성 · 머지 2건 (qa · dev)" || bad "생성 · 머지 횟수 이상" "$(cat "$STUB_LOG")"
    git fetch -q origin
    git checkout -q -b issue/9-next origin/prod && git commit -q --allow-empty -m "#9 다음 이슈"       && [ "$(git merge-base --all HEAD origin/qa | wc -l)" = 1 ] && [ "$(git merge-base --all HEAD origin/dev | wc -l)" = 1 ]       && ok "동기화 뒤 새 이슈 브랜치와 qa · dev 의 공통 조상이 하나" || bad "공통 조상이 여럿" "$(git merge-base --all HEAD origin/qa)"
    : > "$STUB_LOG"
    check "이미 prod 최신을 포함 — PR 을 만들지 않음 (경계)" 0 "이미 prod 최신을 포함" "⚠" -- sync_prod 44 5
    [ ! -s "$STUB_LOG" ] && ok "이미 포함이면 gh 호출 없음" || bad "불필요한 PR 호출" "$(cat "$STUB_LOG")"
    # 내용 변경 있음 — qa 에 없는 파일이 prod 에서 들어옴
    git checkout -q prod && echo c > docs/c.md && git add -A && git commit -qm "#6 c" && git push -q origin prod || exit 1
    export STUB_M="$(git rev-parse HEAD)"; : > "$STUB_LOG"
    check "qa · dev 내용이 바뀌는 동기화 — PR 도 머지도 하지 않고 보고만 (종료 0 · prod 머지는 성공 유지)" 0 "docs/c.md" "머지 완료" -- sync_prod 44 6
    [ ! -s "$STUB_LOG" ] && ok "내용 변경이면 PR 을 만들지 않음" || bad "내용이 바뀌는데 PR 호출" "$(cat "$STUB_LOG")"
    # 충돌 판정 — 내용은 같지만 GitHub 이 충돌로 봄 → 머지하지 않고 PR 닫음
    git fetch -q origin; for t in qa dev; do git checkout -q -B "$t" "origin/$t" && git merge -q --no-edit origin/prod 2>/dev/null; git push -q origin "$t" 2>/dev/null; done
    git checkout -q prod && echo d > docs/d.md && git add -A && git commit -qm "#7 d" && git push -q origin prod || exit 1
    for t in qa dev; do git checkout -q -B "$t" "origin/$t" && echo d > docs/d.md && git add -A && git commit -qm "#7 d ($t)" && git push -q origin "$t" || exit 1; done
    export STUB_M="$(git rev-parse prod)"; : > "$STUB_LOG"
    STUB_MG=CONFLICTING check "GitHub 충돌 판정 — 닫음 · 머지 없음" 0 "머지하지 않고 PR 닫음" "머지 완료" -- sync_prod 44 7
    grep -q '^CLOSE 90' "$STUB_LOG" && ! grep -q '^MERGE ' "$STUB_LOG" && ok "PR 닫음 · 머지 호출 없음" || bad "닫기 · 머지 호출 이상" "$(cat "$STUB_LOG")"
    echo "$PASS $FAIL" > "$W/ps/cnt"
  ) || { bad "동기화 시험"; return; }
  read -r PASS FAIL < "$W/ps/cnt"
}


# prod 여러 장을 한 명령에 (#1093) — 한 장씩 차례로 재확인 · 머지 · qa · dev 동기화는 끝에 한 번 · 가운데 실패하면 앞 것까지만 · 로그인 · 권한 확인은 한 번 (실제 git · 가짜 gh)
t_multiprod() {
  echo "[brief] prod 여러 장 한 명령 (#1093) — 동기화 한 번 · 가운데 실패 · 짝 · 순서 · 로그인 한 번 · 바깥에서 건너뛰기 불가 · 머지 응답 끊김"
  mkrepo mp || { bad "여러 장 시험 레포 준비 실패"; return; }
  local work="$W/mp/work" stub="$W/mp/stub" sd="$W/mp/state" b i
  mkdir -p "$stub" "$sd"
  for i in 71:a 72:b 73:c 74:d 75:e 76:f 77:g 78:h 79:i 80:j 81:k 82:l 83:m 84:n 85:o 86:p 87:q 88:r 89:s; do
    branch "$work" "issue/${i%%:*}-${i##*:}" prod "docs/m${i%%:*}.md" "#${i%%:*} ${i##*:}" || { bad "시험 브랜치 준비 실패"; return; }
  done
  ( cd "$work" || exit 1
    git fetch -q origin; git checkout -q -B dev prod && git push -q origin dev || exit 1
    for b in 71-a 72-b 73-c 74-d 75-e 76-f 79-i 80-j 81-k 82-l 83-m 84-n 85-o 86-p 87-q 88-r 89-s; do   # 이미 qa · dev 에 들어가 있음(AI 도구 변경의 prod 단독 승인 조건 = qa 에 있음) · 77 · 78 은 qa+prod 로 승인
      for t in qa dev; do git checkout -q "$t" && git merge -q --no-ff --no-edit "origin/issue/$b" -m "merge $b" && git push -q origin "$t" || exit 1; done
    done ) || { bad "qa · dev 준비 실패"; return; }
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
SD="$STUB_DIR"
case "$1 $2" in
  "auth status") echo AUTH >> "$STUB_LOG"; [ -z "${STUB_NOAUTH:-}" ] || exit 1 ;;
  "api user") echo APIUSER >> "$STUB_LOG"; echo reviewer ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo PERM >> "$STUB_LOG"; echo "${STUB_PERM:-maintain}" ;;
  "pr view")
    n="$3"
    if [ "$n" -ge 90 ]; then
      case "$*" in *mergeable,headRefOid*) git -C "$SD/pusher" fetch -q origin 2>/dev/null; printf 'MERGEABLE\t%s\n' "$(git -C "$SD/pusher" rev-parse origin/prod)" ;; esac; exit 0
    fi
    case "$n" in 60) br=issue/77-g; base=qa ;; 62) br=issue/78-h; base=qa ;; *) br="$(printf '%s' "$STUB_PRS" | tr ' ' '\n' | sed -n "s/^$n=//p")"; base=prod ;; esac
    [ -n "$br" ] || exit 1
    sha="$(git rev-parse "origin/$br")"
    case "$*" in
      *mergeCommit*) cat "$SD/mc_$n" 2>/dev/null ;;
      *"--json body"*) echo "" ;;
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$sha" ;;
      *"--json state,headRefOid"*) [ -z "${STUB_NOREAD:-}" ] || exit 1; if [ ",${STUB_OTHERHEAD:-}," = ",$n," ]; then printf 'MERGED\t%s\n' ffffffffffffffffffffffffffffffffffffffff; elif [ -s "$SD/mc_$n" ]; then printf 'MERGED\t%s\n' "$sha"; else printf 'OPEN\t%s\n' "$sha"; fi ;;
      *author*) st=OPEN; [ "$n" = 63 ] && [ -n "${STUB_P_CLOSED:-}" ] && st=CLOSED; printf '%s\t%s\tauthor\t%s\t%s\tfalse\t제목\n' "$st" "$base" "$br" "$sha" ;;
      *comments*) exit 0 ;;
      *) printf 'OPEN\t%s\t%s\t%s\tfalse\n' "$base" "$br" "$sha" ;;
    esac ;;
  "pr merge")
    # 가짜 머지는 별도 clone 에서 하고 push 한다 — 실제 GitHub 처럼 이 작업 레포의 origin/* 는 fetch 하기 전까지 옛 모양이다 (#1093)
    n="$3"; want=""; prev=""; for a in "$@"; do [ "$prev" = --match-head-commit ] && want="$a"; prev="$a"; done
    P="$SD/pusher"; [ -d "$P" ] || git clone -q "$(git remote get-url origin)" "$P" || exit 1
    git -C "$P" fetch -q origin || exit 1
    if [ "$n" -ge 90 ]; then
      b="$(cat "$SD/sb_$n")"; echo "SYNCMERGE $b" >> "$STUB_LOG"; sha="$want"
    else
      [[ ",${STUB_FAIL:-}," != *",$n,"* ]] || exit 1
      case "$n" in 60) b=qa; br=issue/77-g ;; 62) b=qa; br=issue/78-h ;; *) b=prod; br="$(printf '%s' "$STUB_PRS" | tr ' ' '\n' | sed -n "s/^$n=//p")" ;; esac
      sha="$(git -C "$P" rev-parse "origin/$br")"; [ "$sha" = "$want" ] || exit 1
      # 앞 장의 머지 커밋이 이 작업 레포의 origin/prod 에 이미 보여야 한다 — 장마다 fetch 를 다시 하는지 (옛 모양이면 STALE)
      if [ "$b" = prod ] && [ -s "$SD/lastprod" ] && ! git merge-base --is-ancestor "$(cat "$SD/lastprod")" origin/prod 2>/dev/null; then echo "STALE $n" >> "$STUB_LOG"; fi
      echo "MERGE $n" >> "$STUB_LOG"
    fi
    c="$(git -C "$P" commit-tree "$(git -C "$P" merge-tree --write-tree "origin/$b" "$sha")" -p "origin/$b" -p "$sha" -m sim)" && git -C "$P" push -q origin "$c:refs/heads/$b" 2>/dev/null || exit 1
    if [ "$n" -lt 90 ]; then echo "$c" > "$SD/mc_$n"; [ "$b" != prod ] || echo "$c" > "$SD/lastprod"; fi
    [[ ",${STUB_FAILAFTER:-}," != *",$n,"* ]] || { echo "unexpected EOF" >&2; exit 1; } ;;   # 머지는 됐는데 응답이 끊김
  "pr create")
    base=""; prev=""; for a in "$@"; do [ "$prev" = --base ] && base="$a"; prev="$a"; done
    k="$(( $(cat "$SD/cnt" 2>/dev/null || echo 0) + 1 ))"; echo "$k" > "$SD/cnt"; n=$((89 + k))
    echo "$base" > "$SD/sb_$n"; printf '%s' "$*" | grep -oE '[0-9a-f]{40}' | head -1 > "$SD/sm_$n"
    echo "CREATE $base" >> "$STUB_LOG"; echo "https://github.com/test/sample/pull/$n" ;;
  "pr close") echo "CLOSE $3" >> "$STUB_LOG" ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  # git 셔임 — STUB_GITFAIL 이 있으면 머지 확인용 `git fetch --quiet origin prod` 만 실패한다
  cat > "$stub/git" <<'GITEOF'
#!/usr/bin/env bash
[ -z "${STUB_GITFAIL:-}" ] || [ "$*" != "fetch --quiet origin prod" ] || exit 1
exec "$REAL_GIT" "$@"
GITEOF
  chmod +x "$stub/git"
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    REAL_GIT="$(command -v git)"; export PATH="$stub:$PATH" STUB_LOG="$W/mp/log" STUB_DIR="$sd" MERGE_RETRY_WAIT=0 REAL_GIT
    local sa sb sc sd4 se sf sg sh si sj sk sl sm sn so m54
    shaof() { git rev-parse "origin/issue/$1"; }
    sa="$(shaof 71-a)"; sb="$(shaof 72-b)"; sc="$(shaof 73-c)"; sd4="$(shaof 74-d)"; se="$(shaof 75-e)"; sf="$(shaof 76-f)"; sg="$(shaof 77-g)"; sh="$(shaof 78-h)"
    si="$(shaof 79-i)"; sj="$(shaof 80-j)"; sk="$(shaof 81-k)"; sl="$(shaof 82-l)"; sm="$(shaof 83-m)"; sn="$(shaof 84-n)"; so="$(shaof 85-o)"
    : > "$STUB_LOG"
    # 정상 — 세 장 이어서 · 동기화 PR 은 qa · dev 하나씩 · 장마다 fetch 를 다시(앞 장의 머지 커밋이 origin/prod 에 보임)
    check "여러 장 — (정상) prod 세 장을 한 명령으로 · 세 장 모두 머지" 0 "결과: PR #53 머지됨" "머지 안 됨" -- env STUB_PRS="51=issue/71-a 52=issue/72-b 53=issue/73-c" bash scripts/review.sh approve prod pr:51 pr:52 pr:53 --head "$sa" --head "$sb" --head "$sc" --merge
    [ "$(tr '\n' ' ' < "$STUB_LOG" | grep -oE 'MERGE 5[0-9]' | tr '\n' ' ')" = "MERGE 51 MERGE 52 MERGE 53 " ] && ok "머지 순서 51 → 52 → 53" || bad "머지 순서가 다름" "$(cat "$STUB_LOG")"
    ! grep -q '^STALE' "$STUB_LOG" && ok "뒤 장의 재확인은 앞 장이 들어간 origin/prod 로(장마다 fetch 다시)" || bad "뒤 장이 옛 origin/prod 로 확인됨" "$(grep STALE "$STUB_LOG")"
    [ "$(grep -c '^CREATE ' "$STUB_LOG")" = 2 ] && grep -q '^CREATE qa' "$STUB_LOG" && grep -q '^CREATE dev' "$STUB_LOG" && ok "동기화 PR 은 qa · dev 하나씩만" || bad "동기화 PR 개수 이상" "$(grep -c '^CREATE ' "$STUB_LOG")"
    [ "$(grep -c '^AUTH' "$STUB_LOG")" = 1 ] && [ "$(grep -c '^APIUSER' "$STUB_LOG")" = 1 ] && ok "한 명령 안에서 로그인 · 계정 확인은 한 번" || bad "로그인 확인이 되풀이됨" "$(sort "$STUB_LOG" | uniq -c)"
    git fetch -q origin
    git merge-base --is-ancestor origin/prod origin/qa && git merge-base --is-ancestor origin/prod origin/dev && ok "끝난 뒤 qa · dev 가 prod 를 모두 포함" || bad "qa · dev 가 prod 를 포함하지 않음"
    # 예외 — 가운데(55) 실패
    : > "$STUB_LOG"
    check "여러 장 — (예외) 가운데 장이 실패하면 멈추고 종료 1 · 뒤 장은 진행하지 않음" 1 "PR #56: 앞 장이 실패해 진행하지 않음" "결과: PR #56 머지됨" -- env STUB_FAIL=55 STUB_PRS="54=issue/74-d 55=issue/75-e 56=issue/76-f" bash scripts/review.sh approve prod pr:54 pr:55 pr:56 --head "$sd4" --head "$se" --head "$sf" --merge
    [ "$(grep -c '^MERGE ' "$STUB_LOG")" = 1 ] && grep -q '^MERGE 54' "$STUB_LOG" && ok "앞 장(54)만 머지" || bad "머지된 장 이상" "$(cat "$STUB_LOG")"
    [ "$(grep -c '^CREATE ' "$STUB_LOG")" = 2 ] && ok "그때까지 머지된 것은 동기화 (PR 2건)" || bad "동기화 이상" "$(cat "$STUB_LOG")"
    git fetch -q origin; m54="$(cat "$sd/mc_54")"
    git merge-base --is-ancestor "$m54" origin/qa && git merge-base --is-ancestor "$m54" origin/dev && ok "앞 장의 머지 커밋이 qa · dev 에 들어감" || bad "앞 장이 qa · dev 에 없음"
    # 예외 — 가운데 장의 HEAD 가 브리핑과 달라짐: 앞 장만 머지 · 동기화 · 종료 1
    : > "$STUB_LOG"
    check "여러 장 — (예외) 가운데 장의 HEAD 가 달라졌으면 그 장 · 뒤 장은 머지하지 않고 앞 장만 동기화 · 종료 1" 1 "PR #70: 앞 장이 실패해 진행하지 않음" "결과: PR #69 머지됨" -- env STUB_PRS="68=issue/79-i 69=issue/80-j 70=issue/81-k" bash scripts/review.sh approve prod pr:68 pr:69 pr:70 --head "$si" --head "$sk" --head "$sk" --merge
    [ "$(grep -c '^MERGE ' "$STUB_LOG")" = 1 ] && grep -q '^MERGE 68' "$STUB_LOG" && [ "$(grep -c '^CREATE ' "$STUB_LOG")" = 2 ] && ok "앞 장(68)만 머지되고 동기화 PR 2건" || bad "가운데 HEAD 변경 처리 이상" "$(cat "$STUB_LOG")"
    # 예외 — 머지는 됐는데 응답이 끊김: 다시 읽어 머지로 넣음 · 동기화는 두 장을 한 번에(qa · dev 가 prod 를 포함)
    : > "$STUB_LOG"
    check "여러 장 — (예외) 머지 응답이 끊겨도 다시 읽어 MERGED · 같은 HEAD 면 머지된 것으로 이어 감" 0 "이미 머지됨" "머지 안 됨" -- env STUB_FAILAFTER=64 STUB_PRS="64=issue/82-l 65=issue/83-m" bash scripts/review.sh approve prod pr:64 pr:65 --head "$sl" --head "$sm" --merge
    git fetch -q origin
    [ "$(grep -c '^MERGE ' "$STUB_LOG")" = 2 ] && [ "$(grep -c '^SYNCMERGE ' "$STUB_LOG")" = 2 ] && git merge-base --is-ancestor origin/prod origin/qa && git merge-base --is-ancestor origin/prod origin/dev && ok "두 장 모두 머지로 세고 동기화 머지 2건 · qa · dev 가 prod 를 포함" || bad "끊김 처리 이상" "$(cat "$STUB_LOG")"
    # 예외 — 머지는 됐는데 PR 상태를 API 로 못 읽음: git 으로 확인해 머지로 넣음(66 · 67 사례) · 동기화에도 포함
    : > "$STUB_LOG"
    check "여러 장 — (예외) API 로 못 읽어도 git 에서 고른 SHA 가 prod 에 있으면 머지로 이어 감" 0 "이미 머지됨" "확인 못 함" -- env STUB_FAILAFTER=67 STUB_NOREAD=1 STUB_PRS="66=issue/84-n 67=issue/85-o" bash scripts/review.sh approve prod pr:66 pr:67 --head "$sn" --head "$so" --merge
    git fetch -q origin
    [ "$(grep -c '^SYNCMERGE ' "$STUB_LOG")" = 2 ] && git merge-base --is-ancestor origin/prod origin/qa && git merge-base --is-ancestor origin/prod origin/dev && ok "git 확인으로 이은 장까지 동기화됨(동기화 머지 2건 · qa · dev 가 prod 포함)" || bad "git 확인 뒤 동기화 이상" "$(cat "$STUB_LOG")"
    # 예외 — 머지는 됐는데 API 도 git 도 못 씀: 확인 못 함으로 멈춤 · 앞 장 동기화는 prod 가 이미 움직여 안 됨(가짜 gh 가 실제 prod 머리를 돌려줌)
    : > "$STUB_LOG"
    check "여러 장 — (예외) API 도 git 도 못 쓰면 「머지 여부 확인 못 함」 · 앞 장의 동기화도 안 됐을 수 있음을 알림 · 종료 1" 1 "앞 장의 동기화도 안 됐을 수 있음" "결과: PR #73 머지됨" -- env STUB_FAILAFTER=73 STUB_NOREAD=1 STUB_GITFAIL=1 STUB_PRS="72=issue/86-p 73=issue/87-q" bash scripts/review.sh approve prod pr:72 pr:73 --head "$(shaof 86-p)" --head "$(shaof 87-q)" --merge
    [ "$(grep -c '^MERGE 72' "$STUB_LOG")" = 1 ] && [ "$(grep -c '^SYNCMERGE ' "$STUB_LOG")" = 0 ] && [ "$(grep -c '^CLOSE ' "$STUB_LOG")" = 2 ] && ok "prod 머리가 움직였으니 동기화 PR 은 머지하지 않고 닫음(동기화 머지 0 · 닫힘 2) — 실제와 같은 동작" || bad "확인 못 함 뒤 동기화 이상" "$(cat "$STUB_LOG")"
    # 예외 — 다시 읽은 상태가 다른 HEAD 로 MERGED: 거부 · 결과 줄에 「머지 안 됨」만 쓰지 않고 다시 읽은 상태를 함께 (여러 장 · 한 장 경로)
    : > "$STUB_LOG"
    check "여러 장 — (예외) 다른 HEAD 로 머지돼 있으면 거부 · 결과 줄에 다시 읽은 상태를 함께" 1 "결과: PR #75 머지 안 됨 — 다시 읽은 상태 MERGED" "결과: PR #75 머지됨" -- env STUB_FAIL=75 STUB_OTHERHEAD=75 STUB_PRS="74=issue/88-r 75=issue/89-s" bash scripts/review.sh approve prod pr:74 pr:75 --head "$(shaof 88-r)" --head "$(shaof 89-s)" --merge
    : > "$STUB_LOG"
    check "한 장 — (예외) 다시 읽은 HEAD 가 고른 것과 다르면 거부 · 머지 호출 없음" 1 "머지 실패 — 보고하고 멈춤 (다시 읽은 상태 MERGED" "머지 완료" -- env STUB_FAIL=75 STUB_OTHERHEAD=75 STUB_PRS="75=issue/89-s" bash scripts/review.sh approve prod pr:75 --head "$(shaof 89-s)" --merge
    ! grep -q '^MERGE ' "$STUB_LOG" && ok "한 장 경로 — 머지된 것으로 세지 않음" || bad "다른 HEAD 인데 머지로 셈" "$(cat "$STUB_LOG")"
    # 경계 — 짝 · 순서
    : > "$STUB_LOG"
    check "여러 장 — (경계) PR 과 --head 수가 다르면 아무것도 하지 않음" 2 "같은 수" "" -- env STUB_PRS="51=issue/71-a 52=issue/72-b" bash scripts/review.sh approve prod pr:51 pr:52 --head "$sa" --merge
    check "여러 장 — (경계) 같은 PR 을 두 번 적으면 거부" 2 "두 번 적혔습니다" "" -- env STUB_PRS="51=issue/71-a" bash scripts/review.sh approve prod pr:51 pr:51 --head "$sa" --head "$sa" --merge
    check "여러 장 — (경계) qa 는 여러 장을 받지 않음" 2 "prod 뿐" "" -- env STUB_PRS="51=issue/71-a 52=issue/72-b" bash scripts/review.sh approve qa pr:51 pr:52 --head "$sa" --head "$sb" --merge
    check "여러 장 — (경계) 순서를 바꿔 준 SHA 는 거부 · 아무것도 머지하지 않음" 1 "HEAD와 다릅니다" "머지 완료" -- env STUB_PRS="51=issue/71-a 52=issue/72-b" bash scripts/review.sh approve prod pr:51 pr:52 --head "$sb" --head "$sa" --merge
    [ ! -s "$STUB_LOG" ] || ! grep -q '^MERGE ' "$STUB_LOG" && ok "순서가 다르면 머지 호출 없음" || bad "순서가 달랐는데 머지됨" "$(cat "$STUB_LOG")"
    # 경계 — 바깥에서 값을 넣어 로그인 · 권한 확인을 건너뛸 수 없음
    fake="$W/mp/fakecache"; mkdir -p "$fake"; printf '%s' 99999 > "$fake/owner"; printf 'reviewer\nperm\n' > "$fake/auth"; : > "$fake/fetch-ok"
    check "여러 장 — (경계) 바깥에서 캐시 폴더를 넣어도 로그인 확인을 건너뛰지 못함" 2 "GitHub 로그인이 필요" "" -- env REVIEW_CHECK_CACHE="$fake" STUB_NOAUTH=1 STUB_PRS="51=issue/71-a" bash scripts/review.sh approve prod pr:51 --head "$sa" --merge
    check "여러 장 — (경계) 바깥에서 캐시 폴더를 넣어도 권한 확인을 건너뛰지 못함(권한 부족이면 거부)" 2 "maintain 권한이 필요" "" -- env REVIEW_CHECK_CACHE="$fake" STUB_PERM=write STUB_PRS="51=issue/71-a" bash scripts/review.sh approve prod pr:51 --head "$sa" --merge
    # qa+prod — 사전 확인 · 실제 실행이 로그인 · 계정 확인을 한 번만 · 하나라도 막히면 아무것도 머지하지 않음
    : > "$STUB_LOG"
    check "qa+prod — (경계) prod 쪽만 사전 확인에서 막히면 qa 도 머지하지 않음 · 종료 1" 1 "prod PR #63 재확인 실패" "qa + prod 머지 완료" -- env STUB_P_CLOSED=1 STUB_PRS="63=issue/78-h" bash scripts/review.sh approve qa+prod pr:62 pr:63 --head "$sh" --head "$sh" --merge
    ! grep -q '^MERGE ' "$STUB_LOG" && ok "머지 호출 0건" || bad "prod 가 막혔는데 머지됨" "$(cat "$STUB_LOG")"
    : > "$STUB_LOG"
    check "qa+prod — (정상) 로그인 · 권한 · 계정 확인을 부모가 한 번만 하고 하위 실행이 이어 씀" 0 "qa + prod 머지 완료" "" -- env STUB_PRS="61=issue/77-g" bash scripts/review.sh approve qa+prod pr:60 pr:61 --head "$sg" --head "$sg" --merge
    [ "$(grep -c '^AUTH' "$STUB_LOG")" = 1 ] && [ "$(grep -c '^APIUSER' "$STUB_LOG")" = 1 ] && ok "qa+prod — 로그인 1 · 계정 1 (사전 확인 둘 · 실제 둘이 이어 씀)" || bad "qa+prod 확인이 되풀이됨" "$(sort "$STUB_LOG" | uniq -c)"
    echo "$PASS $FAIL" > "$W/mp/cnt"
  ) || { bad "여러 장 시험"; return; }
  read -r PASS FAIL < "$W/mp/cnt"
}

# 핵심 규칙 (#678 · 지침 3.10) — 카드는 PR head 로 guide-check.sh core 를 다시 돌려 판정한다 · 본문 줄은 표시용 · 승인 직전 재확인도 같음 (실제 git · 가짜 gh)
t_corerules() {
  echo "[brief] 핵심 규칙 (#678) — 규칙 지움 · 읽는 파일 밖 · 본문 줄 조작 · 목록과 지침을 함께 고침"
  mkrepo cr || { bad "핵심 규칙 시험 레포 준비 실패"; return; }
  local work="$W/cr/work" stub="$W/cr/stub" sa sd sm sb sl sp sx
  mkdir -p "$stub"
  ( cd "$work" && git checkout -q prod && mkdir -p docs/guide \
      && printf '# 규칙\n\n핵심문구하나 가 있다.\n' > AGENTS.md && printf '# 지침\n\n핵심문구둘 이 있다.\n' > docs/ai-work-guide.md && printf '# pm\n' > docs/pm-guide.md \
      && printf '# 목록\nC01 :: 규칙 하나 :: AGENTS.md :: 핵심문구하나 :: all\nC02 :: 규칙 둘 :: docs/ai-work-guide.md :: 핵심문구둘 :: all\n' > scripts/core-rules.list \
      && git add -A && git commit -qm "#1 기준" && git push -q origin prod ) || { bad "핵심 규칙 시험 기준 준비 실패"; return; }
  mk() { ( cd "$work" && git checkout -q -b "$1" prod && eval "$2" && git add -A && git commit -qm "$3" && git push -q origin "$1" 2>/dev/null && git checkout -q prod ); }
  mk issue/80-ok "echo '// 80' >> docs/a.md" "#80 문서" \
    && mk issue/81-del "sed -i 's/핵심문구하나//' AGENTS.md" "#81 규칙 지움" \
    && mk issue/82-move "sed -i 's/핵심문구둘//' docs/ai-work-guide.md && echo '핵심문구둘' >> docs/pm-guide.md && sed -i 's#docs/ai-work-guide.md :: 핵심문구둘#docs/pm-guide.md :: 핵심문구둘#' scripts/core-rules.list" "#82 규칙을 안 읽는 파일로 옮김" \
    && mk issue/83-both "sed -i 's/핵심문구하나/핵심문구셋/' AGENTS.md && sed -i 's/핵심문구하나/핵심문구셋/' scripts/core-rules.list" "#83 목록과 지침을 함께 고침" \
    && mk issue/84-gone "git rm -q scripts/core-rules.list" "#84 목록 지움" \
    && mk issue/85-long "L='가나다라마바사아자차카타파하 매우 긴 핵심 문구를 일부러 길게 적어서 구십 글자를 훨씬 넘기게 만든다 한글이 중간에서 끊기는지 보려는 시험 문장이다 끝'; printf '%s\n' \"\$L\" >> AGENTS.md; printf 'C05 :: 긴 규칙 :: AGENTS.md :: %s :: all\nC06 :: 둘째 :: AGENTS.md :: 핵심문구하나 :: all\nC07 :: 셋째 :: AGENTS.md :: 핵심문구하나 :: all\n' \"\$L\" >> scripts/core-rules.list" "#85 긴 한글 문구" \
    && mk issue/88-app "mkdir -p backend/src/main && echo x > backend/src/main/B.java" "#88 앱만" \
    && mk issue/89-mix "mkdir -p backend/src/main && echo x > backend/src/main/C.java && echo y >> docs/a.md" "#89 앱 + 지침" || { bad "핵심 규칙 시험 브랜치 준비 실패"; return; }
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "$*" in
      *pullRequests*) cat "$STUB_PRS" ;;
      *issueOrPullRequest*) printf '@@@@ISS 80\ntitle=문서\n@@\n## 배경\n문서를 정리한다.\n' ;;
    esac ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr view")
    case "$*" in
      *"--json body"*) printf '%s\n' "${STUB_BODY:-}" ;;
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_SHA" ;;
      *author*) printf 'OPEN\tqa\tauthor\t%s\t%s\tfalse\t제목\n' "$STUB_HR" "$STUB_SHA" ;;
      *) printf 'OPEN\tqa\t%s\t%s\tfalse\n' "$STUB_HR" "$STUB_SHA" ;;
    esac ;;
  "pr merge") echo "MERGE $3" >> "$STUB_LOG" ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  pr_kv2() {   # pr_kv2 <브랜치> <SHA> <핵심 규칙 줄> — qa PR #43 · 문서 파일만
    printf '@@@@PR qa 43\ntitle=#80 제목\nauthor=dev\ndate=12/18\nhead=%s\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/43\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=\ncore=%s\ntests=\nhold=\ncommits=변경\nfile=docs/a.md\n' "$1" "$2" "$3"
  }
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/cr/prs.txt" STUB_LOG="$W/cr/log"; : > "$STUB_LOG"
    sa="$(git rev-parse origin/issue/80-ok)"; sd="$(git rev-parse origin/issue/81-del)"; sm="$(git rev-parse origin/issue/82-move)"; sb="$(git rev-parse origin/issue/83-both)"; sl="$(git rev-parse origin/issue/84-gone)"; sg="$(git rev-parse origin/issue/85-long)"; sp="$(git rev-parse origin/issue/88-app)"; sx="$(git rev-parse origin/issue/89-mix)"
    # prod 가 분기 뒤에 새 규칙 C03 을 들임 (H1) — 위 브랜치들은 그 전에 갈라진 옛 브랜치
    git checkout -q prod && printf '핵심문구셋째 가 있다.\n' >> docs/ai-work-guide.md && printf 'C03 :: 규칙 셋 :: docs/ai-work-guide.md :: 핵심문구셋째 :: all\n' >> scripts/core-rules.list \
      && git commit -qam "#2 prod 에 새 규칙" && git push -q origin prod && git fetch -q origin || exit 1
    ln="핵심 규칙: 2개 중 없음 0 · 읽는 파일 밖 0 · 목록 변경 0 (기준 prod abcdef123)"
    pr_kv2 issue/80-ok "$sa" "$ln" > "$STUB_PRS"
    check "카드 — (정상 · H1) 지침을 안 건드린 옛 브랜치는 prod 의 새 규칙이 없어도 걸리지 않음 · 본문 줄 규칙 수가 달라도 됨" 0 "🟢 승인 권장" "핵심 규칙" -- bash scripts/review.sh brief qa
    pr_kv2 issue/80-ok "$sa" "" > "$STUB_PRS"
    check "카드 — (M5) 본문에 핵심 규칙 줄이 없어도 다시 센 값이 맞으면 🔴 아님 (qa 만 올린 PR)" 0 "🟢 승인 권장" "「핵심 규칙:」 줄이 없음" -- bash scripts/review.sh brief qa
    pr_kv2 issue/80-ok "$sa" "핵심 규칙: 2개 중 없음 0 · 읽는 파일 밖 0 · 목록 변경 0" > "$STUB_PRS"
    # 건드린 PR 만 · 먼저 멈춤 (#696) — 지침 · 목록을 안 건드린 PR 은 core 를 부르지 않고(본문 줄이 틀려도 안 걸림) · 앱 + 지침이 섞이면 돈다 · pr.sh 는 규칙을 지운 브랜치에서 PR 을 만들지 않는다
    bl="핵심 규칙: 2개 중 없음 5 · 읽는 파일 밖 5 · 목록 변경 0"
    pr_kv2 issue/88-app "$sp" "$bl" > "$STUB_PRS"
    pr_kv2 issue/89-mix "$sx" "$bl" > "$STUB_PRS"
    check "카드 — 앱 + 지침이 섞인 PR 은 핵심 규칙이 돌아 틀린 본문 줄을 잡음" 0 "PR 본문 줄이 기계가 다시 센 값" "" -- bash scripts/review.sh brief qa
    check "pr.sh — 규칙 문구를 지운 브랜치는 PR 을 만들지 않고 종료 1 · 걸린 규칙 번호" 1 "C01" "[--dry-run] PR:" -- bash scripts/pr.sh issue/81-del 81 qa --dry-run
    check "pr.sh — 지침을 건드린 정상 브랜치는 핵심 규칙 검사를 돌려 통과" 0 "핵심 규칙 검사: 핵심 규칙: 3개 중 없음 0" "" -- bash scripts/pr.sh issue/80-ok 80 prod --dry-run
    # 규칙 문구를 지운 브랜치 — 본문 줄을 「없음 0」으로 손봐도 통과하지 못한다
    pr_kv2 issue/81-del "$sd" "$ln" > "$STUB_PRS"
    check "카드 — 규칙 문구를 지우면 🔴 보류 · 번호 · 본문 줄을 손으로 고쳐도 통과 못 함" 0 "핵심 규칙 — 없음 1 · 읽는 파일 밖 0: C01" "" -- bash scripts/review.sh brief qa
    grep -qF "🔴 보류" <<< "$OUT" && ok "문구 지움 → 🔴 보류" || bad "문구를 지웠는데 🔴 보류가 아님" "$OUT"
    # 규칙을 그 세션이 항상 읽지 않는 파일로 옮기고 목록도 맞춰 고침
    pr_kv2 issue/82-move "$sm" "핵심 규칙: 2개 중 없음 0 · 읽는 파일 밖 1 · 목록 변경 2" > "$STUB_PRS"
    # 목록과 지침을 함께 고침 — 통과 · 🟡 로 바뀐 목록 줄
    pr_kv2 issue/83-both "$sb" "핵심 규칙: 2개 중 없음 0 · 읽는 파일 밖 0 · 목록 변경 2" > "$STUB_PRS"
    check "카드 — (경계) 목록과 지침을 함께 고치면 통과 · 🟡 확인 후 · 바뀐 목록 줄" 0 "핵심 규칙 목록 변경 2줄" "" -- bash scripts/review.sh brief qa
    grep -qF "🟡 확인 후" <<< "$OUT" && grep -qF "핵심문구셋" <<< "$OUT" && ! grep -qF "🔴 보류" <<< "$OUT" && ok "목록 변경 → 🟡 (바뀐 줄 보임 · 🔴 아님)" || bad "목록 변경 카드가 이상함" "$OUT"
    # 긴 한글 문구 · 여러 줄 — 글자 단위로 자르고 깨진 글자가 없어야 한다 (H2)
    pr_kv2 issue/85-long "$sg" "" > "$STUB_PRS"
    check "카드 — (H2) 긴 한글 문구 · 여러 줄도 글자 단위로 잘려 나옴" 0 "핵심 규칙 목록 변경 3줄" "" -- bash scripts/review.sh brief qa
    if printf '%s' "$OUT" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then ok "카드 — (H2) 출력이 올바른 UTF-8 (한글이 중간에서 끊기지 않음)"; else bad "(H2) 한글이 끊김" "$OUT"; fi
    # 본문 줄 숫자가 다시 센 값과 다르면 🔴 (읽는 파일 밖을 0 으로 쓴 가짜 줄)
    pr_kv2 issue/82-move "$sm" "$ln" > "$STUB_PRS"
    check "카드 — 본문 줄을 0 으로 꾸며도 다시 센 값으로 🔴 (두 가지 이유)" 0 "PR 본문 줄이 기계가 다시 센 값" "" -- bash scripts/review.sh brief qa
    # 목록 파일을 지운 브랜치
    pr_kv2 issue/84-gone "$sl" "$ln" > "$STUB_PRS"
    # 승인 직전 재확인 — 같은 판정 (가짜 gh · --dry-run)
    check "승인 — 규칙 문구를 지운 SHA 는 거부" 1 "핵심 규칙 점검 실패" "" -- env STUB_HR=issue/81-del STUB_SHA="$sd" bash scripts/review.sh approve qa pr:43 --head "$sd" --merge --dry-run
    check "승인 — 읽는 파일 밖으로 옮긴 SHA 는 거부" 1 "읽는 파일 밖 1" "" -- env STUB_HR=issue/82-move STUB_SHA="$sm" bash scripts/review.sh approve qa pr:43 --head "$sm" --merge --dry-run
    check "승인 — 목록을 지운 SHA 는 거부" 1 "scripts/core-rules.list 를 지움" "" -- env STUB_HR=issue/84-gone STUB_SHA="$sl" bash scripts/review.sh approve qa pr:43 --head "$sl" --merge --dry-run
    check "승인 — (경계) 목록과 지침을 함께 고친 SHA 는 통과 · 바뀐 줄 수 안내" 0 "핵심 규칙 목록이 기준(prod)과 다름" "점검 실패" -- env STUB_HR=issue/83-both STUB_SHA="$sb" bash scripts/review.sh approve qa pr:43 --head "$sb" --merge --dry-run
    check "승인 — (정상) 문서만 바꾼 SHA 는 통과" 0 "혼입 검사 통과" "점검 실패" -- env STUB_HR=issue/80-ok STUB_SHA="$sa" bash scripts/review.sh approve qa pr:43 --head "$sa" --merge --dry-run
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/cr/pass"
  ) || { bad "핵심 규칙 카드 · 승인 시험"; return; }
  PASS="$(cat "$W/cr/pass")"
}


# 기존 시험 지움 · 고침 (#698 · 지침 3.18) — test-change.sh 는 글만 비교 · 카드는 scripts/tests 를 건드린 PR 에서만 부르고 🟡 만 한다(막지 않음) (실제 git · 가짜 gh)
t_testchange() {
  echo "[brief] 기존 시험 지움 · 고침 (#698) — 지움 · 고침 · 더하기만 · 안 건드림 · 카드 🟡 · 막지 않음"
  mkrepo tcg || { bad "기존 시험 시험 레포 준비 실패"; return; }
  local work="$W/tcg/work" stub="$W/tcg/stub" s0 s1 s2 s3 s4
  mkdir -p "$stub"
  ( cd "$work" && git checkout -q prod \
      && printf 'check "사례 하나" 0 "나옴" "" -- true\ncheck "사례 둘" 0 "기대 A" "" -- true\nfcheck "사례 셋" 1 "" "" -- false\n  ok "사례 넷"\n# check "주석 사례" 0\n' > scripts/tests/zz.sh \
      && git add -A && git commit -qm "#1 기준" && git push -q origin prod ) || { bad "기존 시험 기준 준비 실패"; return; }
  mk() { ( cd "$work" && git checkout -q -b "$1" prod && eval "$2" && git add -A && git commit -qm "$3" && git push -q origin "$1" 2>/dev/null && git checkout -q prod ); }
  mk issue/90-del "sed -i '/사례 하나/d' scripts/tests/zz.sh" "#90 사례 지움" \
    && mk issue/91-edit "sed -i 's/기대 A/기대 B/' scripts/tests/zz.sh" "#91 기대값 고침" \
    && mk issue/92-add "echo 'check \"사례 다섯\" 0 \"\" \"\" -- true' >> scripts/tests/zz.sh" "#92 더하기만" \
    && mk issue/93-doc "echo '// 93' >> docs/a.md" "#93 문서만" \
    && mk issue/94-many "sed -i '/^check\\|^fcheck\\|^  ok/d' scripts/tests/zz.sh" "#94 모두 지움" || { bad "기존 시험 브랜치 준비 실패"; return; }
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "$*" in
      *pullRequests*) cat "$STUB_PRS" ;;
      *issueOrPullRequest*) printf '@@@@ISS 80\ntitle=문서\n@@\n## 배경\n시험을 정리한다.\n' ;;
    esac ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr view")
    case "$*" in
      *"--json body"*) printf '%s\n' "${STUB_BODY:-}" ;;
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_SHA" ;;
      *) printf 'OPEN\tqa\t%s\t%s\tfalse\n' "$STUB_HR" "$STUB_SHA" ;;
    esac ;;
  "pr merge") echo "MERGE $3" >> "$STUB_LOG" ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  pr_kv3() {   # pr_kv3 <브랜치> <SHA> — qa PR #43
    printf '@@@@PR qa 43\ntitle=#80 제목\nauthor=dev\ndate=12/18\nhead=%s\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/43\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=\ncore=\ntests=\nhold=\ncommits=변경\nfile=scripts/tests/zz.sh\n' "$1" "$2"
  }
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/tcg/prs.txt" STUB_LOG="$W/tcg/log"; : > "$STUB_LOG"
    s0="$(git rev-parse origin/issue/90-del)"; s1="$(git rev-parse origin/issue/91-edit)"; s2="$(git rev-parse origin/issue/92-add)"; s3="$(git rev-parse origin/issue/93-doc)"; s4="$(git rev-parse origin/issue/94-many)"
    check "test-change — 사례를 지우면 지움 1 · 이름" 0 "기존 시험: 지움 1 · 고침 0줄 — 지움: 「사례 하나」" "" -- bash scripts/test-change.sh origin/issue/90-del
    check "test-change — 기대값 줄을 고치면 고침 1줄 · 이름 · 지움 0" 0 "기존 시험: 지움 0 · 고침 1줄 — 고침: 「사례 둘」" "" -- bash scripts/test-change.sh origin/issue/91-edit
    check "test-change — 더하기만 하면 출력 없음" 0 "" "기존 시험" -- bash scripts/test-change.sh origin/issue/92-add
    [ -z "$OUT" ] && ok "test-change — 더하기만: 출력이 비어 있음" || bad "더하기만 했는데 출력이 있음" "$OUT"
    check "test-change — 시험을 안 건드리면 출력 없음" 0 "" "기존 시험" -- bash scripts/test-change.sh origin/issue/93-doc
    check "test-change — 주석 줄의 check 는 사례로 세지 않음 · 사례 여럿을 지우면 이름이 나열됨" 0 "지움 4" "주석 사례" -- bash scripts/test-change.sh origin/issue/94-many
    # prod 가 분기 뒤에 사례를 더해도(분기점 기준) 지운 것으로 세지 않는다
    git checkout -q prod && echo 'check "prod 새 사례" 0 "" "" -- true' >> scripts/tests/zz.sh && git commit -qam "#2 prod 새 사례" && git push -q origin prod && git fetch -q origin || exit 1
    check "test-change — (경계) prod 가 앞서가도 prod 의 새 사례를 지운 것으로 보지 않음" 0 "" "prod 새 사례" -- bash scripts/test-change.sh origin/issue/92-add
    check "test-change — 없는 ref 는 오류 2" 2 "" "" -- bash scripts/test-change.sh origin/없음
    # 카드 — 🟡 만 하고 막지 않는다
    pr_kv3 issue/90-del "$s0" > "$STUB_PRS"
    check "카드 — 사례를 지우면 🟡 · 이름 · 막지 않음(🔴 아님)" 0 "기존 시험: 지움 1 · 고침 0줄 — 지움: 「사례 하나」" "" -- bash scripts/review.sh brief qa
    grep -qF "🟡 확인 후" <<< "$OUT" && ! grep -qF "🔴 보류" <<< "$OUT" && ok "카드 — 지움 → 🟡 확인 후 · 🔴 아님" || bad "지움 카드의 의견이 이상함" "$OUT"
    pr_kv3 issue/91-edit "$s1" > "$STUB_PRS"
    check "카드 — 기대값을 고치면 🟡 · 고친 줄 수" 0 "고침 1줄 — 고침: 「사례 둘」" "" -- bash scripts/review.sh brief qa
    pr_kv3 issue/92-add "$s2" > "$STUB_PRS"
    pr_kv3 issue/93-doc "$s3" > "$STUB_PRS"
    # 충돌 임시 PR (#1491) — 대상(qa)에 든 남의 시험 변경은 세지 않고, 이 이슈가 지운 것은 센다. qa 가 더 나가도 합친 때의 qa 기준
    git checkout -q -B qa prod && sed -i 's/사례 넷/사례 네 번째/' scripts/tests/zz.sh && git commit -qam "#95 남의 시험 고침" && git push -q -f origin qa 2>/dev/null \
      && git checkout -q -b conflict/93-qa origin/issue/93-doc && git merge -q --no-ff -m "#93 qa 받음" origin/qa && git push -q origin conflict/93-qa 2>/dev/null \
      && git checkout -q -b conflict/90-qa origin/issue/90-del && git merge -q --no-ff -m "#90 qa 받음" origin/qa && git push -q origin conflict/90-qa 2>/dev/null \
      && git checkout -q qa && sed -i '/사례 셋/d' scripts/tests/zz.sh && git commit -qam "#96 qa 가 더 나감" && git push -q origin qa 2>/dev/null && git checkout -q prod && git fetch -q origin || exit 1
    pr_kv3 conflict/93-qa "$(git rev-parse origin/conflict/93-qa)" > "$STUB_PRS"
    check "카드 — (정상 #1491) 충돌 임시 PR 은 남의 시험 변경을 세지 않음(qa 가 더 나가도)" 0 "" "기존 시험" -- bash scripts/review.sh brief qa
    pr_kv3 conflict/90-qa "$(git rev-parse origin/conflict/90-qa)" > "$STUB_PRS"
    check "카드 — (예외 #1491) 충돌 임시 PR 도 이 이슈가 지운 사례는 🟡" 0 "기존 시험: 지움 1 · 고침 0줄 — 지움: 「사례 하나」" "" -- bash scripts/review.sh brief qa
    # 이슈의 앞 판이 qa 에 이미 있으면 qa 에 견준 차이에는 안 남는다 — 이슈 쪽 부모를 prod 부터 본다
    git checkout -q -B qa prod && git push -q -f origin qa 2>/dev/null && git checkout -q -b issue/97-rework prod && sed -i '/사례 둘/d' scripts/tests/zz.sh && git commit -qam "#97 사례 지움" && git checkout -q qa && git merge -q --no-ff -m "#97 qa" issue/97-rework && git push -q origin qa 2>/dev/null \
      && git checkout -q issue/97-rework && echo '// 97' >> docs/a.md && git commit -qam "#97 재작업" && git push -q origin issue/97-rework 2>/dev/null \
      && git checkout -q -b conflict/97-qa && git merge -q --no-ff -m "#97 qa 받음" origin/qa && git push -q origin conflict/97-qa 2>/dev/null && git checkout -q prod && git fetch -q origin || exit 1
    pr_kv3 conflict/97-qa "$(git rev-parse origin/conflict/97-qa)" > "$STUB_PRS"
    check "카드 — (예외 #1491) 앞 판이 qa 에 있어도 이 이슈가 지운 사례는 🟡" 0 "기존 시험: 지움 1 · 고침 0줄 — 지움: 「사례 둘」" "" -- bash scripts/review.sh brief qa
    # qa + prod 짝 — 임시 qa PR 과 이슈 브랜치의 prod PR 이 카드 한 장
    { pr_kv3 conflict/97-qa "$(git rev-parse origin/conflict/97-qa)"; pr_kv3 issue/97-rework "$(git rev-parse origin/issue/97-rework)" | sed 's/^@@@@PR qa 43$/@@@@PR prod 44/; s#pull/43#pull/44#'; } > "$STUB_PRS"
    check "카드 — (#1491) qa+prod 짝 카드에도 지운 사례가 🟡" 0 "기존 시험: 지움 1 · 고침 0줄 — 지움: 「사례 둘」" "" -- bash scripts/review.sh brief
    grep -qF "prod PR #44 도 함께 승인" <<< "$OUT" && ok "(#1491) 그 카드는 qa+prod 한 장" || bad "(#1491) 짝 카드가 아님" "$OUT"
    # pr.sh — 본문에 쓸 줄이 안내로 나오고 막지 않는다
    # 카드는 scripts/tests 를 안 건드린 PR 에서 test-change.sh 를 부르지 않는다
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/tcg/pass"
  ) || { bad "기존 시험 카드 · pr.sh 시험"; return; }
  PASS="$(cat "$W/tcg/pass")"
}


# dev 판 시험 (#920) — dev 판으로 한 번 더 · 앱 파일은 내려받지 않음 · 막지 않음 · 재사용 · 카드 🟡 (실제 git · 가짜 실행기 · 가짜 gh)
t_devver() {
  echo "[brief] dev 판 시험 (#920) — dev 판 · 도구 경로만 · 막지 않음 · 재사용 · 카드 🟡"
  mkrepo itg || { bad "dev 판 시험 레포 준비 실패"; return; }
  local work="$W/itg/work" stub="$W/itg/stub" sp ok_line
  mkdir -p "$stub"
  (
    cd "$work" && git checkout -q prod || exit 1
    unset TOOL_TESTS_NO_CACHE   # 바깥 실행의 값이 재사용 사례에 새지 않게 (#1364)
    export STUB_RUNS="$W/itg/runs"; : > "$STUB_RUNS"
    # 가짜 실행기 — 어디서 돌았는지(디렉터리 이름) · 앱 파일이 보였는지 기록
    cat > scripts/test-scripts.sh <<'STUBEOF'
echo "$(basename "$PWD") $1 $([ -d backend ] && echo app-seen || echo no-app)" >> "$STUB_RUNS"
echo "  ✅ 통과 사례"

echo "결과: 끝"
STUBEOF
    git add -A && git commit -qm "#1 가짜 실행기" && git push -q origin prod && git push -q origin prod:dev || exit 1
    git checkout -q -b issue/95-itg prod && echo '# 95' >> scripts/x.sh && git add -A && git commit -qm "#95 스크립트" && git push -q origin issue/95-itg 2>/dev/null || exit 1
    git checkout -q prod && git fetch -q origin
    TT="bash scripts/tool-tests.sh issue/95-itg --dev-version"
    check "dev 판 시험 — (예외) 이슈 브랜치가 dev 에 아직 없으면 「확인 못 함」 · 종료 0" 0 "dev 판 시험 확인 못 함 (이슈 브랜치가 아직 origin/dev 에 없음)" "dev 판 시험(dev" -- $TT
    # dev = 이슈 머지 + 다른 이슈의 앱 변경(승인 전)
    git checkout -q -b devwork origin/dev && git merge -q --no-ff origin/issue/95-itg -m "머지 #95" && echo '// 앱 변경' >> backend/src/main/java/A.java && git commit -qam "#96 앱 변경" && git push -q origin devwork:dev || exit 1
    git fetch -q origin; git checkout -q prod
    : > "$STUB_RUNS"
    check "dev 판 시험 — (정상) dev 판으로 한 줄 · 묶음 1 · 새 실패 0" 0 "dev 판 시험(dev " "확인 못 함" -- env TOOL_TESTS_NO_CACHE=1 $TT
    grep -qE '^dev 판 시험\(dev [0-9a-f]{9}\): 묶음 1 · 통과 1 · 새 실패 0$' <<< "$OUT" && ok "dev 판 시험 — 출력은 줄 하나 · 형식대로" || bad "dev 판 시험 줄 형식 이상" "$OUT"
    grep -q '^branch judge no-app$' "$STUB_RUNS" && ok "dev 판 시험 — (경계) dev 판의 앱 파일(backend)은 내려받지 않아 시험에 안 보임" || bad "앱 파일이 시험에 보이거나 실행 기록이 다름" "$(cat "$STUB_RUNS")"
    : > "$STUB_RUNS"
    check "dev 판 시험 — (정상) 같은 도구 상태면 재사용 · 돌리지 않음" 0 "(재사용) dev 판 · judge" "스크립트 시험을 돌립니다" -- $TT
    [ ! -s "$STUB_RUNS" ] && ok "dev 판 시험 — 재사용하면 실행기를 부르지 않음" || bad "재사용인데 실행기가 돌았음" "$(cat "$STUB_RUNS")"
    # dev 에서만 실패 → 새 실패 · 종료 0 (막지 않음)
    git checkout -q devwork && sed -i 's/^echo "결과: 끝"$/echo "  ❌ 앞 이슈가 깬 사례"\necho "결과: 끝"/' scripts/test-scripts.sh && git commit -qam "#98 앞 이슈 변경" && git push -q origin devwork:dev && git fetch -q origin && git checkout -q prod || exit 1
    check "dev 판 시험 — (예외) dev 판에서만 실패하면 새 실패 1 · 그래도 종료 0(막지 않음)" 0 "묶음 1 · 통과 1 · 새 실패 1" "" -- $TT
  ) || { bad "dev 판 시험 시험 준비 · 실행"; return; }
  # pr.sh — 본문 줄 · 카드
  ( cd "$work" || exit 1
    check "pr.sh — (정상) dev 판 시험 줄이 prod PR 본문에 들어감(--dry-run · 줄을 넘겨 받음)" 0 "- dev 판 시험(dev abc123456): 묶음 1 · 통과 3 · 새 실패 0" "" -- env DEVVER_LINE="dev 판 시험(dev abc123456): 묶음 1 · 통과 3 · 새 실패 0" TOOL_TEST_LINES="스크립트 시험: judge 통과 3 · 실패 0 · 새 실패 0 (기준 prod abcdef1)" bash scripts/pr.sh issue/95-itg 95 prod --dry-run
    # 실제 devver_line 경로 (DEVVER_LINE 을 넣지 않음 · 가짜 gh · dev 머지 끝 블록 → tool-tests.sh --dev-version 을 실제로 부름)
    mkdir -p "$W/itg/stub2"; cat > "$W/itg/stub2/gh" <<'GHEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목" ;;
  "pr list") exit 0 ;;
  "pr create") echo "https://github.com/t/s/pull/77" ;;
  "pr view") case "$*" in *mergeable*) echo MERGEABLE ;; *) echo "https://github.com/t/s/pull/77" ;; esac ;;
  *) exit 0 ;;
esac
GHEOF
    chmod +x "$W/itg/stub2/gh"
    PRI=(env "PATH=$W/itg/stub2:$PATH" NO_FETCH=1 PR_JUDGE_TRIES=2 PR_JUDGE_SLEEP=0 TOOL_TESTS_NO_CACHE=1)
    check "pr.sh dev 머지 끝 — (정상) 실제 경로로 dev 판 시험을 돌려 줄을 보고 틀에 냄 · 새 실패도 종료 0" 0 "- [dev] dev 판 시험(dev " "" -- "${PRI[@]}" bash scripts/pr.sh issue/95-itg 95 dev --merge
    grep -qE -- '- \[dev\] dev 판 시험\(dev [0-9a-f]{9}\): 묶음 1 · 통과 1 · 새 실패 1$' <<< "$OUT" && ok "pr.sh dev 머지 끝 — dev 판에서만 실패한 사례가 새 실패 1 로 나옴" || bad "dev 머지 끝 dev 판 시험 줄 이상" "$OUT"
    # 카드 — dev 판 시험 새 실패 · 확인 못 함은 🟡 만(막지 않음) · 새 실패 0 은 ✅
    cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "$*" in
      *pullRequests*) cat "$STUB_PRS" ;;
      *issueOrPullRequest*) printf '@@@@ISS 95\ntitle=도구\n@@\n## 배경\ndev 판 시험.\n' ;;
    esac ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr view")
    case "$*" in
      *"--json body"*) printf '%s\n' "${STUB_BODY:-}" ;;
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_SHA" ;;
      *) printf 'OPEN\tqa\t%s\t%s\tfalse\n' "$STUB_HR" "$STUB_SHA" ;;
    esac ;;
  "pr merge") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
    chmod +x "$stub/gh"
    export PATH="$stub:$PATH" STUB_PRS="$W/itg/prs.txt"
    sha="$(git rev-parse origin/issue/95-itg)"
    pr_kv4() {   # pr_kv4 <dev 판 시험 줄>
      printf '@@@@PR qa 43\ntitle=#95 제목\nauthor=dev\ndate=12/21\nhead=issue/95-itg\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/43\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=\ncore=\ntests=\ndevv=%s\nhold=\ncommits=변경\nfile=scripts/x.sh\n' "$sha" "$1"
    }
    pr_kv4 "dev 판 시험(dev abc123456): 묶음 1 · 통과 3 · 새 실패 0" > "$STUB_PRS"
    pr_kv4 "dev 판 시험(dev abc123456): 묶음 2 · 통과 5 · 새 실패 1" > "$STUB_PRS"
    check "카드 — (예외) dev 판 시험 새 실패는 🟡 확인 후 · 막지 않음" 0 "🟡 dev 판 시험(dev abc123456): 묶음 2 · 통과 5 · 새 실패 1" "" -- bash scripts/review.sh brief qa
    grep -qF "🟡 확인 후" <<< "$OUT" && ! grep -qF "🔴 보류" <<< "$OUT" && ok "카드 — dev 판 시험 새 실패 → 🟡 확인 후 · 🔴 아님" || bad "dev 판 시험 새 실패 카드의 의견이 이상함" "$OUT"
    pr_kv4 "dev 판 시험 확인 못 함 (이슈 브랜치가 아직 origin/dev 에 없음)" > "$STUB_PRS"
    check "카드 — (예외) dev 판 시험 확인 못 함도 🟡 · 막지 않음" 0 "🟡 dev 판 시험 확인 못 함" "🔴 보류" -- bash scripts/review.sh brief qa
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/itg/pass"
  ) || { bad "dev 판 시험 pr.sh 시험"; return; }
  PASS="$(cat "$W/itg/pass")"
}
# 시험 결과의 실패 수 · 카드의 「라이브러리 변경」 · 「변경」 줄 · PR 번호 안내 (#1364)
t_subcount() {
  echo "[brief] 하위 셸에서 실패한 사례도 「결과:」 줄에 센다 (#1364) — 가짜 묶음 사본"
  local S="$W/subcount/scripts" n
  mkdir -p "$S/tests" || { bad "시험 폴더 준비 실패"; return; }
  cp "$HERE/test-scripts.sh" "$HERE/wsl-run.sh" "$S/"; cp "$HERE/tests/common.sh" "$S/tests/"
  for n in s1 s2; do printf 'bundle_%s() { ok "바깥"; ( bad "하위 셸" ); ( bad "나란히 하나" ) & ( bad "나란히 둘" ) & wait; ( ok "하위 셸 통과" ); }\n' "$n" > "$S/tests/$n.sh"; done
  local run=(env -u TEST_SCRIPTS_INNER -u AX_RUNNER _AX_GITBASH_INNER=1 bash "$S/test-scripts.sh")
  check "실패 수 — (정상) 하위 셸의 실패 3건이 결과 줄에 · 종료 1" 1 "결과: 통과 2 · 실패 3" "" -- "${run[@]}" s1
  check "실패 수 — (정상) 묶음 여럿을 함께 돌려도 같음"            1 "결과: 통과 4 · 실패 6" "" -- "${run[@]}" s1 s2
  printf 'bundle_s3() { ( CNTD="$W/없는/곳"; bad "못 씀" ); }\n' > "$S/tests/s3.sh"
  check "실패 수 — (예외) 세는 파일을 못 쓰면 실패로 끝냄"          1 "사례 수를 세지 못함" "" -- "${run[@]}" s3
}

t_cardfix() {
  echo "[brief] 카드 — 명령 줄만 바뀐 package.json · 이어 쌓은 이슈의 변경 줄 · PR 번호를 적음 (#1364)"
  mkrepo cardfix || { bad "카드 시험 레포 준비 실패"; return; }
  local work="$W/cardfix/work" stub="$W/cardfix/stub" pj=frontend/package.json n
  mkdir -p "$stub" "$W/cardfix/body"
  (
    cd "$work" || exit 1
    pjson() { git checkout -q -b "$1" prod && printf '%s\n' "$2" > "$pj" && git commit -qam "#${1//[!0-9]/} $1" && git push -q origin "$1" 2>/dev/null; }
    pjson issue/50-scr '{"name":"x","version":"1","scripts":{"build":"echo {new}","lint":"echo \"]\""}}' || exit 1
    pjson issue/51-dep '{"name":"x","version":"1","scripts":{"build":"echo"},"dependencies":{"a":"1"}}' || exit 1
    pjson issue/52-bad '{"name":"x","version":"1","scripts":{"build":"echo"' || exit 1
    git checkout -q prod
    git checkout -q -b issue/41-a prod && echo a >> docs/a.md && git commit -qam "#41 앞 이슈의 커밋" && git push -q origin issue/41-a 2>/dev/null || exit 1
    git checkout -q -b issue/42-b issue/41-a && echo b > docs/b.md && git add -A && git commit -qm "#42 뒤 이슈의 커밋" && git push -q origin issue/42-b 2>/dev/null || exit 1
    git checkout -q prod && git fetch -q origin
    echo '목적' > "$W/cardfix/body/41"; echo '선행: #41' > "$W/cardfix/body/42"
    cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql") case "$*" in *pullRequests*) cat "$STUB_PRS" 2>/dev/null ;; esac ;;
  "api repos/"*"/pulls/77") echo "PR issue/50-scr" ;;
  "api repos/"*"/pulls/"*) exit 1 ;;
  "api repos/"*) echo maintain ;;
  "issue view") cat "$STUB_BODIES/$3" 2>/dev/null || exit 1 ;;
  *) exit 1 ;;
esac
STUBEOF
    chmod +x "$stub/gh"
    export PATH="$stub:$PATH" STUB_PRS="$W/cardfix/prs.txt" STUB_BODIES="$W/cardfix/body"
    pr_kv5() {   # pr_kv5 <브랜치> <파일> <GitHub 커밋 제목들>
      printf '@@@@PR qa 43\ntitle=#%s 제목\nauthor=dev\ndate=12/27\nhead=%s\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/43\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=\ncore=\ntests=\nhold=\ncommits=%s\nfile=%s\n' "${1//[!0-9]/}" "$1" "$(git rev-parse "origin/$1")" "$3" "$2" > "$STUB_PRS"
    }
    pr_kv5 issue/50-scr "$pj" "명령 줄"
    check "카드 — (정상) package.json 의 명령 줄만 바뀌면 「라이브러리 변경」 없음" 0 "PR #43" "라이브러리 변경" -- bash scripts/review.sh brief qa
    pr_kv5 issue/51-dep "$pj" "라이브러리"
    check "카드 — (경계) dependencies 가 바뀌면 그대로 「라이브러리 변경」" 0 "라이브러리 변경" "" -- bash scripts/review.sh brief qa
    pr_kv5 issue/52-bad "$pj" "깨짐"
    check "카드 — (예외) package.json 을 읽지 못하면 「라이브러리 변경」" 0 "라이브러리 변경" "" -- bash scripts/review.sh brief qa
    pr_kv5 issue/42-b docs/b.md "앞 이슈의 커밋 ¦ 뒤 이슈의 커밋"
    check "카드 — (정상) 이어 쌓은 이슈의 변경 줄은 이 이슈의 커밋만" 0 "뒤 이슈의 커밋" "앞 이슈의 커밋" -- bash scripts/review.sh brief qa
    : > "$STUB_PRS"
    check "brief — (예외) PR 번호를 적으면 조회 전에 이슈 번호를 넣으라고 알림" 0 "#77 은 PR 번호입니다 — 이슈 번호를 넣으세요 (이 PR 의 이슈: 50)" "PR 브리핑 ·" -- bash scripts/review.sh brief qa 77
    check "brief — (경계) PR 번호와 이슈 번호를 섞으면 알리고 이슈 번호만 브리핑" 0 "PR 브리핑 ·" "" -- bash scripts/review.sh brief qa 77 41
    [[ "$OUT" == *"#77 은 PR 번호입니다"* ]] || bad "brief — 섞었을 때 PR 번호 알림이 없음" "$OUT"
    # HEAD 가 이미 prod 에 든 PR(역반영) · 먼저 prod 에 든 이슈의 충돌 임시 PR — 비교가 비어도 경고는 남는다
    pjson issue/53-in '{"name":"x","version":"1","scripts":{"build":"echo"},"dependencies":{"b":"2"}}' || exit 1
    git checkout -q -b conflict/53-qa issue/53-in && git checkout -q -b side53 prod && echo s > docs/s.md && git add -A && git commit -qm "#99 곁" && git checkout -q conflict/53-qa && git merge -q --no-ff -m "#53 qa 받음" side53 && git push -q origin conflict/53-qa 2>/dev/null || exit 1
    git checkout -q prod && git merge -q --no-ff -m "prod 반영 #53" issue/53-in && git push -q origin prod 2>/dev/null && git fetch -q origin || exit 1
    pr_kv5 issue/53-in "$pj" "이미 prod"
    check "카드 — (예외) HEAD 가 이미 prod 에 있으면 「라이브러리 변경」을 지우지 않음" 0 "라이브러리 변경" "" -- bash scripts/review.sh brief qa
    pr_kv5 conflict/53-qa "$pj" "충돌 임시"
    check "카드 — (예외) 먼저 prod 에 든 이슈의 충돌 임시 PR 도 「라이브러리 변경」" 0 "라이브러리 변경" "" -- bash scripts/review.sh brief qa
    # 충돌 임시 PR 의 두 칸이 비면 처음 PR 의 칸 (#1364)
    pr_kv5 issue/53-in docs/a.md "처음"; sed 's/^removed=.*//' "$STUB_PRS" > "$W/cardfix/orig.txt"; printf 'decided=처음 PR 의 정한 것\nremoved=처음 PR 의 지운 것\n' >> "$W/cardfix/orig.txt"
    pr_kv5 conflict/53-qa docs/a.md "임시"; sed 's/qa 43/qa 44/; s#pull/43#pull/44#' "$STUB_PRS" > "$W/cardfix/temp.txt"; cat "$W/cardfix/orig.txt" "$W/cardfix/temp.txt" > "$STUB_PRS"
    check "카드 — (정상) 충돌 임시 PR 의 두 칸이 비면 처음 PR 의 칸을 씀" 0 "(처음 PR #43) 처음 PR 의 정한 것" "⚠ 비어 있음" -- bash scripts/review.sh brief qa
    sed -i "0,/^sha=/s/^sha=.*/sha=$(git rev-parse origin/prod)/" "$STUB_PRS"
    check "카드 — (예외) 처음 PR 의 HEAD 가 임시 PR 의 이슈 HEAD 와 다르면 대신 보이지 않음" 0 "⚠ 비어 있음" "처음 PR 의 정한 것" -- bash scripts/review.sh brief qa
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/cardfix/pass"
  ) || { bad "카드 고침 시험"; return; }
  PASS="$(cat "$W/cardfix/pass")"
}

bundle_brief() { t_brief; before=$FAIL; t_approval; before=$FAIL; t_mergeretry; before=$FAIL; t_ghfilter; before=$FAIL; t_prodmerge; before=$FAIL; t_recheck; before=$FAIL; t_prodconf; before=$FAIL; t_toolchg; before=$FAIL; t_prodcheck; before=$FAIL; t_toolcache; before=$FAIL; t_toollazy; before=$FAIL; t_toolpick; t_bundleauto; before=$FAIL; t_qasum; before=$FAIL; t_dbpre; t_prodsync; before=$FAIL; t_multiprod; before=$FAIL; t_corerules; before=$FAIL; t_testchange; before=$FAIL; t_devver; before=$FAIL; t_subcount; before=$FAIL; t_cardfix; }
