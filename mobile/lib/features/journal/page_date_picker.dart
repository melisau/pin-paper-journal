/// Chooses the calendar day of a page, so an entry can be written for an
/// earlier day. Drawn here instead of with showDatePicker so month and day
/// names follow the app's own language setting (English / Turkish).
///
/// The day is stored as the shared `YYYY-MM-DD` pageDate inside the encrypted
/// page payload, exactly like a page made today (SHARED_CONTRACT.md §4).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';

/// Earliest day a page can be dated.
final DateTime earliestPageDate = DateTime(1900);

/// Latest day a page can be dated: one year ahead, so planner pages for the
/// coming weeks still work.
DateTime latestPageDate([DateTime? now]) {
  final today = now ?? DateTime.now();
  return DateTime(today.year + 1, today.month, today.day);
}

const _monthsEn = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _monthsTr = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', //
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];
const _shortMonthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _shortMonthsTr = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
// Weeks start on Monday.
const _weekdaysEn = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _weekdaysTr = ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz'];

bool _turkish(BuildContext context) => L10n.of(context) == AppLanguage.tr;

/// "15 Dec 2026" / "15 Ara 2026". A value that is not a real day is shown as
/// stored; an empty one as "No date".
String formatPageDate(BuildContext context, String value) {
  final date = parseIsoDate(value);
  if (date == null) return value.trim().isEmpty ? context.t('No date') : value;
  final short = _turkish(context) ? _shortMonthsTr : _shortMonthsEn;
  return '${date.day} ${short[date.month - 1]} ${date.year}';
}

/// Shows the calendar and returns the chosen day as `YYYY-MM-DD`, or null
/// when the person cancels.
Future<String?> showPageDatePicker(BuildContext context, {required String initial}) => showDialog<String>(
      context: context,
      builder: (context) => PageDateDialog(initial: initial),
    );

class PageDateDialog extends StatefulWidget {
  const PageDateDialog({super.key, required this.initial, this.today});

  /// The page's current `YYYY-MM-DD` date (today when empty or invalid).
  final String initial;

  /// Overrides today's date in tests.
  final DateTime? today;

  @override
  State<PageDateDialog> createState() => _PageDateDialogState();
}

class _PageDateDialogState extends State<PageDateDialog> {
  late final DateTime _today = _dayOf(widget.today ?? DateTime.now());
  late final DateTime _last = latestPageDate(_today);
  late DateTime _selected = _clamp(parseIsoDate(widget.initial) ?? _today);
  late DateTime _month = DateTime(_selected.year, _selected.month);

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime _clamp(DateTime d) => d.isBefore(earliestPageDate) ? earliestPageDate : (d.isAfter(_last) ? _last : d);

  DateTime _clampMonth(DateTime month) {
    final first = DateTime(earliestPageDate.year, earliestPageDate.month);
    final last = DateTime(_last.year, _last.month);
    return month.isBefore(first) ? first : (month.isAfter(last) ? last : month);
  }

  bool get _canGoBack => _month.isAfter(DateTime(earliestPageDate.year, earliestPageDate.month));
  bool get _canGoForward => _month.isBefore(DateTime(_last.year, _last.month));

  void _showMonth(int year, int month) => setState(() => _month = _clampMonth(DateTime(year, month)));

  void _pick(DateTime day) => setState(() {
        _selected = _clamp(day);
        _month = DateTime(_selected.year, _selected.month);
      });

