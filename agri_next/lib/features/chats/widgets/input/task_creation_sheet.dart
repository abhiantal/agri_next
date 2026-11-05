// lib/features/chats/widgets/input/task_creation_sheet.dart
import 'package:flutter/material.dart';

class TaskCreationSheet extends StatelessWidget {
  final String chatId;
  const TaskCreationSheet({super.key, required this.chatId, dynamic editMessage});

  static Future<void> show(BuildContext context, {required String chatId}) async {
    // Task creation removed per AgriNext architecture
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
