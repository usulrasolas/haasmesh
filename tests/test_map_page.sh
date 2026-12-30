# The mesh map page (dottop + data + dotbottom, as makebatmap.sh assembles it) works with the shipped jQuery
. "$(dirname "$0")/lib.sh"
J="$REPO/node_modules/jquery"
check "jquery.min.js is shipped where the page loads it from" test -s "$J/dist/jquery.min.js"
check "the jQuery licence is shipped" test -s "$J/LICENSE.txt"
check "shipped jQuery is 3.8.0" grep -q "jQuery v3\.8\.0 " "$J/dist/jquery.min.js"
check "only those two jQuery files are shipped" sh -c "test \"\$(cd '$J' && find . -type f | sort | tr '\n' ' ')\" = './LICENSE.txt ./dist/jquery.min.js '"
if ! command -v node >/dev/null 2>&1 || ! node -e "require('playwright')" 2>/dev/null; then
  echo "SKIP - browser check (needs node and playwright with Chromium)"; finish; exit 0
fi
# same layout as on a node: /www/dotbat.html, /www/springy, and node_modules one level up
mkdir -p "$TMP/site/www"; cp -r "$REPO/springy" "$TMP/site/www/"; cp -r "$REPO/node_modules" "$TMP/site/"
cat "$REPO/dottop.html" "$REPO/tests/fixtures/mapdata.html" "$REPO/dotbottom.html" > "$TMP/site/www/dotbat.html"
node "$REPO/tests/map_page_check.js" "$TMP/site/www/dotbat.html" > "$TMP/out" 2>&1; rc=$?
[ $rc -eq 0 ] || cat "$TMP/out"
check "the map page builds its graph with no script errors" test $rc -eq 0
finish
