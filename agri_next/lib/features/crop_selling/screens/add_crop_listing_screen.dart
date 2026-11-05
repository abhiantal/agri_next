import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../models/crop_filter_model.dart';
import '../providers/crop_selling_provider.dart';
import '../services/crop_selling_service.dart';
import '../widgets/crop_image_picker_widget.dart';

class AddCropListingScreen extends StatefulWidget {
  const AddCropListingScreen({super.key});

  @override
  State<AddCropListingScreen> createState() => _AddCropListingScreenState();
}

class _AddCropListingScreenState extends State<AddCropListingScreen> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _cropNameController = TextEditingController();
  final TextEditingController _varietyController = TextEditingController();
  final TextEditingController _quantityController =
      TextEditingController(text: '100');
  final TextEditingController _priceController =
      TextEditingController(text: '2650');
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _districtController =
      TextEditingController(text: 'Sehore');
  final TextEditingController _videoUrlController = TextEditingController();

  String _selectedCategory = 'Grains';
  String _selectedPriceUnit = 'Quintal';
  String _selectedQualityGrade = 'Grade A Premium';
  String _selectedState = 'Madhya Pradesh';
  String _selectedImageUrl =
      CropSellingService.popularCropPresets.first.imageUrl;
  bool _isBulkDiscount = true;
  bool _isVerified = true;
  bool _isSubmitting = false;

  final List<String> _unitOptions = [
    'Quintal',
    'Ton',
    'Kg',
    'Bags',
    'Crates',
    'Box',
  ];

  @override
  void initState() {
    super.initState();
    _applyPreset(CropSellingService.popularCropPresets.first);
  }

  @override
  void dispose() {
    _cropNameController.dispose();
    _varietyController.dispose();
    _quantityController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _districtController.dispose();
    _videoUrlController.dispose();
    super.dispose();
  }

  void _applyPreset(CropPresetInfo preset) {
    setState(() {
      _cropNameController.text = preset.cropName.split(' (').first;
      _varietyController.text = preset.defaultVariety;
      _selectedCategory = preset.category;
      _priceController.text = preset.suggestedPrice.toStringAsFixed(0);
      _selectedPriceUnit = preset.priceUnit;
      _selectedImageUrl = preset.imageUrl;
      _descriptionController.text =
          'Freshly harvested prime quality ${preset.cropName.split(' (').first} (${preset.defaultVariety}). Moisture tested and ready for direct pickup/dispatch.';
    });
  }

  double get _calculatedTotalValue {
    final qty = double.tryParse(_quantityController.text.trim()) ?? 0.0;
    final prc = double.tryParse(_priceController.text.trim()) ?? 0.0;
    return qty * prc;
  }

  Future<void> _submitListing() async {
    if (!_formKey.currentState!.validate()) return;

    final quantity = double.tryParse(_quantityController.text.trim()) ?? 1.0;
    final price = double.tryParse(_priceController.text.trim()) ?? 0.0;

    setState(() => _isSubmitting = true);

    final provider = context.read<CropSellingProvider>();
    final success = await provider.createCropListing(
      cropName: _cropNameController.text.trim(),
      category: _selectedCategory,
      variety: _varietyController.text.trim(),
      quantity: quantity,
      qualityGrade: _selectedQualityGrade,
      price: price,
      priceUnit: _selectedPriceUnit,
      description: _descriptionController.text.trim(),
      cropImage: _selectedImageUrl,
      cropVideo: _videoUrlController.text.trim().isNotEmpty
          ? _videoUrlController.text.trim()
          : null,
      isBulkDiscount: _isBulkDiscount,
      verified: _isVerified,
      locationState: _selectedState,
      locationDistrict: _districtController.text.trim(),
    );

    setState(() => _isSubmitting = false);

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_cropNameController.text} listed on exchange successfully!',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          backgroundColor: AppTheme.secondaryGreen,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0A0F0B) : const Color(0xFFF8FAF7),
      appBar: AppBar(
        title: const Text('Sell Farm Produce'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        physics: const BouncingScrollPhysics(),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Fast Preset Quick Select Strip
              Text(
                'QUICK CROP TEMPLATES',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: CropSellingService.popularCropPresets.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final preset =
                        CropSellingService.popularCropPresets[index];
                    final isCurrent = _cropNameController.text.toLowerCase() ==
                        preset.cropName.split(' (').first.toLowerCase();

                    return ActionChip(
                      label: Text(preset.cropName),
                      onPressed: () => _applyPreset(preset),
                      backgroundColor: isCurrent
                          ? (isDark
                              ? AppTheme.emeraldAccent.withValues(alpha: 0.25)
                              : AppTheme.primaryGreen.withValues(alpha: 0.15))
                          : (isDark
                              ? const Color(0xFF142419)
                              : const Color(0xFFF1F5F9)),
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight:
                            isCurrent ? FontWeight.bold : FontWeight.w500,
                        color: isCurrent
                            ? (isDark
                                ? AppTheme.emeraldAccent
                                : AppTheme.primaryGreen)
                            : (isDark ? Colors.white70 : const Color(0xFF334155)),
                      ),
                      side: BorderSide(
                        color: isCurrent
                            ? (isDark
                                ? AppTheme.emeraldAccent
                                : AppTheme.primaryGreen)
                            : Colors.transparent,
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 20),

              // Visual Crop Media Picker
              CropImagePickerWidget(
                initialImageUrl: _selectedImageUrl,
                onImageSelected: (url) {
                  setState(() => _selectedImageUrl = url);
                },
              ),

              const SizedBox(height: 20),

              // Crop Name & Category
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _cropNameController,
                      decoration: const InputDecoration(
                        labelText: 'Crop / Commodity Name *',
                        hintText: 'e.g. Wheat, Basmati Rice',
                        prefixIcon: Icon(Icons.eco_rounded),
                      ),
                      validator: (val) => val == null || val.trim().isEmpty
                          ? 'Enter crop name'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Category *',
                        prefixIcon: Icon(Icons.category_rounded),
                      ),
                      items: CropFilterModel.categories
                          .where((c) => c != 'All')
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c,
                                    style: const TextStyle(fontSize: 13)),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedCategory = val);
                        }
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Variety & Quality Grade
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _varietyController,
                      decoration: const InputDecoration(
                        labelText: 'Variety / Breed',
                        hintText: 'e.g. Sharbati, Pusa 1121',
                        prefixIcon: Icon(Icons.grain_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedQualityGrade,
                      decoration: const InputDecoration(
                        labelText: 'Quality Grade *',
                        prefixIcon: Icon(Icons.workspace_premium_rounded),
                      ),
                      items: CropFilterModel.qualityGrades
                          .where((g) => g != 'All')
                          .map((g) => DropdownMenuItem(
                                value: g,
                                child: Text(g,
                                    style: const TextStyle(fontSize: 12)),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedQualityGrade = val);
                        }
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Quantity & Unit
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _quantityController,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'^\d+\.?\d{0,2}')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Harvest Quantity *',
                        hintText: 'e.g. 100',
                        prefixIcon: Icon(Icons.scale_rounded),
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Enter quantity';
                        }
                        final num = double.tryParse(val);
                        if (num == null || num <= 0) {
                          return 'Enter valid quantity';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedPriceUnit,
                      decoration: const InputDecoration(
                        labelText: 'Unit *',
                      ),
                      items: _unitOptions
                          .map((u) => DropdownMenuItem(
                                value: u,
                                child: Text(u,
                                    style: const TextStyle(fontSize: 13)),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedPriceUnit = val);
                        }
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Price
              TextFormField(
                controller: _priceController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
                ],
                decoration: InputDecoration(
                  labelText: 'Expected Price (₹) per $_selectedPriceUnit *',
                  hintText: 'e.g. 2650',
                  prefixIcon: const Icon(Icons.currency_rupee_rounded),
                  suffixText: '/ $_selectedPriceUnit',
                ),
                onChanged: (_) => setState(() {}),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Enter price';
                  }
                  final num = double.tryParse(val);
                  if (num == null || num <= 0) {
                    return 'Enter valid price';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 16),

              // Real-Time Total Valuation Futuristic Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [const Color(0xFF16291C), const Color(0xFF0F1E14)]
                        : [const Color(0xFFE8F5E9), const Color(0xFFDCFCE7)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppTheme.emeraldAccent.withValues(alpha: 0.4),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.emeraldAccent
                          .withValues(alpha: isDark ? 0.15 : 0.1),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TOTAL ESTIMATED RETURN',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: isDark
                                ? const Color(0xFF86EFAC)
                                : const Color(0xFF15803D),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_quantityController.text.isEmpty ? "0" : _quantityController.text} $_selectedPriceUnit × ₹${_priceController.text.isEmpty ? "0" : _priceController.text}',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF475569),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '₹${_calculatedTotalValue.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: isDark
                            ? AppTheme.emeraldAccent
                            : AppTheme.primaryGreen,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Location (State & District)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedState,
                      decoration: const InputDecoration(
                        labelText: 'State *',
                        prefixIcon: Icon(Icons.location_city_rounded),
                      ),
                      items: CropFilterModel.indianStates
                          .where((s) => s != 'All')
                          .map((s) => DropdownMenuItem(
                                value: s,
                                child: Text(s,
                                    style: const TextStyle(fontSize: 13)),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedState = val);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _districtController,
                      decoration: const InputDecoration(
                        labelText: 'District / Mandi *',
                        hintText: 'e.g. Sehore',
                        prefixIcon: Icon(Icons.pin_drop_rounded),
                      ),
                      validator: (val) => val == null || val.trim().isEmpty
                          ? 'Enter district'
                          : null,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Description
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Produce Description & Harvest Details',
                  hintText:
                      'Mention moisture level, harvest date, packaging, storage condition...',
                  alignLabelWithHint: true,
                  prefixIcon: Padding(
                    padding: EdgeInsets.only(bottom: 45),
                    child: Icon(Icons.notes_rounded),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Optional Video URL (matches crop_video in 02_farmer_listings.sql)
              TextFormField(
                controller: _videoUrlController,
                decoration: const InputDecoration(
                  labelText: 'Crop Inspection Video Link (Optional)',
                  hintText: 'YouTube or MP4 standing crop video URL',
                  prefixIcon: Icon(Icons.videocam_rounded),
                ),
              ),

              const SizedBox(height: 16),

              // Switches
              Container(
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF131D16)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Bulk Buyer Discount',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: const Text(
                          'Offer negotiated discounts for full truckload purchases',
                          style: TextStyle(fontSize: 12)),
                      value: _isBulkDiscount,
                      activeThumbColor: AppTheme.emeraldAccent,
                      onChanged: (v) => setState(() => _isBulkDiscount = v),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Request Produce Verification',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: const Text(
                          'Show Verified Farmer badge after quality parameters review',
                          style: TextStyle(fontSize: 12)),
                      value: _isVerified,
                      activeThumbColor: AppTheme.emeraldAccent,
                      onChanged: (v) => setState(() => _isVerified = v),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Submit Button
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitListing,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? AppTheme.emeraldAccent
                        : AppTheme.primaryGreen,
                    foregroundColor:
                        isDark ? const Color(0xFF04210D) : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 4,
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.publish_rounded, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'Publish Crop to Marketplace',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
