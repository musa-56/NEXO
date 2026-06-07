import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:googleapis_auth/auth_io.dart';

class GetServerKey {
  Future<String> getServerKey() async {
    final scopes = [
      "https://www.googleapis.com/auth/userinfo.email",
      "https://www.googleapis.com/auth/firebase.database",
      "https://www.googleapis.com/auth/firebase.messaging",
    ];
    String jsonStr;
    try {
      jsonStr = await rootBundle.loadString('assets/service_account.json');
    } catch (_) {
      jsonStr = await File('assets/service_account.json').readAsString();
    }
    final client = await clientViaServiceAccount(
      ServiceAccountCredentials.fromJson(jsonDecode(jsonStr)),
      scopes,
    );
    final accessServerKey = client.credentials.accessToken.data;
    client.close();
    return accessServerKey;
  }
}
