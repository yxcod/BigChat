import 'package:flutter/material.dart';
import 'package:flutter_base/features/points/point_message.dart';

import '../../model/messageModel.dart';
import 'app_selectable_text.dart';
import 'jade_glass_scaffold.dart';

class QuotedMessageView extends StatelessWidget {
  const QuotedMessageView({
    super.key,
    required this.quote,
    this.compact = false,
  });

  final MessageQuote quote;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Container(
      constraints: const BoxConstraints(maxWidth: 260),
      margin: EdgeInsets.only(bottom: compact ? 0 : 7),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: palette.softChipBg,
        borderRadius: BorderRadius.circular(9),
        border: Border(
          left: BorderSide(color: palette.accentIcon, width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            quote.senderLabel.isEmpty ? quote.senderId : quote.senderLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.textPrimary.withValues(alpha: 0.85),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            pointPreview(quote.preview),
            maxLines: compact ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class QuoteComposerPreview extends StatelessWidget {
  const QuoteComposerPreview({
    super.key,
    required this.quote,
    required this.onClose,
  });

  final MessageQuote quote;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.only(left: 8, right: 3, top: 5, bottom: 5),
      decoration: BoxDecoration(
        color: palette.isDark
            ? const Color(0x700B1210)
            : const Color(0x99EBF5F0),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(child: QuotedMessageView(quote: quote, compact: true)),
          IconButton(
            key: const ValueKey('cancel_message_quote'),
            tooltip: '取消引用',
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: Icon(Icons.close, size: 18, color: palette.textSecondary),
          ),
        ],
      ),
    );
  }
}

class QuotedTextMessageBubble extends StatelessWidget {
  const QuotedTextMessageBubble({
    super.key,
    required this.quote,
    required this.text,
    required this.bubbleColor,
    required this.textColor,
    required this.borderRadius,
    this.maxWidth,
    this.gradient,
    this.border,
    this.boxShadow,
  });

  final MessageQuote quote;
  final String text;
  final Color bubbleColor;
  final Color textColor;
  final BorderRadius borderRadius;
  final double? maxWidth;
  final Gradient? gradient;
  final BoxBorder? border;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('quoted_text_message_bubble'),
      constraints: BoxConstraints(maxWidth: maxWidth ?? 280),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: gradient == null ? bubbleColor : null,
        gradient: gradient,
        borderRadius: borderRadius,
        border: border,
        boxShadow:
            boxShadow ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(9),
              border: Border(
                left: BorderSide(
                  color: textColor.withValues(alpha: 0.62),
                  width: 3,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  quote.senderLabel.isEmpty
                      ? quote.senderId
                      : quote.senderLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor.withValues(alpha: 0.86),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  pointPreview(quote.preview),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor.withValues(alpha: 0.76),
                    fontSize: 13,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          AppSelectableText(
            text,
            style: TextStyle(color: textColor, fontSize: 15.5, height: 1.35),
          ),
        ],
      ),
    );
  }
}
