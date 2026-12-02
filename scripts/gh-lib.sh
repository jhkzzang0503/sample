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

# 권한 확인 — gh_need_perm <write|maintain> [하는 일]
#   write    = 개발자 (이슈 · 브랜치 push · PR · dev 머지)
#   maintain = 릴리스 담당 (qa · prod 승인 · 머지 · QAS- / PROD- 태그 · Release)
# 권한이 모자라면 우회하지 않고 멈춘다(종료 코드 2). 최종 통제는 GitHub 설정(지침 8장)이 한다.
gh_need_perm() {
  local need="$1" what="${2:-이 작업}" p r
  r="$(gh_repo)" || { printf 'ERROR: origin 주소를 읽지 못했습니다\n' >&2; return 2; }
  p="$(gh_ api "repos/$r" --jq '.permissions | if .admin then "admin" elif .maintain then "maintain" elif .push then "write" elif .triage then "triage" else "read" end' 2>/dev/null)" \
    || { printf 'ERROR: 레포 권한을 읽지 못했습니다 (gh api repos/%s)\n' "$r" >&2; return 2; }
  case "$need:$p" in
    write:write|write:maintain|write:admin|maintain:maintain|maintain:admin) return 0 ;;
  esac
  printf 'ERROR: %s 에는 %s 권한이 필요합니다 (지금 계정: %s) — %s\n' "$what" "$need" "$p" \
    "$([ "$need" = maintain ] && echo '릴리스 담당 계정으로 실행' || echo '레포 관리자에게 권한 요청')" >&2
  return 2
}
