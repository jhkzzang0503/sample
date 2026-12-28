#!/usr/bin/env bash
# 검수 · 운영 태그 — 다음 번호를 정하고, 지시가 있으면 annotated 태그를 만든다.
# 형상관리 AI 작업 지침(docs/ai-work-guide.md) 2장 규칙: QAS- 는 qa, PROD- 는 prod 최신 커밋에만.
#
#   bash scripts/next-tag.sh <QAS|PROD> [YYYYMMDD]                    다음 태그 이름만 출력 (기본 날짜: 오늘)
#   bash scripts/next-tag.sh <QAS|PROD> [YYYYMMDD] --create -m "메시지"   origin/qa · origin/prod 최신 커밋에 태그 생성 (push 안 함)
#   bash scripts/next-tag.sh ... --create -m "메시지" --push            만들고 origin 에 push
#   --commit <커밋>  (--create) 이 커밋에 태그 — origin/qa · origin/prod 에 들어 있는 커밋일 때만 (release.sh: 빌드한 커밋에 그대로 태그 · #165 · 시점 릴리스 #829)
#   --tip            (--commit 과 함께) 그 커밋이 origin/qa · origin/prod 최신 커밋과 같을 때만 — 그사이 움직였으면 태그하지 않음
#   -F <파일>  메시지를 파일에서 읽음 (-m 대신 · 포함 이슈 · 릴리스 요약)
#
# 날짜는 배포일. 번호는 origin 에 있는 같은 날짜 태그의 최댓값 + 1 (없으면 01).
# 이미 있는 태그를 덮어쓰거나 지우지 않는다. 태그 push 권한(릴리스 담당)이 없으면 GitHub 이 막는다 — 우회하지 않는다.
# 종료 코드: 0 성공 · 1 확인 실패(이미 있음 · push 실패) · 2 인자 · git 오류
# 종류: 일하는 명령
set -euo pipefail

die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  die "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용"
fi
usage() { sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; }

KIND="" DAY="" CREATE=0 PUSH=0 MSG="" MSGFILE="" WANT="" TIP=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --create) CREATE=1; shift ;;
    --push)   PUSH=1; shift ;;
    --tip)    TIP=1; shift ;;
    -m) [ $# -ge 2 ] || die "-m 뒤에 메시지를 적으세요"; MSG="$2"; shift 2 ;;
    --commit) [ $# -ge 2 ] || die "--commit 뒤에 커밋을 적으세요"; WANT="$2"; shift 2 ;;
    -F) [ $# -ge 2 ] || die "-F 뒤에 파일을 적으세요"; MSGFILE="$2"; shift 2 ;;
    QAS|PROD) [ -z "$KIND" ] || die "종류는 하나만"; KIND="$1"; shift ;;
    [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) [ -z "$DAY" ] || die "날짜는 하나만"; DAY="$1"; shift ;;
    *) die "알 수 없는 인자: $1 (-h 로 사용법)" ;;
  esac
done
[ -n "$KIND" ] || { usage; die "QAS 또는 PROD 를 적으세요"; }
DAY="${DAY:-$(date +%Y%m%d)}"
date -d "$DAY" +%Y%m%d >/dev/null 2>&1 && [ "$(date -d "$DAY" +%Y%m%d)" = "$DAY" ] || die "날짜가 올바르지 않습니다: $DAY"
[ "$PUSH" = 0 ] || [ "$CREATE" = 1 ] || die "--push 는 --create 와 같이 씁니다"
if [ "$CREATE" = 1 ]; then
  [ -n "$MSG$MSGFILE" ] || die "--create 에는 -m \"메시지\" 또는 -F <파일> 이 필요합니다 (포함 이슈 · 릴리스 요약)"
  [ -z "$MSG" ] || [ -z "$MSGFILE" ] || die "-m 과 -F 는 하나만"
  [ -z "$MSGFILE" ] || [ -s "$MSGFILE" ] || die "메시지 파일이 없거나 비어 있습니다: $MSGFILE"
fi

git rev-parse --git-dir >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
git remote get-url origin >/dev/null 2>&1 || die "origin 원격이 없습니다"
git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"   # 태그 번호는 아래 ls-remote 로 origin 에서 직접 셈

# origin 에 실제로 있는 태그 기준 (로컬에만 있는 태그는 세지 않음)
LAST="$(git ls-remote --tags --refs origin "refs/tags/$KIND-$DAY-*" | sed 's#.*refs/tags/##' \
        | grep -E "^$KIND-$DAY-[0-9]{2}$" | sort | tail -1 || true)"
if [ -z "$LAST" ]; then NEXT=1; else NEXT=$((10#${LAST##*-} + 1)); fi
[ "$NEXT" -le 99 ] || die "같은 날짜 태그가 99개를 넘었습니다"
TAG="$(printf '%s-%s-%02d' "$KIND" "$DAY" "$NEXT")"

if [ "$CREATE" = 0 ]; then
  echo "$TAG"
  [ -z "$LAST" ] || echo "(직전: $LAST)" >&2
  exit 0
fi

case "$KIND" in QAS) SRC=qa ;; PROD) SRC=prod ;; esac
git rev-parse --verify --quiet "origin/$SRC^{commit}" >/dev/null || die "origin/$SRC 를 찾을 수 없습니다"
git rev-parse --verify --quiet "refs/tags/$TAG" >/dev/null && die "로컬에 이미 $TAG 태그가 있습니다 (지우지 말고 확인 후 보고)" 1
COMMIT="$(git rev-parse "origin/$SRC")"
if [ -n "$WANT" ]; then   # 빌드한 커밋이 origin/qa · origin/prod 에 없으면 태그하지 않는다 (--tip 이면 그사이 움직인 것도)
  W="$(git rev-parse --verify --quiet "$WANT^{commit}" || echo none)"
  [ "$W" != none ] && git merge-base --is-ancestor "$W" "$COMMIT" || die "$WANT 는 origin/$SRC 에 들어 있는 커밋이 아닙니다 (지금 ${COMMIT:0:8}) — 태그하지 않음 · 처음부터 다시" 1
  [ "$TIP" = 0 ] || [ "$W" = "$COMMIT" ] || die "origin/$SRC 가 $WANT 에서 움직였습니다 (지금 ${COMMIT:0:8}) — 태그하지 않음 · 처음부터 다시" 1
  COMMIT="$W"
fi

if [ -n "$MSG" ]; then git tag -a "$TAG" -m "$MSG" "$COMMIT"; else git tag -a "$TAG" -F "$MSGFILE" "$COMMIT"; fi
echo "태그 생성: $TAG → origin/$SRC @ $(git rev-parse --short=8 "$COMMIT")"

if [ "$PUSH" = 1 ]; then
  # 다른 사람이 그사이 같은 이름을 push 했으면 덮어쓰지 않고 실패한다 (+ 없이 push)
  if git push origin "refs/tags/$TAG:refs/tags/$TAG"; then echo "push 완료: $TAG"
  else die "태그 push 실패 — 권한(릴리스 담당) 또는 같은 이름이 생겼는지 확인. 로컬 태그 $TAG 는 남아 있음" 1; fi
else
  echo "push 하지 않음 — 확인 후: git push origin refs/tags/$TAG:refs/tags/$TAG"
fi
