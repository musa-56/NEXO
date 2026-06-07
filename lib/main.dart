import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import 'config/theme.dart';
import 'models/chat_user.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/chat_provider.dart';
import 'screens/splash_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/group_chat_screen.dart';
import 'screens/pin_screen.dart';
import 'services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await NotificationService.onBackgroundMessage(message);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  final notificationService = NotificationService();
  notificationService.onNotificationTap = (chatId, senderId) {
    if (chatId != null && chatId.isNotEmpty && navigatorKey.currentContext != null) {
      final chatDoc = FirebaseFirestore.instance
          .collection('chats')
          .doc(chatId);
      chatDoc.get().then((doc) {
        if (doc.exists && navigatorKey.currentContext != null) {
          final data = doc.data()!;
          final participants = List<String>.from(data['participants'] ?? []);
          final currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
          final partnerId = participants.where((p) => p != currentUid).firstOrNull;
          if (partnerId != null && navigatorKey.currentContext != null) {
            FirebaseFirestore.instance
                .collection('users')
                .doc(partnerId)
                .get()
                .then((userDoc) {
              if (userDoc.exists && navigatorKey.currentContext != null) {
                final user = ChatUser.fromMap(userDoc.data()!, partnerId);
                Navigator.of(navigatorKey.currentContext!).push(
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(user: user),
                  ),
                );
              }
            });
          }
        }
      });
    }
  };

  await notificationService.initialize();

  final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
  if (initialMessage != null) {
    final chatId = initialMessage.data['chatId'];
    final senderId = initialMessage.data['senderId'];
    if (chatId != null && chatId.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: 800), () {
        notificationService.onNotificationTap?.call(chatId, senderId);
      });
    }
  }

  FirebaseMessaging.onMessageOpenedApp.listen((message) {
    final chatId = message.data['chatId'];
    final senderId = message.data['senderId'];
    if (chatId != null && chatId.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: 300), () {
        notificationService.onNotificationTap?.call(chatId, senderId);
      });
    }
  });

  runApp(const ChatApp());
}

class _AppLockGuard extends StatefulWidget {
  final Widget child;
  const _AppLockGuard({required this.child});
  @override
  State<_AppLockGuard> createState() => _AppLockGuardState();
}

class _AppLockGuardState extends State<_AppLockGuard> {
  bool _locked = false;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _checkPin();
  }

  Future<void> _checkPin() async {
    final prefs = await SharedPreferences.getInstance();
    final pin = prefs.getString('app_pin');
    if (mounted) {
      setState(() {
        _locked = pin != null && pin.isNotEmpty;
        _checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) return const SizedBox.shrink();
    return Stack(
      children: [
        widget.child,
        if (_locked)
          PinScreen(onUnlocked: () => setState(() => _locked = false)),
      ],
    );
  }
}

class ChatApp extends StatelessWidget {
  const ChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AuthProviderModel()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            navigatorKey: navigatorKey,
            title: 'Nexo',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeProvider.themeMode,
            builder: (context, child) => _AppLockGuard(child: child!),
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}
