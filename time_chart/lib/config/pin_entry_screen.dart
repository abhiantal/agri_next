import 'package:flutter/material.dart';
import '../core/utils/security_service.dart';

class PinEntryScreen extends StatefulWidget {
  final String title;
  final String message;
  final bool isSettingPin;
  final String? moduleKey;
  final VoidCallback? onSuccess;
  final int pinLength;

  const PinEntryScreen({
    super.key,
    required this.title,
    required this.message,
    this.isSettingPin = false,
    this.moduleKey,
    this.onSuccess,
    this.pinLength = 6,
  });

  @override
  State<PinEntryScreen> createState() => _PinEntryScreenState();
}

class _PinEntryScreenState extends State<PinEntryScreen> {
  String _enteredPin = '';
  String _confirmPin = '';
  bool _isConfirming = false;
  bool _hasError = false;
  bool _canUseBiometrics = false;
  bool _isProcessing = false;

  int get _pinLength => widget.pinLength;

  @override
  void initState() {
    super.initState();
    _checkBiometricAvailability();
  }

  Future<void> _checkBiometricAvailability() async {
    if (widget.isSettingPin) return;

    final isEnabled = await SecurityService().isBiometricEnabled();
    final canCheck = await SecurityService().canCheckBiometrics();

    if (mounted) {
      setState(() {
        _canUseBiometrics = isEnabled && canCheck;
      });

      if (_canUseBiometrics) {
        // Automatically prompt fingerprint after screen mounts
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_isProcessing) {
            _authenticateWithFingerprint();
          }
        });
      }
    }
  }

  Future<void> _authenticateWithFingerprint() async {
    if (_isProcessing) return;
    _isProcessing = true;
    try {
      final success = await SecurityService().authenticateWithBiometrics(
        reason: 'Scan fingerprint to unlock ${widget.title}',
      );

      if (success && mounted) {
        if (widget.moduleKey != null) {
          SecurityService().unlockModule(widget.moduleKey!);
        } else {
          SecurityService().unlockSession();
        }

        if (widget.onSuccess != null) {
          widget.onSuccess!();
        } else if (Navigator.canPop(context)) {
          Navigator.pop(context, true);
        }
      }
    } finally {
      _isProcessing = false;
    }
  }

  void _onKeyPressed(String value) {
    if (_isProcessing) return;

    if (_hasError) {
      setState(() => _hasError = false);
    }

    if (_enteredPin.length < _pinLength) {
      setState(() {
        _enteredPin += value;
      });

      if (_enteredPin.length == _pinLength) {
        _processPin();
      }
    }
  }

  void _onDeletePressed() {
    if (_isProcessing) return;

    if (_hasError) {
      setState(() => _hasError = false);
    }

    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
      });
    }
  }

  Future<void> _processPin() async {
    if (_isProcessing) return;
    _isProcessing = true;
    try {
      // Adding a tiny delay so the user sees the last dot filled
      await Future.delayed(const Duration(milliseconds: 150));

      if (!mounted) return;

      if (widget.isSettingPin) {
        if (!_isConfirming) {
          // Switch to confirm mode
          setState(() {
            _isConfirming = true;
            _confirmPin = _enteredPin;
            _enteredPin = '';
          });
        } else {
          // Confirming the new PIN
          if (_enteredPin == _confirmPin) {
            if (widget.moduleKey != null && widget.moduleKey!.isNotEmpty) {
              await SecurityService().setModulePin(
                widget.moduleKey!,
                _enteredPin,
              );
            } else {
              await SecurityService().setPin(_enteredPin);
            }
            if (mounted) {
              if (widget.onSuccess != null) {
                widget.onSuccess!();
              } else if (Navigator.canPop(context)) {
                Navigator.pop(context, true);
              }
            }
          } else {
            // Mismatch
            _showErrorAndReset();
          }
        }
      } else {
        // Verifying existing PIN (checks module PIN if moduleKey is supplied, otherwise master PIN)
        final isValid = await SecurityService().validatePinRaw(
          _enteredPin,
          moduleKey: widget.moduleKey,
        );
        if (isValid) {
          if (mounted) {
            if (widget.moduleKey != null) {
              SecurityService().unlockModule(widget.moduleKey!);
            }
            if (widget.onSuccess != null) {
              widget.onSuccess!();
            } else if (Navigator.canPop(context)) {
              Navigator.pop(context, true);
            }
          }
        } else {
          _showErrorAndReset();
        }
      }
    } finally {
      _isProcessing = false;
    }
  }

  void _showErrorAndReset() {
    setState(() {
      _hasError = true;
      _enteredPin = '';
      if (widget.isSettingPin && _isConfirming) {
        // Reset confirmation entirely
        _isConfirming = false;
        _confirmPin = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    String displayTitle = widget.title;
    String displayMessage = widget.message;

    if (widget.isSettingPin) {
      displayTitle = _isConfirming ? 'Confirm PIN' : 'Set New PIN';
      displayMessage = _isConfirming
          ? 'Re-enter your $_pinLength-digit PIN'
          : 'Enter a $_pinLength-digit PIN';
    }

    if (_hasError) {
      displayMessage = widget.isSettingPin
          ? 'PINs do not match. Try again.'
          : 'Incorrect PIN. Try again.';
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: widget.isSettingPin || Navigator.canPop(context)
            ? IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Close',
                onPressed: () {
                  if (Navigator.canPop(context)) {
                    Navigator.pop(context, false);
                  }
                },
              )
            : null, // If it's the app lock screen and can't go back, hide close button
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      const Spacer(flex: 1),
                      Icon(
                        _hasError ? Icons.lock_outline : Icons.lock,
                        size: 64,
                        color: _hasError
                            ? colorScheme.error
                            : colorScheme.primary,
                      ),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          displayTitle,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: _hasError
                                ? colorScheme.error
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          displayMessage,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: _hasError
                                ? colorScheme.error
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 48),
                      _buildPinDots(colorScheme),
                      const Spacer(flex: 2),
                      _buildKeypad(colorScheme),
                      const Spacer(flex: 1),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPinDots(ColorScheme colorScheme) {
    final double dotMargin = _pinLength > 4 ? 8.0 : 12.0;
    final double dotSize = _pinLength > 4 ? 16.0 : 20.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_pinLength, (index) {
        final isFilled = index < _enteredPin.length;
        return Container(
          margin: EdgeInsets.symmetric(horizontal: dotMargin),
          width: dotSize,
          height: dotSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isFilled
                ? (_hasError ? colorScheme.error : colorScheme.primary)
                : Colors.transparent,
            border: Border.all(
              color: _hasError
                  ? colorScheme.error
                  : (isFilled ? colorScheme.primary : colorScheme.outline),
              width: 2,
            ),
          ),
        );
      }),
    );
  }

  Widget _buildKeypad(ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildKeypadButton('1', colorScheme),
                const SizedBox(width: 20),
                _buildKeypadButton('2', colorScheme),
                const SizedBox(width: 20),
                _buildKeypadButton('3', colorScheme),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildKeypadButton('4', colorScheme),
                const SizedBox(width: 20),
                _buildKeypadButton('5', colorScheme),
                const SizedBox(width: 20),
                _buildKeypadButton('6', colorScheme),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildKeypadButton('7', colorScheme),
                const SizedBox(width: 20),
                _buildKeypadButton('8', colorScheme),
                const SizedBox(width: 20),
                _buildKeypadButton('9', colorScheme),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _canUseBiometrics
                    ? InkWell(
                        onTap: _authenticateWithFingerprint,
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 72,
                          height: 72,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colorScheme.primaryContainer.withValues(
                              alpha: 0.4,
                            ),
                          ),
                          child: Icon(
                            Icons.fingerprint_rounded,
                            size: 36,
                            color: colorScheme.primary,
                          ),
                        ),
                      )
                    : const SizedBox(width: 72, height: 72),
                const SizedBox(width: 20),
                _buildKeypadButton('0', colorScheme),
                const SizedBox(width: 20),
                _buildDeleteButton(colorScheme),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeypadButton(String value, ColorScheme colorScheme) {
    return InkWell(
      onTap: () => _onKeyPressed(value),
      customBorder: const CircleBorder(),
      child: Container(
        width: 72,
        height: 72,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        ),
        child: Text(
          value,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildDeleteButton(ColorScheme colorScheme) {
    return InkWell(
      onTap: _onDeletePressed,
      customBorder: const CircleBorder(),
      child: Container(
        width: 72,
        height: 72,
        alignment: Alignment.center,
        child: Icon(
          Icons.backspace_outlined,
          size: 28,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
