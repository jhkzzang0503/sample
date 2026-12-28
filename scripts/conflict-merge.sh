#!/usr/bin/env bash
# 충돌 해결 임시 브랜치 (conflict/<번호>-<dev|qa>) 만들기 · 머지 · 마무리 — AI 작업 지침(docs/ai-work-guide.md) 3.15 의 손 절차를 명령 두 번으로 줄인다.
# dev · qa 에만 있는 다른 이슈와 충돌할 때 쓴다 (origin/prod 와도 충돌하면 임시 브랜치가 아니라 이슈 브랜치에 prod 를 머지 — 3.2의 5번 · 3.15).
#
#   bash scripts/conflict-merge.sh <번호> <dev|qa>            해결 폴더(이슈 작업 폴더 안)를 만들고 origin/<대상> 을 머지한다.
#                                                            충돌이 남으면 「직접 풀 파일」과 「rerere 로 풀린 파일」을 나눠 보여 주고 멈춘다(종료 3).
#                                                            충돌이 없으면 바로 --finish 단계로 간다
#   bash scripts/conflict-merge.sh <번호> <dev|qa> --finish  바뀐 파일 전체에 충돌 표시가 남았는지 확인 → 머지 커밋(충돌은 머지 커밋 안에서만) → push → 작업 폴더 정리
#                                                            → pr.sh --temp 로 임시 브랜치 PR (혼입 검사 4.2 · 보안 검사 포함 · 머지는 하지 않음)
#        --no-pr  (시작 · --finish 둘 다)                      PR 을 만들지 않고 push 까지만 (실행할 pr.sh 명령을 출력)
#   bash scripts/conflict-merge.sh <번호> <dev|qa> --remake   대상 · 이슈 브랜치가 바뀌어 다시 풀 때 — 옛 conflict 브랜치(로컬 · 원격)를 지우고 최신 이슈 브랜치에서 새로 만든다
#                                                            (열린 PR 은 원격 삭제로 닫힘 · 해결 폴더가 남아 있으면 먼저 --abort)
#   bash scripts/conflict-merge.sh <번호> <dev|qa> --abort   진행 중인 머지만 취소하고 작업 폴더를 지운다. 브랜치는 지우지 않는다
# 작업 폴더: 이슈 작업 폴더 안 .conflict/<대상> (별도 worktree · 이슈 브랜치 폴더에는 conflict 브랜치를 체크아웃하지 않음 — #100) · 만들 때 .conflict/ 를 info/exclude 에 넣음
#   이슈 작업 폴더가 없으면 멈춘다. CONFLICT_DIR 를 주면 그 아래 <번호>-<대상> (시험 · 예외용). 이슈 세션이 자기 폴더 안에서 풀고 --finish 까지 한다(#260 · 지침 3.15-3 · 3.16-3)
# rerere: 한 번 푼 충돌을 기억한다(git config rerere.enabled true — 이 스크립트가 레포 설정에만 켬 · autoupdate 는 켜지 않음). 재사용된 파일도 확인한 뒤 --finish.
#   재사용분은 `git -C <작업 폴더> diff -- <파일>` 로 어떻게 풀었는지 본다 · 잘못 풀렸으면 `git rerere forget <파일>` 로 그 기록만 지우고 다시 푼다.
# 되돌림(이슈 브랜치에 커밋은 있는데 prod 대비 바뀐 내용이 없음 · 지침 3.19)이면 rerere 를 끄고 머지 · 커밋한다 — 옛 해결이 거꾸로 적용되지 않게 (기록도 남기지 않음)
# 같은 이름의 임시 브랜치나 작업 폴더가 이미 있으면 멈추고 알린다 — 지우거나 덮어쓰지 않는다. Git 2.38 이상 필요.
# 종료 코드: 0 완료 · 1 사용법 · 입력 오류 · 2 git · 혼입 검사 · push · PR 실패 · 3 충돌 해결 필요
# 종류: 일하는 명령
set -uo pipefail
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi
die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
usage() { sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; }

N="" TGT="" MODE=start NOPR=0 REMAKE=0
ARGS=("$@")   # 도구 판 맞춤(#1356)이 같은 인자로 다시 실행할 때 쓴다
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --finish) MODE=finish; shift ;;
    --abort) MODE=abort; shift ;;
    --no-pr) NOPR=1; shift ;;
    --remake) REMAKE=1; shift ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 사용법)" ;;
    *) if [ -z "$N" ]; then N="${1#\#}"; elif [ -z "$TGT" ]; then TGT="${1#origin/}"; else die "인자가 너무 많습니다: $1"; fi; shift ;;
  esac
