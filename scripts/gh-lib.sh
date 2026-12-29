#!/usr/bin/env bash
# GitHub 공통 도우미 — start.sh · pr.sh · release.sh · review.sh 가 source 로 불러 쓴다 (직접 실행하지 않음).
# 인증은 사람이 한 번: gh auth login (브라우저) · 보드를 쓰면 gh auth refresh -s project.
# 토큰 값은 출력하지 않는다. AI가 대신 로그인하지 않는다.
# 종류: 안쪽

# 서명 줄 규칙 — 한 곳. 커밋 메시지 줄 머리가 공동 작성자 트레일러 · 생성 도구 표시 줄 · 🤖 이면 서명 줄(지침 1장 13).
# 혼입 검사 ⑥(check-mix.sh)과 작업 폴더의 commit-msg 훅이 같이 쓴다. (gh 가 없어도 쓰도록 맨 위에 둔다)
GH_SIGRE='^[[:space:]]*(co-authored-by:|(🤖[[:space:]]*)?generated (with|by)[[:space:]]|🤖)'
# gh_sig_lines — 표준입력의 커밋 메시지에서 서명 줄을 출력한다. 있으면 0 · 없으면 1
gh_sig_lines() { grep -iE "$GH_SIGRE"; }

# ---- 작업 폴더 자리 (#471) — start.sh · thread.sh · pc-check.sh · 아래 gh_wt_guard · gh_issue_cleanup 이 같이 쓴다 (gh 가 없어도 쓰도록 위에 둔다)
#   gh_wt_base <원래 레포 폴더> — 이 레포의 작업 폴더 자리를 출력
#     WORKTREE_DIR > git config ax.worktreeDir > 기존 이슈 작업 폴더(<자리>/<번호>)에서 역추적 > <원래 레포 폴더 옆>/ax-wt
#   역추적한 자리가 둘 이상이면 고르지 않고 1 (stderr 에 후보 · 정하는 명령)
gh_wt_base() {
  local main="$1" v d found=()
  if [ -n "${WORKTREE_DIR:-}" ]; then printf '%s\n' "$WORKTREE_DIR"; return 0; fi
  v="$(git -C "$main" config --type=path --get ax.worktreeDir 2>/dev/null)"
  if [ -n "$v" ]; then
    v="${v//\\//}"
    case "$v" in /*|[A-Za-z]:*) ;; *) v="$main/$v" ;; esac
    gh_path "$v"; return 0
  fi
  # 폴더 이름 = 그 폴더 브랜치의 이슈 번호인 것만 (해결 폴더 .conflict/<대상> · 임시 검사 폴더는 세지 않음) · conflict/ 로 바꿔 둔 이슈 폴더도 인정
  mapfile -t found < <(git -C "$main" worktree list --porcelain 2>/dev/null \
    | awk '/^worktree /{w=substr($0,10)} /^branch refs\/heads\/(issue|conflict|hotfix)\/[0-9]+-/{n=$2; sub(/^refs\/heads\/[a-z]+\//,"",n); sub(/-.*/,"",n); m=split(w,a,"/"); if (a[m]==n) { sub(/\/[^\/]*$/,"",w); print w } }' \
    | sort -u | while IFS= read -r d; do [ ! -d "$d" ] || gh_path "$d"; done)
  case "${#found[@]}" in
    0) printf '%s\n' "$(dirname "$main")/ax-wt" ;;
    1) printf '%s\n' "${found[0]}" ;;
    *) printf 'ERROR: 이 레포의 이슈 작업 폴더 자리가 둘 이상이라 고르지 않습니다: %s\n  하나를 정해 다시 실행: git -C "%s" config ax.worktreeDir "<작업 폴더 자리>"  (한 번만이면 WORKTREE_DIR=<자리>)\n' "${found[*]}" "$main" >&2; return 1 ;;
  esac
}
# 경로 표기(C:/ · /c/)를 같게 — 폴더가 있으면 pwd 표기, 없으면 그대로
gh_path() { ( cd "$1" 2>/dev/null && pwd ) || printf '%s\n' "$1"; }
# gh_wt_base_save <원래 레포 폴더> <자리> — 설정(.git/config · 커밋 안 됨 · 작업 폴더끼리 공유)이 없을 때만 남긴다
gh_wt_base_save() {
  [ -z "$(git -C "$1" config --get ax.worktreeDir 2>/dev/null)" ] && [ -d "$2" ] || return 0
  git -C "$1" config ax.worktreeDir "$(gh_path "$2")" 2>/dev/null \
    && echo "작업 폴더 자리를 이 레포 설정(ax.worktreeDir)에 저장: $(gh_path "$2")  (바꾸기: git config ax.worktreeDir <자리>)"
  return 0
}
# gh_wt_foreign <자리> <원래 레포 폴더> — 그 자리에 다른 레포의 작업 폴더가 있으면 「<폴더><탭><그 origin><탭><지금 origin>」 출력 · 0, 없으면 1
# 폴더마다 git 을 부르지 않는다 — 작업 폴더의 .git 파일(「gitdir: <레포>/.git/worktrees/<이름>」)을 bash 로 읽어 지금 레포의 git 공용 폴더와 비교하고,
# 다를 때만 origin 을 확인한다 (같은 origin 의 다른 클론은 통과).
gh_repo_key() { local u; u="$(git -C "$1" remote get-url origin 2>/dev/null)" || return 1; u="${u%/}"; printf '%s' "${u%.git}" | tr 'A-Z' 'a-z'; }
gh_wt_foreign() {
  local base="$1" main="$2" d line mine="" other own
  own="$(git -C "$main" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 1
  own="${own,,}/worktrees/"
  for d in "$base"/[0-9]*/; do
    [ -e "$d.git" ] || continue
    line=""; [ ! -f "$d.git" ] || IFS= read -r line < "$d.git" || true
    line="${line%$'\r'}"; line="${line#gitdir: }"
    [[ "${line,,}" != "$own"* ]] || continue
    [ -n "$mine" ] || mine="$(gh_repo_key "$main")" || return 1
    other="$(gh_repo_key "$d")" || continue
    [ "$other" = "$mine" ] || { printf '%s\t%s\t%s\n' "${d%/}" "$other" "$mine"; return 0; }
  done
  return 1
}

# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; return 2 2>/dev/null || exit 2
fi

# gh 찾기 (Git Bash PATH 에 없으면 기본 설치 위치) · 시험 모드(GH_LIB_TEST=1 · tests/common.sh)는 확인하지 않고 PATH 의 gh(가짜)를 씀 (#448)
if command -v gh >/dev/null 2>&1 || [ "${GH_LIB_TEST:-0}" = 1 ]; then GH=gh
elif [ -x "/c/Program Files/GitHub CLI/gh.exe" ]; then GH="/c/Program Files/GitHub CLI/gh.exe"
else printf 'ERROR: gh(GitHub CLI) 가 없습니다 — 설치 후 사람이 gh auth login\n' >&2; return 2 2>/dev/null || exit 2
fi
# gh 가 붙이는 안내(hint) 문구는 걸러 낸다 (오류 메시지는 그대로)
# stderr 는 동기 파이프로 거른다 — 프로세스 치환(2> >(grep …))은 함수가 돌아온 뒤에도 거르는 쪽이 더 돌아, 호출 쪽이 `2>파일` 로 받은 오류를 바로 읽으면 비어 있을 수 있었다(#1037).
# 파이프라인은 grep 이 끝나야 끝나므로 돌아올 때 오류 출력이 다 쓰여 있다 · 임시 파일 없음 · stdout 은 fd 3 으로 돌려 그대로 · 종료 코드는 gh 의 것 · 걸러 낼 줄이 없어 grep 이 1 을 내도 `|| true` 라 set -e 호출자가 멈추지 않음
gh_() { { "$GH" "$@" 2>&1 >&3 3>&- | { grep -vE '^hint:|gh event listen|^  - (It prints|Add `--timeout|Events carry|It misses|See `gh event|Event subscriptions)' >&2 || true; }; return "${PIPESTATUS[0]}"; } 3>&1; }

# 한국 날짜 · 시각 (#828) — `date` 와 같은 인자를 받는다(예: kst_date +%F · kst_date -d "…" +%u).
# `TZ=Asia/Seoul` 은 시간대 자료가 없는 환경(Windows Git Bash)에서 UTC 로 계산돼 한국 00~09시에 하루가 밀리므로 POSIX 형식(KST-9)을 쓴다 — 자료가 있는 환경과 결과가 같다.
kst_date() { TZ=KST-9 date "$@"; }

gh_auth_check() {
  gh_ auth status >/dev/null 2>&1 || { printf 'ERROR: GitHub 로그인이 필요합니다 — 사람이 직접 실행: gh auth login\n' >&2; return 2; }
}

# origin 의 owner/repo
gh_repo() {
  local u; u="$(git remote get-url origin 2>/dev/null)" || return 2
  u="${u%.git}"; u="${u#*github.com[:/]}"; printf '%s' "$u"
}

# origin 의 위키 주소 — <origin 주소에서 .git 뗀 것>.wiki.git (https · ssh 모두). 레포 이름은 폴더 이름과 다를 수 있어 폴더로 짐작하지 않는다.
gh_wiki_url() {
  local u; u="$(git remote get-url origin 2>/dev/null)" || return 2
  printf '%s.wiki.git' "${u%.git}"
}

# 권한 확인 — gh_need_perm <write|maintain> [하는 일]
#   write    = 개발자 (이슈 · 브랜치 push · PR · dev 머지)
#   maintain = 릴리스 담당 (qa · prod 승인 · 머지 · QAS- / PROD- 태그 · Release)
# 권한이 모자라면 우회하지 않고 멈춘다(종료 코드 2). 최종 통제는 GitHub 설정(지침 8장)이 한다.
# 지금 계정의 레포 권한 한 단어 — admin · maintain · write · triage · read (#204 issues.sh 도 씀)
gh_perm() {
  local r; r="$(gh_repo)" || return 2
  gh_ api "repos/$r" --jq '.permissions | if .admin then "admin" elif .maintain then "maintain" elif .push then "write" elif .triage then "triage" else "read" end'
}
gh_need_perm() {
  local need="$1" what="${2:-이 작업}" p r
  r="$(gh_repo)" || { printf 'ERROR: origin 주소를 읽지 못했습니다\n' >&2; return 2; }
  p="$(gh_perm 2>/dev/null)" \
    || { printf 'ERROR: 레포 권한을 읽지 못했습니다 (gh api repos/%s)\n' "$r" >&2; return 2; }
  case "$need:$p" in
    write:write|write:maintain|write:admin|maintain:maintain|maintain:admin) return 0 ;;
  esac
  printf 'ERROR: %s 에는 %s 권한이 필요합니다 (지금 계정: %s) — %s\n' "$what" "$need" "$p" \
    "$([ "$need" = maintain ] && echo '릴리스 담당 계정으로 실행' || echo '레포 관리자에게 권한 요청')" >&2
  return 2
}

