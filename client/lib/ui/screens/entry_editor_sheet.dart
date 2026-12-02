import 'package:material_ui/material_ui.dart';

import '../../data/models/vault_entry.dart';
import '../../state/settings_controller.dart';
import '../../state/vault_controller.dart';
import '../widgets/strength_meter.dart';

class EntryEditorSheet extends StatefulWidget {
  final VaultController controller;
  final SettingsController settings;
  final DecryptedVaultEntry? existing;

  const EntryEditorSheet({
    super.key,
    required this.controller,
    required this.settings,
    this.existing,
  });

  @override
  State<EntryEditorSheet> createState() => _EntryEditorSheetState();
}

class _EntryEditorSheetState extends State<EntryEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _passwordCtrl;
  late final TextEditingController _notesCtrl;
  bool _obscure = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _urlCtrl = TextEditingController(text: e?.url ?? '');
    _usernameCtrl = TextEditingController(text: e?.username ?? '');
    _passwordCtrl = TextEditingController(text: e?.password ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      if (widget.existing == null) {
        await widget.controller.addEntry(
          name: _nameCtrl.text,
          url: _urlCtrl.text,
          username: _usernameCtrl.text,
          password: _passwordCtrl.text,
          notes: _notesCtrl.text,
        );
      } else {
        await widget.controller.updateEntry(
          existing: widget.existing!,
          name: _nameCtrl.text,
          url: _urlCtrl.text,
          username: _usernameCtrl.text,
          password: _passwordCtrl.text,
          notes: _notesCtrl.text,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final s = widget.settings.strings();

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEdit ? s.editEntryTitle : s.addEntryTitle,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: s.entryNameLabel,
                  hintText: s.entryNameHint,
                  border: const OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? s.entryNameRequired : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _urlCtrl,
                keyboardType: TextInputType.url,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: s.entryUrlLabel,
                  hintText: 'https://github.com',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _usernameCtrl,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: s.entryUsernameLabel,
                  border: const OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? s.entryUsernameRequired : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _passwordCtrl,
                obscureText: _obscure,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: s.entryPasswordLabel,
                  border: const OutlineInputBorder(),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: s.generatePasswordTooltip,
                        icon: const Icon(Icons.casino_outlined),
                        onPressed: () {
                          final gen = widget.controller.generatePassword(
                            length: widget.settings.generatedPasswordLength,
                            includeSymbols:
                                widget.settings.generatorIncludeSymbols,
                            excludeAmbiguous:
                                widget.settings.generatorExcludeAmbiguous,
                          );
                          setState(() {
                            _passwordCtrl.text = gen;
                            _obscure = false;
                          });
                        },
                      ),
                      IconButton(
                        tooltip: _obscure
                            ? s.showPasswordTooltip(
                                widget.settings.passwordAutoHideSeconds)
                            : s.hidePasswordTooltip,
                        icon: Icon(_obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ],
                  ),
                ),
                validator: (v) =>
                    (v ?? '').isEmpty ? s.entryPasswordRequired : null,
              ),
              const SizedBox(height: 8),
              PasswordStrengthMeter(
                password: _passwordCtrl.text,
                strings: s,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: s.entryNotesLabel,
                  hintText: s.entryNotesHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed:
                        _saving ? null : () => Navigator.of(context).pop(),
                    child: Text(s.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(_saving ? s.savingEncrypted : s.saveEncrypted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
