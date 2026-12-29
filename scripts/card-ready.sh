#!/usr/bin/env bash
# 카드 준비 — qa · prod 선택 창 전의 확인과 카드 만들기를 명령 하나로 (#1355 · 지침 3.10-1-1). 원래 레포 폴더에서 돌린다.
# 승인 · 머지 · 질문 창 띄우기는 하지 않는다. 레포의 브랜치 · 원격 · 작업 폴더를 바꾸지 않는다(fetch 만).
#
#   bash scripts/card-ready.sh <이슈 번호> [--build] [--shot] [--add <시험.mjs>] [--rerun]
#   bash scripts/card-ready.sh <이슈 번호> --check    카드를 만든 뒤 이 이슈의 PR HEAD · 그 대상 브랜치 · 쌓은 앞 이슈의 PR 이 달라졌는지
#                                                    (dev · 대상이 아닌 prod 가 움직인 것은 한 줄로 알리기만 — 종료 코드는 그대로)
#
# 하는 일: ① dev 판(origin/dev)을 레포 밖에 꺼내 화면 자동 시험(npm run e2e) — AI 도구 변경이면 안 함
#          ② 대기 중인 qa PR 을 dev 에 들어간 차례로 합쳐 보고 부딪힘 · dev 와 다른 앱 파일을 보임   ③ 카드(review.sh brief <번호> --dialog questions)
#   ② · ③ 은 ① 과 나란히 돌고, 출력은 정한 차례로 나온다. 마지막에 확인마다 됨 · 안 됨 · 안 함 한 줄.
# 옵션: --build  dev 판 빌드(build.sh · 산출물은 버림)    --shot  dev 판을 띄워 화면 그림(npm run app -- --shot)
#       --add    꺼낸 사본의 화면 시험 뒤에 그 파일을 덧붙여 돌림       --rerun  같은 dev 판의 통과 기록이 있어도 다시 돌림
# 화면 시험 통과는 dev 커밋마다 적어 두고 다시 쓴다(실패 · --add 실행은 다시 쓰지 않음).
# 결과: git 공용 폴더의 card-ready/<번호>/ — card.json(질문 창에 그대로) · basis.txt(만든 기준) · 로그 · shots/
#   시작할 때 그 번호의 앞 결과를 지우고, 결과는 임시 폴더에 만들어 끝에 함께 넣는다 — 그 사이 같은 번호의 다른 실행이 시작됐으면 넣지 않는다.
#   꺼낸 사본(임시 폴더)은 끝나면 지운다.
#   화면 라이브러리(node_modules)는 링크하지 않는다 — card-ready/lib/ 에 한 벌(잠금 파일 · package.json · Node 판)을 두고 이름 바꾸기로 옮겨 왔다가 되돌린다.
#   한 벌이 없으면(처음 · 잠금 파일이나 package.json 이 바뀜 · 다른 실행이 쓰는 중 · 임시 폴더가 다른 드라이브) npm ci 로 새로 설치한다.
#   강제로 끊으면(작업 관리자 · kill -9) 임시 폴더(card-ready-*)와 시험이 띄운 것이 남을 수 있다 — 이 명령은 남의 것을 끄지 않는다.
# 종료 코드: 0 안 됨 없음 · 1 안 됨 있음(--check: 달라짐) · 2 쓰는 법 · 준비 오류
# 종류: 일하는 명령
set -uo pipefail
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요" >&2; exit 2
fi
die() { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
usage() { awk 'NR > 1 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "$0"; }

NUM="" BUILD=0 SHOT=0 ADD="" RERUN=0 CHECK=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --build) BUILD=1 ;;
    --shot) SHOT=1 ;;
    --rerun) RERUN=1 ;;
    --check) CHECK=1 ;;
    --add) [ $# -ge 2 ] || die "--add 뒤에 시험 파일을 적으세요"; ADD="$2"; shift ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 쓰는 법)" ;;
    *) [ -z "$NUM" ] || die "이슈 번호는 하나: $1"; NUM="${1#\#}" ;;
  esac
  shift