# 작업 폴더(git worktree) 확인 — conflict/ 브랜치를 지우는 머지 전에 (#100)
#   머지의 「브랜치 삭제」는 그 브랜치가 체크아웃된 작업 폴더까지 지울 수 있다(#87 · #95).
#   gh_wt_guard <check|plan> <지울 브랜치> [이슈 브랜치]   (check · plan 은 같은 판단 — plan 은 --dry-run 에서 부름)
#   conflict/… : 어느 작업 폴더에든 체크아웃돼 있으면 멈춤(1) + 되돌리는 명령 안내 (미커밋 변경이 있으면 「먼저 커밋 · 정리」)
#   그 밖의 브랜치 : 판단하지 않음(0) — prod 머지는 issue/… 브랜치 · 작업 폴더를 건드리지 않는다(#243 · 정리는 배포 완료 처리 3.14 의 gh_issue_cleanup)
#   체크아웃된 곳이 없으면 아무것도 출력하지 않고 0
gh_wt_guard() {
  local br="${2#origin/}" ib="${3:-}" main n wt b rc=0 base
  case "$br" in conflict/*) ;; *) return 0 ;; esac
  main="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
  # 이슈 작업 폴더 루트 — 경로 표기(C:/ · /c/)가 달라도 같게 보이도록 pwd 로 맞춤 (#434)
  base="$(gh_wt_base "$main")" && base="$(cd "$base" 2>/dev/null && pwd -P)" || base=""
  n="$(printf '%s' "$br" | sed -nE 's#^[a-z]+/([0-9]+)-.*#\1#p')"
  while IFS=$'\t' read -r wt b; do
    { [ "$b" = "refs/heads/$br" ] && [ -d "$wt" ]; } || continue
    printf 'ERROR: %s 가 작업 폴더에 체크아웃돼 있음: %s — 머지의 브랜치 삭제가 그 폴더를 지울 수 있어 머지하지 않고 멈춤\n' "$br" "$wt" >&2
    [ -z "$(git -C "$wt" status --porcelain 2>/dev/null | head -1)" ] \
      || printf '  먼저 커밋 · 정리: 그 폴더에 미커밋 변경이 있음 (git -C "%s" status)\n' "$wt" >&2
    if [ "$wt" = "$main" ] || { [ -n "$base" ] && [ "$(cd "$wt" 2>/dev/null && pwd -P)" = "$base/$n" ]; }; then
      printf '  되돌리기: git -C "%s" switch %s\n' "$wt" "${ib:-<이슈 브랜치>}" >&2
    else
      printf '  되돌리기: git worktree remove "%s"  (충돌은 이슈 작업 폴더 안 .conflict/<대상> 에서 풀고 PR 전에 지움 — 지침 3.15)\n' "$wt" >&2
    fi
    rc=1
  done < <(git worktree list --porcelain 2>/dev/null | awk '/^worktree /{w=substr($0,10)} /^branch /{print w "\t" substr($0,8)}')
  return "$rc"
}

# 브랜치가 체크아웃된 작업 폴더에 미커밋 변경이 있으면 경고만 (#243 · prod 머지는 멈추지 않고 진행)
#   gh_wt_dirty_warn <브랜치>   경고를 출력했으면 0 · 없으면 1
gh_wt_dirty_warn() {
  local br="${1#origin/}" wt b rc=1
  while IFS=$'\t' read -r wt b; do
    { [ "$b" = "refs/heads/$br" ] && [ -d "$wt" ]; } || continue
    [ -n "$(git -C "$wt" status --porcelain 2>/dev/null | head -1)" ] || continue
    printf '주의: %s 의 작업 폴더에 미커밋 변경이 있음: %s — 머지는 진행 (폴더 · 브랜치는 남음 · 배포 완료 처리 전에 커밋 · 정리 — 지침 3.14)\n' "$br" "$wt" >&2
    rc=0
  done < <(git worktree list --porcelain 2>/dev/null | awk '/^worktree /{w=substr($0,10)} /^branch /{print w "\t" substr($0,8)}')
  return "$rc"
}

# 배포 완료 처리(3.14) 뒤 이슈 정리 (#243) — gh_issue_cleanup <번호>   (issues.sh milestone close --yes 가 부름)
#   issue/<번호>-… 의 작업 폴더(git worktree remove) → 로컬 브랜치 → 원격 브랜치 → 작업지시서 · 첫 지시 파일 순으로 지운다.
#   작업지시서 · 첫 지시 파일 = 작업 폴더 상위(gh_wt_base)의 handoff-<번호>.md · first-<번호>.txt · prompt-<번호>.txt · launch-<번호>.sh (있는 것만)
#                                  + 스레드 파일 handoff-<번호>-t<k>.md (전부) · thread-<번호>/ 폴더 · 이슈 세션 결과물 폴더 out-<번호>/ (#974) — 다른 번호 파일은 남김
#   GH_CLEANUP_LOCAL_ONLY=1 이면 내 PC 것(작업 폴더 · 로컬 브랜치 · 번호 파일)만 지우고 원격 브랜치는 그대로(#816 · 개발자 정리)
#   그 이슈만 건너뛰고 1 — 지우기 전에 판단하므로 아무것도 지우지 않음(작업 폴더 삭제 실패만 예외):
#     브랜치(로컬 · 원격)에 origin/prod 에 없는 커밋(prod 에 머지 안 됨 · 단 prod 대비 바뀐 내용이 없는 되돌림은 정리 · #620) · 원격 브랜치를 읽지 못함 · 원래 레포 폴더에 체크아웃 ·
#     작업 폴더 안에 해결 폴더(worktree · .conflict/)가 남음 · 작업 폴더에 미커밋 변경 · 그 작업 폴더에서 실행 중 · git worktree remove 실패(잠김 · 열린 창) → 「이 폴더는 직접 지우세요: <경로>」
#     (잠김은 「그 폴더를 연 창을 닫고 같은 명령을 다시 실행」을 먼저 안내 · #254)
#   지울 것이 없으면 「정리할 것 없음」 · 0. 결과는 표준 출력 한 줄. origin/prod 는 부르는 쪽이 미리 받아 둔다.
gh_issue_cleanup() {
  local n="$1" r main here base wt b sha br f remote done_=() rb=() lb=() wts=()
  r="$(gh_repo)" || { printf '  #%s 정리 건너뜀 — origin 주소를 읽지 못함\n' "$n"; return 1; }
  main="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
  here="$(git rev-parse --show-toplevel 2>/dev/null)"
  base="$(gh_wt_base "$main")" || { printf '  #%s 정리 건너뜀 — 작업 폴더 자리를 정할 수 없음 (위 안내)\n' "$n"; return 1; }
  gh_wt_base_save "$main" "$base" >/dev/null   # 작업 폴더를 다 지운 뒤에도 같은 자리를 알도록 (#471)
  git rev-parse --verify --quiet origin/prod >/dev/null || { printf '  #%s 정리 건너뜀 — origin/prod 를 찾을 수 없음\n' "$n"; return 1; }
  mapfile -t lb < <(git for-each-ref --format='%(refname:short)' "refs/heads/issue/$n-*")
  remote="$(gh_ api "repos/$r/git/matching-refs/heads/issue/$n-" --jq '.[] | [(.ref | sub("^refs/heads/"; "")), .object.sha] | @tsv' 2>/dev/null)" \
    || { printf '  #%s 정리 건너뜀 — 원격 브랜치를 읽지 못함 (gh api)\n' "$n"; return 1; }
  # prod 에 머지되지 않은 커밋이 있으면 정리하지 않음 — 단 되돌림(커밋은 있는데 prod 대비 바뀐 내용 없음 · 지침 3.19)은 잃을 것이 없어 정리 (#620)
  for br in "${lb[@]}"; do
    git merge-base --is-ancestor "refs/heads/$br" origin/prod 2>/dev/null || git diff --quiet "origin/prod...refs/heads/$br" 2>/dev/null \
      || { printf '  #%s 정리 건너뜀 — %s 에 prod 에 머지되지 않은 커밋이 있음 (정리하지 않음)\n' "$n" "$br"; return 1; }
  done
  while IFS=$'\t' read -r br sha; do
    [ -n "$br" ] || continue
    git merge-base --is-ancestor "$sha" origin/prod 2>/dev/null || { git cat-file -e "$sha^{commit}" 2>/dev/null && git diff --quiet "origin/prod...$sha" 2>/dev/null; } \
      || { printf '  #%s 정리 건너뜀 — 원격 %s 에 prod 에 머지되지 않은 커밋이 있음(또는 확인 못 함) (정리하지 않음)\n' "$n" "$br"; return 1; }
    [ "${GH_CLEANUP_LOCAL_ONLY:-0}" = 1 ] || rb+=("$br")   # 내 PC 것만(#816 · 개발자) — 원격 브랜치는 지우지 않음 · prod 머지 판정은 위와 같음
  done <<< "$remote"
  # 작업 폴더 — 원래 레포 폴더 · 실행 중인 폴더 · 미커밋 변경이면 건너뜀
  while IFS=$'\t' read -r wt b; do
    case "$b" in "refs/heads/issue/$n-"*) ;; *) continue ;; esac
    [ -d "$wt" ] || continue
    if [ "$wt" = "$main" ]; then printf '  #%s 정리 건너뜀 — %s 가 원래 레포 폴더에 체크아웃돼 있음 (git -C "%s" switch prod 후 다시 완료 처리)\n' "$n" "${b#refs/heads/}" "$wt"; return 1; fi
    if [ "$wt" = "$here" ]; then printf '  #%s 정리 건너뜀 — 그 작업 폴더에서 실행 중 (원래 레포 폴더에서 실행). 이 폴더는 직접 지우세요: %s\n' "$n" "$wt"; return 1; fi
    if [ -n "$(git -C "$wt" status --porcelain 2>/dev/null | head -1)" ]; then
      printf '  #%s 정리 건너뜀 — 작업 폴더에 미커밋 변경이 있음. 이 폴더는 직접 지우세요: %s\n' "$n" "$wt"; return 1
    fi
    # 작업 폴더 안에 다른 worktree(충돌 해결 폴더 .conflict/<대상> · #260)가 남아 있으면 지우면 같이 지워지므로 건너뜀
    sub="$(git worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p' | grep -F -- "$wt/" | head -1)"
    if [ -n "$sub" ]; then printf '  #%s 정리 건너뜀 — 작업 폴더 안에 해결 폴더(worktree)가 남아 있음: %s (conflict-merge.sh %s <대상> --finish 또는 --abort 뒤 다시 완료 처리)
' "$n" "$sub" "$n"; return 1; fi
    wts+=("$wt")
  done < <(git worktree list --porcelain 2>/dev/null | awk '/^worktree /{w=substr($0,10)} /^branch /{print w "\t" substr($0,8)}')
  for wt in "${wts[@]}"; do
    git worktree remove "$wt" >/dev/null 2>&1
    if [ -d "$wt" ] || grep -qxF "worktree $wt" <<< "$(git worktree list --porcelain 2>/dev/null)"; then
      printf '  #%s 정리 건너뜀 — 작업 폴더를 지우지 못함(잠김 · 열린 창)%s. 그 폴더를 연 창(이슈 세션 · 셸)을 닫고 같은 명령을 다시 실행하세요 — 그래도 안 되면 이 폴더는 직접 지우세요: %s\n' "$n" \
        "$([ "${#done_[@]}" = 0 ] || printf ' · 지운 것: %s' "${done_[*]}")" "$wt"; return 1
    fi
    done_+=("작업 폴더 $wt")
  done
  for br in "${lb[@]}"; do
    git branch -D "$br" >/dev/null 2>&1 || { printf '  #%s 정리 중단 — 로컬 브랜치 %s 를 지우지 못함 (지운 것: %s)\n' "$n" "$br" "${done_[*]:-없음}"; return 1; }
    done_+=("로컬 브랜치 $br")
  done
  for br in "${rb[@]}"; do
    gh_ api -X DELETE "repos/$r/git/refs/heads/$br" >/dev/null 2>&1 \
      || { printf '  #%s 정리 중단 — 원격 브랜치 %s 를 지우지 못함 (지운 것: %s)\n' "$n" "$br" "${done_[*]:-없음}"; return 1; }
    done_+=("원격 브랜치 $br")
  done
  # 원격에서 지운(또는 이미 없는) 브랜치의 추적 ref 도 지움
  [ "${GH_CLEANUP_LOCAL_ONLY:-0}" = 1 ] || while read -r f; do [ -z "$f" ] || git update-ref -d "$f" 2>/dev/null || true; done < <(git for-each-ref --format='%(refname)' "refs/remotes/origin/issue/$n-*")
  for f in "handoff-$n.md" "first-$n.txt" "prompt-$n.txt" "launch-$n.sh"; do
    [ -f "$base/$f" ] || continue
    rm -f "$base/$f" && done_+=("$f")
  done
  # 스레드 파일 (thread.sh · 지침 3.17) — handoff-<번호>-t<k>.md 전부 · thread-<번호>/ 폴더
  for f in "$base/handoff-$n-t"*.md; do
    [ -f "$f" ] || continue
    case "${f##*/}" in "handoff-$n-t"[0-9]*.md) rm -f "$f" && done_+=("${f##*/}") ;; esac
  done
  [ ! -d "$base/thread-$n" ] || { rm -rf "${base:?}/thread-$n" && done_+=("thread-$n/"); }
  # 이슈 세션 결과물 폴더 (#974 · 지침 3.16-2) — <자리>/out-<번호>/ 하나만 · 없으면 아무것도 하지 않음
  [ ! -d "$base/out-$n" ] || { rm -rf "${base:?}/out-$n" && done_+=("out-$n/"); }
  if [ "${#done_[@]}" = 0 ]; then printf '  #%s 정리할 것 없음\n' "$n"
  else printf '  #%s 정리: %s\n' "$n" "$(printf '%s · ' "${done_[@]}" | sed 's/ · $//')"; fi
  return 0
}

# 함께 열린 PR 끼리 충돌 예고 (#92) — git_after_conflict <기준> <먼저 머지될 커밋> <나중 커밋>
#   기준에 「먼저」를 머지한 다음 「나중」을 머지하면 충돌하는지 모의 머지로 본다(브랜치 · ref 는 바꾸지 않음).
#   종료 코드: 0 충돌 · 1 충돌 없음 · 2 판단 못 함(먼저 것이 기준과 충돌 · 커밋 없음)
git_after_conflict() {
  local b="$1" a="$2" c="$3" t m
  t="$(git merge-tree --write-tree "$b" "$a" 2>/dev/null)" || return 2
  t="${t%%$'
'*}"
  m="$(git commit-tree "$t" -p "$b" -p "$a" -m "모의 머지" 2>/dev/null)" || return 2
  git merge-tree --write-tree --name-only "$m" "$c" >/dev/null 2>&1
  case $? in 1) return 0 ;; 0) return 1 ;; *) return 2 ;; esac
}

# 지금 origin/prod 와 충돌하는지 (#282) — git_prod_conflict <커밋>
#   origin/prod 에 그 커밋을 머지하면 충돌하는지 모의 머지로 본다(브랜치 · ref 는 바꾸지 않음).
#   종료 코드: 0 충돌 · 1 충돌 없음 · 2 판단 못 함(커밋 없음 · origin/prod 없음 · 조회 실패)
git_prod_conflict() {
  local c="$1"
  git rev-parse --verify --quiet origin/prod >/dev/null || return 2
  git cat-file -e "$c^{commit}" 2>/dev/null || return 2
  git merge-tree --write-tree --name-only origin/prod "$c" >/dev/null 2>&1
  case $? in 1) return 0 ;; 0) return 1 ;; *) return 2 ;; esac
}

# prod 에 머지됐지만 PROD- 태그가 없는 이슈 (#165) — 브리핑 참고용. 릴리스를 권하지 않는다(규칙은 그대로 · 운영 범위는 릴리스 담당이 정함).
#   gh_prod_untagged — 마지막 PROD- 태그 이후 origin/prod 에 들어온 이슈 번호를 「#1 #2」로 출력 (없거나 PROD- 태그가 아직 없으면 아무것도 출력하지 않음)
#   prod 로 머지된 이슈 = 커밋 제목이 #번호 로 시작하는 비머지 커밋. 원격은 origin 의 prod · 태그를 본다(로컬 태그가 없으면 가져옴).
gh_prod_untagged() {
  local last
  git fetch --quiet origin prod 2>/dev/null || true
  git rev-parse --verify --quiet origin/prod >/dev/null || return 0
  last="$(git ls-remote --tags --refs origin 'refs/tags/PROD-*' 2>/dev/null | sed 's#.*refs/tags/##' | grep -E '^PROD-[0-9]{8}-[0-9]{2}$' | sort | tail -1)"
  [ -n "$last" ] || return 0
  git rev-parse --verify --quiet "refs/tags/$last" >/dev/null || git fetch --quiet origin "refs/tags/$last:refs/tags/$last" 2>/dev/null || return 0
  git log --no-merges --format=%s "$last..origin/prod" | grep -oE '^#[0-9]+' | sort -u -t'#' -k2,2n | tr '\n' ' ' | sed 's/ $//' || true
}

