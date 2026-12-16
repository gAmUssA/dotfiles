#!/bin/bash
# Called by the fixed Tavily profile. Keep the token out of curl arguments.
set +x
set -euo pipefail

main() {
  local key="$TAVILY_API_KEY" data resp
  unset TAVILY_API_KEY
  if [[ -z "$key" || "$key" =~ [[:cntrl:]] ]]; then
    echo "Invalid Tavily credential" >&2
    return 3
  fi
  data=$(jq -n --arg q "$1" --argjson n "${2:-5}" \
    '{query:$q, max_results:$n, include_answer:true, search_depth:"basic"}')
  if ! resp=$(curl -qfsS --max-time 30 --header @- --header 'Content-Type: application/json' \
    --data-binary @/dev/fd/3 https://api.tavily.com/search 3<<<"$data" \
    <<<"Authorization: Bearer $key"); then
    echo "Tavily search failed" >&2
    return 4
  fi
  jq -er '
    select(.results | type == "array") |
    "ANSWER: \(.answer // "(none)")\n\nRESULTS:",
    (.results[] | "- \(.title)\n  \(.url)\n  \(.content)\n")' <<<"$resp"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
