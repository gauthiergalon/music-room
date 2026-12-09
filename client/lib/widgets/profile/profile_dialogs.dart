import 'package:flutter/material.dart';

import '../edit_sheet.dart';
import '../option_sheet.dart';

/// Saves what the dialog collected. Returns `true` to close the dialog, or
/// `false` to keep it open (the caller has already reported the error).
typedef DialogSave<T> = Future<bool> Function(T value);

Future<void> showPasswordSheet(
  BuildContext context, {
  required DialogSave<({String current, String next})> onSave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PasswordSheet(onSave: onSave),
  );
}

Future<void> showFavoriteGenresSheet(
  BuildContext context, {
  required List<String> current,
  required DialogSave<List<String>> onSave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _FavoriteGenresSheet(current: current, onSave: onSave),
  );
}

/// Returns the chosen privacy level, or `null` when dismissed.
Future<String?> showPrivacySheet(BuildContext context, String current) {
  return showOptionSheet<String>(
    context,
    title: 'Profile privacy',
    subtitle: 'Who can see your music tastes.',
    selected: current,
    options: const [
      SheetOption(
        value: 'Public',
        icon: Icons.public,
        label: 'Public',
        description: 'Everyone can see them',
      ),
      SheetOption(
        value: 'Friends',
        icon: Icons.group_outlined,
        label: 'Friends',
        description: 'Only your friends can see them',
      ),
      SheetOption(
        value: 'Private',
        icon: Icons.lock_outline,
        label: 'Private',
        description: 'Only you can see them',
      ),
    ],
  );
}

Widget _saveButtonChild(bool isSaving) {
  return isSaving
      ? const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
      : const Text('Save');
}

/// The server accepts 8 to 128 characters.
const _minPasswordLength = 8;
const _maxPasswordLength = 128;

class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet({required this.onSave});

  final DialogSave<({String current, String next})> onSave;

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isSaving = false;
  bool _visible = false;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final saved = await widget.onSave((
      current: _currentController.text,
      next: _newController.text,
    ));
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() => _isSaving = false);
    }
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String? Function(String value) validator,
    bool last = false,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: !_visible,
      enabled: !_isSaving,
      autofillHints: const [AutofillHints.password],
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      onFieldSubmitted: last ? (_) => _save() : null,
      decoration: sheetFieldDecoration(
        context,
        label: label,
        icon: icon,
        suffix: IconButton(
          tooltip: _visible ? 'Hide passwords' : 'Show passwords',
          icon: Icon(
            _visible
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
          onPressed: () => setState(() => _visible = !_visible),
        ),
      ),
      validator: (value) => validator(value ?? ''),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SheetForm(
      formKey: _formKey,
      title: 'Change password',
      subtitle: 'Every other device will be logged out.',
      isSaving: _isSaving,
      onSave: _save,
      fields: [
        _field(
          controller: _currentController,
          label: 'Current password',
          icon: Icons.lock_outline,
          validator: (value) =>
              value.isEmpty ? 'Enter your current password' : null,
        ),
        _field(
          controller: _newController,
          label: 'New password',
          icon: Icons.password,
          validator: (value) {
            if (value.length < _minPasswordLength) {
              return 'At least $_minPasswordLength characters';
            }
            if (value.length > _maxPasswordLength) {
              return 'At most $_maxPasswordLength characters';
            }
            if (value == _currentController.text) {
              return 'Must differ from the current password';
            }
            return null;
          },
        ),
        _field(
          controller: _confirmController,
          label: 'Confirm new password',
          icon: Icons.password,
          last: true,
          validator: (value) =>
              value != _newController.text ? 'Passwords do not match' : null,
        ),
      ],
    );
  }
}

/// Genres offered as chips; others can be typed in.
const _suggestedGenres = [
  'Pop',
  'Rock',
  'Hip-hop',
  'Rap',
  'R&B',
  'Electronic',
  'House',
  'Techno',
  'Jazz',
  'Classical',
  'Lo-fi',
  'Indie',
  'Metal',
  'Reggae',
  'Soul',
  'Funk',
  'Folk',
  'Latin',
  'Blues',
  'Ambient',
];

/// The server keeps at most 20 genres of 32 characters.
const _maxGenres = 20;
const _maxGenreLength = 32;

class _FavoriteGenresSheet extends StatefulWidget {
  const _FavoriteGenresSheet({required this.current, required this.onSave});

  final List<String> current;
  final DialogSave<List<String>> onSave;

  @override
  State<_FavoriteGenresSheet> createState() => _FavoriteGenresSheetState();
}

class _FavoriteGenresSheetState extends State<_FavoriteGenresSheet> {
  final _customController = TextEditingController();

  /// Every chip shown: the suggestions, then the user's own genres.
  late final List<String> _genres = [
    ..._suggestedGenres,
    for (final genre in widget.current)
      if (!_contains(_suggestedGenres, genre)) genre,
  ];
  late final List<String> _selected = [
    for (final genre in widget.current)
      _genres.firstWhere(
        (known) => known.toLowerCase() == genre.toLowerCase(),
        orElse: () => genre,
      ),
  ];
  bool _isSaving = false;

  static bool _contains(List<String> genres, String genre) =>
      genres.any((known) => known.toLowerCase() == genre.toLowerCase());

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  bool get _isFull => _selected.length >= _maxGenres;

  void _toggle(String genre, bool selected) {
    setState(() {
      if (selected && !_isFull) {
        _selected.add(genre);
      } else {
        _selected.remove(genre);
      }
    });
  }

  void _addCustom() {
    final genre = _customController.text.trim();
    if (genre.isEmpty || _isFull) return;
    setState(() {
      if (!_contains(_genres, genre)) _genres.add(genre);
      final known = _genres.firstWhere(
        (other) => other.toLowerCase() == genre.toLowerCase(),
      );
      if (!_selected.contains(known)) _selected.add(known);
      _customController.clear();
    });
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    final saved = await widget.onSave(List.of(_selected));
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      // Stays above the keyboard while a genre is typed.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetBody(
        title: 'Music tastes',
        subtitle: 'Pick the genres you like (${_selected.length}/$_maxGenres).',
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final genre in _genres)
                FilterChip(
                  label: Text(genre),
                  selected: _selected.contains(genre),
                  onSelected: _isSaving
                      ? null
                      : (selected) => _toggle(genre, selected),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _customController,
            enabled: !_isSaving && !_isFull,
            maxLength: _maxGenreLength,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addCustom(),
            decoration: InputDecoration(
              hintText: _isFull ? 'Maximum reached' : 'Add another genre',
              prefixIcon: const Icon(Icons.add),
              filled: true,
              fillColor: theme.colorScheme.surfaceContainerHighest,
              counterText: '',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                tooltip: 'Add',
                icon: const Icon(Icons.check),
                onPressed: _isSaving || _isFull ? null : _addCustom,
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _isSaving ? null : _save,
            child: _saveButtonChild(_isSaving),
          ),
        ],
      ),
    );
  }
}
