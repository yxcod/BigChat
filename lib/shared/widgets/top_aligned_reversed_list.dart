import 'package:flutter/material.dart';

/// Keeps a reversed chat list at the top when it contains only a few items.
/// Larger histories retain the regular lazy reversed viewport so the newest
/// message is visible on the first frame without building the whole history.
class TopAlignedReversedList extends StatelessWidget {
  const TopAlignedReversedList({
    super.key,
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
    this.onLoadOlder,
    this.padding = EdgeInsets.zero,
    this.sparseItemLimit = 12,
  });

  final ScrollController controller;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsetsGeometry padding;
  final int sparseItemLimit;
  final VoidCallback? onLoadOlder;

  @override
  Widget build(BuildContext context) {
    Widget buildList({required bool shrinkWrap}) => ListView.builder(
      controller: controller,
      padding: padding,
      reverse: true,
      shrinkWrap: shrinkWrap,
      itemCount: itemCount,
      itemBuilder: itemBuilder,
    );

    return NotificationListener<ScrollNotification>(
      onNotification: (event) {
        if (event.depth != 0 || event.metrics.axis != Axis.vertical) {
          return false;
        }
        // Only a movement towards older rows should fetch history. A drag
        // starting at the clamped edge must also work after an offline retry
        // or a page containing only hidden/already cached messages.
        final towardsOlder =
            event is ScrollUpdateNotification && (event.scrollDelta ?? 0) > 0;
        final atEdge =
            event is ScrollStartNotification && event.dragDetails != null;
        if ((towardsOlder || atEdge) &&
            event.metrics.maxScrollExtent > 0 &&
            event.metrics.extentAfter <= 5) {
          onLoadOlder?.call();
        }
        return false;
      },
      child: Align(
        alignment: Alignment.topCenter,
        child: buildList(shrinkWrap: itemCount <= sparseItemLimit),
      ),
    );
  }
}
