# 시험 묶음 parallel — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh parallel 로
# shellcheck shell=bash
# 묶음순서: 130
# 설명: test-scripts.sh 묶음 여럿 동시 실행 (#959) — 묶음 이름 여럿 · 출력은 준 순서대로 묶음마다 한 덩어리 · 합계 · 종료 코드가 TEST_SCRIPTS_JOBS=1(차례로)과 같음 · 실제로 동시에 돎 · 한 묶음 실패 · 중단돼도 나머지 결과가 나오고 실패 · 모르는 이름이 있으면 아무것도 안 돌림 · 동시 수 설정(기본값 · 1 · 잘못된 값)
# ============================================================ parallel (#959)
# 실행기(test-scripts.sh)의 사본 + 가짜 묶음으로 시험한다 — 진짜 묶음은 돌리지 않는다
t_parallel() {
  echo "[parallel] test-scripts.sh 묶음 여럿 동시 실행 (#959) — 가짜 묶음 사본"
  local P="$W/parallel" S="$W/parallel/scripts" norm out1 outN
  mkdir -p "$S/tests" "$P/mark" || { bad "시험 폴더 준비 실패"; return; }
  cp "$HERE/test-scripts.sh" "$HERE/wsl-run.sh" "$S/"; cp "$HERE/tests/common.sh" "$S/tests/"
  export PAR_MARK="$P/mark"
  # p1 · p2 — 서로의 시작 표시를 보고 서로 본 것을 확인한 뒤 끝냄(각 단계 최대 3초): 동시에 돌면 서로를 보고, 차례로 돌면 못 봄. 출력은 어느 쪽이든 같음
  local n o
  for n in p1 p2; do
    o=p2; [ "$n" = p2 ] && o=p1
    printf '# 묶음순서: %s\nbundle_%s() {\n  touch "$PAR_MARK/ran-%s" "$PAR_MARK/%s.start"; local i\n  for i in $(seq 1 30); do [ -e "$PAR_MARK/%s.start" ] && { touch "$PAR_MARK/%s.saw-%s"; break; }; sleep 0.1; done\n  for i in $(seq 1 30); do [ -e "$PAR_MARK/%s.saw-%s" ] && break; sleep 0.1; done\n  rm -f "$PAR_MARK/%s.start"; ok "%s 사례"\n}\n' "${n#p}" "$n" "$n" "$n" "$o" "$n" "$o" "$o" "$n" "$n" "$n" > "$S/tests/$n.sh"
  done
  # q1 ~ q6 — 시작할 때 지금 도는 수를 기록하고, PAR_WANT 개가 시작할 때까지(길어야 30초) 붙들렸다가 1초 뒤 끝냄(더 많이 뜨면 그 사이에 잡힘): 동시 수 한도 시험
  for n in q1 q2 q3 q4 q5 q6; do
    printf '# 묶음순서: 6\nbundle_%s() {\n  mkdir -p "$PAR_MARK/run" "$PAR_MARK/st"; touch "$PAR_MARK/run/%s" "$PAR_MARK/st/%s"; ls "$PAR_MARK/run" | wc -l >> "$PAR_MARK/count"\n  local i; for i in $(seq 1 300); do [ "$(ls "$PAR_MARK/st" | wc -l)" -ge "${PAR_WANT:-1}" ] && break; sleep 0.1; done\n  sleep 1; rm -f "$PAR_MARK/run/%s"; ok "%s 사례"\n}\n' "$n" "$n" "$n" "$n" "$n" > "$S/tests/$n.sh"
  done
  printf '# 묶음순서: 3\nbundle_p3() { ok "p3 사례 하나"; ok "p3 사례 둘"; }\n' > "$S/tests/p3.sh"
  printf '# 묶음순서: 3\nbundle_p4() { ok "p4 사례"; }\n' > "$S/tests/p4.sh"   # p3 · p4 — 바로 끝남(표 제목만 보는 사례용)
  printf '# 묶음순서: 4\nbundle_f1() { bad "f1 일부러 실패"; ok "f1 통과 사례"; }\n' > "$S/tests/f1.sh"
  printf '# 묶음순서: 5\nbundle_f2() { ok "f2 사례"; exit 3; }\n' > "$S/tests/f2.sh"   # 결과 줄 없이 중단
  norm() { sed -E 's/[0-9]+초/N초/; s/ +[0-9]+s$/ Ns/'; }   # 시간만 지움
  local run="env TEST_SCRIPTS_JOBS=3 _AX_GITBASH_INNER=1 bash $S/test-scripts.sh"

  check "정상 — 묶음 이름 셋을 주면 준 순서대로 한 덩어리씩 · 합계 · 종료 0" 0 "결과: 통과 4 · 실패 0" "" -- $run p3 p1 p2
  out1="$OUT"
  local a b c
  a="$(grep -n 'p3 사례 하나' <<< "$out1" | cut -d: -f1)"; b="$(grep -n 'p1 사례' <<< "$out1" | cut -d: -f1)"; c="$(grep -n 'p2 사례' <<< "$out1" | cut -d: -f1)"
  [ -n "$a" ] && [ -n "$b" ] && [ -n "$c" ] && [ "$a" -lt "$b" ] && [ "$b" -lt "$c" ] && ok "출력은 준 순서(p3 → p1 → p2)대로 묶음마다 한 덩어리" || bad "출력 순서 이상" "$out1"
  [ -e "$PAR_MARK/p1.saw-p2" ] && [ -e "$PAR_MARK/p2.saw-p1" ] && ok "실제로 동시에 돎(두 묶음이 서로의 시작을 봄)" || bad "동시에 돌지 않음" "$(ls "$PAR_MARK")"

  rm -f "$PAR_MARK"/*
  check "정상 — TEST_SCRIPTS_JOBS=1 이면 차례로(서로의 시작을 못 봄 · 표에 「차례로」)" 0 "차례로" "" -- env TEST_SCRIPTS_JOBS=1 _AX_GITBASH_INNER=1 bash "$S/test-scripts.sh" p3 p1 p2
  outN="$OUT"
  [ ! -e "$PAR_MARK/p1.saw-p2" ] && [ ! -e "$PAR_MARK/p2.saw-p1" ] && ok "JOBS=1 — 한 번에 한 묶음" || bad "JOBS=1 인데 동시에 돎" "$(ls "$PAR_MARK")"
  [ "$(norm <<< "$out1" | grep -v '묶음별 결과')" = "$(norm <<< "$outN" | grep -v '묶음별 결과')" ] && ok "동시 · 차례로 — 출력(시간 · 표 제목 제외)이 같음" || bad "동시 · 차례로 출력이 다름" "$(diff <(norm <<< "$out1") <(norm <<< "$outN"))"

  # 기본 동시 수 (#1395) — 4 · 코어가 더 적은 PC 는 코어 수. 1 이상의 숫자가 아닌 값(글자 · 0 · 음수 · 빈 값)도 기본
  local D v; D="$(nproc 2>/dev/null || echo 4)"; [ "$D" -lt 4 ] || D=4
  local title="동시 실행 최대 $D"; [ "$D" != 1 ] || title="차례로"
  for v in abc 0 -1 ""; do
    check "정상 — TEST_SCRIPTS_JOBS='$v' 는 기본 동시 수 (#1395)" 0 "$title" "" -- env TEST_SCRIPTS_JOBS="$v" _AX_GITBASH_INNER=1 bash "$S/test-scripts.sh" p3 p4
  done
  mkdir -p "$P/bin"; printf '#!/bin/sh\necho 2\n' > "$P/bin/nproc"; chmod +x "$P/bin/nproc"
  check "경계 — 코어가 4 보다 적으면 기본은 코어 수 (#1395)" 0 "동시 실행 최대 2" "" -- env -u TEST_SCRIPTS_JOBS PATH="$P/bin:$PATH" _AX_GITBASH_INNER=1 bash "$S/test-scripts.sh" p3 p4
  check "정상 — 같은 이름을 두 번 주면 한 번만" 0 "결과: 통과 2 · 실패 0" "" -- $run p3 p3

  check "예외 — 한 묶음 실패 · 다른 묶음 중단이어도 나머지 결과가 나오고 전체 실패" 1 "결과: 통과 3 · 실패 2" "" -- $run p3 f1 f2
  grep -q 'p3 사례 둘' <<< "$OUT" && grep -q 'f1 통과 사례' <<< "$OUT" && grep -qE '^  f2 +통과 [0-9]+ +실패 1 ' <<< "$OUT" && ok "실패 · 중단 묶음 옆의 결과도 모두 있음(f2 는 실패 1 로 셈)" || bad "나머지 결과가 빠짐" "$OUT"

  rm -rf "$PAR_MARK"; mkdir -p "$PAR_MARK"
  check "정상 — TEST_SCRIPTS_JOBS=2 면 서로 기다리는 묶음 셋이어도 동시에 최대 2" 0 "동시 실행 최대 2" "" -- env PAR_WANT=2 TEST_SCRIPTS_JOBS=2 _AX_GITBASH_INNER=1 bash "$S/test-scripts.sh" q1 q2 q3
  [ "$(sort -n "$PAR_MARK/count" | tail -1)" = 2 ] && [ "$(grep -c . "$PAR_MARK/count")" = 3 ] && grep -q 'q3 사례' <<< "$OUT" && ok "동시에 도는 묶음 수 최대 2 (셋 다 돌았고 한 번에 셋은 아님)" || bad "동시 수 한도 이상" "$(cat "$PAR_MARK/count" 2>/dev/null)"

  local six="q1 q2 q3 q4 q5 q6"
  rm -rf "$PAR_MARK"; mkdir -p "$PAR_MARK"
  check "정상 — 정하지 않으면 묶음 여섯이어도 기본 동시 수까지 (#1395)" 0 "$title" "" -- env -u TEST_SCRIPTS_JOBS PAR_WANT="$D" _AX_GITBASH_INNER=1 bash "$S/test-scripts.sh" $six
  [ "$(sort -n "$PAR_MARK/count" | tail -1 | tr -d ' ')" = "$D" ] && [ "$(grep -c . "$PAR_MARK/count")" = 6 ] && ok "기본 — 동시에 도는 묶음 최대 $D · 여섯 다 돎" || bad "기본 동시 수가 다름" "$(cat "$PAR_MARK/count" 2>/dev/null)"
  rm -rf "$PAR_MARK"; mkdir -p "$PAR_MARK"
  check "정상 — TEST_SCRIPTS_JOBS=6 이면 기본보다 큰 그 수로 (#1395)" 0 "동시 실행 최대 6" "" -- env PAR_WANT=6 TEST_SCRIPTS_JOBS=6 _AX_GITBASH_INNER=1 bash "$S/test-scripts.sh" $six
  [ "$(sort -n "$PAR_MARK/count" | tail -1 | tr -d ' ')" = 6 ] && ok "동시에 도는 묶음 최대 6" || bad "준 값으로 돌지 않음" "$(cat "$PAR_MARK/count" 2>/dev/null)"

  # 시작하지 않았음은 지우지 않는 표시(ran-*)와 출력으로 증명 — 묶음이 끝나면 지우는 start 표시로는 알 수 없음
  rm -rf "$PAR_MARK"; mkdir -p "$PAR_MARK"
  check "예외 — 모르는 이름이 하나라도 있으면 아무것도 안 돌고 종료 2" 2 "알 수 없는 묶음: zzz" "p1 사례" -- $run p1 zzz
  [ -z "$(ls "$PAR_MARK")" ] && ! grep -q '결과: 통과' <<< "$OUT" && ok "아무 묶음도 시작하지 않음(ran 표시 · 결과 줄 없음)" || bad "모르는 이름이 있는데 묶음이 돎" "$(ls "$PAR_MARK")"
  check "예외 — 이름 여럿에 all 이 섞이면 전체가 돌지 않고 종료 2 (순서 무관)" 2 "알 수 없는 묶음: all" "p1 사례" -- $run p1 all
  [ -z "$(ls "$PAR_MARK")" ] && ok "p1 all — 아무 묶음도 시작하지 않음" || bad "p1 all 인데 묶음이 돎" "$(ls "$PAR_MARK")"
  check "예외 — all 이 앞에 와도 같음" 2 "알 수 없는 묶음: all" "p1 사례" -- $run all p1
  [ -z "$(ls "$PAR_MARK")" ] && ok "all p1 — 아무 묶음도 시작하지 않음" || bad "all p1 인데 묶음이 돎" "$(ls "$PAR_MARK")"
  unset PAR_MARK
}

bundle_parallel() { t_parallel; }
