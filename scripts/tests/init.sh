# 시험 묶음 init — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh init 으로
# shellcheck shell=bash
# 묶음순서: 125
# 설명: init.sh — 새 레포 차리기: project(라벨 · 브랜치 보기 · 보드 칸 · 보기 · 개선 기록 · 준비 점검 · 다름은 그대로) · pc(local.env 에 USE_* 줄만) (가짜 gh · 임시 git 설정 · #815)
# ============================================================ init
# 가짜 gh — 라벨 · 브랜치 · 보드 · 개선 기록을 파일로 흉내 낸다. 쓰기는 log 에 한 줄씩 남는다(LABEL · BOARD · FIELD · VIEW · ICREATE · ILABEL)
mkinit_stub() {   # mkinit_stub <폴더>
  local stub="$1"; mkdir -p "$stub"
  cat > "$stub/gh" <<'STUB'
#!/usr/bin/env bash
S="$(dirname "$0")"
echo "$*" >> "$S/calls"
case "$1" in
  auth) [ ! -e "$S/nologin" ] || exit 1; printf 'github.com\n  - Active account: true\n  - Token: gho_FAKESECRETVALUE\n  - Token scopes: '"'"'project'"'"', '"'"'repo'"'"'\n'; exit 0 ;;
  label)
    case "$2" in
      list) cat "$S/labels.tsv" ;;
      create) [ "$3" != "${STUB_FAIL_LABEL:-}" ] || { echo "HTTP 500 gho_LEAKEDTOKEN9 Token: gho_LEAKEDTOKEN9" >&2; exit 1; }
              printf '%s\t%s\t%s\n' "$3" "$5" "$7" >> "$S/labels.tsv"; echo "LABEL $3" >> "$S/log" ;;
    esac; exit 0 ;;
  issue)
    case "$2" in
      list) cat "$S/records" ;;
      create) cp "$(for a in "$@"; do [ "$p" = "--body-file" ] && echo "$a"; p="$a"; done)" "$S/epic.md"; echo "ICREATE $*" >> "$S/log"; echo "https://github.com/test/sample/issues/50" ;;
      edit) [ -z "${STUB_FAIL_EDIT:-}" ] || { echo "edit 실패" >&2; exit 1; }; echo 50 >> "$S/records"; echo "ILABEL $*" >> "$S/log" ;;
    esac; exit 0 ;;
esac
[ "$1" = api ] || { echo "가짜 gh: 모르는 호출 $*" >&2; exit 1; }
shift; m=GET; [ "$1" = -X ] && { m="$2"; shift 2; }
p="$1"; shift
case "$m $p" in
  "GET repos/test/sample") case "$*" in *default_branch*) cat "$S/default" ;; *permissions*) cat "$S/perm" ;; esac ;;
  "GET repos/test/sample/branches"*) cat "$S/branches" ;;
  "GET repos/test/sample/issues/"*) echo "NODE_${p##*/}" ;;
  "POST users/test/projectsV2/"*"/views")
    n=""; l=""; f=""; pr=""; for a in "$@"; do case "$pr" in -f) case "$a" in name=*) n="${a#name=}" ;; layout=*) l="${a#layout=}" ;; filter=*) f="${a#filter=}" ;; esac ;; esac; pr="$a"; done
    case "$l" in table) L=TABLE_LAYOUT ;; board) L=BOARD_LAYOUT ;; roadmap) L=ROADMAP_LAYOUT ;; esac
    printf 'V\t%s\t%s\t%s\n' "$n" "$L" "$f" >> "$S/pf"; echo "VIEW $n $l $f" >> "$S/log" ;;
  "POST graphql") ;;
  "GET graphql"|"POST "*|"GET "*) : ;;
