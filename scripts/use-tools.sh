#!/usr/bin/env bash
# 무설치 도구 — 레포 최상위 tools/ 에 JDK · Node 가 있으면 PATH 앞에 둔다. 없으면 PC 에 설치된 것을 쓴다.
# 다른 스크립트가 source 로 불러 쓴다 (build.sh). 작업 폴더(worktree)에서 불러도 원래 레포 폴더의 tools/ 를 쓴다.
#
#   . scripts/use-tools.sh [<레포 폴더>]
#   tools/ 예: tools/jdk-21…/bin/java(.exe) · tools/node-v22…/node(.exe)  — 공유 폴더의 tools.zip 을 풀어 둔다
#   tools/ 는 git 에 올리지 않는다(.gitignore).
# 종류: 안쪽
use_tools() {
  local root="${1:-$(git rev-parse --show-toplevel 2>/dev/null)}" tools common d
  tools="$root/tools"
  if [ ! -d "$tools" ]; then
    common="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
      && tools="$(cd "$(dirname "$common")" 2>/dev/null && pwd)/tools"
  fi
  [ -d "$tools" ] || return 0
  TOOLS_USED=""
  for d in "$tools"/jdk*/; do
    [ -x "${d}bin/java" ] || [ -x "${d}bin/java.exe" ] || continue
    export JAVA_HOME="${d%/}"; PATH="$JAVA_HOME/bin:$PATH"; TOOLS_USED="JDK"; break
  done
  for d in "$tools"/node*/; do
    [ -x "${d}node" ] || [ -x "${d}node.exe" ] || continue
    PATH="${d%/}:$PATH"; TOOLS_USED="${TOOLS_USED:+$TOOLS_USED · }Node"; break
  done
  export PATH
  [ -z "$TOOLS_USED" ] || echo "도구: tools/ 의 $TOOLS_USED 사용 ($tools)"
}
use_tools "$@"
