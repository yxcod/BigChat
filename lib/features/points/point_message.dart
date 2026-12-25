// Keep legacy wire tags readable without modifying stored messages or user prose.
final pointCardPattern = RegExp(
  r'^\[(?:积分|星贝)(赠礼|福袋)\] #([1-9][0-9]{0,18})(?: ([1-9][0-9]{0,6})(?: (equal|random))?)?$',
);

String pointPreview(String text) {
  if (text == '[积分赠礼]') return '[星贝赠礼]';
  if (text == '[积分福袋]') return '[星贝福袋]';
  final match = pointCardPattern.firstMatch(text);
  return match == null ? text : '[星贝${match[1]}]';
}
