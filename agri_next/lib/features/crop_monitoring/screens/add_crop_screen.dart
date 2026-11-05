import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/crop_monitoring_provider.dart';
import '../utils/crop_monitoring_constants.dart';

class AddCropScreen extends StatefulWidget {
  const AddCropScreen({super.key});

  @override
  State<AddCropScreen> createState() => _AddCropScreenState();
}

class _AddCropScreenState extends State<AddCropScreen> {
  final _formKey = GlobalKey<FormState>();

  final _fieldNameCtrl = TextEditingController();
  final _varietyCtrl = TextEditingController();
  final _areaCtrl = TextEditingController(text: '2.5');
  final _districtCtrl = TextEditingController(text: 'Ludhiana');
  final _notesCtrl = TextEditingController();

  String _selectedCrop = 'Wheat (गेहूं)';
  String _selectedStage = 'Sowing / Germination';
  String _selectedState = 'Punjab';
  DateTime _sowingDate = DateTime.now().subtract(const Duration(days: 15));

  final List<String> _states = [
    'Punjab',
    'Haryana',
    'Uttar Pradesh',
    'Madhya Pradesh',
    'Rajasthan',
    'Maharashtra',
    'Gujarat',
    'Bihar',
    'Andhra Pradesh',
    'Karnataka',
  ];

  @override
  void dispose() {
    _fieldNameCtrl.dispose();
    _varietyCtrl.dispose();
    _areaCtrl.dispose();
    _districtCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<CropMonitoringProvider>();

    return Scaffold(
      backgroundColor:
          isDark ? CropMonitoringConstants.deepBg : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Register Field for Monitoring'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hero Info Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: CropMonitoringConstants.fieldHeroGradient,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.satellite_alt_rounded,
                        color: Colors.white, size: 28),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Precision Field Onboarding',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Track crop stages, soil moisture, NDVI satellite vigor and disease risk in real-time.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Field Name
              TextFormField(
                controller: _fieldNameCtrl,
                decoration: InputDecoration(
                  labelText: 'Field / Plot Name *',
                  hintText: 'e.g. North Tubewell Field, East Plot #2',
                  prefixIcon: const Icon(Icons.pin_drop_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Enter field name' : null,
              ),
              const SizedBox(height: 16),

              // Crop Selection
              const Text(
                'Crop Type *',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _selectedCrop,
                items: CropMonitoringConstants.cropDurationMap.keys.map((crop) {
                  return DropdownMenuItem(
                    value: crop,
                    child: Text(crop),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedCrop = val);
                },
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.eco_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Variety & Area Row
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _varietyCtrl,
                      decoration: InputDecoration(
                        labelText: 'Variety / Seed',
                        hintText: 'e.g. PBW-725',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _areaCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Area (Acres) *',
                        hintText: 'e.g. 3.5',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Required';
                        if (double.tryParse(val.trim()) == null) return 'Invalid';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Sowing Date Picker
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark
                      ? CropMonitoringConstants.cardDark
                      : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? CropMonitoringConstants.borderGlow
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.calendar_month_rounded,
                          color: CropMonitoringConstants.neonEmerald,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Sowing / Planting Date',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey),
                            ),
                            Text(
                              _sowingDate.toString().split(' ')[0],
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                          ],
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _sowingDate,
                          firstDate:
                              DateTime.now().subtract(const Duration(days: 365)),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setState(() => _sowingDate = picked);
                        }
                      },
                      child: const Text('Pick Date'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Current Growth Stage
              const Text(
                'Current Growth Stage *',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _selectedStage,
                items: CropMonitoringConstants.standardStages.map((stage) {
                  return DropdownMenuItem(
                    value: stage,
                    child: Text(stage),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedStage = val);
                },
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.timeline_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // State & District Row
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedState,
                      items: _states.map((st) {
                        return DropdownMenuItem(
                          value: st,
                          child: Text(st),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedState = val);
                      },
                      decoration: InputDecoration(
                        labelText: 'State *',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _districtCtrl,
                      decoration: InputDecoration(
                        labelText: 'District *',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      validator: (val) =>
                          val == null || val.trim().isEmpty ? 'Required' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Notes Field
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Soil Type & Field Notes (Optional)',
                  hintText: 'e.g. Sandy loam soil, drip irrigation equipped',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 28),

              // Submit Button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: provider.isLoading
                      ? null
                      : () async {
                          if (_formKey.currentState?.validate() != true) return;

                          final area =
                              double.tryParse(_areaCtrl.text.trim()) ?? 1.0;
                          final duration =
                              CropMonitoringConstants.cropDurationMap[_selectedCrop] ??
                                  120;
                          final harvestDate =
                              _sowingDate.add(Duration(days: duration));

                          final stages = CropMonitoringConstants.standardStages;
                          final stageIdx = stages.indexOf(_selectedStage);
                          final progress = stageIdx >= 0
                              ? (stageIdx + 1) / stages.length
                              : 0.15;

                          final messenger = ScaffoldMessenger.of(context);
                          final router = GoRouter.of(context);

                          final success = await provider.addCrop(
                            fieldName: _fieldNameCtrl.text,
                            cropName: _selectedCrop,
                            variety: _varietyCtrl.text,
                            areaAcres: area,
                            sowingDate: _sowingDate,
                            expectedHarvestDate: harvestDate,
                            currentStage: _selectedStage,
                            stageProgress: progress,
                            state: _selectedState,
                            district: _districtCtrl.text,
                            notes: _notesCtrl.text,
                          );

                          if (!mounted) return;
                          if (success) {
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('Field added to precision monitoring!'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            router.pop();
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CropMonitoringConstants.neonEmerald,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 3,
                  ),
                  icon: provider.isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline_rounded),
                  label: Text(
                    provider.isLoading ? 'Registering Field...' : 'Start Monitoring Field',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }
}
