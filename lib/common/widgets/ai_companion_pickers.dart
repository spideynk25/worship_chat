import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/widgets/ai_chat_bubble_card.dart';
import 'package:worship_chat/common/widgets/ai_companion_dialog.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';

const Map<AiCharacterId, String> _datePickerCues = {
  AiCharacterId.sakura: 'asks • Which day shall we mark?',
  AiCharacterId.hinata: 'asks • Which date should I save?',
  AiCharacterId.nami: 'asks • Lock in which date?',
  AiCharacterId.makima: 'asks • Choose the scheduled date.',
};

const Map<AiCharacterId, String> _timePickerCues = {
  AiCharacterId.sakura: 'asks • What time fits best?',
  AiCharacterId.hinata: 'asks • What time would you like?',
  AiCharacterId.nami: 'asks • Set the hour cleanly!',
  AiCharacterId.makima: 'asks • Specify the exact time.',
};

/// Shows a date picker merged seamlessly with the active AI companion's avatar,
/// voice cue, and Queen role card (falling back to a neutral dark card when AI
/// is disabled).
Future<DateTime?> showAiDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  DateTime? currentDate,
  String? helpText,
  String? companionCue,
  Color? accentColor,
  IconData badgeIcon = Icons.calendar_month_rounded,
}) {
  final safeFirst = DateUtils.dateOnly(firstDate);
  final safeLast = DateUtils.dateOnly(
    lastDate.isBefore(safeFirst) ? safeFirst : lastDate,
  );
  var clampedInitial = DateUtils.dateOnly(initialDate);
  if (clampedInitial.isBefore(safeFirst)) {
    clampedInitial = safeFirst;
  } else if (clampedInitial.isAfter(safeLast)) {
    clampedInitial = safeLast;
  }

  return showDialog<DateTime>(
    context: context,
    builder: (_) => _AiDatePickerDialog(
      initialDate: clampedInitial,
      firstDate: safeFirst,
      lastDate: safeLast,
      currentDate: currentDate != null ? DateUtils.dateOnly(currentDate) : null,
      helpText: helpText,
      companionCue: companionCue,
      accentColor: accentColor,
      badgeIcon: badgeIcon,
    ),
  );
}

/// Shows an interactive dark time picker merged with the active AI companion's
/// avatar card (falling back to a neutral dark card when AI is disabled).
Future<TimeOfDay?> showAiTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String? helpText,
  String? companionCue,
  Color? accentColor,
  IconData badgeIcon = Icons.schedule_rounded,
  bool? alwaysUse24HourFormat,
}) {
  return showDialog<TimeOfDay>(
    context: context,
    builder: (_) => _AiTimePickerDialog(
      initialTime: initialTime,
      helpText: helpText,
      companionCue: companionCue,
      accentColor: accentColor,
      badgeIcon: badgeIcon,
      alwaysUse24HourFormat: alwaysUse24HourFormat,
    ),
  );
}

class _AiDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final DateTime? currentDate;
  final String? helpText;
  final String? companionCue;
  final Color? accentColor;
  final IconData badgeIcon;

  const _AiDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    this.currentDate,
    this.helpText,
    this.companionCue,
    this.accentColor,
    required this.badgeIcon,
  });

  @override
  State<_AiDatePickerDialog> createState() => _AiDatePickerDialogState();
}

class _AiDatePickerDialogState extends State<_AiDatePickerDialog> {
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate;
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalInset = screenWidth < 360 ? 8.0 : 16.0;
    final today = DateUtils.dateOnly(DateTime.now());
    final canPickToday = !today.isBefore(widget.firstDate) &&
        !today.isAfter(widget.lastDate);

