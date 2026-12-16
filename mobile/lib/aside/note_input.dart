import 'package:flutter/material.dart';

class NoteInput extends StatelessWidget {
  const NoteInput({
    super.key,
    required this.controller,
    required this.enabled,
    required this.hasAudio,
    required this.onChanged,
    required this.record,
  });

  final TextEditingController controller;
  final bool enabled, hasAudio;
  final ValueChanged<String> onChanged;
  final VoidCallback record;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: controller,
        // Leave the keyboard closed when reviewing a finished recording.
        autofocus: !hasAudio,
        textCapitalization: TextCapitalization.sentences,
        onChanged: onChanged,
        enabled: enabled,
        minLines: 2,
        maxLines: 6,
        maxLength: hasAudio ? 500 : 100000,
        decoration: InputDecoration(
          hintText: hasAudio ? 'Optional summary' : 'Write a thought…',
          counterText: '',
        ),
      ),
      if (!hasAudio)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: enabled && controller.text.length <= 500 ? record : null,
            icon: const Icon(Icons.graphic_eq),
            label: const Text('Record audio'),
          ),
        ),
    ],
  );
}
