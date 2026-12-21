import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import '../components/color_const.dart';
import '../modals/attendance_modal.dart';

// ─────────────────────────────────────────────────────────────────────────────
// attendance_widgets.dart
// All reusable UI components for Attendance & Tour Attendance screens
// ─────────────────────────────────────────────────────────────────────────────

// ══════════════════════════════════════════════════════════════════════════════
// 1. PRO CARD — Accent-bordered card with icon header
// ══════════════════════════════════════════════════════════════════════════════

class ProCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets margin;
  final Color accent;
  final IconData icon;
  final String title, subtitle;
  final String? badgeLabel;
  final Color? badgeColor;
  final Widget? trailing;

  const ProCard({
    super.key,
    required this.child,
    required this.accent,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.margin = EdgeInsets.zero,
    this.badgeLabel,
    this.badgeColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: accent.withOpacity(0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: accent.withOpacity(0.15)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Accent top bar
              Container(
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accent, accent.withOpacity(0.5)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header row
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: accent.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(icon, color: accent, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                subtitle,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (trailing != null) trailing!,
                        if (badgeLabel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: (badgeColor ?? accent).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: (badgeColor ?? accent).withOpacity(0.25),
                              ),
                            ),
                            child: Text(
                              badgeLabel!,
                              style: TextStyle(
                                fontSize: 11,
                                color: badgeColor ?? accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    // Divider
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 12),
                      height: 1,
                      color: AppColors.outline.withOpacity(0.6),
                    ),
                    child,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 2. STATUS ALERT BANNER — Late / Early / Info banners inside cards
// ══════════════════════════════════════════════════════════════════════════════

class StatusAlertBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String subLabel;

  const StatusAlertBanner({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.subLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 14),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subLabel,
                  style: TextStyle(
                    fontSize: 11,
                    color: color.withOpacity(0.8),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 3. REASON FIELD WITH LIVE CHARACTER COUNTER
// ══════════════════════════════════════════════════════════════════════════════

class ReasonFieldWithCounter extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final Color color;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final int minChars;

  const ReasonFieldWithCounter({
    super.key,
    required this.controller,
    required this.hint,
    required this.color,
    this.errorText,
    this.onChanged,
    this.minChars = 20,
  });

  @override
  State<ReasonFieldWithCounter> createState() => _ReasonFieldWithCounterState();
}

class _ReasonFieldWithCounterState extends State<ReasonFieldWithCounter> {
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _count = widget.controller.text.replaceAll(' ', '').length;
    widget.controller.addListener(_onTextChange);
  }

  void _onTextChange() {
    final c = widget.controller.text.replaceAll(' ', '').length;
    if (c != _count) setState(() => _count = c);
    widget.onChanged?.call(widget.controller.text);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMet = _count >= widget.minChars;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: widget.controller,
          maxLines: 3,
          minLines: 2,
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 10, top: 12),
              child: Icon(
                Icons.edit_note_rounded,
                color: widget.color,
                size: 18,
              ),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 36,
              minHeight: 36,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            filled: true,
            fillColor: AppColors.background,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.outline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color:
                    widget.errorText != null ? Colors.red : AppColors.outline,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: widget.color, width: 1.5),
            ),
          ),
          style: const TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            if (widget.errorText != null)
              Expanded(
                child: Text(
                  widget.errorText!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.red,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              )
            else
              const Expanded(
                child: Text(
                  'Spaces are not counted towards the minimum',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color:
                    isMet
                        ? AppColors.success.withOpacity(0.1)
                        : Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color:
                      isMet
                          ? AppColors.success.withOpacity(0.3)
                          : Colors.red.withOpacity(0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isMet ? Icons.check_circle_rounded : Icons.edit_rounded,
                    size: 11,
                    color: isMet ? AppColors.success : Colors.red,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$_count / ${widget.minChars}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isMet ? AppColors.success : Colors.red,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 4. SIMPLE REASON FIELD (no counter)
// ══════════════════════════════════════════════════════════════════════════════

class ReasonField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final Color color;
  final int? maxLines;

  const ReasonField({
    super.key,
    required this.controller,
    required this.hint,
    required this.color,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    maxLines: maxLines,
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 12.5,
        color: AppColors.textSecondary,
      ),
      prefixIcon: Icon(Icons.edit_note_rounded, color: color, size: 18),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      filled: true,
      fillColor: AppColors.background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: 1.5),
      ),
    ),
    style: const TextStyle(fontSize: 13),
  );
}

// ══════════════════════════════════════════════════════════════════════════════
// 5. DATE-TIME CHIP — Shows an action timestamp with icon
// ══════════════════════════════════════════════════════════════════════════════

class DateTimeChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final DateTime dateTime;
  final Color color;

  const DateTimeChip({
    super.key,
    required this.icon,
    required this.label,
    required this.dateTime,
    required this.color,
  });

  String _fmtTime(DateTime dt) {
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _fmtDate(DateTime dt) {
    const mo = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const dy = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${dy[dt.weekday - 1]}, ${dt.day} ${mo[dt.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 13),
          ),
          const SizedBox(width: 9),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      color: color,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Container(
                    width: 3,
                    height: 3,
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.4),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _fmtDate(dateTime),
                    style: TextStyle(
                      fontSize: 10,
                      color: color.withOpacity(0.75),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                _fmtTime(dateTime),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 6. PRIMARY BUTTON — Full-width gradient CTA
// ══════════════════════════════════════════════════════════════════════════════

class PrimaryActionButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final VoidCallback onTap;
  final bool isLoading;

  const PrimaryActionButton({
    super.key,
    required this.label,
    this.icon,
    required this.color,
    required this.onTap,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: isLoading ? null : onTap,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color, color.withOpacity(0.82)]),
        borderRadius: BorderRadius.circular(13),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child:
          isLoading
              ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
              )
              : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
    ),
  );
}

// ══════════════════════════════════════════════════════════════════════════════
// 7. SECONDARY ACTION BUTTON — Outlined/tinted action
// ══════════════════════════════════════════════════════════════════════════════

class SecondaryActionButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final VoidCallback onTap;

  const SecondaryActionButton({
    super.key,
    required this.label,
    this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

// ══════════════════════════════════════════════════════════════════════════════
// 8. LOCATION LOADING BAR
// ══════════════════════════════════════════════════════════════════════════════

class LocationLoadingBar extends StatelessWidget {
  final Color color;
  final String? message;

  const LocationLoadingBar({super.key, required this.color, this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: color),
          ),
          const SizedBox(width: 10),
          Text(
            message ?? 'Fetching Data…',
            style: TextStyle(
              fontSize: 13,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 9. TOTAL / DURATION ROW
// ══════════════════════════════════════════════════════════════════════════════

class DurationSummaryRow extends StatelessWidget {
  final String label, value;
  final Color color;
  final IconData? icon;

  const DurationSummaryRow({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: color.withOpacity(0.05),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.15)),
    ),
    child: Row(
      children: [
        Icon(icon ?? Icons.timelapse_rounded, size: 14, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(width: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

// ══════════════════════════════════════════════════════════════════════════════
// 10. STAT CELL — Used in header stat bar
// ══════════════════════════════════════════════════════════════════════════════

class StatCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;

  const StatCell({
    super.key,
    required this.icon,
    required this.label,
    this.value,
  });

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Icon(icon, color: AppColors.primary, size: 17),
        const SizedBox(height: 3),
        if (value != null)
          Text(
            value!,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

// ══════════════════════════════════════════════════════════════════════════════
// 11. SUMMARY TILE — Inside the Daily Summary gradient card
// ══════════════════════════════════════════════════════════════════════════════

class SummaryTile extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final String? subValue;

  const SummaryTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.subValue,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: Colors.white.withOpacity(0.18),
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: Colors.white.withOpacity(0.2)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: Colors.white70, size: 12),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 10.5),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subValue != null) ...[
          const SizedBox(height: 2),
          Text(
            subValue!,
            style: const TextStyle(color: Colors.white60, fontSize: 10),
          ),
        ],
      ],
    ),
  );
}

// ══════════════════════════════════════════════════════════════════════════════
// 12. DAY SUMMARY CELL — Used in "Day Complete" card footer
// ══════════════════════════════════════════════════════════════════════════════

class DaySummaryCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const DaySummaryCell({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 15),
      ),
      const SizedBox(height: 5),
      Text(
        value,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
        textAlign: TextAlign.center,
      ),
      Text(
        label,
        style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary),
        textAlign: TextAlign.center,
      ),
    ],
  );
}

