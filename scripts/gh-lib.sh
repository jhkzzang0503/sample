#!/usr/bin/env bash
# GitHub 공통 도우미 — start.sh · pr.sh · release.sh · review.sh 가 source 로 불러 쓴다 (직접 실행하지 않음).
# 인증은 사람이 한 번: gh auth login (브라우저) · 보드를 쓰면 gh auth refresh -s project.
# 토큰 값은 출력하지 않는다. AI가 대신 로그인하지 않는다.

# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; return 2 2>/dev/null || exit 2
fi

# gh 찾기 (Git Bash PATH 에 없으면 기본 설치 위치)
if command -v gh >/dev/null 2>&1; then GH=gh
elif [ -x "/c/Program Files/GitHub CLI/gh.exe" ]; then GH="/c/Program Files/GitHub CLI/gh.exe"
else printf 'ERROR: gh(GitHub CLI) 가 없습니다 — 설치 후 사람이 gh auth login\n' >&2; return 2 2>/dev/null || exit 2
fi
# gh 가 붙이는 안내(hint) 문구는 걸러 낸다 (오류 메시지는 그대로)
gh_() { "$GH" "$@" 2> >(grep -vE '^hint:|gh event listen|^  - (It prints|Add `--timeout|Events carry|It misses|See `gh event|Event subscriptions)' >&2); }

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

# 작업 폴더(git worktree) 확인 — 소스 브랜치를 지우는 머지 전에 (#100)
#   머지의 「브랜치 삭제」는 그 브랜치가 체크아웃된 작업 폴더까지 지울 수 있다(#87 · #95).
#   gh_wt_guard <check|plan|apply> <지울 브랜치> [이슈 브랜치]
#   conflict/… : 어느 작업 폴더에든 체크아웃돼 있으면 멈춤(1) + 되돌리는 명령 안내 (미커밋 변경이 있으면 「먼저 커밋 · 정리」)
#   그 밖(prod 머지의 issue/…) : 미커밋 변경 · 원래 레포 폴더 · 지금 실행 중인 폴더면 멈춤(1),
#                               아니면 그 작업 폴더를 git worktree remove 하고 진행 (지침 3.2 — prod 반영 후 정리)
#   check = 판단만 · plan = 판단 + 정리 예정 출력(--dry-run) · apply = 판단 + 정리 실행
#   체크아웃된 곳이 없으면 아무것도 출력하지 않고 0
gh_wt_guard() {
  local mode="$1" br="${2#origin/}" ib="${3:-}" here main n wt b rc=0 hit=()
  here="$(git rev-parse --show-toplevel 2>/dev/null)"
  main="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
  n="$(printf '%s' "$br" | sed -nE 's#^[a-z]+/([0-9]+)-.*#\1#p')"
  while IFS=$'\t' read -r wt b; do
    [ "$b" = "refs/heads/$br" ] && [ -d "$wt" ] && hit+=("$wt")
  done < <(git worktree list --porcelain 2>/dev/null | awk '/^worktree /{w=substr($0,10)} /^branch /{print w "\t" substr($0,8)}')
  [ "${#hit[@]}" -gt 0 ] || return 0
  for wt in "${hit[@]}"; do
    local dirty=""; [ -z "$(git -C "$wt" status --porcelain 2>/dev/null | head -1)" ] || dirty=1
    case "$br" in
      conflict/*)
        printf 'ERROR: %s 가 작업 폴더에 체크아웃돼 있음: %s — 머지의 브랜치 삭제가 그 폴더를 지울 수 있어 머지하지 않고 멈춤\n' "$br" "$wt" >&2
        [ -z "$dirty" ] || printf '  먼저 커밋 · 정리: 그 폴더에 미커밋 변경이 있음 (git -C "%s" status)\n' "$wt" >&2
        case "$wt" in
          "$main"|*/ax-wt/"$n") printf '  되돌리기: git -C "%s" switch %s\n' "$wt" "${ib:-<이슈 브랜치>}" >&2 ;;
          *) printf '  되돌리기: git worktree remove "%s"  (충돌은 레포 밖 임시 작업 폴더에서 풀고 PR 전에 지움 — 지침 3.3)\n' "$wt" >&2 ;;
        esac
        rc=1 ;;
      *)
        if [ -n "$dirty" ]; then
          printf 'ERROR: %s 의 작업 폴더에 미커밋 변경이 있음: %s — 머지의 브랜치 삭제가 그 폴더를 지울 수 있어 머지하지 않고 멈춤\n  먼저 커밋 · 정리 (git -C "%s" status) 후 다시\n' "$br" "$wt" "$wt" >&2; rc=1
        elif [ "$wt" = "$main" ]; then
          printf 'ERROR: %s 가 원래 레포 폴더에 체크아웃돼 있음: %s — 머지하지 않고 멈춤\n  되돌리기: git -C "%s" switch prod\n' "$br" "$wt" "$wt" >&2; rc=1
        elif [ "$wt" = "$here" ]; then
          printf 'ERROR: %s 의 작업 폴더에서 실행 중이라 정리할 수 없음: %s — 머지하지 않고 멈춤\n  원래 레포 폴더에서 다시 실행\n' "$br" "$wt" >&2; rc=1
        fi ;;
    esac
  done
  [ "$rc" = 0 ] || return 1
  for wt in "${hit[@]}"; do   # 여기까지 왔으면 prod 머지의 issue/… · 미커밋 변경 없음
    case "$mode" in
      check) ;;
      plan) printf '[--dry-run] 작업 폴더 정리 예정: %s (지침 3.2 — prod 반영 후 정리)\n' "$wt" ;;
      apply) git worktree remove "$wt" 2>&1 >/dev/null | sed 's/^/  /' >&2
             if [ -d "$wt" ]; then printf 'ERROR: 작업 폴더 정리 실패: %s — 머지하지 않고 멈춤\n' "$wt" >&2; return 1; fi
             printf '작업 폴더 정리: %s (지침 3.2 — prod 반영 후 정리)\n' "$wt" ;;
    esac
  done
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
