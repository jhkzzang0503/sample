#!/usr/bin/env bash
# PR 브리핑 · 승인 — 릴리스 담당용. qa · prod 로 올라온 열린 PR 을 모아 보여 주고, 고른 것만 승인(· 머지)한다.
# AI 작업 지침(docs/ai-work-guide.md) 3.10. 사람이 「PR 브리핑해」 → AI 가 list 로 브리핑 → 대상별 체크 목록으로 고르게 함
#   → 고른 번호만 approve. AI 가 스스로 고르지 않는다.
#
#   bash scripts/review.sh list [qa|prod]                 열린 PR 브리핑 (기본: qa · prod 둘 다) — 바꾸지 않음
#   bash scripts/review.sh approve <PR 번호> [<번호> …]   고른 PR 승인 (자기 PR 은 GitHub 이 승인을 막음 → 머지 승인으로 기록)
#   --merge     승인한 뒤 머지까지 (Merge commit · 머지 가능 상태일 때만)
#   --dry-run   GitHub 을 바꾸지 않음 — 할 일만 출력
#   예) bash scripts/review.sh list
#       bash scripts/review.sh approve 12 15 --merge
#
# 브리핑 한 줄: 대상 · PR 번호 · 연결 이슈 · 제목 · 작성자 · 경과 · 머지 가능 · 혼입 · 보안 검사 결과(본문 「검사 결과」 줄)
# prod PR 은 승인 = 운영 범위 지정이다 (지침 1장 6). 승인 권한은 실행한 사람의 gh 로그인 권한 — 없으면 GitHub 이 막는다.
# 종료 코드: 0 성공 · 1 승인 · 머지 실패(보고하고 멈춤) · 2 인자 · GitHub 오류
set -uo pipefail

die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
usage() { sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; }

CMD="${1:-}"; [ $# -gt 0 ] && shift
TGTS=() NUMS=() MERGE=0 DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --merge) MERGE=1; shift ;;
    --dry-run) DRY=1; shift ;;
    qa|prod) TGTS+=("$1"); shift ;;
    \#[0-9]*|[0-9]*) n="${1#\#}"; [[ "$n" =~ ^[0-9]+$ ]] || die "PR 번호는 숫자만: $1"; NUMS+=("$n"); shift ;;
    *) die "알 수 없는 인자: $1 (-h 로 사용법)" ;;
  esac
done
case "$CMD" in list|approve) ;; -h|--help|"") usage; exit 0 ;; *) die "명령은 list 또는 approve: $CMD" ;; esac
[ "${#TGTS[@]}" -gt 0 ] || TGTS=(qa prod)

HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
gh_auth_check || exit 2
ME="$(gh_ api user --jq .login)" || die "로그인 계정을 읽지 못했습니다"

if [ "$CMD" = list ]; then
  echo "PR 브리핑 — $(date '+%Y-%m-%d %H:%M') · 승인 계정: $ME"
  for t in "${TGTS[@]}"; do
    echo; echo "## → $t"
    rows="$(gh_ pr list --base "$t" --state open --json number,title,author,createdAt,headRefName,body,mergeable,reviewDecision \
      --jq '.[] | [ (.number|tostring), .headRefName, .title, .author.login, .createdAt[0:10], .mergeable, (.reviewDecision // "-"),
                   ((.body // "") | [scan("(?:혼입 검사|보안 검사|빌드 확인): [^\n]*")] | join(" / ")) ] | @tsv')" || die "PR 목록을 읽지 못했습니다"
    if [ -z "$rows" ]; then echo "  (열린 PR 없음)"; continue; fi
    printf '%s\n' "$rows" | while IFS=$'\t' read -r num head title author since mg rv checks; do
      iss="$(printf '%s' "$head" | sed -nE 's#^(issue|hotfix|conflict)/([0-9]+)-.*#\#\2#p')"
      [ -n "$iss" ] || iss="$(printf '%s' "$title" | grep -oE '#[0-9]+' | head -1)"
      printf '  - PR #%s · %s · %s · 작성 %s · %s · 머지 %s · 리뷰 %s\n' "$num" "${iss:-?}" "$title" "$author" "$since" \
        "$([ "$mg" = MERGEABLE ] && echo 가능 || echo "$mg")" "$rv"
      printf '      검사: %s\n' "${checks:-(본문에 검사 결과 없음 — scripts/pr.sh 로 올린 PR 이 아님)}"
    done
  done
  echo; echo "고를 때: 대상(qa · prod)별로 승인할 PR 번호를 고른다 → bash scripts/review.sh approve <번호…> [--merge]"
  exit 0
fi

# ---- approve ----
[ "${#NUMS[@]}" -gt 0 ] || die "승인할 PR 번호를 적으세요"
fail=0
for n in "${NUMS[@]}"; do
  info="$(gh_ pr view "$n" --json state,baseRefName,author,mergeable,headRefOid,title --jq '[.state,.baseRefName,.author.login,.mergeable,.headRefOid,.title]|@tsv')" \
    || { echo "PR #$n: 읽지 못함" >&2; fail=1; continue; }
  IFS=$'\t' read -r st base author mg sha title <<<"$info"
  [ "$st" = OPEN ] || { echo "PR #$n: 열려 있지 않음($st) — 건너뜀" >&2; fail=1; continue; }
  case "$base" in qa|prod) ;; *) echo "PR #$n: 대상이 $base — 승인 대상(qa · prod)이 아님, 건너뜀" >&2; fail=1; continue ;; esac
  if [ "$DRY" = 1 ]; then echo "[--dry-run] PR #$n → $base · $title · 승인$([ "$MERGE" = 1 ] && echo ' · 머지')"; continue; fi
  if [ "$author" = "$ME" ]; then
    echo "PR #$n: 자기 PR 은 GitHub 이 승인을 막음 → 머지 승인으로 기록"
    gh_ pr comment "$n" --body "릴리스 담당 승인 ($ME · $(date '+%Y-%m-%d %H:%M')) — 자기 PR 이라 리뷰 승인 대신 기록" >/dev/null || true
  else
    gh_ pr review "$n" --approve --body "릴리스 담당 승인 ($(date '+%Y-%m-%d %H:%M'))" >/dev/null \
      || { echo "PR #$n: 승인 실패 (권한 확인)" >&2; fail=1; continue; }
    echo "PR #$n: 승인 완료 → $base"
  fi
  if [ "$MERGE" = 1 ]; then
    [ "$mg" = MERGEABLE ] || { echo "PR #$n: 머지할 수 없는 상태($mg) — 보고하고 멈춤" >&2; fail=1; continue; }
    gh_ pr merge "$n" --merge --match-head-commit "$sha" >/dev/null || { echo "PR #$n: 머지 실패" >&2; fail=1; continue; }
    echo "PR #$n: 머지 완료 → $base"
  fi
done
exit "$fail"