done
[ -n "$N" ] && [ -n "$TGT" ] || { usage; die "이슈 번호와 대상(dev|qa)이 필요합니다"; }
[[ "$N" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자만: $N"
case "$TGT" in dev|qa) ;; *) die "대상은 dev · qa 만 (prod 충돌은 이슈 브랜치에 prod 를 머지 — 지침 3.2의 5번): $TGT" ;; esac
[ "$NOPR" = 0 ] || [ "$MODE" != abort ] || die "--no-pr 은 --abort 와 같이 쓰지 않습니다"
[ "$REMAKE" = 0 ] || [ "$MODE" = start ] || die "--remake 는 --finish · --abort 와 같이 쓰지 않습니다"

# Git 2.38 이상 (merge-tree --write-tree) — 낮으면 멈춘다 (우회 없음)
gv="$(git --version | sed -E 's/^git version ([0-9]+)\.([0-9]+).*/\1 \2/')"
read -r gmaj gmin <<< "$gv"
if [ "${gmaj:-0}" -lt 2 ] || { [ "${gmaj:-0}" = 2 ] && [ "${gmin:-0}" -lt 38 ]; }; then die "Git 2.38 이상으로 올려야 함 (지금 $(git --version)) — 아무것도 바꾸지 않았습니다" 2; fi

git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMON="$(git rev-parse --path-format=absolute --git-common-dir)" || die "git 폴더를 찾지 못했습니다" 2
MAIN="$(cd "$(dirname "$COMMON")" && pwd)"
CB="conflict/$N-$TGT"
git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)" 2

