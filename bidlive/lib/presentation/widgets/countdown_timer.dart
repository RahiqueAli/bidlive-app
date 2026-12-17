// lib/presentation/widgets/countdown_timer.dart

import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class CountdownTimer extends StatefulWidget {
  final DateTime endTime;
  final TextStyle? style;
  final bool compact;

  const CountdownTimer({
    super.key,
    required this.endTime,
    this.style,
    this.compact = false,
  });

  @override
  State<CountdownTimer> createState() => _CountdownTimerState();
}

class _CountdownTimerState extends State<CountdownTimer> {
  late Timer _timer;
  late Duration _remaining;

  @override
  void initState() {
    super.initState();
    _remaining = widget.endTime.difference(DateTime.now());
    if (_remaining.isNegative) _remaining = Duration.zero;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _remaining = widget.endTime.difference(DateTime.now());
          if (_remaining.isNegative) _remaining = Duration.zero;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant CountdownTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.endTime != widget.endTime) {
      setState(() {
        _remaining = widget.endTime.difference(DateTime.now());
        if (_remaining.isNegative) _remaining = Duration.zero;
      });
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_remaining == Duration.zero) {
      return Text('Ended', style: widget.style?.copyWith(color: AppTheme.error)
          ?? const TextStyle(color: AppTheme.error, fontWeight: FontWeight.w600));
    }

    final isUrgent = _remaining.inMinutes <= 30;
    final color = isUrgent ? AppTheme.error : AppTheme.primaryOrange;

    if (widget.compact) {
      return Text(
        _formatCompact(_remaining),
        style: (widget.style ?? const TextStyle()).copyWith(
          color: color, fontWeight: FontWeight.w700,
        ),
      );
    }

    final days = _remaining.inDays;
    final hours = _remaining.inHours % 24;
    final minutes = _remaining.inMinutes % 60;
    final seconds = _remaining.inSeconds % 60;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (days > 0) ...[
          _TimeUnit(value: days, label: 'd', color: color),
          const SizedBox(width: 6),
        ],
        _TimeUnit(value: hours, label: 'h', color: color),
        const SizedBox(width: 6),
        _TimeUnit(value: minutes, label: 'm', color: color),
        const SizedBox(width: 6),
        _TimeUnit(value: seconds, label: 's', color: color),
      ],
    );
  }

  String _formatCompact(Duration d) {
    if (d.inDays > 0) return '${d.inDays}d ${d.inHours % 24}h';
    if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}m';
    if (d.inMinutes > 0) return '${d.inMinutes}m ${d.inSeconds % 60}s';
    return '${d.inSeconds}s';
  }
}

class _TimeUnit extends StatelessWidget {
  final int value;
  final String label;
  final Color color;

  const _TimeUnit({required this.value, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '${value.toString().padLeft(2, '0')}$label',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }
}