esac
if [ "$p" = graphql ]; then
  case "$*" in
    *deleteProjectV2View*) [ -z "${STUB_FAIL_DELVIEW:-}" ] || { echo "HTTP 403 cannot delete view" >&2; exit 1; }
                           vid=""; pr=""; for a in "$@"; do [ "$pr" = -f ] && case "$a" in v=*) vid="${a#v=}" ;; esac; pr="$a"; done
                           awk -F'\t' -v v="$vid" '$5 != v' "$S/pf" > "$S/pf.t"; mv "$S/pf.t" "$S/pf"; echo "DELVIEW $vid" >> "$S/log" ;;
    *addProjectV2ItemById*) pid=""; pr=""; for a in "$@"; do [ "$pr" = -f ] && case "$a" in p=*) pid="${a#p=}" ;; esac; pr="$a"; done
                            echo "$pid" >> "$S/items"; echo "ADD $pid" >> "$S/log" ;;
    *projectItems*) cat "$S/items" ;;
    *"repository(owner"*) [ -z "${STUB_BOARD_ERR:-}" ] || { echo "$STUB_BOARD_ERR" >&2; exit 1; }; cat "$S/boards" ;;
    *createProjectV2Field*) n=""; pr=""; for a in "$@"; do [ "$pr" = -f ] && case "$a" in n=*) n="${a#n=}" ;; esac; pr="$a"; done
                            printf 'F\t%s\tDATE\n' "$n" >> "$S/pf"; echo "FIELD $n" >> "$S/log" ;;
    *"createProjectV2("*) printf 'P\tPID9\t9\thttps://github.com/users/test/projects/9\ttest\tUser\n' >> "$S/boards"; echo "BOARD" >> "$S/log"
                          printf 'V\tView 1\tTABLE_LAYOUT\t\tVID_DEFAULT\n' >> "$S/pf"
                          printf 'PID9\t9\thttps://github.com/users/test/projects/9\n' ;;
    *"node(id"*) cat "$S/pf" ;;
  esac