IB="$(git for-each-ref --format='%(refname:short)' "refs/remotes/origin/issue/$N-*" | head -1)"
SCR="scripts"   # 안내에 적는 pr.sh · conflict-merge.sh 의 자리 — 판 맞춤이 정한다(고치지 않은 이슈는 원래 레포 폴더)
scr() { if [ "$SCR" = scripts ]; then printf 'scripts/%s' "$1"; else printf '"%s"/%s' "$SCR" "$1"; fi; }   # 안내에 적는 명령의 스크립트 자리 — 원래 레포 폴더 경로는 빈칸이 있어도 되게 따옴표로
# ---- 도구 판 맞춤 (#1356) — scripts/ 를 고치지 않은 이슈는 origin/prod 판 conflict-merge.sh 로 돈다 (pr.sh 의 같은 절과 같은 판정) ----
#   이 이슈가 scripts/ 를 고쳤으면 실행한 판 그대로 돌고 한 줄로 알린다. 아니고 실행한 판이 origin/prod 와 다르면 prod 판을 레포 밖 임시 폴더에 풀어 같은 인자로 한 번 다시 실행한다
#   (표준 입력 · 종료 코드는 그 실행 것 그대로 · 임시 폴더는 끝나거나 끊겨도 지움). 해결 폴더 · 임시 브랜치의 모양은 판이 달라도 같아, 옛 판으로 시작한 것을 prod 판이 --finish 로 이어받는다.
#   다시 실행된 쪽은 그 폴더에 적힌 커밋(.prod-version)과 표시(AX_TOOL_PROD)가 둘 다 지금의 origin/prod 일 때만 그대로 간다. prod 판을 읽지 못하면 옛 판으로 넘어가지 않고 멈춘다(종료 2).
tool_align() {
  local psha ptree st chg="" pre cur="" d ref c main
  psha="$(git rev-parse --verify --quiet "origin/prod^{commit}")" || die "origin/prod 를 찾을 수 없습니다 — 도구 판을 확인하지 못해 멈춤 (옛 판으로 진행하지 않음 · 아무것도 바꾸지 않았습니다)" 2
  ptree="$(git rev-parse --verify --quiet "origin/prod:scripts")" || return 0   # origin/prod 에 scripts/ 가 없으면 맞출 판이 없다
  git cat-file -e "origin/prod:scripts/conflict-merge.sh" 2>/dev/null || return 0
  # 이 이슈가 scripts/ 를 고쳤나 — 이 이슈 번호의 커밋(「#<번호> 」 로 시작 · 머지 빼고)이 scripts/ 를 건드렸을 때만. prod 를 받은 머지 커밋 · 앞 이슈의 커밋은 세지 않는다
  #   (앞 이슈의 도구 변경은 아직 승인 전이라 그 위에 쌓은 이슈가 그것으로 돌 까닭이 없다). push 전 커밋도 보려고 로컬 이슈 브랜치도 함께 본다.
  for ref in ${IB:+"$IB" "refs/heads/${IB#origin/}"}; do
    git rev-parse --verify --quiet "$ref^{commit}" >/dev/null || continue
    c="$(git log --no-merges -E --grep="^#$N( |\$)" --format=%h -1 "origin/prod..$ref" -- :/scripts 2>/dev/null)" || die "도구 판을 확인하지 못했습니다 — 이슈 브랜치의 커밋을 읽지 못함 (옛 판으로 진행하지 않음)" 2
    [ -z "$c" ] || chg="이 이슈(#$N)의 커밋이 scripts/ 를 고침"
  done
  if [ -z "$chg" ]; then   # 고치지 않은 이슈의 안내는 start.sh 의 단계 지시와 같은 자리(원래 레포 폴더)의 것으로 적는다 — 작업 폴더의 옛 판 · 임시 폴더 경로가 안내에 나오지 않게
    main="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" 2>/dev/null && pwd)" && [ -f "$main/scripts/conflict-merge.sh" ] && SCR="$(cygpath -m "$main" 2>/dev/null || printf '%s' "$main")/scripts"
  fi
  if [ -f "$HERE/.prod-version" ]; then
    st="$(head -1 "$HERE/.prod-version" 2>/dev/null)"
    if [ "$st" = "$psha" ] && [ "${AX_TOOL_PROD:-}" = "$psha" ] && [ -z "$chg" ]; then return 0; fi
    die "도구 판을 확인하지 못했습니다 — 다시 실행된 판(${st:0:9})이 지금의 origin/prod(${psha:0:9})와 다르거나 표시가 없음 · 옛 판으로 진행하지 않음 · 같은 명령을 다시 실행" 2
  fi
  pre="$(git -C "$HERE" rev-parse --show-prefix 2>/dev/null)" || pre=""
  if [ "$pre" = scripts/ ]; then
    [ -n "$chg" ] || [ -z "$(git -C "$HERE" status --porcelain --untracked-files=no -- . 2>/dev/null)" ] || chg="실행한 폴더의 scripts/ 에 커밋 안 한 변경이 있음"
    cur="$(git -C "$HERE" rev-parse --verify --quiet HEAD:scripts)" || cur=""
  fi
  if [ -n "$chg" ]; then
    SCR="scripts"
    echo "도구 판: 실행한 폴더의 것 그대로 ($HERE) — $chg"
    return 0
  fi
  [ -z "$cur" ] || [ "$cur" != "$ptree" ] || return 0
  d="$(mktemp -d)" || die "임시 폴더를 만들지 못했습니다 — 도구 판을 맞추지 못해 멈춤 (옛 판으로 진행하지 않음)" 2
  TOOL_TMP="$d"; trap 'rm -rf "$TOOL_TMP"' EXIT; trap 'exit 130' INT TERM HUP
  git archive origin/prod scripts > "$d/prod.tar" 2>/dev/null && tar -xf "$d/prod.tar" -C "$d" && [ -f "$d/scripts/conflict-merge.sh" ] && printf '%s\n' "$psha" > "$d/scripts/.prod-version" \
    || die "origin/prod 의 scripts/ 를 내려받지 못했습니다 — 옛 판으로 진행하지 않음 (아무것도 바꾸지 않았습니다)" 2
  echo "도구 판: origin/prod ${psha:0:9} 판으로 다시 실행 — 실행한 판($HERE)이 origin/prod 와 다르고 이 이슈는 scripts/ 를 고치지 않음"
  AX_TOOL_PROD="$psha" bash "$d/scripts/conflict-merge.sh" "${ARGS[@]+"${ARGS[@]}"}"
  exit $?
}
tool_align
# ---- /도구 판 맞춤 ----
# 해결 폴더 = 이슈 작업 폴더 안 .conflict/<대상> (#260 · 이슈 세션이 자기 작업 폴더 안에서 푼다). CONFLICT_DIR 를 주면 그 아래 <번호>-<대상> (시험 · 예외용)
if [ -n "${CONFLICT_DIR:-}" ]; then
  DIR="$CONFLICT_DIR/$N-$TGT"
else
  IWT="$(git worktree list --porcelain 2>/dev/null | awk -v p="refs/heads/issue/$N-" '/^worktree /{w=substr($0,10)} /^branch /{ if (index(substr($0,8),p)==1) {print w; exit} }')"
  [ "$MODE" = abort ] || [ -n "$IB" ] || die "origin/issue/$N-… 이슈 브랜치가 없습니다 — push 했는지 확인"
  [ -n "$IWT" ] && [ -d "$IWT" ] || die "이슈 #$N 의 작업 폴더(issue/$N-… 체크아웃)가 없습니다 — 해결 폴더를 둘 곳이 없어 멈춤. 먼저 bash scripts/start.sh open $N 으로 작업 폴더를 만드세요 (아무것도 바꾸지 않았습니다)" 2
  DIR="$IWT/.conflict/$TGT"
