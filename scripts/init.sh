#!/usr/bin/env bash
# 새 레포 차리기 (#815) — 이 워크플로를 새 프로젝트에 옮겨 붙일 때 라벨 · 진척 보드를 손으로 만들던 것을 명령으로 옮겼다.
#   bash scripts/init.sh project [--board <번호>] [--yes]   프로젝트를 처음 차릴 때 한 번 (릴리스 담당 · maintain)
#        라벨 · 브랜치(보기만) · 진척 보드(날짜 칸 · 보기) · 개선 기록 에픽을 본다 — 만들 것은 init.list. --yes 없으면 미리보기(종료 4 · 만들 것이 없으면 0)
#        없는 것만 만들고 있는 것은 고치거나 지우지 않는다(이름이 같은데 색 · 설명 · 필터가 다르면 「다름 — 그대로 둠」). 브랜치는 만들지 않고 안내만(지침 1장 3).
#        연결된 보드가 둘 이상이면 고르지 않고 멈춘다 — --board <번호> 로 고른다.
#   bash scripts/init.sh pc [--use <RELEASE|BOARD|WIKI|TOOLS>=<0|1> …] [--yes]   사람마다 자기 PC 에서 한 번
#        인자 없이: pc-check.sh 결과를 그대로 보이고 「정할 것」이 있으면 종료 4. --use … --yes: <작업 폴더 자리>/local.env 에 그 USE_* 줄만 더하거나 바꾼다(전 · 후 한 줄씩).
#        스크립트는 사람에게 묻지 않는다(묻는 것은 AI 가 AGENTS 11 대로 창 또는 글로). 설치 · 로그인 · 범위 더하기 · 역할 요청 · 훅 설치 · 도구 설정 연결은 pc-check 안내대로 사람이 한다.
# 종료 코드(issues.sh 와 같음): 0 성공 · 모두 있음 · 1 사용법 · 입력 오류 · 준비 안 됨(사람이 할 일 한 줄) · 2 GitHub 연결 · 조회 · 만들기 실패 · 3 권한 없음 · 4 확인 필요(미리보기만 함)
# 종류: PC 차리기
set -uo pipefail
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요" >&2; exit 2
fi
die() { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; }
HERE="$(cd "$(dirname "$0")" && pwd)"
LIST="$HERE/init.list"

CMD="${1:-}"; [ $# -gt 0 ] && shift
case "$CMD" in
  "") usage; exit 1 ;;
  -h|--help) usage; exit 0 ;;
  project|pc) ;;
  *) die "알 수 없는 명령: $CMD (project · pc — -h)" ;;
esac
YES=0 BOARDN="" USES=()
while [ $# -gt 0 ]; do
  case "$1" in
    --yes) YES=1; shift ;;
    --board) [ "$CMD" = project ] && [ $# -ge 2 ] && [[ "$2" =~ ^[0-9]+$ ]] || die "--board <번호> 는 project 에만 · 번호(숫자)를 적으세요"; BOARDN="$2"; shift 2 ;;
    --use) [ "$CMD" = pc ] && [ $# -ge 2 ] || die "--use <이름>=<0|1> 은 pc 에만 · 값을 적으세요"; USES+=("$2"); shift 2 ;;
    *) die "알 수 없는 인자: $1 (-h)" ;;
  esac
done
git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
TMP="$(mktemp -d)" || die "임시 폴더를 만들 수 없습니다" 2
trap 'rm -rf "$TMP"' EXIT
say() { printf '%s\n' "$*"; }
# 오류 글에 토큰 모양이 섞여도 출력하지 않는다(지침 1장 8)
redact() { sed -E 's/(gh[a-z]_|github_pat_)[A-Za-z0-9_]+/***/g; s/([Tt]oken[^:]*:).*/\1 ***/'; }
errline() { grep -vE '^hint:' "$1" 2>/dev/null | head -1 | redact | cut -c1-160; }
# init.list 줄 → 탭으로 나눈 칸 (종류 뒤 최대 3칸)
lst() { [ -f "$LIST" ] || die "init.list 가 없습니다: $LIST"; awk -F' :: ' -v k="$1" '{ sub(/\r$/, "") } $1 == k { for (i = 2; i <= 4; i++) { v = (i <= NF ? $i : ""); gsub(/^[ \t]+|[ \t]+$/, "", v); printf "%s%s", v, (i < 4 ? "\t" : "\n") } }' "$LIST"; }