done
[[ "$NUM" =~ ^[0-9]+$ ]] || die "이슈 번호를 적으세요 (-h 로 쓰는 법)"
[ -z "$ADD" ] || [ -f "$ADD" ] || die "--add 파일이 없습니다: $ADD"

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "git 레포 안에서 실행하세요"
CR="$(git rev-parse --path-format=absolute --git-common-dir)/card-ready" || die "git 공용 폴더를 찾지 못했습니다"
OUT="$CR/$NUM"
unset E2E_ONLY E2E_BACKEND_JAR   # 일부만 돌거나 다른 jar 로 돈 것이 「dev 판 통과」로 적히지 않게
# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"

# 열린 PR 목록 — 「대상 번호 브랜치 SHA」 한 줄씩
list_prs() {
  local t r
  for t in qa prod; do
    r="$(gh_ pr list --base "$t" --state open --limit 100 --json number,headRefName,headRefOid --jq '.[]|[.number,.headRefName,.headRefOid]|@tsv')" || return 1
    [ -z "$r" ] || printf '%s\n' "$r" | tr -d '\r' | sed "s/^/$t	/"
  done
}
# 카드가 기대는 것(#1491) — 이 이슈의 PR HEAD · 그 대상 브랜치 · 그 PR 에 쌓인 앞 이슈의 열린 PR. dev 는 화면 시험 · 합쳐 보기의 기준이라 적어 두되 판정에는 넣지 않는다.
# 다른 이슈의 PR · 대상이 아닌 브랜치가 움직인 것은 카드에 닿지 않는다. 앞 이슈는 PR 커밋 제목(#번호)으로 센다(GitHub 호출을 늘리지 않는다)
basis() {   # basis <PR 목록 파일> — 읽지 못하면 1
  local t n br sha key subj line s d nums=" $NUM " tgts=" " out="" rows=()
  d="$(git rev-parse --verify --quiet origin/dev)" || return 1
  echo "dev $d"
  mapfile -t rows < "$1" || return 1
  for line in ${rows[@]+"${rows[@]}"}; do
    IFS=$'\t' read -r t n br sha <<< "$line"
    [[ "$br" =~ ^(issue|hotfix|conflict)/$NUM- ]] || continue
    git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$n/head" 2>/dev/null
    key="$sha"; case "$br" in conflict/*) key="$sha^1" ;; esac   # 임시 브랜치는 대상을 머지한 것 — 이슈 쪽 부모로
    subj="$(git log --no-merges --format=%s "$key" ^origin/prod 2>/dev/null)" || return 1
    while IFS= read -r s; do [[ "$s" =~ ^#([0-9]+)([^0-9]|$) ]] && nums="$nums${BASH_REMATCH[1]} "; done <<< "$subj"
    [[ "$tgts" == *" $t "* ]] || tgts="$tgts$t "
  done
  for t in $tgts; do s="$(git rev-parse --verify --quiet "origin/$t")" || return 1; echo "$t $s"; done
  # qa 카드의 「prod 충돌 예상」은 prod 에 기댄다 — prod 가 대상이 아니면 알림용으로만 적는다
  [[ "$tgts" == *" prod "* ]] || { s="$(git rev-parse --verify --quiet origin/prod)" || return 1; echo "prod-note $s"; }
  for line in ${rows[@]+"${rows[@]}"}; do
    IFS=$'\t' read -r t n br sha <<< "$line"
    [[ "$br" =~ ^(issue|hotfix|conflict)/([0-9]+)- ]] && [[ "$nums" == *" ${BASH_REMATCH[2]} "* ]] && out="${out}PR #$n → $t $sha"$'\n'
  done
  [ -z "$out" ] || printf '%s' "$out" | sort
}

if [ "$CHECK" = 1 ]; then
  [ -s "$OUT/basis.txt" ] && [ -s "$OUT/card.json" ] || die "#$NUM 의 만들어 둔 카드가 없습니다 — card-ready.sh $NUM"
  gh_auth_check || exit 2
  git fetch --quiet --prune origin || die "git fetch 실패 — 달라졌는지 확인하지 못함"
  TMPF="$(mktemp)" || exit 2; trap 'rm -f "$TMPF" "$TMPF.now"' EXIT
  list_prs > "$TMPF" && basis "$TMPF" > "$TMPF.now" || die "지금 상태를 읽지 못함 — 달라졌는지 확인하지 못함"
  was="$(awk '$1 == "dev" { print $2 }' "$OUT/basis.txt")" now="$(awk '$1 == "dev" { print $2 }' "$TMPF.now")"
  [ "$was" = "$now" ] || echo "참고: dev 가 화면 시험 때의 dev 와 다름 — 그때 ${was:0:8} · 지금 ${now:0:8} (카드 판정에는 넣지 않음)"
  was="$(awk '$1 == "prod-note" { print $2 }' "$OUT/basis.txt")" now="$(awk '$1 == "prod-note" { print $2 }' "$TMPF.now")"
  [ -z "$was" ] || [ -z "$now" ] || [ "$was" = "$now" ] || echo "참고: prod 가 카드 만든 때와 다름 — 그때 ${was:0:8} · 지금 ${now:0:8} (qa 카드의 「prod 충돌 예상」은 다시 보지 않음)"
  if d="$(diff <(grep -vE '^(덧붙인|dev |prod-note )' "$OUT/basis.txt") <(grep -vE '^(dev|prod-note) ' "$TMPF.now"))"; then echo "#$NUM 카드 그대로 — 이 이슈의 PR HEAD · 대상 브랜치 · 앞 이슈 PR 이 만든 때와 같음"; exit 0; fi
  echo "#$NUM 카드 만든 뒤 달라짐 — 다시 만드세요 (< 만든 때 · > 지금)"
  printf '%s\n' "$d" | grep '^[<>]'
  exit 1
fi

# 앞 결과는 먼저 지운다 — 이번에 못 만들면 옛 카드가 새것처럼 남지 않게 (이 번호의 결과 폴더만)
# 내 실행 표 — 끝에 결과를 넣기 전에 그대로인지 본다(다르면 뒤에 시작한 실행이 있음)
RUN="$$-$RANDOM$RANDOM"
mkdir -p "$CR" && echo "$RUN" > "$CR/$NUM.run" || die "결과 폴더를 만들지 못함: $CR"
rm -rf "$OUT" || die "앞 결과를 지우지 못함: $OUT"
gh_auth_check || exit 2

T="" BG=() STAGE=""
DEPS="" KEY=""
# 결과 폴더와 임시 폴더가 같은 드라이브일 때만 옮긴다 — 다르면 mv 가 복사 · 삭제가 되어 반쯤 된 것이 남을 수 있다
same_disk() { local a b; a="$(stat -c %d "$CR" 2>/dev/null)" && b="$(stat -c %d "$T" 2>/dev/null)" && [ "$a" = "$b" ]; }
# 폴더 밖을 가리키는 링크가 없는지 (설치가 만드는 .bin 링크는 안을 가리킨다)
inside_only() {
  local d l r
  d="$(cd "$1" && pwd -P)" || return 1
  while IFS= read -r l; do
    r="$(readlink -f "$l")"; case "$r" in "$d"/*) ;; *) return 1 ;; esac
  done < <(find "$d" -type l)
}
# 쓴 라이브러리를 한 벌로 되돌린다 — 설치가 끝까지 된 것만. 못 하면 임시 폴더와 함께 지워진다
keep_deps() {
  local m="$T/dev/frontend/node_modules" d n=0
  [ "$DEPS" = ok ] && [ -n "$KEY" ] && [ -f "$m/.package-lock.json" ] && same_disk || return 0
  rm -rf "$m/.vite" "$m/.vite-temp"
  mkdir -p "$T/lib" "$CR/lib" && mv -T "$m" "$T/lib/node_modules" 2>/dev/null && echo "$KEY" > "$T/lib/stamp" || return 0
  mv -T "$T/lib" "$CR/lib/$KEY" 2>/dev/null || return 0   # 다른 실행이 먼저 두었으면 내 것은 버린다
  for d in "$CR"/lib/*/; do   # 한 벌만 — 이 명령이 만든 것(stamp)만 임시 폴더로 옮겨 함께 지움
    d="${d%/}"; [ "$d" != "$CR/lib/$KEY" ] && [ -f "$d/stamp" ] || continue
    if inside_only "$d"; then n=$((n + 1)); mv -T "$d" "$T/old$n" 2>/dev/null
    else echo "주의: 밖을 가리키는 링크가 있어 옛 라이브러리를 지우지 않음: $d" >&2; fi
  done
}
cleanup() {
  local p i
  for p in ${BG[@]+"${BG[@]}"}; do kill "$p" 2>/dev/null; done   # 이 명령이 띄운 것만
  wait 2>/dev/null
  [ -n "$T" ] || return 0
  [ -z "$STAGE" ] || rm -rf "$STAGE"
  keep_deps
  for i in 1 2 3 4 5 6 7 8 9 10; do rm -rf "$T" 2>/dev/null; [ -e "$T" ] || return 0; sleep 0.5; done
  return 1
}
trap 'cleanup || echo "주의: 임시 폴더를 지우지 못함 $T" >&2' EXIT
trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
# 강제로 끊긴 앞 실행이 남긴 임시 폴더는 알리기만 한다(지우지 않음) — 도는 중인 것(pid 가 살아 있음)은 알리지 않음
for d in "${TMPDIR:-/tmp}"/card-ready-*/; do
  p="$(cat "$d/pid" 2>/dev/null)" || continue
  kill -0 "$p" 2>/dev/null || echo "주의: 앞 실행이 남긴 임시 폴더 ${d%/} — 확인한 뒤 직접 지운다" >&2
