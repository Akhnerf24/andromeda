import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/castelube_logo.dart';

/// Layar kunci PIN sederhana sebelum masuk ke menu utama aplikasi.
class PinLockScreen extends StatefulWidget {
  const PinLockScreen({
    super.key,
    required this.onUnlocked,
    this.correctPin = defaultPin,
  });

  static const String defaultPin = '1914';

  final VoidCallback onUnlocked;
  final String correctPin;

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  static const Color _navy = Color(0xFF0A1D42);
  static const Color _dark = Color(0xFF1E242B);
  static const Color _accent = Color(0xFFB71C1C);

  final FocusNode _focusNode = FocusNode();
  String _entered = '';
  String? _errorText;

  int get _pinLength => widget.correctPin.length;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _appendDigit(String digit) {
    if (_entered.length >= _pinLength) return;
    final next = '$_entered$digit';
    if (next.length == _pinLength) {
      if (next == widget.correctPin) {
        setState(() {
          _entered = next;
          _errorText = null;
        });
        widget.onUnlocked();
      } else {
        setState(() {
          _entered = '';
          _errorText = 'PIN salah. Silakan coba lagi.';
        });
      }
      return;
    }

    setState(() {
      _entered = next;
      _errorText = null;
    });
  }

  void _backspace() {
    if (_entered.isEmpty) return;
    setState(() {
      _entered = _entered.substring(0, _entered.length - 1);
      _errorText = null;
    });
  }

  void _clear() {
    if (_entered.isEmpty && _errorText == null) return;
    setState(() {
      _entered = '';
      _errorText = null;
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete || key == LogicalKeyboardKey.escape) {
      _clear();
      return KeyEventResult.handled;
    }
    final char = event.character;
    if (char != null && char.length == 1 && RegExp(r'^[0-9]$').hasMatch(char)) {
      _appendDigit(char);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_navy, _dark],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.28),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CastelubeLogo(height: 52),
                        const SizedBox(height: 16),
                        const Text(
                          'andromeda',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: Color(0xFF111827),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Masukkan $_pinLength digit PIN untuk masuk',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < _pinLength; i++) ...[
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: i < _entered.length
                                      ? _accent
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: _errorText != null
                                        ? _accent
                                        : (i < _entered.length
                                            ? _accent
                                            : Colors.grey.shade400),
                                    width: 2,
                                  ),
                                ),
                              ),
                              if (i < _pinLength - 1) const SizedBox(width: 16),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 20,
                          child: _errorText != null
                              ? Text(
                                  _errorText!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: _accent,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(height: 12),
                        _buildKeypadRow(['1', '2', '3']),
                        const SizedBox(height: 12),
                        _buildKeypadRow(['4', '5', '6']),
                        const SizedBox(height: 12),
                        _buildKeypadRow(['7', '8', '9']),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _actionKey(
                              key: const Key('pin_key_clear'),
                              tooltip: 'Hapus semua',
                              onTap: _clear,
                              child: Text(
                                'C',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ),
                            _digitKey('0'),
                            _actionKey(
                              key: const Key('pin_key_backspace'),
                              tooltip: 'Hapus 1 digit',
                              onTap: _backspace,
                              child: Icon(
                                Icons.backspace_outlined,
                                size: 22,
                                color: Colors.grey.shade800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [for (final d in digits) _digitKey(d)],
    );
  }

  Widget _digitKey(String digit) {
    return SizedBox(
      width: 68,
      height: 58,
      child: Material(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: Key('pin_key_$digit'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => _appendDigit(digit),
          child: Center(
            child: Text(
              digit,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Color(0xFF111827),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionKey({
    Key? key,
    required String tooltip,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 68,
        height: 58,
        child: Material(
          color: const Color(0xFFE5E7EB).withOpacity(0.55),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
