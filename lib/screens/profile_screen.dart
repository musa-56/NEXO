import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../widgets/custom_textfield.dart';
import '../widgets/loading_button.dart';
import '../widgets/glass_card.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nameController = TextEditingController();
  final _statusController = TextEditingController();
  File? _selectedImage;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProviderModel>().user;
    if (user != null) {
      _nameController.text = user.name;
      _statusController.text = user.status;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _statusController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final chatProvider = context.read<ChatProvider>();
    final authService = AuthService();
    String? photoURL;

    if (_selectedImage != null) {
      photoURL = await chatProvider.uploadProfileImage(_selectedImage!);
    }

    await chatProvider.updateProfile(
      name: _nameController.text.trim(),
      photoURL: photoURL,
      status: _statusController.text.trim(),
    );

    final firebaseUser = authService.currentUser;
    if (firebaseUser != null) {
      final user = await authService.getOrCreateUser(firebaseUser);
      if (user != null && mounted) {
        context.read<AuthProviderModel>().setUser(user);
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated successfully'),
          backgroundColor: Color(0xFF25D366),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = context.watch<AuthProviderModel>();
    final chatProvider = context.watch<ChatProvider>();
    final user = auth.user;
    final size = MediaQuery.of(context).size;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(size.width * 0.05),
        child: Column(
          children: [
            SizedBox(height: size.height * 0.02),
            Stack(
              children: [
                CircleAvatar(
                  radius: size.width * 0.15,
                  backgroundColor: isDark
                      ? const Color(0xFF2A3942)
                      : const Color(0xFF075E54),
                  backgroundImage: user?.photoURL.isNotEmpty == true
                      ? ChatService.imageProvider(user!.photoURL)
                      : null,
                  child: user?.photoURL.isEmpty ?? true
                      ? Icon(
                          Icons.person,
                          size: size.width * 0.12,
                          color: Colors.white,
                        )
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: InkWell(
                    onTap: () async {
                      final picker = ImagePicker();
                      final picked = await picker.pickImage(
                          source: ImageSource.gallery);
                      if (picked != null) {
                        setState(() {
                          _selectedImage = File(picked.path);
                        });
                      }
                    },
                    borderRadius: BorderRadius.circular(50),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF00A884)
                            : const Color(0xFF075E54),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.camera_alt,
                        size: size.width * 0.04,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: size.height * 0.04),
            GlassCard(
              width: double.infinity,
              padding: EdgeInsets.all(size.width * 0.05),
              child: Column(
                children: [
                  CustomTextField(
                    controller: _nameController,
                    hintText: 'Your Name',
                    prefixIcon: Icons.person,
                  ),
                  SizedBox(height: size.height * 0.02),
                  CustomTextField(
                    controller: _statusController,
                    hintText: 'Your Status',
                    prefixIcon: Icons.info,
                  ),
                  SizedBox(height: size.height * 0.02),
                  GlassCard(
                    width: double.infinity,
                    padding: EdgeInsets.all(size.width * 0.04),
                    hasBorder: false,
                    child: Row(
                      children: [
                        Icon(
                          Icons.phone,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          user?.phoneNumber ?? 'No phone',
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: size.height * 0.02),
                  GlassCard(
                    width: double.infinity,
                    padding: EdgeInsets.all(size.width * 0.04),
                    hasBorder: false,
                    child: Row(
                      children: [
                        Icon(
                          Icons.email,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          user?.email ?? 'No email',
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: size.height * 0.03),
                  LoadingButton(
                    text: 'Save Changes',
                    isLoading: chatProvider.isLoading,
                    onPressed: _saveProfile,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