done
T="$(mktemp -d "${TMPDIR:-/tmp}/card-ready-XXXXXX")" || die "임시 폴더를 만들지 못함"
echo $$ > "$T/pid"
W="$T/out"; mkdir "$W" || die "임시 폴더를 만들지 못함"   # 결과는 여기 만들고 끝에 $OUT 으로

git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
DEV="$(git rev-parse --verify --quiet origin/dev)" || die "origin/dev 가 없습니다"
list_prs > "$T/prs" || die "열린 PR 목록을 읽지 못함"
basis "$T/prs" > "$W/basis.txt" || die "기준을 적지 못함"
[ -z "$ADD" ] || echo "덧붙인 시험 있음 — $(basename "$ADD")" >> "$W/basis.txt"
# 대기 PR 의 HEAD 를 여기서 받아 둔다 — 나란히 도는 일이 fetch 를 겹치지 않게
while IFS=$'\t' read -r _ n _ sha; do git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$n/head" 2>/dev/null || true; done < "$T/prs"

# AI 도구 변경인지 — 이슈 브랜치(없으면 핫픽스)가 prod 에서 바꾼 파일로. 판단하지 못하면 앱으로 보고 시험을 돌린다
TOOL=0
IB="$(git for-each-ref --format='%(refname)' "refs/remotes/origin/issue/$NUM-*" "refs/remotes/origin/hotfix/$NUM-*" | head -1)"
[ -z "$IB" ] || { is_tool_only_ref "$IB" origin/prod && TOOL=1; }

