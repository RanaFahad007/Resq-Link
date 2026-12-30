import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

class EntryField extends StatefulWidget {
  final String label;
  final String initial;
  final bool password;
  final ValueChanged<String> onChanged;
  final IconData? icon;

  const EntryField({
    required this.label,
    required this.initial,
    required this.password,
    required this.onChanged,
    this.icon,
    super.key,
  });

  @override
  State<EntryField> createState() => _EntryFieldState();
}

class _EntryFieldState extends State<EntryField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: widget.initial,
    obscureText: widget.password && !_visible,
    enableSuggestions: !widget.password,
    autocorrect: false,
    onChanged: widget.onChanged,
    keyboardType: widget.label == 'Phone number'
        ? TextInputType.phone
        : TextInputType.text,
    decoration: InputDecoration(
      labelText: widget.label,
      prefixIcon: widget.icon == null
          ? null
          : Icon(widget.icon, color: AppColors.muted),
      suffixIcon: widget.password
          ? IconButton(
              tooltip: _visible ? 'Hide password' : 'Show password',
              icon: Icon(
                _visible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () => setState(() => _visible = !_visible),
            )
          : null,
    ),
  );
}
