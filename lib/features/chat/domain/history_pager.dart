import '../../../core/parsing/json_value_parser.dart';

/// The cursor belongs to the server window, never to the visible message count:
/// a conversation can contain hidden rows, pending sends and local-only media.
class HistoryPager {
  HistoryPager({required this.group});

  final bool group;
  static const pageSize = 100;
  bool hasOlder = true;
  int _beforeId = 0;
  int _beforeTime = 0;
  int _legacyLimit = 0;
  int? _head;

  int limit({required bool older}) =>
      older && _legacyLimit > 0 ? _legacyLimit + pageSize : pageSize;

  Map<String, int> cursor({required bool older}) => {
    'beforeId': older ? _beforeId : 0,
    'beforeTime': older ? _beforeTime : 0,
  };

  void accept(Map<String, dynamic> data, List<int> ids, {required bool older}) {
    final paged = data['hasMore'] is bool;
    if (!older) {
      final overlaps = _head != null && ids.contains(_head);
      _head = ids.isEmpty ? null : ids.last;
      // Refreshing the newest page must not rewind an existing pagination chain.
      if (overlaps &&
          paged &&
          _legacyLimit == 0 &&
          (_beforeId > 0 || !hasOlder)) {
        return;
      }
    }
    if (!paged) {
      // Old servers ignore the cursor and return the most recent N records.
      final requested = limit(older: older);
      if (!older && _legacyLimit > pageSize && ids.length >= pageSize) return;
      _legacyLimit = requested;
      _beforeId = _beforeTime = 0;
      hasOlder = ids.length >= requested && (!group || requested < 200);
      return;
    }
    _legacyLimit = 0;
    final id = JsonValueParser.intValue(data['beforeId']);
    final time = JsonValueParser.intValue(data['beforeTime']);
    hasOlder =
        data['hasMore'] == true &&
        ids.isNotEmpty &&
        id > 0 &&
        (!older ||
            _beforeId == 0 ||
            time < _beforeTime ||
            (time == _beforeTime && id < _beforeId));
    _beforeId = id;
    _beforeTime = time;
  }
}
