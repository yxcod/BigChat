import '../model/groupMessageModel.dart';
import '../model/groupConversationModel.dart';
import '../utils/http.dart';
import 'package:flutter/foundation.dart';

// 获取群聊记录
Future<GroupMessageModel> getGroupChatRecord(int groupId, int limit) async {
  try {
    final httpUtil = HttpUtil();
    final response = await httpUtil.post(
      '/api/group/groupChatRecord',
      data: {'groupId': groupId, 'limit': limit},
    );

    if (response.statusCode == 200) {
      if (response.data['code'] == 100) {
        return GroupMessageModel.fromJson(response.data);
      } else {
        throw Exception('获取群聊记录失败: ${response.data['code']}');
      }
    } else {
      throw Exception('获取群聊记录失败: ${response.statusCode}');
    }
  } catch (e) {
    debugPrint('获取群聊记录失败: $e');
    rethrow;
  }
}

// 获取群聊会话列表
Future<List<GroupConversationModel>> getGroupConversations(
  String userName,
) async {
  try {
    final httpUtil = HttpUtil();
    final response = await httpUtil.post(
      '/api/group/groupConversation',
      data: {'userName': userName},
    );

    if (response.statusCode == 200) {
      return parseGroupConversations(response.data as Map<String, dynamic>);
    } else {
      throw Exception('获取群聊会话失败: ${response.statusCode}');
    }
  } catch (e) {
    debugPrint('获取群聊会话失败: $e');
    rethrow;
  }
}

// 旧版服务在用户还没有群会话时只返回 {"code":101}。
List<GroupConversationModel> parseGroupConversations(
  Map<String, dynamic> data,
) {
  if (data['code'] == 101 && data.length == 1) return const [];
  if (data['code'] != 100) {
    throw Exception('获取群聊会话失败: ${data['code']}');
  }
  final rows = data['conversations'];
  if (rows is! List) throw const FormatException('群聊会话列表格式错误');
  return rows
      .map(
        (row) => GroupConversationModel.fromJson(row as Map<String, dynamic>),
      )
      .toList();
}
