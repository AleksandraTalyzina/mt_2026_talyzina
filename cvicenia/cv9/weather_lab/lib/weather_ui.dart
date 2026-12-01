import 'package:flutter/material.dart';

({IconData icon, String label}) describeWeather(int code) {
  return switch (code) {
    0 => (icon: Icons.wb_sunny, label: 'Clear sky'),
    1 || 2 => (icon: Icons.wb_cloudy, label: 'Partly cloudy'),
    3 => (icon: Icons.cloud, label: 'Overcast'),
    45 || 48 => (icon: Icons.foggy, label: 'Fog'),
    >= 51 && <= 57 => (icon: Icons.grain, label: 'Drizzle'),
    >= 61 && <= 67 || >= 80 && <= 82 => (icon: Icons.water_drop, label: 'Rain'),
    >= 71 && <= 77 || 85 || 86 => (icon: Icons.ac_unit, label: 'Snow'),
    >= 95 && <= 99 => (icon: Icons.thunderstorm, label: 'Thunderstorm'),
    _ => (icon: Icons.help_outline, label: 'Unknown'),
  };
}

/// API and cache always keep °C – conversion happens only here.
String formatTemperature(double c, {required bool fahrenheit}) {
  final v = fahrenheit ? c * 9 / 5 + 32 : c;
  return '${v.round()} °${fahrenheit ? 'F' : 'C'}';
}

String _two(int n) => n.toString().padLeft(2, '0');

String formatTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// "14:32" today, "28. 11. 14:32" on another day.
String formatFetchedAt(DateTime t, {DateTime? now}) {
  now ??= DateTime.now();
  final today = t.year == now.year && t.month == now.month && t.day == now.day;
  return today ? formatTime(t) : '${t.day}. ${t.month}. ${formatTime(t)}';
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 48, color: scheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Network failed, but there is cached weather → a strip above the list.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({
    super.key,
    required this.fetchedAt,
    required this.onRetry,
    this.message,
  });

  final DateTime? fetchedAt;
  final String? message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final when = fetchedAt;
    return Material(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Row(
          children: [
            Icon(Icons.cloud_off, color: scheme.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    when == null
                        ? 'Offline'
                        : 'Offline – data from ${formatFetchedAt(when)}',
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onErrorContainer,
                    ),
                  ),
                  if (message != null)
                    Text(
                      message!,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                ],
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
