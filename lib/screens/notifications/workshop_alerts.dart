import 'package:flutter/material.dart';

import '../../models/invoice.dart';
import '../../models/job_card.dart';
import '../../providers/garage_provider.dart';
import '../../theme/app_fonts.dart';
import '../../theme/app_palette.dart';
import '../../theme/app_text.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_formatter.dart';
import '../invoices/invoice_preview_screen.dart';
import '../job_cards/job_card_detail_screen.dart';

enum AlertLevel { urgent, warning, info }

/// Something in the workshop that needs attention, shown behind Home's bell.
class WorkshopAlert {
  const WorkshopAlert({
    required this.level,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.open,
  });

  final AlertLevel level;
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function() open;
}

/// Alerts derived from current data, most urgent first: late jobs, jobs due
/// today, jobs ready to hand over, jobs waiting for parts, overdue bills.
List<WorkshopAlert> workshopAlerts(GarageProvider p, {DateTime? now}) {
  final at = now ?? DateTime.now();
  bool sameDay(DateTime d) =>
      d.year == at.year && d.month == at.month && d.day == at.day;
  String plate(JobCard j) =>
      p.getVehicleById(j.vehicleId)?.registrationNumber ?? j.jobCardNumber;
  String who(String customerId) => p.getCustomerById(customerId)?.name ?? '';

  final open = p.jobCards.where(
    (j) => j.status != JobStatus.delivered && j.status != JobStatus.cancelled,
  );
  final alerts = <WorkshopAlert>[];

  for (final j in open) {
    final due = j.promisedDeliveryDate;
    if (j.status == JobStatus.readyForDelivery) {
      alerts.add(
        WorkshopAlert(
          level: AlertLevel.info,
          icon: Icons.task_alt_rounded,
          title: '${plate(j)} is ready to hand over',
          subtitle: 'Let ${who(j.customerId)} know · ${j.jobCardNumber}',
          open: () => JobCardDetailScreen(jobCardId: j.id),
        ),
      );
    } else if (due.isBefore(at)) {
      alerts.add(
        WorkshopAlert(
          level: AlertLevel.urgent,
          icon: Icons.warning_amber_rounded,
          title: '${plate(j)} is late',
          subtitle:
              'Promised ${AppDateFormatter.formatDateTime(due)} · ${j.jobCardNumber}',
          open: () => JobCardDetailScreen(jobCardId: j.id),
        ),
      );
    } else if (sameDay(due)) {
      alerts.add(
        WorkshopAlert(
          level: AlertLevel.warning,
          icon: Icons.schedule_rounded,
          title: '${plate(j)} is due today',
          subtitle:
              'Promised ${AppDateFormatter.formatTime(due)} · ${j.jobCardNumber}',
          open: () => JobCardDetailScreen(jobCardId: j.id),
        ),
      );
    }
    if (j.status == JobStatus.waitingParts) {
      alerts.add(
        WorkshopAlert(
          level: AlertLevel.warning,
          icon: Icons.inventory_2_outlined,
          title: '${plate(j)} is waiting for parts',
          subtitle: j.jobCardNumber,
          open: () => JobCardDetailScreen(jobCardId: j.id),
        ),
      );
    }
  }

  for (final inv in p.invoices) {
    if (inv.status == InvoiceStatus.cancelled || inv.balanceDue <= 0) continue;
    if (!inv.isOverdue) continue;
    alerts.add(
      WorkshopAlert(
        level: AlertLevel.urgent,
        icon: Icons.receipt_long_rounded,
        title: '${inv.invoiceNumber} is overdue',
        subtitle:
            '${CurrencyFormatter.formatExact(inv.balanceDue)} due from ${who(inv.customerId)}',
        open: () => InvoicePreviewScreen(invoiceId: inv.id),
      ),
    );
  }

  alerts.sort((a, b) => a.level.index.compareTo(b.level.index));
  return alerts;
}

/// Bottom sheet listing [workshopAlerts]; tapping one opens its job or bill.
Future<void> showWorkshopAlerts(BuildContext context, GarageProvider p) {
  final alerts = workshopAlerts(p);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (ctx) {
      final palette = ctx.palette;
      Color tone(AlertLevel l) => switch (l) {
        AlertLevel.urgent => palette.absent,
        AlertLevel.warning => palette.pending,
        AlertLevel.info => palette.ready,
      };
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Notifications',
                  style: AppFonts.display(
                    fontSize: AppText.headline,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (alerts.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: palette.paid),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "You're all caught up — nothing late, due today "
                          'or overdue.',
                          style: AppFonts.body(color: palette.textSecondary),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                    itemCount: alerts.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, indent: 64, color: palette.divider),
                    itemBuilder: (_, i) {
                      final a = alerts[i];
                      final c = tone(a.level);
                      return ListTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: c.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(a.icon, color: c, size: 20),
                        ),
                        title: Text(
                          a.title,
                          style: AppFonts.body(
                            fontSize: AppText.body,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          a.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.body(
                            fontSize: AppText.label,
                            color: palette.textSecondary,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: palette.textMuted,
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          Navigator.of(
                            context,
                            rootNavigator: true,
                          ).push(MaterialPageRoute(builder: (_) => a.open()));
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
