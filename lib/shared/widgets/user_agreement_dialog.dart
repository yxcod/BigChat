import 'package:flutter/material.dart';

import 'app_modal.dart';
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
    builder: (context) => AppSheet(
      key: Key('${id}_dialog'),
      title: Text(title),
      content: const Text('$legalDates\n运营者  $legalContact\n$legalEmail'),
      list: SliverList.builder(
        itemCount: sections.length,
        itemBuilder: (context, index) {
          final (heading, body) = sections[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    heading,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  body,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(height: 1.65, fontSize: 15),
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
    ),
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
    Widget link(
      String id,
      String title,
      Future<void> Function(BuildContext) open,
    ) => TextButton(
      key: Key('${prefix}_${id}_link'),
      onPressed: () => open(context),
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 2),
      ),
      child: Text(
        '《$title》',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              key: Key('${prefix}_agreement_checkbox'),
              semanticLabel: '同意用户协议和隐私政策',
              value: accepted,
              visualDensity: VisualDensity.compact,
              onChanged: (value) => onChanged(value ?? false),
            ),
            const Flexible(
              child: Text('我已阅读并同意', style: TextStyle(fontSize: 13)),
            ),
          ],
        ),
        link('user_agreement', '用户协议', showUserAgreementDialog),
        link('privacy_policy', '隐私政策', showPrivacyPolicyDialog),
        if (showError)
          Semantics(
            liveRegion: true,
            child: Text(
              consentReminder,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13,
              ),
            ),
          ),
      ],
    );
  }
}
