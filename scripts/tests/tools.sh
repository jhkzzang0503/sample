# 시험 묶음 tools — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh tools 로
# shellcheck shell=bash
# 묶음순서: 56
# 설명: tools.sh — 무설치 도구 받기(해시 · 크기가 다르면 제자리에 두지 않음 · 끊겨도 반쪽 파일 없음 · 있고 맞으면 안 받음 · 다르면 알림) · 확인 · 내부망 묶음 만들기 · 풀기(경로 · 해시 · 덮어쓰기) · 작업 폴더에서 같은 tools/ · 목록에 한 줄만 더하기 (가짜 파일 · file:// 주소만 · 네트워크 없음)
# ============================================================ tools
t_tools() {
  echo "[tools] 무설치 도구 — 받기 · 확인 · 묶음 만들기 · 풀기 (가짜 파일)"
  local R="$W/tools-repo" R2="$W/tools-repo2" FD="$W/tools-dl" LST="$W/tools.list" py="" c
  mkdir -p "$R/scripts" "$R2/scripts" "$FD" || { bad "시험 폴더 준비 실패"; return; }
  for c in python3 python; do command -v "$c" >/dev/null 2>&1 && "$c" -I -c 'import zipfile' >/dev/null 2>&1 && { py="$c"; break; }; done
  [ -n "$py" ] || { bad "python 이 없어 zip 시험을 준비하지 못함"; return; }
  for d in "$R" "$R2"; do git -C "$d" init -q || { bad "시험 레포 준비 실패"; return; }; cp "$HERE/tools.sh" "$HERE/use-tools.sh" "$d/scripts/"; done
  printf 'FAKE-A\n' > "$FD/a.bin"
  printf 'FAKE-INNER\n' > "$FD/inner.exe"
  "$py" -I -c 'import sys,zipfile; z=zipfile.ZipFile(sys.argv[1],"w"); z.write(sys.argv[2],"inner.exe"); z.writestr("README.txt","x"); z.close()' "$FD/z.zip" "$FD/inner.exe"
  "$py" -I -c 'import sys,zipfile; z=zipfile.ZipFile(sys.argv[1],"w"); z.writestr("a.json","{}"); z.close()' "$FD/db.zip"
  local WD U; WD="$(cd "$W" && { cygpath -m "$PWD" 2>/dev/null || pwd; })"; case "$WD" in /*) U="file://$WD/tools-dl" ;; *) U="file:///$WD/tools-dl" ;; esac
  local SA SZ SI SD; SA="$(sha256sum "$FD/a.bin" | cut -d' ' -f1)"; SZ="$(sha256sum "$FD/z.zip" | cut -d' ' -f1)"; SI="$(sha256sum "$FD/inner.exe" | cut -d' ' -f1)"; SD="$(sha256sum "$FD/db.zip" | cut -d' ' -f1)"
  local BA ZA ZZ; BA="$(wc -c < "$FD/a.bin" | tr -d ' ')"; ZZ="$(wc -c < "$FD/z.zip" | tr -d ' ')"
  mklist() {   # mklist <a 의 주소 이름> <a 의 sha> — 가짜 목록
    cat > "$LST" <<EOF
# 시험용 목록
fakea | file | v1 | $U/$1 | $BA | $2 | fa/a.bin | MIT | -
fakez | zip | v1 | $U/z.zip | $ZZ | $SZ | fz/inner.exe | MIT | inner.exe=$SI
fakel | local | 1 | - | - | - | fl | PD | bin/x
fakedb | data | - | $U/db.zip | - | - | vulndb/osv-scalibr/Maven/all.zip | x | -
EOF
  }
  tl() { ( cd "$R" && TOOLS_TEST_LIST="$LST" bash scripts/tools.sh "$@" ); }
  tl2() { ( cd "$R2" && TOOLS_TEST_LIST="$LST" bash scripts/tools.sh "$@" ); }
  mklist a.bin "$SA"
  # 받기 — 해시가 다르면 제자리에 두지 않는다
  mklist a.bin "0000000000000000000000000000000000000000000000000000000000000000"
  check "get 해시가 다르면 종료 2 · 제자리에 두지 않음" 2 "해시가 다름" "✅ 받음" -- tl get fakea
  [ -z "$(find "$R/tools" -type f 2>/dev/null)" ] && ok "해시가 다르면 tools/ 에 파일이 하나도 남지 않음(임시 파일 포함)" || bad "해시가 다른데 파일이 남음: $(find "$R/tools" -type f)"
  mklist a.bin "$SA"; sed -i "s/| $BA |/| 1 |/" "$LST"
  check "get 크기가 다르면 종료 2" 2 "크기가 다름" "✅ 받음" -- tl get fakea
  [ -z "$(find "$R/tools" -type f 2>/dev/null)" ] && ok "크기가 다르면 파일이 남지 않음" || bad "크기가 다른데 파일이 남음"
  mklist 없는.bin "$SA"
  check "get 받기가 실패하면(없는 주소) 종료 2 · 받는 명령과 내부망 안내" 2 "내부망" "✅ 받음" -- tl get fakea
  [ -z "$(find "$R/tools" -type f 2>/dev/null)" ] && ok "받기가 실패하면 반쪽 파일이 남지 않음" || bad "받기 실패 뒤 파일이 남음: $(find "$R/tools" -type f)"
  # 받기 — 정상 · 이미 있으면 안 받음 · 다르면 알림
  mklist a.bin "$SA"
  check "get 이름 없이 → 받는 도구(file · zip)를 모두 받아 둠" 0 "✅ 받음 · 해시 일치: fakez" "fakel" -- tl get
  [ -f "$R/tools/fa/a.bin" ] && [ "$(sha256sum "$R/tools/fz/inner.exe" | cut -d' ' -f1)" = "$SI" ] && ok "file 은 그대로 · zip 은 안의 파일 하나만 둘 자리에 있음" || bad "받은 파일 자리 이상"
  [ -z "$(find "$R/tools" -name '.get-*' -o -name '*.part')" ] && ok "받은 뒤 임시 파일이 남지 않음" || bad "임시 파일이 남음"
  mklist 없는.bin "$SA"
  check "get 이미 있고 해시가 맞으면 다시 받지 않음(주소가 틀려도 성공)" 0 "이미 있음" "받는 중" -- tl get fakea
  printf 'HAND-MADE\n' > "$R/tools/fa/a.bin"
  mklist a.bin "$SA"
  check "get 목록과 다른 파일이 이미 있으면 무엇이 다른지 알리고 덮어쓰지 않음(종료 2)" 2 "이미 있으나 목록과 다름" "✅" -- tl get fakea
  [ "$(cat "$R/tools/fa/a.bin")" = "HAND-MADE" ] && ok "덮어쓰지 않아 손으로 둔 파일이 그대로" || bad "덮어써 버림"
  check "get --replace 는 받아서 해시가 맞을 때만 바꿈" 0 "✅ 받음" "" -- tl get --replace fakea
  [ "$(sha256sum "$R/tools/fa/a.bin" | cut -d' ' -f1)" = "$SA" ] && ok "바뀐 파일이 목록의 해시와 같음" || bad "바꾸지 못함"
  # zip 안 파일의 해시가 다르면 제자리에 두지 않음
  sed -i "s/inner.exe=$SI/inner.exe=1111111111111111111111111111111111111111111111111111111111111111/" "$LST"; rm -rf "$R/tools/fz"
  check "get zip 에서 꺼낸 파일의 해시가 다르면 종료 2 · 두지 않음" 2 "꺼낸 inner.exe 의 해시가 다름" "✅ 받음" -- tl get fakez
  [ ! -e "$R/tools/fz/inner.exe" ] && ok "꺼낸 파일이 다르면 둘 자리가 비어 있음" || bad "다른 파일이 제자리에 놓임"
  mklist a.bin "$SA"; tl get fakez >/dev/null 2>&1
  # 확인
  check "check 모두 있으면 종료 0 · 버전을 보임(받은 기록)" 0 "fakea v1 — 있음" "❌" -- tl check
  check "check 안 받는 도구(local)가 없어도 막지 않고 알림" 0 "fakel — 없음" "" -- tl check
  rm -f "$R/tools/fa/a.bin"
  check "check 없으면 종료 1 · 받는 명령과 내부망에서 할 일을 알림" 1 "내부망" "✅ fakea" -- tl check fakea
  tl get fakea >/dev/null 2>&1; printf 'x' >> "$R/tools/fa/a.bin"
  check "check 크기가 다르면 종료 1" 1 "크기가 다름" "" -- tl check fakea
  tl get --replace fakea >/dev/null 2>&1
  sed -i "s/^fakea | file | v1/fakea | file | v2/" "$LST"
  check "check 기록한 버전과 목록의 버전이 다르면 무엇이 다른지 알림(종료 1)" 1 "버전이 다름: 있는 것 v1 · 목록 v2" "" -- tl check fakea
  sed -i "s/^fakea | file | v2/fakea | file | v1/" "$LST"
  # 같은 크기로 바뀐 파일은 평소 확인은 통과하고 --full 만 잡는다
  printf 'FAKE-B\n' > "$R/tools/fa/a.bin"
  check "check 평소(빠른)는 크기만 봄 — 같은 크기의 다른 파일은 통과" 0 "fakea v1 — 있음" "" -- tl check fakea
  check "check --full 은 해시까지 견줘 잡음" 1 "해시가 다름" "" -- tl check --full fakea
  tl get --replace fakea >/dev/null 2>&1
  # 목록에 한 줄만 더하면 된다
  printf 'fakeb | file | v1 | %s/a.bin | %s | %s | fb/b.bin | MIT | -\n' "$U" "$BA" "$SA" >> "$LST"
  check "목록에 한 줄만 더하면 get 이 그 도구도 받음" 0 "✅ 받음 · 해시 일치: fakeb" "" -- tl get fakeb
  check "목록에 없는 이름 → 종료 2" 2 "목록에 없는 이름" "" -- tl get 없는이름
  check "path 는 tools/ 안 파일 경로를 출력" 0 "tools/fb/b.bin" "" -- tl path fakeb
  # 취약점 자료 — get --vuln-db 는 받은 날 · 크기를 기록하고, 평소 get 은 받지 않는다
  check "get(옵션 없이)은 취약점 자료를 받지 않음" 0 "" "취약점 자료" -- tl get fakea
  [ ! -e "$R/tools/vulndb" ] && ok "옵션 없이는 vulndb 가 없음" || bad "옵션 없이 자료가 생김"
  check "get --vuln-db 는 자료를 받고 받은 날을 기록" 0 "✅ 받음: fakedb" "" -- tl get --vuln-db fakedb
  check "check 는 취약점 자료의 받은 날을 보임" 0 "취약점 자료: fakedb · 받은 날 $(date -u +%Y-%m-%d)" "" -- tl check
  # 묶음 만들기 · 풀기 (다른 빈 폴더 · 인터넷 없이)
  mkdir -p "$R/tools/fl/bin" "$R/tools/fl/lib"; echo X > "$R/tools/fl/bin/x"; echo Y > "$R/tools/fl/lib/y z.dll"
  local B="$W/tools-bundle.tar.gz"
  check "bundle 은 묶음 파일 하나를 만들고 들어간 도구를 알림 · 취약점 자료는 넣지 않았다고 알림" 0 "묶음 만듦" "취약점 자료: fakedb" -- tl bundle "$B"
  grep -qF "넣지 않음" <<< "$OUT" && ok "취약점 자료를 안 넣었다고 알림" || bad "안 넣은 것을 알리지 않음" "$OUT"
  grep -q vulndb <<< "$(tar -tzf - < "$B")" && bad "--vuln-db 없이 만든 묶음에 취약점 자료가 들어 있음" || ok "--vuln-db 없이는 묶음에 취약점 자료가 없음"
  check "bundle 은 이미 있는 파일을 덮어쓰지 않음" 2 "이미 있는 파일" "" -- tl bundle "$B"
  mklist 없는.bin "$SA"   # 받는 주소를 모두 끊고 풀기만으로 되는지 본다
  check "unpack 은 인터넷 없이(받는 주소가 모두 틀려도) 빈 tools/ 에 풀고 해시까지 확인 · 종료 0" 0 "풀었음" "❌" -- tl2 unpack "$B"
  [ "$(cat "$R2/tools/fl/lib/y z.dll")" = "Y" ] && [ "$(sha256sum "$R2/tools/fz/inner.exe" | cut -d' ' -f1)" = "$SI" ] && ok "풀린 파일 내용이 같음(공백 든 이름 포함)" || bad "풀린 것이 다름"
  check "unpack 뒤 check --full 통과" 0 "fakez v1 — 있음 · 해시 맞음" "❌" -- tl2 check --full fakea fakez fakel
  check "unpack 같은 묶음을 다시 풀어도 같은 파일이라 막지 않음" 0 "풀었음" "" -- tl2 unpack "$B"
  # 드라이브 글자가 든 경로(C:/…)의 묶음 — tar 가 「C 라는 다른 컴퓨터」로 읽지 않는지(실제로 겪음). Git Bash 에서만 그런 경로가 있다
  if command -v cygpath >/dev/null 2>&1; then
    local DB; DB="$(cygpath -m "$W")/tools-drive.tar.gz"
    check "bundle · unpack 은 C:/… 모양의 묶음 경로에서도 된다" 0 "묶음 만듦" "Cannot" -- tl bundle "$DB" fakea
    check "unpack C:/… 경로" 0 "풀었음" "Cannot" -- tl2 unpack "$DB"
  else skip 2; fi
  # 이미 있는 것이 다르면 알리고 멈춤
  printf 'LOCAL-DIFF\n' > "$R2/tools/fa/a.bin"
  check "unpack 이미 있는 도구가 다르면 알리고 풀지 않음(종료 2)" 2 "풀지 않음" "풀었음" -- tl2 unpack "$B"
  [ "$(cat "$R2/tools/fa/a.bin")" = "LOCAL-DIFF" ] && ok "덮어쓰지 않아 있던 파일이 그대로" || bad "있던 파일이 바뀜"
  check "unpack --overwrite 는 묶음의 것으로 덮음" 0 "풀었음" "" -- tl2 unpack --overwrite "$B"
  [ "$(sha256sum "$R2/tools/fa/a.bin" | cut -d' ' -f1)" = "$SA" ] && ok "덮은 파일이 묶음의 것과 같음" || bad "덮이지 않음"
  # 위험한 묶음 · 깨진 묶음은 아무것도 풀지 않는다
  local EV="$W/tools-ev" R3="$W/tools-repo3"; mkdir -p "$EV/sub" "$R3/scripts"; git -C "$R3" init -q; cp "$HERE/tools.sh" "$HERE/use-tools.sh" "$R3/scripts/"
  echo evil > "$EV/sub/f"
  tar -czf "$W/ev1.tgz" -C "$EV/sub" --transform 's,^,../,' f 2>/dev/null
  tar -czPf "$W/ev2.tgz" "$EV/sub/f" 2>/dev/null
  tl3() { ( cd "$R3" && TOOLS_TEST_LIST="$LST" bash scripts/tools.sh "$@" ); }
  check "unpack 묶음 안 경로가 .. 로 tools/ 밖이면 풀지 않음" 2 "tools/ 밖을 가리킴" "풀었음" -- tl3 unpack "$W/ev1.tgz"
  check "unpack 묶음 안 경로가 절대 경로이면 풀지 않음" 2 "tools/ 밖을 가리킴" "풀었음" -- tl3 unpack "$W/ev2.tgz"
  [ ! -e "$W/f" ] && [ ! -e "$R3/tools" -o -z "$(find "$R3/tools" -type f 2>/dev/null)" ] && ok "위험한 묶음에서 아무것도 풀리지 않음" || bad "위험한 묶음에서 파일이 풀림"
  mkdir -p "$W/tools-tamper" && tar -xzf "$B" -C "$W/tools-tamper" && printf 'tamper' >> "$W/tools-tamper/fa/a.bin" && tar -czf "$W/tamper.tgz" -C "$W/tools-tamper" .
  check "unpack 안의 파일이 장부와 다르면(옮기다 깨짐) 제자리에 두지 않음" 2 "해시가 장부와 다름" "풀었음" -- tl3 unpack "$W/tamper.tgz"
  [ -z "$(find "$R3/tools" -type f 2>/dev/null)" ] && ok "깨진 묶음에서 tools/ 에 파일이 남지 않음(임시 폴더 포함)" || bad "깨진 묶음에서 파일이 남음: $(find "$R3/tools" -type f | head -3)"
  echo "not a tar" > "$W/bad.tgz"
  check "unpack tar 가 아닌 파일 → 종료 2" 2 "읽지 못함" "풀었음" -- tl3 unpack "$W/bad.tgz"
  # 취약점 자료를 넣은 묶음 — 자료 날짜가 풀 때도 보임
  check "bundle --vuln-db 는 취약점 자료와 날짜를 보임" 0 "취약점 자료: fakedb · 받은 날" "넣지 않음" -- tl bundle "$W/tools-db.tar.gz" --vuln-db fakea
  check "unpack 은 취약점 자료의 날짜를 다시 보임" 0 "취약점 자료: fakedb · 받은 날" "" -- tl3 unpack "$W/tools-db.tar.gz"
  [ -f "$R3/tools/vulndb/osv-scalibr/Maven/all.zip" ] && ok "풀린 곳에 취약점 자료가 있음" || bad "취약점 자료가 풀리지 않음"
  # 두 번째 눈 1회차 (#1290) — 임시 이름 · 끊기 · 목록과 다른 묶음 · 0바이트 · 자료 확인 · 덜 바뀐 풀기
  local ST="$W/tools-stub" LOG="$W/curl.log"; mkdir -p "$ST"
  printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = -o ] && echo "$2" >> "%s"; shift; done\n[ -z "${STUB_KILL:-}" ] || kill -TERM $PPID\nexit 1\n' "$LOG" > "$ST/curl"; chmod +x "$ST/curl"
  rm -rf "$R/tools"; : > "$LOG"
  PATH="$ST:$PATH" tl get fakea >/dev/null 2>&1; PATH="$ST:$PATH" tl get fakea >/dev/null 2>&1
  [ "$(wc -l < "$LOG" | tr -d ' ')" = 2 ] && [ "$(sort -u "$LOG" | wc -l | tr -d ' ')" = 2 ] && ok "get 받는 임시 이름은 실행마다 다름(두 창이 겹쳐도 남의 반쪽 파일을 두지 않음)" || bad "임시 이름이 같음" "$(cat "$LOG")"
  : > "$LOG"
  STUB_KILL=1 PATH="$ST:$PATH" check "get 은 TERM 을 받으면 바로 끝냄(종료 143)" 143 "" "" -- tl get fakea fakez
  [ "$(wc -l < "$LOG" | tr -d ' ')" = 1 ] && ok "끊긴 뒤 다음 도구를 이어 받지 않음" || bad "끊긴 뒤에도 이어 받음" "$(cat "$LOG")"
  mklist a.bin "$SA"; tl get >/dev/null 2>&1
  : > "$R/tools/fz/inner.exe"
  check "check 는 빠른 확인에서도 0바이트 zip 도구를 잡음" 1 "해시가 다름" "" -- tl check fakez
  tl get --replace fakez >/dev/null 2>&1
  check "check 자료 이름을 주면 없을 때 말하고 종료 1" 1 "취약점 자료 없음" "" -- tl check fakedb
  tl get --vuln-db fakedb >/dev/null 2>&1; printf 'x' >> "$R/tools/vulndb/osv-scalibr/Maven/all.zip"
  check "check --full 은 취약점 자료가 받은 기록의 해시와 다르면 종료 1" 1 "해시가 다름" "" -- tl check --full
  local BB="$W/broken.tar.gz"
  check "bundle --vuln-db 는 받은 기록과 다른 취약점 자료를 묶지 않음(종료 2)" 2 "해시가 다름" "묶음 만듦" -- tl bundle "$BB" --vuln-db fakea
  [ ! -e "$BB" ] && ok "망가진 자료로는 묶음 파일이 생기지 않음" || bad "묶음이 생김" "$BB"
  printf '#!/bin/sh\nprintf half\nkill -TERM $PPID\nexit 1\n' > "$ST/tar"; chmod +x "$ST/tar"; rm -f "$BB"
  PATH="$ST:$PATH" check "bundle 은 TERM 을 받으면 바로 끝냄(종료 143)" 143 "" "묶음 만듦" -- tl bundle "$BB" fakea
  [ ! -e "$BB.part" ] && [ ! -e "$BB" ] && ok "끊긴 bundle 은 .part 를 남기지 않음" || bad ".part 가 남음" "$(ls "$W"/broken*)"
  rm -f "$ST/tar"
  rm -rf "$R2/tools"; cp "$LST" "$W/tools.list.keep"; mklist a.bin "0000000000000000000000000000000000000000000000000000000000000000"
  check "unpack 은 지금 목록과 다른 묶음이면 --overwrite 여도 두지 않음(종료 2)" 2 "아무것도 두지 않음" "풀었음" -- tl2 unpack --overwrite "$B"
  [ -z "$(find "$R2/tools" -type f 2>/dev/null)" ] && ok "목록과 다른 묶음에서 tools/ 에 파일이 생기지 않음" || bad "파일이 생김" "$(find "$R2/tools" -type f)"
  cp "$W/tools.list.keep" "$LST"; rm -rf "$R2/tools"; mkdir -p "$R2/tools/fa/a.bin"   # 둘 자리에 폴더가 있어 두기가 실패
  check "unpack 이 두다 실패하면 일부만 바뀌었을 수 있다고 알림" 2 "일부만 바뀌었을 수 있음" "풀었음" -- tl2 unpack "$B"
  rm -rf "$R2/tools"
  check "실제 tools.list 가 읽힘 — path osv-scanner 종료 0(목록 모양이 틀리면 잡힘)" 0 "osv-scanner/osv-scanner_windows_amd64.exe" "" -- bash -c "cd '$R' && TOOLS_TEST_LIST='$HERE/tools.list' bash scripts/tools.sh path osv-scanner"
  # 실제 목록의 자료 자리 — OSV-Scanner 2.7.1 은 <자료 폴더>/osv-scalibr/<생태계>/all.zip 만 읽는다(osv-scanner/ 로 두면 「자료 없음」 · 실제로 겪음)
  check "실제 tools.list 의 취약점 자료 자리는 모두 vulndb/osv-scalibr/<생태계>/all.zip" 0 "2" "" -- bash -c 'awk -F"|" "/^[^#]/ && \$2 ~ /data/ {gsub(/ /,\"\",\$7); if (\$7 !~ /^vulndb\/osv-scalibr\/(Maven|npm)\/all\.zip$/) bad=1; n++} END {print n; exit bad}" "$1"' _ "$HERE/tools.list"
  # 작업 폴더(worktree)에서 돌려도 원래 레포의 tools/ 하나를 함께 씀
  rm -rf "$R/tools"; mklist a.bin "$SA"
  git -C "$R" add -A scripts && git -C "$R" commit -qm init && git -C "$R" worktree add -q "$W/tools-wt" -b wt 2>/dev/null || { bad "시험 worktree 준비 실패"; return; }
  ( cd "$W/tools-wt" && TOOLS_TEST_LIST="$LST" bash scripts/tools.sh get fakea >/dev/null 2>&1 )
  [ -f "$R/tools/fa/a.bin" ] && [ ! -e "$W/tools-wt/tools" ] && ok "작업 폴더에서 받아도 원래 레포의 tools/ 에 놓이고 작업 폴더에는 tools/ 가 생기지 않음" || bad "작업 폴더에서 받은 위치가 다름"
  check "작업 폴더에서 check 도 원래 레포의 tools/ 를 봄" 0 "fakea v1 — 있음" "" -- bash -c "cd '$W/tools-wt' && TOOLS_TEST_LIST='$LST' bash scripts/tools.sh check fakea"
}

bundle_tools() { t_tools; }
