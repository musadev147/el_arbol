import 'package:flutter/material.dart';

class StoreRealtimeStatus {
  final bool isOpen;
  final bool isClosingSoon;
  final bool isOpeningSoon;
  final String statusText;
  final Color badgeColor;
  final Color backgroundColor;
  final Color textColor;
  final String hoursSummary;
  final IconData icon;

  const StoreRealtimeStatus({
    required this.isOpen,
    required this.isClosingSoon,
    required this.isOpeningSoon,
    required this.statusText,
    required this.badgeColor,
    required this.backgroundColor,
    required this.textColor,
    required this.hoursSummary,
    required this.icon,
  });

  /// Calculates real-time open/closed status based on current device clock and store hours
  static StoreRealtimeStatus calculate(Map<String, dynamic> store) {
    final now = DateTime.now();

    // Check if store is explicitly disabled/inactive
    if (store['is_active'] == false || store['is_open'] == false) {
      return StoreRealtimeStatus(
        isOpen: false,
        isClosingSoon: false,
        isOpeningSoon: false,
        statusText: 'Temporarily Closed',
        badgeColor: Colors.red.shade700,
        backgroundColor: Colors.red.withValues(alpha: 0.1),
        textColor: Colors.red.shade700,
        hoursSummary: 'Closed',
        icon: Icons.cancel_outlined,
      );
    }

    // Parse opening & closing times (default 08:00 - 21:00)
    int openHour = 8;
    int openMinute = 0;
    int closeHour = 21;
    int closeMinute = 0;

    // Try finding direct keys first
    dynamic rawOpen = store['opening_time'] ?? store['open_time'] ?? store['opens_at'] ?? store['opening_hour'];
    dynamic rawClose = store['closing_time'] ?? store['close_time'] ?? store['closes_at'] ?? store['closing_hour'];

    // If not found directly, extract from status or schedule string (e.g. "Open • Closes 21:00" or "08:00 - 22:00")
    if (rawClose == null || rawOpen == null) {
      final combinedText = '${store['status'] ?? ''} ${store['schedule'] ?? ''} ${store['hours'] ?? ''}';
      final matches = RegExp(r'(\d{1,2}):(\d{2})').allMatches(combinedText).toList();
      if (matches.length >= 2) {
        rawOpen ??= matches[0].group(0);
        rawClose ??= matches[1].group(0);
      } else if (matches.length == 1) {
        rawClose ??= matches[0].group(0);
      }
    }

    if (rawOpen != null) {
      final openParts = rawOpen.toString().split(':');
      if (openParts.isNotEmpty) {
        openHour = int.tryParse(openParts[0].trim()) ?? 8;
        if (openParts.length > 1) {
          openMinute = int.tryParse(openParts[1].trim()) ?? 0;
        }
      }
    }

    if (rawClose != null) {
      final closeParts = rawClose.toString().split(':');
      if (closeParts.isNotEmpty) {
        closeHour = int.tryParse(closeParts[0].trim()) ?? 21;
        if (closeParts.length > 1) {
          closeMinute = int.tryParse(closeParts[1].trim()) ?? 0;
        }
      }
    }

    final int currentTotalMinutes = now.hour * 60 + now.minute;
    final int openTotalMinutes = openHour * 60 + openMinute;
    final int closeTotalMinutes = closeHour * 60 + closeMinute;

    final String openFormatted =
        '${openHour.toString().padLeft(2, '0')}:${openMinute.toString().padLeft(2, '0')}';
    final String closeFormatted =
        '${closeHour.toString().padLeft(2, '0')}:${closeMinute.toString().padLeft(2, '0')}';
    final String hoursSummary = '$openFormatted - $closeFormatted';

    // 1. Store is currently OPEN
    if (currentTotalMinutes >= openTotalMinutes && currentTotalMinutes < closeTotalMinutes) {
      final remainingMins = closeTotalMinutes - currentTotalMinutes;

      // Closing in less than 45 minutes
      if (remainingMins <= 45 && remainingMins > 0) {
        return StoreRealtimeStatus(
          isOpen: true,
          isClosingSoon: true,
          isOpeningSoon: false,
          statusText: 'Closing Soon • Closes in ${remainingMins}m ($closeFormatted)',
          badgeColor: Colors.orange.shade800,
          backgroundColor: Colors.orange.withValues(alpha: 0.12),
          textColor: Colors.orange.shade900,
          hoursSummary: hoursSummary,
          icon: Icons.access_time_filled_rounded,
        );
      }

      // Normal Open
      return StoreRealtimeStatus(
        isOpen: true,
        isClosingSoon: false,
        isOpeningSoon: false,
        statusText: 'Open Now • Closes $closeFormatted',
        badgeColor: const Color(0xFF00694C),
        backgroundColor: Colors.green.withValues(alpha: 0.1),
        textColor: Colors.green.shade800,
        hoursSummary: hoursSummary,
        icon: Icons.check_circle_rounded,
      );
    }

    // 2. Store is currently CLOSED before opening hour
    if (currentTotalMinutes < openTotalMinutes) {
      final minsUntilOpen = openTotalMinutes - currentTotalMinutes;

      // Opening in less than 60 minutes
      if (minsUntilOpen <= 60 && minsUntilOpen > 0) {
        return StoreRealtimeStatus(
          isOpen: false,
          isClosingSoon: false,
          isOpeningSoon: true,
          statusText: 'Opening Soon • Opens in ${minsUntilOpen}m ($openFormatted)',
          badgeColor: Colors.amber.shade900,
          backgroundColor: Colors.amber.withValues(alpha: 0.12),
          textColor: Colors.amber.shade900,
          hoursSummary: hoursSummary,
          icon: Icons.schedule_rounded,
        );
      }

      return StoreRealtimeStatus(
        isOpen: false,
        isClosingSoon: false,
        isOpeningSoon: false,
        statusText: 'Closed • Opens at $openFormatted',
        badgeColor: Colors.red.shade700,
        backgroundColor: Colors.red.withValues(alpha: 0.1),
        textColor: Colors.red.shade700,
        hoursSummary: hoursSummary,
        icon: Icons.remove_circle_outline_rounded,
      );
    }

    // 3. Store is currently CLOSED after closing hour
    return StoreRealtimeStatus(
      isOpen: false,
      isClosingSoon: false,
      isOpeningSoon: false,
      statusText: 'Closed • Opens tomorrow at $openFormatted',
      badgeColor: Colors.red.shade700,
      backgroundColor: Colors.red.withValues(alpha: 0.1),
      textColor: Colors.red.shade700,
      hoursSummary: hoursSummary,
      icon: Icons.remove_circle_outline_rounded,
    );
  }
}