fi
unmerged() { git -C "$DIR" diff --name-only --diff-filter=U; }
# 되돌림 판정 (#435) — review.sh 에도 같은 두 줄
REVERT=0; GM=(git -C "$DIR")
if [ -n "$IB" ] && [ -n "$(git rev-list --no-merges "origin/prod..$IB" 2>/dev/null)" ] && git diff --quiet "origin/prod...$IB" 2>/dev/null; then REVERT=1; GM+=(-c rerere.enabled=false); fi
# 이어 쌓은 이슈(#1141 · 선행 끝이 하나)는 이 이슈의 커밋만 되돌린 것이 선행 끝과 내용이 같은 상태 — prod 와는 선행의 변경만큼 다르다
if [ "$REVERT" = 0 ] && [ -n "$IB" ]; then
  rrc=0
  ( . "$HERE/gh-lib.sh" >/dev/null 2>&1 && type stack_is_revert >/dev/null 2>&1 || exit 1
    fr=0; stack_foreign "$IB" origin/prod "$N" || fr=$?
    [ "$fr" != 2 ] || exit 2   # 커밋 목록을 읽지 못함 — 되돌림인지 알 수 없어 멈춘다(#1236)
    [ "$fr" = 0 ] && stack_is_revert "$IB" "$N" ) || rrc=$?
  case "$rrc" in 0) REVERT=1; GM+=(-c rerere.enabled=false) ;; 2) die "되돌림인지 확인하지 못했습니다(이슈 브랜치의 커밋 목록을 읽지 못함) — 아무것도 바꾸지 않았습니다" 2 ;; esac
fi

if [ "$MODE" = abort ]; then
  [ -d "$DIR" ] || die "작업 폴더가 없습니다: $DIR — 취소할 것이 없음"
  git -C "$DIR" merge --abort 2>/dev/null || true
  git worktree remove --force "$DIR" 2>/dev/null || die "작업 폴더를 지우지 못했습니다: $DIR — 셸 · 편집기의 작업 위치가 그 폴더 안이면 나와서 같은 명령을 다시 (Windows 는 쓰는 중인 폴더를 못 지움)" 2
  rmdir "$(dirname "$DIR")" 2>/dev/null || true
  echo "머지 취소 · 작업 폴더 정리: $DIR (브랜치 $CB 는 그대로 — 필요 없으면 직접 지움)"
  exit 0
fi

