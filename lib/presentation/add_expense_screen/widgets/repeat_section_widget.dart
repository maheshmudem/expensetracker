import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Reminder options supported by [RepeatSectionWidget].
const List<(int?, String)> _reminderOptions = [
  (null, 'None'),
  (0, 'On the day'),
  (1, '1 day before'),
  (3, '3 days before'),
  (7, '7 days before'),
];

/// Recurring schedule controls shown in create mode on the Add Expense screen.
class RepeatSectionWidget extends ConsumerWidget {
  /// Creates the repeat section.
  const RepeatSectionWidget({
    required this.enabled,
    required this.onEnabledChanged,
    required this.frequency,
    required this.onFrequencyChanged,
    required this.interval,
    required this.onIntervalChanged,
    required this.endDate,
    required this.onPickEndDate,
    required this.onClearEndDate,
    required this.remindDaysBefore,
    required this.onRemindDaysChanged,
    super.key,
  });

  /// Whether the "Make recurring" switch is enabled.
  final bool enabled;

  /// Toggles recurring mode.
  final ValueChanged<bool> onEnabledChanged;

  /// Selected repeat cadence.
  final Frequency frequency;

  /// Updates [frequency].
  final ValueChanged<Frequency> onFrequencyChanged;

  /// Step size between occurrences (1–365).
  final int interval;

  /// Updates [interval].
  final ValueChanged<int> onIntervalChanged;

  /// Optional inclusive end date (`YYYY-MM-DD`).
  final String? endDate;

  /// Opens the end-date picker.
  final VoidCallback onPickEndDate;

  /// Clears [endDate].
  final VoidCallback onClearEndDate;

  /// Optional lead days before each due date to notify.
  final int? remindDaysBefore;

  /// Updates [remindDaysBefore].
  final ValueChanged<int?> onRemindDaysChanged;

  static String _unitLabel(Frequency frequency, int interval) {
    final singular = switch (frequency) {
      Frequency.daily => 'day',
      Frequency.weekly => 'week',
      Frequency.monthly => 'month',
      Frequency.yearly => 'year',
    };
    return interval == 1 ? singular : '${singular}s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final haptics = ref.read(hapticsProvider);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.repeat_rounded,
                size: 20,
                color: enabled ? colors.brand : colors.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Make recurring',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              Switch(
                key: const Key('add_repeat_switch'),
                value: enabled,
                activeThumbColor: colors.brand,
                onChanged: (value) {
                  haptics.selection();
                  onEnabledChanged(value);
                },
              ),
            ],
          ),
          if (enabled) ...[
            Divider(height: 16, color: colors.outlineMuted),
            Text(
              'Frequency',
              style: AppFonts.ibmPlexSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in Frequency.values)
                  _FrequencyChip(
                    key: Key('repeat_freq_${item.name}'),
                    label: item.label,
                    selected: item == frequency,
                    onTap: () {
                      haptics.selection();
                      onFrequencyChanged(item);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  'Repeat every',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  key: const Key('repeat_interval_dec'),
                  tooltip: 'Decrease interval',
                  visualDensity: VisualDensity.compact,
                  onPressed: interval > 1
                      ? () {
                          haptics.selection();
                          onIntervalChanged(interval - 1);
                        }
                      : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                  color: colors.brand,
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 72),
                  child: Text(
                    '$interval ${_unitLabel(frequency, interval)}',
                    key: const Key('repeat_interval_value'),
                    textAlign: TextAlign.center,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('repeat_interval_inc'),
                  tooltip: 'Increase interval',
                  visualDensity: VisualDensity.compact,
                  onPressed: interval < 365
                      ? () {
                          haptics.selection();
                          onIntervalChanged(interval + 1);
                        }
                      : null,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  color: colors.brand,
                ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              key: const Key('repeat_end_date_picker'),
              onTap: onPickEndDate,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceMuted,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.outline),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.event_outlined,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'End date (optional)',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            endDate == null
                                ? 'Never'
                                : DateFormat(
                                    'MMM d, y',
                                  ).format(LocalDate.parse(endDate!)),
                            style: AppFonts.ibmPlexSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (endDate != null)
                      IconButton(
                        key: const Key('repeat_end_date_clear'),
                        tooltip: 'Clear end date',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          haptics.selection();
                          onClearEndDate();
                        },
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                      )
                    else
                      Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: colors.textSecondary,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: colors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.outline),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Reminder',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int?>(
                        key: const Key('repeat_reminder_dropdown'),
                        value: remindDaysBefore,
                        isExpanded: true,
                        dropdownColor: colors.surface,
                        style: AppFonts.ibmPlexSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                        items: [
                          for (final (days, label) in _reminderOptions)
                            DropdownMenuItem<int?>(
                              value: days,
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: Text(label),
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          haptics.selection();
                          onRemindDaysChanged(value);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FrequencyChip extends StatelessWidget {
  const _FrequencyChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: selected ? colors.brandStrong : colors.surfaceMuted,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? colors.brandStrong : colors.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: AppFonts.ibmPlexSans(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? colors.onBrand : colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
