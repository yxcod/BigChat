import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

class CalculatorDecoyPage extends StatefulWidget {
  const CalculatorDecoyPage({super.key, required this.onUnlocked, this.clock});
  final VoidCallback onUnlocked;
  final DateTime Function()? clock;

  @override
  State<CalculatorDecoyPage> createState() => _CalculatorDecoyPageState();
}

class _CalculatorDecoyPageState extends State<CalculatorDecoyPage> {
  String entry = '';
  String? op;
  double? left;
  bool result = false;

  String format(double n) {
    if (!n.isFinite) return '错误';
    if (n.abs() >= 1e12) return n.toStringAsExponential(6);
    return n.toStringAsFixed(9).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  void tap(String key) {
    setState(() {
      if (key == 'C' || entry == '错误') {
        entry = '';
        op = null;
        left = null;
        result = false;
        if (key == 'C') return;
      }
      if (key == '⌫') {
        if (entry.isNotEmpty)
          entry = result ? '' : entry.substring(0, entry.length - 1);
        result = false;
        return;
      }
      if ('÷×−+='.contains(key)) {
        if (entry.isEmpty && left != null && key != '=') {
          op = key;
          return;
        }
        final n = double.tryParse(entry) ?? 0;
        final a = left ?? 0;
        final total = switch (op) {
          '÷' => a / n,
          '×' => a * n,
          '−' => a - n,
          '+' => a + n,
          _ => n,
        };
        result = key == '=' || !total.isFinite;
        left = result ? null : total;
        op = result ? null : key;
        entry = result ? format(total) : '';
        return;
      }
      if (result) {
        entry = '';
        result = false;
      }
      if (entry.length >= 14) return;
      if (key == '.') {
        if (!entry.contains('.')) entry = entry.isEmpty ? '0.' : '$entry.';
      } else {
        entry += key;
        if (op == null && entry.length == 4) {
          final t = (widget.clock ?? DateTime.now)();
          if (entry == (t.hour * 100 + t.minute).toString().padLeft(4, '0'))
            widget.onUnlocked();
        }
      }
    });
  }

  Widget row(List<String> keys) => Expanded(
    child: Row(
      children: [
        for (final key in keys)
          Expanded(
            flex: key == '0' ? 2 : 1,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: LayoutBuilder(
                builder: (_, constraints) {
                  final isOp = '÷×−+='.contains(key);
                  final isActiveOp = isOp && key != '=' && op == key && entry.isEmpty;
                  final isFn = 'C⌫'.contains(key);
                  final isZero = key == '0';
                  final diameter = isZero
                      ? constraints.maxHeight
                      : constraints.maxWidth < constraints.maxHeight
                      ? constraints.maxWidth
                      : constraints.maxHeight;
                  final List<Color> bgGradient = isActiveOp
                      ? const [Color(0xFFFFFFFF), Color(0xFFF3F4F6)]
                      : isOp
                      ? const [Color(0xFFFFB23D), Color(0xFFF58A07)]
                      : isFn
                      ? const [Color(0xFFB4B6BC), Color(0xFF96989E)]
                      : const [Color(0xFF3A3C42), Color(0xFF282A30)];
                  final Color fg = isActiveOp
                      ? const Color(0xFFF58A07)
                      : isFn
                      ? const Color(0xFF101115)
                      : Colors.white;
                  return Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: isZero ? constraints.maxWidth : diameter,
                      height: diameter,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: bgGradient,
                        ),
                        borderRadius: BorderRadius.circular(diameter / 2),
                        border: Border.all(
                          color: isActiveOp
                              ? const Color(0xFFF58A07).withValues(alpha: 0.45)
                              : Colors.white.withValues(alpha: 0.12),
                          width: isActiveOp ? 1.5 : 0.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isActiveOp
                                ? Colors.white.withValues(alpha: 0.22)
                                : Colors.black.withValues(alpha: 0.35),
                            blurRadius: isActiveOp ? 14 : 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          key: ValueKey('calc_$key'),
                          borderRadius: BorderRadius.circular(diameter / 2),
                          onTap: () => tap(key),
                          child: Align(
                            alignment: isZero
                                ? Alignment.centerLeft
                                : Alignment.center,
                            child: Padding(
                              padding: isZero
                                  ? const EdgeInsets.only(left: 28)
                                  : EdgeInsets.zero,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: key == '⌫'
                                    ? Icon(
                                        Icons.backspace_outlined,
                                        semanticLabel: '退格',
                                        color: fg,
                                        size: 26,
                                      )
                                    : Text(
                                        key,
                                        style: TextStyle(
                                          color: fg,
                                          fontSize: isOp ? 32 : 28,
                                          fontWeight: isFn
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
    ),
    child: Scaffold(
      backgroundColor: const Color(0xFF101115),
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450, maxHeight: 820),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  Expanded(
                    flex: 2,
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 5,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (op != null)
                                Text(
                                  '${format(left!)} $op',
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 20,
                                  ),
                                ),
                              Text(
                                entry.isEmpty ? '0' : entry,
                                key: const ValueKey('calc_display'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 64,
                                  fontWeight: FontWeight.w300,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  row(['C', '⌫', '÷', '×']),
                  row(['7', '8', '9', '−']),
                  row(['4', '5', '6', '+']),
                  row(['1', '2', '3', '.']),
                  row(['0', '=']),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
