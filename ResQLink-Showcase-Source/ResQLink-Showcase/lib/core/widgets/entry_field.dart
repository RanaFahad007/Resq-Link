import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class EntryField extends StatefulWidget {
  const EntryField({
    required this.label,
    required this.controller,
    this.password = false,
    this.icon,
    this.hint,
    this.keyboard = TextInputType.text,
    this.autofill,
    this.optional = false,
    this.check,
    this.maxLength,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final bool password;
  final IconData? icon;
  final String? hint;
  final TextInputType keyboard;
  final Iterable<String>? autofill;
  final bool optional;

  /// Returns what is wrong with the value, or null.
  final String? Function(String value)? check;
  final int? maxLength;

  @override
  State<EntryField> createState() => _EntryFieldState();
}

class _EntryFieldState extends State<EntryField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: widget.controller,
      obscureText: widget.password && !_visible,
      enableSuggestions: !widget.password,
      autocorrect: false,
      keyboardType: widget.keyboard,
      autofillHints: widget.autofill,
      maxLength: widget.maxLength,
      validator: (raw) {
        final value = raw?.trim() ?? '';
        if (value.isEmpty) {
          return widget.optional ? null : 'Enter ${widget.label.toLowerCase()}.';
        }
        return widget.check?.call(value);
      },
      decoration: InputDecoration(
        labelText: widget.optional ? '${widget.label} (optional)' : widget.label,
        helperText: widget.hint,
        helperMaxLines: 3,
        errorMaxLines: 3,
        counterText: '',
        prefixIcon: widget.icon == null ? null : Icon(widget.icon, color: AppColors.muted),
        suffixIcon: widget.password
            ? IconButton(
                tooltip: _visible ? 'Hide password' : 'Show password',
                icon: Icon(_visible ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _visible = !_visible),
              )
            : null,
      ),
    ),
  );
}

String? checkPhone(String v) =>
    RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(v) ? null : 'Use international format, for example +923001234567.';
String? checkEmail(String v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch(v) ? null : 'Enter a valid email address.';
String? checkPassword(String v) => v.length < 8 ? 'Use at least 8 characters.' : null;
String? checkCode(String v) => RegExp(r'^\d{6}$').hasMatch(v) ? null : 'Enter the 6-digit code.';
