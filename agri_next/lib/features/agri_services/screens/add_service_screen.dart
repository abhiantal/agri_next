import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/agri_services_provider.dart';
import '../services/agri_services_service.dart';
import '../utils/service_constants.dart';

class AddServiceScreen extends StatefulWidget {
  const AddServiceScreen({super.key});

  @override
  State<AddServiceScreen> createState() => _AddServiceScreenState();
}

class _AddServiceScreenState extends State<AddServiceScreen> {
  final _formKey = GlobalKey<FormState>();

  final _titleCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _regionCtrl = TextEditingController();
  final _providerNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();

  String _category = 'Drone Spraying';
  String _priceUnit = 'Per Acre';
  String _availability = 'Immediate (Same Day)';
  String _state = 'Punjab';
  bool _negotiable = true;
  bool _isSubmitting = false;

  List<String> _tags = [];

  @override
  void initState() {
    super.initState();
    _providerNameCtrl.text = 'Certified Machine Operator';
    _phoneCtrl.text = '+91 98140 22310';
    _districtCtrl.text = 'Amritsar';
    _regionCtrl.text = 'Amritsar & Gurdaspur Belts';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _modelCtrl.dispose();
    _rateCtrl.dispose();
    _districtCtrl.dispose();
    _regionCtrl.dispose();
    _providerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(AgriServicePreset preset) {
    setState(() {
      _titleCtrl.text = preset.title;
      _category = preset.category;
      _modelCtrl.text = preset.equipmentModel;
      _rateCtrl.text = preset.typicalPriceRate.toStringAsFixed(0);
      _priceUnit = preset.priceUnit;
      _availability = preset.availability;
      _descriptionCtrl.text = preset.description;
      _tags = List.from(preset.specialTags);
    });
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final provider = context.read<AgriServicesProvider>();
    final rate = double.parse(_rateCtrl.text.trim());

    final success = await provider.createService(
      title: _titleCtrl.text.trim(),
      description: _descriptionCtrl.text.trim(),
      category: _category,
      equipmentModel: _modelCtrl.text.trim(),
      priceRate: rate,
      priceRange: '₹${rate.toStringAsFixed(0)} / $_priceUnit',
      priceUnit: _priceUnit,
      availability: _availability,
      region: _regionCtrl.text.trim(),
      state: _state,
      district: _districtCtrl.text.trim(),
      providerName: _providerNameCtrl.text.trim(),
      providerPhone: _phoneCtrl.text.trim(),
      negotiable: _negotiable,
      verified: true,
      specialTags: _tags,
    );

    if (mounted) {
      setState(() => _isSubmitting = false);
      if (success) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded,
                    color: ServiceConstants.amberMachinery),
                SizedBox(width: 8),
                Text('Farm service listed! Now visible to thousands of farmers.'),
              ],
            ),
            backgroundColor: ServiceConstants.deepBg,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF090E17) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('List Machinery or Farm Service'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Quick 1-Tap Presets
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: ServiceConstants.amberMachinery
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.flash_on_rounded,
                        color: ServiceConstants.amberMachinery, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Quick Equipment Presets (1-Tap)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: AgriServicesService.popularPresets.map((preset) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        avatar: Text(preset.iconEmoji,
                            style: const TextStyle(fontSize: 15)),
                        label: Text(preset.category),
                        onPressed: () => _applyPreset(preset),
                        backgroundColor: isDark
                            ? ServiceConstants.darkCard
                            : const Color(0xFFF1F5F9),
                        side: BorderSide(
                          color: isDark
                              ? ServiceConstants.borderGlow
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 20),

              // 2. Equipment Specifications Card
              _buildSectionCard(
                title: '1. Equipment & Machinery Details',
                icon: Icons.precision_manufacturing_rounded,
                isDark: isDark,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _titleCtrl,
                      decoration: InputDecoration(
                        labelText: 'Service / Equipment Title *',
                        hintText: 'e.g. 16L Drone Spray or 55HP Tractor Rotavator',
                        filled: true,
                        fillColor: isDark
                            ? ServiceConstants.deepBg
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _category,
                            decoration: InputDecoration(
                              labelText: 'Category',
                              filled: true,
                              fillColor: isDark
                                  ? ServiceConstants.deepBg
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: ServiceConstants.postingCategories.map((c) {
                              return DropdownMenuItem(value: c, child: Text(c));
                            }).toList(),
                            onChanged: (v) => setState(() => _category = v!),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _modelCtrl,
                      decoration: InputDecoration(
                        labelText: 'Machine Model / Make',
                        hintText: 'e.g. John Deere 5310 / DJI Agras T40',
                        filled: true,
                        fillColor: isDark
                            ? ServiceConstants.deepBg
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 3. Rental Rates Card
              _buildSectionCard(
                title: '2. Rental Rates & Pricing Structure',
                icon: Icons.payments_rounded,
                isDark: isDark,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            controller: _rateCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Rate Amount (₹) *',
                              hintText: 'e.g. 450 or 900',
                              filled: true,
                              fillColor: isDark
                                  ? ServiceConstants.deepBg
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Required';
                              if (double.tryParse(v) == null ||
                                  double.parse(v) <= 0) {
                                return 'Invalid rate';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            initialValue: _priceUnit,
                            decoration: InputDecoration(
                              labelText: 'Per Unit',
                              filled: true,
                              fillColor: isDark
                                  ? ServiceConstants.deepBg
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: ServiceConstants.priceUnits.map((u) {
                              return DropdownMenuItem(value: u, child: Text(u));
                            }).toList(),
                            onChanged: (v) => setState(() => _priceUnit = v!),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      title: const Text('Negotiable for Bulk Acreages'),
                      subtitle: const Text('Open for customized discounted package rates'),
                      value: _negotiable,
                      activeThumbColor: ServiceConstants.amberMachinery,
                      contentPadding: EdgeInsets.zero,
                      onChanged: (v) => setState(() => _negotiable = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 4. Logistics & Operating Region Card
              _buildSectionCard(
                title: '3. Operating Coverage & Lead Time',
                icon: Icons.location_on_rounded,
                isDark: isDark,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _state,
                            decoration: InputDecoration(
                              labelText: 'State',
                              filled: true,
                              fillColor: isDark
                                  ? ServiceConstants.deepBg
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: ServiceConstants.postingStates.map((s) {
                              return DropdownMenuItem(value: s, child: Text(s));
                            }).toList(),
                            onChanged: (v) => setState(() => _state = v!),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _districtCtrl,
                            decoration: InputDecoration(
                              labelText: 'District / Tehsil *',
                              hintText: 'e.g. Amritsar',
                              filled: true,
                              fillColor: isDark
                                  ? ServiceConstants.deepBg
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: (v) =>
                                v == null || v.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _regionCtrl,
                      decoration: InputDecoration(
                        labelText: 'Operating Belts / Villages Covered',
                        hintText: 'e.g. Amritsar, Jalandhar & Kapurthala radius 30km',
                        filled: true,
                        fillColor: isDark
                            ? ServiceConstants.deepBg
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _availability,
                      decoration: InputDecoration(
                        labelText: 'Deployment Readiness / Availability',
                        filled: true,
                        fillColor: isDark
                            ? ServiceConstants.deepBg
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: ServiceConstants.availabilityTypes.map((a) {
                        return DropdownMenuItem(value: a, child: Text(a));
                      }).toList(),
                      onChanged: (v) => setState(() => _availability = v!),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 5. Operator Details Card
              _buildSectionCard(
                title: '4. Operator / Company Details',
                icon: Icons.person_rounded,
                isDark: isDark,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _providerNameCtrl,
                            decoration: InputDecoration(
                              labelText: 'Operator / Firm Name *',
                              hintText: 'e.g. Harpreet Singh / Kisan Agro',
                              filled: true,
                              fillColor: isDark
                                  ? ServiceConstants.deepBg
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: (v) =>
                                v == null || v.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: 'Contact Phone *',
                              hintText: 'e.g. +91 98765 43210',
                              filled: true,
                              fillColor: isDark
                                  ? ServiceConstants.deepBg
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            validator: (v) =>
                                v == null || v.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _descriptionCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Special Terms & Scope of Work',
                        hintText:
                            'e.g. Fuel included, skilled driver provided, covers 40 acres/day.',
                        filled: true,
                        fillColor: isDark
                            ? ServiceConstants.deepBg
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Submit Button
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _submitForm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ServiceConstants.amberMachinery,
                    foregroundColor: const Color(0xFF0F172A),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 5,
                  ),
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.rocket_launch_rounded, size: 22),
                  label: Text(
                    _isSubmitting
                        ? 'Publishing Service...'
                        : 'Publish Farm Equipment Listing',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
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

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Widget child,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? ServiceConstants.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? ServiceConstants.borderGlow
              : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: ServiceConstants.amberMachinery, size: 19),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
