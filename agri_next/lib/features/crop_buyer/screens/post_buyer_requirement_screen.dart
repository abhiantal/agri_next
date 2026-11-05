import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/crop_buyer_provider.dart';
import '../services/crop_buyer_service.dart';
import '../utils/buyer_constants.dart';

class PostBuyerRequirementScreen extends StatefulWidget {
  const PostBuyerRequirementScreen({super.key});

  @override
  State<PostBuyerRequirementScreen> createState() =>
      _PostBuyerRequirementScreenState();
}

class _PostBuyerRequirementScreenState
    extends State<PostBuyerRequirementScreen> {
  final _formKey = GlobalKey<FormState>();

  final _cropNameCtrl = TextEditingController();
  final _varietyCtrl = TextEditingController();
  final _quantityCtrl = TextEditingController();
  final _priceMinCtrl = TextEditingController();
  final _priceMaxCtrl = TextEditingController();
  final _deliveryAddressCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _buyerNameCtrl = TextEditingController();
  final _buyerOrgCtrl = TextEditingController();
  final _buyerPhoneCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();

  String _category = 'Grains';
  String _priceUnit = 'Quintal';
  String _timeline = 'Immediate (1-3 Days)';
  String _qualityGrade = 'Standard Commercial';
  String _deliveryState = 'Punjab';
  String _paymentTerms = '100% Immediate on Delivery';
  bool _isOrganicOnly = false;
  bool _isSubmitting = false;

  double _calculatedBudgetMax = 0.0;

  @override
  void initState() {
    super.initState();
    _buyerOrgCtrl.text = 'Kisan Agro Procurement Ltd';
    _buyerNameCtrl.text = 'Procurement Officer';
    _buyerPhoneCtrl.text = '+91 98140 55210';
    _districtCtrl.text = 'Amritsar';
    _deliveryAddressCtrl.text = 'Central Grain Storage Yard 3';
  }

  @override
  void dispose() {
    _cropNameCtrl.dispose();
    _varietyCtrl.dispose();
    _quantityCtrl.dispose();
    _priceMinCtrl.dispose();
    _priceMaxCtrl.dispose();
    _deliveryAddressCtrl.dispose();
    _districtCtrl.dispose();
    _buyerNameCtrl.dispose();
    _buyerOrgCtrl.dispose();
    _buyerPhoneCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(BuyerDemandPreset preset) {
    setState(() {
      _cropNameCtrl.text = preset.cropName;
      _category = preset.category;
      _varietyCtrl.text = preset.defaultVariety;
      _quantityCtrl.text = preset.typicalQuantity.toStringAsFixed(0);
      _priceMinCtrl.text = preset.suggestedMinPrice.toStringAsFixed(0);
      _priceMaxCtrl.text = preset.suggestedMaxPrice.toStringAsFixed(0);
      _priceUnit = preset.priceUnit;
      _qualityGrade = preset.qualityGrade;
      _timeline = preset.typicalTimeline;
      _buyerOrgCtrl.text = preset.buyerOrganizationType;
      _descriptionCtrl.text =
          'Direct bulk procurement. High purity standards required. Quality checks upon delivery before final payment.';
      _calculateBudget();
    });
  }

  void _calculateBudget() {
    final qty = double.tryParse(_quantityCtrl.text.trim()) ?? 0.0;
    final maxP = double.tryParse(_priceMaxCtrl.text.trim()) ?? 0.0;
    setState(() {
      _calculatedBudgetMax = qty * maxP;
    });
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final provider = context.read<CropBuyerProvider>();
    final qty = double.parse(_quantityCtrl.text.trim());
    final minP = double.tryParse(_priceMinCtrl.text.trim()) ?? 0.0;
    final maxP = double.parse(_priceMaxCtrl.text.trim());

    final success = await provider.postRequirement(
      cropName: _cropNameCtrl.text.trim(),
      category: _category,
      variety: _varietyCtrl.text.trim(),
      quantity: qty,
      priceMin: minP > 0 ? minP : maxP * 0.9,
      priceMax: maxP,
      priceUnit: _priceUnit,
      timeline: _timeline,
      qualityGrade: _qualityGrade,
      deliveryLocation: _deliveryAddressCtrl.text.trim(),
      deliveryState: _deliveryState,
      deliveryDistrict: _districtCtrl.text.trim(),
      buyerName: _buyerNameCtrl.text.trim(),
      buyerOrganization: _buyerOrgCtrl.text.trim(),
      buyerPhone: _buyerPhoneCtrl.text.trim(),
      paymentTerms: _paymentTerms,
      isOrganicOnly: _isOrganicOnly,
      description: _descriptionCtrl.text.trim(),
      verified: true,
    );

    if (mounted) {
      setState(() => _isSubmitting = false);
      if (success) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: BuyerConstants.cyanNeon),
                SizedBox(width: 8),
                Text('Crop demand posted and broadcasted to local farmers!'),
              ],
            ),
            backgroundColor: BuyerConstants.deepNavy,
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
          isDark ? const Color(0xFF090F1B) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Post Wholesale Crop Demand'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Quick Presets Bar
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: BuyerConstants.cyanNeon.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.flash_on_rounded,
                        color: BuyerConstants.cyanNeon, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Quick Auto-Fill Presets (1-Tap)',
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
                  children: CropBuyerService.popularDemandPresets.map((preset) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        avatar: Text(preset.iconEmoji,
                            style: const TextStyle(fontSize: 15)),
                        label: Text(preset.cropName.split(' ')[0]),
                        onPressed: () => _applyPreset(preset),
                        backgroundColor: isDark
                            ? BuyerConstants.darkCard
                            : const Color(0xFFF1F5F9),
                        side: BorderSide(
                          color: isDark
                              ? BuyerConstants.borderGlow
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 20),

              // 2. Crop Details Section Card
              _buildSectionCard(
                title: '1. Commodity Specifications',
                icon: Icons.grain_rounded,
                isDark: isDark,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _cropNameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Crop Commodity Name *',
                        hintText: 'e.g. Basmati Rice (1121 Paddy) or Sharbati Wheat',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.deepNavy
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
                                  ? BuyerConstants.deepNavy
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: BuyerConstants.postingCategories.map((c) {
                              return DropdownMenuItem(value: c, child: Text(c));
                            }).toList(),
                            onChanged: (v) => setState(() => _category = v!),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _qualityGrade,
                            decoration: InputDecoration(
                              labelText: 'Target Grade',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.deepNavy
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: BuyerConstants.qualityGrades.map((g) {
                              return DropdownMenuItem(value: g, child: Text(g));
                            }).toList(),
                            onChanged: (v) =>
                                setState(() => _qualityGrade = v!),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _varietyCtrl,
                      decoration: InputDecoration(
                        labelText: 'Crop Variety / Cultivar',
                        hintText: 'e.g. Pusa 1121 Extra Long / C-306',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.deepNavy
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

              // 3. Volume Demand & Budget Section Card
              _buildSectionCard(
                title: '2. Volume Demand & Target Pricing',
                icon: Icons.payments_rounded,
                isDark: isDark,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            controller: _quantityCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Volume Quantity Needed *',
                              hintText: 'e.g. 1500',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.deepNavy
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onChanged: (_) => _calculateBudget(),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Required';
                              if (double.tryParse(v) == null ||
                                  double.parse(v) <= 0) {
                                return 'Invalid';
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
                              labelText: 'Unit',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.deepNavy
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: BuyerConstants.units.map((u) {
                              return DropdownMenuItem(value: u, child: Text(u));
                            }).toList(),
                            onChanged: (v) => setState(() => _priceUnit = v!),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _priceMinCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Min Target Price (₹)',
                              hintText: 'e.g. 3900',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.deepNavy
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _priceMaxCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Max Target Price (₹) *',
                              hintText: 'e.g. 4300',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.deepNavy
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onChanged: (_) => _calculateBudget(),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Required';
                              if (double.tryParse(v) == null ||
                                  double.parse(v) <= 0) {
                                return 'Invalid';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Live Deal Preview Bar
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: BuyerConstants.cyanNeon.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              BuyerConstants.cyanNeon.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Estimated Procurement Deal Budget:',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '₹${(_calculatedBudgetMax / 100000).toStringAsFixed(2)} Lakhs',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: BuyerConstants.cyanNeon,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 4. Logistics, Timeline & Terms Section Card
              _buildSectionCard(
                title: '3. Logistics & Delivery Hub',
                icon: Icons.local_shipping_rounded,
                isDark: isDark,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _deliveryState,
                            decoration: InputDecoration(
                              labelText: 'Delivery State',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.deepNavy
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: BuyerConstants.postingStates.map((s) {
                              return DropdownMenuItem(value: s, child: Text(s));
                            }).toList(),
                            onChanged: (v) =>
                                setState(() => _deliveryState = v!),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _districtCtrl,
                            decoration: InputDecoration(
                              labelText: 'District / City *',
                              hintText: 'e.g. Amritsar / Bhopal',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.deepNavy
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
                      controller: _deliveryAddressCtrl,
                      decoration: InputDecoration(
                        labelText: 'Unloading Point / Warehouse / Yard',
                        hintText: 'e.g. Yard 3, Mandi Complex or Factory Gate',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.deepNavy
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _timeline,
                      decoration: InputDecoration(
                        labelText: 'Procurement Urgency / Timeline',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.deepNavy
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: BuyerConstants.timelines.map((t) {
                        return DropdownMenuItem(value: t, child: Text(t));
                      }).toList(),
                      onChanged: (v) => setState(() => _timeline = v!),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _paymentTerms,
                      decoration: InputDecoration(
                        labelText: 'Payment Settlement Terms',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.deepNavy
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: BuyerConstants.paymentTerms.map((p) {
                        return DropdownMenuItem(value: p, child: Text(p));
                      }).toList(),
                      onChanged: (v) => setState(() => _paymentTerms = v!),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      title: const Text('Organic Certified Only'),
                      subtitle: const Text('Check if you strictly require NPOP certified crops'),
                      value: _isOrganicOnly,
                      activeThumbColor: BuyerConstants.cyanNeon,
                      contentPadding: EdgeInsets.zero,
                      onChanged: (v) => setState(() => _isOrganicOnly = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 5. Buyer Organization Info Card
              _buildSectionCard(
                title: '4. Buyer Entity Details',
                icon: Icons.business_center_rounded,
                isDark: isDark,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _buyerOrgCtrl,
                      decoration: InputDecoration(
                        labelText: 'Buyer Organization / Company / Mill *',
                        hintText: 'e.g. Golden Grain Agro Exports Ltd',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.deepNavy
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
                          child: TextFormField(
                            controller: _buyerNameCtrl,
                            decoration: InputDecoration(
                              labelText: 'Contact Person *',
                              hintText: 'e.g. Vikramjit Singh',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.deepNavy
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
                            controller: _buyerPhoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: 'Phone / WhatsApp *',
                              hintText: 'e.g. +91 98140 22891',
                              filled: true,
                              fillColor: isDark
                                  ? BuyerConstants.deepNavy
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
                        labelText: 'Procurement Guidelines & Quality Criteria',
                        hintText:
                            'e.g. Moisture below 12%, zero discoloration. Immediate weighment and RTGS transfer.',
                        filled: true,
                        fillColor: isDark
                            ? BuyerConstants.deepNavy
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
                    backgroundColor: BuyerConstants.cyanNeon,
                    foregroundColor: const Color(0xFF04210D),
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
                        ? 'Broadcasting to Farmers...'
                        : 'Broadcast Demand to 50,000+ Farmers',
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
        color: isDark ? BuyerConstants.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? BuyerConstants.borderGlow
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
              Icon(icon, color: BuyerConstants.cyanNeon, size: 19),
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