// ══════════════════════════════════════════════════════════════════════════════
// 13. PROGRESS STEPPER — Daily workflow stepper bar
// ══════════════════════════════════════════════════════════════════════════════

class AttendanceStepper extends StatelessWidget {
  final List<StepData> steps;
  final int completedCount;

  const AttendanceStepper({
    super.key,
    required this.steps,
    required this.completedCount,
  });

  @override
  Widget build(BuildContext context) {
    final done = completedCount;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.outline.withOpacity(0.5)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.route_rounded,
                  color: AppColors.primary,
                  size: 15,
                ),
              ),
              const SizedBox(width: 9),
              const Text(
                'Daily Progress',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color:
                      done == steps.length
                          ? AppColors.success.withOpacity(0.1)
                          : AppColors.primary.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color:
                        done == steps.length
                            ? AppColors.success.withOpacity(0.3)
                            : AppColors.primary.withOpacity(0.15),
                  ),
                ),
                child: Text(
                  '$done / ${steps.length} completed',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color:
                        done == steps.length
                            ? AppColors.success
                            : AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              children: [
                Container(height: 4, color: AppColors.outline),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeInOut,
                  height: 4,
                  width:
                      MediaQuery.of(context).size.width *
                      (done / steps.length) *
                      0.82,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors:
                          done > 0
                              ? [
                                steps[0].color,
                                steps[done > 0 ? done - 1 : 0].color,
                              ]
                              : [AppColors.outline, AppColors.outline],
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          // Step icons
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(steps.length, (i) {
              final s = steps[i];
              final isDone = done > i;
              final isCurrent = done == i;
              return Expanded(
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color:
                            isDone
                                ? s.color
                                : isCurrent
                                ? s.color.withOpacity(0.12)
                                : AppColors.background,
                        border: Border.all(
                          color:
                              isDone
                                  ? s.color
                                  : isCurrent
                                  ? s.color
                                  : AppColors.outline,
                          width: isDone ? 0 : 1.5,
                        ),
                        boxShadow:
                            isDone
                                ? [
                                  BoxShadow(
                                    color: s.color.withOpacity(0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                                : [],
                      ),
                      child: Icon(
                        isDone ? Icons.check_rounded : s.icon,
                        size: isDone ? 20 : 18,
                        color:
                            isDone
                                ? Colors.white
                                : isCurrent
                                ? s.color
                                : AppColors.outline,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.label,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight:
                            isDone || isCurrent
                                ? FontWeight.w700
                                : FontWeight.w500,
                        color:
                            isDone
                                ? s.color
                                : isCurrent
                                ? s.color
                                : AppColors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isDone
                          ? 'Done'
                          : isCurrent
                          ? 'Now'
                          : s.sub,
                      style: TextStyle(
                        fontSize: 9,
                        color:
                            isDone
                                ? s.color.withOpacity(0.75)
                                : isCurrent
                                ? s.color.withOpacity(0.75)
                                : AppColors.textSecondary.withOpacity(0.5),
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// Data model for a single stepper step
class StepData {
  final String label;
  final IconData icon;
  final Color color;
  final String sub;

  const StepData(this.label, this.icon, this.color, this.sub);
}

class LatLngRow extends StatefulWidget {
  final double? lat;
  final double? lng;
  final String label;
  final Color color;

  const LatLngRow({
    super.key,
    required this.lat,
    required this.lng,
    required this.label,
    required this.color,
  });

  @override
  State<LatLngRow> createState() => _LatLngRowState();
}

class _LatLngRowState extends State<LatLngRow> {
  String? _address;
  bool _loading = false;
  StreamSubscription? _connectivitySub;

  String _fmt(double? v) => v != null ? v.toStringAsFixed(6) : '--';

  @override
  void initState() {
    super.initState();
    if (widget.lat != null && widget.lng != null) {
      _resolveAddress();
    }
  }

  @override
  void didUpdateWidget(LatLngRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lat != widget.lat || oldWidget.lng != widget.lng) {
      _address = null;
      _connectivitySub?.cancel();
      if (widget.lat != null && widget.lng != null) {
        _resolveAddress();
      }
    }
  }

  Future<void> _resolveAddress() async {
    if (_address != null) return;

    // ── Check internet FIRST before attempting geocoding ──
    final connectivityResult = await Connectivity().checkConnectivity();
    final hasInternet = connectivityResult.any((r) => r != ConnectivityResult.none);

    if (!hasInternet) {
      // No internet — skip geocoding, watch for connectivity
      _startConnectivityWatch();
      return;
    }

    setState(() => _loading = true);
    try {
      final placemarks = await placemarkFromCoordinates(
        widget.lat!,
        widget.lng!,
      );
      if (placemarks.isNotEmpty && mounted) {
        final p = placemarks.first;
        final parts = [
          p.street,
          p.subLocality,
          p.locality,
          p.administrativeArea,
        ].where((s) => s != null && s.isNotEmpty).toList();
        if (parts.isNotEmpty) {
          setState(() {
            _address = parts.join(', ');
            _loading = false;
          });
          _connectivitySub?.cancel();
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _loading = false);
      _startConnectivityWatch();
    }
  }
  void _startConnectivityWatch() {
    _connectivitySub?.cancel();
    _connectivitySub = Connectivity()
        .onConnectivityChanged
        .listen((List<ConnectivityResult> results) {
      final hasInternet = results.any((r) => r != ConnectivityResult.none);
      if (hasInternet && _address == null && mounted) {
        _resolveAddress();
      }
    });
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.lat == null && widget.lng == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: widget.color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: widget.color.withOpacity(0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.location_on_rounded, color: widget.color, size: 13),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: widget.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                if (_loading)
                  Row(
                    children: [
                      SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          valueColor: AlwaysStoppedAnimation(widget.color),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Resolving address…',
                        style: TextStyle(
                          fontSize: 10,
                          color: widget.color.withOpacity(0.6),
                        ),
                      ),
                    ],
                  )
                else ...[
                  if (_address != null) ...[
                    Text(
                      _address!,
                      style: TextStyle(
                        fontSize: 11,
                        color: widget.color,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: 1,
                      color: widget.color.withOpacity(0.12),
                      margin: const EdgeInsets.only(bottom: 4),
                    ),
                  ],
                  // Lat/Lon — always shown
                  Row(
                    children: [
                      Text(
                        'LAT ',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: widget.color.withOpacity(0.7),
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                        ),
                      ),
                      Text(
                        _fmt(widget.lat),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: widget.color,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        'LON ',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: widget.color.withOpacity(0.7),
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                        ),
                      ),
                      Text(
                        _fmt(widget.lng),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: widget.color,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
// ══════════════════════════════════════════════════════════════════════════════
// 14. ACTIVITY TIMELINE
// ══════════════════════════════════════════════════════════════════════════════

class ActivityTimeline extends StatelessWidget {
  final List<TimelineEntry> entries;
  final bool expanded;
  final VoidCallback onToggle;
  final String Function(DateTime?) fmtDateTime;

  const ActivityTimeline({
    super.key,
    required this.entries,
    required this.expanded,
    required this.onToggle,
    required this.fmtDateTime,
  });

  // ✅ ADD HERE (top-level function)
  IconData getIconFromKey(String key) {
    switch (key) {
      case 'check_in':
        return Icons.login_rounded;
      case 'check_out':
        return Icons.logout_rounded;
      case 'lunch':
        return Icons.lunch_dining_rounded;
      case 'lunch_return':
        return Icons.keyboard_return_rounded;
      case 'break_start':
        return Icons.coffee_rounded;
      case 'break_end':
        return Icons.coffee_rounded;
      case 'field_out':
        return Icons.directions_car_rounded;
      case 'field_return':
        return Icons.work_rounded;
      default:
        return Icons.help;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.outline.withOpacity(0.5)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.timeline_rounded,
                    color: AppColors.primary,
                    size: 15,
                  ),
                ),
                const SizedBox(width: 9),
                const Text(
                  'Activity Timeline',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${entries.length} event${entries.length != 1 ? 's' : ''}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 300),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 300),
            crossFadeState:
                expanded ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: Column(
              children: [
                const SizedBox(height: 14),
                ...List.generate(entries.length, (i) {
                  final e = entries[i];
                  final isLast = i == entries.length - 1;
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: e.color.withOpacity(0.12),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: e.color.withOpacity(0.35),
                                  width: 1.5,
                                ),
                              ),
                              child: Icon(
                                getIconFromKey(e.iconKey), // ✅ FIXED
                                color: e.color,
                                size: 15,
                              ),
                            ),
                            if (!isLast)
                              Expanded(
                                child: Container(
                                  width: 1.5,
                                  color: AppColors.outline,
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              bottom: isLast ? 0 : 14,
                              top: 4,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        e.label,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (e.badge != null) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: (e.badgeColor ?? e.color)
                                              .withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          border: Border.all(
                                            color: (e.badgeColor ?? e.color)
                                                .withOpacity(0.35),
                                          ),
                                        ),
                                        child: Text(
                                          e.badge!,
                                          style: TextStyle(
                                            fontSize: 9,
                                            color: e.badgeColor ?? e.color,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (e.subLabel != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      e.subLabel!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: e.badgeColor ?? e.color,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    fmtDateTime(e.time),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
            secondChild: const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 15. CONFIRM DIALOG — Generic reusable confirmation modal
// ══════════════════════════════════════════════════════════════════════════════

class ConfirmDialog extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final VoidCallback onConfirm;

  const ConfirmDialog({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.message,
    required this.onConfirm,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 30),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13.5,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.outline),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text(
                      cancelLabel,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      onConfirm();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: iconColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                    ),
                    child: Text(
                      confirmLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 16. DAY COMPLETE CARD — Shown after checkout
// ══════════════════════════════════════════════════════════════════════════════

class DayCompleteCard extends StatelessWidget {
  final String checkInTime;
  final String checkOutTime;
  final String netWorked;
  final VoidCallback onNewDay;

  const DayCompleteCard({
    super.key,
    required this.checkInTime,
    required this.checkOutTime,
    required this.netWorked,
    required this.onNewDay,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.success.withOpacity(0.15),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppColors.success.withOpacity(0.2)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Container(
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.success,
                      AppColors.success.withOpacity(0.5),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.success.withOpacity(0.1),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.success.withOpacity(0.25),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.success,
                        size: 36,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Day Complete! 🎉',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'You have successfully completed your\nattendance for today.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.outline),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: DaySummaryCell(
                              icon: Icons.login_rounded,
                              label: 'Checked In',
                              value: checkInTime,
                              color: AppColors.success,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 36,
                            color: AppColors.outline,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          Expanded(
                            child: DaySummaryCell(
                              icon: Icons.logout_rounded,
                              label: 'Checked Out',
                              value: checkOutTime,
                              color: AppColors.primary,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 36,
                            color: AppColors.outline,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          Expanded(
                            child: DaySummaryCell(
                              icon: Icons.timer_rounded,
                              label: 'Net Worked',
                              value: netWorked,
                              color: AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    PrimaryActionButton(
                      label: 'Fill Attendance for New Day',
                      icon: Icons.add_circle_outline_rounded,
                      color: AppColors.primary,
                      onTap: onNewDay,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 17. INFO SNACK BAR helper
// ══════════════════════════════════════════════════════════════════════════════

void showInfoSnackBar(BuildContext context, String message, Color color) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Row(
        children: [
          const Icon(Icons.warning_rounded, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Expanded(child: Text(message)),
        ],
      ),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ),
  );
}
