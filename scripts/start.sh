#!/usr/bin/env bash
# 이슈 작업 시작 한 번에 — (new 면) 이슈 생성 → origin/prod 에서 이슈 브랜치 · 이슈별 작업 폴더(worktree) → push → 이슈 댓글
#   → 작업지시서 → 새 창 AI 세션. AI 작업 지침(docs/ai-work-guide.md) 3.1 · 3.2 를 그대로 실행한다.
#
#   bash scripts/start.sh <이슈 번호> <요약>                                 있는 이슈로 시작
#   bash scripts/start.sh new <요약> --title "제목" --body-file <파일>        이슈를 만들고 시작 (본문은 3.1 형식)
#   bash scripts/start.sh open <번호> [--new]                               그 이슈 AI 세션을 새 창에서 이어서 열기 (--new: 작업지시서로 새 세션)
#   --no-worktree   작업 폴더를 만들지 않고 이 폴더에서 브랜치로 바꿈 (미커밋 변경이 있으면 멈춤)
#   --no-open       새 창을 열지 않음 — 지금 세션에서 진행할 때 (열 명령만 출력)
#   --auto          새 세션을 승인 질문 없이 끝까지 진행 (금지 사항은 그대로). 안 주면 새 창이 (y/N) 을 묻는다 (기본 N)
#   --dry-run       GitHub · git 을 바꾸지 않음 — 만들 이름 · 위치만 출력
#   <요약>: 영문 소문자 · 숫자 · - (예: title-limit) → 브랜치 issue/<번호>-<요약>
#   작업 폴더: 원래 레포 폴더 옆 ax-wt/<번호> · 작업지시서: ax-wt/handoff-<번호>.md (WORKTREE_DIR 로 바꿈)
#   AI 세션: 환경변수 AI_CMD(쓰는 AI 도구의 실행 명령) · AI_AUTO_ARGS(자동 진행 옵션) · AI_PROMPT_ARG(첫 지시를 넘기는 옵션).
#            쓰는 AI 도구가 바뀌면 이 값만 바꾼다. AI_CMD 가 없으면 창을 열지 않고 할 일만 출력한다.
#   예) bash scripts/start.sh 3 title-limit
#       bash scripts/start.sh new title-limit --title "게시글 제목 100자 제한" --body-file /tmp/3.md
# 종료 코드: 0 성공 · 1 이미 있음(브랜치 · 폴더) · 2 인자 · git · GitHub 오류
set -uo pipefail
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi

die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
usage() { sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; }

N="" SLUG="" TITLE="" BODY="" WT=1 DRY=0 OPEN=1 NEWS=0 AUTO=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --no-worktree) WT=0; shift ;;
    --no-open) OPEN=0; shift ;;
    --new) NEWS=1; shift ;;
    --auto) AUTO=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --title) [ $# -ge 2 ] || die "--title 뒤에 제목을 적으세요"; TITLE="$2"; shift 2 ;;
    --body-file) [ $# -ge 2 ] || die "--body-file 뒤에 파일을 적으세요"; BODY="$2"; shift 2 ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 사용법)" ;;
    *) if [ -z "$N" ]; then N="$1"; elif [ -z "$SLUG" ]; then SLUG="$1"; else die "인자가 너무 많습니다: $1"; fi; shift ;;
  esac
done
MODE=start
if [ "$N" = open ]; then
  [[ "$SLUG" =~ ^[0-9]+$ ]] || die "open 뒤에 이슈 번호를 적으세요: ${SLUG:-없음}"
  MODE=open; N="$SLUG"
