import 'package:flutter/material.dart';

/// Asks for a reason and returns it (or null if cancelled).
Future<String?> askReportReason(BuildContext context, {required String title}) {
  final controller = TextEditingController();
  const quick = ['Spam', 'Harassment', 'Inappropriate content', 'Scam'];
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final q in quick)
                ActionChip(label: Text(q), onPressed: () => controller.text = q),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(hintText: 'What is wrong?'),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        TextButton(
          onPressed: () {
            final t = controller.text.trim();
            if (t.length >= 3) Navigator.pop(c, t);
          },
          child: const Text('Report'),
        ),
      ],
    ),
  );
}
