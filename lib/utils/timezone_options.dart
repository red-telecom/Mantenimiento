class TimezoneOption {
  final String id;
  final String label;

  const TimezoneOption(this.id, this.label);
}

class TimezoneOptions {
  static const String defaultTimezone = 'Europe/Madrid';

  static const List<TimezoneOption> common = [
    TimezoneOption('Europe/Madrid', 'Península y Baleares (CET/CEST)'),
    TimezoneOption('Atlantic/Canary', 'Canarias (WET/WEST)'),
    TimezoneOption('UTC', 'UTC'),
  ];

  static bool isValid(String? timezone) {
    if (timezone == null || timezone.isEmpty) return false;
    return common.any((option) => option.id == timezone);
  }

}
