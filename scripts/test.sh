#!/bin/zsh
# Runs the automated tests inside the real app. Exit code 0 only if every test passes.
set -e
cd "${0:A:h}/.."
[ -x build/FreeMDStudio.app/Contents/MacOS/FreeMDStudio ] || scripts/build.sh
TMP=$(mktemp -d)
echo "# Tests" > "$TMP/test.md"
set +e
FMV_TEST_SCRIPT="$PWD/tests/ui-tests.js" FMV_TEST_OUT="$TMP/report.txt" \
  perl -e 'alarm 120; exec @ARGV' build/FreeMDStudio.app/Contents/MacOS/FreeMDStudio -AppleLanguages '(fr)' "$TMP/test.md" >/dev/null 2>&1
CODE=$?
set -e
cat "$TMP/report.txt" 2>/dev/null || echo "Aucun rapport : l'application n'a pas terminé les tests."
rm -rf "$TMP"
exit $CODE
