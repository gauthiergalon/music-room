import 'package:flutter/material.dart';

import 'option_sheet.dart';

/// Saves the value of an edit sheet. Returns `true` to close the sheet, or
/// `false` to keep it open (the caller has already reported the error).
typedef SheetSave<T> = Future<bool> Function(T value);

/// A bottom sheet to change one text value (username, email...).
Future<void> showTextEditSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required String label,
  required IconData icon,
  required String initialValue,
  TextInputType keyboardType = TextInputType.text,
  String? Function(String value)? validator,
  required SheetSave<String> onSave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TextEditSheet(
      title: title,
      subtitle: subtitle,
      label: label,
      icon: icon,
      initialValue: initialValue,
      keyboardType: keyboardType,
      validator: validator,
      onSave: onSave,
    ),
  );
}

class _TextEditSheet extends StatefulWidget {
  const _TextEditSheet({
    required this.title,
    required this.subtitle,
    required this.label,
    required this.icon,
    required this.initialValue,
    required this.keyboardType,
    required this.validator,
    required this.onSave,
  });

  final String title;
  final String? subtitle;
  final String label;
  final IconData icon;
  final String initialValue;
  final TextInputType keyboardType;
  final String? Function(String value)? validator;
  final SheetSave<String> onSave;

  @override
  State<_TextEditSheet> createState() => _TextEditSheetState();
}

class _TextEditSheetState extends State<_TextEditSheet> {
  late final _controller = TextEditingController(text: widget.initialValue);
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _changed => _controller.text.trim() != widget.initialValue.trim();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_changed) {
      Navigator.pop(context);
      return;
    }

    setState(() => _isSaving = true);
    final saved = await widget.onSave(_controller.text.trim());
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetForm(
      formKey: _formKey,
      title: widget.title,
      subtitle: widget.subtitle,
      isSaving: _isSaving,
      onSave: _save,
      fields: [
        TextFormField(
          controller: _controller,
          autofocus: true,
          enabled: !_isSaving,
          keyboardType: widget.keyboardType,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _save(),
          decoration: sheetFieldDecoration(
            context,
            label: widget.label,
            icon: widget.icon,
          ),
          validator: (value) {
            final text = value?.trim() ?? '';
            if (text.isEmpty) return 'This field cannot be empty';
            return widget.validator?.call(text);
          },
        ),
      ],
    );
  }
}

/// The layout of the sheets that edit something: a title, the fields, and
/// a save button, above the keyboard.
class SheetForm extends StatelessWidget {
  const SheetForm({
    super.key,
    required this.formKey,
    required this.title,
    this.subtitle,
    required this.fields,
    required this.isSaving,
    required this.onSave,
  });

  final GlobalKey<FormState> formKey;
  final String title;
  final String? subtitle;
  final List<Widget> fields;
  final bool isSaving;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: formKey,
        child: SheetBody(
          title: title,
          subtitle: subtitle,
          children: [
            for (final field in fields) ...[field, const SizedBox(height: 12)],
            const SizedBox(height: 4),
            FilledButton(
              onPressed: isSaving ? null : onSave,
              child: isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
