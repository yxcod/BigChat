import 'package:flutter/material.dart';

import '../features/location/data/app_location_service.dart';
import '../shared/widgets/jade_glass_scaffold.dart';

typedef CityLocator = Future<String> Function();

class RegionEditorPage extends StatefulWidget {
  const RegionEditorPage({
    super.key,
    required this.initialRegion,
    this.cityLocator,
  });

  final String initialRegion;
  final CityLocator? cityLocator;

  @override
  State<RegionEditorPage> createState() => _RegionEditorPageState();
}

class _RegionEditorPageState extends State<RegionEditorPage> {
  late final TextEditingController _controller;
  bool _isLocating = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialRegion,
    )..selection = TextSelection.collapsed(offset: widget.initialRegion.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<String> _locateCity() async {
    final place = await AppLocationService().locate(
      upload: false,
      timeout: const Duration(seconds: 10),
    );
    return place.cityRegion.isEmpty ? place.address : place.cityRegion;
  }

  Future<void> _useCurrentLocation() async {
    if (_isLocating) return;
    setState(() => _isLocating = true);
    try {
      final region = await (widget.cityLocator ?? _locateCity)();
      if (!mounted) return;
      if (region.trim().isEmpty) throw Exception('未解析到市级地区');
      final normalizedRegion = region.trim().characters.take(8).toString();
      setState(() {
        _controller.text = normalizedRegion;
        _controller.selection = TextSelection.collapsed(
          offset: _controller.text.length,
        );
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('定位失败：$error，请手动填写地区'),
          duration: const Duration(seconds: 2),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _complete() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请填写市级地区'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    if (value.characters.length > 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('地区不能超过8个字'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '设置地区',
      leading: TextButton(
        onPressed: () => Navigator.pop(context),
        style: TextButton.styleFrom(
          foregroundColor: palette.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(48, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          '取消',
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
          key: const Key('region_complete_button'),
          onPressed: _complete,
          style: FilledButton.styleFrom(
            backgroundColor: palette.accentIcon,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            minimumSize: const Size(56, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: const Text(
            '保存',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          12,
          10,
          12,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            JadeGlassCard(
              radius: 20,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const Key('use_current_location_button'),
                  onTap: _isLocating ? null : _useCurrentLocation,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        JadeGlassIconBox(
                          icon: Icons.my_location_rounded,
                          background: palette.emeraldTileBg,
                          color: palette.accentIcon,
                          size: 40,
                          iconSize: 20,
                          radius: 12,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '使用当前位置',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '自动获取所在城市',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_isLocating)
                          SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: palette.accentIcon,
                            ),
                          )
                        else
                          Icon(
                            Icons.chevron_right_rounded,
                            color: palette.textSecondary,
                            size: 22,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Text(
                '手动填写',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            JadeGlassCard(
              radius: 20,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: TextField(
                key: const Key('region_manual_field'),
                controller: _controller,
                autofocus: false,
                maxLength: 8,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _complete(),
                decoration: InputDecoration(
                  hintText: '手动填写，例如：山东省 济南市',
                  hintStyle: TextStyle(color: palette.textSecondary),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  counterStyle: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                  ),
                ),
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 16.5,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: Text(
                '地区信息精确到市即可，不会保存具体街道位置。',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
