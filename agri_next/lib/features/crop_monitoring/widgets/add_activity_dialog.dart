import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/crop_monitoring_provider.dart';
import '../utils/crop_monitoring_constants.dart';

class AddActivityDialog extends StatefulWidget {
  final String cropId;

  const AddActivityDialog({super.key, required this.cropId});

  static Future<void> show(BuildContext context, {required String cropId}) {
    return showDialog(
      context: context,
      builder: (ctx) => AddActivityDialog(cropId: cropId),
    );
  }

  @override
  State<AddActivityDialog> createState() => _AddActivityDialogState();
}

class _AddActivityDialogState extends State<AddActivityDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _costCtrl = TextEditingController();

  String _selectedActivity = 'irrigation';
  DateTime _activityDate = DateTime.now();

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _costCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.read<CropMonitoringProvider>();

    return AlertDialog(
      backgroundColor:
          isDark ? CropMonitoringConstants.cardDark : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: CropMonitoringConstants.neonEmerald.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.add_task_rounded,
              color: CropMonitoringConstants.neonEmerald,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Log Field Activity',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Activity Type Selector
              const Text(
                'Activity Type *',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _selectedActivity,
                items: CropMonitoringConstants.activityTypes.map((act) {
                  return DropdownMenuItem(
                    value: act,
                    child: Row(
                      children: [
                        Icon(
                          CropMonitoringConstants.getActivityIcon(act),
                          size: 16,
                          color: CropMonitoringConstants.getActivityColor(act),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          CropMonitoringConstants.getActivityLabel(act),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedActivity = val);
                },
                decoration: InputDecoration(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Title Field
              TextFormField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  labelText: 'Title / Summary *',
                  hintText: 'e.g. 2nd Irrigation or Urea Top-dress',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 12),

              // Description Field
              TextFormField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Details / Quantity',
                  hintText: 'e.g. 1 bag Urea per acre, drip ran 2 hrs',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Cost Incurred Field
              TextFormField(
                controller: _costCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Cost Incurred (₹ optional)',
                  hintText: 'e.g. 850',
                  prefixText: '₹ ',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Date Picker Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Date: ${_activityDate.toString().split(' ')[0]}',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _activityDate,
                        firstDate:
                            DateTime.now().subtract(const Duration(days: 365)),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setState(() => _activityDate = picked);
                      }
                    },
                    icon: const Icon(Icons.calendar_today_rounded, size: 15),
                    label: const Text('Change Date'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () async {
            if (_formKey.currentState?.validate() != true) return;
            final cost = double.tryParse(_costCtrl.text.trim()) ?? 0.0;

            final nav = Navigator.of(context);
            final messenger = ScaffoldMessenger.of(context);

            final success = await provider.logActivity(
              cropId: widget.cropId,
              activityType: _selectedActivity,
              title: _titleCtrl.text,
              description: _descCtrl.text,
              activityDate: _activityDate,
              costIncurred: cost,
            );

            if (!mounted) return;
            if (success) {
              nav.pop();
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Field activity logged successfully!'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: CropMonitoringConstants.neonEmerald,
            foregroundColor: Colors.black,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: const Text(
            'Save Activity',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
