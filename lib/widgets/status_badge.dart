import 'package:flutter/material.dart';
import 'package:garage_manager/theme/app_fonts.dart';
import '../models/expense.dart';
import '../models/invoice.dart';
import '../models/job_card.dart';
import '../models/quotation.dart';
import '../models/staff.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';

class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final bool isCompact;

  /// Palette-backed color resolver used by the named status factories.
  ///
  /// The factories cannot be `const` anymore, but their signatures are
  /// unchanged; at build time the badge resolves its color from
  /// `context.palette` so dark screens get the dark-palette accents instead
  /// of baked-in light-theme constants. Direct constructions that pass
  /// [color] explicitly (e.g. `StatusBadge.forExpenseCategory`) keep the
  /// original mechanic: one color drives the 12%-alpha background, the 25%-
  /// alpha border and the text.
  final Color Function(AppPalette palette)? paletteColor;

  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.isCompact = false,
  }) : paletteColor = null;

  const StatusBadge._themed({
    required this.label,
    this.isCompact = false,
    required this.paletteColor,
  }) : color =
           Colors.transparent; // placeholder; resolved from palette in build

  factory StatusBadge.fromInvoiceStatus(InvoiceStatus status) {
    switch (status) {
      case InvoiceStatus.paid:
        return StatusBadge._themed(label: 'PAID', paletteColor: (p) => p.paid);
      case InvoiceStatus.partial:
        return StatusBadge._themed(
          label: 'PARTIAL',
          paletteColor: (p) => p.partial,
        );
      case InvoiceStatus.pending:
        return StatusBadge._themed(
          label: 'PENDING',
          paletteColor: (p) => p.pending,
        );
      case InvoiceStatus.cancelled:
        return StatusBadge._themed(
          label: 'CANCELLED',
          paletteColor: (p) => p.textMuted,
        );
    }
  }

  factory StatusBadge.fromJobStatus(JobStatus status) {
    switch (status) {
      case JobStatus.received:
        return StatusBadge._themed(
          label: status.shortName,
          paletteColor: (p) => p.received,
        );
      case JobStatus.inspection:
        return StatusBadge._themed(
          label: status.shortName,
          paletteColor: (p) => p.inspection,
        );
      case JobStatus.inProgress:
        return StatusBadge._themed(
          label: status.shortName,
          paletteColor: (p) => p.inProgress,
        );
      case JobStatus.waitingParts:
        return StatusBadge._themed(
          label: status.shortName,
          paletteColor: (p) => p.partial,
        );
      case JobStatus.readyForDelivery:
        return StatusBadge._themed(
          label: status.shortName,
          paletteColor: (p) => p.ready,
        );
      case JobStatus.delivered:
        return StatusBadge._themed(
          label: status.shortName,
          paletteColor: (p) => p.delivered,
        );
      case JobStatus.cancelled:
        return StatusBadge._themed(
          label: status.shortName,
          paletteColor: (p) => p.textMuted,
        );
    }
  }

  factory StatusBadge.fromQuotationStatus(QuotationStatus status) {
    switch (status) {
      case QuotationStatus.draft:
        return StatusBadge._themed(
          label: 'DRAFT',
          paletteColor: (p) => p.textMuted,
        );
      case QuotationStatus.sent:
        return StatusBadge._themed(
          label: 'SENT',
          paletteColor: (p) => p.accent,
        );
      case QuotationStatus.approved:
        return StatusBadge._themed(
          label: 'APPROVED',
          paletteColor: (p) => p.paid,
        );
      case QuotationStatus.converted:
        return StatusBadge._themed(
          label: 'CONVERTED',
          paletteColor: (p) => p.received,
        );
      case QuotationStatus.rejected:
        return StatusBadge._themed(
          label: 'DECLINED',
          paletteColor: (p) => p.pending,
        );
    }
  }

  factory StatusBadge.fromAttendanceStatus(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return StatusBadge._themed(
          label: 'P',
          isCompact: true,
          paletteColor: (p) => p.present,
        );
      case AttendanceStatus.halfDay:
        return StatusBadge._themed(
          label: 'HD',
          isCompact: true,
          paletteColor: (p) => p.halfDay,
        );
      case AttendanceStatus.absent:
        return StatusBadge._themed(
          label: 'A',
          isCompact: true,
          paletteColor: (p) => p.absent,
        );
      case AttendanceStatus.leave:
        return StatusBadge._themed(
          label: 'L',
          isCompact: true,
          paletteColor: (p) => p.leave,
        );
    }
  }

  factory StatusBadge.forExpenseCategory(
    ExpenseCategory category, {
    required AppPalette palette,
  }) {
    // Defensive fallback: if a future ExpenseCategory value is missing from
    // the palette map, render muted instead of crashing on a null color.
    final color = palette.categoryColors[category] ?? palette.textMuted;
    return StatusBadge(label: category.displayName, color: color);
  }

  /// 'IN PROGRESS' -> 'In progress'. Compact attendance codes stay as-is.
  static String _sentenceCase(String raw) {
    if (raw.isEmpty || raw.length <= 2) return raw;
    final lower = raw.toLowerCase();
    return lower[0].toUpperCase() + lower.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final resolvedColor = paletteColor?.call(context.palette) ?? color;
    // One quiet style everywhere: tinted fill, coloured text, no icon or
    // border, sentence case. Status colour carries the meaning on its own.
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 6 : 8,
        vertical: isCompact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: resolvedColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        isCompact ? label : _sentenceCase(label),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppFonts.body(
          color: resolvedColor,
          fontSize: AppText.label,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
