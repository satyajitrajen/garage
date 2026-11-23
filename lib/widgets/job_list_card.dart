import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../models/job_card.dart';
import '../models/vehicle.dart';
import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_formatter.dart';
import 'premium_widgets.dart';
import 'status_badge.dart';

/// Job card row used on the Jobs tab and Home's "In the workshop" list.
/// Plate + status lead, vehicle · customer under it, then a footer with the
/// JC number, the due date (amber when due today, red when late) and amount.
class JobListCard extends StatelessWidget {
  const JobListCard({
    super.key,
    required this.job,
    required this.vehicle,
    required this.customer,
    required this.onTap,
  });

  final JobCard job;
  final Vehicle? vehicle;
  final Customer? customer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final jc = job;
    final open =
        jc.status != JobStatus.delivered && jc.status != JobStatus.cancelled;
    final now = DateTime.now();
    final due = jc.promisedDeliveryDate;
    final late = open && due.isBefore(now);
    final dueToday =
        open &&
        !late &&
        due.year == now.year &&
        due.month == now.month &&
        due.day == now.day;
    final dateColor = late
        ? palette.absent
        : dueToday
        ? palette.pending
        : null;

    return PremiumCard(
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const VehicleThumb(size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vehicle?.registrationNumber ?? 'Unknown vehicle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.display(
                        fontSize: AppText.subtitle,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        vehicle?.displayName,
                        customer?.name,
                      ].whereType<String>().join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.body(
                        fontSize: AppText.caption,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge.fromJobStatus(jc.status),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: palette.divider),
          const SizedBox(height: 10),
          Row(
            children: [
              _meta(Icons.tag_rounded, jc.jobCardNumber, palette),
              const SizedBox(width: 14),
              // Expanded (not Flexible) so the amount is pinned right.
              Expanded(
                child: _meta(
                  late
                      ? Icons.warning_amber_rounded
                      : open
                      ? Icons.schedule_rounded
                      : Icons.check_circle_outline_rounded,
                  open
                      ? (late
                            ? 'Late · ${AppDateFormatter.formatRelative(due)}'
                            : dueToday
                            ? 'Due today · ${AppDateFormatter.formatTime(due)}'
                            : 'Due ${AppDateFormatter.formatRelative(due)}')
                      : 'Done ${AppDateFormatter.formatShortDate(jc.completedAt ?? due)}',
                  palette,
                  color: dateColor,
                ),
              ),
              const SizedBox(width: 8),
              if (jc.items.isNotEmpty)
                Text(
                  CurrencyFormatter.formatExact(jc.grandTotal),
                  style: AppFonts.figure(fontSize: AppText.subtitle),
                )
              else
                Text(
                  'No items yet',
                  style: AppFonts.body(
                    fontSize: AppText.label,
                    color: palette.textMuted,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _meta(IconData icon, String text, AppPalette palette, {Color? color}) {
    final c = color ?? palette.textSecondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: c),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.body(
              fontSize: AppText.label,
              fontWeight: FontWeight.w600,
              color: c,
            ),
          ),
        ),
      ],
    );
  }
}
