import 'dart:convert';
import 'package:http/http.dart' as http;
import 'get_service_key.dart';

class FcmNotificationService {
  static final FcmNotificationService _instance = FcmNotificationService._();
  factory FcmNotificationService() => _instance;
  FcmNotificationService._();

  Future<void> sendNotification({
    required String token,
    required String title,
    required String body,
    String? chatId,
    String? senderId,
  }) async {
    try {
      final accessToken = await GetServerKey().getServerKey();

      final response = await http.post(
        Uri.parse('https://fcm.googleapis.com/v1/projects/chat2-84cc1/messages:send'),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'message': {
            'token': token,
            'notification': {
              'title': title,
              'body': body,
            },
            'data': {
              if (chatId != null) 'chatId': chatId,
              if (senderId != null) 'senderId': senderId,
              'type': 'new_message',
            },
            'android': {
              'priority': 'high',
              'notification': {
                'channelId': 'chatus_messages',
                'sound': 'default',
                'clickAction': 'FLUTTER_NOTIFICATION_CLICK',
              },
            },
            'apns': {
              'payload': {
                'aps': {
                  'sound': 'default',
                  'badge': 1,
                },
              },
            },
          },
        }),
      );

      if (response.statusCode != 200) {
        print('FCM send failed: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      print('FCM error: $e');
    }
  }
}
