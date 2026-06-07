import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../services/chat_service.dart';
import '../widgets/glass_card.dart';
import 'login_screen.dart';
import 'pin_setup_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeProvider = context.watch<ThemeProvider>();
    final size = MediaQuery.of(context).size;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(size.width * 0.04),
        child: Column(
          children: [
            SizedBox(height: size.height * 0.02),
            GlassCard(
              width: double.infinity,
              child: Column(
                children: [
                  _settingItem(
                    context,
                    icon: Icons.dark_mode,
                    title: 'Dark Mode',
                    trailing: Switch.adaptive(
                      value: isDark,
                      onChanged: (_) => themeProvider.toggleTheme(),
                      activeTrackColor: const Color(0xFF00A884),
                    ),
                  ),
                  const Divider(height: 1),
                  _settingItem(
                    context,
                    icon: Icons.notifications,
                    title: 'Notifications',
                    trailing: Switch.adaptive(
                      value: true,
                      onChanged: (v) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                                v ? 'Notifications enabled' : 'Notifications disabled'),
                            duration: const Duration(seconds: 1),
                          ),
                        );
                      },
                      activeTrackColor: const Color(0xFF00A884),
                    ),
                  ),
                  const Divider(height: 1),
                  _settingItem(
                    context,
                    icon: Icons.delete_sweep,
                    title: 'Clear Chats',
                    onTap: () => _showClearChatsDialog(context),
                  ),
                  const Divider(height: 1),
                  _settingItem(
                    context,
                    icon: Icons.shield,
                    title: 'Privacy & Security',
                    onTap: () => _showPrivacyDialog(context),
                  ),
                  const Divider(height: 1),
                  _settingItem(
                    context,
                    icon: Icons.lock_outline,
                    title: 'App Lock',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PinSetupScreen()),
                    ),
                  ),
                  const Divider(height: 1),
                  _settingItem(
                    context,
                    icon: Icons.help,
                    title: 'Help & Support',
                    onTap: () => _showHelpDialog(context),
                  ),
                  const Divider(height: 1),
                  _settingItem(
                    context,
                    icon: Icons.info,
                    title: 'About',
                    onTap: () => _showAboutDialog(context),
                  ),
                ],
              ),
            ),
            SizedBox(height: size.height * 0.04),
            GlassCard(
              width: double.infinity,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () async {
                  await context.read<AuthProviderModel>().signOut();
                  if (context.mounted) {
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (route) => false,
                    );
                  }
                },
                child: Padding(
                  padding: EdgeInsets.all(size.width * 0.04),
                  child: Row(
                    children: [
                      Icon(Icons.logout, color: Colors.red[400]),
                      const SizedBox(width: 16),
                      Text(
                        'Sign Out',
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.red[400],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      Icon(Icons.chevron_right, color: Colors.red[400]),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: size.height * 0.02),
            Text(
              'Nexo v1.0.0',
              style: TextStyle(
                color: isDark ? Colors.white38 : Colors.black38,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showClearChatsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Chats'),
        content: const Text('This will delete all your chat conversations. This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ChatService().clearAllChats();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('All chats cleared'),
                    backgroundColor: Color(0xFF25D366),
                  ),
                );
              }
            },
            child: const Text('Clear', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _showPrivacyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Privacy & Security'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PrivacyRow(Icons.lock, 'End-to-end encrypted'),
            SizedBox(height: 8),
            _PrivacyRow(Icons.visibility_off, 'Last seen: Everyone'),
            SizedBox(height: 8),
            _PrivacyRow(Icons.image, 'Profile photo: Everyone'),
            SizedBox(height: 8),
            _PrivacyRow(Icons.check_circle, 'Read receipts: On'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Help & Support'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PrivacyRow(Icons.question_answer, 'FAQs'),
            SizedBox(height: 8),
            _PrivacyRow(Icons.mail, 'Contact support'),
            SizedBox(height: 8),
            _PrivacyRow(Icons.report, 'Report a problem'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('About Nexo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_rounded,
              size: 48,
              color: isDark ? const Color(0xFF00A884) : const Color(0xFF075E54),
            ),
            const SizedBox(height: 12),
            const Text('Nexo v1.0.0', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('A modern messaging app built with Flutter & Firebase'),
            const SizedBox(height: 12),
            Text('© 2026 Nexo', style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _settingItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(
              icon,
              color: isDark ? const Color(0xFF00A884) : const Color(0xFF075E54),
              size: 24,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
            if (trailing != null)
              trailing
            else
              Icon(
                Icons.chevron_right,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
          ],
        ),
      ),
    );
  }
}

class _PrivacyRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _PrivacyRow(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF25D366)),
        const SizedBox(width: 8),
        Text(text),
      ],
    );
  }
}
