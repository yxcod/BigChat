import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_base/model/friendInfoModel.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_base/pages/chatDialog.dart';
import 'package:flutter_base/pages/groupPages/groupChatDialog.dart';
import 'package:flutter_base/shared/widgets/chat_image_bubble.dart';
import 'package:flutter_base/shared/widgets/fullscreen_image_viewer.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/photo_cache.dart';

void main() {
  for (final group in [false, true]) {
    testWidgets(
      '${group ? "group" : "private"} photo opens original only on tap',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final requests = installPhotoCache();
        final global = GlobalUtil();
        global.userName = 'viewer';
        global.token = 'test';
        addTearDown(global.resetSessionState);
        final message = Message(
          msgId: 1,
          content: 'old photo $group.jpg',
          isMe: false,
          senderId: 'sender',
          time: '12:00',
          isRead: true,
          conversationId: 'chat',
          messageType: MessageType.image,
        );
        final bubble = group
            ? GroupMessageBubble(
                message: message,
                currentUserAvatar: null,
                onReadStatusTap: () {},
                unreadCount: 0,
                groupMembers: const [],
                onDelete: () {},
                onQuote: () {},
                onMention: (_, _) {},
              )
            : MessageBubble(
                message: message,
                friendInfo: FriendInfoModel.formJSON({'userName': 'sender'}),
                currentUserAvatar: null,
                onDelete: () {},
                onQuote: () {},
              );
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: bubble)));
        await tester.pump();
        final tile = find.byType(ChatImageBubble);
        final provider =
            tester.widget<ChatImageBubble>(tile).imageProvider
                as CachedNetworkImageProvider;
        final original = global.getImageURL('sender', message.content);
        expect(Uri.parse(provider.url).queryParameters, {
          ...Uri.parse(original).queryParameters,
          'thumb': '1',
        });
        expect(find.byType(FullscreenImageViewer), findsNothing);
        expect(requests.urls, [provider.url]);
        await tester.tap(tile);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 210));
        final viewer = tester.widget<FullscreenImageViewer>(
          find.byType(FullscreenImageViewer),
        );
        expect(viewer.previewProvider, provider);
        expect(
          (viewer.imageProvider as CachedNetworkImageProvider).url,
          original,
        );
        expect(viewer.imageProvider, isNot(provider));
        expect(requests.urls, [provider.url, original]);
        Navigator.of(tester.element(find.byType(FullscreenImageViewer))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();
        await waitForPhoto(
          tester,
          () =>
              tester.widget<ChatImageBubble>(tile).imageProvider is ResizeImage,
        );
        expect(
          tester.widget<ChatImageBubble>(tile).imageProvider,
          isA<ResizeImage>(),
        );
        expect(requests.urls, [provider.url, original]);
      },
    );
  }
}