# ---- 합쳐 보기 — 대기 중인 qa PR 을 dev 에 들어간 차례로 (객체만 만든다) ----
# dev 의 첫째 부모 이력에서 그 커밋이 처음 든 자리(없으면 맨 뒤) — 조상 관계는 한 번 들면 계속이라 반씩 좁힌다
dev_pos() {   # dev_pos <SHA>   (FP = 첫째 부모 이력 · 오래된 것부터)
  local lo=0 hi=${#FP[@]} m
  while [ "$lo" -lt "$hi" ]; do
    m=$(( (lo + hi) / 2 ))
    if git merge-base --is-ancestor "$1" "${FP[m]}" 2>/dev/null; then hi=$m; else lo=$((m + 1)); fi
  done
  echo "$lo"
}
merge_check() {   # merged.txt 에 내용 · merged.st 에 「상태<TAB>한 줄」
  local c n br sha key in_dev pos tree rc out files f app=() done_n=0 bad=() FP
  awk -F'\t' '$1 == "qa"' "$T/prs" > "$T/qa"
  # 같은 이슈의 충돌 임시 PR 이 있으면 원 PR 대신
  awk -F'\t' '{ n = $3; sub(/^[a-z]+\//, "", n); sub(/-.*/, "", n) } NR == FNR { if ($3 ~ /^conflict\//) c[n] = 1; next } $3 ~ /^conflict\// || !(n in c)' "$T/qa" "$T/qa" > "$T/qa2"
  [ -s "$T/qa2" ] || { printf '안 함\t대기 중인 qa PR 없음\n' > "$W/merged.st"; return; }
  mapfile -t FP < <(git rev-list --first-parent --reverse origin/dev)
  while IFS=$'\t' read -r _ n br sha; do
    key="$sha"
    case "$br" in conflict/*) key="$(git rev-parse --verify --quiet "$sha^1" || echo "$sha")" ;; esac   # 임시 브랜치 자체는 dev 에 없다 — 이슈 쪽 부모로
    pos="$(dev_pos "$key")"
    printf '%s\t%s\t%s\t%s\n' "$pos" "$n" "$br" "$sha"
  done < "$T/qa2" | sort -t$'\t' -k1,1n -k2,2n > "$T/order"
  c="$(git rev-parse origin/qa)"
  while IFS=$'\t' read -r pos n br sha; do
    in_dev=""; [ "$pos" -lt "${#FP[@]}" ] || in_dev=" (dev 에 없음)"
    out="$(git -c core.quotePath=false merge-tree --write-tree --name-only "$c" "$sha" 2>"$T/mt.err")"; rc=$?
    tree="${out%%$'\n'*}"
    if [ "$rc" = 0 ] && c="$(GIT_AUTHOR_NAME=card-ready GIT_AUTHOR_EMAIL=card-ready@localhost GIT_COMMITTER_NAME=card-ready GIT_COMMITTER_EMAIL=card-ready@localhost git commit-tree "$tree" -p "$c" -p "$sha" -m card-ready)"; then
      echo "  합침 PR #$n $br$in_dev"; done_n=$((done_n + 1))
    elif [ "$rc" = 1 ]; then
      files="$(printf '%s\n' "$out" | sed -n '2,/^$/p' | sed '/^$/d' | paste -sd' ' -)"
      echo "  부딪힘 PR #$n $br$in_dev — $files (빼고 이어 감)"; bad+=("#$n: $files")
    else
      echo "  합치지 못함 PR #$n $br — $(head -1 "$T/mt.err")"; bad+=("#$n: git 오류")
    fi
  done < "$T/order" > "$W/merged.txt"
  if ! files="$(git -c core.quotePath=false diff --no-renames --name-only origin/dev "$c")"; then printf '안 됨\tdev 와 견주지 못함\n' > "$W/merged.st"; return; fi
  while IFS= read -r f; do [ -z "$f" ] || tool_only_files <<< "$f" || app+=("$f"); done <<< "$files"
  { echo "  qa + 합친 $done_n 장과 dev 의 다른 앱 파일 ${#app[@]}개"; for f in ${app[@]+"${app[@]}"}; do echo "    $f"; done; } >> "$W/merged.txt"
  if [ "${#bad[@]}" -gt 0 ]; then printf '안 됨\t부딪힘 %s\n' "$(IFS=';'; echo "${bad[*]}")" > "$W/merged.st"
  else printf '됨\t%s장 부딪힘 없음 · dev 와 다른 앱 파일 %s개\n' "$done_n" "${#app[@]}" > "$W/merged.st"; fi
}
merge_check &
BG+=($!)
bash "$HERE/review.sh" brief "$NUM" --dialog questions > "$T/card.raw" 2> "$W/card.log" &
CARD_PID=$!; BG+=($CARD_PID)

# ---- dev 판 화면 시험 · 빌드 · 그림 ----
V="$T/dev"; VSTATE=""
PASSF="$CR/e2e-passed"
# 시험 계정 비밀번호(Pw…)는 화면 · 로그에 남기지 않는다
mask() { sed -u -E 's/Pw[A-Za-z0-9_-]{5,}/Pw***/g'; }
get_dev() {   # dev 판 꺼내기 (한 번) — 0 됨 · 1 못 꺼냄
  [ -z "$VSTATE" ] || { [ "$VSTATE" = ok ]; return; }
  VSTATE=fail
  mkdir -p "$V" && git archive "$DEV" > "$T/dev.tar" && tar -xf "$T/dev.tar" -C "$V" && rm -f "$T/dev.tar" && git -C "$V" init -q || return 1
  VSTATE=ok
}
has_script() { get_dev && grep -qE "\"$1\"[[:space:]]*:" "$V/frontend/package.json" 2>/dev/null; }
get_deps() {   # 화면 라이브러리 — 링크하지 않는다(지울 때 원본이 지워질 길이 없다): 보관한 한 벌을 옮겨 오거나 새로 설치
  [ -z "$DEPS" ] || { [ "$DEPS" = ok ]; return; }
  DEPS=fail
  local t0=$SECONDS lock pkg node m="$V/frontend/node_modules"
  # shellcheck disable=SC1091
  . "$HERE/use-tools.sh" "$ROOT" >/dev/null || return 1
  # 꺼낸 사본에는 tools/ 가 없다 — 이 레포(작업 폴더면 원래 레포 폴더)의 임시 DB 프로그램을 알려 준다
  local td="$ROOT/tools"
  [ -d "$td" ] || td="$(dirname "${CR%/card-ready}")/tools"
  if [ -z "${BOARD_PG_HOME:-}" ] && [ -d "$td/pgsql" ]; then export BOARD_PG_HOME="$td/pgsql"; fi
  lock="$(git rev-parse --verify --quiet "$DEV:frontend/package-lock.json")" && pkg="$(git rev-parse --verify --quiet "$DEV:frontend/package.json")" && node="$(node -v 2>/dev/null)" && [ -n "$node" ] && KEY="$lock-$pkg-$node"
  # 이름 바꾸기 한 번으로 가져온다 — 두 실행이 겹치면 하나만 성공하고 나머지는 설치
  if [ -n "$KEY" ] && same_disk && mv -T "$CR/lib/$KEY" "$T/lib" 2>/dev/null; then
    if [ "$(cat "$T/lib/stamp" 2>/dev/null)" = "$KEY" ] && [ -f "$T/lib/node_modules/.package-lock.json" ] && mv -T "$T/lib/node_modules" "$m" 2>/dev/null; then
      rm -rf "$T/lib"; DEPS=ok; DEPS_MSG="라이브러리 보관분 $((SECONDS - t0))초"; return
    fi
    rm -rf "$T/lib"   # 반쯤 된 것은 쓰지 않는다
  fi
  ( cd "$V/frontend" && npm ci --prefer-offline --no-audit --no-fund ) > "$W/npm.log" 2>&1 || return 1
  DEPS=ok; DEPS_MSG="npm ci $((SECONDS - t0))초"
}
DEPS_MSG=""

E2E_ST="안 함" E2E_MSG="" E2E_MORE=""
e2e_step() {
  local prev t0 rc sec
  [ "$TOOL" = 0 ] || { E2E_MSG="AI 도구 변경 (바뀐 파일이 모두 지침 · scripts)"; return; }
  prev="$(awk -v s="$DEV" '$1 == s { print $2 " " $3 }' "$PASSF" 2>/dev/null | tail -1)"
  if [ -n "$prev" ] && [ -z "$ADD" ] && [ "$RERUN" = 0 ]; then E2E_ST="됨"; E2E_MSG="같은 dev 판을 $prev 에 돌림 (다시: --rerun)"; return; fi
  get_dev || { E2E_ST="안 됨"; E2E_MSG="dev 판을 꺼내지 못함"; return; }
  has_script e2e || { E2E_MSG="없음 — 이 dev 판에 npm run e2e 가 없음"; return; }
  if [ -n "$ADD" ]; then
    { [ -f "$V/frontend/e2e/screens.test.mjs" ] && { echo; cat "$ADD"; } >> "$V/frontend/e2e/screens.test.mjs"; } || { E2E_ST="안 됨"; E2E_MSG="덧붙일 화면 시험 파일이 dev 판에 없음"; return; }
  fi
  get_deps || { E2E_ST="안 됨"; E2E_MSG="화면 라이브러리 설치(npm ci) 실패 — 로그 $OUT/npm.log"; return; }
  t0=$SECONDS
  ( cd "$V/frontend" && npm run e2e ) 2>&1 | mask > "$W/e2e.log"; rc=${PIPESTATUS[0]}
  sec=$((SECONDS - t0))
  # 통과 기록 — 덧붙인 시험이 있는 실행은 남기지도 지우지도 않는다
  if [ -z "$ADD" ]; then
    { awk -v s="$DEV" '$1 != s' "$PASSF" 2>/dev/null | tail -19; [ "$rc" != 0 ] || echo "$DEV $(date '+%Y-%m-%d %H:%M')"; } > "$T/passed" && cp "$T/passed" "$PASSF"
  fi
  if [ "$rc" = 0 ]; then E2E_ST="됨"; E2E_MSG="${sec}초"
  else
    E2E_ST="안 됨"; E2E_MSG="종료 $rc · ${sec}초 · 로그 $OUT/e2e.log"
    # 실패한 시험 이름과 그때의 화면 글(dump 가 붙인 줄) · 없으면 끝 몇 줄
    E2E_MORE="$(grep -E '^[[:space:]]*not ok |\[화면\]' "$W/e2e.log" | cut -c1-300 | head -12)"
    [ -n "$E2E_MORE" ] || E2E_MORE="$(tail -8 "$W/e2e.log" | cut -c1-300)"
  fi
  [ -z "$ADD" ] || E2E_MSG="$E2E_MSG · 덧붙인 시험 있음 — $(basename "$ADD")"
}
e2e_step

# 카드 · 합쳐 보기를 기다린다 (빌드는 git 을 함께 쓰므로 그 뒤에)
wait "$CARD_PID"; CARD_RC=$?
wait; BG=()

BUILD_ST="안 함" BUILD_MSG="옵션 없음 (--build)"
if [ "$BUILD" = 1 ]; then
  t0=$SECONDS
  if OUT_DIR="$T/build" bash "$HERE/build.sh" "$DEV" 2>&1 | mask > "$W/build.log"; then BUILD_ST="됨"; BUILD_MSG="$((SECONDS - t0))초 (산출물은 남기지 않음)"
  else BUILD_ST="안 됨"; BUILD_MSG="로그 $OUT/build.log"; fi
fi

SHOT_ST="안 함" SHOT_MSG="옵션 없음 (--shot)"
shot_step() {
  local t0 rc
  get_dev || { SHOT_ST="안 됨"; SHOT_MSG="dev 판을 꺼내지 못함"; return; }
  has_script app || { SHOT_MSG="없음 — 이 dev 판에 npm run app 이 없음"; return; }
  get_deps || { SHOT_ST="안 됨"; SHOT_MSG="화면 라이브러리 설치(npm ci) 실패 — 로그 $OUT/npm.log"; return; }
  t0=$SECONDS
  ( cd "$V/frontend" && npm run app -- "--shot=$W/shots" ) 2>&1 | mask > "$W/shot.log"; rc=${PIPESTATUS[0]}
  if [ "$rc" = 0 ]; then SHOT_ST="됨"; SHOT_MSG="$((SECONDS - t0))초 · $OUT/shots"
  else SHOT_ST="안 됨"; SHOT_MSG="종료 $rc · 로그 $OUT/shot.log"; fi
}
[ "$SHOT" = 0 ] || shot_step

CARD_ST="안 됨"
NOTES="$(grep -E '주의|읽지 못' "$W/card.log" 2>/dev/null)"
NOTES_LOG="$(cat "$W/card.log" 2>/dev/null)"
if [ "$CARD_RC" = 0 ] && grep -qE '^PR #[0-9]+: 읽지 못함' "$W/card.log"; then CARD_MSG="읽지 못한 PR 이 있음 — 카드를 넣지 않음"
elif [ "$CARD_RC" = 0 ] && grep -q '^{"questions"' "$T/card.raw"; then
  if cp "$T/card.raw" "$W/card.json"; then CARD_ST="됨"; CARD_MSG="$OUT/card.json (질문 창에 그대로)"; else CARD_MSG="카드를 저장하지 못함"; fi
elif [ "$CARD_RC" = 0 ]; then CARD_MSG="카드 없음 — #$NUM 의 열린 qa · prod PR 이 없음"
else CARD_MSG="review.sh 종료 $CARD_RC — $(grep -m1 'ERROR' "$W/card.log" || tail -1 "$W/card.log")"; fi

# 결과를 넣기 전에 읽어 둘 것
IFS=$'\t' read -r MERGE_ST MERGE_MSG < "$W/merged.st" 2>/dev/null || { MERGE_ST="안 됨"; MERGE_MSG="합쳐 보기가 끝나지 않음"; }
MERGED="$(cat "$W/merged.txt" 2>/dev/null)"
MADE="$(awk '{ if ($1 == "PR") printf "PR %s %s %.8s · ", $2, $4, $5; else if ($1 ~ /^(qa|dev|prod|prod-note)$/) printf "%s %.8s · ", $1, $2; else printf "%s · ", $0 }' "$W/basis.txt" | sed 's/ · $//')"
PREVIEW=""
if [ "$CARD_ST" = 됨 ] && command -v node >/dev/null 2>&1; then
  PREVIEW="$(node -e 'for (const l of require("fs").readFileSync(0, "utf8").split("\n")) if (l.startsWith("{")) for (const q of JSON.parse(l).questions) console.log(q.header + "\n" + q.options[0].preview + "\n")' < "$W/card.json")" || PREVIEW=""
fi
# 기준 · 카드 · 로그를 함께 넣는다 — card-ready/ 에 임시 이름으로 다 옮긴 뒤 이름 바꾸기로(다른 드라이브에서 덜 쓰인 것이 남지 않게)
STAGE="$CR/$NUM.new-$RUN"
if ! mv -T "$W" "$STAGE"; then
  CARD_ST="안 됨"; CARD_MSG="결과를 저장하지 못함: $OUT"
elif [ "$(cat "$CR/$NUM.run" 2>/dev/null)" != "$RUN" ]; then
  CARD_ST="안 됨"; CARD_MSG="겹침 — 그 사이 같은 번호의 다른 실행이 시작됨 (이 결과 · 로그는 넣지 않음)"
elif ! { rm -rf "$OUT" && mv -T "$STAGE" "$OUT"; }; then
  CARD_ST="안 됨"; CARD_MSG="결과를 저장하지 못함: $OUT"
fi

CLEAN_ST="됨" CLEAN_MSG="임시 폴더 지움"
cleanup || { CLEAN_ST="안 됨"; CLEAN_MSG="남음: $T"; }
T=""

if [ -n "$MERGED" ]; then echo "== 합쳐 보기 (dev 에 들어간 차례)"; printf '%s\n' "$MERGED"; fi
if [ -n "$PREVIEW" ]; then echo "== 카드 (읽기용)"; printf '%s\n\n' "$PREVIEW"; fi

FAILN=0 OKN=0 SKIPN=0
line() {   # line <이름> <상태> <설명>
  case "$2" in 됨) OKN=$((OKN + 1)) ;; "안 함") SKIPN=$((SKIPN + 1)) ;; *) FAILN=$((FAILN + 1)) ;; esac
  printf '  %s: %s — %s\n' "$1" "$2" "$3"
}
echo "== #$NUM 카드 준비"
line "화면 시험" "$E2E_ST" "$E2E_MSG${DEPS_MSG:+ · $DEPS_MSG}"
[ -z "$E2E_MORE" ] || printf '%s\n' "$E2E_MORE" | sed 's/^/      /'
line "합친 판" "$MERGE_ST" "$MERGE_MSG"
line "빌드" "$BUILD_ST" "$BUILD_MSG"
line "화면 그림" "$SHOT_ST" "$SHOT_MSG"
line "카드" "$CARD_ST" "$CARD_MSG"
[ -z "$NOTES" ] || printf '%s\n' "$NOTES" | sed 's/^/      /'
line "치우기" "$CLEAN_ST" "$CLEAN_MSG"
echo "결과: 됨 $OKN · 안 됨 $FAILN · 안 함 $SKIPN · ${SECONDS}초"
echo "기준: $MADE"
[ "$CARD_ST" != 됨 ] || echo "달라졌는지: bash scripts/card-ready.sh $NUM --check"
# 선택 창 전에 직접 다시 돌려 볼 것(brief 의 안내) — 로그에만 남지 않게
grep -F '핵심 결과를' <<< "$NOTES_LOG"
[ "$FAILN" = 0 ]