  bool _inRange(DateTime day) => !day.isBefore(earliestPageDate) && !day.isAfter(_last);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final months = _turkish(context) ? _monthsTr : _monthsEn;
    final weekdays = _turkish(context) ? _weekdaysTr : _weekdaysEn;
    final yesterday = DateTime(_today.year, _today.month, _today.day - 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leading = DateTime(_month.year, _month.month, 1).weekday - 1;
    final cells = <DateTime?>[
      for (var i = 0; i < leading; i++) null,
      for (var d = 1; d <= daysInMonth; d++) DateTime(_month.year, _month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    Widget dayCell(DateTime? day) {
      if (day == null) return const Expanded(child: SizedBox(height: Sizes.controlMd));
      final selected = day == _selected;
      final isToday = day == _today;
      final enabled = _inRange(day);
      final color = selected
          ? scheme.onPrimary
          : enabled
              ? scheme.onSurface
              : scheme.onSurface.withValues(alpha: .3);
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: '${day.day} ${months[day.month - 1]} ${day.year}',
          excludeSemantics: true,
          child: InkWell(
            key: ValueKey('page-date-day-${day.day}'),
            customBorder: const CircleBorder(),
            onTap: enabled ? () => _pick(day) : null,
            child: SizedBox(
              height: Sizes.controlMd,
              child: Center(
                child: Container(
                  width: Sizes.controlSm + Space.half,
                  height: Sizes.controlSm + Space.half,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? scheme.primary : null,
                    border: isToday && !selected ? Border.all(color: scheme.primary) : null,
                  ),
                  child: Text('${day.day}', style: theme.textTheme.bodyMedium?.copyWith(color: color)),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: Space.s2, vertical: Space.s3),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.s2, Space.s2, Space.s2, Space.s1),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.t('Choose a date'), style: theme.textTheme.titleLarge),
              const SizedBox(height: Space.half),
              Text(
                formatPageDate(context, isoDate(_selected)),
                key: const ValueKey('page-date-selected'),
                style: theme.textTheme.bodyLarge?.copyWith(color: scheme.primary),
              ),
              const SizedBox(height: Space.s1),
              Row(children: [
                IconButton(
                  key: const ValueKey('page-date-previous'),
                  tooltip: context.t('Previous month'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _canGoBack ? () => _showMonth(_month.year, _month.month - 1) : null,
                ),
                Expanded(
                  flex: 3,
                  child: DropdownButton<int>(
                    key: const ValueKey('page-date-month'),
                    isExpanded: true,
                    value: _month.month,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(months[m - 1], overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (m) {
                      if (m != null) _showMonth(_month.year, m);
                    },
                  ),
                ),
                const SizedBox(width: Space.s1),
                Expanded(
                  flex: 2,
                  child: DropdownButton<int>(
                    key: const ValueKey('page-date-year'),
                    isExpanded: true,
                    value: _month.year,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (var y = _last.year; y >= earliestPageDate.year; y--) DropdownMenuItem(value: y, child: Text('$y')),
                    ],
                    onChanged: (y) {
                      if (y != null) _showMonth(y, _month.month);
                    },
                  ),
                ),
                IconButton(
                  key: const ValueKey('page-date-next'),
                  tooltip: context.t('Next month'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _canGoForward ? () => _showMonth(_month.year, _month.month + 1) : null,
                ),
              ]),
              const SizedBox(height: Space.half),
              Row(children: [
                for (final w in weekdays)
                  Expanded(
                    child: Center(
                      child: Text(w, style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ),
                  ),
              ]),
              const SizedBox(height: Space.half),
              for (var row = 0; row < cells.length; row += 7) Row(children: [for (final day in cells.sublist(row, row + 7)) dayCell(day)]),
              const SizedBox(height: Space.s1),
              Wrap(spacing: Space.s1, runSpacing: Space.s1, children: [
                ActionChip(
                  key: const ValueKey('page-date-today'),
                  label: Text(context.t('Today')),
                  onPressed: () => _pick(_today),
                ),
                ActionChip(
                  key: const ValueKey('page-date-yesterday'),
                  label: Text(context.t('Yesterday')),
                  onPressed: () => _pick(yesterday),
                ),
              ]),
              const SizedBox(height: Space.s1),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'))),
                const SizedBox(width: Space.s1),
                FilledButton(
                  key: const ValueKey('page-date-confirm'),
                  onPressed: () => Navigator.pop(context, isoDate(_selected)),
                  child: Text(context.t('Choose')),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