# ======================================================================== pc
cmd_pc() {
  local MAIN COMMON BASE out rc und n u name val i
  COMMON="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || die "git 레포 안에서 실행하세요"
  MAIN="$(cd "$(dirname "$COMMON")" && pwd)"
  if [ "${#USES[@]}" = 0 ]; then
    out="$(bash "$HERE/pc-check.sh" 2>&1)"; rc=$?
    printf '%s\n' "$out"
    [ "$rc" -le 1 ] || exit 2
    und="$(printf '%s\n' "$out" | sed -n 's/^정할 것: *//p' | tail -1)"
    if [ -n "$und" ]; then
      say "정할 것이 있음(위 「정할 것: …」) — 정해서 알려 주면: bash scripts/init.sh pc --use <이름>=<0|1> … --yes"
      [ "$rc" = 0 ] || say "(pc-check 는 빠진 것이 있음 — 종료 1 · 위 안내대로 사람이 한다)"
      exit 4
    fi
    say "정할 것 없음"; exit "$rc"
  fi
  # 입력 검사 — 하나라도 틀리면 아무것도 쓰지 않는다
  local names=() vals=()
  for u in "${USES[@]}"; do
    name="${u%%=*}"; val="${u#*=}"
    [ "$name" != "$u" ] || die "--use 는 <이름>=<0|1> 형식: $u"
    case "$name" in RELEASE|BOARD|WIKI|TOOLS) ;; *) die "모르는 묶음 이름: $name (RELEASE · BOARD · WIKI · TOOLS)" ;; esac
    case "$val" in 0|1) ;; *) die "값은 0(안 씀) · 1(씀) 만: $u" ;; esac
    for ((i = 0; i < ${#names[@]}; i++)); do
      if [ "${names[$i]}" = "$name" ]; then [ "${vals[$i]}" = "$val" ] || die "$name 이(가) 서로 다른 값으로 두 번 적혔습니다"; continue 2; fi
    done
    names+=("$name"); vals+=("$val")
  done
  # shellcheck disable=SC1091
  . "$HERE/gh-lib.sh" >/dev/null 2>&1 || true
  type gh_wt_base >/dev/null 2>&1 || die "gh-lib.sh 를 읽지 못했습니다" 2
  BASE="$(gh_wt_base "$MAIN" 2>&1)" || die "작업 폴더 자리를 정할 수 없음 — 아무것도 쓰지 않음: ${BASE#ERROR: }"
  [ -n "$BASE" ] || die "작업 폴더 자리를 정할 수 없음 — 아무것도 쓰지 않음"
  [ -d "$BASE" ] || [ -d "$(dirname "$BASE")" ] || die "작업 폴더 자리($BASE)의 상위 폴더가 없음 — 아무것도 쓰지 않음. git config ax.worktreeDir <자리>"
  local f="$BASE/local.env" lines=() endnl=1 appended=0 k j l s
  [ ! -f "$f" ] || mapfile -t lines < "$f"
  [ ! -s "$f" ] || [ -z "$(tail -c1 "$f")" ] || endnl=0
  say "[local.env 에 쓸 것] $f$([ -f "$f" ] || echo ' (새로 만듦)')"
  for ((k = 0; k < ${#names[@]}; k++)); do
    name="${names[$k]}"; val="${vals[$k]}"; j=0
    for ((i = 0; i < ${#lines[@]}; i++)); do
      l="${lines[$i]}"; s="${l%$'\r'}"
      case "$s" in "USE_$name="*)
        say "  전: $s"; say "  후: USE_$name=$val"
        lines[$i]="USE_$name=$val${l:${#s}}"; j=1 ;;
      esac
    done
    if [ "$j" = 0 ]; then say "  전: (USE_$name 줄 없음)"; say "  후: USE_$name=$val"; lines+=("USE_$name=$val"); appended=1; fi
  done
  if [ "$YES" = 0 ]; then say "확인 뒤 같은 명령에 --yes 를 붙여 실행(다른 줄은 바뀌지 않음)"; exit 4; fi
  local o=""; for l in "${lines[@]}"; do o+="$l"$'\n'; done
  { [ "$endnl" = 1 ] || [ "$appended" = 1 ]; } || o="${o%$'\n'}"
  [ -d "$BASE" ] || mkdir -p "$BASE" || die "작업 폴더 자리를 만들 수 없습니다: $BASE" 2
  printf '%s' "$o" > "$TMP/local.env" && cat "$TMP/local.env" > "$f" || die "local.env 를 쓰지 못했습니다: $f" 2
  say "local.env 에 썼습니다 — 다른 줄은 그대로"
  und=""; for n in RELEASE BOARD WIKI TOOLS; do [ "$(bash "$HERE/pc-check.sh" --decide "$n" 2>/dev/null)" = 미정 ] && und="$und $n"; done
  [ -z "$und" ] && say "정할 것 없음" || say "정할 것:$und"
  exit 0
}

# ===================================================================== project
cmd_project() {
  local url host R OWNER p
  # ---- 준비 점검 — 하나라도 안 되면 아무것도 만들지 않고 사람이 할 일 한 줄 ----
  url="$(git remote get-url origin 2>/dev/null)" || die "origin 주소가 없습니다 — 사람이 할 일: 저장소를 만들고 git remote add origin <주소>"
  host="${url#*://}"; host="${host#*@}"; host="${host%%[:/]*}"; host="$(printf '%s' "$host" | tr 'A-Z' 'a-z')"
  case "$host" in
    github.com) ;;
    *gitlab*) die "GitLab($host) — 아직 만들지 않음. 준비할 것: glab CLI 설치 · glab auth login · 토큰 범위(api) — 사람이 하고, 만들기는 따로 이슈로 한다" ;;
    *) die "어느 서비스인지 알 수 없음($host) — 멈춤. 지금은 github.com 만 지원" ;;
  esac
  git rev-parse --verify -q HEAD >/dev/null 2>&1 || die "커밋이 있는 레포가 아닙니다 — 사람이 할 일: 첫 커밋을 만들고 prod 브랜치로 push"
  if ! command -v gh >/dev/null 2>&1 && [ "${GH_LIB_TEST:-0}" != 1 ] && [ ! -x "/c/Program Files/GitHub CLI/gh.exe" ]; then
    die "gh(GitHub CLI) 가 없습니다 — 사람이 할 일: 설치 후 gh auth login"
  fi
  # shellcheck disable=SC1091
  . "$HERE/gh-lib.sh" || die "gh 준비 실패 — 사람이 할 일: gh 설치 후 gh auth login"
  gh_auth_check >/dev/null 2>&1 || die "GitHub 로그인이 안 돼 있습니다 — 사람이 할 일: gh auth login"
  R="$(gh_repo)" || die "origin 주소에서 레포 이름을 읽지 못했습니다: $url"
  OWNER="${R%%/*}"
  p="$(gh_perm 2>"$TMP/err")" || die "레포 권한을 읽지 못했습니다($(errline "$TMP/err"))" 2
  case "$p" in maintain|admin) ;; *) die "maintain 권한이 필요합니다(지금 계정: $p) — 릴리스 담당 계정으로 실행" 3 ;; esac

  local HAVE=0 NEW=0 DIFF=0 FAILN=0 MADE=0 BSTOP=0 NEEDHUMAN=0 FAILS=() NOTE=""
  [ "$YES" = 1 ] && say "[init project] $R — 없는 것만 만듭니다" || say "[init project] $R — 미리보기(만들지 않음)"
  have() { HAVE=$((HAVE + 1)); say "  있음: $1"; }
  differ() { DIFF=$((DIFF + 1)); say "  다름 — 그대로 둠: $1"; }
  failed() { FAILN=$((FAILN + 1)); FAILS+=("$1"); say "  못 함: $1"; }
  create() {   # create <설명> <명령…> — 미리보기면 만들 것만 보임 · 실패해도 멈추지 않고 못 한 것에 적음
    local d="$1"; shift
    if [ "$YES" = 0 ]; then NEW=$((NEW + 1)); say "  만들 것: $d"; return 0; fi
    if "$@" >"$TMP/out" 2>"$TMP/err"; then MADE=$((MADE + 1)); say "  만듦: $d"; return 0; fi
    failed "$d — $(errline "$TMP/err")"; return 1
  }

  # ---- 라벨 ----
  say "[라벨]"
  local cur n c d rest cc cd line
  if "$GH" label list --limit 200 --json name,color,description --jq '.[] | [.name, .color, (.description // "")] | @tsv' >"$TMP/labels" 2>"$TMP/err"; then
    while IFS=$'\t' read -r n c d; do
      line="$(awk -F'\t' -v n="$n" '$1 == n { print; exit }' "$TMP/labels")"
      if [ -z "$line" ]; then create "라벨 $n" "$GH" label create "$n" --color "$c" --description "$d"; continue; fi
      IFS=$'\t' read -r _ cc cd <<< "$line"; cc="$(printf '%s' "$cc" | tr -d '\r' | tr 'A-Z' 'a-z')"; cd="$(printf '%s' "$cd" | tr -d '\r')"
      if [ "$cc" = "$(printf '%s' "$c" | tr 'A-Z' 'a-z')" ] && [ "$cd" = "$d" ]; then have "라벨 $n"; else differ "라벨 $n (색 $cc · 설명 「$cd」 ↔ 목록 색 $c · 설명 「$d」)"; fi
    done < <(lst label)
  else failed "라벨 목록을 읽지 못함 — $(errline "$TMP/err")"; fi

  # ---- 브랜치 (보기만) ----
  say "[브랜치 — 보기만 합니다]"
  local def want brs missing=0
  want="$(lst branch | head -1 | cut -f1)"
  if def="$("$GH" api "repos/$R" --jq .default_branch 2>"$TMP/err")" && brs="$("$GH" api "repos/$R/branches?per_page=100" --paginate --jq '.[].name' 2>"$TMP/err")"; then
    while IFS=$'\t' read -r n _; do
      [ -n "$n" ] || continue
      if grep -qxF -- "$n" <<< "$brs"; then have "브랜치 $n"; else say "  없음: 브랜치 $n"; missing=1; fi
    done < <(lst branch)
    if [ "$def" = "$want" ]; then have "기본 브랜치 $want"; else say "  다름: 기본 브랜치가 $want 가 아님(지금 $def)"; missing=1; fi
    [ "$missing" = 0 ] || { say "  사람이 할 일(화면에서): $want 를 기본 브랜치로 · $want 에서 qa · dev 만들기 — 도구는 브랜치를 만들지 않음(지침 1장 3)"; NEEDHUMAN=1; }
  else failed "브랜치를 읽지 못함 — $(errline "$TMP/err")"; fi

  # ---- 진척 보드 ----
  say "[진척 보드]"
  local dec; dec="$(bash "$HERE/pc-check.sh" --decide BOARD 2>/dev/null)"
  local PID="" PNUM="" PURL="" POWN="" POWNT="" REPOID="" OWNID="" ROWN="" ROWNT="" nb=0 ids=() nums=() urls=() owns=() ownts=() bscope=1 PLANBOARD=0 NEWBOARD=0
  if [ "$dec" = "안 씀" ]; then
    say "  건너뜀: 보드는 「안 씀」으로 정해져 있음(local.env USE_BOARD 또는 init.list)"
  else
    if gh_board_linked >"$TMP/boards.t" 2>"$TMP/err"; then   # 보드 찾기는 gh-lib.sh 의 함수 — epic.sh · issues.sh 와 같이 씀
      IFS=$'\t' read -r _ REPOID OWNID ROWN ROWNT < <(grep '^R' "$TMP/boards.t" | head -1)
      while IFS=$'\t' read -r _ i nm u ol ot; do ids+=("$i"); nums+=("$nm"); urls+=("$u"); owns+=("$ol"); ownts+=("$ot"); nb=$((nb + 1)); done < <(grep '^P' "$TMP/boards.t")
      if [ -n "$BOARDN" ]; then
        local hit=-1 k; for ((k = 0; k < nb; k++)); do [ "${nums[$k]}" = "$BOARDN" ] && hit=$k; done
        if [ "$hit" -lt 0 ]; then say "  멈춤: --board $BOARDN 은 이 레포에 연결된 보드가 아님(연결된 것: ${nums[*]:-없음})"; BSTOP=1
        else PID="${ids[$hit]}"; PNUM="${nums[$hit]}"; PURL="${urls[$hit]}"; POWN="${owns[$hit]}"; POWNT="${ownts[$hit]}"; fi
      elif [ "$nb" = 1 ]; then PID="${ids[0]}"; PNUM="${nums[0]}"; PURL="${urls[0]}"; POWN="${owns[0]}"; POWNT="${ownts[0]}"
      elif [ "$nb" -gt 1 ]; then say "  멈춤: 연결된 보드가 둘 이상(번호 ${nums[*]}) — 고르지 않음. --board <번호> 로 고르세요"; BSTOP=1
      fi
      if [ "$nb" = 0 ] && [ -z "$BOARDN" ]; then
        if [ "$YES" = 0 ]; then NEW=$((NEW + 1)); PLANBOARD=1; POWN="$ROWN"; POWNT="$ROWNT"; say "  만들 것: 보드 「진척 보드」(레포에 연결)"
        elif "$GH" api graphql -f o="$OWNID" -f t="진척 보드" -f r="$REPOID" -f query='mutation($o:ID!,$t:String!,$r:ID!){createProjectV2(input:{ownerId:$o,title:$t,repositoryId:$r}){projectV2{id number url}}}' \
            --jq '.data.createProjectV2.projectV2 | [.id, (.number | tostring), .url] | @tsv' >"$TMP/out" 2>"$TMP/err"; then
          IFS=$'\t' read -r PID PNUM PURL < <(tr -d '\r' < "$TMP/out"); POWN="$ROWN"; POWNT="$ROWNT"; NEWBOARD=1; MADE=$((MADE + 1)); say "  만듦: 보드 「진척 보드」(레포에 연결) $PURL"
        else failed "보드 만들기 — $(errline "$TMP/err")"; fi
      fi
    elif grep -qiE 'scope|INSUFFICIENT|FORBIDDEN|403|resource not accessible|permission' "$TMP/err"; then
      say "  건너뜀: 보드 권한(토큰 범위 project)이 없음 — 사람이 할 일: gh auth refresh -s project (안 쓰기로 했다면 pc 의 --use BOARD=0)"; bscope=0
    else failed "보드를 읽지 못함 — $(errline "$TMP/err")"; fi
  fi
  if [ "$dec" != "안 씀" ] && [ "$bscope" = 1 ] && [ "$BSTOP" = 0 ] && { [ -n "$PID" ] || [ "$PLANBOARD" = 1 ]; }; then
    # 칸 · 보기 — 보드가 아직 없을 때(미리보기)는 모두 없는 것으로 본다
    : > "$TMP/pf"
    if [ -n "$PID" ]; then
      if "$GH" api graphql -f id="$PID" -f query='query($id:ID!){node(id:$id){... on ProjectV2{fields(first:60){nodes{... on ProjectV2FieldCommon{name dataType}}} views(first:50){nodes{id name layout filter}}}}}' \
          --jq '.data.node | (.fields.nodes[] | "F\t\(.name)\t\(.dataType)"), (.views.nodes[] | "V\t\(.name)\t\(.layout)\t\(.filter // "")\t\(.id)")' >"$TMP/pf" 2>"$TMP/err"; then tr -d '\r' < "$TMP/pf" > "$TMP/pf.t"; mv "$TMP/pf.t" "$TMP/pf"
      else failed "보드 칸 · 보기를 읽지 못함 — $(errline "$TMP/err")"; PID=""; fi
    fi
    if [ -n "$PID" ] || [ "$YES" = 0 ]; then
      local ft ex et ow
      while IFS=$'\t' read -r n ft _; do
        ex="$(awk -F'\t' -v n="$n" '$1 == "F" && $2 == n { print $3; exit }' "$TMP/pf")"
        if [ -z "$ex" ]; then
          [ "$ft" = DATE ] || { failed "칸 $n — init.list 의 칸 종류는 DATE 만 지원($ft)"; continue; }
          create "칸 $n (날짜)" "$GH" api graphql -f p="$PID" -f n="$n" -f query='mutation($p:ID!,$n:String!){createProjectV2Field(input:{projectId:$p,dataType:DATE,name:$n}){projectV2Field{... on ProjectV2Field{id}}}}'
        elif [ "$ex" = "$ft" ]; then have "칸 $n"; else differ "칸 $n (종류 $ex ↔ 목록 $ft)"; fi
      done < <(lst field)
      ow=users; [ "$POWNT" = Organization ] && ow=orgs
      local vl vf lay fcur lcur
      while IFS=$'\t' read -r n vl vf; do
        case "$vl" in table) lay=TABLE_LAYOUT ;; board) lay=BOARD_LAYOUT ;; roadmap) lay=ROADMAP_LAYOUT ;; *) failed "보기 $n — init.list 의 모양은 table · board · roadmap 만($vl)"; continue ;; esac
        line="$(awk -F'\t' -v n="$n" '$1 == "V" && $2 == n { print; exit }' "$TMP/pf")"
        if [ -z "$line" ]; then
          if [ -n "$vf" ]; then create "보기 $n ($vl · $vf)" "$GH" api -X POST "$ow/${POWN}/projectsV2/${PNUM}/views" -f name="$n" -f layout="$vl" -f filter="$vf"
          else create "보기 $n ($vl)" "$GH" api -X POST "$ow/${POWN}/projectsV2/${PNUM}/views" -f name="$n" -f layout="$vl"; fi
        else
          lcur="$(printf '%s' "$line" | cut -f3)"; fcur="$(printf '%s' "$line" | cut -f4)"
          if [ "$lcur" = "$lay" ] && [ "$fcur" = "$vf" ]; then have "보기 $n"; else differ "보기 $n (모양 $lcur · 필터 「$fcur」 ↔ 목록 $lay · 「$vf」)"; fi
        fi
      done < <(lst view)
      # 방금 새로 만든 보드의 기본 보기 「View 1」 — GitHub 가 자동으로 만든 것이라 지운다(있던 보드 · 다른 이름의 보기는 손대지 않음)
      if [ "$NEWBOARD" = 1 ] && [ "$YES" = 1 ] && ! grep -qxF "View 1" <<< "$(lst view | cut -f1)"; then
        local dv; dv="$(awk -F'\t' '$1 == "V" && $2 == "View 1" { print $5; exit }' "$TMP/pf")"
        if [ -z "$dv" ]; then :
        elif "$GH" api graphql -f v="$dv" -f query='mutation($v:ID!){deleteProjectV2View(input:{viewId:$v}){projectV2View{id}}}' >"$TMP/out" 2>"$TMP/err"; then say "  지움: 새 보드의 기본 보기 「View 1」"
        else say "  화면에서 지우기: 새 보드의 기본 보기 「View 1」을 지우지 못함($(errline "$TMP/err")) — 보드 화면에서 직접 지우세요"; fi
      fi
    fi
    [ "$POWNT" != User ] || say "  참고: 보드 소유가 개인 계정($POWN) — 팀원은 보지 못할 수 있음"
  fi

  # ---- 개선 기록 에픽 ----
  say "[개선 기록]"
  local recs
  if recs="$("$GH" issue list --label 개선기록 --state open --limit 100 --json number --jq '.[].number' 2>"$TMP/err")"; then
    recs="$(printf '%s\n' "$recs" | tr -d '\r' | sed '/^$/d')"
    case "$(printf '%s' "$recs" | grep -c .)" in
      0)
        if [ "$YES" = 0 ]; then NEW=$((NEW + 1)); say "  만들 것: 에픽 「워크플로 개선 기록」(종류: 계속 가는 묶음 · 라벨 에픽 + 개선기록)"
        else make_record; fi ;;
      1) have "개선 기록 #$(printf '%s' "$recs") (에픽이 아니어도 그대로 둠)" ;;
      *) say "  둘 이상 — 그대로 둠: #$(printf '%s' "$recs" | paste -sd' ' | sed 's/ / #/g')" ;;
    esac
  else failed "개선 기록 이슈를 읽지 못함 — $(errline "$TMP/err")"; fi

  # ---- 끝 ----
  say "[요약] 있음 $HAVE · $([ "$YES" = 1 ] && echo "만듦 $MADE" || echo "만들 것 $NEW") · 다름(그대로 둠) $DIFF · 못 한 것 $FAILN"
  if [ "$FAILN" -gt 0 ]; then
    say "못 한 것:"; for p in "${FAILS[@]}"; do say "  - $p"; done
    say "다시 실행: bash scripts/init.sh project --yes${BOARDN:+ --board $BOARDN}   $([ "${RECORD_NOLABEL:-0}" = 1 ] && echo "(이미 만든 것은 건너뜁니다 — 단 개선 기록 에픽은 위 「사람이 할 일」로 라벨 개선기록 을 먼저 붙여야 합니다 · 안 붙이고 다시 실행하면 하나 더 생김)" || echo "(이미 만든 것은 건너뜁니다)")"
  fi
  if [ "$YES" = 1 ] && [ "$MADE" -gt 0 ]; then
    say "[화면에서 할 일] 보드 주소: ${PURL:-(보드 없음)}"
    if [ -n "$PURL" ]; then
      say "  - 보기: 「대시보드 · 배포별」은 Milestone 으로 묶기 · 「로드맵」은 Parent issue 로 묶기 · 「요건별」은 하위 이슈 보이기(계층) · 정렬 · 탭 순서"
      say "  - 「로드맵」 날짜 칸: 시작일 · 종료일 고르기"
      say "  - 차트(필요하면) · 새 이슈가 보드에 저절로 들어오게 하는 자동 올리기(보드 설정)"
    fi
  fi
  if [ "$FAILN" -gt 0 ]; then exit 2; fi
  if [ "$BSTOP" = 1 ]; then exit 1; fi
  if [ "$YES" = 0 ] && [ "$NEW" -gt 0 ]; then say "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  if [ "$NEW" = 0 ] && [ "$DIFF" = 0 ] && [ "$NEEDHUMAN" = 0 ] && [ "$MADE" = 0 ]; then say "모두 있음"; fi
  exit 0
}

