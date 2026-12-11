#!/bin/sh
# Blocks code patterns that are security or correctness risks in this app.
# Run from the repository root:  sh tool/forbidden_patterns.sh
# Used by CI and by the pre-commit hook. Exit code 1 means a rule was broken.

status=0

# check <description> <extended regex> <path>...
check() {
  description=$1
  pattern=$2
  shift 2
  matches=$(grep -rnE --include='*.dart' --exclude='*.g.dart' "$pattern" "$@" 2>/dev/null)
  if [ -n "$matches" ]; then
    echo "FORBIDDEN: $description"
    echo "$matches" | sed 's/^/    /'
    status=1
  fi
}

# Logging user data is the easiest way to leak it. Use AppLogger.
check "print()/debugPrint() in app code (use AppLogger)" \
  '(^|[^A-Za-z_.])(print|debugPrint)\(' lib

# SQL statement logging would write amounts, merchants and notes to logcat.
check "Drift statement logging must stay off" \
  'logStatements:[[:space:]]*true' lib

# The database key must only ever come from DbKeyStore.
check "hard-coded database key" \
  "PRAGMA (re)?key[[:space:]]*=[[:space:]]*'(raw:)?[0-9a-fA-F]{8,}" lib

# Money is integer minor units; parsing it as a double loses cents.
check "double.parse/tryParse on money in domain or data code (use MoneyParser)" \
  'double\.(try)?[pP]arse\(' lib/features lib/core/money

# Tests freeze time through package:clock; DateTime.now() bypasses that.
check "DateTime.now() (use clock.now() from package:clock)" \
  'DateTime\.now\(\)' lib

# The app is offline by design.
check "network client in app code" \
  "package:(http|dio)/|HttpClient\(|Image\.network\(|NetworkImage\(" lib

# Plain-text key/value storage must not be used for anything.
check "shared_preferences (use the encrypted database or SecureStore)" \
  'package:shared_preferences' lib

# Notification text can appear on the lock screen: never format money into it.
check "money formatting inside reminders (never include amounts in notifications)" \
  'MoneyFormatter|moneyFormatterProvider' lib/features/reminders lib/core/platform/notification_gateway.dart lib/core/platform/planned_reminder.dart

if [ -f env.json ] || [ -f .env ]; then
  echo "FORBIDDEN: env.json / .env must not exist in the repository"
  status=1
fi

if [ "$status" -eq 0 ]; then
  echo "forbidden_patterns: OK"
fi
exit $status
