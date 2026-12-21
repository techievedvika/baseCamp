import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CustomFormAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final Color backgroundColor;
  final Color iconColor;
  final List<Widget>? actions;
  final String? officeInTime;
  final String? officeOutTime;

  bool get _showTiming =>
      officeInTime != null &&
          officeInTime!.isNotEmpty &&
          officeOutTime != null &&
          officeOutTime!.isNotEmpty;

  const CustomFormAppBar({
    super.key,
    required this.title,
    required this.backgroundColor,
    this.iconColor = Colors.white,
    this.actions,
    this.officeInTime,
    this.officeOutTime,
  });

  @override
  Size get preferredSize => Size.fromHeight(_showTiming ? 78 : kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      elevation: 0,
      centerTitle: true,
      automaticallyImplyLeading: false,
      toolbarHeight: _showTiming ? 78 : kToolbarHeight,
      backgroundColor: Colors.transparent,
      iconTheme: IconThemeData(color: iconColor),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: backgroundColor,
        statusBarIconBrightness: Brightness.light,
      ),

      // ── Background — colour unchanged, subtle bottom border for depth ─────
      flexibleSpace: Container(
        decoration: BoxDecoration(
          color: backgroundColor,
          border: Border(
            bottom: BorderSide(
              color: Colors.white.withOpacity(0.08),
              width: 1,
            ),
          ),
        ),
      ),

      // ── Hamburger ─────────────────────────────────────────────────────────
      leading: Builder(
        builder: (innerContext) => GestureDetector(
          onTap: () => Scaffold.of(innerContext).openDrawer(),
          child: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Center(
              child: _StyledHamburger(color: iconColor),
            ),
          ),
        ),
      ),

      titleSpacing: 0,

      // ── Title ──────────────────────────────────────────────────────────────
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TitleBlock(title: title, iconColor: iconColor),
          if (_showTiming) ...[
            const SizedBox(height: 6),
            _OfficePill(
              inTime: officeInTime!,
              outTime: officeOutTime!,
              iconColor: iconColor,
            ),
          ],
        ],
      ),

      actions: actions ?? [const SizedBox(width: 56)],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STYLED HAMBURGER
// Three lines: long · short · long with rounded caps.
// Sits inside a frosted circular button.
// ─────────────────────────────────────────────────────────────────────────────

class _StyledHamburger extends StatelessWidget {
  final Color color;
  const _StyledHamburger({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        shape: BoxShape.circle,
        border: Border.all(color: color.withOpacity(0.20), width: 1),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Bar(color: color, width: 16),
            const SizedBox(height: 4),
            _Bar(color: color, width: 11), // shorter middle
            const SizedBox(height: 4),
            _Bar(color: color, width: 16),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  final Color color;
  final double width;
  const _Bar({required this.color, required this.width});

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 1.8,
    decoration: BoxDecoration(
      color: color.withOpacity(0.9),
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// TITLE BLOCK
// Small all-caps label + accent lines above the main screen name.
// Splits "Submit Attendance" → tag: "SUBMIT"  main: "Attendance"
// ─────────────────────────────────────────────────────────────────────────────

class _TitleBlock extends StatelessWidget {
  final String title;
  final Color iconColor;
  const _TitleBlock({required this.title, required this.iconColor});

  _TitleParts _split() {
    final words = title.trim().split(RegExp(r'\s+'));
    if (words.length == 1) return _TitleParts(tag: null, main: words[0]);
    return _TitleParts(
      tag: words.first.toUpperCase(),
      main: words.sublist(1).join(' '),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parts = _split();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (parts.tag != null) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _AccentLine(color: iconColor),
              const SizedBox(width: 7),
              Text(
                parts.tag!,
                style: TextStyle(
                  color: iconColor.withOpacity(0.60),
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2.2,
                ),
              ),
              const SizedBox(width: 7),
              _AccentLine(color: iconColor),
            ],
          ),
          const SizedBox(height: 2),
        ],
        Text(
          parts.main,
          style: TextStyle(
            color: iconColor,
            fontWeight: FontWeight.w700,
            fontSize: 20,
            letterSpacing: 0.3,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

class _TitleParts {
  final String? tag;
  final String main;
  const _TitleParts({required this.tag, required this.main});
}

class _AccentLine extends StatelessWidget {
  final Color color;
  const _AccentLine({required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 1,
    decoration: BoxDecoration(
      color: color.withOpacity(0.40),
      borderRadius: BorderRadius.circular(1),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// OFFICE TIMING PILL
// ─────────────────────────────────────────────────────────────────────────────

class _OfficePill extends StatelessWidget {
  final String inTime;
  final String outTime;
  final Color iconColor;

  const _OfficePill({
    required this.inTime,
    required this.outTime,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final textColor    = iconColor.withOpacity(0.95);
    final mutedColor   = iconColor.withOpacity(0.55);
    final pillBg       = iconColor.withOpacity(0.11);
    final dividerColor = iconColor.withOpacity(0.22);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: iconColor.withOpacity(0.16), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // IN ────────────────────────────────────────────────────────────────
          Icon(Icons.login_rounded, size: 10, color: mutedColor),
          const SizedBox(width: 3),
          Text(
            'IN',
            style: TextStyle(
              fontSize: 8.5,
              color: mutedColor,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            inTime,
            style: TextStyle(
              fontSize: 11,
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),

          // Divider ───────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Container(width: 1, height: 12, color: dividerColor),
          ),

          // OUT ───────────────────────────────────────────────────────────────
          Icon(Icons.logout_rounded, size: 10, color: mutedColor),
          const SizedBox(width: 3),
          Text(
            'OUT',
            style: TextStyle(
              fontSize: 8.5,
              color: mutedColor,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            outTime,
            style: TextStyle(
              fontSize: 11,
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}