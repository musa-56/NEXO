import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key});
  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  String _pin = '';
  String? _firstPin;
  String _label = 'Enter new PIN';
  bool _error = false;
  String _errorMsg = '';

  Future<void> _handleDigit(String digit) async {
    if (_pin.length >= 4) return;
    setState(() { _pin += digit; _error = false; });
    if (_pin.length == 4) {
      if (_firstPin == null) {
        _firstPin = _pin;
        setState(() { _pin = ''; _label = 'Confirm PIN'; });
      } else {
        if (_pin == _firstPin) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('app_pin', _pin);
          if (mounted) {
            Navigator.pop(context, true);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('PIN set successfully'), backgroundColor: Color(0xFF25D366)),
            );
          }
        } else {
          setState(() { _error = true; _errorMsg = 'PINs don\'t match'; _pin = ''; _firstPin = null; _label = 'Enter new PIN'; });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: const Text('Set App PIN')),
      body: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 48, color: Color(0xFF00A884)),
            const SizedBox(height: 24),
            Text(_label, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 24),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(4, (i) {
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 8),
                width: 16, height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < _pin.length ? const Color(0xFF00A884) : (isDark ? Colors.white24 : Colors.black26),
                ),
              );
            })),
            if (_error)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(_errorMsg, style: const TextStyle(color: Colors.red, fontSize: 14)),
              ),
            const SizedBox(height: 32),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(children: [
                for (var row = 0; row < 3; row++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      for (var col = 1; col <= 3; col++)
                        _buildDigit('${row * 3 + col}', isDark),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    const SizedBox(width: 72),
                    _buildDigit('0', isDark),
                    GestureDetector(
                      onTap: () => setState(() { if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1); }),
                      child: Container(
                        width: 72, height: 60,
                        alignment: Alignment.center,
                        child: const Icon(Icons.backspace_outlined, size: 24),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
            TextButton(
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('app_pin');
                if (mounted) Navigator.pop(context, true);
              },
              child: const Text('Remove PIN', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDigit(String digit, bool isDark) {
    return GestureDetector(
      onTap: () => _handleDigit(digit),
      child: Container(
        width: 72, height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isDark ? Colors.white10 : Colors.black12,
        ),
        child: Text(digit, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
      ),
    );
  }
}
