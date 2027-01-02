import 'package:flutter/material.dart';

import 'app_modal.dart';
import 'jade_glass_scaffold.dart';
import 'legal_documents.dart';

Future<void> showUserAgreementDialog(BuildContext context) =>
    _showDocument(context, 'user_agreement', '用户协议', userAgreement);

Future<void> showPrivacyPolicyDialog(BuildContext context) =>
    _showDocument(context, 'privacy_policy', '隐私政策', privacyPolicy);

Future<void> _showDocument(
  BuildContext context,
  String id,
  String title,
  List<LegalSection> sections,
) {
  return showAppSheet<void>(
    useRootNavigator: true,
    context: context,
    builder: (context) {
      final palette = JadeGlassPalette.of(context);
      return AppSheet(
        key: Key('${id}_dialog'),
        title: Text(title),
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: palette.softChipBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.softChipBorder, width: 0.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                legalDates,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '运营者：$legalContact  ·  $legalEmail',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        list: SliverList.builder(
          itemCount: sections.length,
          itemBuilder: (context, index) {
            final (heading, body) = sections[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      heading,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    body,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: palette.textPrimary.withValues(alpha: 0.88),
                      height: 1.65,
                      fontSize: 14.5,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        actions: [
          AppModalAction(
            key: Key('${id}_confirm_button'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      );
    },
  );
}

class AgreementConsent extends StatelessWidget {
  const AgreementConsent({
    super.key,
    required this.prefix,
    required this.accepted,
    required this.showError,
    required this.onChanged,
  });

  final String prefix;
  final bool accepted;
  final bool showError;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final baseStyle = TextStyle(
      color: palette.textSecondary,
      fontSize: 12.5,
      height: 1.5,
    );
    final linkStyle = TextStyle(
      color: palette.accentIcon,
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      height: 1.5,
    );

    WidgetSpan linkSpan(
      String id,
      String title,
      Future<void> Function(BuildContext) open,
    ) => WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: GestureDetector(
        key: Key('${prefix}_${id}_link'),
        behavior: HitTestBehavior.opaque,
        onTap: () => open(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1.5),
          child: Text('《$title》', style: linkStyle),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 32,
              height: 28,
              child: Checkbox(
                key: Key('${prefix}_agreement_checkbox'),
                semanticLabel: '同意用户协议和隐私政策',
                value: accepted,
                activeColor: palette.accentIcon,
                checkColor: Colors.white,
                side: BorderSide(
                  color: palette.textSecondary.withValues(alpha: 0.55),
                  width: 1.4,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: (value) => onChanged(value ?? false),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text.rich(
                  TextSpan(
                    style: baseStyle,
                    children: [
                      const TextSpan(text: '我已阅读并同意'),
                      linkSpan('user_agreement', '用户协议', showUserAgreementDialog),
                      const TextSpan(text: '与'),
                      linkSpan('privacy_policy', '隐私政策', showPrivacyPolicyDialog),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        if (showError)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 36),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                liveRegion: true,
                child: Text(
                  consentReminder,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
