#!/bin/zsh
# Downloads FOIA.gov's agency_components list, 50 per page, into $1
# (default: a temp folder) for build.py. Needs an api.data.gov key in
# ~/.config/custodian/foia-gov-api-key (DEMO_KEY allows ~10 calls).
set -euo pipefail
OUT=${1:-$(mktemp -d)}
KEY=$(cat ~/.config/custodian/foia-gov-api-key 2>/dev/null || echo DEMO_KEY)
mkdir -p "$OUT"
offset=0
while :; do
  file="$OUT/page_$(printf %04d $offset).json"
  curl -sf --get 'https://api.foia.gov/api/agency_components' \
    --data-urlencode "api_key=$KEY" --data-urlencode 'page[limit]=50' \
    --data-urlencode "page[offset]=$offset" \
    --data-urlencode 'include=agency,public_liaisons,request_form' -o "$file"
  echo "offset $offset: $(python3 -c "import json,sys;print(len(json.load(open(sys.argv[1]))['data']))" "$file")"
  python3 -c "import json,sys;sys.exit(0 if 'next' in json.load(open(sys.argv[1])).get('links',{}) else 1)" "$file" || break
  offset=$((offset + 50))
done
echo "$OUT"