else
  [ -n "$N" ] && [ -n "$SLUG" ] || { usage; die "이슈 번호(또는 new) · 요약이 필요합니다"; }
  [[ "$SLUG" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "요약은 영문 소문자 · 숫자 · - 만: $SLUG"
  if [ "$N" = new ]; then
    [ -n "$TITLE" ] && [ -n "$BODY" ] || die "new 에는 --title 과 --body-file 이 필요합니다 (본문은 지침 3.1 형식)"
    [ -s "$BODY" ] || die "본문 파일이 없거나 비어 있습니다: $BODY"
  else
    [[ "$N" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자 또는 new: $N"
    [ -z "$TITLE$BODY" ] || die "--title · --body-file 은 new 에만 씁니다"
  fi
fi

git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMON="$(git rev-parse --path-format=absolute --git-common-dir)" || die "git 폴더를 찾지 못했습니다"
MAIN="$(cd "$(dirname "$COMMON")" && pwd)"            # 원래 레포 폴더 (worktree 안에서 실행해도 같음)
WTBASE="${WORKTREE_DIR:-$(dirname "$MAIN")/ax-wt}"
winpath() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }

# 원래 레포 폴더를 최신 origin/prod 로 맞춘다 — 이슈 세션이 거기서 읽는 AGENTS.md · 지침이 옛것이 아니게 (#101).
# prod 브랜치 · 추적 파일 미커밋 변경 없음 · fast-forward 가능할 때만. 아니면 바꾸지 않고 경고만(진행은 계속). 추적 안 된 파일은 그대로.
sync_main() {
  local cur old new
  old="$(git -C "$MAIN" rev-parse --short=9 HEAD 2>/dev/null)" || return 0
  new="$(git -C "$MAIN" rev-parse --short=9 origin/prod 2>/dev/null)" || return 0
  [ "$old" = "$new" ] && return 0
  cur="$(git -C "$MAIN" branch --show-current 2>/dev/null)"
  if [ "$cur" != prod ]; then echo "주의: 원래 레포 폴더가 prod 가 아니라(${cur:-detached}) 최신 prod 로 맞추지 않습니다 — 지침이 옛것일 수 있음" >&2; return 0; fi
  if [ -n "$(git -C "$MAIN" status --porcelain --untracked-files=no)" ]; then echo "주의: 원래 레포 폴더에 커밋하지 않은 변경이 있어 최신 prod 로 맞추지 않습니다 (prod $old · origin/prod $new)" >&2; return 0; fi
  if ! git -C "$MAIN" merge-base --is-ancestor HEAD origin/prod; then echo "주의: 원래 레포 폴더 prod 가 origin/prod 와 갈라져 맞추지 않습니다 (prod $old · origin/prod $new)" >&2; return 0; fi
  if [ "$DRY" = 1 ]; then echo "[--dry-run] 원래 레포 폴더: prod $old → $new (맞출 예정)"; return 0; fi
  git -C "$MAIN" merge --quiet --ff-only origin/prod >/dev/null 2>&1 || { echo "주의: 원래 레포 폴더를 최신 prod 로 맞추지 못했습니다 (prod $old · origin/prod $new)" >&2; return 0; }
  echo "원래 레포 폴더: prod $old → $new"
}

# 새 창(Windows Terminal · PowerShell)에서 그 폴더의 AI 세션을 연다. 원래 레포 폴더의 AGENTS.md 도 함께 읽게 한다.
# open_session <폴더> <이슈 번호> <첫 지시>
open_session() {
  local dirw inst prompt ps enc sel
  dirw="$(winpath "$1")"; inst="$(winpath "$MAIN")"; prompt="$3"
  if [ -z "${AI_CMD:-}" ] || [ "$OPEN" = 0 ] || [ "$DRY" = 1 ] || ! command -v wt.exe >/dev/null 2>&1 || ! command -v iconv >/dev/null 2>&1; then
    [ "$OPEN" = 1 ] && [ "$DRY" = 0 ] && [ -z "${AI_CMD:-}" ] && echo "주의: AI_CMD(쓰는 AI 도구의 실행 명령)가 없어 새 창을 열지 않습니다" >&2
    echo "AI 세션: 작업 폴더 $dirw 에서 AI 도구를 열고 이렇게 지시하세요 —"
    echo "  「$prompt」"
    echo "  (원래 레포 폴더 $inst 의 AGENTS.md 도 읽게 할 것)"
    return 0
  fi
  if [ "$AUTO" = 1 ]; then sel="\$a = '${AI_AUTO_ARGS:-}'"
  else sel="\$a = ''; if ((Read-Host '자동 진행할까요? 승인 질문 없이 끝까지 (y/N)') -match '^[yY]') { \$a = '${AI_AUTO_ARGS:-}' }"; fi
  ps="Set-Location '${dirw//\'/\'\'}'"$'\n'"$sel"$'\n'"Invoke-Expression (\"${AI_CMD} \" + \$a + \" ${AI_PROMPT_ARG:-} '${prompt//\'/\'\'}'\")"
  # 새 창은 이 Git Bash 의 환경변수를 물려받는다 → 경로 변환 변수를 지우고 PATH 를 Windows 값으로 되돌린다 (curl 오류 23 방지)
  local clean="Remove-Item Env:MSYS2_ARG_CONV_EXCL, Env:MSYSTEM -ErrorAction SilentlyContinue"$'\n'"\$env:PATH = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')"
  enc="$(printf '%s\n%s' "$clean" "$ps" | iconv -f UTF-8 -t UTF-16LE | base64 -w0)" || die "새 창 명령을 만들지 못했습니다"
  MSYS2_ARG_CONV_EXCL='*' wt.exe -d "$dirw" --title "issue-$2" powershell -NoExit -EncodedCommand "$enc" || die "새 창을 열지 못했습니다 (wt.exe)"
  echo "새 창에서 AI 세션을 열었습니다: issue-$2 ($dirw)"
}

# 작업지시서 (레포 밖 · 이 PC 경로). 요구사항 · 지침은 복사하지 않고 정본(GitHub 이슈 · 원래 레포 폴더)을 가리킨다.
write_handoff() {
  cat > "$HF" <<EOF
# 작업지시서 — 이슈 #$N $ITITLE

## 1. 기준 (복사본이 아니라 정본을 본다)
- 요구사항: GitHub 이슈 #$N 본문 + 댓글 — \`gh issue view $N --comments\`
  이슈 본문은 고치지 않는다. 추가 · 변경 사항은 댓글.
- 지침: 원래 레포 폴더의 AGENTS.md · docs/ai-work-guide.md (형상관리 작업 전 읽음).
  작업 폴더의 지침이 원래 레포 폴더 것과 다르면 원래 레포 폴더 것을 따른다.

## 2. 경로 (이 PC)
- 원래 레포 폴더: $(winpath "$MAIN")
- 작업 폴더: $(winpath "$DIR")
- 브랜치: $B (origin/prod @ $BASE_SHA 에서 시작)

## 3. 현재 상태
- $1

## 4. 다음 할 일
1. 1장의 지침과 이슈 #$N 본문 · 댓글을 읽는다.
2. 요구사항 · 완료 조건 · 바꿀 파일(예상) · 진행 상태를 짧게 정리해 보고하고 멈춘다. 개발 · 커밋 · push · PR 은 지시받을 때만.

## 5. 이 문서 갱신 (AI)
- 세션을 끝내거나 다른 창 · 세션으로 넘기기 전에 3장(한 일 · 커밋 여부 · 확인 결과 · 결정 대기)과 4장(다음 할 일)을 고친다.
- 중요한 결정은 이슈 #$N 댓글로도 남긴다 (이 파일은 이 PC에만 있다).
EOF
  echo "작업지시서: $(winpath "$HF")"
}

if [ "$MODE" = open ]; then
  git worktree prune 2>/dev/null
  git fetch --quiet origin 2>/dev/null && sync_main
  DIR="$WTBASE/$N"; B=""
  if [ ! -d "$DIR" ]; then
    B="$(git for-each-ref --format='%(refname:short)' "refs/heads/issue/$N-*" | head -1)"
    if [ -z "$B" ]; then
      git fetch --quiet origin 2>/dev/null
      B="$(git for-each-ref --format='%(refname:short)' "refs/remotes/origin/issue/$N-*" | head -1)"; B="${B#origin/}"
      [ -n "$B" ] || die "#$N 작업 폴더도 이슈 브랜치도 없습니다 — start.sh $N <요약> 으로 시작하세요" 1
      git branch --quiet --track "$B" "origin/$B" || die "브랜치를 가져오지 못했습니다: $B"
    fi
    if [ "$DRY" = 1 ]; then echo "[--dry-run] 작업 폴더 다시 만듦: $DIR ← $B"
    else mkdir -p "$WTBASE"; git worktree add --quiet "$DIR" "$B" || die "작업 폴더를 다시 만들지 못했습니다: $DIR"; echo "작업 폴더를 다시 만들었습니다: $(winpath "$DIR") ← $B"; fi
  fi
  HF="$WTBASE/handoff-$N.md"
  if [ ! -f "$HF" ] && [ "$DRY" = 0 ]; then
    B="${B:-$(git -C "$DIR" branch --show-current)}"
    BASE_SHA="$(git merge-base "$B" origin/prod 2>/dev/null | cut -c1-9)"
    ITITLE="(제목 · 요구사항은 GitHub 이슈 #$N)"
    write_handoff "작업지시서가 없어 다시 만듦. 브랜치 커밋 $(git rev-list --count "origin/prod..$B" 2>/dev/null || echo '?')개 · 미커밋 변경 $(git -C "$DIR" status --porcelain | wc -l | tr -d ' ')건. 진행 내용은 이슈 #$N 댓글 · git log 로 확인."
  fi
  open_session "$DIR" "$N" "$(winpath "$HF") 작업지시서를 다시 읽고(3장 · 4장 갱신분 포함) 4장 「다음 할 일」을 진행해"
  exit 0
fi

git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
git rev-parse --verify --quiet origin/prod >/dev/null || die "origin/prod 를 찾을 수 없습니다"
BASE_SHA="$(git rev-parse --short=9 origin/prod)"
sync_main
if [ "$WT" = 0 ] && [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  die "이 폴더에 커밋하지 않은 변경이 있습니다 — 작업 폴더(worktree)로 시작하거나 정리 후 다시" 1
fi

if [ "$DRY" = 1 ]; then
  NN="$([ "$N" = new ] && echo '<번호>' || echo "$N")"
  echo "[--dry-run] 이슈: $([ "$N" = new ] && echo "새로 만듦 「$TITLE」" || echo "#$N")"
  echo "브랜치: issue/$NN-$SLUG ← origin/prod @ $BASE_SHA"
  [ "$WT" = 1 ] && echo "작업 폴더: $WTBASE/$NN" || echo "작업 폴더: 만들지 않음 (이 폴더에서 브랜치 전환)"
  echo "작업지시서: $WTBASE/handoff-$NN.md"
  exit 0
fi

# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
gh_auth_check || exit 2
gh_need_perm write "이슈 · 브랜치 생성" || exit 2

# ---- 1. 이슈 ----
if [ "$N" = new ]; then
  URL="$(gh_ issue create --title "$TITLE" --body-file "$BODY")" || die "이슈를 만들지 못했습니다"
  N="${URL##*/}"; ITITLE="$TITLE"; echo "이슈 #$N 생성: $TITLE"
else
  ST="$(gh_ issue view "$N" --json state,title --jq '.state + "\t" + .title')" || die "이슈 #$N 을 읽지 못했습니다"
  [ "${ST%%$'\t'*}" = OPEN ] || die "이슈 #$N 이 열려 있지 않습니다 (${ST%%$'\t'*})" 1
  ITITLE="${ST#*$'\t'}"; echo "이슈 #$N: $ITITLE"
fi
B="issue/$N-$SLUG"

# ---- 2. 브랜치 · 작업 폴더 ----
[ -z "$(git ls-remote --heads origin "refs/heads/issue/$N-*")" ] || die "원격에 #$N 이슈 브랜치가 이미 있습니다: $(git ls-remote --heads origin "refs/heads/issue/$N-*" | sed 's#.*refs/heads/##' | tr '\n' ' ')" 1
git rev-parse --verify --quiet "refs/heads/$B" >/dev/null && die "로컬에 $B 브랜치가 이미 있습니다" 1
if [ "$WT" = 1 ]; then
  DIR="$WTBASE/$N"
  [ ! -e "$DIR" ] || die "작업 폴더가 이미 있습니다: $DIR" 1
  mkdir -p "$WTBASE" || die "작업 폴더 위치를 만들 수 없습니다: $WTBASE"
  git worktree add --quiet --no-track -b "$B" "$DIR" origin/prod || die "작업 폴더 생성 실패"
else
  DIR="$(git rev-parse --show-toplevel)"
  git switch --quiet --no-track -c "$B" origin/prod || die "브랜치 생성 실패"
fi
git -C "$DIR" push --quiet -u origin "$B" 2>/dev/null || die "push 실패: $B"
echo "브랜치 $B ← origin/prod @ $BASE_SHA · push 완료"

# ---- 3. 이슈 댓글 ----
gh_ issue comment "$N" --body "작업 시작 — 브랜치 \`$B\` (origin/prod @ $BASE_SHA)" >/dev/null || echo "주의: 이슈 댓글 실패" >&2

# ---- 4. 작업지시서 ----
HF="$WTBASE/handoff-$N.md"; mkdir -p "$WTBASE"
if [ -e "$HF" ]; then echo "작업지시서가 이미 있어 그대로 둡니다: $(winpath "$HF")"
else write_handoff "작업 시작. 아직 변경 없음."; fi

echo
echo "작업 폴더: $(winpath "$DIR")"
open_session "$DIR" "$N" "$(winpath "$HF") 작업지시서를 읽고 4장 「다음 할 일」을 진행해"
echo "이어서 열 때: bash scripts/start.sh open $N"
exit 0
