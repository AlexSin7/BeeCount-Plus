#!/usr/bin/env bash
# Deterministic fixture in a fresh test-only clone. Never package this checkout.
source "$(dirname "$0")/common"
fixture=$(mktemp -d "$root/.run/golden.XXXXXXXX")
git clone -q --local --no-checkout "$up" "$fixture"
git -C "$fixture" checkout -q --detach "$sha"
git -C "$fixture" apply "$root/patches/bridge.patch"
cp -R integration_test "$fixture/plus_golden"
cd "$fixture"
python3 - <<'PY'
from pathlib import Path
for relative in ['calendar/bindings/calendar_actions.dart','calendar/widgets/calendar_month_view.dart','main/analytics_page.dart','main/analytics/bindings/analytics_data.dart','main/analytics/widgets/analytics_trend.dart']:
    file=Path('lib/pages')/relative
    original=file.read_text()
    if 'DateTime.now()' not in original: raise SystemExit('请审核新版本的时间来源 '+relative)
    file.write_text(original.replace('DateTime.now()', 'DateTime(2026,12,23,12,30)'))
# The account image was recorded on Dec 24 with a Dec 23 debit.
for relative in ['account/detail/controllers/account_detail_controller.dart',
                 'account/overview/bindings/account_overview.dart']:
    file = Path('lib/pages') / relative
    original = file.read_text()
    if 'DateTime.now()' not in original:
        raise SystemExit('请审核账户图表日期来源 ' + relative)
    file.write_text(original.replace('DateTime.now()', 'DateTime(2026,12,24,12,30)'))
PY
export FLUTTER_ROOT="${FLUTTER_ROOT:-$(cd "$(dirname "$(command -v flutter)")/.." && pwd -P)}"
flutter pub get ${PLUS_OFFLINE:+--offline}
flutter test --no-pub -r expanded --dart-define=PLUS_CAPTURE=true plus_golden/host_test.dart