    return AiCompanionStateBuilder(
      builder: (context, aiEnabled, character) {
        final profile = aiCharacterById(character);
        final effectiveAccent =
            widget.accentColor ?? (aiEnabled ? profile.primaryColor : tabColor);
        final baseTheme = Theme.of(context);

        return AiCompanionDialogFrame(
          cardKey: Key(
            aiEnabled
                ? 'app_date_picker_ai_card_${character.name}'
                : 'app_date_picker_neutral_card',
          ),
          insetPadding: EdgeInsets.symmetric(
            horizontal: horizontalInset,
            vertical: 14,
          ),
          maxWidth: 380,
          accentColor: effectiveAccent,
          badgeIcon: widget.badgeIcon,
          companionCue: widget.companionCue,
          toneResolver: (c) => _datePickerCues[c]!,
          body: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              (widget.helpText ?? 'Select Date').toUpperCase(),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.56),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.9,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              DateFormat('EEE, MMM d, yyyy')
                                  .format(_selectedDate),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (canPickToday)
                        TextButton(
                          onPressed: () {
                            setState(() => _selectedDate = today);
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            backgroundColor:
                                effectiveAccent.withValues(alpha: 0.14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: effectiveAccent.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                          child: Text(
                            'Today',
                            style: TextStyle(
                              color: effectiveAccent,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
                Theme(
                  data: baseTheme.copyWith(
                    colorScheme: ColorScheme.dark(
                      primary: effectiveAccent,
                      onPrimary: Colors.white,
                      surface: const Color(0xFF161426),
                      onSurface: Colors.white,
                    ),
                    textTheme: baseTheme.textTheme.apply(
                      bodyColor: Colors.white,
                      displayColor: Colors.white,
                    ),
                  ),
                  child: CalendarDatePicker(
                    key: ValueKey('cal_${_selectedDate.year}_${_selectedDate.month}_${_selectedDate.day}'),
                    initialDate: _selectedDate,
                    firstDate: widget.firstDate,
                    lastDate: widget.lastDate,
                    currentDate: widget.currentDate ?? today,
                    onDateChanged: (next) {
                      setState(() => _selectedDate = next);
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        key: const Key('ai_date_picker_cancel'),
                        onPressed: () => Navigator.of(context).pop(null),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        key: const Key('ai_date_picker_confirm'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: effectiveAccent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () =>
                            Navigator.of(context).pop(_selectedDate),
                        child: const Text('Select'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AiTimePickerDialog extends StatefulWidget {
  final TimeOfDay initialTime;
  final String? helpText;
  final String? companionCue;
  final Color? accentColor;
  final IconData badgeIcon;
  final bool? alwaysUse24HourFormat;

  const _AiTimePickerDialog({
    required this.initialTime,
    this.helpText,
    this.companionCue,
    this.accentColor,
    required this.badgeIcon,
    this.alwaysUse24HourFormat,
  });

  @override
  State<_AiTimePickerDialog> createState() => _AiTimePickerDialogState();
}

class _AiTimePickerDialogState extends State<_AiTimePickerDialog> {
  late int _hour;
  late int _minute;

  @override
  void initState() {
    super.initState();
    _hour = widget.initialTime.hour;
    _minute = widget.initialTime.minute;
  }

  TimeOfDay get _currentTime => TimeOfDay(hour: _hour, minute: _minute);

  void _stepHour(int delta, bool use24Hour) {
    setState(() {
      if (use24Hour) {
        _hour = (_hour + delta) % 24;
        if (_hour < 0) _hour += 24;
      } else {
        final isPm = _hour >= 12;
        final hour12 = _hour % 12;
        final next12 = (hour12 + delta + 12) % 12;
        _hour = isPm ? next12 + 12 : next12;
      }
    });
  }

  void _stepMinute(int delta) {
    setState(() {
      _minute = (_minute + delta) % 60;
      if (_minute < 0) _minute += 60;
    });
  }

  void _setAm(bool am) {
    setState(() {
      if (am && _hour >= 12) {
        _hour -= 12;
      } else if (!am && _hour < 12) {
        _hour += 12;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final use24Hour = widget.alwaysUse24HourFormat ??
        MediaQuery.maybeOf(context)?.alwaysUse24HourFormat ??
        false;
    final isPm = _hour >= 12;
    final displayHour = use24Hour
        ? _hour
        : (_hour % 12 == 0 ? 12 : _hour % 12);

    const presets = <({String label12, String label24, int hour, int minute})>[
      (label12: '9:00 AM', label24: '09:00', hour: 9, minute: 0),
      (label12: '12:00 PM', label24: '12:00', hour: 12, minute: 0),
      (label12: '6:00 PM', label24: '18:00', hour: 18, minute: 0),
      (label12: '9:00 PM', label24: '21:00', hour: 21, minute: 0),
    ];

    return AiCompanionStateBuilder(
      builder: (context, aiEnabled, character) {
        final profile = aiCharacterById(character);
        final effectiveAccent =
            widget.accentColor ?? (aiEnabled ? profile.primaryColor : tabColor);

        return AiCompanionDialogFrame(
          cardKey: Key(
            aiEnabled
                ? 'app_time_picker_ai_card_${character.name}'
                : 'app_time_picker_neutral_card',
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 16,
          ),
          maxWidth: 360,
          accentColor: effectiveAccent,
          badgeIcon: widget.badgeIcon,
          companionCue: widget.companionCue,
          toneResolver: (c) => _timePickerCues[c]!,
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  (widget.helpText ?? 'Select Time').toUpperCase(),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.56),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF120F20),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: effectiveAccent.withValues(alpha: 0.32),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _TimeSpinnerUnit(
                        label: 'HOUR',
                        valueText: displayHour.toString().padLeft(2, '0'),
                        accentColor: effectiveAccent,
                        incKey: const Key('ai_time_hour_inc'),
                        decKey: const Key('ai_time_hour_dec'),
                        onIncrement: () => _stepHour(1, use24Hour),
                        onDecrement: () => _stepHour(-1, use24Hour),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          ':',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      _TimeSpinnerUnit(
                        label: 'MIN',
                        valueText: _minute.toString().padLeft(2, '0'),
                        accentColor: effectiveAccent,
                        incKey: const Key('ai_time_minute_inc'),
                        decKey: const Key('ai_time_minute_dec'),
                        onIncrement: () => _stepMinute(1),
                        onDecrement: () => _stepMinute(-1),
                      ),
                      if (!use24Hour) ...[
                        const SizedBox(width: 10),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _PeriodTogglePill(
                              buttonKey: const Key('ai_time_period_am'),
                              label: 'AM',
                              selected: !isPm,
                              accentColor: effectiveAccent,
                              onTap: () => _setAm(true),
                            ),
                            const SizedBox(height: 6),
                            _PeriodTogglePill(
                              buttonKey: const Key('ai_time_period_pm'),
                              label: 'PM',
                              selected: isPm,
                              accentColor: effectiveAccent,
                              onTap: () => _setAm(false),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final preset in presets)
                      Builder(
                        builder: (context) {
                          final active =
                              _hour == preset.hour && _minute == preset.minute;
                          return ChoiceChip(
                            label: Text(
                              use24Hour ? preset.label24 : preset.label12,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: active
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: active ? Colors.white : Colors.white70,
                              ),
                            ),
                            selected: active,
                            showCheckmark: false,
                            selectedColor:
                                effectiveAccent.withValues(alpha: 0.35),
                            backgroundColor: const Color(0xFF1E1A33),
                            side: BorderSide(
                              color: active
                                  ? effectiveAccent
                                  : Colors.white.withValues(alpha: 0.1),
                            ),
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) {
                              setState(() {
                                _hour = preset.hour;
                                _minute = preset.minute;
                              });
                            },
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('ai_time_picker_cancel'),
                      onPressed: () => Navigator.of(context).pop(null),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      key: const Key('ai_time_picker_confirm'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: effectiveAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () =>
                          Navigator.of(context).pop(_currentTime),
                      child: const Text('Select'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TimeSpinnerUnit extends StatelessWidget {
  final String label;
  final String valueText;
  final Color accentColor;
  final Key incKey;
  final Key decKey;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const _TimeSpinnerUnit({
    required this.label,
    required this.valueText,
    required this.accentColor,
    required this.incKey,
    required this.decKey,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: incKey,
          onPressed: onIncrement,
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.keyboard_arrow_up_rounded, color: accentColor),
        ),
        Container(
          width: 68,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.48),
            ),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                valueText,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.52),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          key: decKey,
          onPressed: onDecrement,
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.keyboard_arrow_down_rounded, color: accentColor),
        ),
      ],
    );
  }
}

class _PeriodTogglePill extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  const _PeriodTogglePill({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: buttonKey,
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          width: 44,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? accentColor.withValues(alpha: 0.28)
                : const Color(0xFF1D1930),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? accentColor
                  : Colors.white.withValues(alpha: 0.12),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : Colors.white60,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