if [ "$MODE" = start ]; then
  [ -n "$IB" ] || die "origin/issue/$N-… 이슈 브랜치가 없습니다 — push 했는지 확인"
  again="다시 만들려면 bash $(scr conflict-merge.sh) $N $TGT --remake (지침 3.15-3)"
  if [ "$REMAKE" = 0 ]; then
    git rev-parse --verify --quiet "refs/heads/$CB" >/dev/null && die "로컬에 $CB 브랜치가 이미 있습니다 — 지우거나 덮어쓰지 않음. 쓰던 것이면 --finish · $again"
    [ -z "$(git ls-remote --heads origin "refs/heads/$CB")" ] || die "원격에 $CB 브랜치가 이미 있습니다 — 지우거나 덮어쓰지 않음. 이전 PR 이 끝났는지 확인 · $again"
  fi
  [ ! -e "$DIR" ] || die "작업 폴더가 이미 있습니다: $DIR — 지우거나 덮어쓰지 않음. 진행 중이면 --finish · 버리려면 --abort"
  git rev-parse --verify --quiet "origin/$TGT" >/dev/null || die "origin/$TGT 를 찾을 수 없습니다" 2
  if [ "$REMAKE" = 1 ]; then
    # 옛 conflict 브랜치만 지운다 (지침 3.15-3 「지우고 새로 만든다」) — 지울 수 없는 이유가 있으면 아무것도 지우기 전에 멈춤
    used="$(git worktree list --porcelain | awk -v r="refs/heads/$CB" '/^worktree /{w=substr($0,10)} $1=="branch" && $2==r{print w}')"
    [ -z "$used" ] || die "$CB 가 작업 폴더에 체크아웃돼 있습니다: $used — 아무것도 지우지 않음"
    rsha="$(git ls-remote --heads origin "refs/heads/$CB")" || die "원격 조회 실패 — 아무것도 지우지 않음" 2
    rsha="${rsha%%[[:space:]]*}"
    if [ -n "$rsha" ]; then
      prn="$( . "$HERE/gh-lib.sh" >/dev/null 2>&1 && gh_ pr list --repo "$(gh_repo)" --head "$CB" --state open --json number --jq '.[].number' 2>/dev/null )" || prn="?"
      # 옛 임시 PR 에 붙인 보고 두 칸은 새 PR 로 넘어가지 않음 (#1364)
      old=""; [[ ! "$prn" =~ ^[0-9]+$ ]] || old="$( . "$HERE/gh-lib.sh" >/dev/null 2>&1 && gh_ pr view "$prn" --repo "$(gh_repo)" --json body --jq '.body // ""' 2>/dev/null )" || old=""
      [[ "$old" != *'<!-- 이슈 세션 보고 -->'* ]] || echo "주의: 옛 임시 PR #$prn 의 「이슈 세션 보고」 두 칸은 새 PR 로 옮기지 않음 — 손으로 붙인 글이 있으면 다시 붙일 것"
      git push --quiet origin --delete "$CB" || die "원격 $CB 삭제 실패" 2
      echo "옛 원격 브랜치 삭제: $CB ($rsha)"
      case "$prn" in
        "") echo "열린 PR: 없음" ;;
        "?") echo "열린 PR: 확인 못 함 — 있었다면 브랜치 삭제로 닫혔습니다" ;;
        *) echo "열린 PR #$(printf '%s' "$prn" | tr '\n' ' ') 은 브랜치 삭제로 닫힙니다 — 새 PR 을 만듭니다" ;;
      esac
    fi
    if lsha="$(git rev-parse --verify --quiet "refs/heads/$CB")"; then
      git branch -q -D "$CB" || die "로컬 $CB 삭제 실패" 2
      echo "옛 로컬 브랜치 삭제: $CB ($lsha)"
    fi
  fi
  [ "$(git config --get rerere.enabled || true)" = true ] || { git config rerere.enabled true && echo "rerere 켬: 이 레포 설정(.git/config)에만 — 한 번 푼 충돌을 기억함"; }
  mkdir -p "$(dirname "$DIR")" || die "작업 폴더 위치를 만들 수 없습니다" 2
  # 이슈 작업 폴더 안의 .conflict/ 가 바깥 git add -A 에 섞이지 않게 제외 목록에 넣는다 (#260 · 모든 작업 폴더 공통 info/exclude)
  if [ -z "${CONFLICT_DIR:-}" ]; then
    EXC="$COMMON/info/exclude"; mkdir -p "$(dirname "$EXC")"
    grep -qxF '.conflict/' "$EXC" 2>/dev/null || { printf '.conflict/
' >> "$EXC" && echo "제외 목록에 .conflict/ 추가: $EXC"; }
  fi
  git worktree add --quiet --no-track -b "$CB" "$DIR" "$IB" || die "작업 폴더 생성 실패" 2
  echo "임시 브랜치 $CB ← $IB · 작업 폴더 $DIR"
  [ "$REVERT" = 0 ] || echo "되돌림(prod 대비 바뀐 내용 없음) — rerere 끄고 머지"
  mout="$("${GM[@]}" merge --no-ff --no-edit "origin/$TGT" 2>&1)"; mrc=$?
  if [ "$mrc" = 0 ]; then
    echo "origin/$TGT 머지: 충돌 없음 — 바로 마무리합니다"
    MODE=finish
  elif [ -z "$(unmerged)" ]; then
    # 충돌 파일이 없는데 머지가 실패 — 충돌이 아니다 (git 사용자 정보 없음 등 · #259)
    echo "충돌 아님: origin/$TGT 머지가 충돌이 아닌 이유로 실패했습니다 (작업 폴더 $DIR) — git 오류 원문:" >&2
    printf '%s
' "$mout" | sed 's/^/  /' >&2
    if git -C "$DIR" rev-parse --verify --quiet MERGE_HEAD >/dev/null 2>&1; then
      echo "진행 중인 머지가 남아 있습니다 — 원인을 고친 뒤 bash $(scr conflict-merge.sh) $N $TGT --finish · 취소는 --abort" >&2
    else
      echo "원인을 고친 뒤 bash $(scr conflict-merge.sh) $N $TGT --abort 로 정리하고 다시 시작" >&2
    fi
    exit 2
  else
    all="$(unmerged)"
    remaining="$all"; [ "$REVERT" = 1 ] || remaining="$(git -C "$DIR" rerere remaining 2>/dev/null)"
    reused="$(comm -23 <(printf '%s\n' "$all" | sort) <(printf '%s\n' "$remaining" | sort))"
    echo "충돌: origin/$TGT 머지에서 충돌이 남았습니다 (작업 폴더 $DIR)"
    echo "직접 풀 파일:"; if [ -n "$remaining" ]; then printf '%s\n' "$remaining" | sed 's/^/  - /'; else echo "  (없음)"; fi
    echo "rerere 로 풀린 파일 (확인만 — git -C \"$DIR\" diff -- <파일>):"; if [ -n "$reused" ]; then printf '%s\n' "$reused" | sed 's/^/  - /'; else echo "  (없음)"; fi
    echo "푸는 곳: 이슈 세션이 이 해결 폴더에서 (이슈 작업 폴더 안) — 풀고 나서 --finish 도 이슈 세션"
    echo "풀고 나면: 파일을 저장하고 bash $(scr conflict-merge.sh) $N $TGT --finish  (충돌은 머지 커밋 안에서만 풀고, 이슈 브랜치에 dev · qa 를 머지하지 않음)"
    exit 3
  fi
fi

# ---- --finish ----
# 이미 끝남 (#945) — 앞의 --finish 가 머지 커밋 · push 까지 하고 해결 폴더를 못 지워 멈춘 뒤의 재실행: 해결 폴더가 없거나 빈 폴더일 때만,
#   임시 브랜치가 로컬 · 원격에서 같은 커밋이고 이슈 브랜치 + origin/<대상> 머지 커밋을 가졌고 충돌 표시가 없으면 남은 정리(빈 폴더 · worktree 기록)만 하고 끝낸다.
#   하나라도 아니면 아래 기존 확인으로 그대로 멈춘다.
if [ ! -d "$DIR" ] || [ -z "$(ls -A "$DIR" 2>/dev/null)" ]; then
  fin=0
  lsha="$(git rev-parse --verify --quiet "refs/heads/$CB")" && rsha2="$(git rev-parse --verify --quiet "refs/remotes/origin/$CB")" && [ -n "$IB" ] && [ "$lsha" = "$rsha2" ] \
    && git merge-base --is-ancestor "$IB" "$CB" && fin=1
  if [ "$fin" = 1 ]; then  # 머지 커밋 중 둘째 부모가 origin/<대상> 에 있는 것이 있어야 한다
    fin=0
    for m in $(git rev-list --merges "$IB..$CB"); do
      git merge-base --is-ancestor "$m^2" "origin/$TGT" 2>/dev/null && { fin=1; break; }
    done
  fi
  if [ "$fin" = 1 ]; then  # 커밋에 충돌 표시가 들어가 있으면 끝난 것이 아니다
    fb="$(git merge-base "$CB" "$IB")"
    while IFS= read -r -d '' f; do
      git grep -qIE -e '^(<<<<<<<|>>>>>>>) ' "$CB" -- ":(literal)$f" 2>/dev/null && { fin=0; break; }
    done < <(git diff --no-renames --name-only -z "$fb" "$CB")
  fi
  if [ "$fin" = 1 ]; then
    if [ -d "$DIR" ]; then rmdir "$DIR" 2>/dev/null || die "빈 폴더를 지우지 못했습니다: $DIR — 그 폴더를 연 셸 · 편집기 창에서 나와(원래 이슈 작업 폴더에서) 같은 명령을 다시"; fi
    [ "$fin" = 1 ] && { rmdir "$(dirname "$DIR")" 2>/dev/null || true; git worktree prune; }
    # 정리 뒤에도 $CB 가 다른 작업 폴더에 체크아웃돼 있으면 끝난 것으로 보지 않는다
    [ "$fin" = 1 ] && [ -n "$(git worktree list --porcelain | awk -v r="refs/heads/$CB" '$1=="branch" && $2==r{print "x"}')" ] && fin=0
  fi
  if [ "$fin" = 1 ]; then
    echo "이미 끝남 — $CB 는 머지 커밋 · push 가 끝났고 해결 폴더 정리도 했습니다: $DIR"
    # 앞 실행이 PR 본문용으로 보여 준 rerere 목록은 사라졌다 — 머지 커밋에서 충돌이 있던 파일을 다시 구해 보여 준다 (rerere 로 풀렸는지는 git diff 로 확인)
    cf=()
    for m in $(git rev-list --merges "$IB..$CB"); do
      git merge-base --is-ancestor "$m^2" "origin/$TGT" 2>/dev/null || continue
      first=1
      while IFS= read -r -d '' f; do
        if [ "$first" = 1 ]; then first=0; continue; fi  # 첫 항목은 tree 번호
        cf+=("$f")
      done < <(git merge-tree --write-tree --name-only --no-messages -z "$m^1" "$m^2")
    done
    if [ "${#cf[@]}" -gt 0 ]; then
      echo "머지에서 충돌이 있던 파일 (이 가운데 rerere 로 풀린 것은 시작 때 출력 · 해결한 세션 기록으로 확인):"
      printf '  - %s\n' "${cf[@]}"
      echo "PR 본문에 적을 것: rerere 로 풀린 파일이 있으면 머리줄까지 넘긴다 — PR_EXTRA=\$'## rerere 로 풀린 파일\\n- <파일>' bash $(scr pr.sh) ${IB#origin/} $N $TGT --temp $CB"
    fi
    echo "다음: bash $(scr pr.sh) ${IB#origin/} $N $TGT --temp $CB$([ "$TGT" = dev ] && echo ' --merge')  (PR 이 이미 열려 있으면 pr.sh 가 알려 줍니다 · PR 이 닫혔으면 pr.sh 가 아니라 --remake — 지침 3.15-3)"
    exit 0
  fi
fi
[ -d "$DIR" ] || {
  if git rev-parse --verify --quiet "refs/heads/$CB" >/dev/null; then die "작업 폴더가 없습니다: $DIR — $CB 는 이미 있으니 직접 확인"; fi
  die "작업 폴더가 없습니다: $DIR — 먼저 bash $(scr conflict-merge.sh) $N $TGT"
}
git -C "$DIR" rev-parse --verify --quiet "refs/heads/$CB" >/dev/null || die "작업 폴더가 $CB 가 아닙니다: $DIR"
[ "$(git -C "$DIR" symbolic-ref --short HEAD 2>/dev/null)" = "$CB" ] || die "작업 폴더의 브랜치가 $CB 가 아닙니다: $DIR"
# 충돌 표시 검사 (#504) — 먼저 git add · commit 해도 빠지지 않게, 이슈 브랜치에서 갈라진 뒤 바뀐 파일 전체를 작업 폴더 · 스테이징 내용 둘 다 본다
#   <<<<<<< · >>>>>>> 는 모든 파일에서 · ======= 단독은 충돌했던 파일에서만 (다른 파일의 밑줄 제목 같은 정상 줄은 통과)
has_mark() {  # <파일> <패턴>
  grep -qIE -e "$2" -- "$DIR/$1" 2>/dev/null || git -C "$DIR" grep --cached -qIE -e "$2" -- ":(literal)$1"
}
[ -n "$IB" ] || die "origin/issue/$N-… 이슈 브랜치가 없습니다 — 충돌 표시를 검사할 기준이 없어 멈춤" 2
base="$(git -C "$DIR" merge-base HEAD "$IB")" || die "이슈 브랜치와의 공통 지점을 찾지 못했습니다: $DIR" 2
declare -A conflicted=() seen=()
pairs=()
! git -C "$DIR" rev-parse --verify --quiet MERGE_HEAD >/dev/null || pairs+=("HEAD MERGE_HEAD")
for m in $(git -C "$DIR" rev-list --merges "$base..HEAD"); do pairs+=("$m^1 $m^2"); done
for pr in ${pairs[@]+"${pairs[@]}"}; do
  # 머지를 다시 계산해 충돌했던 파일을 얻는다 (git add · commit 뒤에도 알 수 있음 · 첫 항목은 tree 번호)
  while IFS= read -r -d '' f; do conflicted["$f"]=1; done < <(git -C "$DIR" merge-tree --write-tree --name-only --no-messages -z ${pr})
done
changed="$(mktemp)" || die "임시 파일을 만들지 못했습니다" 2
{ git -C "$DIR" diff --no-renames --name-only -z "$base" && git -C "$DIR" diff --no-renames --cached --name-only -z "$base"; } > "$changed" || { rm -f "$changed"; die "바뀐 파일 목록을 읽지 못했습니다: $DIR" 2; }
left=()
while IFS= read -r -d '' f; do
  [ -z "${seen["$f"]:-}" ] || continue
  seen["$f"]=1
  if has_mark "$f" '^(<<<<<<<|>>>>>>>) ' || { [ -n "${conflicted["$f"]:-}" ] && has_mark "$f" $'^=======\r?$'; }; then left+=("$f"); fi
done < "$changed"
rm -f "$changed"
if [ "${#left[@]}" -gt 0 ]; then
  echo "충돌 표시(<<<<<<< · ======= · >>>>>>>)가 남은 파일 — push 하지 않음. 풀고 git add 한 뒤 다시:" >&2
  printf '  - %s\n' "${left[@]}" >&2
  git -C "$DIR" rev-parse --verify --quiet MERGE_HEAD >/dev/null || echo "이미 커밋에 들어가 있음 — $CB 는 다시 쓰지 않음: --abort 뒤 --remake 로 새로 시작 (지침 3.15-3)" >&2
  exit 3
fi
reused_list=""
if git -C "$DIR" rev-parse --verify --quiet MERGE_HEAD >/dev/null; then
  all="$(unmerged)"
  remaining="$all"; [ "$REVERT" = 1 ] || remaining="$(git -C "$DIR" rerere remaining 2>/dev/null)"
  reused_list="$(comm -23 <(printf '%s\n' "$all" | sort) <(printf '%s\n' "$remaining" | sort))"
  for f in $all; do git -C "$DIR" add -- "$f" || die "git add 실패: $f" 2; done
  "${GM[@]}" commit --no-edit >/dev/null 2>&1 || die "머지 커밋을 만들지 못했습니다 — 작업 폴더 $DIR 에서 git status 확인" 2
  echo "머지 커밋: $(git -C "$DIR" rev-parse --short HEAD) · 충돌 해결은 이 머지 커밋 안에만"
fi
[ -z "$(git -C "$DIR" status --porcelain)" ] || die "작업 폴더에 커밋하지 않은 변경이 있습니다 — 확인 후 다시: $DIR" 2
git -C "$DIR" push --quiet -u origin "$CB" 2>&1 | sed 's/^/  /' >&2
[ "${PIPESTATUS[0]}" = 0 ] || die "push 실패: $CB" 2
echo "push: $CB"
git worktree remove "$DIR" 2>/dev/null || die "작업 폴더를 지우지 못했습니다: $DIR — 머지 커밋 · push 는 이미 끝났습니다. 셸 · 편집기의 작업 위치가 그 폴더 안이면 나와서(원래 이슈 작업 폴더에서) 같은 명령을 다시 — PR 전에 지워야 합니다 (#100)" 2
rmdir "$(dirname "$DIR")" 2>/dev/null || true
echo "작업 폴더 정리: $DIR"
[ -n "$IB" ] || IB="$(git for-each-ref --format='%(refname:short)' "refs/remotes/origin/issue/$N-*" | head -1)"
# 해결 폴더 = 이슈 작업 폴더 안 .conflict/<대상> (#260 · 이슈 세션이 자기 작업 폴더 안에서 푼다). CONFLICT_DIR 를 주면 그 아래 <번호>-<대상> (시험 · 예외용)
if [ -n "${CONFLICT_DIR:-}" ]; then
  DIR="$CONFLICT_DIR/$N-$TGT"
else
  IWT="$(git worktree list --porcelain 2>/dev/null | awk -v p="refs/heads/issue/$N-" '/^worktree /{w=substr($0,10)} /^branch /{ if (index(substr($0,8),p)==1) {print w; exit} }')"
  [ "$MODE" = abort ] || [ -n "$IB" ] || die "origin/issue/$N-… 이슈 브랜치가 없습니다 — push 했는지 확인"
  [ -n "$IWT" ] && [ -d "$IWT" ] || die "이슈 #$N 의 작업 폴더(issue/$N-… 체크아웃)가 없습니다 — 해결 폴더를 둘 곳이 없어 멈춤. 먼저 bash scripts/start.sh open $N 으로 작업 폴더를 만드세요 (아무것도 바꾸지 않았습니다)" 2
  DIR="$IWT/.conflict/$TGT"
fi
IBN="${IB#origin/}"
if [ "$NOPR" = 1 ]; then
  echo "PR 은 만들지 않음 — 다음: bash $(scr pr.sh) $IBN $N $TGT --temp $CB$([ "$TGT" = dev ] && echo ' --merge')"
  exit 0
fi
PR_EXTRA=""
[ -z "$reused_list" ] || PR_EXTRA="## rerere 로 풀린 파일"$'\n'"$(printf '%s\n' "$reused_list" | sed 's/^/- /')"
export PR_EXTRA
echo "PR: bash $(scr pr.sh) $IBN $N $TGT --temp $CB (머지는 하지 않음 — dev 는 지침 3.3 · qa 는 릴리스 담당 브리핑 3.10)"
# 처음 올린 PR(qa · 없으면 prod)의 「이슈 세션 보고」 두 칸을 qa 임시 PR 로 옮김 (#1364) — PR 의 HEAD 가 지금 원격 이슈 브랜치와 같을 때만(지난 회차의 글은 옮기지 않음)
# 없거나 읽지 못하면 지금처럼 비움
REP=()
if [ "$TGT" = qa ]; then
  isha=""; ! git fetch -q origin "$IBN" 2>/dev/null || isha="$(git rev-parse --verify --quiet "refs/remotes/$IB")"
  pbody="$( [ -n "$isha" ] && . "$HERE/gh-lib.sh" >/dev/null 2>&1 || exit 0
    for b in qa prod; do x="$(gh_ pr list --repo "$(gh_repo)" --head "$IBN" --base "$b" --state all --json body,headRefOid --jq "map(select(.headRefOid == \"$isha\"))[0].body // \"\"" 2>/dev/null)"; [[ "$x" != *'<!-- 이슈 세션 보고 -->'* ]] || { printf '%s\n' "$x"; break; }; done )" || pbody=""
  for pair in "--decided:스스로 정한 것" "--removed:지우거나 합친 것"; do
    t="$(awk -v want="### ${pair#*:}" '{ sub(/\r$/, "") } $0 == "<!-- 이슈 세션 보고 -->" { s = 1; next } $0 == "<!-- /이슈 세션 보고 -->" { s = 0; c = 0; next } s && /^##/ { c = ($0 == want); next } s && c && /^>/ { sub(/^> ?/, ""); print }' <<< "$pbody")"
    [ -z "$t" ] || REP+=("${pair%%:*}" "$t")
  done
fi
bash "$HERE/pr.sh" "$IBN" "$N" "$TGT" --temp "$CB" ${REP[@]+"${REP[@]}"}; rc=$?
[ "$rc" = 0 ] || { echo "PR 단계 실패(종료 코드 $rc) — 위 출력 확인 (혼입 검사 4.2 · 보안 검사 · GitHub)" >&2; exit 2; }
