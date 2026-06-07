import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PinScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const PinScreen({super.key, required this.onUnlocked});
  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String _pin = '';
  bool _error = false;

  Future<void> _verify() async {
    if (_pin.length < 4) return;
    final prefs = await SharedPreferences.getInstance();
    final savedPin = prefs.getString('app_pin');
    if (_pin == savedPin) {
      widget.onUnlocked();
    } else {
      setState(() { _pin = ''; _error = true; });
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _error = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF111B21) : Colors.white,
      body: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 48, color: Color(0xFF00A884)),
            const SizedBox(height: 24),
            const Text('App Lock', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 32),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(4, (i) {
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 8),
                width: 16, height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < _pin.length
                      ? const Color(0xFF00A884)
                      : (isDark ? Colors.white24 : Colors.black26),
                ),
              );
            })),
            if (_error)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text('Wrong PIN', style: TextStyle(color: Colors.red, fontSize: 14)),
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
          ],
        ),
      ),
    );
  }

  Widget _buildDigit(String digit, bool isDark) {
    return GestureDetector(
      onTap: () {
        if (_pin.length < 4) {
          setState(() { _pin += digit; _error = false; });
          if (_pin.length == 4) _verify();
        }
      },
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