# 개선 기록 에픽 만들기 — epic.sh new(틀 검사 포함) → 라벨 개선기록 더하기. 이슈는 만들어졌는데 라벨이 실패하면 다시 실행하면 둘이 되므로 그 안내를 따로 둔다.
make_record() {
  cat > "$TMP/record.md" <<'EOF'
종류: 계속 가는 묶음

## 개요
워크플로를 쓰면서 겪는 불편 · 실수 · 빠진 규칙을 한곳에 댓글로 한 건씩 쌓는 기록이다. 누구든 하나를 발견하면 여기에 한 건 남기고, 모인 것을 나중에 개선 이슈로 만든다. 끝이 없는 묶음이라 닫지 않는다.

## 배경
불편이 대화에만 남으면 사라진다. 한곳에 쌓아 두면 같은 불편이 몇 번 나왔는지 보이고 고칠 차례를 정하기 쉽다.

## 동작 방식
1. 작업 중 불편 · 실수 · 빠진 규칙을 보면 이 이슈에 댓글 한 건으로 남긴다(새 이슈나 라벨을 만들지 않는다).
2. 모인 기록을 사람이 검토해 개선 이슈로 올린다.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|

## 끝난 일

| 기능 | 어디서 보이나 | 이슈 | 운영 반영 |
|---|---|---|---|

## 주요 결정

| 날짜 | 결정 | 이유 |
|---|---|---|

## 경과

## 어떻게 만들었나
`init.sh project` 가 새 레포를 차릴 때 만든다(라벨 에픽 + 개선기록).

## 완료 조건
- [ ] 이 묶음은 계속 가므로 닫지 않는다
EOF
  local out num
  if ! out="$(bash "$HERE/epic.sh" new --title "워크플로 개선 기록" --body-file "$TMP/record.md" --yes 2>"$TMP/err")"; then
    failed "개선 기록 에픽 만들기 — $(errline "$TMP/err")"; return 1
  fi
  printf '%s\n' "$out" | grep '^보드' | sed 's/^/  /'
  num="$(printf '%s\n' "$out" | sed -n 's/.*\/issues\/\([0-9][0-9]*\).*/\1/p' | tail -1)"
  RECORD_NOLABEL=1   # 이 아래에서 실패하면 에픽은 있고 라벨만 없다 — 같은 명령을 다시 돌리면 하나 더 생기므로 끝 안내가 달라진다(#913)
  [ -n "$num" ] || { failed "개선 기록 에픽은 만들어졌으나 번호를 읽지 못함 — 사람이 할 일: 그 이슈에 라벨 개선기록 을 붙임(다시 실행하면 하나 더 생김)"; return 1; }
  if "$GH" issue edit "$num" --add-label 개선기록 >/dev/null 2>"$TMP/err"; then MADE=$((MADE + 1)); say "  만듦: 개선 기록 에픽 #$num (라벨 에픽 + 개선기록)"
  else failed "개선 기록 에픽 #$num 은 만들어졌으나 라벨 개선기록 을 못 붙임 — 사람이 할 일: #$num 에 라벨 붙임(다시 실행하면 하나 더 생김) · $(errline "$TMP/err")"; return 1; fi
  RECORD_NOLABEL=0
}

"cmd_$CMD"
