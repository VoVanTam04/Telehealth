import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/appointment.dart';

class AttachmentList extends StatelessWidget {
  final List<AttachmentItem> items;
  const AttachmentList({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Đính kèm', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: items.map((e) => _AttachmentChip(item: e)).toList(),
        ),
      ],
    );
  }
}

class _AttachmentChip extends StatelessWidget {
  final AttachmentItem item;
  const _AttachmentChip({required this.item});

  bool get _isImage => (item.type ?? '').startsWith('image/');

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(_isImage ? Icons.image_outlined : Icons.attach_file),
      label: Text(item.name, overflow: TextOverflow.ellipsis),
      onPressed: () async {
        if (_isImage) {
          showDialog(
            context: context,
            builder: (_) => Dialog(
              child: InteractiveViewer(
                child: Image.network(item.url, fit: BoxFit.contain),
              ),
            ),
          );
        } else {
          await Clipboard.setData(ClipboardData(text: item.url));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Đã copy URL tệp vào clipboard')),
            );
          }
        }
      },
    );
  }
}
