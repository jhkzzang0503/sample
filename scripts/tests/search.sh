# 시험 묶음 search — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh search 로
# shellcheck shell=bash
# 묶음순서: 129
# 설명: scripts/search/ — 지난 결정 · 기록 찾기. node --test 결과를 옮김(가짜 자료만 · GitHub 을 부르지 않음) · Node 가 없거나 시험 0개면 실패(#1262)
# ============================================================ search — scripts/search (#1262)
t_search() {
  echo "[search] node --test scripts/search/test"
  local node out rc line n=0 nf=0
  # tools/ 의 Node 를 먼저, 그다음 PC 것. WSL 에는 Linux Node 가 없을 수 있어 Windows 의 node.exe 를 쓴다
  node="$( { . "$HERE/use-tools.sh" "$HERE/.."; } >/dev/null 2>&1; command -v node || command -v node.exe)"
  # WSL 시험 실행기는 PATH 에서 /mnt/ 를 빼므로(wsl-run.sh) Windows 에 있는 node.exe 자리를 where.exe 로 묻는다
  if [ -z "$node" ] && [ -x /mnt/c/Windows/System32/where.exe ]; then
    node="$(cd /mnt/c && /mnt/c/Windows/System32/where.exe node 2>/dev/null | head -n 1)"; node="${node%$'\r'}"
    [ -z "$node" ] || node="$(wslpath -u "$node")"
  fi
  if [ -z "$node" ]; then bad "Node 를 찾지 못해 search 시험을 돌리지 못함 (node · node.exe)"; return; fi
  out="$(cd "$HERE/search" 2>/dev/null && "$node" --test --test-reporter=tap test/*.test.mjs 2>&1)"; rc=$?
  while IFS= read -r line; do
    line="${line%$'\r'}"
    # 시험이 하나도 없는 파일은 Node 가 파일 이름 한 줄을 「ok」로 낸다 — 시험으로 세지 않는다
    if [[ "$line" =~ ^ok\ [0-9]+\ -\ .*\.test\.mjs$ ]]; then continue; fi
    if [[ "$line" =~ ^ok\ [0-9]+\ -\ (.*)$ ]]; then ok "${BASH_REMATCH[1]}"; n=$((n+1))
    elif [[ "$line" =~ ^not\ ok\ [0-9]+\ -\ (.*)$ ]]; then bad "${BASH_REMATCH[1]}" "$out"; n=$((n+1)); nf=$((nf+1)); fi
  done <<< "$out"
  if [ "$n" = 0 ]; then bad "search 시험이 0개 돌았음 (종료 $rc)" "$out"
  elif [ "$rc" != 0 ] && [ "$nf" = 0 ]; then bad "node --test 가 실패로 끝남 (종료 $rc)" "$out"; fi
}

bundle_search() { t_search; }
