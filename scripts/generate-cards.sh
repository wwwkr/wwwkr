#!/usr/bin/env bash
# 프로필 카드 SVG 생성. 각 카드 서버를 잠깐 띄워 이미지를 받고 cards/ 에 저장한다.
# 실패한 카드는 기존 파일을 덮어쓰지 않는다(마지막 정상 이미지 유지).
# 필요: GH_PAT, 경로 STATS_DIR / TROPHY_DIR / GRAPH_DIR (의존성 설치 완료 상태)
set -uo pipefail

: "${GH_PAT:?GH_PAT 필요}"
OUT="${OUT_DIR:-cards}"
USER_NAME=wwwkr
mkdir -p "$OUT"

PAT_1="$GH_PAT" PORT=9001 node "$STATS_DIR/express.js" > /tmp/stats.log 2>&1 &
PIDS=($!)
GITHUB_TOKEN1="$GH_PAT" PORT=9002 ENV_TYPE=prod deno run -A "$TROPHY_DIR/main.ts" > /tmp/trophy.log 2>&1 &
PIDS+=($!)
TOKEN="$GH_PAT" PORT=9003 node "$GRAPH_DIR/dist/main.js" > /tmp/graph.log 2>&1 &
PIDS+=($!)
trap 'kill "${PIDS[@]}" 2>/dev/null' EXIT

for port in 9001 9002 9003; do
  for _ in $(seq 60); do
    curl -s -o /dev/null "http://127.0.0.1:$port/" && break
    sleep 1
  done
done

failed=0
fetch() { # fetch <파일명> <URL>
  local tmp; tmp=$(mktemp)
  if curl -sf -m 60 -o "$tmp" "$2" && grep -q '<svg' "$tmp" \
     && ! grep -qiE 'Something went wrong|Bad credentials|rate limit' "$tmp"; then
    mv "$tmp" "$OUT/$1"; echo "OK   $1"
  else
    rm -f "$tmp"; echo "FAIL $1 ($2)"; failed=1
  fi
}

fetch stats.svg     "http://127.0.0.1:9001/api?username=$USER_NAME&show_icons=true&theme=radical"
fetch top-langs.svg "http://127.0.0.1:9001/api/top-langs/?username=$USER_NAME&layout=compact"
fetch trophy.svg    "http://127.0.0.1:9002/?username=$USER_NAME&rank=SSS,SS,S,AAA,AA,A,B,C"
fetch activity.svg  "http://127.0.0.1:9003/graph?username=$USER_NAME&theme=react-dark"

exit $failed
