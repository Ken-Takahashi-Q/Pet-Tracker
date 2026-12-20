import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../data/remote/household_invite_service.dart';
import '../../domain/household_sharing.dart';

/// Asks for a name, then creates an extra home owned by the current user and
/// switches to it. Shows the limit message if the user cannot own another home.
Future<void> showCreateHomeDialog(BuildContext context, WidgetRef ref) async {
  final s = ref.read(stringsProvider);
  final messenger = ScaffoldMessenger.of(context);
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _CreateHomeDialog(s: s),
  );
  if (name == null) return;

  final result = await ref
      .read(householdShareControllerProvider.notifier)
      .createHome(name);
  if (!result.ok) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          s.householdInviteErrorMessage(
            result.error ?? HouseholdInviteError.notOwner,
          ),
        ),
      ),
    );
  }
}

class _CreateHomeDialog extends StatefulWidget {
  const _CreateHomeDialog({required this.s});

  final AppStrings s;

  @override
  State<_CreateHomeDialog> createState() => _CreateHomeDialogState();
}

class _CreateHomeDialogState extends State<_CreateHomeDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return AlertDialog(
      title: Text(s.createHome),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: s.homeNameLabel,
          hintText: s.homeNameHint,
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(s.createAction),
        ),
      ],
    );
  }
}