fi
exit 0
STUB
  chmod +x "$stub/gh"
}
t_init() {
  echo "[init] 새 레포 차리기 — project · pc"
  local d="$W/init"; mkrepo init || { bad "시험 레포 준비 실패"; return; }
  local R="$d/work" S="$d/stub"; mkinit_stub "$S"
  cp "$HERE/init.list" "$R/scripts/"
  git -C "$R" remote set-url origin https://github.com/test/sample.git
  run() { ( cd "$R" && env WORKTREE_DIR="$d/ax-wt" PATH="$S:$PATH" _AX_GITBASH_INNER=1 bash scripts/init.sh "$@" ); }
  reset() {   # reset — 아무것도 없는 레포(브랜치 · 권한은 정상)
    rm -f "$S/log" "$S/calls" "$S/nologin" "$S/epic.md"; : > "$S/items"; : > "$S/labels.tsv"; : > "$S/pf"; : > "$S/records"
    printf 'prod\nqa\ndev\n' > "$S/branches"; echo prod > "$S/default"; echo maintain > "$S/perm"
    printf 'R\tREPOID\tOWNID\ttest\tUser\n' > "$S/boards"
  }
  full() {    # full — init.list 의 것이 모두 있는 레포(개선 기록 #7 하나)
    reset
    lst() { awk -F' :: ' -v k="$1" '$1 == k { print }' "$HERE/init.list"; }
    lst label | awk -F' :: ' '{ printf "%s\t%s\t%s\n", $2, $3, $4 }' > "$S/labels.tsv"
    printf 'R\tREPOID\tOWNID\ttest\tUser\nP\tPID1\t1\thttps://github.com/users/test/projects/1\ttest\tUser\n' > "$S/boards"
    printf 'F\t시작일\tDATE\nF\t종료일\tDATE\nV\t요건별\tTABLE_LAYOUT\tis:open\nV\t칸반\tBOARD_LAYOUT\t\nV\t대시보드 · 배포별\tTABLE_LAYOUT\tis:open has:milestone\nV\t로드맵\tROADMAP_LAYOUT\tis:open -label:에픽\n' > "$S/pf"
    echo 7 > "$S/records"
  }
  nolog() { [ ! -s "$S/log" ]; }
  addlog() { grep -c '^ADD ' "$S/log"; }

  # ---- 인자 · 준비 점검 ----
  check "(예외) 인자가 없으면 설명만 · 종료 1" 1 "init.sh project" "" -- run
  check "(예외) 모르는 인자 · 명령은 막음 · 종료 1" 1 "알 수 없는" "" -- run project --nope
  reset; git -C "$R" remote remove origin
  check "(예외) origin 이 없으면 사람이 할 일 한 줄 · 종료 1 · 아무것도 만들지 않음" 1 "git remote add origin" "" -- run project --yes
  nolog && ok "(예외) origin 없음 — 만든 것 없음" || bad "(예외) origin 없음인데 만듦" "$(cat "$S/log")"
  git -C "$R" remote add origin https://gitlab.com/test/sample.git
  check "(경계) GitLab 주소면 안내 + 준비할 것 · 종료 1" 1 "GitLab" "" -- run project --yes
  git -C "$R" remote set-url origin https://example.org/test/sample.git
  check "(경계) 알 수 없는 서비스 주소면 멈춤 · 종료 1" 1 "알 수 없음" "" -- run project --yes
  nolog && [ ! -e "$S/calls" ] && ok "(경계) GitLab · 알 수 없는 주소 — gh 를 부르지도 않음" || bad "(경계) 멈췄는데 gh 를 부름" "$(cat "$S/calls" 2>/dev/null)"
  git -C "$R" remote set-url origin https://github.com/test/sample.git
  touch "$S/nologin"
  check "(예외) 로그인 안 됨 — 사람이 할 일 한 줄 · 종료 1" 1 "gh auth login" "" -- run project --yes
  rm -f "$S/nologin"; echo write > "$S/perm"
  check "(예외) maintain 이 아니면 종료 3 · 아무것도 만들지 않음" 3 "maintain" "" -- run project --yes
  nolog && ok "(예외) 권한 부족 — 만든 것 없음" || bad "(예외) 권한 부족인데 만듦" "$(cat "$S/log")"
  local E="$d/empty"; mkdir -p "$E"; git -C "$E" init -q; git -C "$E" remote add origin https://github.com/test/sample.git
  check "(예외) 커밋이 없는 빈 레포면 사람이 할 일 한 줄 · 종료 1" 1 "첫 커밋" "" -- env PATH="$S:$PATH" bash -c "cd '$E' && bash '$R/scripts/init.sh' project --yes"

  # ---- 만들기 ----
  reset
  check "(정상) 아무것도 없으면 미리보기는 종료 4 · 아무것도 만들지 않음" 4 "만들 것: 라벨 에픽" "만듦:" -- run project
  nolog && grep -qF "만들 것: 보드" <<< "$OUT" && grep -qF "만들 것: 보기 로드맵" <<< "$OUT" && ok "(정상) 미리보기에 보드 · 보기도 나오고 log 는 비어 있음" || bad "(정상) 미리보기 이상" "$OUT"
  check "(정상) --yes 로 실행 — 종료 0 · 토큰 줄이 출력에 없음" 0 "화면에서 할 일" "FAKESECRET" -- run project --yes
  [ "$(grep -c '^LABEL ' "$S/log")" = 7 ] && [ "$(grep -c '^BOARD' "$S/log")" = 1 ] && [ "$(grep -c '^FIELD ' "$S/log")" = 2 ] && [ "$(grep -c '^VIEW ' "$S/log")" = 4 ] \
    && ok "(정상) 라벨 7 · 보드 1 · 칸 2 · 보기 4 를 만듦" || bad "(정상) 만든 수 이상" "$(cat "$S/log")"
  grep -qF "VIEW 로드맵 roadmap is:open -label:에픽" "$S/log" && grep -q '^ICREATE .*--label 에픽' "$S/log" && grep -q '^ILABEL .*개선기록' "$S/log" \
    && ok "(정상) 로드맵 보기 필터 · 개선 기록 에픽(라벨 에픽 + 개선기록)" || bad "(정상) 보기 · 에픽 이상" "$(cat "$S/log")"
  grep -qxF "종류: 계속 가는 묶음" <<< "$(head -1 "$S/epic.md")" && ok "(정상) 개선 기록 본문 첫 줄 = 종류: 계속 가는 묶음(틀 검사 통과)" || bad "(정상) 에픽 본문 이상" "$(head -3 "$S/epic.md")"
  grep -qF "보드: #50 넣음" <<< "$OUT" && [ "$(addlog)" = 1 ] && ok "(정상) 새 개선 기록 에픽(#50)이 진척 보드에 들어감" || bad "(정상) 새 에픽이 보드에 안 들어감" "$OUT $(cat "$S/log")"
  cp "$S/epic.md" "$d/epic-body.md"
  [ "$(grep -c '^DELVIEW ' "$S/log")" = 1 ] && grep -qF "지움: 새 보드의 기본 보기 「View 1」" <<< "$OUT" && ! grep -q 'View 1' "$S/pf" \
    && ok "(정상) 보드를 새로 만들면 기본 보기 「View 1」을 지움 — 보기 4 만 남음" || bad "(정상) 새 보드의 View 1 처리 이상" "$OUT $(cat "$S/log")"
  : > "$S/log"
  check "(정상) 다시 돌리면 「모두 있음」 · 종료 0 · 새로 만든 것 없음" 0 "모두 있음" "만듦:" -- run project --yes
  nolog && ok "(정상) 두 번째 실행 — log 변화 없음" || bad "(정상) 두 번째 실행에 또 만듦" "$(cat "$S/log")"

  # ---- 기본 보기 「View 1」 — 새로 만든 보드만 지움 ----
  reset; export STUB_FAIL_DELVIEW=1
  check "(예외) View 1 을 못 지워도 「화면에서 지우기」 한 줄 · 나머지는 계속 · 종료 0" 0 "화면에서 지우기: 새 보드의 기본 보기" "못 함:" -- run project --yes
  unset STUB_FAIL_DELVIEW
  [ "$(grep -c '^VIEW ' "$S/log")" = 4 ] && grep -q '^ICREATE ' "$S/log" && ok "(예외) 지우기 실패 — 보기 4 · 개선 기록은 만듦" || bad "(예외) 지우기 실패 뒤 이상" "$(cat "$S/log")"
  full; printf 'V\tView 1\tTABLE_LAYOUT\t\tVID_OLD\n' >> "$S/pf"
  check "(정상) 있던 보드의 「View 1」은 그대로 둠(목록에 없는 보기) · 종료 0" 0 "모두 있음" "지움:" -- run project --yes
  nolog && grep -q 'View 1' "$S/pf" && ok "(정상) 있던 보드 — 삭제 호출 없음" || bad "(정상) 있던 보드의 View 1 을 건드림" "$(cat "$S/log")"

  # ---- 있는 것은 그대로 ----
  full
  check "(정상) 모두 있는 레포 — 「모두 있음」 · 종료 0 (미리보기)" 0 "모두 있음" "만들 것:" -- run project
  sed -i 's/^시험\t.*/시험\tFFFFFF\t다른 설명/' "$S/labels.tsv" 2>/dev/null; awk -F'\t' 'BEGIN{OFS="\t"} $1=="시험"{$2="FFFFFF"} {print}' "$S/labels.tsv" > "$S/l2" && mv "$S/l2" "$S/labels.tsv"
  awk -F'\t' 'BEGIN{OFS="\t"} $2=="로드맵"{$4="is:open"} {print}' "$S/pf" > "$S/p2" && mv "$S/p2" "$S/pf"
  check "(정상) 이름이 같고 색이 다른 라벨 · 필터가 다른 보기 — 「다름 — 그대로 둠」 · 종료 0 · 바꾸지 않음" 0 "다름 — 그대로 둠: 라벨 시험" "만듦:" -- run project --yes
  grep -qF "다름 — 그대로 둠: 보기 로드맵" <<< "$OUT" && nolog && ok "(정상) 보기 로드맵도 다름 · log 변화 없음" || bad "(정상) 다름 처리 이상" "$OUT $(cat "$S/log" 2>/dev/null)"

  # ---- 개선 기록 ----
  full; : > "$S/records"
  check "(정상) 개선 기록이 0건이면 하나 만든다 — 라벨 에픽 + 개선기록" 0 "만듦: 개선 기록 에픽 #50" "" -- run project --yes
  grep -q '^ICREATE ' "$S/log" && grep -q '^ILABEL ' "$S/log" && ok "(정상) 에픽 만들기 + 라벨 더하기 호출" || bad "(정상) 에픽 호출 없음" "$(cat "$S/log" 2>/dev/null)"
  full; echo PID1 > "$S/items"; : > "$S/records"
  check "(정상) 에픽이 이미 보드에 있으면 그대로 — 넣지 않음" 0 "보드: #50 이미 있음 — 그대로" "" -- run project --yes
  [ "$(addlog)" = 0 ] && ok "(정상) 이미 있음 — 넣기 호출 없음" || bad "(정상) 이미 있는데 또 넣음" "$(cat "$S/log")"
  full
  check "(정상) 1건이면 만들지 않고 「있음 #7」" 0 "있음: 개선 기록 #7" "" -- run project --yes
  nolog && ok "(정상) 1건 — 만든 것 없음" || bad "(정상) 1건인데 만듦" "$(cat "$S/log")"
  full; printf '7\n9\n' > "$S/records"
  check "(정상) 둘 이상이면 만들지 않고 알림" 0 "둘 이상 — 그대로 둠" "" -- run project --yes
  nolog && ok "(정상) 둘 이상 — 만든 것 없음" || bad "(정상) 둘 이상인데 만듦" "$(cat "$S/log")"
  full; : > "$S/records"; export STUB_FAIL_EDIT=1
  check "(예외) 에픽은 만들어졌는데 라벨을 못 붙이면 종료 2 · 다시 실행하면 둘이 된다는 안내" 2 "다시 실행하면 하나 더 생김" "" -- run project --yes
  full; : > "$S/records"; export STUB_FAIL_EDIT=1
  check "(예외) 라벨 실패 뒤 끝의 「다시 실행」 안내가 「이미 만든 것은 건너뜀」으로만 말하지 않고 라벨을 먼저 붙이라고 함(#913)" 2 "라벨 개선기록 을 먼저 붙여야 합니다" "" -- run project --yes
  unset STUB_FAIL_EDIT

  # ---- 브랜치는 보기만 ----
  full; printf 'prod\ndev\n' > "$S/branches"; echo dev > "$S/default"
  check "(정상) 브랜치가 없거나 기본 브랜치가 prod 가 아니면 안내만 · 종료 0" 0 "도구는 브랜치를 만들지 않음" "모두 있음" -- run project --yes
  grep -qF "없음: 브랜치 qa" <<< "$OUT" && grep -qF "기본 브랜치가 prod 가 아님(지금 dev)" <<< "$OUT" && ok "(정상) 없는 브랜치 · 기본 브랜치 안내" || bad "(정상) 브랜치 안내 이상" "$OUT"
  grep -qE 'git/refs|POST|branches/.*-X' "$S/calls" && bad "(정상) 브랜치를 만들려 함" "$(cat "$S/calls")" || ok "(정상) 브랜치를 만드는 호출 없음"
  nolog && ok "(정상) 안내만 — 만든 것 없음" || bad "(정상) 브랜치 안내인데 만듦" "$(cat "$S/log")"

  # ---- 보드 건너뜀 · 멈춤 ----
  reset; export STUB_BOARD_ERR="GraphQL: INSUFFICIENT_SCOPES (token needs project)"
  check "(예외) 보드 범위가 없으면 보드만 건너뛰고 라벨 · 개선 기록은 만든다 · 종료 0" 0 "토큰 범위 project" "" -- run project --yes
  unset STUB_BOARD_ERR
  grep -qF "보드에 넣기 건너뜀(권한 없음)" <<< "$OUT" && ok "(예외) 보드 권한이 없으면 에픽은 만들고 보드에 넣기만 한 줄 건너뜀" || bad "(예외) 넣기 건너뜀 한 줄 없음" "$OUT"
  [ "$(grep -c '^LABEL ' "$S/log")" = 7 ] && grep -q '^ICREATE ' "$S/log" && ! grep -qE '^(BOARD|FIELD|VIEW)' "$S/log" && ok "(예외) 라벨 7 · 개선 기록 만듦 · 보드 건너뜀" || bad "(예외) 보드 건너뜀 이상" "$(cat "$S/log")"
  reset; printf '# 시험용 묶음 결정\nuse :: board :: 0\n' >> "$R/scripts/init.list"
  check "(예외) 보드가 「안 씀」으로 정해지면 보드만 건너뜀" 0 "「안 씀」으로 정해져 있음" "" -- run project --yes
  grep -qF "보드에 넣기 건너뜀(보드는 「안 씀」" <<< "$OUT" && ok "(예외) 안 씀 — 에픽은 만들고 보드에 넣기는 건너뜀" || bad "(예외) 안 씀 넣기 건너뜀 한 줄 없음" "$OUT"
  ! grep -qE '^(BOARD|FIELD|VIEW)' "$S/log" && grep -q '^LABEL ' "$S/log" && ok "(예외) 안 씀 — 보드 호출 없음 · 라벨은 만듦" || bad "(예외) 안 씀인데 보드를 건드림" "$(cat "$S/log")"
  cp "$HERE/init.list" "$R/scripts/"
  full; printf 'R\tREPOID\tOWNID\ttest\tUser\nP\tPID1\t1\thttps://github.com/users/test/projects/1\ttest\tUser\nP\tPID2\t2\thttps://github.com/users/test/projects/2\ttest\tUser\n' > "$S/boards"
  check "(예외) 연결된 보드가 둘 이상이면 고르지 않고 멈춤 · 종료 1" 1 "--board <번호>" "" -- run project --yes
  nolog && ok "(예외) 보드 둘 — 만든 것 없음" || bad "(예외) 보드 둘인데 만듦" "$(cat "$S/log")"
  check "(정상) --board 로 고르면 진행" 0 "모두 있음" "" -- run project --board 2
  check "(예외) --board 가 연결된 보드가 아니면 멈춤 · 종료 1" 1 "연결된 보드가 아님" "" -- run project --board 5

  # ---- 에픽을 보드에 넣기 (#815) — epic.sh new 와 에픽으로 바꾼 이슈(gh_board_add) ----
  full; : > "$S/records"
  check "(정상) epic.sh new 로 만든 에픽이 보드에 들어감" 0 "보드: #50 넣음" "" -- bash -c "cd '$R' && env PATH='$S:$PATH' WORKTREE_DIR='$d/ax-wt' _AX_GITBASH_INNER=1 bash scripts/epic.sh new --title 시험 --body-file '$d/epic-body.md' --yes"
  [ "$(addlog)" = 1 ] && ok "(정상) 넣기 호출 1건" || bad "(정상) 넣기 호출 수 이상" "$(cat "$S/log")"
  gadd() { ( cd "$R" && . scripts/gh-lib.sh && WORKTREE_DIR="$d/ax-wt" PATH="$S:$PATH" gh_board_add "$1" ); }
  : > "$S/log"; : > "$S/items"
  check "(정상) 에픽으로 바꾼 이슈(#42)도 같은 함수로 보드에 넣음" 0 "보드: #42 넣음" "" -- gadd 42
  check "(정상) 이미 보드에 있으면 한 줄만 · 바꾸지 않음" 0 "보드: #42 이미 있음" "" -- gadd 42
  [ "$(addlog)" = 1 ] && ok "(정상) 두 번째는 넣지 않음" || bad "(정상) 두 번 넣음" "$(cat "$S/log")"
  printf 'R\tREPOID\tOWNID\ttest\tUser\n' > "$S/boards"; : > "$S/log"
  check "(예외) 연결된 보드가 없으면 건너뜀 · 종료 0(본 작업은 계속)" 0 "보드에 넣기 건너뜀(연결된 보드 없음)" "" -- gadd 42
  printf 'R\tREPOID\tOWNID\ttest\tUser\nP\tPID1\t1\tu\ttest\tUser\nP\tPID2\t2\tu\ttest\tUser\n' > "$S/boards"; : > "$S/items"
  check "(예외) 보드가 둘 이상이면 고르지 않고 건너뜀 · 종료 0" 0 "둘 이상 — 고르지 않음" "" -- gadd 42
  nolog && ok "(예외) 건너뜀 — 넣은 것 없음" || bad "(예외) 건너뛰어야 하는데 넣음" "$(cat "$S/log")"

  # ---- 중간 실패 ----
  reset; export STUB_FAIL_LABEL=결함
  check "(예외) 라벨 하나가 실패해도 나머지는 만들고 못 한 것 · 다시 실행 명령 · 종료 2" 2 "다시 실행: bash scripts/init.sh project --yes" "LEAKEDTOKEN" -- run project --yes
  unset STUB_FAIL_LABEL
  grep -qF "못 함: 라벨 결함" <<< "$OUT" && [ "$(grep -c '^LABEL ' "$S/log")" = 6 ] && grep -q '^ICREATE ' "$S/log" && grep -q '^BOARD' "$S/log" && ok "(예외) 실패 1 · 나머지(라벨 6 · 보드 · 개선 기록)는 만듦 · 오류 글의 토큰 모양은 가림" || bad "(예외) 중간 실패 처리 이상" "$OUT"
}

