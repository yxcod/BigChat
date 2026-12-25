import 'package:flutter/material.dart';

import '../../../shared/widgets/app_modal.dart';
import '../../../utils/http.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme_context.dart';
import '../../../shared/widgets/app_back_button.dart';

typedef ReportSender =
    Future<int> Function(String target, String category, String description);

Future<int> _sendReport(
  String target,
  String category,
  String description,
) async {
  final response = await HttpUtil().post(
    '/api/report/submit',
    data: {'target': target, 'category': category, 'description': description},
  );
  final data = response.data;
  return data is Map && data['code'] is int ? data['code'] as int : 503;
}

class UserReportPage extends StatefulWidget {
  const UserReportPage({
    super.key,
    required this.userName,
    required this.displayName,
    this.sender = _sendReport,
  });

  final String userName;
  final String displayName;
  final ReportSender sender;

  @override
  State<UserReportPage> createState() => _UserReportPageState();
}

class _UserReportPageState extends State<UserReportPage> {
  static const _reasons = <String>[
    '色情低俗',
    '欺诈骗钱',
    '骚扰辱骂',
    '违法违规',
    '冒充他人',
    '其他',
  ];

  final TextEditingController _descriptionController = TextEditingController();
  String? _selectedReason;
  bool _submitting = false;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_selectedReason == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请选择举报原因')));
      return;
    }
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    int code;
    try {
      code = await widget.sender(
        widget.userName,
        _selectedReason!,
        _descriptionController.text.trim(),
      );
    } catch (_) {
      code = -1;
    }
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final submitted = code == 100 || code == 409;
    final message = switch (code) {
      100 => '管理员将核实你提交的举报内容。',
      409 => '你对此账号的举报仍在处理中，无需重复提交。',
      429 => '过去 24 小时提交次数已达上限，请稍后再试。',
      404 => '该账号不存在或已注销。',
      400 => '请核对举报对象及填写的内容，不能举报自己。',
      503 => '服务暂不可用，请稍后重试。',
      _ => '未能确认提交结果，请检查网络和登录状态后重试。',
    };
    await showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: Text(
          code == 100
              ? '举报已提交'
              : code == 409
              ? '已有待处理举报'
              : '未能提交举报',
        ),
        content: Text(message),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
    if (mounted && submitted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayName = widget.displayName.trim().isEmpty
        ? widget.userName
        : widget.displayName.trim();
    final initial = displayName.characters.isEmpty
        ? '?'
        : displayName.characters.first;
    return Scaffold(
      backgroundColor: context.appPageBackground,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('举报用户'),
        centerTitle: true,
        backgroundColor: context.appSurface,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _ReportCard(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: CircleAvatar(
                backgroundColor: const Color(0x1F07C160),
                child: Text(
                  initial,
                  style: const TextStyle(color: AppColors.primary),
                ),
              ),
              title: Text(
                displayName,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('账号：${widget.userName}'),
            ),
          ),
          const SizedBox(height: 16),
          Text('请选择举报原因', style: TextStyle(color: context.appTextSecondary)),
          const SizedBox(height: 8),
          _ReportCard(
            child: RadioGroup<String>(
              groupValue: _selectedReason,
              onChanged: (value) => setState(() => _selectedReason = value),
              child: Column(
                children: [
                  for (var index = 0; index < _reasons.length; index++) ...[
                    RadioListTile<String>(
                      key: Key('report_reason_$index'),
                      value: _reasons[index],
                      enabled: !_submitting,
                      activeColor: AppColors.primary,
                      title: Text(_reasons[index]),
                    ),
                    if (index != _reasons.length - 1)
                      Divider(height: 1, indent: 16, color: context.appDivider),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('补充说明（选填）', style: TextStyle(color: context.appTextSecondary)),
          const SizedBox(height: 8),
          _ReportCard(
            child: TextField(
              key: const Key('report_description_field'),
              controller: _descriptionController,
              readOnly: _submitting,
              minLines: 4,
              maxLines: 6,
              maxLength: 200,
              decoration: const InputDecoration(
                hintText: '请描述具体情况',
                border: InputBorder.none,
                contentPadding: EdgeInsets.all(16),
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('report_submit_button'),
            onPressed: _submitting ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(_submitting ? '提交中…' : '提交举报'),
          ),
          const SizedBox(height: 10),
          Text(
            '管理员将看到双方账号、举报原因和补充说明。不会自动上传聊天记录，请勿填写密码等敏感信息。',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.appTextSecondary),
          ),
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.appSurface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
