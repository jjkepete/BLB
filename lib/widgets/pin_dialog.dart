import 'package:blt/consts/color.dart';
import 'package:blt/utils/ui_scale.dart';
import 'package:blt/widgets/pink_style.dart';
import 'package:dpad/dpad.dart';
import 'package:flutter/material.dart';

// 遥控器可操作的数字键盘弹窗。确认返回 PIN 字符串，取消返回 null。
Future<String?> showPinDialog(
  BuildContext context, {
  required String title,
  String? subtitle,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PinDialog(title: title, subtitle: subtitle),
  );
}

const pinLength = 4;

class _PinDialog extends StatefulWidget {
  final String title;
  final String? subtitle;

  const _PinDialog({required this.title, this.subtitle});

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  String _input = '';

  void _append(String d) {
    if (_input.length >= pinLength) return;
    setState(() => _input += d);
    if (_input.length == pinLength) {
      // 输满自动提交，省一次遥控器操作
      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted && _input.length == pinLength) {
          Navigator.of(context).pop(_input);
        }
      });
    }
  }

  void _backspace() {
    if (_input.isEmpty) return;
    setState(() => _input = _input.substring(0, _input.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: EdgeInsets.symmetric(horizontal: 60 * ui, vertical: 40 * ui),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24 * ui),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 36 * ui, vertical: 26 * ui),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              style: TextStyle(
                fontSize: 28 * ui,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            if (widget.subtitle != null) ...[
              SizedBox(height: 6 * ui),
              Text(
                widget.subtitle!,
                style: TextStyle(fontSize: 18 * ui, color: Colors.grey.shade600),
              ),
            ],
            SizedBox(height: 18 * ui),
            _buildDots(ui),
            SizedBox(height: 22 * ui),
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
            ])
              Padding(
                padding: EdgeInsets.only(bottom: 12 * ui),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final d in row)
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8 * ui),
                        child: _PinKey(
                          label: d,
                          autofocus: d == '1',
                          onTap: () => _append(d),
                        ),
                      ),
                  ],
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8 * ui),
                  child: _PinKey(
                    icon: Icons.backspace_rounded,
                    onTap: _backspace,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8 * ui),
                  child: _PinKey(label: '0', onTap: () => _append('0')),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8 * ui),
                  child: _PinKey(
                    label: '取消',
                    small: true,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDots(double ui) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < pinLength; i++)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 10 * ui),
            child: Container(
              width: 22 * ui,
              height: 22 * ui,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < _input.length
                    ? biliPink
                    : Colors.grey.withValues(alpha: 0.25),
              ),
            ),
          ),
      ],
    );
  }
}

class _PinKey extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool autofocus;
  final bool small;

  const _PinKey({
    this.label,
    this.icon,
    required this.onTap,
    this.autofocus = false,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final side = 84 * ui;
    return DpadFocusable(
      autofocus: autofocus,
      onSelect: onTap,
      builder: pinkFocusEffect(
        ui: ui,
        radius: 18 * ui,
        backgroundColor: Colors.grey.withValues(alpha: 0.10),
        focusedBackgroundColor: biliPink.withValues(alpha: 0.16),
      ),
      child: SizedBox(
        width: small ? 108 * ui : side,
        height: side,
        child: Center(
          child: icon != null
              ? Icon(icon, size: 32 * ui, color: Colors.black54)
              : Text(
                  label ?? '',
                  style: TextStyle(
                    fontSize: (small ? 22 : 32) * ui,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
        ),
      ),
    );
  }
}