# ---- pc: local.env 에 USE_* 줄만 ----
t_init_pc() {
  echo "[init] init.sh pc — 정할 것 · local.env 쓰기"
  local d="$W/initpc"; mkrepo initpc || { bad "시험 레포 준비 실패"; return; }
  local R="$d/work" W2="$d/ax-wt" LE="$d/ax-wt/local.env"
  # 점검(pc-check)은 가짜로 바꾼다 — 점검 자체는 pccheck 묶음 · 여기서는 init.sh 가 그 결과를 그대로 보이고 종료 코드를 정하는지만
  cat > "$R/scripts/pc-check.sh" <<'FAKE'
#!/usr/bin/env bash
[ "${1:-}" != --decide ] || { echo 미정; exit 0; }
echo "없음: 가짜 항목"
[ -z "${FAKE_UNDECIDED:-}" ] || echo "정할 것: $FAKE_UNDECIDED"
exit "${FAKE_RC:-0}"
FAKE
  run() { ( cd "$R" && env WORKTREE_DIR="${WT:-$W2}" _AX_GITBASH_INNER=1 bash scripts/init.sh pc "$@" ); }
  FAKE_UNDECIDED="BOARD WIKI" FAKE_RC=1 check "(정상) 미정이 있으면 pc-check 결과를 그대로 보이고 「정할 것: BOARD WIKI」 · 종료 4" 4 "정할 것: BOARD WIKI" "" -- run
  grep -qF "없음: 가짜 항목" <<< "$OUT" && ok "(정상) pc-check 출력을 다시 쓰지 않고 그대로" || bad "(정상) pc-check 출력 이상" "$OUT"
  FAKE_RC=1 check "(정상) 정할 것이 없으면 「정할 것 없음」 · pc-check 의 종료 코드 그대로(1)" 1 "정할 것 없음" "" -- run
  mkdir -p "$W2"
  printf 'HOOK_CONFIG_FILE=C:/x/hook.json\r\nUSE_BOARD=1\r\n# 메모\nFOO=bar' > "$LE"; cp "$LE" "$d/before"
  check "(정상) --use … 는 --yes 없으면 전 · 후만 보이고 종료 4 · 파일은 그대로" 4 "전: USE_BOARD=1" "" -- run --use BOARD=0 --use RELEASE=1
  cmp -s "$LE" "$d/before" && ok "(정상) 미리보기 — local.env 그대로" || bad "(정상) 미리보기인데 파일이 바뀜"
  check "(정상) --use BOARD=0 --use RELEASE=1 --yes — 종료 0" 0 "local.env 에 썼습니다" "" -- run --use BOARD=0 --use RELEASE=1 --yes
  printf 'HOOK_CONFIG_FILE=C:/x/hook.json\r\nUSE_BOARD=0\r\n# 메모\nFOO=bar\nUSE_RELEASE=1\n' > "$d/want"
  cmp -s "$LE" "$d/want" && ok "(정상) 그 줄만 바뀌고 다른 줄(CRLF 포함)은 글자 하나 안 바뀜 · 없던 줄은 끝에 더함" || bad "(정상) local.env 결과 이상" "$(od -c "$LE" | head -8)"
  printf 'A=1\nUSE_WIKI=1' > "$LE"
  check "(정상) 끝에 줄바꿈이 없는 파일의 줄을 바꿔도 끝 모양은 그대로" 0 "후: USE_WIKI=0" "" -- run --use WIKI=0 --yes
  [ "$(cat "$LE")" = "$(printf 'A=1\nUSE_WIKI=0')" ] && [ -z "$(tail -c1 "$LE" | tr -d 'x0-9A-Z_=a-z')" ] && ok "(정상) 끝 줄바꿈 없음 유지" || bad "(정상) 끝 모양 이상" "$(od -c "$LE" | head -4)"
  rm -f "$LE"
  check "(정상) 파일이 없으면 만든다" 0 "(새로 만듦)" "" -- run --use TOOLS=0 --yes
  [ "$(cat "$LE")" = "USE_TOOLS=0" ] && ok "(정상) 새 local.env = USE_TOOLS=0 한 줄" || bad "(정상) 새 파일 이상" "$(cat "$LE")"
  cp "$LE" "$d/before"
  check "(예외) 모르는 묶음 이름은 아무것도 쓰지 않고 멈춤 · 종료 1" 1 "모르는 묶음 이름" "" -- run --use FOO=1 --yes
  check "(예외) 0 · 1 이 아닌 값은 멈춤 · 종료 1" 1 "0(안 씀) · 1(씀)" "" -- run --use WIKI=2 --yes
  check "(예외) 같은 묶음을 다른 값으로 두 번 적으면 멈춤 · 종료 1" 1 "두 번 적혔습니다" "" -- run --use WIKI=0 --use WIKI=1 --yes
  WT="$d/nodir/sub/ax-wt" check "(예외) 작업 폴더 자리의 상위 폴더가 없으면 아무것도 쓰지 않고 멈춤 · 종료 1" 1 "상위 폴더가 없음" "" -- run --use WIKI=0 --yes
  cmp -s "$LE" "$d/before" && [ ! -e "$d/nodir" ] && ok "(예외) 입력 오류 · 자리 없음 — 아무것도 쓰지 않음" || bad "(예외) 멈췄는데 파일이 바뀜"
}

bundle_init() { t_init; t_init_pc; }
