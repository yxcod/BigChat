import 'package:flutter/material.dart';

import '../widgets/jade_glass_scaffold.dart';

/// 全局统一的单字段文本编辑页面。
///
/// 删除、退出等确认操作仍使用弹窗；凡是需要用户输入文本的设置都应进入
/// 此类独立页面，避免键盘与弹窗叠加导致的布局和焦点问题。
class AppTextEditorPage extends StatefulWidget {
  const AppTextEditorPage({
    super.key,
    required this.title,
    required this.initialValue,
    required this.hintText,
    required this.maxLength,
    this.maxLines = 1,
    this.allowEmpty = true,
    this.emptyMessage = '请输入内容',
    this.saveText = '保存',
    this.cancelText = '取消',
    this.fieldKey,
    this.saveButtonKey,
  });

  final String title;
  final String initialValue;
  final String hintText;
  final int maxLength;
  final int maxLines;
  final bool allowEmpty;
  final String emptyMessage;
  final String saveText;
  final String cancelText;
  final Key? fieldKey;
  final Key? saveButtonKey;

  @override
  State<AppTextEditorPage> createState() => _AppTextEditorPageState();
}

class _AppTextEditorPageState extends State<AppTextEditorPage> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  Animation<double>? _routeAnimation;
  bool _focusScheduled = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue)
      ..selection = TextSelection.collapsed(offset: widget.initialValue.length);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_focusScheduled) return;
    _focusScheduled = true;
    final anim = ModalRoute.of(context)?.animation;
    if (anim == null || anim.status == AnimationStatus.completed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    } else {
      _routeAnimation = anim;
      anim.addStatusListener(_handleRouteAnimationStatus);
    }
  }

  void _handleRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
      _routeAnimation = null;
      if (mounted) _focusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final value = _controller.text.trim();
    if (!widget.allowEmpty && value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.emptyMessage),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: JadeGlassPageScaffold(
        title: widget.title,
        leading: TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: palette.textPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(48, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            widget.cancelText,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        trailing: SizedBox(
          height: 32,
          child: FilledButton(
            key: widget.saveButtonKey,
            onPressed: _save,
            style: FilledButton.styleFrom(
              backgroundColor: palette.accentIcon,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(56, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(widget.saveText),
          ),
        ),
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            12,
            10,
            12,
            MediaQuery.paddingOf(context).bottom + 24,
          ),
          child: JadeGlassCard(
            radius: 20,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: TextField(
              key: widget.fieldKey,
              controller: _controller,
              focusNode: _focusNode,
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              maxLength: widget.maxLength,
              minLines: widget.maxLines > 1 ? widget.maxLines : 1,
              maxLines: widget.maxLines,
              textInputAction: widget.maxLines == 1
                  ? TextInputAction.done
                  : TextInputAction.newline,
              onSubmitted: widget.maxLines == 1 ? (_) => _save() : null,
              decoration: InputDecoration(
                hintText: widget.hintText,
                hintStyle: TextStyle(color: palette.textSecondary),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                counterStyle: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12,
                ),
              ),
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 16.5,
                height: 1.45,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
