import 'package:flutter/material.dart';

import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../location/data/nearby_places_service.dart';
import '../../location/domain/nearby_place.dart';

typedef NearbyPlacesLoader = Future<NearbyPlacesResult> Function();

class MomentLocationPickerPage extends StatefulWidget {
  const MomentLocationPickerPage({
    super.key,
    this.selectedLocation,
    this.loader,
  });

  final String? selectedLocation;
  final NearbyPlacesLoader? loader;

  @override
  State<MomentLocationPickerPage> createState() =>
      _MomentLocationPickerPageState();
}

class _MomentLocationPickerPageState extends State<MomentLocationPickerPage> {
  final TextEditingController _searchController = TextEditingController();
  NearbyPlacesResult? _result;
  Object? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final result = await (widget.loader ?? NearbyPlacesService().load)();
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  List<NearbyPlace> get _filteredPlaces {
    final places = _result?.places ?? const <NearbyPlace>[];
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return places;
    return places
        .where(
          (place) =>
              place.name.toLowerCase().contains(query) ||
              place.address.toLowerCase().contains(query),
        )
        .toList(growable: false);
  }

  void _select(String value) => Navigator.of(context).pop(value);

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '所在位置',
      leading: TextButton(
        onPressed: () => Navigator.maybePop(context),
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: palette.glassCardBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: palette.glassCardBorder, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: palette.glassShadow,
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('moment_location_search_field'),
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      textInputAction: TextInputAction.search,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                      ),
                      decoration: InputDecoration(
                        hintText: '搜索附近位置',
                        hintStyle: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 15,
                        ),
                        isCollapsed: true,
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  if (_query.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      child: Icon(
                        Icons.cancel_rounded,
                        size: 18,
                        color: palette.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(child: _buildBody(context, palette)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, JadeGlassPalette palette) {
    if (_error != null) {
      final message = _error.toString().replaceFirst('Exception: ', '').trim();
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: JadeGlassCard(
            radius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: palette.emeraldTileBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.location_off_outlined,
                    color: palette.accentIcon,
                    size: 30,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  message.isEmpty ? '位置获取失败' : message,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.textSecondary, fontSize: 14),
                ),
                const SizedBox(height: 14),
                TextButton(
                  onPressed: _load,
                  style: TextButton.styleFrom(
                    backgroundColor: palette.emeraldTileBg,
                    foregroundColor: palette.accentIcon,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    '重新获取',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_result == null) {
      return Center(
        child: CircularProgressIndicator(color: palette.accentIcon),
      );
    }
    final city = _result!.currentCity;
    final cityMatches =
        _query.trim().isEmpty ||
        city.toLowerCase().contains(_query.toLowerCase());
    final places = _filteredPlaces;
    final tiles = <Widget>[
      _LocationTile(
        key: const Key('hide_moment_location'),
        name: '不显示位置',
        icon: Icons.location_off_outlined,
        iconBg: palette.slateTileBg,
        iconColor: palette.slateIcon,
        selected: widget.selectedLocation == null,
        accent: true,
        palette: palette,
        onTap: () => _select(''),
      ),
      if (cityMatches)
        _LocationTile(
          key: const Key('current_city_location'),
          name: city,
          subtitle: '当前城市',
          icon: Icons.my_location_rounded,
          iconBg: palette.emeraldTileBg,
          iconColor: palette.accentIcon,
          selected: widget.selectedLocation == city,
          palette: palette,
          onTap: () => _select(city),
        ),
      ...places.map(
        (place) => _LocationTile(
          key: ValueKey('nearby-place-${place.name}'),
          name: place.name,
          subtitle: _placeSubtitle(place),
          icon: Icons.place_outlined,
          iconBg: palette.tealTileBg,
          iconColor: palette.tealIcon,
          selected: widget.selectedLocation == place.name,
          palette: palette,
          onTap: () => _select(place.name),
        ),
      ),
    ];

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        12,
        4,
        12,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        JadeGlassCard(
          radius: 20,
          child: Column(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: 66,
                    endIndent: 16,
                    color: palette.divider,
                  ),
                tiles[i],
              ],
            ],
          ),
        ),
        if (!cityMatches && places.isEmpty)
          Padding(
            padding: const EdgeInsets.all(36),
            child: Center(
              child: Text(
                '没有匹配的位置',
                style: TextStyle(color: palette.textSecondary),
              ),
            ),
          ),
      ],
    );
  }

  String _placeSubtitle(NearbyPlace place) {
    final distance = place.distanceMeters;
    final distanceText = distance == null
        ? ''
        : distance < 1000
        ? '${distance}m'
        : '${(distance / 1000).toStringAsFixed(1)}km';
    if (distanceText.isEmpty) return place.address;
    if (place.address.isEmpty) return distanceText;
    return '$distanceText  |  ${place.address}';
  }
}

class _LocationTile extends StatelessWidget {
  const _LocationTile({
    super.key,
    required this.name,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.palette,
    required this.onTap,
    this.subtitle = '',
    this.selected = false,
    this.accent = false,
  });

  final String name;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final JadeGlassPalette palette;
  final String subtitle;
  final bool selected;
  final bool accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              JadeGlassIconBox(
                icon: icon,
                background: selected ? palette.emeraldTileBg : iconBg,
                color: selected ? palette.accentIcon : iconColor,
                size: 38,
                iconSize: 19,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        color: accent || selected
                            ? palette.accentIcon
                            : palette.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (selected)
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: palette.accentIcon,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 15,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