# ---- AI 도구 변경 판정 (#327 · 지침 3.4-7) ----
# 바뀐 파일이 모두 AGENTS.md · README.md · docs/** · scripts/** (scripts/build.sh 제외) · .github/ISSUE_TEMPLATE/** · .github/pull_request_template.md 인 이슈 = 「AI 도구 변경」.
# 앱 파일(backend · frontend · 설정 · 마이그레이션 · scripts/build.sh 등)이 하나라도 섞이면 일반 이슈. 이 한 곳이 판정의 전부다.
#   tool_only_files          — 표준 입력의 파일 경로(줄마다 하나)가 모두 AI 도구 파일이고 하나 이상이면 0 · 아니면 1.
#                              1 이면 TOOL_WHY 에 이유(처음 걸린 파일)를 남긴다.
#   is_tool_only <브랜치> [기준] — origin/<브랜치> 가 기준(기본 origin/prod)과 다른 파일로 판정 (merge-base 기준 · 이슈 브랜치 자기 변경만)
#   tool_scripts_changed <브랜치> [기준] — 그 변경에 scripts/ 가 있으면 0
TOOL_WHY=""
tool_only_files() {
  local f n=0
  TOOL_WHY=""
  while IFS= read -r f; do
    f="${f%$'\r'}"; [ -n "$f" ] || continue
    n=$((n+1))
    case "$f" in
      scripts/build.sh) TOOL_WHY="scripts/build.sh 는 산출물을 만든다 — 일반 이슈"; return 1 ;;
      AGENTS.md|README.md|docs/*|scripts/*|.github/ISSUE_TEMPLATE/*|.github/pull_request_template.md) ;;
      *) TOOL_WHY="AI 도구 파일이 아닌 파일이 섞임: $f — 일반 이슈"; return 1 ;;
    esac
  done
  [ "$n" -gt 0 ] || { TOOL_WHY="바뀐 파일 없음 — 일반 이슈"; return 1; }
  return 0
}
# 판정의 종료 코드는 0 맞음 · 1 아님 · 2 확인 못 함(git 조회 실패) — 승인은 2 를 「아님」으로 넘기지 않고 멈춘다 (#502)
# --no-renames: 앱 파일을 docs/ 등으로 옮긴 변경은 원래 경로(삭제)도 본다
is_tool_only_ref() {   # 임의의 커밋 · ref (PR HEAD SHA 등)
  local l
  l="$(git diff --no-renames --name-only "${2:-origin/prod}...$1" 2>/dev/null)" || { TOOL_WHY="바뀐 파일 목록을 읽지 못함 (${2:-origin/prod}...$1)"; return 2; }
  tool_only_files <<< "$l"   # 파이프가 아니라 here-string — TOOL_WHY 가 부른 쪽에 남는다
}
is_tool_only() {
  local b="${1#origin/}" base="${2:-origin/prod}"
  git rev-parse --verify --quiet "origin/$b" >/dev/null || { TOOL_WHY="origin/$b 를 찾을 수 없음 — 일반 이슈"; return 1; }
  is_tool_only_ref "origin/$b" "$base"
}
# 목록을 다 받은 뒤 찾는다 — 「| grep -q」 는 큰 목록에서 SIGPIPE 로 「바뀌지 않음」이 됨 (#469)
tool_scripts_changed_ref() { local l; l="$(git diff --no-renames --name-only "${2:-origin/prod}...$1" 2>/dev/null)" || return 2; grep -q '^scripts/' <<< "$l"; }
tool_scripts_changed() { tool_scripts_changed_ref "origin/${1#origin/}" "${2:-origin/prod}"; }
# 스크립트 시험 결과 줄 확인 (#334) — PR 본문의 「스크립트 시험:」 줄은 한 형식만 받는다 (pr.sh 가 tool-tests.sh 결과로 직접 쓴다):
#   - 스크립트 시험: <묶음> 통과 N · 실패 M · 새 실패 K (기준 prod <커밋>)
#   형식이 아닌 줄(손으로 쓴 문장) · 통과 0 · 새 실패 K ≠ 0 이면 실패 — 기존 실패 M 은 허용(카드 「확인」에 그대로 보임). 줄이 하나도 없어도 실패.
#   tool_tests_ok <본문 텍스트>  — 0 통과 · 1 실패 (사유는 TOOL_TESTS_WHY)
TOOL_TESTS_RE='^(- )?스크립트 시험: ([a-z]+) 통과 ([0-9]+) · 실패 ([0-9]+) · 새 실패 ([0-9]+) \(기준 prod ([0-9a-f]{7,40})\)$'
tool_tests_ok() {
  local line n=0
  TOOL_TESTS_WHY=""
  while IFS= read -r line; do
    line="${line%$'\r'}"
    n=$((n+1))
    if ! [[ "$line" =~ $TOOL_TESTS_RE ]]; then TOOL_TESTS_WHY="형식이 아닌 줄: $line"; return 1; fi
    [ "${BASH_REMATCH[3]}" -ge 1 ] || { TOOL_TESTS_WHY="통과 0 — 묶음이 돌지 않음: ${BASH_REMATCH[2]}"; return 1; }
    [ "${BASH_REMATCH[5]}" = 0 ] || { TOOL_TESTS_WHY="새 실패 ${BASH_REMATCH[5]} — ${BASH_REMATCH[2]} 묶음"; return 1; }
  done < <(printf '%s\n' "$1" | grep '^\(- \)\{0,1\}스크립트 시험:')
  [ "$n" -gt 0 ] || { TOOL_TESTS_WHY="「스크립트 시험:」 줄이 없음"; return 1; }
  return 0
}
# prod 에 들어간 이슈가 AI 도구 변경이었는지 (이슈 브랜치가 이미 지워졌어도 판정) — prod 에 머지된 「#<번호> …」 비머지 커밋들의 파일로 본다
#   issue_tool_only_in_prod <번호> [<범위 시작 — 이 커밋 · 태그 뒤만>]   0 AI 도구 변경 · 1 아님(또는 커밋 없음 — TOOL_WHY)
issue_tool_only_in_prod() {
  local n="$1" from="${2:-}" c cs=()
  while IFS= read -r c; do [ -n "$c" ] && cs+=("$c"); done < <(git log --no-merges --format='%H %s' "${from:+$from..}origin/prod" 2>/dev/null | awk -v p="#$n " 'index($0, " " p) == 41 { print $1 }')
  [ "${#cs[@]}" -gt 0 ] || { TOOL_WHY="prod 에 #$n 커밋 없음 — 일반 이슈"; return 1; }
  tool_only_files < <(for c in "${cs[@]}"; do git show --no-renames --name-only --format= "$c"; done)
}

# prod 에 커밋은 있으나 되돌려져 내용이 빠진 이슈인지 (#842 · 지침 3.19 되돌림 판정과 같은 뜻 — prod 안에서 본다)
#   검수 릴리스(#975)도 같은 함수를 쓴다 — 범위 시작 = prod 와 기준 커밋(qa)의 merge-base · 범위 끝 = 기준 커밋(qa)
#   issue_reverted_in_prod <번호> [<범위 시작 — 이 태그 뒤만>] [<범위 끝 · 기본 origin/prod>]   0 되돌려짐 · 1 아님(커밋 없음 · 내용 남음 · 일부만 되돌림 · 판정 불가 — 멈추는 쪽)
#   둘 다 맞아야 한다 — ① 범위 안에 제목에 「#<번호>」와 「되돌」이 함께 적힌 커밋이 있다(되돌렸다는 기록)
#   ② 「#<번호> 」로 시작하는 비머지 커밋들이 더하거나 지운 줄(비어 있지 않고 글자가 있는 줄)이 하나도, 범위 시작 → 끝의 같은 파일 변경에 같은 방향으로 남아 있지 않다.
#   일부라도 남았거나 · 줄이 없어 판단할 수 없으면 1. (파일을 통째로 비교하면 같은 파일을 고친 다른 이슈 때문에 되돌려져도 차이가 남아 줄 단위로 본다)
_diff_lines() {   # 표준입력 = git diff -U0 → 「<+|->\t<파일>\t<줄>」 (공백 정리 · 6자 이상 · 글자가 있는 줄만)
  awk 'BEGIN{h=0} /^diff --git /{h=0; f=$0; sub(/^diff --git a\/.* b\//,"",f); next} /^@@/{h=1; next}
       h && /^[+-]/ { s=substr($0,1,1); l=substr($0,2); gsub(/^[ \t]+|[ \t\r]+$/,"",l); if (length(l)>=6 && l ~ /[[:alnum:]가-힣]/) print s "\t" f "\t" l }'
}
issue_reverted_in_prod() {
  local n="$1" from="${2:-}" to="${3:-origin/prod}" rng="${2:+$2..}${3:-origin/prod}" base c fs=() cs=() own dif
  base="$(git log --no-merges --format='%s' "$rng" 2>/dev/null | grep -E "(^|[^0-9])#$n([^0-9]|$)")"; grep -q '되돌' <<< "$base" || return 1   # 변수에 받은 뒤 판정 — | grep -q 는 pipefail 에서 SIGPIPE 로 거짓(#469 · #1245)
  while IFS= read -r c; do [ -n "$c" ] && cs+=("$c"); done < <(git log --no-merges --format='%H %s' "$rng" 2>/dev/null | awk -v p="#$n " 'index($0, " " p) == 41 { print $1 }')
  [ "${#cs[@]}" -gt 0 ] || return 1
  while IFS= read -r c; do [ -n "$c" ] && fs+=("$c"); done < <(for c in "${cs[@]}"; do git show --no-renames --name-only --format= "$c"; done | sort -u)
  [ "${#fs[@]}" -gt 0 ] || return 1
  if [ -n "$from" ]; then base="$(git rev-parse --verify --quiet "$from^{commit}")" || return 1
  else base="$(git hash-object -t tree /dev/null)"; git cat-file -e "$base" 2>/dev/null || base="$(git mktree </dev/null)"; fi
  own="$(for c in "${cs[@]}"; do git diff -U0 --no-renames "$c^" "$c" 2>/dev/null; done | _diff_lines | sort -u)"
  [ -n "$own" ] || return 1
  dif="$(git diff -U0 --no-renames "$base" "$to" -- "${fs[@]}" 2>/dev/null | _diff_lines | sort -u)"
  [ -z "$(comm -12 <(printf '%s\n' "$own") <(printf '%s\n' "$dif"))" ]
}

# ---------------------------------------------------------------- 커밋 · 머지 단계 막기 (#343)

# gh_merge_msg <PR 번호> <대상 브랜치> <이슈 번호> — gh pr merge 에 줄 --subject · --body (배열 GH_MERGE_MSG 에 담음)
# GitHub 기본 메시지는 「Merge pull request #N from …/<브랜치>」 + 빈 줄 + PR 제목이라, 브랜치 이름 끝 키워드(…-fix)와 다음 줄의 #번호가
# 이어져 「fix #번호」로 읽힐 수 있다(#334). 브랜치 이름 · PR 제목 없이 쓴다.
gh_merge_msg() {
  GH_MERGE_MSG=(--subject "Merge PR #$1 → $2" --body "$([ -n "${3:-}" ] && printf '연결 이슈: #%s' "$3" || printf '연결 이슈 없음')")
}

# gh_install_commit_hook <작업 폴더> — 그 작업 폴더에서만 서명 줄이 든 커밋을 거부하는 commit-msg 훅을 설치한다.
# 작업 폴더 전용 설정(extensions.worktreeConfig + core.hooksPath --worktree) — 원래 레포 폴더 · 다른 작업 폴더 · 사람 PC 전역 설정은 건드리지 않는다.
# 훅은 그 작업 폴더의 scripts/gh-lib.sh 규칙을 쓴다(없으면 통과). 설치하지 못하면 경고만(0 반환 아님 → 1).
gh_install_commit_hook() {
  local dir="$1" gd hd
  gd="$(git -C "$dir" rev-parse --absolute-git-dir 2>/dev/null)" || return 1
  hd="$gd/hooks"; mkdir -p "$hd" || return 1
  cat > "$hd/commit-msg" <<'HOOK'
#!/usr/bin/env bash
# 서명 줄 거부 (지침 1장 13 · 이슈 #343) — start.sh 가 이 작업 폴더에만 설치한 훅. 규칙은 scripts/gh-lib.sh 한 곳.
top="$(git rev-parse --show-toplevel 2>/dev/null)"
[ -f "$top/scripts/gh-lib.sh" ] || exit 0
hits="$(. "$top/scripts/gh-lib.sh" >/dev/null 2>&1; grep -v '^#' "$1" | gh_sig_lines)"
if [ -n "$hits" ]; then
  printf 'ERROR: 커밋 메시지에 서명 줄(공동 작성자 · 생성 도구 표시)이 있어 커밋하지 않음 — 이 줄을 빼고 다시 커밋 (AGENTS 8 · 지침 1장 13)\n' >&2
  printf '%s\n' "$hits" | sed 's/^/      /' >&2
  exit 1
fi
exit 0
HOOK
  chmod +x "$hd/commit-msg" 2>/dev/null
  git -C "$dir" config extensions.worktreeConfig true 2>/dev/null || return 1
  git -C "$dir" config --worktree core.hooksPath "$hd" 2>/dev/null || return 1
}

# ---------------------------------------------------------------- push 직전 막기 (#645 · #640-3)

# gh_prepush_check <원격 이름> — pre-push 훅의 규칙(한 곳). 표준입력 = git 이 주는 「<로컬 ref> <로컬 sha> <원격 ref> <원격 sha>」 줄들.
# 막는 것: ① 보호 브랜치(prod · qa · dev)로 가는 모든 push(삭제 포함) ② force(원격 커밋이 올리는 쪽의 조상이 아님 · 원격 커밋이 이 PC 에 없으면 알 수 없어 막음 → git fetch)
#          ③ 태그 삭제 ④ 이미 있는 원격 태그를 다른 커밋으로 이동.
# 통과: 이슈 · conflict · hotfix 브랜치 push(보호 아닌 브랜치 삭제 포함) · 새 태그 · 그 밖의 ref.
# 종료 코드: 0 통과 · 10 막음(그 밖의 코드는 규칙을 못 돌린 것 — 훅은 통과로 본다). 사유는 stderr. 푸는 길은 사람만 — 사람이 직접 git push --no-verify (README 「push 막기 풀기」 · AI 는 쓰지 않음).
gh_prepush_check() {
  local lref lsha rref rsha why blocked=0 zero='^0+$'
  while read -r lref lsha rref rsha; do
    [ -n "${rsha:-}" ] || continue
    why=""
    case "$rref" in
      refs/heads/prod|refs/heads/qa|refs/heads/dev) why="보호 브랜치(${rref#refs/heads/})에 직접 push — 모든 반영은 PR (지침 1장 3)" ;;
      refs/heads/*)
        if [[ ! $lsha =~ $zero && ! $rsha =~ $zero ]]; then
          if ! git cat-file -e "$rsha^{commit}" 2>/dev/null; then why="원격 ${rref#refs/heads/} 의 커밋이 이 PC 에 없어 force 인지 알 수 없음 — git fetch 한 뒤 다시 (지침 1장 4)"
          elif ! git merge-base --is-ancestor "$rsha" "$lsha" 2>/dev/null; then why="force push(원격 커밋이 올리는 쪽의 조상이 아님) (지침 1장 4)"; fi
        fi ;;
      refs/tags/*)
        if [[ $lsha =~ $zero ]]; then why="원격 태그 삭제 — 잘못 만든 태그는 새 번호로 다시 (지침 1장 5)"
        elif [[ ! $rsha =~ $zero && $lsha != "$rsha" ]]; then why="이미 있는 원격 태그를 다른 커밋으로 이동 — 새 번호로 다시 (지침 1장 5)"; fi ;;
    esac
    if [ -n "$why" ]; then blocked=1; printf 'ERROR: push 막음 — %s [%s]\n' "$why" "${rref}" >&2; fi
  done
  [ "$blocked" = 0 ] || { printf '       이 막기를 푸는 것은 사람만 한다 — README 「push 막기 풀기」 (AGENTS 「절대 하지 않는 것」)\n' >&2; return 10; }
  return 0
}

GH_PREPUSH_MARK='# ax-pre-push-hook'
# gh_prepush_hook_dir <폴더> — 그 폴더에서 git 이 훅을 찾는 자리(core.hooksPath 를 따름)
gh_prepush_hook_dir() {
  local h; h="$(git -C "$1" rev-parse --git-path hooks 2>/dev/null)" || return 1
  case "$h" in /*|[A-Za-z]:*) ;; *) h="$1/$h" ;; esac
  printf '%s\n' "$h"
}
# gh_prepush_installed <폴더> — 그 폴더의 pre-push 훅이 이 훅이면 0
gh_prepush_installed() {
  local hd; hd="$(gh_prepush_hook_dir "$1")" || return 1
  [ -f "$hd/pre-push" ] && grep -qF "$GH_PREPUSH_MARK" "$hd/pre-push"
}
# gh_install_prepush_hook <폴더> — 그 폴더(원래 레포 폴더 · 이슈 작업 폴더)에 pre-push 훅을 설치한다. 규칙은 그 폴더 scripts/gh-lib.sh 의 gh_prepush_check
# (없거나 못 읽으면 통과). 다른 pre-push 훅이 이미 있으면 덮어쓰지 않고 2. 설치하지 못하면 1. 사람 PC 전역 설정은 건드리지 않는다.
gh_install_prepush_hook() {
  local hd f; hd="$(gh_prepush_hook_dir "$1")" || return 1
  f="$hd/pre-push"
  if [ -f "$f" ] && ! grep -qF "$GH_PREPUSH_MARK" "$f"; then return 2; fi
  mkdir -p "$hd" || return 1
  cat > "$f" <<'HOOK'
#!/usr/bin/env bash
# ax-pre-push-hook — 보호 브랜치 · force · 태그 막기 (지침 1장 3 · 4 · 5 · 이슈 #645). 규칙은 scripts/gh-lib.sh 한 곳 · 못 읽으면 통과.
top="$(git rev-parse --show-toplevel 2>/dev/null)"
[ -f "$top/scripts/gh-lib.sh" ] || exit 0
( . "$top/scripts/gh-lib.sh" >/dev/null 2>&1 && type gh_prepush_check >/dev/null 2>&1 && gh_prepush_check "$1" )
[ "$?" = 10 ] && exit 1
exit 0
HOOK
  chmod +x "$f" 2>/dev/null
  return 0
}

# ---------------------------------------------------------------- 이슈 본문 해시 (#381)
# 이슈 세션이 읽은 본문(댓글 제외)의 해시를 레포의 git 공용 폴더에 둔다 — git 에 올라가지 않고, 작업 폴더 · 원래 레포 폴더 어디서 pr.sh 를 돌려도 같은 값.
#   body_hash_file <번호>            기록 파일 경로
#   body_hash <본문>                 해시 (줄 끝 CR · 끝 빈 줄 · 체크박스 체크 여부 「- [x]」 ↔ 「- [ ]」 는 무시)
#   body_hash_save <번호> <본문>     기록
#   body_fetch <번호>                지금 본문 (조회 실패 1)
#   body_check <번호>                0 그대로 · 기록 없음 · 조회 실패(둘 다 경고만) · 1 바뀜
body_hash_file() { printf '%s/issue-body/%s' "$(git rev-parse --path-format=absolute --git-common-dir)" "$1"; }
# 「에픽: #n」 줄(에픽 도구 #724 가 하위 본문 맨 위에 더함)은 해시에서 뺀다 — 그 줄이 생겨도 「이슈 본문이 바뀜」으로 멈추지 않게. 줄 바로 뒤의 빈 줄 하나도 뺀다.
body_hash_text() { printf '%s' "$1" | tr -d '\r' | sed 's/^\([[:space:]]*[-*+] \)\[[xX]\]/\1[ ]/'; }
body_hash() { printf '%s' "$(body_hash_text "$1" | awk '/^에픽:[[:space:]]*#[0-9]+[[:space:]]*$/ { sk = 1; next } sk && /^[[:space:]]*$/ { sk = 0; next } { sk = 0; print }')" | git hash-object --stdin; }
body_hash_legacy() { printf '%s' "$(body_hash_text "$1")" | git hash-object --stdin; }   # 에픽 줄을 빼기 전 방식 — 이미 기록된 해시와 맞춰 보는 용
body_hash_save() { local f; f="$(body_hash_file "$1")"; mkdir -p "$(dirname "$f")" && body_hash "$2" > "$f"; }
# 본문과 댓글을 한 번에 (#727) — 출력: 본문 · 「@@COMMENTS@@」 줄 · 댓글 한 줄씩(id 탭 날짜 탭 작성자 탭 본문 base64). 본문만 쓰는 쪽은 raw_body.
CMT_MARK='@@COMMENTS@@'
issue_raw() { gh_ issue view "$1" --json body,comments --jq '(.body // ""), "@@COMMENTS@@", (.comments[]? | [.id, .createdAt, (.author.login // "ghost"), (.body | @base64)] | @tsv)' 2>/dev/null; }
raw_body() { printf '%s\n' "$1" | awk '/^@@COMMENTS@@$/ { exit } { print }'; }
raw_rows() { printf '%s\n' "$1" | awk 'f && NF { print } /^@@COMMENTS@@$/ { f = 1 }'; }
body_fetch() { local r; r="$(issue_raw "$1")" || return 1; printf '%s' "$(raw_body "$r")"; }
body_check() {
  local n="$1" f cur raw rec rc=0
  f="$(body_hash_file "$n")"
  if [ ! -f "$f" ]; then echo "주의: #$n 이슈 본문 기록이 없어 본문이 바뀌었는지 보지 않고 진행 (이 기능 전에 연 작업 폴더 등 — bash scripts/start.sh ack $n 으로 기록)" >&2; return 0; fi
  if ! raw="$(issue_raw "$n")"; then echo "주의: #$n 이슈 본문을 확인하지 못함 — 바뀌었는지 모른 채 진행 · 댓글 확인 못 함" >&2; return 0; fi
  cur="$(raw_body "$raw")"
  rec="$(cat "$f")"
  [ "$(body_hash "$cur")" = "$rec" ] || [ "$(body_hash_legacy "$cur")" = "$rec" ] || rc=1
  comments_alert "$n" "$raw"   # 새 댓글은 알리기만 — 종료 코드를 바꾸지 않는다
  return "$rc"
}

# ---------------------------------------------------------------- 이슈 댓글 알림 (#727)
# 이슈마다 「마지막으로 본 댓글」을 git 공용 폴더의 issue-seen/<번호> 에 둔다(본문 해시 기록과 같은 자리 · git 에 올라가지 않음).
#   1째 줄: <댓글 id> <날짜>  (댓글이 없었으면 「- <그때 시각>」)      2째 줄(선택): <에픽 번호> <댓글 id> <날짜>
# 알리기만 하고 막지 않는다 · 댓글 내용을 판정하지 않는다 · 고쳐 쓴 옛 댓글은 새 댓글이 아니라 잡지 못한다(한계).
issue_seen_file() { printf '%s/issue-seen/%s' "${SEEN_BASE:-$(git rev-parse --path-format=absolute --git-common-dir)}" "$1"; }   # SEEN_BASE = 미리 구해 둔 git 공용 폴더(여러 이슈를 읽을 때 git 을 매번 부르지 않게 · #868)
issue_seen_line() { local f l i=0; f="$(issue_seen_file "$1")"; if [ -f "$f" ]; then while [ "$i" -lt "$2" ] && IFS= read -r l; do i=$((i+1)); done < "$f"; [ "$i" = "$2" ] && printf '%s' "${l//$'\r'/}"; fi; return 0; }   # issue_seen_line <번호> <줄>
issue_seen_save() { local f; f="$(issue_seen_file "$1")"; mkdir -p "$(dirname "$f")" && { printf '%s\n' "$2"; [ -z "${3:-}" ] || printf '%s\n' "$3"; } > "$f"; }   # issue_seen_save <번호> <1째 줄> [<2째 줄>]
# 스크립트가 남긴 댓글의 머리말 — 에픽 gather(#724) 와 새 댓글(#727)이 같은 목록을 쓴다. progress_comment = 진행 기록 · script_comment = 거기에 결정 · 범위 변경 · 댓글 확인.
progress_comment() {
  local f="${1%%$'\n'*}"   # 첫 줄(프로세스를 띄우지 않고 · #868)
  case "$1" in
    "작업 시작 — "*|"PR #"*|"검수 릴리스 "*|"prod 반영 완료"*|"운영 반영 완료"*|"마일스톤 변경:"*|"담당자 변경:"*) return 0 ;;
  esac
  [[ "$f" =~ ^#[0-9]+\ →\ (dev|qa|prod)\ (머지|취소) ]] && return 0
  [[ "$f" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ 완료\ 조건\ 체크 ]] && return 0
  return 1
}
script_comment() {
  local f="${1%%$'\n'*}"
  progress_comment "$1" && return 0
  [[ "$f" =~ ^(원래\ 세션\ 결정\ \(|[0-9]{4}-[0-9]{2}-[0-9]{2}\ (범위\ 변경|댓글\ 확인)) ]] && return 0
  return 1
}
# 마지막 댓글 「id 날짜」 (없으면 빈 값)
raw_last() { raw_rows "$1" | tail -1 | cut -f1,2 | tr '\t' ' '; }
raw_seen_line() { local l; l="$(raw_last "$1")"; printf '%s' "${l:-- $(date -u +%Y-%m-%dT%H:%M:%SZ)}"; }   # 기록할 1째 줄 — 댓글이 없으면 「- 지금 시각」
# comments_new <raw> <기준 id> <기준 날짜> [내 로그인] [확인 줄로 비우려면 1] — 기준 뒤의 사람 댓글을 「날짜 탭 작성자 탭 첫 줄」로 (판정은 comments_pick 한 곳 · #1245)
#   기준 앞 댓글은 풀지 않고, 남은 것은 awk 한 번으로 첫 줄만 푼다(댓글마다 프로세스를 띄우지 않음 — 댓글이 쌓여도 느려지지 않게). 기준 id 를 못 찾으면(지워짐) 날짜가 더 이른 것만 뺀다.
comments_new() {
  local dec
  dec="$(printf '%s\n' "$1" | LC_ALL=C awk -F'\t' -v sid="$2" -v sd="$3" '
    BEGIN { c = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"; for (i = 1; i <= 64; i++) v[substr(c, i, 1)] = i - 1 }
    function first_line(s,   n, i, a, b, d, e, x, t, out, cur, p, ln) {   # base64 → 첫 글자 있는 줄(앞 1000자만 풂)
      s = substr(s, 1, 1000); n = length(s); out = ""; cur = ""
      for (i = 1; i <= n; i += 4) {
        a = v[substr(s, i, 1)] + 0; b = v[substr(s, i + 1, 1)] + 0
        d = substr(s, i + 2, 1); e = substr(s, i + 3, 1)
        t = a * 4 + int(b / 16); cur = cur chr(t)
        if (d != "" && d != "=") { t = (b % 16) * 16 + int(v[d] / 4); cur = cur chr(t) }
        if (e != "" && e != "=" && d != "=") { t = (v[d] % 4) * 64 + v[e]; cur = cur chr(t) }
        while ((p = index(cur, "\n")) > 0) { ln = substr(cur, 1, p - 1); cur = substr(cur, p + 1); if (ln ~ /[^ \t\r]/) { out = ln; break } }
        if (out != "") break
      }
      if (out == "" && cur ~ /[^ \t\r\n]/) { split(cur, x, "\n"); out = x[1] }
      gsub(/[\r\t]/, " ", out); return out
    }
    function chr(n) { return n == 0 ? "" : sprintf("%c", n) }
    /^@@COMMENTS@@$/ { f = 1; next }
    f && NF { n++; id[n] = $1; dt[n] = $2; lg[n] = $3; b[n] = $4 }
    END {
      s = 0; if (sid != "" && sid != "-") for (k = 1; k <= n; k++) if (id[k] == sid) s = k
      for (k = 1; k <= n; k++) {
        if (s > 0) { if (k <= s) continue } else if ((dt[k] "") < (sd "")) continue
        print id[k] "\t" dt[k] "\t" lg[k] "\t" first_line(b[k])
      }
    }')"
  comments_pick "-" "" "${4:-}" "${5:-}" <<<"$dec"
}
# comments_pick <기준 id> <기준 날짜> [내 로그인] [확인 줄로 비우려면 1] — 표준입력 「id 탭 날짜 탭 작성자 탭 첫 줄」 중 새 사람 댓글만 「날짜 탭 작성자 탭 첫 줄」로.
#   기준 id 가 있으면 그 뒤 · 없으면(지워짐) 기준 날짜보다 이르지 않은 것 · 마지막 「YYYY-MM-DD 댓글 확인」 앞은 본 것 — 넷째 인자가 1 일 때만(카드 · 상황판) · 단 확인 줄과 같은 초의 것은 남김. 에픽 댓글은 여럿이 보므로 비우지 않고, pr.sh · start.sh next 알림은 전과 같게 둠
#   스크립트 댓글 · 내 댓글은 뺌. 프로세스를 띄우지 않는다(read -d '' · 입력은 한 번에 받음).
comments_pick() {
  local sid="$1" sd="$2" me="${3:-}" reset="${4:-}" id d lg first out="" res="" byid=0 NL=$'\n' TAB=$'\t' rows e k
  IFS= read -r -d '' rows || true
  case "$sid" in ""|-) ;; *) case "$NL$rows" in *"$NL$sid$TAB"*) byid=1 ;; esac ;; esac
  while IFS=$TAB read -r id d lg first; do
    [ -n "$id" ] || continue
    if [ "$byid" = 1 ]; then [ "$id" != "$sid" ] || { out=""; continue; }   # 기준 댓글까지는 본 것
    else [[ "$d" < "$sd" ]] && continue; fi                                  # 기준 id 를 못 찾으면(지워짐) 날짜가 더 이른 것만 뺌
    if [[ "$first" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ 댓글\ 확인 ]]; then
      if [ -n "$reset" ]; then   # 「댓글 확인」 앞은 본 것 — 확인 줄과 같은 초에 단 것은 못 봤을 수 있어 남김
        k=""; while IFS= read -r e; do [ -n "$e" ] && [ "${e%%$TAB*}" = "$d" ] && k="${k:+$k$NL}$e"; done <<<"$out"; out="$k"
      fi
      continue
    fi
    script_comment "$first" && continue
    [ -z "$me" ] || [ "$lg" != "$me" ] || continue
    out="${out:+$out$NL}$d$TAB$lg$TAB${first:0:120}"
  done <<<"$rows"
  while IFS=$TAB read -r d lg first; do [ -n "$d" ] && res="${res:+$res$NL}${d:0:10}$TAB$lg$TAB$first"; done <<<"$out"
  [ -z "$res" ] || printf '%s\n' "$res"
}
# comments_show <머리 말> <새 댓글 줄들> — 「🟡 새 댓글 N건 …」 + 댓글마다 날짜 · 작성자 · 첫 줄 (5건을 넘으면 「외 n건」)
comments_show() {
  local head="$1" rows="$2" n; n="$(printf '%s\n' "$rows" | grep -c .)"
  printf '🟡 새 댓글 %s건 — %s\n' "$n" "$head"
  printf '%s\n' "$rows" | head -5 | awk -F'\t' '{ printf "  - %s %s: %s\n", $1, $2, $3 }'
  [ "$n" -le 5 ] || printf '  외 %s건\n' "$((n - 5))"
}
# comments_alert <번호> <raw> — pr.sh 용: 기준이 있고 새 댓글이 있으면 알림만(기준을 옮기지 않음 · 멈추지 않음)
comments_alert() {
  local n="$1" raw="$2" l sid sd rows
  case "$raw" in *"$CMT_MARK"*) ;; *) return 0 ;; esac
  l="$(issue_seen_line "$n" 1)"; [ -n "$l" ] || return 0
  read -r sid sd <<<"$l"
  rows="$(comments_new "$raw" "$sid" "$sd")"; [ -n "$rows" ] || return 0
  comments_show "고치지 말고 원래 세션에 알릴 것 (이슈 #$n · 본문이 아니라 댓글 — 지침 3.16)" "$rows"
}
# comments_watch <번호> <댓글 줄들> <내 로그인> — 원래 세션용(#868): 기준 뒤의 사람 댓글을 「날짜 탭 작성자 탭 첫 줄」로. 기준은 옮기지 않는다(읽기만).
#   댓글 줄 = 「id 탭 날짜 탭 작성자 탭 첫 줄(글자 그대로)」 — 여러 이슈를 한 번에 읽는 조회(issues.sh)가 만든다. 프로세스를 거의 띄우지 않는다(이슈가 많아도 느려지지 않게).
#   기준 = issue-seen 과 마지막 「YYYY-MM-DD 댓글 확인」 댓글 중 늦은 것 · 내 댓글 · 스크립트 댓글은 뺌 · 기준 기록이 없는 이슈는 알리지 않음.
comments_watch() {
  local n="$1" rows="$2" me="$3" l sid="" sd=""
  l="$(issue_seen_line "$n" 1)"; [ -n "$l" ] || return 0
  read -r sid sd <<<"$l"
  comments_pick "$sid" "$sd" "$me" 1 <<<"$rows"
}
# comments_next <번호> <raw> — start.sh next 용: 알릴 글을 전역 CMT_OUT 에 두고 기준을 옮긴다(원래 세션이 봤다). 그 이슈의 에픽에 달린 새 댓글도 같이.
#   기준이 없으면(이 기능 전에 연 이슈) 「댓글 기준 없음 — 지금부터 봄」 으로 기록만 · 에픽 기준이 없으면 이슈 기준의 날짜 뒤 것만 · 조회가 실패하면 기준을 그대로 두고 「댓글 확인 못 함」.
CMT_OUT=""
comments_next() {
  local n="$1" raw="$2" l sid sd rows last ep eraw el e2 eid esd elast eline=""
  CMT_OUT=""
  case "$raw" in *"$CMT_MARK"*) ;; *) return 0 ;; esac
  last="$(raw_seen_line "$raw")"
  l="$(issue_seen_line "$n" 1)"; el="$(issue_seen_line "$n" 2)"
  if [ -z "$l" ]; then CMT_OUT="댓글 기준 없음 — 지금부터 봄 (이슈 #$n)"
  else
    read -r sid sd <<<"$l"
    rows="$(comments_new "$raw" "$sid" "$sd")"
    [ -z "$rows" ] || CMT_OUT="$(comments_show "이슈 #$n" "$rows")"
  fi
  ep="$(epic_of_body "$(raw_body "$raw")")" || true; eline="$el"
  if [ -n "$ep" ]; then
    if eraw="$(issue_raw "$ep")" && case "$eraw" in *"$CMT_MARK"*) true ;; *) false ;; esac; then
      elast="$(raw_seen_line "$eraw")"; eline="$ep $elast"
      read -r e2 eid esd <<<"$el"
      if [ "$e2" != "$ep" ]; then eid="-"; esd="${sd:-}"; fi   # 에픽 기준이 없으면 이슈 기준의 날짜 뒤 것만
      if [ -n "$esd" ]; then
        rows="$(comments_new "$eraw" "$eid" "$esd")"
        [ -z "$rows" ] || CMT_OUT="${CMT_OUT:+$CMT_OUT$'\n'}$(comments_show "에픽 #$ep" "$rows")"
      fi
    else CMT_OUT="${CMT_OUT:+$CMT_OUT$'\n'}댓글 확인 못 함 — 에픽 #$ep 조회 실패 (에픽 기준은 그대로)"; fi
  else eline=""
  fi
  issue_seen_save "$n" "$last" "$eline" 2>/dev/null || CMT_OUT="${CMT_OUT:+$CMT_OUT$'\n'}주의: 댓글 기준을 기록하지 못함"
}

# ---------------------------------------------------------------- 에픽 (#724)
#   epic_of_body <본문>                    본문 줄 「에픽: #n」 의 n (없으면 빈 값 · 1)
#   gh_sub_link <owner/repo> <에픽> <하위>  서비스의 하위 이슈 연결 — 보이기 전용이라 실패해도 일을 멈추지 않는다(0 연결됨 · 1 못 함 — 부르는 쪽이 알림)
epic_of_body() { local n; n="$(printf '%s\n' "$1" | tr -d '\r' | sed -n 's/^에픽:[[:space:]]*#\([0-9][0-9]*\)[[:space:]]*$/\1/p' | head -1)"; [ -n "$n" ] && printf '%s' "$n"; }
gh_sub_link() {
  local r="$1" e="$2" c="$3" id out
  id="$(gh_ api "repos/$r/issues/$c" --jq .id 2>/dev/null)" && [ -n "$id" ] || return 1
  out="$(gh_ api -X POST "repos/$r/issues/$e/sub_issues" -F "sub_issue_id=$id" 2>&1)" && return 0
  case "$out" in *"already"*|*"duplicate sub-issues"*) return 0 ;; esac
  return 1
}

# ---------------------------------------------------------------- 보드 (#642)
#   gh_board_move <이슈 번호> <칸 이름>   이슈가 올라 있는 보드의 「Status」 칸을 옮긴다 (예: In Progress · Done · 검수)
#   손으로 옮기지 않고 스크립트가 옮긴다. 막지 않는다 — 항상 0 을 돌려주고 결과 한 줄만 출력한다:
#     「보드 갱신 건너뜀(권한 없음)」 · 「보드에 없음 — 건너뜀」 · 「보드에 「<칸>」 칸 없음 — 건너뜀」 · 「보드 갱신 실패 — 건너뜀: …」
#   이슈를 보드에 넣지 않는다(보드 설정 · README). 보드 권한(토큰 범위 project)이 없으면 읽기부터 막혀 「권한 없음」으로 건너뛴다.
gh_board_move() {
  local num="$1" want="$2" repo own nm out err rc line item proj field opt
  repo="$(gh_repo 2>/dev/null)" || { echo "보드 갱신 건너뜀(origin 주소를 읽지 못함)"; return 0; }
  own="${repo%%/*}"; nm="${repo#*/}"
  err="$(mktemp 2>/dev/null)" || { echo "보드 갱신 건너뜀(임시 파일 실패)"; return 0; }
  out="$("$GH" api graphql -f own="$own" -f nm="$nm" -F num="$num" -f query='
    query($own:String!,$nm:String!,$num:Int!){repository(owner:$own,name:$nm){issue(number:$num){projectItems(first:20){nodes{id project{id field(name:"Status"){... on ProjectV2SingleSelectField{id options{id name}}}}}}}}}' \
    --jq '.data.repository.issue.projectItems.nodes[] | [.id, .project.id, (.project.field.id // ""), ((.project.field.options // [])[] | select(.name == "'"$want"'") | .id) // ""] | @tsv' 2>"$err")"; rc=$?
  if [ "$rc" != 0 ]; then
    if grep -qiE 'scope|INSUFFICIENT|FORBIDDEN|403|resource not accessible|permission' "$err"; then echo "보드 갱신 건너뜀(권한 없음)"
    else echo "보드 갱신 실패 — 건너뜀: $(head -1 "$err" | cut -c1-120)"; fi
    rm -f "$err"; return 0
  fi
  rm -f "$err"
  [ -n "$out" ] || { echo "보드에 없음 — 건너뜀"; return 0; }
  while IFS=$'\t' read -r item proj field opt; do
    [ -n "$item" ] || continue
    if [ -z "$field" ]; then echo "보드에 Status 칸 없음 — 건너뜀"; continue; fi
    if [ -z "$opt" ]; then echo "보드에 「$want」 칸 없음 — 건너뜀"; continue; fi
    if "$GH" api graphql -f proj="$proj" -f item="$item" -f field="$field" -f opt="$opt" -f query='
      mutation($proj:ID!,$item:ID!,$field:ID!,$opt:String!){updateProjectV2ItemFieldValue(input:{projectId:$proj,itemId:$item,fieldId:$field,value:{singleSelectOptionId:$opt}}){projectV2Item{id}}}' >/dev/null 2>&1; then
      echo "보드: #$num → $want"
    else echo "보드 갱신 실패 — 건너뜀(#$num → $want)"; fi
  done <<<"$out"
  return 0
}

# 보드 날짜 칸 (#809 · 로드맵 막대) — 상태 칸을 옮기는 자리에서 함께 부른다
#   gh_board_date <이슈 번호> <시작일|종료일> [채움|덮어씀]   이슈의 날짜 칸을 오늘(KST)로 쓴다
#   채움(기본)은 이미 값이 있으면 그대로 둔다(시작일) · 덮어씀은 늘 오늘로(종료일). 에픽 칸은 건드리지 않는다(로드맵 묶음 기간은 하위 이슈 날짜에서 나옴).
#   gh_board_move 와 같은 규칙 — 항상 0 · 결과 한 줄: 「보드 날짜 건너뜀(권한 없음)」 · 「보드에 없음 — 건너뜀」 · 「보드에 「<칸>」 칸 없음 — 건너뜀」 · 「보드 날짜 실패 — 건너뜀: …」
gh_board_date() {
  local num="$1" fld="$2" mode="${3:-채움}" repo own nm out err rc today item proj field cur
  repo="$(gh_repo 2>/dev/null)" || { echo "보드 날짜 건너뜀(origin 주소를 읽지 못함)"; return 0; }
  own="${repo%%/*}"; nm="${repo#*/}"; today="$(kst_date +%F)"
  err="$(mktemp 2>/dev/null)" || { echo "보드 날짜 건너뜀(임시 파일 실패)"; return 0; }
  out="$("$GH" api graphql -f own="$own" -f nm="$nm" -F num="$num" -f fld="$fld" -f query='
    query($own:String!,$nm:String!,$num:Int!,$fld:String!){repository(owner:$own,name:$nm){issue(number:$num){projectItems(first:20){nodes{id project{id field(name:$fld){... on ProjectV2Field{id dataType}}} fieldValueByName(name:$fld){... on ProjectV2ItemFieldDateValue{date}}}}}}}' \
    --jq '.data.repository.issue.projectItems.nodes[] | [.id, .project.id, (if .project.field.dataType == "DATE" then .project.field.id else "" end), (.fieldValueByName.date // "")] | @tsv' 2>"$err")"; rc=$?
  if [ "$rc" != 0 ]; then
    if grep -qiE 'scope|INSUFFICIENT|FORBIDDEN|403|resource not accessible|permission' "$err"; then echo "보드 날짜 건너뜀(권한 없음)"
    else echo "보드 날짜 실패 — 건너뜀: $(head -1 "$err" | cut -c1-120)"; fi
    rm -f "$err"; return 0
  fi
  rm -f "$err"
  [ -n "$out" ] || { echo "보드에 없음 — 건너뜀"; return 0; }
  while IFS=$'\t' read -r item proj field cur; do
    [ -n "$item" ] || continue
    if [ -z "$field" ]; then echo "보드에 「$fld」 칸 없음 — 건너뜀"; continue; fi
    if [ "$mode" = 채움 ] && [ -n "$cur" ]; then echo "보드: #$num $fld 이미 $cur — 그대로"; continue; fi
    if "$GH" api graphql -f proj="$proj" -f item="$item" -f field="$field" -f d="$today" -f query='
      mutation($proj:ID!,$item:ID!,$field:ID!,$d:Date!){updateProjectV2ItemFieldValue(input:{projectId:$proj,itemId:$item,fieldId:$field,value:{date:$d}}){projectV2Item{id}}}' >/dev/null 2>&1; then
      echo "보드: #$num $fld → $today"
    else echo "보드 날짜 실패 — 건너뜀(#$num $fld)"; fi
  done <<<"$out"
  return 0
}

# ---------------------------------------------------------------- 보드 찾기 · 에픽 넣기 (#815)
#   init.sh · epic.sh · issues.sh 가 같이 쓴다. 위의 gh_board_move · gh_board_date 와 별개다(건드리지 않음).
#   gh_board_linked   레포에 연결된 열린 진척 보드를 탭 줄로 출력한다
#                     「R<TAB>레포 id<TAB>소유자 id<TAB>소유자 로그인<TAB>소유자 종류」 한 줄 + 「P<TAB>보드 id<TAB>번호<TAB>주소<TAB>소유자 로그인<TAB>소유자 종류」 보드마다. 읽지 못하면 1(오류는 stderr)
gh_board_linked() {
  local repo own nm out
  repo="$(gh_repo 2>/dev/null)" || { echo "origin 주소를 읽지 못했습니다" >&2; return 1; }
  own="${repo%%/*}"; nm="${repo#*/}"
  out="$("$GH" api graphql -f own="$own" -f nm="$nm" -f query='query($own:String!,$nm:String!){repository(owner:$own,name:$nm){id owner{id login __typename} projectsV2(first:20){nodes{id number title closed url owner{__typename ... on User{login} ... on Organization{login}}}}}}' \
    --jq '.data.repository | "R\t\(.id)\t\(.owner.id)\t\(.owner.login)\t\(.owner.__typename)", (.projectsV2.nodes[] | select(.closed | not) | "P\t\(.id)\t\(.number)\t\(.url)\t\(.owner.login)\t\(.owner.__typename)")')" || return 1
  printf '%s\n' "$out" | tr -d '\r'
}
#   gh_board_add <이슈 번호>   그 이슈를 레포에 연결된 진척 보드에 넣는다(새 에픽 · 에픽으로 바꾼 이슈 — 사람 결정 2026-12-19). 이미 있으면 그대로.
#   막지 않는다 — 항상 0 · 결과 한 줄: 「보드: #n 넣음」 · 「보드: #n 이미 있음 — 그대로」 · 「보드에 넣기 건너뜀(<이유>)」(안 씀 · 권한 없음 · 연결된 보드 없음 · 둘 이상) · 「보드에 넣기 실패 — 건너뜀: …」
gh_board_add() {
  local num="$1" here dec err out repo own nm n pid have nid
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  dec="$(bash "$here/pc-check.sh" --decide BOARD 2>/dev/null)"
  [ "$dec" != "안 씀" ] || { echo "보드에 넣기 건너뜀(보드는 「안 씀」으로 정해져 있음)"; return 0; }
  err="$(mktemp 2>/dev/null)" || { echo "보드에 넣기 건너뜀(임시 파일 실패)"; return 0; }
  if ! out="$(gh_board_linked 2>"$err")"; then
    if grep -qiE 'scope|INSUFFICIENT|FORBIDDEN|403|resource not accessible|permission' "$err"; then echo "보드에 넣기 건너뜀(권한 없음)"
    else echo "보드에 넣기 건너뜀(보드를 읽지 못함: $(head -1 "$err" | cut -c1-100))"; fi
    rm -f "$err"; return 0
  fi
  n="$(printf '%s\n' "$out" | grep -c '^P')"
  if [ "$n" = 0 ]; then echo "보드에 넣기 건너뜀(연결된 보드 없음)"; rm -f "$err"; return 0; fi
  if [ "$n" != 1 ]; then echo "보드에 넣기 건너뜀(연결된 보드가 둘 이상 — 고르지 않음)"; rm -f "$err"; return 0; fi
  pid="$(printf '%s\n' "$out" | awk -F'\t' '$1 == "P" { print $2; exit }')"
  repo="$(gh_repo 2>/dev/null)"; own="${repo%%/*}"; nm="${repo#*/}"
  if ! have="$("$GH" api graphql -f own="$own" -f nm="$nm" -F num="$num" -f query='query($own:String!,$nm:String!,$num:Int!){repository(owner:$own,name:$nm){issue(number:$num){projectItems(first:20){nodes{project{id}}}}}}' \
      --jq '.data.repository.issue.projectItems.nodes[].project.id' 2>"$err")"; then
    echo "보드에 넣기 실패 — 건너뜀: $(head -1 "$err" | cut -c1-100)"; rm -f "$err"; return 0
  fi
  if grep -qxF -- "$pid" <<< "${have//$'\r'/}"; then echo "보드: #$num 이미 있음 — 그대로"; rm -f "$err"; return 0; fi
  nid="$("$GH" api "repos/$repo/issues/$num" --jq .node_id 2>"$err")" && [ -n "$nid" ] || { echo "보드에 넣기 실패 — 건너뜀(이슈 #$num 을 읽지 못함)"; rm -f "$err"; return 0; }
  if "$GH" api graphql -f p="$pid" -f c="$(printf '%s' "$nid" | tr -d '\r')" -f query='mutation($p:ID!,$c:ID!){addProjectV2ItemById(input:{projectId:$p,contentId:$c}){item{id}}}' >/dev/null 2>"$err"; then
    echo "보드: #$num 넣음"
  else echo "보드에 넣기 실패 — 건너뜀(#$num: $(head -1 "$err" | cut -c1-100))"; fi
  rm -f "$err"; return 0
}

# ---------------------------------------------------------------- 목록 쪽을 나란히 읽기 (issues.sh 상황판 · epic.sh · #890 · #1288)
#   gh_pages_par <경로(? 없이)> <state> <jq(항목마다)> — 부르는 쪽의 $TMP 를 쓴다 · 쪽 크기 PP(없으면 100) · PAR_ERR=1 이면 실패한 쪽의 오류를 stderr 에
#   번호 최댓값(이슈 · PR 번호는 한 줄로 셈)으로 쪽 수를 정한다(딱 떨어지면 한 쪽 더 — 읽는 사이 생긴 것에 밀린 마지막 줄을 놓치지 않게).
#   최댓값이나 한 쪽이라도 읽지 못하면 실패 — 일부만 받은 것을 「없음」으로 읽지 않는다 · 결과 순서는 순차 읽기와 같다
BODY_ROW='"B\t\(.number)\t\(.body // "" | gsub("\r"; "") | gsub("\n"; "\u001f"))"'   # 본문을 목록 응답에서 함께 받는 jq — 「B<TAB>번호<TAB>본문(줄바꿈 = \037)」
gh_pages_par() {
  local top pages i pp="${PP:-100}" pids=()
  top="$(gh_ api "$1?state=$2&per_page=1&page=1" --jq '.[0].number // 0' 2>/dev/null | head -1)" || { [ "${PAR_ERR:-0}" != 1 ] || echo "목록의 마지막 번호를 읽지 못함 ($1)" >&2; return 1; }
  top="${top%%$'\t'*}"; top="${top%$'\r'}"; [[ "$top" =~ ^[0-9]+$ ]] || return 1
  pages=$(( top / pp + 1 ))
  for ((i = 1; i <= pages; i++)); do
    ( gh_ api "$1?state=$2&per_page=$pp&page=$i" --jq ".[] | ($3)" > "$TMP/pg-$i" 2> "$TMP/pg-$i.err" || : > "$TMP/pg-$i.fail" ) & pids+=($!)
    [ $(( i % 8 )) != 0 ] || { wait "${pids[@]}"; pids=(); }   # 8쪽씩 — 번호가 커져도 한꺼번에 띄우는 조회는 늘지 않음(조회 제한)
  done
  [ "${#pids[@]}" = 0 ] || wait "${pids[@]}"
  for ((i = 1; i <= pages; i++)); do
    [ ! -e "$TMP/pg-$i.fail" ] || { [ "${PAR_ERR:-0}" != 1 ] || cat "$TMP/pg-$i.err" >&2; return 1; }
  done
  for ((i = 1; i <= pages; i++)); do cat "$TMP/pg-$i"; done
}

# ---- 앞 이슈 위에 이어 쌓기 (#1141 · 지침 3.2-3 · 4.1) ----
# 본문 「선행: #n」 에 적은 이슈의 브랜치만 혼입 검사에서 허용한다. 선행마다 그 이슈의 번호 · 그 이슈의 선행으로 같은 ① ~ ③ 을 통과해야 허용 집합에 넣는다(dev · qa 가 섞인 선행은 허용하지 않음).
# 실제로 이 브랜치에 그 선행 이슈의 커밋이 든 선행만 확인한다 — 브랜치가 아직 없거나(시작 전 · 이미 prod 에 들어가 지워짐) 이 브랜치가 받지 않은 선행은 허용할 것이 없을 뿐 실패가 아니다.
# 「대상에 있음」은 제목이 아니라 조상 관계로 본다(stack_pending). git log | grep -q 는 pipefail 아래에서 SIGPIPE 로 거짓이 되므로(#469) 출력을 변수에 받은 뒤 판정한다.
# stack_allow 가 채우는 전역: STACK_TIPS(허용한 선행 브랜치 끝 커밋 · 공백 구분) · STACK_INFO(「#n(커밋 k)」 목록) · STACK_ERR(실패 이유) · STACK_PRE(받은 선행 번호)
pre_numbers() {   # 표준입력 = 이슈 본문 → 「선행:」 줄의 번호(한 줄에 하나) — 첫 「선행:」 줄에서 바로 뒤에 이어지는 번호(#n, #m)만 읽고 뒤 설명은 무시한다(「선행: 없음 (참고 #n)」 은 선언이 아님) · issues.sh · review.sh 도 이 함수
  local body l rest
  body="$(tr -d '\r')"
  l="$(grep -m1 -E '^[[:space:]]*선행[[:space:]]*:' <<< "$body" || true)"
  [ -n "$l" ] || return 0
  rest="${l#*:}"
  # 「선행:」 바로 뒤에 이어지는 번호들만 읽는다 — 뒤의 설명(「#20 (설명)」 · 「#20 — 설명」 · 「#20.」)은 무시 · 「없음 (참고 #n)」 처럼 번호로 시작하지 않으면 선언이 아님
  printf '%s\n' "$rest" | { grep -oE '^[[:space:]]*(#[0-9]+([[:space:]]*(,|·)[[:space:]]*|[[:space:]]+)?)+' || true; } | { grep -oE '#[0-9]+' || true; } | tr -d '#' | sort -un
}
# ---- 한 번에 받아 계산하기 (#1246) ----
# 앞 이슈 확인은 git 을 커밋마다 묻지 않는다. 한 명령에서 (a) 이슈 브랜치 목록 (b) 기준 뒤의 커밋 관계(커밋 · 부모 · 제목)를 한 번씩만 받고(g_use), 조상 · 받은 앞 이슈 · 다른 이슈 커밋 · 시작점은 셸 안에서 계산한다.
# 표(G_*)에 없는 커밋 = 기준 안이다(이슈 브랜치에서 닿는 커밋은 기준 안이거나 표에 있다). 기준이 다르면(핫픽스) 그 기준으로 다시 받고, 브랜치 끝이 아닌 커밋(PR HEAD)은 표에 없을 때 그 커밋만 더 받는다(g_need). 하나씩 묻는 길은 남기지 않는다 — 두 벌이 되면 결과가 갈린다.
# 한 명령 안에서 나눠 쓰는 것은 받은 원자료(브랜치 목록 · 커밋 관계 · 이슈 본문)와 앞 이슈 확인 결과(stack_allow)뿐이다. 하위 셸끼리는 STACK_MEMO_DIR(명령의 임시 폴더) 파일로 나누고, 다 쓴 파일의 이름을 바꿔 두므로 쓰다 만 것은 읽히지 않는다.
# 실패(git · 본문 읽기)는 저장하지 않고 「확인 못 함」으로 끝낸다. 빈 목록은 git 이 성공했을 때만 「없음」이다(#1236).
declare -gA STACK_MEMO=() STACK_REVS=() G_PAR=() G_P1=() G_P2=() G_P3=() G_S=() G_IN=() G_LOADED=() G_REFSHA=() G_REACH=() STACK_BULK=()
declare -ga G_LIST=()
G_BASE="" G_REFS="" G_FPH="" G_FPOK=0 STACK_MEMO_VAL="" STACK_BULK_TRIED=0 G_SHA="" G_BR="" STACK_REV="" STACK_PREV=""
stack_memo_file() { local k="${1//[^A-Za-z0-9._-]/_}"; printf '%s/%s' "${STACK_MEMO_DIR:-}" "${k:0:200}"; }
stack_memo_get() {   # stack_memo_get <키> → STACK_MEMO_VAL · 0 있음 · 1 없음
  local f
  if [ -n "${STACK_MEMO[$1]+x}" ]; then STACK_MEMO_VAL="${STACK_MEMO[$1]}"; return 0; fi
  if [ -n "${STACK_MEMO_DIR:-}" ] && [ -d "$STACK_MEMO_DIR" ]; then
    f="$(stack_memo_file "$1")"
    if [ -f "$f.ok" ]; then STACK_MEMO_VAL="$(cat "$f.ok")" && { STACK_MEMO[$1]="$STACK_MEMO_VAL"; return 0; }; fi
  fi
  return 1
}
stack_memo_put() {   # stack_memo_put <키> <값> — 임시 파일에 다 쓴 뒤 이름을 바꾼다(쓰다 만 것이 읽히지 않게) · 쓰기가 실패하면 조용히 넘어간다(다음에 다시 계산할 뿐)
  local f
  STACK_MEMO[$1]="$2"
  if [ -n "${STACK_MEMO_DIR:-}" ] && [ -d "$STACK_MEMO_DIR" ]; then
    f="$(stack_memo_file "$1")"
    { printf '%s' "$2" > "$f.tmp$BASHPID" && mv -f "$f.tmp$BASHPID" "$f.ok"; } 2>/dev/null || rm -f "$f.tmp$BASHPID" 2>/dev/null || true
  fi
  return 0
}
stack_rev() {   # stack_rev <ref> → STACK_REV(커밋 해시) · 0 · 읽지 못하면 1. 같은 프로세스 안에서 한 번만 읽는다
  local r
  if [[ "$1" =~ ^[0-9a-f]{40}$ ]]; then STACK_REV="$1"; return 0; fi
  if [ -n "${STACK_REVS[$1]+x}" ]; then STACK_REV="${STACK_REVS[$1]}"; return 0; fi
  r="$(git rev-parse --verify --quiet "$1^{commit}" 2>/dev/null)" || return 1
  [ -n "$r" ] || return 1
  STACK_REVS[$1]="$r"; STACK_REV="$r"
}
g_reset() { G_PAR=() G_P1=() G_P2=() G_P3=() G_S=() G_IN=() G_LOADED=() G_REFSHA=() G_REACH=(); G_LIST=(); G_BASE="" G_REFS=""; }
stack_data_reset() { g_reset; STACK_REVS=(); G_FPH="" G_FPOK=0; }   # 머지 · fetch 로 브랜치 · 기준이 바뀐 뒤에는 원자료를 다시 받는다(여러 장을 잇달아 승인할 때)
g_parse() {   # g_parse <커밋 관계 줄들: 해시|부모들|제목> — 표에 더한다
  local l c ps subj p1 p2 p3
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    IFS='|' read -r c ps subj <<< "$l"
    [ -n "$c" ] || continue
    [ -z "${G_IN[$c]+x}" ] || continue
    p1="" p2="" p3=""; read -r p1 p2 p3 <<< "$ps"
    G_IN[$c]=1; G_P1[$c]="$p1"; G_P2[$c]="${p2:-}"; G_P3[$c]="${p3:-}"; G_S[$c]="$subj"; G_LIST+=("$c")
    for p1 in $ps; do G_PAR[$p1]=1; done   # 표에 있는 커밋의 부모 — 표에 없으면 기준 안이라고 읽어도 되는 커밋
  done <<< "$1"
}
g_use() {   # g_use <기준> — 기준 뒤의 커밋 관계를 받는다(이미 받았으면 그대로) · 0 · 읽지 못하면 1
  [ "$G_BASE" != "$1" ] || return 0
  local refs lines="" have=0 sha name k rs=()
  g_reset
  refs="$(git for-each-ref --format='%(objectname) %(refname:short)' 'refs/remotes/origin/issue/' 2>/dev/null)" || return 1
  stack_rev "$1" || return 1
  k="tbl|$STACK_REV"
  # 끝 표시(END)가 없으면 쓰다 만 것이라 쓰지 않고 다시 받는다
  if stack_memo_get "$k" && [ "${STACK_MEMO_VAL%%$'\x1e'*}" = "$refs" ] && [[ "$STACK_MEMO_VAL" == *$'\x1e'END ]]; then lines="${STACK_MEMO_VAL#*$'\x1e'}"; lines="${lines%$'\x1e'END}"; have=1; fi
  if [ "$have" = 0 ]; then
    # 브랜치 목록을 읽은 뒤 브랜치가 바뀌어도 목록과 같은 끝으로 읽도록 끝 커밋을 직접 넘긴다
    rs=(); while read -r sha name; do [ -z "$sha" ] || rs+=("$sha"); done <<< "$refs"
    if [ "${#rs[@]}" -gt 0 ]; then lines="$(git log --topo-order --format='%H|%P|%s' "${rs[@]}" "^$1" 2>/dev/null)" || return 1; else lines=""; fi
    stack_memo_put "$k" "$refs"$'\x1e'"$lines"$'\x1e'END
  fi
  g_parse "$lines"
  while read -r sha name; do
    [ -n "$sha" ] || continue
    G_REFSHA[$name]="$sha"; G_LOADED[$sha]=1
  done <<< "$refs"
  G_REFS="$refs"; G_BASE="$1"
}
g_sha() {   # g_sha <ref> → G_SHA(커밋 해시) · 브랜치 목록에 있으면 거기서, 아니면 한 번 읽는다 · 읽지 못하면 1
  if [ -n "${G_REFSHA[$1]+x}" ]; then G_SHA="${G_REFSHA[$1]}"; return 0; fi
  stack_rev "$1" || return 1
  G_SHA="$STACK_REV"
}
g_need() {   # g_need <커밋> — 표에 그 커밋의 조상이 다 있게 한다(브랜치 끝이 아닌 커밋 · PR HEAD 는 그 커밋만 더 받음) · 읽지 못하면 1
  local lines
  [ -z "${G_IN[$1]+x}" ] || return 0
  [ -z "${G_LOADED[$1]+x}" ] || return 0
  lines="$(git log --topo-order --format='%H|%P|%s' "$1" "^$G_BASE" 2>/dev/null)" || return 1
  g_parse "$lines"
  G_LOADED[$1]=1
}
stack_load_branch() {   # stack_load_branch <기준> <ref> — 검사할 브랜치 끝까지 받는다(브랜치 목록 밖의 브랜치 · 핫픽스도) · 읽지 못하면 1
  g_use "$1" && g_sha "$2" && g_need "$G_SHA"
}
g_reach() {   # g_reach <커밋> — 그 커밋에서 닿는 기준 밖 커밋(자기 포함)을 G_REACH[<커밋>] 에 줄마다 담는다 · 읽지 못하면 1
  local s="$1" c p r="" stk=()
  [ -z "${G_REACH[$s]+x}" ] || return 0
  g_need "$s" || return 1
  declare -A seen=()
  stk=("$s")
  while [ "${#stk[@]}" -gt 0 ]; do
    c="${stk[${#stk[@]}-1]}"; unset 'stk[${#stk[@]}-1]'
    [ -n "${G_IN[$c]+x}" ] || continue
    [ -z "${seen[$c]+x}" ] || continue
    seen[$c]=1; r="$r$c"$'\n'
    for p in "${G_P1[$c]}" "${G_P2[$c]}" ${G_P3[$c]}; do [ -z "$p" ] || stk+=("$p"); done
  done
  G_REACH[$s]=$'\n'"$r"
}
g_has() { [[ "${G_REACH[$1]}" == *$'\n'"$2"$'\n'* ]]; }   # g_has <끝 커밋> <커밋> — g_reach 한 뒤에 부름
g_branches() {   # g_branches <번호> → G_BR(그 이슈의 원격 브랜치 · 한 줄에 하나) — g_use 한 뒤에 부름
  local sha name
  G_BR=""
  while read -r sha name; do
    case "$name" in "origin/issue/$1-"*) G_BR="$G_BR${G_BR:+$'\n'}$name" ;; esac
  done <<< "$G_REFS"
}
anc_in() {   # anc_in <커밋> <기준> [허용 끝 커밋…] — 그 커밋이 기준 또는 끝 커밋 중 하나의 조상(같은 것 포함)이면 0 · 아니면 1(이력을 읽지 못해도 1) · 받은 이력으로 알 수 없는 커밋이면 2
  local c="$1" base="$2" t; shift 2
  [ -n "$c" ] || return 2
  g_use "$base" || return 1
  if [ -z "${G_IN[$c]+x}" ]; then
    # 「표에 없음 = 기준 안」은 그 커밋이 받은 커밋의 부모일 때(= 그 끝을 받았을 때)만 맞다. 받지 않은 끝의 커밋이면 알 수 없어 2 로 멈춘다 — 부르는 쪽이 끝을 받는 것을 잊어도 통과로 새지 않게
    [ -n "${G_PAR[$c]+x}" ] || [ -n "${G_LOADED[$c]+x}" ] || return 2
    return 0
  fi
  for t in "$@"; do
    g_sha "$t" || return 1; t="$G_SHA"   # 끝 커밋이 브랜치 이름이어도 된다
    g_reach "$t" || return 1
    g_has "$t" "$c" && return 0
  done
  return 1
}
pre_numbers_line() {   # pre_numbers_line <「선행:」 줄> <제외할 번호> → STACK_PREV — pre_numbers 와 같은 읽기를 프로세스를 띄우지 않고(셸 안에서) 한다. 번호는 중복 없이 숫자 순서
  local rest="${1//$'\r'/}" m n out="" i j x arr=()
  STACK_PREV=""
  [[ "$rest" =~ ^[[:space:]]*선행[[:space:]]*: ]] || return 0
  rest="${rest#*:}"
  [[ "$rest" =~ ^[[:space:]]*(#[0-9]+([[:space:]]*(,|·)[[:space:]]*|[[:space:]]+)?)+ ]] || return 0
  m="${BASH_REMATCH[0]}"
  while [[ "$m" =~ \#([0-9]+) ]]; do
    n="${BASH_REMATCH[1]}"; m="${m#*"#$n"}"
    [ "$n" != "$2" ] || continue
    x=1; for i in "${arr[@]}"; do [ "$i" != "$n" ] || x=0; done
    [ "$x" = 0 ] || arr+=("$n")
  done
  for ((i=0; i<${#arr[@]}; i++)); do for ((j=i+1; j<${#arr[@]}; j++)); do if [ "${arr[j]}" -lt "${arr[i]}" ]; then x="${arr[i]}"; arr[i]="${arr[j]}"; arr[j]="$x"; fi; done; done
  for i in "${arr[@]}"; do out="$out${out:+$'\n'}$i"; done
  STACK_PREV="$out"
}
stack_pre_get() {   # stack_pre_get <번호> [bulk] → STACK_PREV(본문 「선행:」 의 번호 · 자기 제외 · 줄바꿈 구분). 본문을 못 읽으면 1(실패는 저장하지 않음). bulk 면 이슈 본문의 「선행:」 줄을 한 번에 받아 쓴다(없으면 그 이슈만 읽음)
  local body line out l n
  # 저장한 본문 결과는 끝 표시(END)가 있을 때만 쓴다 — 빈 파일 · 쓰다 만 것은 「선행 없음」으로 읽지 않고 다시 받는다
  if stack_memo_get "pre|$1" && [[ "$STACK_MEMO_VAL" == *$'\x1e'END ]]; then STACK_PREV="${STACK_MEMO_VAL%$'\x1e'END}"; return 0; fi
  if [ "${2:-}" = bulk ] && [ "$STACK_BULK_TRIED" = 0 ]; then
    STACK_BULK_TRIED=1
    if stack_memo_get "bulk" && [[ "$STACK_MEMO_VAL" == *$'\n'END ]]; then out="${STACK_MEMO_VAL%$'\n'END}"
    else
      # 열린 이슈만 받는다(#1288 — 닫힌 이슈가 쌓여도 느려지지 않게). 닫힌 앞 이슈는 여기 없으므로 아래에서 그 이슈만 하나씩 읽는다(못 읽으면 실패 — 「선행 없음」이 아님)
      out="$(gh_ issue list --state open --limit 3000 --json number,body --jq '.[] | "\(.number)\t" + ((first((.body // "") | split("\n")[] | select(test("^\\s*선행\\s*:")))) // "")' 2>/dev/null)" || out=""
      [ -z "$out" ] || stack_memo_put "bulk" "$out"$'\n'END
    fi
    while IFS=$'\t' read -r n l; do [[ "$n" =~ ^[0-9]+$ ]] && STACK_BULK[$n]="$l"; done <<< "$out"
  fi
  if [ "${2:-}" = bulk ] && [ -n "${STACK_BULK[$1]+x}" ]; then
    pre_numbers_line "${STACK_BULK[$1]}" "$1"
  else
    body="$(gh_ issue view "$1" --json body --jq '.body // ""')" || return 1
    STACK_PREV="$(printf '%s\n' "$body" | pre_numbers | { grep -vx "$1" || true; })"
  fi
  stack_memo_put "pre|$1" "$STACK_PREV"$'\x1e'END
}
stack_pre_of() {   # stack_pre_of <번호> → 본문 「선행:」 의 번호(자기 제외). 본문을 못 읽으면 1
  local body
  body="$(gh_ issue view "$1" --json body --jq '.body // ""')" || return 1
  printf '%s\n' "$body" | pre_numbers | { grep -vx "$1" || true; }
}
stack_reset() { declare -gA STACK_SEEN=() STACK_CNT=(); STACK_TIPS="" STACK_INFO="" STACK_ERR="" STACK_PRE=""; }
stack_branches_of() {   # 그 이슈의 원격 브랜치(한 줄에 하나 · origin/ 붙음) · git 이 실패하면 1(브랜치 없음 0 · 빈 출력과 섞지 않음 · #1236)
  local o
  o="$(git for-each-ref --format='%(refname:short)' "refs/remotes/origin/issue/$1-*" 2>/dev/null)" || return 1
  [ -z "$o" ] || printf '%s\n' "$o"
}
stack_foreign() {   # stack_foreign <ref> <기준> <번호> — 기준 뒤 커밋 가운데 다른 이슈 번호 커밋이 있으면 0 · 없으면 1 · 커밋 목록을 읽지 못하면 2(없음과 섞지 않음 · 부르는 곳은 2 를 「확인 못 함」으로 받는다 · #1236)
  local c re="^#$3([^0-9]|\$)"
  g_use "$2" || return 2
  g_sha "$1" || return 2
  g_reach "$G_SHA" || return 2
  for c in ${G_REACH[$G_SHA]}; do
    [ -z "${G_P2[$c]}" ] || continue
    [[ "${G_S[$c]}" =~ $re ]] || return 0
  done
  return 1
}
stack_start_ok() {   # stack_start_ok <커밋> <기준> [허용 끝 커밋…] — 시작점 판정(#1160): 그 커밋이 기준 · 허용한 선행 끝 안이면 0. 아니면 부모가 정확히 둘인 머지이고 들여온 쪽(둘째 부모)이 기준 · 허용한 선행 안일 때만 첫째 부모로 거슬러 올라가 다시 본다(첫 커밋 전에 선행을 다시 받은 모양). 단 건너갈 머지가 origin/dev · origin/qa 의 첫째 부모 이력(PR 머지 커밋)이면 dev · qa 에서 시작한 것이라 실패 — 그 이력은 건너갈 일이 있을 때만 한 번 읽는다. 그 밖(dev · qa · 선언하지 않은 이슈 · 부모 셋 · 부모 없음)은 1
  local c="$1" base="$2" p1 p2 p3 fp="" fpread=0 r fl; shift 2
  g_use "$base" || return 1
  [[ "$c" =~ ^[0-9a-f]{40}$ ]] || { c="$(git rev-parse --verify --quiet "$c^{commit}" 2>/dev/null)" || return 1; }   # 「<커밋>^」 같은 식만 해시로 풀어 읽는다
  while :; do
    anc_in "$c" "$base" "$@" && return 0
    p1="${G_P1[$c]:-}" p2="${G_P2[$c]:-}" p3="${G_P3[$c]:-}"
    [ -n "$p2" ] && [ -z "$p3" ] || return 1
    anc_in "$p2" "$base" "$@" || return 1
    if [ "$fpread" = 0 ]; then   # dev · qa 원격이 없으면 이 확인만 건너뜀 · 목록을 다 받은 뒤 찾는다(SIGPIPE · #469) · 한 프로세스에서 한 번만 읽는다
      fpread=1
      if [ "$G_FPOK" = 1 ]; then fp="$G_FPH"
      else
        for r in origin/dev origin/qa; do
          git rev-parse --verify --quiet "$r^{commit}" >/dev/null 2>&1 || continue
          fl="$(git rev-list --first-parent "$r" 2>/dev/null)" || return 1   # 이력을 읽지 못하면 dev · qa 확인을 건너뛰지 않고 실패(#1236)
          fp="$fp$fl"$'\n'
        done
        G_FPH="$fp" G_FPOK=1
      fi
    fi
    [ -z "$fp" ] || ! grep -qxF "$c" <<< "$fp" || return 1
    c="$p1"
    [ -n "$c" ] || return 1
  done
}
stack_taken() {   # stack_taken <선행 번호> <선행 브랜치> <이 브랜치 ref> <기준> — 이 브랜치에 그 선행 이슈 자신의 커밋(#n …)이 하나라도 들어 있으면 0 · 없으면 1 · 읽지 못해 알 수 없으면 2(받지 않음과 섞지 않는다 · #1236)
  local bs c re="^#$1( |\$)"
  g_use "$4" || return 2
  g_sha "$2" || return 2; bs="$G_SHA"; g_reach "$bs" || return 2
  g_sha "$3" || return 2; g_reach "$G_SHA" || return 2
  for c in ${G_REACH[$bs]}; do
    [ -z "${G_P2[$c]}" ] || continue
    [[ "${G_S[$c]}" =~ $re ]] || continue
    g_has "$G_SHA" "$c" && return 0
  done
  return 1
}
stack_each() {   # stack_each <선행 번호들> <이 브랜치 ref> <기준> <지나온 번호들> — 받은 선행만 확인하고 STACK_ALL(허용 끝 커밋)을 모은다. 실패 1
  local q brs acc="" b tk tn trc t
  STACK_ALL=""
  g_use "$3" || { STACK_ERR="선행의 브랜치 목록 · 커밋 목록을 읽지 못함(git 실패)"; return 1; }
  for q in $1; do
    g_branches "$q"; brs="$G_BR"
    [ -n "$brs" ] || continue   # 시작 전 · 이미 prod 에 들어가 지워진 선행 — 허용할 것이 없음
    # 이 브랜치가 받은 선행만 본다 — 받지 않은 선행은 브랜치가 여럿이어도 막지 않고, 받았는데 브랜치가 여럿이면 어느 것인지 고를 수 없어 실패
    tk=""; tn=0
    for b in $brs; do
      trc=0; stack_taken "$q" "$b" "$2" "$3" || trc=$?
      case "$trc" in 0) tk="$b"; tn=$((tn+1)) ;; 1) ;; *) STACK_ERR="선행 #$q 를 받았는지 확인하지 못함(git 실패): $b"; return 1 ;; esac
    done
    [ "$tn" -gt 0 ] || continue
    [ "$tn" = 1 ] || { STACK_ERR="선행 #$q 의 브랜치가 여럿이라 고를 수 없음: $(printf '%s' "$brs" | tr '\n' ' ')"; return 1; }
    stack_verify "$q" "$3" "$4" "$tk" || return 1
    # 아래 단계의 재귀가 STACK_ALL 을 덮으므로 따로 모은다 · 같은 끝 커밋은 한 번만(#1236 — 선행끼리 겹치면 목록이 단마다 곱절로 불어남) · STACK_SEEN 의 첫 칸(그 선행의 끝)과 순서는 그대로
    for t in ${STACK_SEEN[$q]:-}; do case "$acc " in *" $t "*) ;; *) acc="$acc $t" ;; esac; done
  done
  STACK_ALL="$acc"
  return 0
}
stack_verify() {   # stack_verify <선행 번호> <기준> <지나온 번호들> [받은 브랜치] — 0 허용 · 1 실패(STACK_ERR)
  local p="$1" base="$2" path="$3" br tip pre all t c re F="" cnt=0 in p1 nm=()
  local -A inS=()
  case " $path " in *" $p "*) STACK_ERR="선행이 서로를 가리킴(고리): $path → #$p"; return 1 ;; esac
  [ -z "${STACK_SEEN[$p]+x}" ] || return 0
  g_use "$base" || { STACK_ERR="선행 #$p 브랜치의 커밋 목록을 읽지 못함(git 실패)"; return 1; }
  if [ -n "${4:-}" ]; then br="$4"; else g_branches "$p"; br="$G_BR"; fi
  [ -n "$br" ] || { STACK_ERR="선행 #$p 의 브랜치(origin/issue/$p-…)가 없음"; return 1; }
  case "$br" in *$'\n'*) STACK_ERR="선행 #$p 의 브랜치가 여럿이라 고를 수 없음: $(printf '%s' "$br" | tr '\n' ' ')"; return 1 ;; esac
  g_sha "$br" || { STACK_ERR="선행 #$p 브랜치를 읽지 못함"; return 1; }; tip="$G_SHA"
  stack_pre_get "$p" bulk || { STACK_ERR="선행 #$p 의 이슈 본문을 읽지 못함"; return 1; }
  pre="$STACK_PREV"
  stack_each "$pre" "$tip" "$base" "$path $p" || return 1
  all="$STACK_ALL"
  g_reach "$tip" || { STACK_ERR="선행 #$p 브랜치의 커밋 목록을 읽지 못함(git 실패)"; return 1; }
  for t in $all; do g_reach "$t" || { STACK_ERR="선행 #$p 브랜치의 커밋 목록을 읽지 못함(git 실패)"; return 1; }; done
  # ① 이 이슈 번호가 아닌 커밋 · ② 머지 커밋은 기준 · 허용한 선행 끝을 받은 것만 · ③ 시작점 — 이 브랜치에만 있는 커밋(허용한 선행 끝에서 닿는 커밋은 뺌)을 보고, 판정은 표에서 계산한다
  re="#$p([^0-9]|\$)"
  for c in "${G_LIST[@]}"; do
    g_has "$tip" "$c" || continue
    in=0; for t in $all; do if g_has "$t" "$c"; then in=1; break; fi; done
    [ "$in" = 0 ] || continue
    if [ -n "${G_P2[$c]}" ]; then
      if [ -n "${G_P3[$c]}" ] || ! anc_in "${G_P2[$c]}" "$base" $all; then STACK_ERR="선행 #$p 브랜치에 기준 · 허용한 선행이 아닌 머지가 있음: ${c:0:7} ${G_S[$c]}"; return 1; fi
    else
      [[ "${G_S[$c]}" =~ $re ]] || { STACK_ERR="선행 #$p 브랜치에 #$p 가 아닌 커밋이 있음(dev · qa · 다른 이슈가 섞임): ${c:0:7} ${G_S[$c]}"; return 1; }
      cnt=$((cnt+1)); nm+=("$c")
    fi
    inS[$c]=1
  done
  # 이 브랜치의 첫 커밋 — 목록 순서(날짜)가 아니라 부모 관계로 구한다: 첫째 부모가 이 브랜치의 커밋이 아니거나(기준 · 선행 쪽) 머지 커밋인(선행을 받은 머지) 커밋. 여럿이면 목록(위상 순서)에서 가장 뒤
  for c in "${nm[@]}"; do
    p1="${G_P1[$c]}"
    if [ -z "$p1" ] || [ -z "${inS[$p1]+x}" ] || [ -n "${G_P2[$p1]}" ]; then F="$c"; fi
  done
  if [ -n "$F" ]; then
    [ -n "${G_P1[$F]}" ] || { STACK_ERR="선행 #$p 브랜치의 시작점이 기준 · 허용한 선행 밖"; return 1; }
    stack_start_ok "${G_P1[$F]}" "$base" $all || { STACK_ERR="선행 #$p 브랜치의 시작점이 기준 · 허용한 선행 밖"; return 1; }
  fi
  in="$tip"; for t in $all; do in="$in $t"; done
  STACK_SEEN[$p]="$in"; STACK_CNT[$p]="$cnt"
  return 0
}
stack_allow() {   # stack_allow <번호> <기준> <이 브랜치 ref> — 0 허용 집합을 구함(STACK_TIPS) · 1 실패(STACK_ERR) · 3 쌓지 않음(선행 선언이 없거나 받은 선행이 없음). 같은 번호 · 같은 기준 커밋 · 같은 끝 커밋(브랜치 목록도 같을 때)이면 앞에서 구한 결과를 나눠 쓴다(0 · 3 만 저장 — 실패는 저장하지 않음)
  local mk="" rc l k2 head
  if g_use "$2" && stack_rev "$2" && mk="allow|$1|$STACK_REV" && g_sha "$3"; then
    mk="$mk|$G_SHA"
    if stack_memo_get "$mk" && [ "${STACK_MEMO_VAL%%$'\x1e'*}" = "$G_REFS" ] && [[ "$STACK_MEMO_VAL" == *$'\x1e'R\ [0-9]*$'\n'END ]] && [[ "${STACK_MEMO_VAL#*$'\x1e'}" =~ ^R\ ([03])$'\n' ]]; then
      stack_reset
      while IFS= read -r l; do
        case "$l" in
          "R "*) rc="${l#R }" ;;
          "T "*) STACK_TIPS="${l#T }" ;;
          "I "*) STACK_INFO="${l#I }" ;;
          "P "*) STACK_PRE="${l#P }" ;;
          "S "*) k2="${l#S }"; STACK_SEEN[${k2%% *}]="${k2#* }" ;;
          "C "*) k2="${l#C }"; STACK_CNT[${k2%% *}]="${k2#* }" ;;
        esac
      done <<< "${STACK_MEMO_VAL#*$'\x1e'}"
      [[ "$rc" =~ ^[03]$ ]] || { stack_reset; rc=""; }   # 읽다 만 것이면 쓰지 않고 아래에서 다시 계산
      [ -z "$rc" ] || return "$rc"
    fi
  else mk=""; fi
  rc=0; stack_allow_run "$@" || rc=$?
  if [ -n "$mk" ] && { [ "$rc" = 0 ] || [ "$rc" = 3 ]; }; then
    l="$G_REFS"$'\x1e'"R $rc"$'\n'"T $STACK_TIPS"$'\n'"I $STACK_INFO"$'\n'"P $STACK_PRE"
    for k2 in "${!STACK_SEEN[@]}"; do l="$l"$'\n'"S $k2 ${STACK_SEEN[$k2]}"$'\n'"C $k2 ${STACK_CNT[$k2]:-0}"; done
    stack_memo_put "$mk" "$l"$'\n'END
  fi
  return "$rc"
}
stack_allow_run() {   # stack_allow 의 본체(저장 없이 구함)
  local n="$1" base="$2" ref="$3" pre p t seen=" "
  stack_reset
  stack_pre_get "$n" || { STACK_ERR="이슈 #$n 의 본문을 읽지 못함(선행 확인 불가)"; return 1; }
  pre="$STACK_PREV"
  [ -n "$pre" ] || return 3
  stack_each "$pre" "$ref" "$base" "$n" || return 1
  for t in $STACK_ALL; do case "$seen" in *" $t "*) ;; *) seen="$seen$t "; STACK_TIPS="$STACK_TIPS $t" ;; esac; done
  STACK_TIPS="${STACK_TIPS# }"
  [ -n "$STACK_TIPS" ] || return 3
  for p in "${!STACK_SEEN[@]}"; do [ -z "${STACK_SEEN[$p]}" ] || STACK_PRE="$STACK_PRE $p"; done
  STACK_PRE="$(printf '%s\n' $STACK_PRE | sort -n | tr '\n' ' ')"; STACK_PRE="${STACK_PRE% }"
  STACK_INFO=""; for p in $STACK_PRE; do STACK_INFO="$STACK_INFO#$p(커밋 ${STACK_CNT[$p]:-0}) "; done; STACK_INFO="${STACK_INFO% }"
  return 0
}
# ---- 묶음 PR (#1456 · pr.sh --bundle) — 본문의 묶음 절과 지금 품은 이슈를 읽는 곳은 여기 하나다: pr.sh(올리기) · review.sh(카드 · 승인 재확인) · release.sh(릴리스 확인)
# bundle_parse <PR 본문> — 「함께 들어가는 이슈」 절(<!-- 묶음 --> … <!-- /묶음 -->) 안 「- #번호 제목」 줄의 번호를 작은 것부터 한 줄에 하나
#   0 절이 하나이고 번호가 하나 이상 · 3 절 없음(아무것도 내지 않음) · 1 깨짐 — 시작 · 끝 표시가 하나씩이 아님 · 끝이 먼저 · 번호 없음 · 같은 번호 두 번(통과시키지 않는다)
bundle_parse() {
  local out rc
  out="$(awk '{ sub(/\r$/, "") }
    $0 == "<!-- 묶음 -->" { b++; if (e) bad = 1; s = 1; next }
    $0 == "<!-- /묶음 -->" { e++; if (!s) bad = 1; s = 0; next }
    s && match($0, /^- #[0-9]+( |$)/) { n = substr($0, 4, RLENGTH - 3) + 0; if (seen[n]++) bad = 1; print n; k++ }
    END { if (b == 0 && e == 0) exit 3; if (b != 1 || e != 1 || bad || k == 0) exit 1 }' <<< "$1")"; rc=$?
  [ "$rc" = 0 ] || return "$rc"
  sort -n <<< "$out"
}
# bundle_now <커밋> <이 이슈 번호> — 그 커밋에는 있고 origin/prod 에는 없는 다른 이슈의 커밋(머지 빼고 · 제목 「#번호 …」)의 번호를 작은 것부터 한 줄에 하나
#   커밋 기준이다 — 이슈 본문의 「선행:」 글로 세지 않으므로 자기 커밋이 없는 이슈는 나오지 않는다. 읽지 못하면 2
#   제목이 줄 맨 앞 「#번호 」로 시작하지 않는 커밋(「#31: …」 · 「재작업 #30 …」)이 하나라도 있으면 세지 않고 2 — 어느 이슈인지 모르는 커밋을 말없이 빼면 사람이 못 본 이슈가 묶음에 들어간다. 그 커밋을 stderr 로 낸다
bundle_now() {
  local s badc
  s="$(git log --no-merges --format='%h %s' "$1" ^origin/prod 2>/dev/null)" || return 2
  badc="$(awk 'NF && $2 !~ /^#[0-9]+$/' <<< "$s")"
  [ -z "$badc" ] || { printf '번호를 읽지 못한 커밋(제목이 「#번호 」로 시작하지 않음): %s\n' "$(paste -sd';' <<< "$badc")" >&2; return 2; }
  awk -v me="$2" 'NF { n = substr($2, 2) + 0; if (n != me + 0) print n }' <<< "$s" | sort -nu
}
stack_tips() {   # stack_tips <ref> <번호> [기준=origin/prod] — 허용한 선행 끝 커밋을 한 줄에 하나(하위 셸에서도 쓰도록). 0 · 1 실패 · 3 쌓지 않음
  local rc
  stack_allow "$2" "${3:-origin/prod}" "$1"; rc=$?
  [ "$rc" = 0 ] || { [ "$rc" = 3 ] || printf '%s\n' "$STACK_ERR" >&2; return "$rc"; }
  printf '%s\n' $STACK_TIPS
}
stack_pending() {   # stack_pending <이슈 브랜치> <번호> <대상: dev|qa|prod> — 이 브랜치가 받은 선행 이슈의 커밋이 대상에 아직 없으면 그 이슈 번호를 한 줄에 하나 출력하고 1 · 읽지 못하면 2(통과시키지 않음) · 쌓지 않았으면 4 · 모두 있으면 0
  local b="$1" n="$2" tgt="$3" rc p tip ms tset c any=0 miss
  stack_allow "$n" origin/prod "origin/$b"; rc=$?
  case "$rc" in 3) return 4 ;; 0) ;; *) printf '%s\n' "$STACK_ERR" >&2; return 2 ;; esac
  git rev-parse --verify --quiet "origin/$tgt^{commit}" >/dev/null || { printf 'origin/%s 를 찾을 수 없음\n' "$tgt" >&2; return 2; }
  # 대상에 있는 커밋은 매번 새로 읽는다(여러 장을 잇달아 승인할 때 앞 장이 방금 들어간 것이 보이게 — 저장하지 않음)
  tset="$(git rev-list "origin/$tgt" ^origin/prod)" || { printf '커밋 목록을 읽지 못함\n' >&2; return 2; }
  tset=$'\n'"$tset"$'\n'
  g_use origin/prod && g_sha "origin/$b" && ms="$G_SHA" && g_reach "$ms" || { printf '커밋 목록을 읽지 못함\n' >&2; return 2; }
  for p in $STACK_PRE; do
    # 이 브랜치가 그 선행 끝과 함께 가진 커밋이 모두 대상의 조상이어야 한다 — 제목(#n)이 아니라 조상 관계로(Revert · 본문 줄의 #n 에 속지 않음)
    tip="${STACK_SEEN[$p]%% *}"
    g_reach "$tip" || { printf '커밋 목록을 읽지 못함\n' >&2; return 2; }
    miss=0
    for c in ${G_REACH[$tip]}; do
      g_has "$ms" "$c" || continue
      [[ "$tset" == *$'\n'"$c"$'\n'* ]] || { miss=1; break; }
    done
    [ "$miss" = 0 ] || { printf '%s\n' "$p"; any=1; }
  done
  [ "$any" = 0 ]
}
stack_merge_files() {   # stack_merge_files <ref> <기준> [허용 끝 커밋…] — 이 이슈의 머지 커밋이 자동 머지 결과와 다르게 만든 파일(충돌을 푼 파일 포함 · check-mix ⑤-4 방식). git 이 실패하면 1(빈 목록과 섞지 않음 · #1236 — merge-tree 는 충돌이 있으면 정상으로도 1 이라 2 이상이거나 출력이 빌 때만 실패)
  local ref="$1" base="$2" m p1 p2 rest out tree mlist d mrc res="" ex=() t; shift 2
  for t in "$@"; do ex+=("^$t"); done
  mlist="$(git log --merges --format='%H %P' "$ref" "^$base" "${ex[@]}")" || return 1
  while read -r m p1 p2 rest; do
    [ -n "${m:-}" ] && [ -n "${p2:-}" ] && [ -z "${rest:-}" ] || continue
    mrc=0; out="$(git merge-tree --write-tree --no-messages "$p1" "$p2" 2>/dev/null)" || mrc=$?
    { [ "$mrc" -le 1 ] && [ -n "$out" ]; } || return 1
    tree="${out%%$'\n'*}"
    d="$(git -c core.quotePath=false diff --no-renames --name-only "$tree" "$m")" || return 1
    [ -z "$d" ] || res="$res$d"$'\n'
  done <<< "$mlist"
  [ -z "$res" ] || printf '%s' "$res" | sort -u
}
stack_commit_files() {   # stack_commit_files <ref> <기준> [허용 끝 커밋…] — 이 이슈의 커밋(머지 아님)이 바꾼 파일. git 이 실패하면 1(#1236)
  local ref="$1" base="$2" out ex=() t; shift 2
  for t in "$@"; do ex+=("^$t"); done
  out="$(git -c core.quotePath=false log --no-merges --format= --name-only "$ref" "^$base" "${ex[@]}")" || return 1
  printf '%s\n' "$out" | sed '/^$/d' | sort -u
}
stack_own_files() {   # stack_own_files <ref> <번호> — 한 줄에 「F<TAB>파일」(이 이슈의 커밋) 또는 「M<TAB>파일」(머지가 자동 머지와 다르게 만든 파일). 쌓지 않았으면 3 · 파일 목록을 읽지 못하면 1(#1236)
  local rc t tips=() cf mf
  stack_allow "$2" origin/prod "$1"; rc=$?
  [ "$rc" = 0 ] || { [ "$rc" = 3 ] || printf '%s\n' "$STACK_ERR" >&2; return "$rc"; }
  for t in $STACK_TIPS; do tips+=("$t"); done
  cf="$(stack_commit_files "$1" origin/prod "${tips[@]}")" || { printf '이 이슈의 커밋 파일 목록을 읽지 못함(git 실패)\n' >&2; return 1; }
  mf="$(stack_merge_files "$1" origin/prod "${tips[@]}")" || { printf '선행을 받은 머지의 파일 목록을 읽지 못함(git 실패)\n' >&2; return 1; }
  [ -z "$cf" ] || printf '%s\n' "$cf" | sed 's/^/F\t/'
  [ -z "$mf" ] || printf '%s\n' "$mf" | sed 's/^/M\t/'
}
stack_is_revert() {   # stack_is_revert <ref> <번호> — 되돌림(지침 3.19): 이어 쌓은 이슈(맨 위 선행 끝이 하나 — 세 단 이상도 됨)가 이 이슈의 커밋은 있는데 선행 끝과 내용이 같음. 선행이 갈래로 둘 이상이면 알아보지 않음(1)
  local tips all indep keep=()
  all="$(stack_tips "$1" "$2" 2>/dev/null)" || return 1
  # 세 단 이상(#22 → #21 → #20)이면 허용 끝이 여럿이다 — 다른 끝의 조상인 끝(앞 단)은 빼고 세어 맨 위 하나만 남아야 한다
  # 끝 커밋끼리 서로 조상인지 짝마다 묻지 않고 git 에게 한 번에 묻는다(merge-base --independent — 다른 끝의 조상이 아닌 끝만 돌려줌 · #1246). 읽지 못하면 맨 위 하나로 줄이지 못한 것이라 되돌림으로 알아보지 않음(1)
  indep="$(git merge-base --independent $all 2>/dev/null)" || return 1
  keep=($indep)
  [ "${#keep[@]}" = 1 ] || return 1
  tips="${keep[0]}"
  [ -n "$(git rev-list --no-merges "$1" "^$tips" 2>/dev/null)" ] && git diff --quiet "$tips" "$1" 2>/dev/null
}
