// ============================================================
// FILE: lib/features/chats/model/community_report_model.dart
// PURPOSE: Unified model for Community user and content reports
// ============================================================

class ReportedItem {
  final String id;
  final String type; // 'message', 'user', 'community'
  final String? chatId;
  final String content;
  final String reporterId;
  final String reporterName;
  final String reportedId;
  String? reportedName;
  String? reportedContent;
  final String reason;
  final DateTime timestamp;
  DateTime? resolvedAt;
  String? resolvedBy;
  String? action;
  String status; // 'pending', 'resolved', 'dismissed'
  final String severity; // 'low', 'medium', 'high'

  ReportedItem({
    required this.id,
    required this.type,
    this.chatId,
    required this.content,
    required this.reporterId,
    required this.reporterName,
    required this.reportedId,
    this.reportedName,
    this.reportedContent,
    required this.reason,
    required this.timestamp,
    this.resolvedAt,
    this.resolvedBy,
    this.action,
    required this.status,
    required this.severity,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'type': type,
      'chat_id': chatId,
      'content': content,
      'reporter_id': reporterId,
      'reporter_name': reporterName,
      'reported_id': reportedId,
      'reported_name': reportedName,
      'reported_content': reportedContent,
      'reason': reason,
      'timestamp': timestamp.toIso8601String(),
      'resolved_at': resolvedAt?.toIso8601String(),
      'resolved_by': resolvedBy,
      'action': action,
      'status': status,
      'severity': severity,
    };
  }

  factory ReportedItem.fromMap(Map<String, dynamic> map) {
    return ReportedItem(
      id: map['id']?.toString() ?? '',
      type: map['type']?.toString() ?? 'message',
      chatId: map['chat_id']?.toString(),
      content: map['content']?.toString() ?? '',
      reporterId: map['reporter_id']?.toString() ?? '',
      reporterName: map['reporter_name']?.toString() ?? 'Community Member',
      reportedId: map['reported_id']?.toString() ?? '',
      reportedName: map['reported_name']?.toString() ?? 'User',
      reportedContent: map['reported_content']?.toString(),
      reason: map['reason']?.toString() ?? 'General Violation',
      timestamp: map['timestamp'] != null
          ? DateTime.tryParse(map['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
      resolvedAt: map['resolved_at'] != null
          ? DateTime.tryParse(map['resolved_at'].toString())
          : null,
      resolvedBy: map['resolved_by']?.toString(),
      action: map['action']?.toString(),
      status: map['status']?.toString() ?? 'pending',
      severity: map['severity']?.toString() ?? 'medium',
    );
  }
}
